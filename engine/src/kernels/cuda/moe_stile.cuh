// moe_stile.cuh - STRATA_EXPERT_STILE=1 (opt-in): grouped experts on INT8 tensor cores over 16-row tiles.
//
// The tile layout, `stile_kbx_mma_1x8` and the two grouped kernels are adapted from qwen4_fast
// (csrc/kernels_iq_w4.cuh, Apache License 2.0), changed to this engine's groups, activations and output rows.
//
// An expert's matrix is cut into tiles of 16 rows by 256 columns.  A tile holds the same bits as its 16 GGUF blocks in
// the order m16n8k32 reads them, so the slot keeps its size and `expert_stile_rows` gives the GGUF rows back exactly.
// One pass multiplies two rows by eight tokens; the row kernels do one weight part per token.  Sums are added in
// another order than in the row kernels: the values agree to rounding, not bit for bit.
#pragma once

#if defined(STRATA_Q4_OPT) && !defined(__HIPCC__)
namespace stile {

template<int TY> struct Tile;
template<> struct alignas(16) Tile<23> {   // IQ4_XS, 16 x 136 B
    half d[16];
    uint16_t sh[16];
    uint32_t sl[16];
    uint2 q[8][32];
};
template<> struct alignas(16) Tile<12> {   // Q4_K, 16 x 144 B
    half2 dm[16];
    uint32_t sc0[16], sc1[16], sc2[16];
    uint2 q[8][32];
};
template<> struct alignas(16) Tile<18> {   // IQ3_XXS, 16 x 98 B
    half d[16];
    uint32_t aux[8][16];
    uint32_t q[8][32];
};
template<> struct alignas(16) Tile<21> {   // IQ3_S, 16 x 110 B
    half d[16];
    uint32_t sc[16];
    uint8_t qh[8][16];
    uint32_t signs[8][16];
    uint32_t q[8][32];
};
static_assert(sizeof(Tile<23>) == 16 * 136 && sizeof(Tile<12>) == 16 * 144 && sizeof(Tile<18>) == 16 * 98 && sizeof(Tile<21>) == 16 * 110);

constexpr bool type_ok(int ty) { return ty == 23 || ty == 12 || ty == 18 || ty == 21; }

__device__ __forceinline__ uint32_t rd32(const uint8_t* p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t) p[3] << 24); }
__device__ __forceinline__ void wr32(uint8_t* p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }

/// One of the 272 pieces of a tile: 0..255 the weights ([sub8][lane]), 256..271 row r's scales.  `b(r)` is GGUF row r's block.
constexpr int kItems = 272;
template<int TY, class Row> __device__ __forceinline__ void pack_item(Row b, Tile<TY>& t, int it) {
    if (it >= 256) {
        const int r = it - 256;
        const uint8_t* p = b(r);
        const uint32_t head = rd32(p);
        if constexpr (TY == 12) {
            memcpy(&t.dm[r], &head, 4);
            t.sc0[r] = rd32(p + 4); t.sc1[r] = rd32(p + 8); t.sc2[r] = rd32(p + 12);
        } else {
            const uint16_t d = (uint16_t) head;
            memcpy(&t.d[r], &d, 2);
            if constexpr (TY == 23) { t.sh[r] = (uint16_t) (head >> 16); t.sl[r] = rd32(p + 4); }
            if constexpr (TY == 18) for (int s = 0; s < 8; ++s) t.aux[s][r] = rd32(p + 2 + 64 + s * 4);
            if constexpr (TY == 21) {
                t.sc[r] = rd32(p + 2 + 64 + 8 + 32);
                for (int s = 0; s < 8; ++s) { t.qh[s][r] = p[2 + 64 + s]; t.signs[s][r] = rd32(p + 2 + 64 + 8 + s * 4); }
            }
        }
        return;
    }
    const int s = it >> 5, lane = it & 31, g = lane >> 2, h = lane & 3;
    const uint8_t *p0 = b(g), *p1 = b(g + 8);
    if constexpr (TY == 23) {
        t.q[s][lane] = make_uint2(rd32(p0 + 8 + (s * 4 + h) * 4), rd32(p1 + 8 + (s * 4 + h) * 4));
    } else if constexpr (TY == 12) {
        const int c = 16 + (s >> 1) * 32 + h * 4, n = (s & 1) * 4;
        const uint32_t m = 0x0F0F0F0Fu;
        t.q[s][lane] = make_uint2(((rd32(p0 + c) >> n) & m) | (((rd32(p0 + c + 16) >> n) & m) << 4),
                                  ((rd32(p1 + c) >> n) & m) | (((rd32(p1 + c + 16) >> n) & m) << 4));
    } else {
        const int c = 2 + s * 8 + h;
        t.q[s][lane] = p0[c] | (p0[c + 4] << 8) | (p1[c] << 16) | ((uint32_t) p1[c + 4] << 24);
    }
}
/// The inverse.  Q4_K's bytes hold a nibble of two sub-blocks, so an even sub-block's item writes both.
template<int TY, class Row> __device__ __forceinline__ void unpack_item(const Tile<TY>& t, Row b, int it) {
    if (it >= 256) {
        const int r = it - 256;
        uint8_t* p = b(r);
        if constexpr (TY == 12) {
            uint32_t head;
            memcpy(&head, &t.dm[r], 4);
            wr32(p, head); wr32(p + 4, t.sc0[r]); wr32(p + 8, t.sc1[r]); wr32(p + 12, t.sc2[r]);
        } else {
            uint16_t d;
            memcpy(&d, &t.d[r], 2);
            p[0] = d; p[1] = d >> 8;
            if constexpr (TY == 23) { p[2] = t.sh[r]; p[3] = t.sh[r] >> 8; wr32(p + 4, t.sl[r]); }
            if constexpr (TY == 18) for (int s = 0; s < 8; ++s) wr32(p + 2 + 64 + s * 4, t.aux[s][r]);
            if constexpr (TY == 21) {
                wr32(p + 2 + 64 + 8 + 32, t.sc[r]);
                for (int s = 0; s < 8; ++s) { p[2 + 64 + s] = t.qh[s][r]; wr32(p + 2 + 64 + 8 + s * 4, t.signs[s][r]); }
            }
        }
        return;
    }
    const int s = it >> 5, lane = it & 31, g = lane >> 2, h = lane & 3;
    uint8_t *p0 = b(g), *p1 = b(g + 8);
    if constexpr (TY == 23) {
        const uint2 v = t.q[s][lane];
        wr32(p0 + 8 + (s * 4 + h) * 4, v.x); wr32(p1 + 8 + (s * 4 + h) * 4, v.y);
    } else if constexpr (TY == 12) {
        if (s & 1) return;
        const uint2 e = t.q[s][lane], o = t.q[s + 1][lane];
        const int c = 16 + (s >> 1) * 32 + h * 4;
        const uint32_t m = 0x0F0F0F0Fu;
        wr32(p0 + c, (e.x & m) | ((o.x & m) << 4)); wr32(p0 + c + 16, ((e.x >> 4) & m) | (o.x & ~m));
        wr32(p1 + c, (e.y & m) | ((o.y & m) << 4)); wr32(p1 + c + 16, ((e.y >> 4) & m) | (o.y & ~m));
    } else {
        const uint32_t v = t.q[s][lane];
        const int c = 2 + s * 8 + h;
        p0[c] = v; p0[c + 4] = v >> 8; p1[c] = v >> 16; p1[c + 4] = v >> 24;
    }
}

constexpr int kPtrs = 32;
struct Ptrs { unsigned long long p[kPtrs]; };   // by value: a caller has them on the host
/// Grid (row tiles of one matrix, matrices).  The block copies its 16 rows to shared memory first: `dst == src` is in place.
template<int TY, int NB, bool PACK>
__global__ void __launch_bounds__(256) convert_kernel(Ptrs src_, Ptrs dst_, size_t off, size_t dst_off) {
    constexpr int kTile = sizeof(Tile<TY>), kBlk = kTile / 16;
    __shared__ uint32_t raw[NB * kTile / 4];
    const size_t at = (size_t) blockIdx.x * NB * kTile;
    const uint32_t* s = (const uint32_t*) (src_.p[blockIdx.y] + off + at);
    for (int i = threadIdx.x; i < NB * kTile / 4; i += 256) raw[i] = s[i];
    __syncthreads();
    uint8_t* d = (uint8_t*) (dst_.p[blockIdx.y] + dst_off + at);
    for (int i = threadIdx.x; i < NB * kItems; i += 256) {
        const int k = i / kItems, it = i % kItems;
        if constexpr (PACK) pack_item<TY>([&](int r) { return (const uint8_t*) raw + (r * NB + k) * kBlk; }, ((Tile<TY>*) d)[k], it);
        else unpack_item<TY>(((const Tile<TY>*) raw)[k], [&](int r) { return d + (r * NB + k) * kBlk; }, it);
    }
}

__device__ __forceinline__ uint32_t unpack_ksigns(uint8_t v) {
    return ((uint32_t) v ^ ((__popc((uint32_t) v) & 1u) << 7)) * 0x01010101u;
}
__device__ __forceinline__ int iq_expand_sign4(uint32_t sg, int sh) {
    const uint32_t n = (sg >> sh) & 0xFu;
    return __vcmpne4((int) (((n & 0x03u) << 7) | ((n & 0x0Cu) << 21)), 0);
}
/// Eight IQ4 codes to eight int8 weights (the table in immediates).
__device__ __forceinline__ int2 get_int_from_table_16(int q4) {
    constexpr uint32_t T0 = 0xBFAD9881u, T1 = 0xF6EADDCFu, T2 = 0x26190D01u, T3 = 0x71594535u;
    uint32_t tmp[2];
    const uint32_t sel = 0x32103210u | (((uint32_t) q4 & 0x88888888u) >> 1);
#pragma unroll
    for (uint32_t i = 0; i < 2; ++i) {
        const uint32_t sh = 16u * i;
        tmp[i] = __byte_perm(__byte_perm(T0, T1, (uint32_t) q4 >> sh), __byte_perm(T2, T3, (uint32_t) q4 >> sh), sel >> sh);
    }
    return make_int2((int) __byte_perm(tmp[0], tmp[1], 0x6420u), (int) __byte_perm(tmp[0], tmp[1], 0x7531u));
}
__device__ __forceinline__ void get_scale_min_k4_u32(int j, uint32_t w0, uint32_t w1, uint32_t w2, int& sc, int& mn) {
    if (j < 4) {
        sc = (int) ((w0 >> (8 * j)) & 63u);
        mn = (int) ((w1 >> (8 * j)) & 63u);
    } else {
        const int k = j - 4;
        const uint32_t b0 = (w0 >> (8 * k)) & 0xFFu, b1 = (w1 >> (8 * k)) & 0xFFu, b2 = (w2 >> (8 * k)) & 0xFFu;
        sc = (int) ((b2 & 0x0Fu) | ((b0 >> 6) << 4));
        mn = (int) ((b2 >> 4) | ((b1 >> 6) << 4));
    }
}
__device__ __forceinline__ void mma_m16n8k32_s8(int& d0, int& d1, int& d2, int& d3, uint32_t a0, uint32_t a1, uint32_t a2,
                                                uint32_t a3, uint32_t b0, uint32_t b1) {
#if defined(__CUDA_ARCH__) && (__CUDA_ARCH__ >= 800)
    asm volatile("mma.sync.aligned.m16n8k32.row.col.s32.s8.s8.s32 {%0, %1, %2, %3}, {%4, %5, %6, %7}, {%8, %9}, {%0, %1, %2, %3};\n"
                 : "+r"(d0), "+r"(d1), "+r"(d2), "+r"(d3)
                 : "r"(a0), "r"(a1), "r"(a2), "r"(a3), "r"(b0), "r"(b1));
#endif
}

template<int GTYPE>
__device__ __forceinline__ void stile_kbx_mma_1x8(
    const uint8_t* __restrict__ base, int st_idx, int kbx, int m, int lane, int gid, int gth, int t0, int t1,
    const block_q8_1* __restrict__ xg, const block_q8_1* __restrict__ x0, const block_q8_1* __restrict__ x1,
    const int* xsum, int nbx, float acc[4]   // xsum[token * nbx + block]: the sum of an activation block's int8 (Q4_K's minimum term)
) {
    if constexpr (GTYPE == 23) {
        const Tile<23>* st = reinterpret_cast<const Tile<23>*>(base) + st_idx;
        float d0 = __half2float(st->d[gid]), d1 = __half2float(st->d[gid + 8]);
        uint32_t sh0 = (uint32_t)st->sh[gid], sh1 = (uint32_t)st->sh[gid + 8];
        uint32_t sl0 = st->sl[gid], sl1 = st->sl[gid + 8];
        #pragma unroll
        for (int sub8 = 0; sub8 < 8; ++sub8) {
            int blk_k = kbx * 8 + sub8;
            int ls0 = ((sl0 >> (sub8 * 4)) & 0x0F) | (((sh0 >> (2 * sub8)) & 0x03) << 4);
            int ls1 = ((sl1 >> (sub8 * 4)) & 0x0F) | (((sh1 >> (2 * sub8)) & 0x03) << 4);
            float dw0 = d0 * (float)(ls0 - 32);
            float dw1 = d1 * (float)(ls1 - 32);
            uint2 qv = st->q[sub8][lane];
            int2 v0 = get_int_from_table_16((int)qv.x);
            int2 v1 = get_int_from_table_16((int)qv.y);
            uint32_t xb0 = 0u, xb1 = 0u;
            if (gid < m) {
                const int* xq = reinterpret_cast<const int*>(xg[blk_k].qs);
                xb0 = (uint32_t)xq[gth]; xb1 = (uint32_t)xq[gth + 4];
            }
            int id0 = 0, id1 = 0, id2 = 0, id3 = 0;
            mma_m16n8k32_s8(id0, id1, id2, id3, (uint32_t)v0.x, (uint32_t)v1.x, (uint32_t)v0.y, (uint32_t)v1.y, xb0, xb1);
            float dx0 = (t0 < m) ? __low2float(x0[blk_k].ds) : 0.0f;
            float dx1 = (t1 < m) ? __low2float(x1[blk_k].ds) : 0.0f;
            acc[0] = fmaf((float)id0, dw0 * dx0, acc[0]);
            acc[1] = fmaf((float)id1, dw0 * dx1, acc[1]);
            acc[2] = fmaf((float)id2, dw1 * dx0, acc[2]);
            acc[3] = fmaf((float)id3, dw1 * dx1, acc[3]);
        }
    } else if constexpr (GTYPE == 12) {
        const Tile<12>* st = reinterpret_cast<const Tile<12>*>(base) + st_idx;
        float2 dm0 = __half22float2(st->dm[gid]), dm1 = __half22float2(st->dm[gid + 8]);
        uint32_t w00 = st->sc0[gid],     w01 = st->sc1[gid],     w02 = st->sc2[gid];
        uint32_t w10 = st->sc0[gid + 8], w11 = st->sc1[gid + 8], w12 = st->sc2[gid + 8];
        #pragma unroll
        for (int sub8 = 0; sub8 < 8; ++sub8) {
            int blk_k = kbx * 8 + sub8;
            int sc0, mn0, sc1, mn1;
            get_scale_min_k4_u32(sub8, w00, w01, w02, sc0, mn0);
            get_scale_min_k4_u32(sub8, w10, w11, w12, sc1, mn1);
            float dw0 = dm0.x * (float)sc0, dmin0 = dm0.y * (float)mn0;
            float dw1 = dm1.x * (float)sc1, dmin1 = dm1.y * (float)mn1;
            uint2 qv = st->q[sub8][lane];
            uint32_t a0 = qv.x & 0x0F0F0F0Fu, a2 = (qv.x >> 4) & 0x0F0F0F0Fu;
            uint32_t a1 = qv.y & 0x0F0F0F0Fu, a3 = (qv.y >> 4) & 0x0F0F0F0Fu;
            uint32_t xb0 = 0u, xb1 = 0u;
            if (gid < m) {
                const int* xq = reinterpret_cast<const int*>(xg[blk_k].qs);
                xb0 = (uint32_t)xq[gth]; xb1 = (uint32_t)xq[gth + 4];
            }
            int id0 = 0, id1 = 0, id2 = 0, id3 = 0;
            mma_m16n8k32_s8(id0, id1, id2, id3, a0, a1, a2, a3, xb0, xb1);
            float2 ds0 = make_float2(0.0f, 0.0f), ds1 = ds0;
            if (t0 < m) { ds0.x = __low2float(x0[blk_k].ds); ds0.y = ds0.x * (float) xsum[t0 * nbx + blk_k]; }
            if (t1 < m) { ds1.x = __low2float(x1[blk_k].ds); ds1.y = ds1.x * (float) xsum[t1 * nbx + blk_k]; }
            acc[0] = fmaf((float)id0, dw0 * ds0.x, fmaf(-dmin0, ds0.y, acc[0]));
            acc[1] = fmaf((float)id1, dw0 * ds1.x, fmaf(-dmin0, ds1.y, acc[1]));
            acc[2] = fmaf((float)id2, dw1 * ds0.x, fmaf(-dmin1, ds0.y, acc[2]));
            acc[3] = fmaf((float)id3, dw1 * ds1.x, fmaf(-dmin1, ds1.y, acc[3]));
        }
    } else if constexpr (GTYPE == 18) {
        const Tile<18>* st = reinterpret_cast<const Tile<18>*>(base) + st_idx;
        float d0 = __half2float(st->d[gid]), d1 = __half2float(st->d[gid + 8]);
        int sh_lo = (gth >> 1) * 7;
        int sh_hi = sh_lo + 14;
        uint32_t smask = (gth & 1) ? 0x80402010u : 0x08040201u;
        #pragma unroll
        for (int sub8 = 0; sub8 < 8; ++sub8) {
            int blk_k = kbx * 8 + sub8;
            uint32_t aux0 = st->aux[sub8][gid], aux1 = st->aux[sub8][gid + 8];
            float dw0 = d0 * (0.5f + (float)(aux0 >> 28)) * 0.5f;
            float dw1 = d1 * (0.5f + (float)(aux1 >> 28)) * 0.5f;
            uint32_t qw = st->q[sub8][lane];
            uint32_t sl0 = unpack_ksigns((uint8_t)(aux0 >> sh_lo));
            uint32_t sh0 = unpack_ksigns((uint8_t)(aux0 >> sh_hi));
            uint32_t sl1 = unpack_ksigns((uint8_t)(aux1 >> sh_lo));
            uint32_t sh1 = unpack_ksigns((uint8_t)(aux1 >> sh_hi));
            int sa0 = __vcmpne4((int)(sl0 & smask), 0);
            int sa2 = __vcmpne4((int)(sh0 & smask), 0);
            int sa1 = __vcmpne4((int)(sl1 & smask), 0);
            int sa3 = __vcmpne4((int)(sh1 & smask), 0);
            uint32_t a0 = (uint32_t)__vsub4((int)iq3xxs_grid[(qw      ) & 0xFFu] ^ sa0, sa0);
            uint32_t a2 = (uint32_t)__vsub4((int)iq3xxs_grid[(qw >>  8) & 0xFFu] ^ sa2, sa2);
            uint32_t a1 = (uint32_t)__vsub4((int)iq3xxs_grid[(qw >> 16) & 0xFFu] ^ sa1, sa1);
            uint32_t a3 = (uint32_t)__vsub4((int)iq3xxs_grid[(qw >> 24) & 0xFFu] ^ sa3, sa3);
            uint32_t xb0 = 0u, xb1 = 0u;
            if (gid < m) {
                const int* xq = reinterpret_cast<const int*>(xg[blk_k].qs);
                xb0 = (uint32_t)xq[gth]; xb1 = (uint32_t)xq[gth + 4];
            }
            int id0 = 0, id1 = 0, id2 = 0, id3 = 0;
            mma_m16n8k32_s8(id0, id1, id2, id3, a0, a1, a2, a3, xb0, xb1);
            float dx0 = (t0 < m) ? __low2float(x0[blk_k].ds) : 0.0f;
            float dx1 = (t1 < m) ? __low2float(x1[blk_k].ds) : 0.0f;
            acc[0] = fmaf((float)id0, dw0 * dx0, acc[0]);
            acc[1] = fmaf((float)id1, dw0 * dx1, acc[1]);
            acc[2] = fmaf((float)id2, dw1 * dx0, acc[2]);
            acc[3] = fmaf((float)id3, dw1 * dx1, acc[3]);
        }
    } else if constexpr (GTYPE == 21) {
        const Tile<21>* st = reinterpret_cast<const Tile<21>*>(base) + st_idx;
        float d0 = __half2float(st->d[gid]), d1 = __half2float(st->d[gid + 8]);
        uint32_t sc0 = st->sc[gid], sc1 = st->sc[gid + 8];
        int sh_lo = gth * 4, sh_hi = 16 + gth * 4;
        #pragma unroll 2
        for (int sub8 = 0; sub8 < 8; ++sub8) {
            int blk_k = kbx * 8 + sub8;
            float dw0 = d0 * (float)(1 + 2 * (int)((sc0 >> (sub8 * 4)) & 0x0Fu));
            float dw1 = d1 * (float)(1 + 2 * (int)((sc1 >> (sub8 * 4)) & 0x0Fu));
            uint32_t qh0 = (uint32_t)st->qh[sub8][gid], qh1 = (uint32_t)st->qh[sub8][gid + 8];
            uint32_t sg0 = st->signs[sub8][gid], sg1 = st->signs[sub8][gid + 8];
            uint32_t qw  = st->q[sub8][lane];
            int sa0 = iq_expand_sign4(sg0, sh_lo);
            int sa2 = iq_expand_sign4(sg0, sh_hi);
            int sa1 = iq_expand_sign4(sg1, sh_lo);
            int sa3 = iq_expand_sign4(sg1, sh_hi);
            uint32_t a0 = (uint32_t)__vsub4((int)iq3s_grid[((qw      ) & 0xFFu) | (((qh0 >>  gth     ) & 1u) << 8)] ^ sa0, sa0);
            uint32_t a2 = (uint32_t)__vsub4((int)iq3s_grid[((qw >>  8) & 0xFFu) | (((qh0 >> (gth + 4)) & 1u) << 8)] ^ sa2, sa2);
            uint32_t a1 = (uint32_t)__vsub4((int)iq3s_grid[((qw >> 16) & 0xFFu) | (((qh1 >>  gth     ) & 1u) << 8)] ^ sa1, sa1);
            uint32_t a3 = (uint32_t)__vsub4((int)iq3s_grid[((qw >> 24) & 0xFFu) | (((qh1 >> (gth + 4)) & 1u) << 8)] ^ sa3, sa3);
            uint32_t xb0 = 0u, xb1 = 0u;
            if (gid < m) {
                const int* xq = reinterpret_cast<const int*>(xg[blk_k].qs);
                xb0 = (uint32_t)xq[gth]; xb1 = (uint32_t)xq[gth + 4];
            }
            int id0 = 0, id1 = 0, id2 = 0, id3 = 0;
            mma_m16n8k32_s8(id0, id1, id2, id3, a0, a1, a2, a3, xb0, xb1);
            float dx0 = (t0 < m) ? __low2float(x0[blk_k].ds) : 0.0f;
            float dx1 = (t1 < m) ? __low2float(x1[blk_k].ds) : 0.0f;
            acc[0] = fmaf((float)id0, dw0 * dx0, acc[0]);
            acc[1] = fmaf((float)id1, dw0 * dx1, acc[1]);
            acc[2] = fmaf((float)id2, dw1 * dx0, acc[2]);
            acc[3] = fmaf((float)id3, dw1 * dx1, acc[3]);
        }
    }
}

__device__ __forceinline__ int block_sum(const block_q8_1& b) {
    const uint32_t* q = reinterpret_cast<const uint32_t*>(b.qs);
    int s = 0;
#pragma unroll
    for (int i = 0; i < 8; ++i) {
        const uint32_t v = q[i];
        s += (int) (int8_t) v + (int) (int8_t) (v >> 8) + (int) (int8_t) (v >> 16) + (int) (int8_t) (v >> 24);
    }
    return s;
}

/// Gate and up of every group, then SiLU(gate) * up as q8_1.  Grid: persistent blocks that share (group, 32 rows) out.
template<int TY>
__global__ void __launch_bounds__(256, 3) gu_kernel(const unsigned long long* grp_ptr, const int32_t* grp_start,
                                                    const int32_t* n_groups, const int32_t* ent_tok,
                                                    const block_q8_1* __restrict__ xq, block_q8_1* __restrict__ hq, size_t up_off) {
#if defined(__CUDA_ARCH__) && (__CUDA_ARCH__ >= 800)
    pdl_wait();
    pdl_trigger();
    const int tid = threadIdx.x, wid = tid >> 5, lane = tid & 31, gid = lane >> 2, gth = lane & 3;
    const int wid_r = wid & 1, wid_gu = (wid >> 1) & 1, wid_k = wid >> 2;
    const int t0 = 2 * gth, t1 = t0 + 1;
    __shared__ int s_tok[8];
    __shared__ float s_g[2][8][32];
    __shared__ float s_u[2][8][32];
    __shared__ int s_sum[TY == 12 ? 512 : 1];
    const int total = *n_groups * 16;
    for (int work = blockIdx.x; work < total; work += gridDim.x) {
        const int g = work >> 4, blk = work & 15, start = grp_start[g], cnt = grp_start[g + 1] - start;
        const uint8_t* base = (const uint8_t*) grp_ptr[g] + (wid_gu ? up_off : 0);
        const int st0 = (blk * 2 + wid_r) * 8;
        for (int c = 0; c < cnt; c += 8) {
            const int m = min(8, cnt - c);
            __syncthreads();
            if (tid < m) s_tok[tid] = ent_tok[start + c + tid];
            __syncthreads();
            if constexpr (TY == 12) {
                for (int i = tid; i < m * 64; i += 256) s_sum[i] = block_sum(xq[(size_t) s_tok[i >> 6] * 64 + (i & 63)]);
                __syncthreads();
            }
            const block_q8_1* xg = xq + (size_t) (gid < m ? s_tok[gid] : 0) * 64;
            const block_q8_1* x0 = xq + (size_t) (t0 < m ? s_tok[t0] : 0) * 64;
            const block_q8_1* x1 = xq + (size_t) (t1 < m ? s_tok[t1] : 0) * 64;
            float acc[4] = {0.0f, 0.0f, 0.0f, 0.0f};
#pragma unroll 1
            for (int ki = 0; ki < 4; ++ki) {
                const int kbx = wid_k * 4 + ki;
                stile_kbx_mma_1x8<TY>(base, st0 + kbx, kbx, m, lane, gid, gth, t0, t1, xg, x0, x1, s_sum, 64, acc);
            }
            float (*dst)[32] = wid_gu ? s_u[wid_k] : s_g[wid_k];
            const int r0 = wid_r * 16 + gid, r1 = r0 + 8;
            if (t0 < m) { dst[t0][r0] = acc[0]; dst[t0][r1] = acc[2]; }
            if (t1 < m) { dst[t1][r0] = acc[1]; dst[t1][r1] = acc[3]; }
            __syncthreads();
            if (wid < m) {
                const float gg = s_g[0][wid][lane] + s_g[1][wid][lane], uu = s_u[0][wid][lane] + s_u[1][wid][lane];
                const float xi = __fmul_rn(gg / (1.0f + __expf(-gg)), uu);
                float amax = fabsf(xi), sum = xi;
#pragma unroll
                for (int o = 16; o > 0; o >>= 1) {
                    amax = fmaxf(amax, __shfl_xor_sync(0xffffffffu, amax, o));
                    sum += __shfl_xor_sync(0xffffffffu, sum, o);
                }
                const float d = q8_1_finite(amax / 127.0f);
                block_q8_1* y = hq + (size_t) (start + c + wid) * 16 + blk;
                y->qs[lane] = q8_1_quant(xi, d, amax);
                if (lane == 0) y->ds = q8_1_ds(d, sum);
            }
        }
    }
#endif
}

/// Down of every group: row ent_dst[e] of `out`.  Work: (group, 64 rows).
template<int TY>
__global__ void __launch_bounds__(128) down_kernel(const unsigned long long* grp_ptr, const int32_t* grp_start,
                                                   const int32_t* n_groups, const int32_t* ent_dst,
                                                   const block_q8_1* __restrict__ hq, float* __restrict__ out, size_t down_off) {
#if defined(__CUDA_ARCH__) && (__CUDA_ARCH__ >= 800)
    pdl_wait();
    pdl_trigger();
    const int tid = threadIdx.x, wid = tid >> 5, lane = tid & 31, gid = lane >> 2, gth = lane & 3;
    const int t0 = 2 * gth, t1 = t0 + 1;
    __shared__ int s_sum[TY == 12 ? 128 : 1];
    const int total = *n_groups * 32;
    for (int work = blockIdx.x; work < total; work += gridDim.x) {
        const int g = work >> 5, tile64 = work & 31, start = grp_start[g], cnt = grp_start[g + 1] - start;
        const uint8_t* base = (const uint8_t*) grp_ptr[g] + down_off;
        const int r0 = tile64 * 64 + wid * 16 + gid, r1 = r0 + 8, st0 = (tile64 * 4 + wid) * 2;
        for (int c = 0; c < cnt; c += 8) {
            const int m = min(8, cnt - c), e = start + c;
            if constexpr (TY == 12) {
                __syncthreads();
                if (tid < m * 16) s_sum[tid] = block_sum(hq[(size_t) (e + (tid >> 4)) * 16 + (tid & 15)]);
                __syncthreads();
            }
            const block_q8_1* xg = hq + (size_t) (e + min(gid, m - 1)) * 16;
            const block_q8_1* x0 = hq + (size_t) (e + min(t0, m - 1)) * 16;
            const block_q8_1* x1 = hq + (size_t) (e + min(t1, m - 1)) * 16;
            float acc[4] = {0.0f, 0.0f, 0.0f, 0.0f};
#pragma unroll
            for (int kbx = 0; kbx < 2; ++kbx)
                stile_kbx_mma_1x8<TY>(base, st0 + kbx, kbx, m, lane, gid, gth, t0, t1, xg, x0, x1, s_sum, 16, acc);
            if (t0 < m) { float* o = out + (size_t) ent_dst[e + t0] * 2048; o[r0] = acc[0]; o[r1] = acc[2]; }
            if (t1 < m) { float* o = out + (size_t) ent_dst[e + t1] * 2048; o[r0] = acc[1]; o[r1] = acc[3]; }
        }
    }
#endif
}

}  // namespace stile
#endif
