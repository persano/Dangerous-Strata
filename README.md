# Dangerous Strata

> [!WARNING]
> **EXPERIMENTAL / BLEEDING-EDGE / NOT FULLY TESTED BUILD.**
>
> **Dangerous Strata** is an unofficial, aggressively patched, bleeding-edge community fork of [**Niko1221/Strata**](https://github.com/Niko1221/Strata).
> Its sole goal is squeezing maximum decode/prefill throughput, prefix-cache reuse, tool-calling reliability, and desktop/gaming responsiveness out of **Qwen4-35B-A3B** (with 2-pass Loop + DFlash2) and **Qwen3.8-Flash-Next** (`IQ1_M`) — combining unmerged open PRs from upstream Strata with cross-engine ideas inspired by **Basalt** and **NInfer**.
>
> - **Not officially supported or endorsed by Strata.** Please do **not** open bug reports on `Niko1221/Strata` for issues occurring on this fork.
> - **Testing scope:** Compiled and tested on **Windows 11 x64 + NVIDIA RTX 3090 (`sm_86`, 24 GB VRAM) + AMD Ryzen 7 5800X3D (AVX2, 32 GB RAM) + CUDA 13.0 / MSVC 14.44**. Other GPUs, Linux, macOS Metal, AMD HIP/ROCm, Intel SYCL, multi-GPU layer splits, and AVX-512 hosts are **not fully tested** (PR `#8428` is runtime-dispatched behind `cpu_vnni_ok()`).
> - **Branch layout:**
>   - `bleeding-edge` *(default)* — curated `sm_86` + Qwen4/Flash-Next patch stack + local patches.
>   - `main` — clean, unmodified mirror of `Niko1221/Strata@main` (currently pinned at `209be8e61`).
> - **Official stable releases:** For daily stability, installers, and full documentation, use upstream [**Niko1221/Strata**](https://github.com/Niko1221/Strata).

---

## Why This Fork Exists

Stock Strata is already fast, but on VRAM-constrained and single-GPU RTX 3090 (`sm_86`) setups running **Qwen4-35B-A3B (`UD-IQ3_XXS`)**, several major open PRs, draft-model unlocks, parser fixes, and ideas from sibling engines (**Basalt**, **NInfer**) were not yet integrated together:

- Stock Qwen4 Gaming (`~9.5 GB` VRAM, Loop 2-pass ON) ran without speculation and used a neutral uncalibrated expert profile (`65.2 tok/s` decode, `1,437 tok/s` prefill).
- Combining `sm_86` kernels (`#8341`, `#8401`, `#8473`), real Knapsack `hits/MiB` expert residency (`#8213`), **Qwen4 DFlash2 (`q4_0.pack` + `STRATA_DF2_HEAD=native` + `--draft-tap block-input`) alongside 2-pass Loop**, RMSNorm weight hoisting, Windows buffered PLE I/O (`#8456`), and frontend tool-call/prefix-cache fixes pushed:
  - **Qwen4 Gaming (`~9.5 GB` VRAM, Loop ON):** `65.2 -> 102.6 tok/s` (**+57.4%** decode), `1,437 -> 2,455 tok/s` (**+70.8%** prefill), **`16/16`** vs Stock `14/16` on auto-graded tool/intelligence eval.
  - **Qwen4 Full-VRAM 256K (`24 GB`, Loop ON):** `98.7 -> 178.0 tok/s` (**+80.3%** decode), `1,638 -> 2,617 tok/s` (**+59.8%** prefill), 100% (10,240/10,240) experts in VRAM.
  - **Qwen4 Full-VRAM Turbo (`24 GB`, Loop OFF + DFlash2):** **`301.4 tok/s`** decode (**+205.4%** vs Stock), **`3,773 tok/s`** prefill (`1.016 s` TTFT).

---

## Credits & Merged Upstream PRs

All core engine architecture and almost every optimization below comes from [**@Niko1221**](https://github.com/Niko1221) and the Strata contributors. Full credit to every PR author below:

### Merged Engine PRs (17)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [Niko1221/Strata#8341](https://github.com/Niko1221/Strata/pull/8341) | [@nentor](https://github.com/nentor) | Core `sm_86` Qwen4-35B-A3B speedups across prefill, decode, speculative drafting (incl. Qwen4 DFlash2 16-head/2-KV geometry & `--spec 7` auto-tuning), and batched serving |
| [Niko1221/Strata#8323](https://github.com/Niko1221/Strata/pull/8323) | [@unixyo](https://github.com/unixyo) | KV streaming overflow bounds, cross-variant window graph eviction, opt-in `STRATA_KV_SHORT_FAST` |
| [Niko1221/Strata#8316](https://github.com/Niko1221/Strata/pull/8316) | [@unixyo](https://github.com/unixyo) | Opt-in adaptive expert-cache tiering (`STRATA_ADAPT_SEED`, `STRATA_ADAPT_ACROSS`, `STRATA_ADAPT_SATBOOST`) |
| [Niko1221/Strata#8415](https://github.com/Niko1221/Strata/pull/8415) | [@cobra91](https://github.com/cobra91) | Auto-enable per-layer ExpertCache and 100%-resident `--serve` without `--expert-profile` |
| [Niko1221/Strata#8418](https://github.com/Niko1221/Strata/pull/8418) | [@saatvik-viniak](https://github.com/saatvik-viniak) | Opt-in `STRATA_SPLIT_PF_PER_1K_MIB` override for split-stage prefill buffer sizing |
| [Niko1221/Strata#8428](https://github.com/Niko1221/Strata/pull/8428) | [@meteorite6](https://github.com/meteorite6) | Bit-exact AVX-512 VNNI `IQ1_S`/`IQ1_M` kernels, vector-lane grid loads, and i-quant down dispatch (runtime-gated behind `cpu_vnni_ok()`, safe no-op on AVX2 CPUs, auto-active on Zen 4/5 & Ice Lake+) |
| [Niko1221/Strata#8473](https://github.com/Niko1221/Strata/pull/8473) | [@lucasezer](https://github.com/lucasezer) | INT8 prompt kernels for i-quant down projections (`IQ2_XXS`..`IQ3_S`, `IQ4_XS`) |
| [Niko1221/Strata#8456](https://github.com/Niko1221/Strata/pull/8456) | [@xxPetrouchkaxx](https://github.com/xxPetrouchkaxx) | Windows OS file-cache buffered PLE table reads (faster cold load & prompt PLE I/O) |
| [Niko1221/Strata#8435](https://github.com/Niko1221/Strata/pull/8435) | [@lgdevlop](https://github.com/lgdevlop) | Stop `--kv-grow` VRAM spills & paging stalls via elastic prompt-loan boundary |
| [Niko1221/Strata#8275](https://github.com/Niko1221/Strata/pull/8275) | [@DamirLukina88](https://github.com/DamirLukina88) | Fix `--serve` race where a `STOP` sent right after a `GEN` line could be lost |
| [Niko1221/Strata#8213](https://github.com/Niko1221/Strata/pull/8213) | [@lgdevlop](https://github.com/lgdevlop) | Knapsack (`hits/MiB`) MoE expert profiling (`make_profile.py --gguf`) for mixed-quant VRAM-capped runs |
| [Niko1221/Strata#8197](https://github.com/Niko1221/Strata/pull/8197) | [@cobra91](https://github.com/cobra91) | CUDA Looped-Qwen4-35B-A3B `loop_config` + `delta_rms_match` support in `loop_adapter.cu` |
| [Niko1221/Strata#8401](https://github.com/Niko1221/Strata/pull/8401) | [@cobra91](https://github.com/cobra91) | Fused signed IQ down projections in CUDA `q4_lite` prefill (`moe_fused_iq.cu`) |
| [Niko1221/Strata#8365](https://github.com/Niko1221/Strata/pull/8365) | [@cobra91](https://github.com/cobra91) | CUDA `IQ1_S` (19) and `IQ1_S`/`IQ1_M` (19/29) support in `STRATA_D_FMTS` |
| [Niko1221/Strata#8480](https://github.com/Niko1221/Strata/pull/8480) | [@osnoser1](https://github.com/osnoser1) | Allow `--prefill-head-alias` with `--draft dflash2` |
| [Niko1221/Strata#8159](https://github.com/Niko1221/Strata/pull/8159) | [@safzanpirani](https://github.com/safzanpirani) | Opt-in `STRATA_HC_BF16TC=1` (2.3x faster BF16 hyper-connection read on `sm_80+`) & `dense_i8_tc` shape gate |
| [Niko1221/Strata#8511](https://github.com/Niko1221/Strata/pull/8511) | [@akhtyamovpavel](https://github.com/akhtyamovpavel) | Opt-in `--qsa-photon` PHOTON-Hopfield Zero-Drop QSA residual for long-context Qwen4 (`q4_lite`) |

### Merged Frontend & Qwen4 Tool-Parser PRs (6)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [Niko1221/Strata#8249](https://github.com/Niko1221/Strata/pull/8249) | [@Xopoko](https://github.com/Xopoko) | Closing quote or backtick right before `</think>` properly ends thinking (`#8084`) |
| [Niko1221/Strata#8268](https://github.com/Niko1221/Strata/pull/8268) | [@lixius](https://github.com/lixius) | Recover duplicate `<tool_call>` openers in `OutputParser` |
| [Niko1221/Strata#8215](https://github.com/Niko1221/Strata/pull/8215) | [@DamirLukina88](https://github.com/DamirLukina88) | Enable reasoning-loop recovery for Qwen4-35B-A3B |
| [Niko1221/Strata#8464](https://github.com/Niko1221/Strata/pull/8464) | [@MarrasFederico](https://github.com/MarrasFederico) | Keep Loop enabled under aliases for known Qwen4 files |
| [Niko1221/Strata#8469](https://github.com/Niko1221/Strata/pull/8469) | [@AIandI0x1](https://github.com/AIandI0x1) | Stop Qwen4 launcher from dropping the engine's drafting flags |
| [Niko1221/Strata#8505](https://github.com/Niko1221/Strata/pull/8505) | [@57ar7up-singularity](https://github.com/57ar7up-singularity) | Preserve `ignore_merges` when loading pack tokenizers |

---

## Local Fork Patches & Cross-Engine Inspirations

In addition to merging the 23 open PRs above, **Dangerous Strata** implements targeted engine/frontend patches inspired by upstream issue discussions and sibling engines (**Basalt** and **NInfer**). Every source and author is credited below:

### Inspired by Upstream Strata Issues & Benchmarks
- **Qwen4 Cross-Session System Prompt Root Cache** — inspired by [Niko1221/Strata#7919](https://github.com/Niko1221/Strata/issues/7919) ([@CyberZenSec](https://github.com/CyberZenSec)): fixes `prompt_cache_root` skipping the real system prompt because of Qwen4's 12-token reasoning-effort turn (`1.620 s -> 0.190 s`, **8.5x faster** cold-session TTFT).
- **Loop + Speculation Opt-In & Standalone DFlash2 `head_native`** — inspired by [Niko1221/Strata#8481](https://github.com/Niko1221/Strata/issues/8481) ([@zacharyblasczyk](https://github.com/zacharyblasczyk)): adds `allow_loop_mtp` / `STRATA_LOOP_MTP=1` so Loop 2-pass can run with MTP, and allows `--draft dflash2 --draft-fallback none` with `STRATA_DF2_HEAD=native` without requiring an MTP directory or `draft_vocab.bin` (shares target's native LM head, freeing VRAM for more GPU expert slots).
- **Qwen4 `ToolMarkupHold` Retry** — inspired by [Niko1221/Strata#8112](https://github.com/Niko1221/Strata/issues/8112) ([@carry9981](https://github.com/carry9981)): arms `ToolMarkupHold` when `family == "qwen4"` so raw `<function=...>` plain-text slips trigger automatic retry.
- **Inline `<tool_call>` Rescue Inside Unclosed Thinking** — inspired by [Niko1221/Strata#8057](https://github.com/Niko1221/Strata/issues/8057) ([@shigeyumunaodai](https://github.com/shigeyumunaodai)): rescues inline mid-line tool calls when reasoning hits EOF without `</think>` while keeping normal `</think>` answers intact.
- **Streamed Tool-Call Argument Order Preservation (`STRATA_TOOL_ORDER=1`)** — inspired by [Niko1221/Strata#8394](https://github.com/Niko1221/Strata/issues/8394) ([@leokeba](https://github.com/leokeba)): flushes completed non-string parameters before opening a different parameter so SSE `tool_args` preserve exact model key order (keeping `#5493` consecutive duplicate coalescing). Prevents coding agents like OpenCode from busting the KV prefix cache on turn 2 (`0.664 s -> 0.284 s`, **2.34x faster**).

### Inspired by Basalt ([`jesdga95/basalt`](https://github.com/jesdga95/basalt))
- **Windows Gaming CPU Governor (`STRATA_CPU_GOVERNOR=1`)** — inspired by [jesdga95/basalt#878](https://github.com/jesdga95/basalt/pull/878) ([@Schumi08](https://github.com/Schumi08)): sets Strata's Windows CPU expert-pool worker threads (`pool.cpp`) to `THREAD_PRIORITY_BELOW_NORMAL` with a `50 us` spin-before-sleep cap so foreground games, Blender/CAD viewports, and desktop apps stay responsive with ~1% decode impact.
- **Opt-In Per-Phase Answer Temperature (`STRATA_ANSWER_TEMP=<float>`)** — inspired by [jesdga95/basalt#1664](https://github.com/jesdga95/basalt/issues/1664) ([@bcesarx](https://github.com/bcesarx)): switches sampling temperature/greedy mode inside `generate.cpp` the instant `</think>` is emitted (e.g., creative thinking at `temp=0.6`, deterministic answer/tool call at `temp=0.0`).

### Inspired by NInfer ([`Neroued/ninfer`](https://github.com/Neroued/ninfer))
- **CUDA RMSNorm Weight Load Hoisting** — inspired by [Neroued/ninfer#150](https://github.com/Neroued/ninfer/pull/150) ([@MichaelDementii](https://github.com/MichaelDementii)): hoists RMSNorm weight loads above warp/block reductions in `elementwise.cu` and `loop_adapter.cu` to hide memory latency while staying bitwise identical.
- **Post-Parse Missing Required Tool-Arg Validation** — inspired by [Neroued/ninfer#451](https://github.com/Neroued/ninfer/pull/451) ([@Copter64](https://github.com/Copter64)): checks parsed tool calls against JSON schema `required` fields in `frontend.py` / `server.py`, logging warnings and tracking `totals["tool_calls_missing_required"]`.

### Compatibility Fixes & Drafter Ecosystem
- **MSVC Win32 Macro Guard (`generate.cpp`):** `#undef far` / `#undef near` after `<windows.h>` to prevent `<minwindef.h>` from colliding with `#8341` on MSVC.
- **`#8323` × `#8341` Compatibility (`generate.cpp`):** passes `pos0` to `ver.prepare` at the `#8341` precapture call site.
- **DFlash2 Qwen4 Drafter:** Tested with [**RadixArk/Qwen4-35B-A3B-Dflash2**](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2) converted via `tools/dflash2_pack.py --q4_0 --q4_0-selector` and launched with `--draft dflash2 --draft-tap block-input --draft-fallback none` + `STRATA_DF2_HEAD=native`.
- **Quantizations & Models:** Credit to the **Qwen team**, **Unsloth** (`UD-IQ3_XXS`, `UD-Q4_K_XL`), and **ISTA-DASLab** (`GSQ-RCO-IQ1_M`).

---

## Opt-In Environment Switches Added/Exposed in This Fork

| Env Var / Flag | Default | Effect |
| :--- | :---: | :--- |
| `STRATA_TOOL_ORDER=1` | Off | Preserve exact model parameter key order in streamed SSE `tool_args` (`#8394`, prefix-cache safe for OpenCode) |
| `STRATA_CPU_GOVERNOR=1` | Off | Windows CPU expert-pool workers run at `BelowNormal` priority + `50 us` spin cap (Basalt `#878`) |
| `STRATA_DF2_HEAD=native` | Off | Share target's native LM head for DFlash2 (saves VRAM, no `draft_vocab.bin` needed) |
| `STRATA_ANSWER_TEMP=<float>` | Off | Switch decode temperature immediately after `</think>` token (Basalt `#1664`) |
| `STRATA_LOOP_MTP=1` | Off | Allow Qwen4 MTP alongside `--loop-adapter` (`#8481`, or `"allow_loop_mtp": true` in config) |
| `STRATA_HC_BF16TC=1` | Off | 2.3x faster BF16 hyper-connection read on `sm_80+` (`#8159`) |
| `STRATA_KV_SHORT_FAST=1` | Off | Fast short-KV resolve path (`#8323`) |
| `--qsa-photon` | Off | PHOTON-Hopfield Zero-Drop QSA residual for very long context (`#8511`; note: shrinks chunk size under tight VRAM) |

---

## Benchmarks (Windows 11, RTX 3090 24 GB `sm_86`, Ryzen 7 5800X3D, 32 GB RAM)

### Throughput (`3.8K` Code Prompt)
| Profile | Mode | Load | Prefill (`pp`) | TTFT | Decode (`tg`) | Peak VRAM |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming (`:8084`, ~9.5 GB)** | Stock `0.1.74` (Loop, no draft) | `27.1 s` | `1,437.2 tok/s` | `2.675 s` | `65.2 tok/s` | `9,516 MiB` |
| **Qwen4 Gaming (`:8084`, ~9.5 GB)** | **Dangerous Strata** (Loop + DFlash2 + Knapsack + Gov) | `24.6 s` | **`2,455.2 tok/s`** (+70.8%) | **`1.562 s`** | **`102.6 tok/s`** (+57.4%) | `9,534 MiB` |
| **Qwen4 Full-VRAM 256K (`:8085`)** | Stock `0.1.74` (Loop, no draft) | `21.1 s` | `1,637.5 tok/s` | `2.341 s` | `98.7 tok/s` | `22,774 MiB` |
| **Qwen4 Full-VRAM 256K (`:8085`)** | **Dangerous Strata** (Loop + DFlash2 + Knapsack) | `19.1 s` | **`2,616.5 tok/s`** (+59.8%) | **`1.465 s`** | **`178.0 tok/s`** (+80.3%) | `23,234 MiB` |
| **Qwen4 Full-VRAM Turbo (`:8085`)** | **Dangerous Strata** (Loop OFF + DFlash2) | `19.1 s` | **`3,773.3 tok/s`** (+130.4%) | **`1.016 s`** | **`301.4 tok/s`** (+205.4%) | `21,714 MiB` |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | Stock `0.1.70` (DFlash2) | `36.1 s` | `1,956.2 tok/s` | `1.969 s` | `70.0 tok/s` | `22,434 MiB` |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | **Dangerous Strata** (`sm_86` + DFlash2) | `33.1 s` | **`1,996.6 tok/s`** (+2.1%) | **`1.929 s`** | **`73.0 tok/s`** (+4.3%) | `22,432 MiB` |

### 16-Task Auto-Graded Tool-Calling & Intelligence Eval (Greedy `temp=0.0`)
8 tool-calling tasks (single, 3x parallel, key-order prefix cache, nested JSON arrays, XML inside string args, no-tool trap, tight-budget call, 2-turn tool synthesis) + 8 intelligence/coding tasks (Knights & Knaves logic, modular math, executed Python bugfix, executed `merge_intervals`, SQL `DENSE_RANK`, strict JSON, 4.5K dual-needle haystack, strict format constraint):

| Model / Build | VRAM | Tool (`8`) | Intel (`8`) | Total (`16`) | Avg Decode | 4.5K Needle `pp` | Turn-2 Tool TTFT |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Flash-Next Stock (`0.1.70`) | `22.4 GB` | `7/8` | `7/8` | `14/16` | `89.2 tok/s` | `1,958.5 tok/s` | `0.375 s` |
| Flash-Next **Dangerous Strata** | `22.4 GB` | **`8/8`** | `7/8` | `15/16` | `91.3 tok/s` | `1,960.0 tok/s` | `0.345 s` |
| Qwen4 Gaming Stock (`0.1.74`) | `9.5 GB` | `7/8` | `7/8` | `14/16` | `72.6 tok/s` | `1,346.1 tok/s` | `0.664 s` |
| Qwen4 Gaming **Dangerous Strata** | **`9.5 GB`** | **`8/8`** | **`8/8`** | **`16/16`** | **`93.7 tok/s`** | **`2,115.6 tok/s`** | **`0.284 s`** |

---

## Building From Source (Windows / CUDA `sm_86`)

See upstream [docs/SOURCE_INSTALL.md](docs/SOURCE_INSTALL.md) for general prerequisites. To compile targeting RTX 30-series (`sm_86`):

```bash
# Qwen4-35B-A3B engine (q4_lite geometry)
cmake -G Ninja -S engine -B build-q4-sm86 \
  -DCMAKE_BUILD_TYPE=Release \
  -DSTRATA_ENABLE_CUDA=ON \
  -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_NATIVE_EXPERTS=ON \
  -DSTRATA_PORTABLE=ON \
  -DCMAKE_CUDA_ARCHITECTURES=86 \
  -DSTRATA_GEOMETRY=q4_lite
cmake --build build-q4-sm86 --target strata -j 6

# Main / Flash-Next engine (default flash_next geometry)
cmake -G Ninja -S engine -B build-main-sm86 \
  -DCMAKE_BUILD_TYPE=Release \
  -DSTRATA_ENABLE_CUDA=ON \
  -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_NATIVE_EXPERTS=ON \
  -DSTRATA_PORTABLE=ON \
  -DCMAKE_CUDA_ARCHITECTURES=86
cmake --build build-main-sm86 --target strata -j 6
```

*(Change `-DCMAKE_CUDA_ARCHITECTURES=86` to match your GPU compute capability, e.g. `89` for RTX 40-series or `120` for RTX 50-series.)*

---

## License

MIT License — same as upstream [**Niko1221/Strata**](https://github.com/Niko1221/Strata). See [LICENSE](LICENSE).
Copyright (c) 2026 Niko1221 and the Strata contributors.
