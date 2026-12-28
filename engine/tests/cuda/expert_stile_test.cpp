// expert_stile_test - STRATA_EXPERT_STILE (strata/core/expert_stile.hpp): random experts in GGUF rows and in 16-row tiles.
//   1. rows to tiles, in place, and back gives the same bytes;
//   2. the prompt path's fused kernels give the same bits from both, with the two layouts mixed in one batch;
//   3. the decode window's grouped kernels agree to rounding: they add the parts of a row in another order, and an activation
//      between two int8 steps can land on the other one (about 1e-4 of the output).
// Exit 77 without an sm_80+ device, or when the compiled geometry has no tile kernels.
#include "strata/kernels/iq_kernels.hpp"
#include "strata/prefill/moe_fused_iq.hpp"

#include <cuda_runtime.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <vector>

using namespace strata::kernels;
namespace fused = strata::prefill::fused;

namespace {
constexpr int N = fused::kMoeEmbd, FF = fused::kMoeFF, NE = 24, K = 8;

void ck(cudaError_t e, int line) {
    if (e == cudaSuccess) return;
    std::printf("cuda: %s (line %d)\n", cudaGetErrorString(e), line);
    std::exit(1);
}
#define CK(x) ck((x), __LINE__)

template <class T> T* dev(size_t n) {
    void* p = nullptr;
    CK(cudaMalloc(&p, n * sizeof(T)));
    CK(cudaMemset(p, 0, n * sizeof(T)));
    return (T*) p;
}
template <class T> T* dev(const std::vector<T>& v) {
    T* p = dev<T>(v.size());
    CK(cudaMemcpy(p, v.data(), v.size() * sizeof(T), cudaMemcpyHostToDevice));
    return p;
}
template <class T> std::vector<T> host(const T* p, size_t n) {
    std::vector<T> v(n);
    CK(cudaMemcpy(v.data(), p, n * sizeof(T), cudaMemcpyDeviceToHost));
    return v;
}

// random blocks, each with a normal fp16 scale of a few 1e-4 at its start (Q4_K: the minimum's scale after it)
void fill(uint8_t* m, int type, size_t bytes, std::mt19937& rng) {
    const size_t bs = type == 23 ? 136 : type == 12 ? 144 : type == 18 ? 98 : 110;
    for (size_t i = 0; i < bytes; ++i) m[i] = (uint8_t) rng();
    for (size_t b = 0; b < bytes; b += bs)
        for (int k = 0; k < (type == 12 ? 2 : 1); ++k) {
            const uint16_t h = (uint16_t) ((3 << 10) | (rng() & 1023));
            std::memcpy(m + b + 2 * k, &h, 2);
        }
}

int run_pair(int gu, int dt) {
    const NativeExpertLayout L = native_expert_layout(gu, dt, N, FF);
    NativeExpertLayout S = L;
    S.stile = true;
    std::mt19937 rng(11);
    const size_t stride = (L.bytes + 255) / 256 * 256;
    std::vector<uint8_t> blob(stride * NE);
    for (int e = 0; e < NE; ++e) {
        fill(blob.data() + stride * e, gu, L.down_off, rng);
        fill(blob.data() + stride * e + L.down_off, dt, L.d_row * N, rng);
    }
    uint8_t *rows = dev(blob), *tiles = dev(blob);
    std::vector<unsigned long long> pr(NE), pt(NE), dn(NE);
    for (int e = 0; e < NE; ++e) {
        pr[e] = (unsigned long long) (rows + stride * e);
        pt[e] = (unsigned long long) (tiles + stride * e);
        dn[e] = pt[e] + L.down_off;
    }
    int bad = 0;
    auto say = [&](const char* what, bool ok, double v = 0) {
        std::printf("types %d / %d: %-48s %s %.2e\n", gu, dt, what, ok ? "ok  " : "FAIL", v);
        bad += !ok;
    };

    // 1.
    if (!expert_stile_convert(L, pt.data(), pt.data(), L.up_off, dn.data(), NE, true, nullptr)) return 1;
    CK(cudaDeviceSynchronize());
    say("the tiles are another order of the bytes", std::memcmp(host(tiles, blob.size()).data(), blob.data(), blob.size()) != 0);
    if (!expert_stile_convert(L, pt.data(), pt.data(), L.up_off, dn.data(), NE, false, nullptr)) return 1;
    CK(cudaDeviceSynchronize());
    say("back to rows: the same bytes", std::memcmp(host(tiles, blob.size()).data(), blob.data(), blob.size()) == 0);
    if (!expert_stile_convert(L, pt.data(), pt.data(), L.up_off, dn.data(), NE, true, nullptr)) return 1;
    CK(cudaDeviceSynchronize());

    std::normal_distribution<float> nd;
    auto routes = [&](int T) {   // K different experts a token, the first ones more often
        std::vector<int32_t> id;
        for (int t = 0; t < T; ++t) {
            std::vector<int32_t> cur;
            while ((int) cur.size() < K) {
                const int32_t e = (int32_t) ((rng() % NE) * (rng() % 4 ? 1.0 : 0.3));
                if (std::find(cur.begin(), cur.end(), e) == cur.end()) cur.push_back(e);
            }
            id.insert(id.end(), cur.begin(), cur.end());
        }
        return id;
    };
    auto input = [&](int T) {
        std::vector<float> x((size_t) T * N);
        for (auto& v : x) v = nd(rng);
        return x;
    };

    // 2.
    if (fused::available() && fused::native_supported(gu, dt)) {
        for (int T : {3, 70, 600}) {
            const int64_t R = (int64_t) T * K;
            float* x = dev(input(T));
            int32_t *ids = dev(routes(T)), *slot = dev<int32_t>(R), *src = dev<int32_t>(R);
            uint8_t *xa = dev<uint8_t>(fused::act_bytes(T, N)), *ha = dev<uint8_t>(std::max<size_t>(fused::act_bytes(R, FF), R * FF * 2)),
                    *scratch = dev<uint8_t>(fused::group_bytes(R, NE));
            float* out = dev<float>(R * N);
            const fused::NativeGeom g{gu, dt, L.gu_row, L.d_row, L.up_off, L.down_off};
            fused::quantize_act_native(x, T, N, xa, nullptr);
            fused::group(ids, R, K, NE, scratch, slot, src, nullptr);
            std::vector<float> got[3];
            for (int w = 0; w < 3; ++w) {   // rows; tiles; every third expert in rows
                CK(cudaMemset(out, 0, R * N * 4));
                for (int e0 = 0; e0 < NE; e0 += fused::kMaxBatch) {
                    fused::Batch b;
                    b.e0 = e0;
                    b.e1 = std::min(NE, e0 + fused::kMaxBatch);
                    for (int e = b.e0; e < b.e1; ++e)
                        b.blob[e - b.e0] = w == 0 || (w == 2 && e % 3 == 0) ? (const uint8_t*) pr[e] : (const uint8_t*) pt[e] + 2;   // bit 1: in tiles
                    fused::experts_native(b, g, NE, R, scratch, xa, src, ha, out, nullptr);
                }
                CK(cudaDeviceSynchronize());
                got[w] = host(out, R * N);
            }
            double mag = 0;
            for (float v : got[0]) mag += std::fabs(v);
            const std::string at = ", " + std::to_string(T) + " tokens";
            say(("prompt: numbers to compare" + at).c_str(), std::isfinite(mag) && mag > 0, mag);
            say(("prompt: tiles, the same bits" + at).c_str(), std::memcmp(got[0].data(), got[1].data(), R * N * 4) == 0);
            say(("prompt: mixed, the same bits" + at).c_str(), std::memcmp(got[0].data(), got[2].data(), R * N * 4) == 0);
            for (void* p : {(void*) x, (void*) ids, (void*) slot, (void*) src, (void*) xa, (void*) ha, (void*) scratch, (void*) out}) CK(cudaFree(p));
        }
    } else std::printf("types %d / %d: no fused prompt kernels here\n", gu, dt);

    // 3.
    for (int T : {1, 2, 5, 8, 16, 32}) {
        const int R = T * K;
        const std::vector<int32_t> id = routes(T);
        std::vector<unsigned long long> gr, gt;
        std::vector<int32_t> start{0}, dst, tok;
        for (int e = 0; e < NE; ++e) {
            for (int r = 0; r < R; ++r) if (id[r] == e) { dst.push_back(r); tok.push_back(r / K); }
            if ((int) dst.size() == start.back()) continue;
            start.push_back((int32_t) dst.size());
            gr.push_back(pr[e]); gt.push_back(pt[e]);
        }
        float *x = dev(input(T)), *out = dev<float>((size_t) R * N);
        uint8_t *xq = dev<uint8_t>((size_t) T * (N / 32) * 36), *scratch = dev<uint8_t>(native_expert_scratch_bytes(R, FF));
        unsigned long long *g1 = dev(gr), *g2 = dev(gt);
        int32_t *ds = dev(start), *dd = dev(dst), *dk = dev(tok), *n = dev(std::vector<int32_t>{(int32_t) gr.size()});
        quantize_q8_1_rows(x, T, N, xq, nullptr);
        std::vector<float> got[2];
        for (int w = 0; w < 2; ++w) {
            native_expert_grouped(w ? S : L, w ? g2 : g1, ds, n, dd, dk, R, R, xq, scratch, out, nullptr, 0);
            CK(cudaDeviceSynchronize());
            got[w] = host(out, (size_t) R * N);
        }
        double num = 0, den = 0;
        for (size_t i = 0; i < got[0].size(); ++i) {
            num += ((double) got[0][i] - got[1][i]) * ((double) got[0][i] - got[1][i]);
            den += (double) got[0][i] * got[0][i];
        }
        const double err = std::sqrt(num / den);
        say(("window of " + std::to_string(T) + ": relative difference").c_str(), den > 0 && err < 2e-3, err);
        for (void* p : {(void*) x, (void*) out, (void*) xq, (void*) scratch, (void*) g1, (void*) g2, (void*) ds, (void*) dd, (void*) dk, (void*) n}) CK(cudaFree(p));
    }
    CK(cudaFree(rows));
    CK(cudaFree(tiles));
    return bad;
}
}  // namespace

int main() {
#if defined(_WIN32)
    _putenv_s("STRATA_EXPERT_STILE", "1");
#else
    setenv("STRATA_EXPERT_STILE", "1", 1);
#endif
    int devs = 0, major = 0;
    if (cudaGetDeviceCount(&devs) != cudaSuccess || devs == 0) return 77;
    CK(cudaDeviceGetAttribute(&major, cudaDevAttrComputeCapabilityMajor, 0));
    if (major < 8) return 77;
    int ran = 0, bad = 0;
    for (int gu : {23, 12, 18, 21})        // IQ4_XS, Q4_K, IQ3_XXS, IQ3_S
        for (int dt : {23, 12, 18, 21})
            if (expert_stile_supported(gu, dt, N, FF)) { ++ran; bad += run_pair(gu, dt); }
    if (ran == 0) { std::printf("SKIP: no tile kernels at %d x %d\n", N, FF); return 77; }
    std::printf("%d pairs, %d failures\n", ran, bad);
    return bad != 0;
}
