# Dangerous Strata — External PR Ledger & Credits

This file tracks every external PR, fork port, and cross-engine inspiration carried by **Dangerous Strata** (`bleeding-edge`), separating **external PRs already closed/absorbed into upstream `Niko1221/Strata@main`** from **external PRs still open upstream**.

All core engine architecture and almost every optimization below comes from [**@Niko1221**](https://github.com/Niko1221) and the Strata contributors. Full credit to every author below.

---

## Upstream Sync Timeline

*(Engine versions come from `engine/CMakeLists.txt`; product/app release versions come from `terminal/strata_cli/__init__.py`.)*

| Date | Upstream Engine | App Release | Notes |
| :--- | :---: | :---: | :--- |
| `2026-12-06` | `0.1.75` (`209be8e61`) | `v0.2.28` | Initial `bleeding-edge` stack (32 open PRs + `alesha-pro` Wave A + local patches). Kept as `backup/bleeding-edge-pre0176`. |
| `2026-12-07` | `0.1.76` | `v0.2.28` | Rebased onto engine `0.1.76`; absorbed the first mainline wave (`#8211`/`#8341`, `#8365`, `#8401`, `#8415`, `#8467`, `#8480`, `#8275`, `#8464`, `#8469`, `#8473`). Dropped `#8323` (`STRATA_KV_SHORT_FAST` flat). |
| `2026-12-08` | `0.1.77` | `v0.2.29` | Synced engine `0.1.77`, added `#8778` `sm_86` kernel switches and runtime LoRA (`#3267` + `agrogov#4` + `rik150188#1`). |
| `2026-12-09` | `0.1.78` (`3c18849d1`) | `v0.2.29` | Synced engine `0.1.78` (`#8873` + upstream SYCL/Windows/kernel wave); added my SYCL/TUI PRs (`#8639`, `#8920`, `#8930`, `#9008`, `#9075`), ported external LoRA to SYCL, and merged Wave E+E2 CUDA PRs (`#9067`..`#9095`) + Stager CPU governor (`2ec7e3210` / `f880b1a70`) + SYCL Xe2 SIMD16 (`967a4b967`). |

---

## External PRs Closed / Absorbed Into Upstream Mainline (19)

These external PRs were merged into Dangerous Strata early and subsequently closed/absorbed into `Niko1221/Strata@main` (checked against GitHub on `2026-12-09`):

| PR | Author | Merged Into Fork (Engine) | Closed Upstream | Synced in Fork (Engine) | What It Brought |
| :--- | :--- | :---: | :---: | :---: | :--- |
| [#4712](https://github.com/Niko1221/Strata/pull/4712) | [@yangweijie](https://github.com/yangweijie) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | Windows Intel Arc / iGPU shared-memory DXGI budget, `spin_waits_must_complete`, Win32 MSVC guards. |
| [#8159](https://github.com/Niko1221/Strata/pull/8159) | [@safzanpirani](https://github.com/safzanpirani) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | Opt-in `STRATA_HC_BF16TC=1` (2.3x faster BF16 HC read on `sm_80+`) & `dense_i8_tc` shape gate. |
| [#8275](https://github.com/Niko1221/Strata/pull/8275) | [@DamirLukina88](https://github.com/DamirLukina88) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Fix `--serve` race where a `STOP` right after `GEN` could be lost. |
| [#8316](https://github.com/Niko1221/Strata/pull/8316) | [@unixyo](https://github.com/unixyo) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | Opt-in adaptive expert-cache tiering (`STRATA_ADAPT_SEED`, `ACROSS`, `SATBOOST`). |
| [#8323](https://github.com/Niko1221/Strata/pull/8323) | [@unixyo](https://github.com/unixyo) | `0.1.75` (2026-12-06) | `2026-12-08` | Dropped on `0.1.76` | `STRATA_KV_SHORT_FAST` (measured flat: `280.1` vs `280.9 tok/s`). |
| [#8341](https://github.com/Niko1221/Strata/pull/8341) | [@nentor](https://github.com/nentor) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Core `sm_86` Qwen4 speedups (covered upstream by `#8211`). |
| [#8365](https://github.com/Niko1221/Strata/pull/8365) | [@cobra91](https://github.com/cobra91) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | CUDA `IQ1_S`/`IQ1_M` in `STRATA_D_FMTS`. |
| [#8401](https://github.com/Niko1221/Strata/pull/8401) | [@cobra91](https://github.com/cobra91) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Fused signed IQ down projections (`moe_fused_iq.cu`). |
| [#8415](https://github.com/Niko1221/Strata/pull/8415) | [@cobra91](https://github.com/cobra91) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Auto-enable per-layer ExpertCache without `--expert-profile`. |
| [#8456](https://github.com/Niko1221/Strata/pull/8456) | [@xxPetrouchkaxx](https://github.com/xxPetrouchkaxx) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | Windows OS file-cache buffered PLE table reads. |
| [#8464](https://github.com/Niko1221/Strata/pull/8464) | [@MarrasFederico](https://github.com/MarrasFederico) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Keep Loop enabled under aliases for known Qwen4 files. |
| [#8467](https://github.com/Niko1221/Strata/pull/8467) | [@MarrasFederico](https://github.com/MarrasFederico) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Fit Qwen4 GDN chunk tiles in Turing (`sm_75`) shared memory. |
| [#8469](https://github.com/Niko1221/Strata/pull/8469) | [@AIandI0x1](https://github.com/AIandI0x1) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Stop Qwen4 launcher from dropping engine drafting flags. |
| [#8473](https://github.com/Niko1221/Strata/pull/8473) | [@lucasezer](https://github.com/lucasezer) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | INT8 prompt kernels for i-quant down projections (`IQ2_XXS`..`IQ3_S`, `IQ4_XS`). |
| [#8480](https://github.com/Niko1221/Strata/pull/8480) | [@osnoser1](https://github.com/osnoser1) | `0.1.75` (2026-12-06) | `2026-12-07` | `0.1.76` (2026-12-07) | Allow `--prefill-head-alias` with `--draft dflash2`. |
| [#8484](https://github.com/Niko1221/Strata/pull/8484) | [@Archmonger](https://github.com/Archmonger) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | SYCL DFlash2 geometry parameterized for Qwen4 `q4_lite`. |
| [#8515](https://github.com/Niko1221/Strata/pull/8515) | [@osnoser1](https://github.com/osnoser1) | `0.1.75` (2026-12-06) | `2026-12-09` | `0.1.78` (2026-12-09) | Bit-exact AVX-512 `iq512x_rows` for `nt=1` `IQ2`/`IQ3` gate/up (unlocks AMD Zen 5). |
| [#8517](https://github.com/Niko1221/Strata/pull/8517) | [@osnoser1](https://github.com/osnoser1) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | CUDA SWAR sign negation for `IQ3_S`/`IQ3_XXS` (carried on top of `0.1.76+`). |
| [#8518](https://github.com/Niko1221/Strata/pull/8518) | [@osnoser1](https://github.com/osnoser1) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | CUDA fused `IQ1_M` gate/up prefill kernel and `cp.async` staging for `IQ1_M`/`IQ2_*`. |
| [#8603](https://github.com/Niko1221/Strata/pull/8603) | [@MoFaye](https://github.com/MoFaye) | `0.1.75` (2026-12-06) | `2026-12-08` | `0.1.78` (2026-12-09) | `IQ4_XS` S27 gate/up, opt-in `STRATA_Q4_GU_RPW`, skip dead SwiGLU store. |

---

## External PRs Still Open Upstream (Carried on `bleeding-edge`)

### Engine PRs (24)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [#3267](https://github.com/Niko1221/Strata/pull/3267) / [#9065](https://github.com/Niko1221/Strata/pull/9065) | [@agrogov](https://github.com/agrogov), [@rik150188](https://github.com/rik150188), [@stdray](https://github.com/stdray), me | Runtime LoRA (`--lora` / `--lora-scaled`) on `ssm_out`, QSA `attn_q/k/v/o`, `output.weight`, MTP/DFlash2 draft heads + `tools/peft_lora_to_gguf.py` (ported to SYCL on this fork). |
| [#7862](https://github.com/Niko1221/Strata/pull/7862) | [@iamkrazee](https://github.com/iamkrazee) | SYCL QSA merge head count & native MTP experts (largely superseded by upstream SYCL on `0.1.76+`). |
| [#8197](https://github.com/Niko1221/Strata/pull/8197) | [@cobra91](https://github.com/cobra91) | CUDA Looped-Qwen4 `loop_config` + `delta_rms_match` support in `loop_adapter.cu`. |
| [#8213](https://github.com/Niko1221/Strata/pull/8213) | [@lgdevlop](https://github.com/lgdevlop) | Knapsack (`hits/MiB`) MoE expert profiling (`make_profile.py --gguf`). |
| [#8418](https://github.com/Niko1221/Strata/pull/8418) | [@saatvik-viniak](https://github.com/saatvik-viniak) | Opt-in `STRATA_SPLIT_PF_PER_1K_MIB` override for split-stage prefill buffer sizing. |
| [#8428](https://github.com/Niko1221/Strata/pull/8428) | [@meteorite6](https://github.com/meteorite6) | Bit-exact AVX-512 VNNI `IQ1_S`/`IQ1_M` kernels & vector-lane grid loads. |
| [#8435](https://github.com/Niko1221/Strata/pull/8435) | [@lgdevlop](https://github.com/lgdevlop) | Stop `--kv-grow` VRAM spills & paging stalls via elastic prompt-loan boundary. |
| [#8500](https://github.com/Niko1221/Strata/pull/8500) | [@DamirLukina88](https://github.com/DamirLukina88) | `q4lite serve`: `STOP` inside an MTP window keeps conversation reusable. |
| [#8511](https://github.com/Niko1221/Strata/pull/8511) | [@akhtyamovpavel](https://github.com/akhtyamovpavel) | Opt-in `--qsa-photon` PHOTON-Hopfield Zero-Drop QSA residual. |
| [#8516](https://github.com/Niko1221/Strata/pull/8516) | [@osnoser1](https://github.com/osnoser1) | Enable `STRATA_SELECT_LONG` multi-CTA top-k and DX block scores on all CUDA builds. |
| [#8526](https://github.com/Niko1221/Strata/pull/8526) | [@osnoser1](https://github.com/osnoser1) | `cpu/iq_avx512`: vector `tab16_u32` for `IQ3`, `VPOPCNTDQ` signs for `nt>=2`, 2-row `dot_rows_x`. |
| [#8528](https://github.com/Niko1221/Strata/pull/8528) | [@osnoser1](https://github.com/osnoser1) | Apply `fuse_head_gr` in `mix_q8` branch (also ported to SYCL) and deduplicate MTP `Q8_1` quant. |
| [#8536](https://github.com/Niko1221/Strata/pull/8536) | [@Cid-oe](https://github.com/Cid-oe) | Fix `-h/--help` SIGSEGV via `fputs` in `usage()`. |
| [#8570](https://github.com/Niko1221/Strata/pull/8570) | [@syiol](https://github.com/syiol) | Fix native expert dispatch in fused multi-slot MTP drafting. |
| [#8633](https://github.com/Niko1221/Strata/pull/8633) | [@PixelDroid19](https://github.com/PixelDroid19) | Plain SYCL decode without drafter runs 1 token/round. |
| [#8778](https://github.com/Niko1221/Strata/pull/8778) | [@nentor](https://github.com/nentor) | Six opt-in bit-exact `sm_86` kernel switches (`SH9`, `Q8_V70`, `MMVQ_IL_86Q`, `ATTN_PF`, `HC_Q8_UP32`, `UC_SWZ`). |
| [#9067](https://github.com/Niko1221/Strata/pull/9067) | [@MEsfits](https://github.com/MEsfits) | DFlash2 read gathered taps in deferred draft and `--draft auto` paths. |
| [#9069](https://github.com/Niko1221/Strata/pull/9069) | [@zacharyblasczyk](https://github.com/zacharyblasczyk) | Opt-in 0-ULP 16B SoA LDG.128 HC Q8_0 decode (`STRATA_HC_SOA128`; rejected on 3090). |
| [#9072](https://github.com/Niko1221/Strata/pull/9072) | [@osnoser1](https://github.com/osnoser1) | `spec/draft_policy` probe unmeasured wider lookup sizes. |
| [#9073](https://github.com/Niko1221/Strata/pull/9073) | [@osnoser1](https://github.com/osnoser1) | `prefill/moe_fused_iq` register-lean `cur_slot` loop on `sm_80+`. |
| [#9077](https://github.com/Niko1221/Strata/pull/9077) | [@zacharyblasczyk](https://github.com/zacharyblasczyk) | Opt-in 0-ULP zero-spill GDN pipeline for T=7/8 (`STRATA_GDN_PIPE_T8`). |
| [#9081](https://github.com/Niko1221/Strata/pull/9081) | [@zacharyblasczyk](https://github.com/zacharyblasczyk) | Opt-in zero-VRAM R16 residual, `gr_upmix_r16` & DM16 combine (`STRATA_PF_R16`, `STRATA_PF_DM16`). |
| [#9092](https://github.com/Niko1221/Strata/pull/9092) | [@zacharyblasczyk](https://github.com/zacharyblasczyk) | Opt-in `STRATA_CUDA_STACK_BYTES` device stack limit (`-92 MiB` VRAM on 3090). |
| [#9094](https://github.com/Niko1221/Strata/pull/9094) | [@macintog](https://github.com/macintog) | Reuse loop adapter prefill cuBLAS handle (`-32 MiB` VRAM). |
| [#9095](https://github.com/Niko1221/Strata/pull/9095) | [@macintog](https://github.com/macintog) | Reduce prefill memory for two-pass and dual-coda loop adapters. |

### Frontend & Tool-Parser PRs (4)
| PR | Author | What It Brings |
| :--- | :--- | :--- |
| [#8215](https://github.com/Niko1221/Strata/pull/8215) | [@DamirLukina88](https://github.com/DamirLukina88) | Enable reasoning-loop recovery for Qwen4-35B-A3B. |
| [#8249](https://github.com/Niko1221/Strata/pull/8249) | [@Xopoko](https://github.com/Xopoko) | Closing quote or backtick right before `</think>` properly ends thinking (`#8084`). |
| [#8268](https://github.com/Niko1221/Strata/pull/8268) | [@lixius](https://github.com/lixius) | Recover duplicate `<tool_call>` openers in `OutputParser`. |
| [#8505](https://github.com/Niko1221/Strata/pull/8505) | [@57ar7up-singularity](https://github.com/57ar7up-singularity) | Preserve `ignore_merges` when loading pack tokenizers. |

---

## My Open Upstream PRs (5)

| PR | Scope | What It Brings |
| :--- | :--- | :--- |
| [#8639](https://github.com/Niko1221/Strata/pull/8639) | SYCL | Gather PLE rows under `STRATA_VERIFY_NO_HOST=1` with partial VRAM cache + Windows `icx` `/fp:precise`. |
| [#8920](https://github.com/Niko1221/Strata/pull/8920) | SYCL | Keep B60 MTP/dense Q8 SoA caches off integrated GPUs (fixes `28% -> 58%` MTP acceptance on Arc 140V). |
| [#8930](https://github.com/Niko1221/Strata/pull/8930) | TUI / SYCL | Allow Qwen4 DFlash2 on SYCL in `qwen4_family.py`. |
| [#9008](https://github.com/Niko1221/Strata/pull/9008) | TUI | Keep explicit Qwen4 DFlash2 when `qwen4_mtp_mode` is `"off"`. |
| [#9075](https://github.com/Niko1221/Strata/pull/9075) | SYCL | Implement DFlash2 BF16 KV ring (`-50%` ring VRAM/BW, `+2.9%` to `+4.0%` decode on Arc 140V). |

---

## Ported From [alesha-pro/Strata](https://github.com/alesha-pro/Strata) (Wave A, 20 Commits + Wave D)

Cherry-picked from [@alesha-pro](https://github.com/alesha-pro)'s `sm_86` fork (pointed out by [@RustingStudio](https://github.com/RustingStudio)):
- **SuffixDrafter v5 + lazy JSON/diff shadow drafter** (`8d35fe53a`, `f3599b20b`, ports `#8308`, [@alesha-pro](https://github.com/alesha-pro)) — the `+30%` code-edit speedup.
- **Batched GDN QFUSE (`#8311`), BV=8 1-warp GDN verify (`#8312`), `STRATA_GDN_SPLIT`, `STRATA_BATCH_WIN_MAX`** (`bddccd5ba`, `3a0f1a97b`, `7b71e0be5`, [@alesha-pro](https://github.com/alesha-pro)).
- **`w2_3090` GR kernels + DFlash2 empty-chunk skip** (`ca0d47b4e`, `68df29d16`, [@alesha-pro](https://github.com/alesha-pro)).
- **`sm_86` 80+ SM interleaved MMVQ tables + `prompt_attn_i8v3`** (`ad23d47ba`, `0fae8c24a`, [@RubenTorney](https://github.com/RubenTorney)).
- **Zero-borrow owned-chunk prefill fast path** (`b9e223772`, [@zacharyblasczyk](https://github.com/zacharyblasczyk)).
- **`STRATA_MOE_SH9`, GSQ-RCO `IQ2_*` down kernels, QSA prompt-attention/split rules, DFlash2 pack preservation, PLE guard, Jinja2 `< 3.1` fallback** (10 commits, [@alesha-pro](https://github.com/alesha-pro) / `#8344` by [@nentor](https://github.com/nentor)).
- **Wave D fixes:** Loop GDN LoRA value-head order (`0a38b1dc2`, Alex Iordanescu), `kGdnQkv` LoRA stride (`3351f14cb`/`42ea5c48c`), MSVC `/STACK:16777216` for 64-row verify windows (`286369f47`).

## Local Fork Patches & Cross-Engine Inspirations
- **Strata issues:** Qwen4 cross-session system-prompt root cache ([`#7919`](https://github.com/Niko1221/Strata/issues/7919), [@CyberZenSec](https://github.com/CyberZenSec)), inline `<tool_call>` rescue inside unclosed thinking ([`#8057`](https://github.com/Niko1221/Strata/issues/8057), [@shigeyumunaodai](https://github.com/shigeyumunaodai)), Qwen4 `ToolMarkupHold` retry ([`#8112`](https://github.com/Niko1221/Strata/issues/8112), [@carry9981](https://github.com/carry9981)), `STRATA_TOOL_ORDER=1` ([`#8394`](https://github.com/Niko1221/Strata/issues/8394), [@leokeba](https://github.com/leokeba)), Loop + speculation opt-in & standalone DFlash2 `head_native` ([`#8481`](https://github.com/Niko1221/Strata/issues/8481), [@zacharyblasczyk](https://github.com/zacharyblasczyk)).
- **Basalt ([`jesdga95/basalt`](https://github.com/jesdga95/basalt)):** Windows Gaming CPU Governor `STRATA_CPU_GOVERNOR=1` ([`basalt#878`](https://github.com/jesdga95/basalt/pull/878), [@Schumi08](https://github.com/Schumi08); proposed upstream as [#8557](https://github.com/Niko1221/Strata/issues/8557)); per-phase answer temperature `STRATA_ANSWER_TEMP` ([`basalt#1664`](https://github.com/jesdga95/basalt/issues/1664), [@bcesarx](https://github.com/bcesarx)).
- **NInfer ([`Neroued/ninfer`](https://github.com/Neroued/ninfer)):** CUDA RMSNorm weight hoisting ([`ninfer#150`](https://github.com/Neroued/ninfer/pull/150), [@MichaelDementii](https://github.com/MichaelDementii)); post-parse missing required tool-arg validation ([`ninfer#451`](https://github.com/Neroued/ninfer/pull/451), [@Copter64](https://github.com/Copter64)).
- **Models & Drafters:** [**RadixArk/Qwen4-35B-A3B-Dflash2**](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2), **Qwen**, **Unsloth** (`UD-IQ2_XXS`, `UD-IQ3_XXS`, `UD-Q4_K_XL`), and **ISTA-DASLab** (`GSQ-RCO-IQ1_M`).
