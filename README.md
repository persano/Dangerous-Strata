# Dangerous Strata

> [!WARNING]
> **EXPERIMENTAL / BLEEDING-EDGE / NOT FULLY TESTED BUILD.**
>
> **Dangerous Strata** is an unofficial, aggressively patched, bleeding-edge personal fork of [**Niko1221/Strata**](https://github.com/Niko1221/Strata).
> Its sole goal is squeezing maximum decode/prefill throughput, prefix-cache reuse, tool-calling reliability, and desktop/gaming responsiveness out of **Qwen4-35B-A3B** (with **2-pass Loop + DFlash2**) and **Qwen3.8-Flash-Next** (`IQ1_M`) — combining **32 merged open upstream PRs**, **20 `sm_86` commits ported from [alesha-pro/Strata](https://github.com/alesha-pro/Strata)** (SuffixDrafter v5, 64-row verify windows, batched GDN), and **3 Loop/engine fixes**, with cross-engine ideas inspired by **Basalt** and **NInfer**, plus an experimental **Windows Intel Arc / Lunar Lake SYCL** port.
>
> - **Not officially supported or endorsed by Strata.** Please do **not** open bug reports on `Niko1221/Strata` for issues occurring on this fork.
> - **Testing scope:** Compiled and verified on **Windows 11 x64 + NVIDIA RTX 3090 (`sm_86`, 24 GB VRAM) + AMD Ryzen 7 5800X3D (AVX2, 32 GB RAM) + CUDA 13.5.37 / cuBLAS 13.10.0.20 / MSVC 14.44**. Other NVIDIA architectures (Turing `sm_75` via `#8467`, Ada/Blackwell), AVX-512 CPUs (Zen 5 / Ice Lake+ via `#8428`/`#8515`/`#8526`), Windows Intel Arc / Lunar Lake SYCL (`#4712`/`#7862`), Linux, macOS Metal, and AMD HIP have **not been fully tested on hardware by me**.
> - **Branch layout:**
>   - `bleeding-edge` *(default)* — curated `sm_86` + Turing + AVX-512 + Windows Intel SYCL + Qwen4/Flash-Next patch stack + local patches, synced to upstream **`v0.2.29`** (`3c18849d1`), with nentor's `#8778` sm_86 kernels, runtime LoRA (`--lora`), and my SYCL/TUI fixes (`#8920`, `#8930`, `#9008`) on top.
>   - `main` — clean, unmodified mirror of `Niko1221/Strata@main` (`209be8e61`, not moved).
>   - `backup/bleeding-edge-pre0176` — the previous `bleeding-edge` on the `0.1.75` base, kept for comparison.
> - **Official stable releases:** For daily stability, installers, and full documentation, use upstream [**Niko1221/Strata**](https://github.com/Niko1221/Strata).

---

## Why This Fork Exists

Stock Strata is already fast, but on VRAM-constrained and single-GPU RTX 3090 (`sm_86`) setups running **Qwen4-35B-A3B (`UD-IQ3_XXS`)**, major open PRs, draft-model unlocks, parser fixes, and sibling-engine ideas (**Basalt**, **NInfer**) were not yet integrated together:

- Stock Qwen4 Gaming (`~9.5 GB` VRAM, Loop 2-pass ON) ran without speculation and used an uncalibrated neutral expert profile (`65.2 tok/s` decode, `1,437 tok/s` prefill).
- Combining `sm_86` kernels (`#8341`, `#8517`, `#8401`, `#8473`, `#8159`, `#8516`), real Knapsack `hits/MiB` expert residency (`#8213`), **Qwen4 DFlash2 (`q4_0.pack` + `STRATA_DF2_HEAD=native` + `--draft-tap block-input`) running WITH 2-pass Loop ON** (plus a Loop OFF Turbo option), `STRATA_HC_BF16TC=1` + `STRATA_KV_SHORT_FAST=1`, RMSNorm weight hoisting, Windows buffered PLE I/O (`#8456`), **CUDA 13.5.37**, and frontend tool-call/prefix-cache fixes pushed:
  - **Qwen4 Gaming (`:8084`, 64K, ~9.7 GB VRAM, Loop ON + DFlash2 + Knapsack + HC/KV + CPU Gov):** `65.2 -> 118.4 tok/s` (**+81.6%** decode), `1,437 -> 2,470 tok/s` (**+71.9%** prefill), **`16/16`** vs Stock `14/16` on auto-graded tool/intelligence eval (zero quality regression).
  - **Qwen4 Full-VRAM (`:8085`, 256K, 24 GB VRAM, Loop ON + DFlash2 + Knapsack + HC/KV):** `98.7 -> 181.7 tok/s` (**+84.1%** decode), `1,638 -> 2,621 tok/s` (**+60.1%** prefill), 100% (`10,240/10,240`) experts in VRAM.
  - **Qwen4 Full-VRAM Turbo (`:8085`, 256K, 24 GB VRAM, Loop OFF + DFlash2 + Knapsack + HC/KV):** **`297.6 tok/s`** decode (**+201.5%** vs Stock Full), **`3,563 tok/s`** prefill (`1.076 s` TTFT).
  - **Flash-Next `IQ1_M` (`:8080`, 256K, 24 GB VRAM, DFlash2 + HC/KV, NO Gov):** `70.0 -> 77.8 tok/s` (**+11.1%** decode), `15/16` vs Stock `14/16` tool/intel eval.

- **Wave A+B (alesha-pro ports + 64-row windows + tuning flags), measured A/B against the previous binary on the same harness:** code-edit decode **+30%** (`~550 -> ~714 tok/s`, Turbo), plain decode **+3-5%**, cold prefill **+1-7%**, about **250 MiB more VRAM** (the 64-row verify buffers), still **`16/16`** on Full, Turbo and Gaming. Every test, including the ideas I rejected, is in **[docs/DANGEROUS_STRATA_FINDINGS.md](docs/DANGEROUS_STRATA_FINDINGS.md)**.

- **Upstream `0.1.77` and `#8778` (2026-12-08):** merged upstream `0.1.77` (flat on its own) and nentor's `#8778` sm_86 kernel switches; with its six switches on, Turbo decode is **+2.8%** (281 -> 289 tok/s) and cold prefill +2.3%, with Turbo 16/16 on the 16-task eval. `#8804` adds prefill but costs about 1% decode, so it stays off. Details in findings §14c.
- **Rebased onto upstream `0.1.76` (2026-12-07):** the maintainer closed `#8341` because upstream `#8211` (engine `0.1.76`) covers it, so I rebuilt the stack on `0.1.76`. Measured against the previous `bleeding-edge` binary on the same harness (Turbo, `UD-IQ3_XXS`): code-edit decode **+22%** (`~700 -> ~852 tok/s`), cold prefill **+4.6%**, decode in the 16-task eval **+5.3%** (`239.7 -> 252.3 tok/s`) with the same **`16/16`**, Gaming plain decode up (`~116 -> ~128-130 tok/s`, noisy). Turbo plain decode first came out **-2%** (`281 -> 275 tok/s`); porting `#8517`'s IQ3 SWAR sign negation on top brought it back to `~286 tok/s` and the 16-task eval to `260.9 tok/s` (findings §14). The upstream drafter now defaults to causal attention on `q4_lite`, which I measured at -4.7%, so my configs set `STRATA_DF2_ATTN_MODE=noncausal`.
- **Gaming reserve cut from 15 GB to 9 GB (2026-12-07):** Gaming now keeps about 8.2 GiB of VRAM free instead of 14.3 GiB, so far more experts sit on the GPU: decode **+60%** (`121 -> 194 tok/s`), code-edit **+140%** (`~303 -> ~728 tok/s`), cold prefill **+18%**, still **`16/16`**. Flash-Next stays on the pre-`0.1.76` build, which is 7% faster (findings §14a).

*(Note: **Both** Loop ON and Loop OFF Qwen4 profiles use **DFlash2 + Knapsack + HC/KV + CUDA 13.5** — you do **not** lose DFlash2 by keeping Loop ON. Loop + MTP is also unlocked via `allow_loop_mtp` / `STRATA_LOOP_MTP=1`, though Loop + DFlash2 beat Loop + MTP by `+33.5%` while using `208 MiB` less VRAM.)*

---

## Credits & Merged Upstream PRs (35 Merged + 1 Windows SYCL Port)

> **On the `0.1.76` base:** upstream already contains `#8341` (via `#8211`), `#8365`, `#8401`, `#8415`, `#8467` and `#8480`; `#7862` is superseded by upstream's own SYCL work; `#8323` is dropped (its `STRATA_KV_SHORT_FAST` showed no gain, `280.1` vs `280.9 tok/s`); `#8517` is carried as its IQ3 SWAR sign negation only (upstream has its own sub-16/sub-8 kernels). Every other PR below is merged on the branch.

All core engine architecture and almost every optimization below comes from [**@Niko1221**](https://github.com/Niko1221) and the Strata contributors. Full credit to every author below (sorted by PR number):

### Merged Engine PRs (27)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [Niko1221/Strata#8159](https://github.com/Niko1221/Strata/pull/8159) | [@safzanpirani](https://github.com/safzanpirani) | Opt-in `STRATA_HC_BF16TC=1` (2.3x faster BF16 hyper-connection read on `sm_80+`) & `dense_i8_tc` shape gate |
| [Niko1221/Strata#8197](https://github.com/Niko1221/Strata/pull/8197) | [@cobra91](https://github.com/cobra91) | CUDA Looped-Qwen4-35B-A3B `loop_config` + `delta_rms_match` support in `loop_adapter.cu` |
| [Niko1221/Strata#8213](https://github.com/Niko1221/Strata/pull/8213) | [@lgdevlop](https://github.com/lgdevlop) | Knapsack (`hits/MiB`) MoE expert profiling (`make_profile.py --gguf`) for mixed-quant VRAM-capped runs |
| [Niko1221/Strata#8275](https://github.com/Niko1221/Strata/pull/8275) | [@DamirLukina88](https://github.com/DamirLukina88) | Fix `--serve` race where a `STOP` sent right after a `GEN` line could be lost |
| [Niko1221/Strata#8316](https://github.com/Niko1221/Strata/pull/8316) | [@unixyo](https://github.com/unixyo) | Opt-in adaptive expert-cache tiering (`STRATA_ADAPT_SEED`, `STRATA_ADAPT_ACROSS`, `STRATA_ADAPT_SATBOOST`) |
| [Niko1221/Strata#8323](https://github.com/Niko1221/Strata/pull/8323) | [@unixyo](https://github.com/unixyo) | KV streaming overflow bounds, cross-variant window graph eviction, opt-in `STRATA_KV_SHORT_FAST` |
| [Niko1221/Strata#8341](https://github.com/Niko1221/Strata/pull/8341) | [@nentor](https://github.com/nentor) | Core `sm_86` Qwen4-35B-A3B speedups across prefill, decode, speculative drafting (incl. Qwen4 DFlash2 16-head/2-KV geometry & `--spec 7` auto-tuning), and batched serving |
| [Niko1221/Strata#8365](https://github.com/Niko1221/Strata/pull/8365) | [@cobra91](https://github.com/cobra91) | CUDA `IQ1_S` (19) and `IQ1_S`/`IQ1_M` (19/29) support in `STRATA_D_FMTS` |
| [Niko1221/Strata#8401](https://github.com/Niko1221/Strata/pull/8401) | [@cobra91](https://github.com/cobra91) | Fused signed IQ down projections in CUDA `q4_lite` prefill (`moe_fused_iq.cu`) |
| [Niko1221/Strata#8415](https://github.com/Niko1221/Strata/pull/8415) | [@cobra91](https://github.com/cobra91) | Auto-enable per-layer ExpertCache and 100%-resident `--serve` without `--expert-profile` |
| [Niko1221/Strata#8418](https://github.com/Niko1221/Strata/pull/8418) | [@saatvik-viniak](https://github.com/saatvik-viniak) | Opt-in `STRATA_SPLIT_PF_PER_1K_MIB` override for split-stage prefill buffer sizing |
| [Niko1221/Strata#8428](https://github.com/Niko1221/Strata/pull/8428) | [@meteorite6](https://github.com/meteorite6) | Bit-exact AVX-512 VNNI `IQ1_S`/`IQ1_M` kernels, vector-lane grid loads, and i-quant down dispatch (runtime-gated via `cpu_vnni_ok()`, safe no-op on AVX2) |
| [Niko1221/Strata#8435](https://github.com/Niko1221/Strata/pull/8435) | [@lgdevlop](https://github.com/lgdevlop) | Stop `--kv-grow` VRAM spills & paging stalls via elastic prompt-loan boundary |
| [Niko1221/Strata#8456](https://github.com/Niko1221/Strata/pull/8456) | [@xxPetrouchkaxx](https://github.com/xxPetrouchkaxx) | Windows OS file-cache buffered PLE table reads (faster cold load & prompt PLE I/O) |
| [Niko1221/Strata#8467](https://github.com/Niko1221/Strata/pull/8467) | [@MarrasFederico](https://github.com/MarrasFederico) | Fit Qwen4 GDN chunk tiles in **Turing (`sm_75`)** shared memory (fixes RTX 20-series / RTX 2060 Max-Q) |
| [Niko1221/Strata#8473](https://github.com/Niko1221/Strata/pull/8473) | [@lucasezer](https://github.com/lucasezer) | INT8 prompt kernels for i-quant down projections (`IQ2_XXS`..`IQ3_S`, `IQ4_XS`) |
| [Niko1221/Strata#8480](https://github.com/Niko1221/Strata/pull/8480) | [@osnoser1](https://github.com/osnoser1) | Allow `--prefill-head-alias` with `--draft dflash2` |
| [Niko1221/Strata#8500](https://github.com/Niko1221/Strata/pull/8500) | [@DamirLukina88](https://github.com/DamirLukina88) | `q4lite serve`: a `STOP` inside an MTP window keeps the conversation reusable |
| [Niko1221/Strata#8511](https://github.com/Niko1221/Strata/pull/8511) | [@akhtyamovpavel](https://github.com/akhtyamovpavel) | Opt-in `--qsa-photon` PHOTON-Hopfield Zero-Drop QSA residual for long-context Qwen4 (`q4_lite`) |
| [Niko1221/Strata#8515](https://github.com/Niko1221/Strata/pull/8515) | [@osnoser1](https://github.com/osnoser1) | Bit-exact AVX-512 `iq512x_rows` for `nt=1` `IQ2`/`IQ3` gate/up without Intel-only gather gate (unlocks AMD Zen 5 AVX-512) |
| [Niko1221/Strata#8516](https://github.com/Niko1221/Strata/pull/8516) | [@osnoser1](https://github.com/osnoser1) | Enable `STRATA_SELECT_LONG` multi-CTA top-k and DX block scores on all CUDA builds |
| [Niko1221/Strata#8517](https://github.com/Niko1221/Strata/pull/8517) | [@osnoser1](https://github.com/osnoser1) | CUDA SWAR sign negation for `IQ3_S`/`IQ3_XXS` + bit-exact sub-16/sub-8 Qwen4 kernels (`n_embd=2048, n_ff=512`) |
| [Niko1221/Strata#8518](https://github.com/Niko1221/Strata/pull/8518) | [@osnoser1](https://github.com/osnoser1) | CUDA fused `IQ1_M` gate/up prefill kernel and `cp.async` weight staging for `IQ1_M`/`IQ2_*` |
| [Niko1221/Strata#8526](https://github.com/Niko1221/Strata/pull/8526) | [@osnoser1](https://github.com/osnoser1) | `cpu/iq_avx512`: vector `tab16_u32` for `IQ3`, `VPOPCNTDQ` signs for `nt>=2`, 2-row `dot_rows_x` |
| [Niko1221/Strata#8528](https://github.com/Niko1221/Strata/pull/8528) | [@osnoser1](https://github.com/osnoser1) | Apply `fuse_head_gr` in `mix_q8` branch and deduplicate MTP `Q8_1` quantization |
| [Niko1221/Strata#8570](https://github.com/Niko1221/Strata/pull/8570) | [@syiol](https://github.com/syiol) | Fix native expert dispatch in fused multi-slot MTP drafting |
| [Niko1221/Strata#8603](https://github.com/Niko1221/Strata/pull/8603) | [@MoFaye](https://github.com/MoFaye) | `IQ4_XS` S27 gate/up, opt-in `STRATA_Q4_GU_RPW`, skip the dead SwiGLU store |

### Merged Frontend & Qwen4 Tool-Parser PRs (6)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [Niko1221/Strata#8215](https://github.com/Niko1221/Strata/pull/8215) | [@DamirLukina88](https://github.com/DamirLukina88) | Enable reasoning-loop recovery for Qwen4-35B-A3B |
| [Niko1221/Strata#8249](https://github.com/Niko1221/Strata/pull/8249) | [@Xopoko](https://github.com/Xopoko) | Closing quote or backtick right before `</think>` properly ends thinking (`#8084`) |
| [Niko1221/Strata#8268](https://github.com/Niko1221/Strata/pull/8268) | [@lixius](https://github.com/lixius) | Recover duplicate `<tool_call>` openers in `OutputParser` |
| [Niko1221/Strata#8464](https://github.com/Niko1221/Strata/pull/8464) | [@MarrasFederico](https://github.com/MarrasFederico) | Keep Loop enabled under aliases for known Qwen4 files |
| [Niko1221/Strata#8469](https://github.com/Niko1221/Strata/pull/8469) | [@AIandI0x1](https://github.com/AIandI0x1) | Stop Qwen4 launcher from dropping the engine's drafting flags |
| [Niko1221/Strata#8505](https://github.com/Niko1221/Strata/pull/8505) | [@57ar7up-singularity](https://github.com/57ar7up-singularity) | Preserve `ignore_merges` when loading pack tokenizers |

### Experimental Windows Intel Arc / Integrated GPU SYCL Port (2 Merged + 1 Ported)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [Niko1221/Strata#4712](https://github.com/Niko1221/Strata/pull/4712) | [@yangweijie](https://github.com/yangweijie) | Ported Windows Intel Arc & integrated Arc iGPU (`Lunar Lake 140V` / `Panther Lake B390`) shared-memory DXGI budget (`gpu_shared_memory_budget_intel` + `available_physical_memory`), `spin_waits_must_complete` anti-crash guard, Win32 oneMKL linking, and MSVC `<minwindef.h>`/`<rpcndr.h>` macro guards (`OUT`/`small`). *(Note: `#3729` by [@sashebalchev](https://github.com/sashebalchev) for `ext_oneapi_is_integrated_gpu` is already present in `engine/sycl/include/dpct/device.hpp`.)* |
| [Niko1221/Strata#7862](https://github.com/Niko1221/Strata/pull/7862) | [@iamkrazee](https://github.com/iamkrazee) | Parameterize SYCL QSA merge head count for Qwen4 (`q4_lite`) & support `format=native` MTP experts (merged cleanly) |
| [Niko1221/Strata#8484](https://github.com/Niko1221/Strata/pull/8484) | [@Archmonger](https://github.com/Archmonger) | SYCL DFlash2 geometry parameterized so the Qwen4 `q4_lite` drafter loads on Intel GPUs (not compiled on my build PC) |

### Ported From [alesha-pro/Strata](https://github.com/alesha-pro/Strata) (Wave A, 20 Commits)
Cherry-picked from [@alesha-pro](https://github.com/alesha-pro)'s `sm_86` fork. Authors kept in `git log`; [@RustingStudio](https://github.com/RustingStudio) pointed me to it and verified the idea.
| Commit(s) | Author | What It Brings |
| :--- | :--- | :--- |
| `8d35fe53a`, `f3599b20b` | [@alesha-pro](https://github.com/alesha-pro) | SuffixDrafter v5 (6-gram + cursor + shadow) and lazy JSON/diff shadow drafter (ports `#8308`) — the code-edit speedup |
| `bddccd5ba`, `3a0f1a97b`, `7b71e0be5` | [@alesha-pro](https://github.com/alesha-pro) | Batched GDN QFUSE (`#8311`), BV=8 1-warp GDN verify (`#8312`), self-commit QFUSE, `STRATA_GDN_SPLIT`, `STRATA_BATCH_WIN_MAX` |
| `ca0d47b4e`, `68df29d16` | [@alesha-pro](https://github.com/alesha-pro) | `w2_3090` / `q4_lite` GR down/mid/up kernels; DFlash2 skip of empty attention chunks (0-ULP) |
| `ad23d47ba`, `0fae8c24a` | [@RubenTorney](https://github.com/RubenTorney) | `sm_86` 80+ SM interleaved MMVQ tables + multi-row Q8_0; `prompt_attn_i8v3` for `G <= 8` |
| `b9e223772` | [@zacharyblasczyk](https://github.com/zacharyblasczyk) | Zero-borrow owned-chunk prefill fast path when 100% of experts are resident |
| `22e2cc22d`, `41951ef93`, `5732111f7`, `ad0f6e6fb`, `e26e72c17`, `a0f3de527`, `bade0677a`, `e3d393def`, `680deabee`, `39d9c09e0` | [@alesha-pro](https://github.com/alesha-pro) (`#8344` by [@nentor](https://github.com/nentor)) | `STRATA_MOE_SH9` kernels, GSQ-RCO `IQ2_*` down kernels, QSA prompt-attention and split rules, DFlash2 pack preservation, PLE residual guard, Jinja2 `< 3.1` filter fallback |

### Wave D Fixes
| Commit | Author | What It Brings |
| :--- | :--- | :--- |
| `0a38b1dc2` | Alex Iordanescu (alesha-pro PR16) | Loop adapter: upload GDN LoRAs in the GGUF's value-head order (per-projection LoRA format; the shipped dual-coda Loop file is unaffected — bit-identical logits) |
| `3351f14cb` | me (from alesha-pro PR1) | Prefill: pass the qkv width (`g.ssm_conv_channels`) as the `kGdnQkv` LoRA stride (refined in `42ea5c48c`) |
| `5c4e16bfb` | [@Cid-oe](https://github.com/Cid-oe) ([Niko1221/Strata#8536](https://github.com/Niko1221/Strata/pull/8536)) | Fix `-h/--help` SIGSEGV via `fputs` in `usage()` |
| `286369f47` | me | MSVC `/STACK:16777216` so 64-row verify windows don't overflow the 1 MiB main stack (`0xC00000FD`) |

---

## Local Fork Patches & Cross-Engine Inspirations

### Inspired by Upstream Strata Issues & Benchmarks
- **Qwen4 Cross-Session System Prompt Root Cache** — inspired by [Niko1221/Strata#7919](https://github.com/Niko1221/Strata/issues/7919) ([@CyberZenSec](https://github.com/CyberZenSec)): skips Qwen4's 12-token reasoning-effort turn in `prompt_cache_root` (`1.620 s -> 0.190 s`, **8.5x faster** cold-session TTFT).
- **Inline `<tool_call>` Rescue Inside Unclosed Thinking** — inspired by [Niko1221/Strata#8057](https://github.com/Niko1221/Strata/issues/8057) ([@shigeyumunaodai](https://github.com/shigeyumunaodai)): rescues inline tool calls on unclosed EOF without breaking `</think>` answers.
- **Qwen4 `ToolMarkupHold` Retry** — inspired by [Niko1221/Strata#8112](https://github.com/Niko1221/Strata/issues/8112) ([@carry9981](https://github.com/carry9981)): arms `ToolMarkupHold` when `family == "qwen4"`.
- **Streamed Tool-Call Argument Order Preservation (`STRATA_TOOL_ORDER=1`)** — inspired by [Niko1221/Strata#8394](https://github.com/Niko1221/Strata/issues/8394) ([@leokeba](https://github.com/leokeba)): preserves exact model parameter key order in SSE `tool_args` while keeping `#5493` consecutive duplicate coalescing (`0.664 s -> 0.284 s` Turn-2 cache hit).
- **Loop + Speculation Opt-In & Standalone DFlash2 `head_native`** — inspired by [Niko1221/Strata#8481](https://github.com/Niko1221/Strata/issues/8481) ([@zacharyblasczyk](https://github.com/zacharyblasczyk)): adds `allow_loop_mtp` / `STRATA_LOOP_MTP=1` and lets `--draft dflash2 --draft-fallback none` with `STRATA_DF2_HEAD=native` start standalone without an MTP folder or `draft_vocab.bin`.

### Inspired by Basalt ([`jesdga95/basalt`](https://github.com/jesdga95/basalt))
- **Windows Gaming CPU Governor (`STRATA_CPU_GOVERNOR=1`)** — inspired by [jesdga95/basalt#878](https://github.com/jesdga95/basalt/pull/878) ([@Schumi08](https://github.com/Schumi08)): sets Windows CPU expert-pool worker threads (`pool.cpp`) to `THREAD_PRIORITY_BELOW_NORMAL` + `50 us` spin cap. Proposed upstream as [#8557](https://github.com/Niko1221/Strata/issues/8557).
- **Opt-In Per-Phase Answer Temperature (`STRATA_ANSWER_TEMP=<float>`)** — inspired by [jesdga95/basalt#1664](https://github.com/jesdga95/basalt/issues/1664) ([@bcesarx](https://github.com/bcesarx)): switches decode temperature immediately after `</think>`.

### Inspired by NInfer ([`Neroued/ninfer`](https://github.com/Neroued/ninfer))
- **CUDA RMSNorm Weight Load Hoisting** — inspired by [Neroued/ninfer#150](https://github.com/Neroued/ninfer/pull/150) ([@MichaelDementii](https://github.com/MichaelDementii)): hoists RMSNorm weight loads above reductions in `elementwise.cu` & `loop_adapter.cu` (bitwise identical).
- **Post-Parse Missing Required Tool-Arg Validation** — inspired by [Neroued/ninfer#451](https://github.com/Neroued/ninfer/pull/451) ([@Copter64](https://github.com/Copter64)): flags tool calls omitting schema-`required` keys (`totals["tool_calls_missing_required"]` + log warning).

### Compatibility Fixes & Model Ecosystem Credit
- Merge/MSVC compatibility fixes: `#undef far`/`near` after `<windows.h>` (`generate.cpp`), `#8323` × `#8341` `ver.prepare(pos0)`, `#8517` × `#8365` `IqGridWords`, `#8528` × `#8341` `mtp.cpp`, and `#8526` × `#8428` `iq_avx512.cpp`.
- [**RadixArk/Qwen4-35B-A3B-Dflash2**](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2) speculative block drafter (packed via `tools/dflash2_pack.py --q4_0 --q4_0-selector`, run with `--draft-tap block-input` + `STRATA_DF2_HEAD=native`).
- **Qwen**, **Unsloth** (`UD-IQ3_XXS`, `UD-Q4_K_XL`), and **ISTA-DASLab** (`GSQ-RCO-IQ1_M`).

---

## Environment Switches (Raw Binary Defaults vs My Active Setup Flags)

| Env Var / Flag | Source | Raw Binary Default | Effect |
| :--- | :---: | :---: | :--- |
| `STRATA_TOOL_ORDER=1` | Fork (`#8394`) | Off | Preserve exact model parameter key order in streamed SSE `tool_args` (prefix-cache safe for OpenCode) |
| `STRATA_DF2_HEAD=native` | Upstream + Fork | Off | Share target's native LM head for DFlash2 (saves VRAM; fork allows standalone start without `draft_vocab.bin`) |
| `STRATA_HC_BF16TC=1` | PR `#8159` | Off | 2.3x faster BF16 hyper-connection read on `sm_80+` (RTX 30/40/50; do **not** set on Turing `sm_75`) |
| `STRATA_CPU_GOVERNOR=1` | Fork (Basalt `#878`) | Off | Windows CPU expert-pool workers run at `BelowNormal` priority + `50 us` spin cap |
| `STRATA_RESIDENT_HEADROOM_GIB` | Upstream | `4` (GiB) | Extra RAM headroom for `--resident-experts`; set to `5` on 32 GB Windows PCs to prevent `pinned-memory-exhausted` |
| `STRATA_LOOP_MTP=1` | Fork (`#8481`) | Off | Allow Qwen4 MTP alongside `--loop-adapter` (superseded by faster Loop + DFlash2) |
| `STRATA_ANSWER_TEMP=<float>` | Fork (Basalt `#1664`) | Off | Switch decode temperature right after `</think>` |
| `--spec 7` | Upstream | `4` in my old configs | 7-draft DFlash2 window; required on 64-row builds (replaces the old `STRATA_DF2_SPEC7=1`, which `0.1.76` no longer reads) |
| `STRATA_DF2_ATTN_MODE=noncausal` | Upstream | `causal` on `q4_lite` | Non-causal drafter attention; the causal default cost `-4.7%` decode on my 3090 |
| `STRATA_MOE_SH9=1` | alesha-pro + `#8778` | On | SH9 MoE kernels; before `#8778` they cost `~3%` on `UD-IQ3_XXS`, after `#8778`'s rework `SH9=1` wins, so I turn them on |
| `STRATA_Q8_V70`, `STRATA_MMVQ_IL_86Q`, `STRATA_ATTN_PF`, `STRATA_HC_Q8_UP32`, `STRATA_UC_SWZ` | PR `#8778` | Off | Opt-in bit-exact `sm_86` kernel switches (+2.8% decode, +2.3% cold prefill on `UD-IQ3_XXS`) |
| `STRATA_GDN_SPLIT=16` | alesha-pro (`#8311`) | Auto | Batched GDN QFUSE group split |
| `--lookup-max-t 64` | Upstream | `16` | Let SuffixDrafter fill the 64-row verify window (needs a `-DSTRATA_WINDOW_MAX_T=64` build) |
| `--qsa-photon` | PR `#8511` | Off | PHOTON-Hopfield Zero-Drop QSA residual for >64K long context (shrinks chunk size under tight VRAM) |
| `idle_unload_s` (server config) / `--idle-unload` | Upstream | Off | Unload the model after N idle seconds and give the VRAM back (Gaming: 10.4 GB -> 1.7 GB after 60 s; the next request waits about 39 s for the reload) |
| `reasoning_loop_recovery` (server config) | Upstream | Off | `stop` or `recover` when the thinking repeats itself (checked every 512 tokens) |

### Exact Flags Active on My RTX 3090 Setup
- **Qwen4 Gaming (`:8084`, 64K, 9 GB reserve, Loop ON + DFlash2 + Knapsack):**
  - **ON:** `STRATA_DF2_HEAD=native`, `STRATA_TOOL_ORDER=1`, `STRATA_HC_BF16TC=1`, `STRATA_CPU_GOVERNOR=1`, Knapsack profile (`expert-profile-q4-knapsack-loop.bin`), `--draft-tap block-input --spec 7 --draft-conf 0.5`, Wave A tuning (`STRATA_DF2_ATTN_MODE=noncausal`, `STRATA_GDN_SPLIT=16`, `--lookup-max-t 64`), and the six `#8778` switches (`STRATA_MOE_SH9=1`, `STRATA_Q8_V70=1`, `STRATA_MMVQ_IL_86Q=1`, `STRATA_ATTN_PF=1`, `STRATA_HC_Q8_UP32=1`, `STRATA_UC_SWZ=1`).
- **Qwen4 Full-VRAM (`:8085`, 256K, Loop ON + DFlash2 + Knapsack):**
  - **ON:** `STRATA_DF2_HEAD=native`, `STRATA_TOOL_ORDER=1`, `STRATA_HC_BF16TC=1`, Knapsack profile, `--draft-tap block-input --spec 7 --draft-conf 0.35`, Wave A tuning, and the six `#8778` switches.
  - **OFF:** `STRATA_CPU_GOVERNOR` (100% of all `10,240/10,240` experts sit in 24 GB VRAM, so the CPU expert pool does zero decode work).
- **Qwen4 Full-VRAM Turbo (`:8085`, 256K, Loop OFF + DFlash2 + Knapsack):**
  - **ON:** Exact same flags, Knapsack profile, Wave A tuning, and `#8778` switches as Full-VRAM, with Loop 2-pass disabled for ~289 tok/s plain decode and ~882 tok/s code-edit bursts.
- **Flash-Next `IQ1_M` (`:8080`, 256K, DFlash2):**
  - **ON:** `STRATA_L3_PF=1`, `STRATA_TOOL_ORDER=1`, `STRATA_HC_BF16TC=1`, `STRATA_SPEC_FIXED=1`, `STRATA_RESIDENT_HEADROOM_GIB=5`, upstream calibrated `expert-profile-coder.bin`.
  - **OFF (important!):** `STRATA_CPU_GOVERNOR` — Flash-Next runs `48%` of experts on CPU across 48 layers; enabling the `50 us` spin-cap governor cost `-15.1%` decode (`76.2 -> 64.7 tok/s`), so keep it **OFF** on Flash-Next.
- **Kept opt-in across all profiles:** `STRATA_ANSWER_TEMP` (lets OpenCode/client control temperature; measured on Turbo: no accuracy or answer-speed gain, findings §13a), `reasoning_loop_recovery` (measured: no gain, and `"stop"` would cut correct answers, §13a), `--qsa-photon` (measured `-25%` prefill on Gaming due to `4096 -> 2048` chunk shrink), `STRATA_LOOP_MTP=1` (Loop + DFlash2 is faster and uses less VRAM).

---

## Benchmarks (Windows 11, RTX 3090 24 GB `sm_86` @ 250 W, Ryzen 7 5800X3D AVX2, 32 GB RAM, CUDA `13.5.37`)

### Current Status — All Shipped Profiles (2026-12-09, `v0.2.29` + `#8778`, 250 W)
Measured back to back on an idle PC with the same harness (`Run-BaselineAB.py` 3x 3.8K "LRU cache with TTL expiry" code decode, 2x code-edit decode, 2x ~11.4K cold prefill + `Run-QualityEval.py` 8-tool / 8-intel 16-task eval). `0` JSON errors and `0` leaked XML across all rows.

| Profile | Build & Active Stack | Decode (`tg`) | Code-Edit Decode | Cold Prefill (`pp`) | Peak VRAM | 16-Task Eval (Tool / Intel) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming (`:8084`, 64K, 15 GB reserve)** | Stock `0.1.74` · Loop ON · No Draft *(historical baseline)* | `65.2 tok/s` | — | `1,437.2 tok/s` | `9,516 MiB` | `14/16` (`7/8` · `7/8`) |
| **Qwen4 Gaming (`:8084`, 64K, 9 GB reserve)** | **Dangerous Strata** `v0.2.29` · Loop ON · DFlash2 · `#8778` · Gov ON | **`194.4 tok/s`** | **`720.1 tok/s`** | **`2,947.9 tok/s`** | `15,374 MiB` | **`16/16`** (`8/8` · `8/8`) |
| **Qwen4 Full-VRAM (`:8085`, 256K)** | Stock `0.1.74` · Loop ON · No Draft *(historical baseline)* | `98.7 tok/s` | — | `1,637.5 tok/s` | `22,774 MiB` | — |
| **Qwen4 Full-VRAM (`:8085`, 256K)** | **Dangerous Strata** `v0.2.29` · Loop ON · DFlash2 · `#8778` · Gov OFF | **`195.3 tok/s`** | **`741.8 tok/s`** | **`3,001.5 tok/s`** | `22,564 MiB` | **`16/16`** (`8/8` · `8/8`) |
| **Qwen4 Full-VRAM Turbo (`:8085`, 256K)** | **Dangerous Strata** `v0.2.29` · Loop OFF · DFlash2 · `#8778` · Gov OFF | **`289.2 tok/s`** | **`882.1 tok/s`** | **`4,460.6 tok/s`** | `21,324 MiB` | **`16/16`** (`8/8` · `8/8`) |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | Stock `0.1.70` · DFlash2 *(historical baseline)* | `70.0 tok/s` | — | `1,956.2 tok/s` | `22,434 MiB` | `14/16` (`7/8` · `7/8`) |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | **Dangerous Strata** `v0.2.29` · DFlash2 · `SPEC_FIXED=1` · Headroom 5 GiB · Gov OFF | **`105.5 tok/s`** | **`161.4 tok/s`** | **`2,171.6 tok/s`** | `22,034 MiB` | **`15/16`** (`8/8` · `7/8`) |

*(Note: During the 250 W Turbo run, `nvidia-smi` recorded median `1,395 MHz` SM clock, `9,501 MHz` memory clock, `247.8 W` power draw, and `SwPowerCap` only — no thermal throttling. Earlier `1,437–3,563 tok/s` throughput-table runs used a different 3.8K "Code only." prompt where DFlash2 accepted ~81% of drafts vs ~70% on the LRU prompt above.)*

### Wave A+B A/B (`3.8K` code prompt + code-edit probe, same harness, Turbo, Loop OFF)
The table above used a different 3.8K prompt (ending "Code only.", where DFlash2 accepts ~81% of drafts), so its decode numbers are higher and not comparable with this table. This one uses the "LRU cache with TTL expiry" prompt (~70% acceptance) and runs every binary on it back to back. On this prompt the old binary did 271–275 tok/s, not 297.6. Full detail in [docs/DANGEROUS_STRATA_FINDINGS.md](docs/DANGEROUS_STRATA_FINDINGS.md).

| Build | Flags | Decode | Code-Edit Decode | Cold Prefill | VRAM |
| :--- | :--- | :---: | :---: | :---: | :---: |
| Before Wave A (16-row) | — | `271.0–275.0 tok/s` | `545.5–553.1 tok/s` | `3,576–3,797 tok/s` | `21.2–22.1 GB` |
| Wave A+B, 64-row | none | `252.7 tok/s` | `582.8 tok/s` | `3,830 tok/s` | `21.2 GB` |
| **Wave A+B, 64-row (shipped)** | `SPEC7=1` · `SH9=0` · `GDN_SPLIT=16` · `--lookup-max-t 64` | **`282.0–285.4 tok/s`** | **`707.7–721.5 tok/s`** | **`3,822–3,887 tok/s`** | `21.4 GB` |

Gaming (`:8084`) on the shipped build: `193–194 tok/s` decode, `725–730 tok/s` code-edit, `2,975–2,980 tok/s` cold prefill with the 9 GB reserve (`16.1 GB` VRAM); with the old 15 GB reserve it was `118.3–119.3`, `304–313` and `2,585 tok/s`.

### Runtime LoRA Adapters (`--lora`, 2026-12-08)
`--lora FILE` / `--lora-scaled FILE:SCALE` load a llama.cpp-format LoRA GGUF at start-up and apply it at run time on
`attn_q`, `attn_k`, `attn_v`, `attn_output` and the output head, in prefill, decode, verify, DFlash2 and Loop. The base
weights stay untouched. `tools/peft_lora_to_gguf.py` converts a PEFT adapter (`q/k/v/o_proj`, `lm_head`). Based on
[#3267](https://github.com/Niko1221/Strata/pull/3267) (agrogov) and rik150188's `lora-qwen4` branch; I added the q/k/v
targets, the converter and the serve passthrough. Decode is the median of three runs of the "LRU cache with TTL expiry" 3.8K prompt, the same prompt as the Wave A+B
table above (not the throughput table's prompt), drafting as in each config:

| Config | Before (current engine) | LoRA engine, no `--lora` | LoRA engine, adapter at scale 0 | Adapter on |
| :--- | :---: | :---: | :---: | :---: |
| Turbo | `289.1 tok/s` | `289.2 tok/s` | `282.4 tok/s` (`287.4` without, same run), output byte-identical | `301.7 tok/s` |
| Full (Loop) | `191.5 tok/s` | `192.3 tok/s` | — | `183.1 tok/s` |
| Gaming (Loop) | `197.1 / 197.3 tok/s` | `197.6 / 197.1 tok/s`, output byte-identical | — | `189.1 / 187.2 tok/s` |

Without `--lora` the engine produces the same tokens at the same speed. Loading the adapter costs 26 MiB of VRAM and
about 2% decode; with it on, the drafter acceptance changes with the text, so that column is not a pure speed figure.
16-task eval with the test adapter: Turbo 15/16 → 16/16, Gaming 16/16 → 16/16, Full 15/16 → 16/16, average decode
-3% to -6%, no JSON errors or leaked XML. Runtime LoRA matches an offline-merged copy of the weights (top-1 agreement
1.000, logit distance 3-11x below the base-vs-merged distance on every projection).

### 16-Task Auto-Graded Tool-Calling & Intelligence Eval (Greedy `temp=0.0`)
8 tool-calling tasks (single, 3x parallel, key-order prefix cache, nested JSON arrays, XML in strings, no-tool trap, tight budget, 2-turn synthesis) + 8 intelligence/coding tasks (Knights & Knaves logic, modular math, executed Python bugfix, executed `merge_intervals`, SQL `DENSE_RANK`, strict JSON, 4.5K dual-needle haystack, strict format constraint). `0` JSON parse errors and `0` leaked XML across all rows:

| Model & Build | Peak VRAM | Tool (`8`) | Intel (`8`) | Total (`16`) | Avg Decode | 4.5K Needle `pp` | Turn-2 Tool TTFT |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming** · Stock `0.1.74` (15 GB reserve) | `9.5 GB` | `7/8` | `7/8` | `14/16` | `72.6 tok/s` | `1,346.1 tok/s` | `0.664 s` |
| **Qwen4 Gaming** · **Dangerous Strata** `v0.2.29` (9 GB reserve, Loop ON) | `15.0 GB` | **`8/8`** | **`8/8`** | **`16/16`** | **`154.7 tok/s`** | **`2,495.8 tok/s`** | **`0.221 s`** |
| **Qwen4 Full-VRAM** · **Dangerous Strata** `v0.2.29` (Loop ON) | `22.0 GB` | **`8/8`** | **`8/8`** | **`16/16`** | **`164.2 tok/s`** | **`2,621.6 tok/s`** | **`0.198 s`** |
| **Qwen4 Full-VRAM Turbo** · **Dangerous Strata** `v0.2.29` (Loop OFF) | `20.8 GB` | **`8/8`** | **`8/8`** | **`16/16`** | **`263.8 tok/s`** | **`4,047.0 tok/s`** | **`0.149 s`** |
| **Flash-Next `IQ1_M`** · Stock `0.1.70` | `22.4 GB` | `7/8` | `7/8` | `14/16` | `89.2 tok/s` | `1,958.5 tok/s` | `0.375 s` |
| **Flash-Next `IQ1_M`** · **Dangerous Strata** `v0.2.29` (`SPEC_FIXED=1`) | `21.5 GB` | **`8/8`** | `7/8` | **`15/16`** | **`98.8 tok/s`** | **`2,009.6 tok/s`** | **`0.356 s`** |

### Laptop SYCL Benchmarks (Windows 11, Intel Core Ultra 7 258V, Arc 140V iGPU, 32 GB Unified RAM)
Measured on my Lunar Lake laptop (SYCL `v0.2.29` with my `#8639` PLE-gather fix, `#8920` discrete-only B60 MTP Q8 cache fix, and `#8930` SYCL Qwen4 DFlash2 TUI fix):

| Setup | 6-Task Harness | 16-Task Eval (Tool / Intel) | RAM Used (Free) | Prefill (`t2pp` / 4.5K Needle) | Decode (`t1` / `t2` / `t4` · 16-Task Avg) | Draft Accept |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Upstream `v0.2.29` + `#8639` · `UD-IQ3_XXS` MTP** *(before `#8920`)* | `6/6` | — | — | `314.9 tok/s` | `24.5 / 20.0 / 24.0 tok/s` | `28%` |
| **`bleeding-edge` (`v0.2.29` + `#8920`) · `UD-IQ3_XXS` MTP** | `6/6` | — | — | `323.2 tok/s` | `34.4 / 29.9 / 34.0 tok/s` | `58%` |
| **`sycl-live` · `UD-IQ3_XXS` (32K, DFlash2)** | `6/6` | `15/16` (`7/8` · `8/8`) | `20.1 GB` (`3.4 GB`) | `315.8–318.7` / `315.3 tok/s` | `41.7 / 36.1 / 43.4` · `37.5 tok/s` | `76%` |
| **`bleeding-edge` (`build-sycl-fork`) · `UD-IQ2_XXS` (64K, DFlash2 + BF16 KV ring, daily default)** | **`6/6`** | **`16/16`** (**`8/8`** · **`8/8`**) | **`14.2 GB`** (**`11.5–11.9 GB`**) | **`270.6–310.3`** / **`312.0 tok/s`** | **`40.9 / 38.0 / 42.1`** · **`37.1–38.0 tok/s`** | **`77%`** |

*(Upgrading the laptop to `bleeding-edge` `terminal/` (`STRATA_TOOL_ORDER=1`) turned `T3_key_order_cache` green (`1.18 s` turn-2 TTFT), bringing the Arc 140V SYCL build to **`16/16`** (`8/8` tool, `8/8` intel, `0` JSON errors, `0` leaked XML) — matching the RTX 3090 CUDA build. The `bleeding-edge` SYCL engine also adds **external LoRA** (`--lora` / `--lora-scaled` for GDN `ssm_out`, QSA `attn_q/k/v/o`, `output.weight`, and MTP/DFlash2 draft heads; verified `6/6` with `opencode-lora.gguf` at `26.3 MiB` VRAM / `~1.5–3%` decode overhead and exact base-length match at `scale=0`) and a **DFlash2 BF16 KV ring** (`20.2 MiB`, `-50%` ring VRAM & bandwidth, `+2.9%` to `+4.0%` decode on `T2`/`T3`/`T4`, opt-out via `STRATA_DF2_KV_BF16=0`). Tested on Intel driver `32.0.101.9175` with Shared GPU Memory Override at ~70% / `22 GB` — the older `32.0.101.6042` driver lacks `ext_intel_free_memory` and fails at startup. In Rounds 15 and 17 I A/B-tested hidden SYCL opt-ins (`GR_*`, `GDN_STATE_COMMIT=1`, `EXPERT_STAGE=1`, `DMA_BATCH=2`, `MIRROR_ADAPT=1`, `--spec 6/7`, `SYCL_IQ2_XXS_I8=1`, `GU_XXS_PACKED=1`, `B60_DECODE_LAYOUT=1`); none beat default `--spec 4` cleanly, so I leave them off.)*

---

## Building From Source

### NVIDIA CUDA (Windows — RTX 3090 `sm_86`, Turing `sm_75`, etc.)
See upstream [docs/SOURCE_INSTALL.md](docs/SOURCE_INSTALL.md) for general prerequisites. Tested with CUDA `13.5.37` + MSVC `14.44`:

```bash
# Qwen4-35B-A3B engine (q4_lite geometry; change 86 -> 75 for Turing RTX 20-series, 89 for RTX 40, 120 for RTX 50)
# -DSTRATA_WINDOW_MAX_T=64: 64-row verify windows (+360 MiB VRAM). Drop it on 6-8 GB cards to keep the 16-row default.
cmake -G Ninja -S engine -B build-q4-sm86 \
  -DCMAKE_BUILD_TYPE=Release -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_NATIVE_EXPERTS=ON -DSTRATA_PORTABLE=ON -DCMAKE_CUDA_ARCHITECTURES=86 \
  -DSTRATA_GEOMETRY=q4_lite -DSTRATA_WINDOW_MAX_T=64
cmake --build build-q4-sm86 --target strata -j 6

# Main / Flash-Next engine (default flash_next geometry)
cmake -G Ninja -S engine -B build-main-sm86 \
  -DCMAKE_BUILD_TYPE=Release -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_NATIVE_EXPERTS=ON -DSTRATA_PORTABLE=ON -DCMAKE_CUDA_ARCHITECTURES=86
cmake --build build-main-sm86 --target strata -j 6
```

### Experimental Windows Intel Arc / Lunar Lake (`Core Ultra 258V` / Arc 140V) SYCL Build
Requires **Intel oneAPI DPC++ (`icx`/`icpx` 2026.1+)** + VS 2022 Build Tools (`STRATA_SYCL_NO_ONEMKL=ON` is default on Windows, so oneMKL is optional):

```bat
cmake -G Ninja -S engine/sycl -B build-q4-sycl-lnl ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=icx -DCMAKE_CXX_COMPILER=icpx ^
  -DSTRATA_GEOMETRY=q4_lite -DSTRATA_SYCL_NO_ONEMKL=ON -DSTRATA_SYCL_PARITY=OFF ^
  -DSTRATA_SYCL_AOT=lnl
cmake --build build-q4-sycl-lnl --target strata -j 4
```
Mandatory Windows SYCL runtime env vars (`#5914`, `#4698`, `#4712`):
`SYCL_UR_USE_LEVEL_ZERO_V2=0`, `STRATA_VERIFY_NO_HOST=1` (with this branch's PLE fix; `0` on builds without it), `STRATA_UMA_HEADROOM_GIB=6`, `ZES_ENABLE_SYSMAN=1`. On Xe2 (Arc 140V) also set `STRATA_PF_XMX=2` and `STRATA_WINDOW_SYNC=0`.

Three SYCL fixes found and tested on an Arc 140V laptop are in this branch: the PLE rows are now gathered during decode when `STRATA_VERIFY_NO_HOST=1` runs with experts in the host mirror (before, output turned to garbage after about 15 tokens), Windows `icx` gets `/fp:precise` (it ignored `-fp-model=precise` and built device code with fast math), and the SYCL `DirectFile` / `PleReader` take the `os_cache` parameter from `#8456` (they did not compile). On that laptop the SYCL build decodes about as fast as llama.cpp Vulkan with the native MTP layer but prefills about half as fast; details in [`docs/DANGEROUS_STRATA_FINDINGS.md`](docs/DANGEROUS_STRATA_FINDINGS.md) §13. The first two fixes are proposed upstream as [#8639](https://github.com/Niko1221/Strata/pull/8639). The branch also carries upstream [#8633](https://github.com/Niko1221/Strata/pull/8633) by [@PixelDroid19](https://github.com/PixelDroid19): plain SYCL decode without a drafter runs one token per round instead of two with an empty draft (not compiled here).

A second laptop round (§13b, the laptop agent's numbers) passed 3 of its 4 gates with the SYCL build: 6/6 tasks, 310.8 tok/s prefill on a 4.5K prompt (`STRATA_PF_XMX=2` gave +70%), short-prompt TTFT 1.45–2.48 s. It missed the 4 GB free-RAM gate (2.46 GB), so llama.cpp Vulkan stays that laptop's daily driver. The smaller UD-IQ3_XXS model was refused because the SYCL decode kernels had no IQ3_S down projection; the branch `sycl-iq3s-down` adds it (added, unverified on hardware) (the laptop agent's numbers below until Round 5).

Rounds 3-5 (§13c) built that branch on the laptop. With UD-IQ3_XXS, the native MTP layer and suffix-draft 4, the SYCL build passed all four gates: 6/6, 311.7 tok/s prefill, 34.2 / 30.8 tok/s decode against Vulkan's 29.0 / 25.1, and about 4 GB free RAM instead of 0.05. It is now that laptop's Strata launcher on `:8084`, with Vulkan kept as the fallback. Upstream `0.1.76` needs one include in `kv_stream.hpp` to compile for SYCL, and the SYCL `native_expert_parity` test needed `ggml_cpu_init()` (its 1e33 errors were the test, not the kernels). Branch `sycl-iq3s-down-0176` carries both fixes; I built it and ran parity and a 4-run A/B on the laptop over SSH: 0 parity failures and the same speed as the shipped build.

---

## License

MIT License — same as upstream [**Niko1221/Strata**](https://github.com/Niko1221/Strata). See [LICENSE](LICENSE).
Copyright (c) 2026 Niko1221 and the Strata contributors.
