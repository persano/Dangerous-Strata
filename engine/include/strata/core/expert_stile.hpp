// include/strata/core/expert_stile.hpp - STRATA_EXPERT_STILE=1 (opt-in): the resident experts in 16-row tiles.  The
// decode window's tile kernels and the prompt path's fused kernels read them; a prompt layer on another path first gets
// its rows back.
#pragma once

#include "strata/core/expert_cache.hpp"
#include "strata/kernels/cpu/expert_layout.hpp"
#include "strata/kernels/iq_kernels.hpp"

#include <string>

namespace strata::core::stile {

/// The cache that holds every expert of the model (set once, after its first fill), or null: the switch is off.
inline ExpertCache* cache = nullptr;

/// Whether layer `l` has kernels for tiles.
inline bool supported(int64_t l) {
    const auto& lay = kernels::cpu::expert_layout();
    if (!lay.native || l < 0 || l >= lay.n_layers) return false;
    const auto& f = lay.fmt[(size_t) l];
    return !f.had_gu && !f.had_d && kernels::expert_stile_supported(f.gu_type, f.d_type, f.n_embd, f.n_ff);
}
/// Whether the decode window finds layer `l`'s experts in tiles.
inline bool on(int64_t l) { return cache != nullptr && supported(l); }

/// ExpertCache::Tiler: 1 = queued on stream 0, 0 = the layer stays in rows, -1 = an error.
inline int convert(int64_t l, const unsigned long long* slots, int n, bool to_tiles) {
    if (!supported(l)) return 0;
    const auto& f = kernels::cpu::expert_layout().fmt[(size_t) l];
    const auto L = kernels::native_expert_layout(f.gu_type, f.d_type, f.n_embd, f.n_ff);
    std::vector<unsigned long long> down(slots, slots + n);
    for (auto& p : down) p += L.down_off;
    return kernels::expert_stile_convert(L, slots, slots, L.up_off, down.data(), n, to_tiles, nullptr) ? 1 : -1;
}

/// Before a decode window (tiles), or before a prompt path that has no reader for tiles (rows).  Cheap when nothing changed.
inline bool want(bool tiles, std::string& err) { return cache == nullptr || cache->arrange(tiles, err); }

/// Whether the blob at device address `p` is a slot in tiles.
inline bool tiled(const void* p) { return cache != nullptr && cache->tiled(p); }
/// The prompt path takes [p, p + bytes) of the arena for its own buffers.
inline void lend(const void* p, uint64_t bytes) { if (cache != nullptr) cache->lend(p, bytes); }

/// After the first fill, before any window is captured.  Every expert must have a slot: a CPU miss reads the host's GGUF rows.
inline bool arm(ExpertCache& c) {
    const auto& lay = kernels::cpu::expert_layout();
    if (!lay.native || c.slots() < lay.n_layers * lay.n_expert) return false;
    bool any = false;
    for (int64_t l = 0; l < lay.n_layers; ++l) any = any || supported(l);
    if (!any) return false;
    c.set_tiler(&convert);
    cache = &c;
    return true;
}

}  // namespace strata::core::stile
