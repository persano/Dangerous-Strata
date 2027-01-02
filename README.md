# Dangerous Strata

> [!WARNING]
> **EXPERIMENTAL / BLEEDING-EDGE PERSONAL FORK.**
>
> **Dangerous Strata** is an unofficial, aggressively patched fork of [**Niko1221/Strata**](https://github.com/Niko1221/Strata) focused on maximum decode/prefill throughput, prefix-cache reuse, tool-calling reliability, and desktop/gaming responsiveness for **Qwen4-35B-A3B** (2-pass Loop + DFlash2) and **Qwen3.8-Flash-Next** (`IQ1_M`) on **NVIDIA CUDA (`sm_86`)** and **Windows Intel Arc / Lunar Lake SYCL (`lnl`)**.
>
> - **Not officially supported by Strata.** Do **not** open issues on `Niko1221/Strata` for bugs on this fork.
> - **Hardware tested by me:**
>   - **Desktop:** Windows 11 x64 · RTX 3090 24 GB (`sm_86`, 250 W) · Ryzen 7 5800X3D (AVX2, 32 GB RAM) · CUDA `13.5.37` / MSVC `14.44`.
>   - **Laptop:** Windows 11 x64 · Intel Core Ultra 7 258V / Arc 140V iGPU (`lnl`, 32 GB Unified RAM) · Intel oneAPI `icx` + driver `32.0.101.9175` (70% Shared GPU Memory Override).
>   - Other architectures (Turing `sm_75`, Ada/Blackwell, AVX-512, Linux, macOS Metal, AMD HIP) carry community PRs but are not fully tested by me.
> - **Branches:**
>   - `bleeding-edge` *(default)*: upstream **`v0.2.49`** (engine **`0.1.101`**, `3a78c82f1`) merged onto the fork code. `STRATA_KQP_CUDA` stays off by default on `sm_86`.
>   - Full pre-`v0.2.37` fork history: commit `81ab59681`, part of this branch's history.
>   - `backup/bleeding-edge-pre-repair-20261223`: `bleeding-edge` before this repair; its `v0.2.37` merge had overwritten fork code with upstream files.
>   - `main`: clean mirror of `Niko1221/Strata@main` (`b931c3063`, no fork commits).
>   - `backup/bleeding-edge-pre0176`: historical engine `0.1.75` snapshot.
> - **Documentation:**
>   - [**docs/DANGEROUS_STRATA_PATCHES.md**](docs/DANGEROUS_STRATA_PATCHES.md) — full external PR ledger (mainline-merged vs still open), sync timeline, and credits.
>   - [**docs/PREVIOUS_RESULTS.md**](docs/PREVIOUS_RESULTS.md) — stock baselines, Wave A+B / LoRA A/B tables, and superseded SYCL/Vulkan setups.
>   - [**docs/DANGEROUS_STRATA_FINDINGS.md**](docs/DANGEROUS_STRATA_FINDINGS.md) — per-round experiment logs and rejected ideas.

---

## Latest Results (2027-01-02, engine `0.1.101` / app `v0.2.49` `bleeding-edge`)

RTX 3090 (250 W), Qwen4-35B-A3B Uni-Merge `IQ3_XXS`, Loop OFF + DFlash2, 262K context, temperature 0. The `v0.2.48` sync against this one, alternating the order, 8 measured requests per cell, tok/s from lowest to highest. The first three rows give the same text in both.

| Workload | `v0.2.48` sync | `v0.2.49` sync |
| :--- | :---: | :---: |
| Prose, 437 tokens | `194` to `197` | `195` to `198` |
| Code, 700 tokens | `412` to `438` | `413` to `438` |
| Copy a file with one change, 1.4K tokens | `586` to `646` | `611` to `650` |
| Reading a 9.9K-token prompt | `4958` to `5112` | `4780` to `4857` |

Writing is even. The reading row is not a slower engine: with the phase timer on, both spend 1.86 s of GPU time on that prompt. In `v0.2.49` a long chat stays ready after a short side request, and it is saved when the next long prompt arrives (87 ms here).

---

## Earlier Results (2026-12-31, engine `0.1.100` / app `v0.2.48` `bleeding-edge`)

RTX 3090 (250 W), Qwen4-35B-A3B Uni-Merge `IQ3_XXS`, Loop OFF + DFlash2, 262K context, temperature 0. The `v0.2.47` sync against this one, order A B B A, decode tok/s of both runs.

| Workload | `v0.2.47` sync | `v0.2.48` sync |
| :--- | :---: | :---: |
| 6 Spanish answers | `175` / `153` | `175` / `175` |
| 16 mixed prompts | `276` / `243` | `274` / `275` |
| Code project, 12.5K-token prompt | `345` / `327` | `342` / `346` |
| Refactor, 21.7K-token prompt | `380` / `376` | `372` / `377` |
| HumanEval, 164 tasks | `541` / `541` | `540` / `541` |
| HumanEval passed | `147` / `147` | `147` / `147` |

The two builds are even; the low second run of the old one looks like noise. Peak VRAM is 22.0 GB in both.

Arc 140V (Core Ultra 7 258V, Windows 11), the same model in `IQ2_XXS`, DFlash2, the same switches in both. Same forced text, 2,091 tokens, ms per token:

| Official `v0.2.48` | `bleeding-edge` |
| :---: | :---: |
| `27.2` / `26.6` / `26.7` | `24.7` / `24.7` / `24.9` |

---

## Earlier Results (2026-12-30, engine `0.1.99` / app `v0.2.47` `bleeding-edge`)

RTX 3090 (250 W), Qwen4-35B-A3B Uni-Merge `IQ3_XXS`, Loop OFF + DFlash2, 262K context, temperature 0. The `v0.2.45` sync against this one, order A B B A, decode tok/s of both runs.

| Workload | `v0.2.45` sync | `v0.2.47` sync |
| :--- | :---: | :---: |
| 16 mixed prompts | `275` / `245` | `275` / `277` |
| Code project, 12.5K-token prompt | `347` / `330` | `347` / `350` |
| Refactor, 21.7K-token prompt | `375` / `361` | `372` / `362` |
| HumanEval, 164 tasks | `544` / `525` | `541` / `541` |
| HumanEval passed | `148` / `148` | `147` / `147` |

Peak VRAM goes from 21.6 to 22.5 GB.

Arc 140V (Core Ultra 7 258V, Windows 11), the same model in `IQ2_XXS`, DFlash2, against `v0.2.47` with my earlier settings. Both changes are on in my laptop config:

| | Before | After | Switches |
| :--- | :---: | :---: | :--- |
| Prompt read, tok/s | `372` / `373` | `523` / `524` | `STRATA_SYCL_IQ2_XXS_I8=1`, `STRATA_PREFILL_MMQ=1`, `STRATA_PF_XMX=0` (PR #12682) |
| Decode, same forced text, ms per token | `32.2` / `32.6` | `30.1` / `30.0` | `STRATA_MMVQ_KREG=1` (PR #12705) |

---

## Earlier Results (2026-12-29, engine `0.1.97` / app `v0.2.45` `bleeding-edge`)

RTX 3090 (250 W), Qwen4-35B-A3B Uni-Merge `IQ3_XXS`, Loop OFF + DFlash2, 262K context, temperature 0. Previous build against this one, order A B B A, decode tok/s of both runs.

| Workload | Previous build | `v0.2.45` sync |
| :--- | :---: | :---: |
| 6 Spanish answers | `156` / `157` | `155` / `154` |
| 16 mixed prompts | `256` / `257` | `255` / `258` |
| Code edit | `508` / `517` | `551` / `559` |
| Refactor, 21.7K-token prompt | `347` / `353` | `339` / `345` |
| HumanEval, 164 tasks | `487` / `498` | `489` / `492` |
| HumanEval passed | `150` / `150` | `147` / `146` |

Teacher-forced quality (`quant_quality.py`, 4,995 positions, windows of up to 8 tokens): the two builds give identical log-probabilities. The clean `v0.2.45` build also passes 147 of 164.

Known limit: with `STRATA_KQP_CUDA` off, windows wider than 8 tokens read the Q8_0 hyper-connection with slightly different bits than one token at a time (the engine prints `Q8_0 read T=9 differs from T=1`). The clean `v0.2.45` build does the same with that switch off. Turning it on removes the difference, but one run on this card was slower on code: HumanEval `424` and refactor `315` tok/s.

---

## Earlier Results (2026-12-23, engine `0.1.93` / app `v0.2.41` `bleeding-edge`)

RTX 3090 (250 W), Qwen4-35B-A3B `UD-IQ3_XXS` (`trunk40-dpo-035.gguf`, later found to be stock + requantization noise — cosine `~0.01` with adapter; DPO delta was below Q8_0/Q6_K rounding), Loop OFF + DFlash2. Previous build (engine `0.1.85`) against this one, same configs, two runs per arm.

| Workload | Gaming (64K, 9 GB free) | Full (256K) |
| :--- | :---: | :---: |
| Decode | `255` → `250 tok/s` (-2%, within spread) | `281` → `286 tok/s` |
| 32K cold prompt | `4,533` → `4,608 tok/s` | `4,634` → `4,796 tok/s` |
| Code edit | `875` → `854 tok/s` | `908` → `977 tok/s` |
| 16-task eval | `16/16` → `16/16` | `16/16` → `16/16` |

Quality against the previous build (Gaming, teacher-forced, 4,995 positions): top-1 agreement `95.06%`, mean KL `0.032`, perplexity `5.790` → `5.819` (0.5% worse; the previous build against itself is `100%`). On 20 whole prompts the first token agrees `100%`. LoRA (`--lora-scaled`) loads and answers. Loop and Turbo profiles were not re-measured.

---

## Earlier Results (2026-12-21, engine `0.1.89` / app `v0.2.37` `bleeding-edge`)

### `v0.2.37` sync + `sm_86` `STRATA_KQP_CUDA` fix (`567535ee7`, 2026-12-21)
Upstream `v0.2.37` (`7c98495a3`) absorbed `#8765` (`serve_skip_stopped_window`), `#8778` (cleanroom Ampere `sm_86`), `#10502`, `#10530`, `#9306`, `STRATA_HC_BF16TC`, `STRATA_Q8_V70`, `STRATA_ATTN_PF`, `STRATA_CPU_GOVERNOR`, and `pp_stg_used_hi` (`#10527`). On top, `bleeding-edge` carries the `ncx` commits (`fdb983763`, `df5dcd094`) and disables `STRATA_KQP_CUDA` / `STRATA_KQP_CUDA_FAST` on `sm_86` defaults (`567535ee7`), which caused a **`-10.19%` prose regression** on RTX 3090 (`187.8` vs `209.1 tok/s`, draft accept dropped `135/213` to `124/238`).

ABBA vs prior `v0.2.36` + `#8765` + `#8778` (`q4_lite_8778`, RTX 3090 idle, `UD-IQ3_XXS`, DFlash2):

| Workload | `q4_lite_8778` (prev) | `v0.2.37` (`567535ee7`) | Delta |
| :--- | :---: | :---: | :---: |
| **`code` (`pt=46`, 250 tok)** | `252.4 tok/s` | **`258.8 tok/s`** | **`+2.54%`** |
| **`prose` (`pt=51`, 250 tok)** | `207.5 tok/s` | **`207.6 tok/s`** | **`+0.05%`** |
| **`prefill_4k` (`pt=2379`, 120 tok)** | `204.4 tok/s` | **`210.6 tok/s`** | **`+3.03%`** |

*(That `v0.2.37` merge had dropped LoRA and other fork code; the 2026-12-23 repair restored it.)*

---

## Earlier Results (2026-12-16, engine `0.1.81` / app `v0.2.32` `bleeding-edge`)

### `be1215_0232` (`bleeding-edge` `ab086901f`, 2026-12-16): `v0.2.32` sync + `STRATA_DF2_HEAD_IL` default ON
Synced `upstream/main` (`5b5df5c20`, `v0.2.32` / engine `0.1.81`), keeping fork CUDA optimizations (`STRATA_HC_BF16TC`, `#8517` `iq3_swar_neg`, `STRATA_CPU_GOVERNOR`) and `#9141`'s `sm_86` Tier-1 opt-ins (`T1_REST`). ABBA vs prior live `be1215bf` (`176f59e3b`, 250 W RTX 3090, both with `T1_REST`):

| Profile | Decode (`tg`) | Code-Edit | Cold / 32K Prefill | Peak VRAM |
| :--- | :---: | :---: | :---: | :---: |
| **Qwen4 Turbo (`:8085`, 256K)** | `348.8` → **`350.2 tok/s` (+0.4%)** | `1,025.6` → `1,023.4 tok/s` | `4,726` / `4,839` → `4,725` / `4,832 tok/s` | `21,473` → `21,477 MiB` |
| **Qwen4 Full (`:8085`, 256K)** | `212.6` → **`214.8 tok/s` (+1.0%)** | `921.9` → **`928.3 tok/s` (+0.7%)** | `3,022` / `3,008` → `3,017` / `3,000 tok/s` | `23,063` → `23,065 MiB` |
| **Qwen4 Gaming-loop (`:8084`, 64K)** | `195.8` → **`196.1 tok/s` (+0.2%)** | `846.3` → `843.3 tok/s` | `3,064` / `3,012` → `3,058` / `3,010 tok/s` | `15,903` → `15,901 MiB` |

- **`v0.2.32` flag sweep on `be1215_0232` (Turbo / Max ABBA):**
  - `STRATA_DF2_HEAD_IL=0` regressed decode `-2.5%` on Turbo (`350.2` → `341.6 tok/s`, edit `1,019` → `1,009`) and `-2.0%` on Max (`214.4` → `210.2 tok/s`, edit `928` → `918`): `0.2.32`'s default-ON `STRATA_DF2_HEAD_IL` is a clear win and stays on.
  - `STRATA_DF2_ATTN_MODE=causal` regressed Turbo edit `-4.8%` (`1,019` → `971`) and Max decode `-3.4%` (`214.4` → `207.1`): `STRATA_DF2_ATTN_MODE=noncausal` stays active.
  - `STRATA_UBTREE=1` failed/crashed on `sm_86` `q4_lite` (`i2` `False`, `503` on Max): kept off.

### Earlier `be1215bf` (`bleeding-edge` `176f59e3b`, 2026-12-15): `#9141` merged + `STRATA_HC_BF16TC` + `#8517` SWAR + `#9141` Tier-1 opt-ins
Synced `upstream/main` (`a88dd1868`, including `#9141`, `#9318` incorporated, `#8806`, `#8859`, `#9728`), restored `STRATA_HC_BF16TC=1` ([PR #9876](https://github.com/Niko1221/Strata/pull/9876)), `#8517` `iq3_swar_neg` ([PR #9875](https://github.com/Niko1221/Strata/pull/9875)), and `STRATA_CPU_GOVERNOR`, and enabled `#9141`'s `sm_86` Tier-1 opt-ins (`STRATA_NATIVE_DENSE_ARENA=1`, `STRATA_EVICT_VRAM_PAGE_CACHE=1`, `STRATA_IQ3_SH9=1`, `STRATA_ROUTER_FUSED=1`, `STRATA_HC_Q8_UP_FAST=2`, `STRATA_DF2_OVERLAP_CTX=1`, `STRATA_KV_STREAM_FAST=1`, `STRATA_SUFFIX_V3=1`) on all live PC configs. ABBA vs prior live `prs1213b` (`ed603c049`, 250 W RTX 3090):

| Profile | Decode (`tg`) | Code-Edit | 32K Cold Prefill | Peak VRAM |
| :--- | :---: | :---: | :---: | :---: |
| **Qwen4 Turbo (`:8085`, 256K)** | `343.1` → **`344.3 tok/s`** | `1,002` → **`1,007 tok/s`** | `4,699` → **`4,743 tok/s`** | `22,072` → **`21,497 MiB` (-575 MiB)** |
| **Qwen4 Full (`:8085`, 256K)** | `221.7` → **`210.5 tok/s`** | `826` → **`907 tok/s` (+9.7%)** | `2,975` → `2,953 tok/s` | `23,656` → **`23,080 MiB` (-576 MiB)** |
| **Qwen4 Gaming-loop (`:8084`, 64K)** | `194.6` → **`194.0 tok/s`** | `760` → **`822 tok/s` (+8.1%)** | `2,980` → `2,978 tok/s` | `15,889` → `15,920 MiB` |

- **Opt-in sweep notes:** `STRATA_GR_DOWN_NOSPILL=1` regressed `-1.5%` on Turbo (kept off); `STRATA_PCIE_FAST_LINK=1` was neutral on Gaming-loop (`177.6` vs `177.9`); `#8945` (`STRATA_IQ_SUB64`) retested on top of `#9141` (`STRATA_IQ3_SH9=1`) and was `-1.0%` on Turbo / `-0.2%` on Max (dropped).

---

### Earlier `be1210c` (`2026-12-10`, engine `0.1.78` / app `v0.2.29`)
`bleeding-edge` `0799a7dfd` = upstream `7db50583b` + upstream PRs `#8945` / `#8916` / `#8738` + the bit-plane LM head fix for `#9151` (ported from `#9141`) + Arc ports. Same `Run-BaselineAB.py` probes as below, run as live → new → new → live per profile on an idle PC; numbers are the mean of the two runs per arm:

| Profile | Change | Decode (`tg`) | Code-Edit | Cold Prefill | Peak VRAM | Checks |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Turbo (`:8085`, 256K)** | new exe + `STRATA_VHEAD_BITPLANE=1` | `329.5` → **`343.5 tok/s` (+4.2%)** | `953` → **`1,000 tok/s` (+5.0%)** | `5,140` → `5,114` (flat) | `21,224` → `21,512 MiB` | all pass |
| **Qwen4 Full (`:8085`, 256K)** | new exe + `STRATA_VHEAD_BITPLANE=1` | `214.1` → **`221.5 tok/s` (+3.4%)** | `788` → **`825 tok/s` (+4.6%)** | `3,290` → `3,276` (flat) | `22,806` → `23,096 MiB` | all pass |
| **Qwen4 Gaming (`:8084`, 64K)** | new exe (bit-plane off) | `184.9` → **`192.3 tok/s` (+4.0%)** | `732` → **`744 tok/s` (+1.7%)** | `3,271` → `3,262` (flat) | `15,334` → `15,340 MiB` | all pass |

- **Bit-plane LM head (`STRATA_VHEAD_BITPLANE=1`)** was unusable on `sm_86` (PPL `1.81M`, top-1 `0.90%`): a single "bit-plane used" flag was shared by every captured verify window size. Tracking it per window size fixes it (top-1 `94.25%`, PPL `5.890`, identical to bit-plane off; output md5-identical). It costs `+285 MiB` VRAM, so it stays **off on Gaming**, where it was `-8%` decode inside the 9 GB reserve.
- **`#8945` (`STRATA_IQ_SUB64`, auto on `sm_86`)** gives the upstream-PR gain (`+1.4%` decode, `+3.6%` edit on Turbo); `#8916`'s `STRATA_HC_FAST=1` is neutral on the 3090 and stays off.
- The 16-task eval and coding H2H below were not rerun for this build.
- **Tested and rejected tonight:** `#9141` as written (`-10%` decode on Turbo; the bit-plane part alone is `+3.3%`), int8 KV cache (`-14%` decode, `+4%` edit, `-1.2 GB` VRAM), MTP instead of DFlash2 (`-25%` decode, `-11%` edit), `--prefill 8192`, `STRATA_DENSE_I8_TC_L2ACT=1`, and two other forks' binaries (`-18%` / `-20%` decode). Idle power is fine: P8 at `25 W` with the server loaded.
- **About the 512-token math check:** some arms "fail" it only because the model runs out of its 512-token budget while writing a self-check after the right answer; all arms pass with 1024 tokens.

### Earlier 2026-12-10 build (Wave E+E2), with the quality evals

### Desktop — RTX 3090 24 GB (`sm_86` @ 250 W, Ryzen 7 5800X3D, CUDA `13.5.37`)
Idle PC, `Run-BaselineAB.py` (3.8K LRU prompt + code-edit + ~11.4K cold prefill), `Run-QualityEval.py` (16-task greedy eval; `0` JSON errors, `0` leaked XML), and `Run-CodeQualityHeadToHead.py` (10 hard unit-tested Python tasks, `max_tokens=8192`):

| Profile | Active Stack | Decode (`tg`) | Code-Edit | Cold Prefill (`pp`) | Peak VRAM | 16-Task Eval | 10-Task Code H2H |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Turbo (`:8085`, 256K)** | `UD-IQ3_XXS` · Loop OFF · DFlash2 · Wave E + `sm_86` unlock pack (Stock Boot) | **`329.3 tok/s`** | **`956.0 tok/s`** | **`4,790.5 tok/s`** | `21,039 MiB` | **`16/16`** (`8/8` · `8/8`) | `3/10` (`266.4` avg, 4× 8K cap) |
| **Qwen4 Turbo + GPU-Unlock UEFI** | Same + `STRATA_BF16_TC=1` (FP16/BF16-acc-FP32 Tensor Core UEFI unlock) | **`331.5 tok/s`** | **`962.3 tok/s`** | **`5,166.8 tok/s`** | `21,113 MiB` | **`16/16`** | — |
| **Qwen4 Full (`:8085`, 256K)** | `UD-IQ3_XXS` · Loop ON · DFlash2 · `STACK_BYTES=256` · `PF_R16/DM16` (Stock / UEFI) | **`215.5 tok/s`** | **`788.9 tok/s`** | **`3,101.2`** / **`3,304.9`** | `22,695 MiB` | **`16/16`** (`8/8` · `8/8`) | `4/10` (`167.9` avg, C01 `7/7`) |
| **Qwen4 Gaming (`:8084`, 64K)** | `UD-IQ3_XXS` · 9 GB reserve · Loop ON · DFlash2 · Gov + Stager ON | **`196.6 tok/s`** | **`720.1 tok/s`** | **`3,006.6 tok/s`** | `15,374 MiB` | **`15/16`** (`8/8` · `7/8`) | **`6/10`** (`158.3` avg, **#1**) |
| **Flash-Next `IQ1_M` *(retired)*** | `GSQ-RCO-IQ1_M` · DFlash2 · `SPEC_FIXED=1` · `STACK_BYTES=256` | `107.2 tok/s` | `163.4 tok/s` | `2,171.6 tok/s` | `21,942 MiB` | `15/16` (`8/8` · `7/8`) | `5/10` (`90.2` avg) |

*(GPU-Unlock UEFI adds **`+6.6%` to `+7.9%` cold prefill** with zero regression. `qwen4_gaming` beat Flash-Next `6/10` vs `5/10` on hard unit-tested coding at **`1.75×`** speed, so Flash-Next is retired. Gaming retains foreground 60 fps CPU chunk p50 `5.74 ms` vs `5.67 ms` idle under `STRATA_CPU_GOVERNOR=1` + Stager governor. See [docs/PREVIOUS_RESULTS.md](docs/PREVIOUS_RESULTS.md) for stock baselines and prior waves.)*

### Laptop — Intel Core Ultra 7 258V / Arc 140V iGPU (`lnl`, 32 GB Unified RAM, SYCL)
Driver `32.0.101.9175`, ~70% (`22 GB`) Shared GPU Memory Override, `UD-IQ2_XXS` (`11.88 GB`), 64K, `--kv k8v4`, `--spec 4`, DFlash2 + BF16 KV ring + `bleeding-edge` `terminal/`:

| Setup | 6-Task Harness | 16-Task Eval (Tool / Intel) | RAM Used (Free) | Prefill (`t2pp` / 4.5K Needle) | Decode (`t1` / `t2` / `t4` · 16-Task Avg) | Draft Accept |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **`bleeding-edge` `992b10daf` (`build-arc1210x`) + `STRATA_SYCL_EXPERT_VMM=1` + `STRATA_XMXG_SMALL_BELOW=100000` · `UD-IQ2_XXS` (64K)** | **`6/6`** | **`16/16`** (`8/8` · `8/8`) | **`15.3–15.4 GB`** (`7.6–7.7 GB`) | **`317.7–331.1`** / **`325.8–337.9 tok/s`** | **`39.4–39.6 / 36.3–36.6 / 39.9–40.3`** · **`36.7–37.0 tok/s`** | **`75%`** |
| **`bleeding-edge` (`build-sycl-fork`) · `UD-IQ2_XXS` (64K)** | **`6/6`** | **`16/16`** (`8/8` · `8/8`) | **`15.5 GB`** (`7.5–7.6 GB`) | **`300.3–310.0`** / **`299.4–309.6 tok/s`** | **`39.1–39.3 / 36.1–36.4 / 39.8–40.0`** · **`36.5–36.7 tok/s`** | **`75%`** |

Both rows measured back to back on 2026-12-10 with the same scripts: `bench_compare.py` (6-task, `t2pp` = the 4.5K-token t2 prompt), `Run-QualityEval.py` (16-task, 4.5K needle, average decode), draft accept from the engine log, two warm rounds each (ranges). RAM Used = system free RAM before the server starts minus the lowest free RAM during the run; the server process alone peaks at `6.5–6.7 GB` with `STRATA_SYCL_EXPERT_VMM=1` against `14.2 GB` without, because the Level Zero expert chunks are not counted in its working set. Total RAM is the same.

- **Arc 140V gains on 2026-12-10:** jielin99's fixed-range Level Zero expert cache (`STRATA_SYCL_EXPERT_VMM=1`) gives `+9%` on the 4.5K prompt (`292.5` → `317.9 tok/s`, `8,794` → `8,964` expert slots), and always using the Small 64-row tile in the grouped XMX prompt kernel (`STRATA_XMXG_SMALL_BELOW=100000`) adds `+5%` (kernel time `-24%` / `-27%` at 143 / 220 rows per expert). Decode is unchanged. Double-buffered and 32/128-row tile variants all lost and were not merged.

### Runtime LoRA Adapters (`--lora` / `--lora-scaled`, Both CUDA & SYCL)
Loads llama.cpp-format LoRA GGUFs at startup (`tools/peft_lora_to_gguf.py` converts PEFT `q/k/v/o_proj` + `lm_head`) on GDN `ssm_out`, QSA `attn_q/k/v/o`, `output.weight`, and MTP/DFlash2 draft heads with per-request `lora=0|1` switching:
- **RTX 3090 CUDA:** `26 MiB` VRAM, `~1.7%` decode overhead, `1.000` top-1 agreement vs offline merge, byte-identical output at `scale=0` (`16/16` on Turbo/Full/Gaming).
- **Arc 140V SYCL:** `26.3 MiB` VRAM, `~1.5–3%` decode overhead (`39.5 / 38.8 / 41.1 tok/s`), `6/6` pass, exact base output lengths at `scale=0`.

---

## What's Active on Top of Upstream Engine `0.1.78` (App `v0.2.29`)

- **CUDA `sm_86` & Speculation:** Wave E+E2 CUDA PRs (`#9073`, `#9092` `STRATA_CUDA_STACK_BYTES=256`, `#9077`, `#9072`, `#9095`, `#9067`, `#9069`, `#9094`, `#9081` `PF_R16`/`PF_DM16`), nentor's `#8778` kernel switches, `alesha-pro` Wave A (`SuffixDrafter` v5 + 64-row verify windows + batched GDN QFUSE + `w2_3090` GR), Knapsack `hits/MiB` profiling (`#8213`), `STRATA_HC_BF16TC=1`, Windows buffered PLE I/O, and standalone DFlash2 `head_native` with Loop ON.
- **Merged 2026-12-10:** upstream PRs `#8945` (`IQ_SUB64`), `#8916` (`HC_FAST` opt-in), `#8738` (i-quant down int8 prompt); the `#9151` bit-plane head fix (from `#9141`); jielin99's opt-in Level Zero expert cache and Arc hyper-connection decode ports; my live run configs in `configs/persano/`.
- **Intel Arc / Lunar Lake SYCL:** PLE-gather + `/fp:precise` fix (`#8639`), discrete-only B60 Q8 cache fix (`#8920`), SYCL DFlash2 TUI enablement (`#8930`), **DFlash2 BF16 KV ring** (`#9075`, `-50%` ring VRAM/BW, `+2.9–4.0%` decode), Xe2 SIMD16 zero-spill GDN kernels, `fuse_head_gr` `mix_q8` fix, and **external LoRA** (`lora.dp.cpp`).
- **Tool Calling, Caching & Desktop UX:** `STRATA_TOOL_ORDER=1`, Qwen4 cross-session root cache (`#7919`), `ToolMarkupHold` + upstream PR `#8073` (tool calls inside unclosed thinking), `qwen4_mtp_mode: "off"` DFlash2 preservation (`#9008`), Windows Gaming CPU Governor + Stager governor (`STRATA_CPU_GOVERNOR=1`, `STRATA_STAGER_SLEEP=1`, `STRATA_STAGER_THREADS=8`), and open frontend/parser PRs.

*(Full external PR ledger with mainline merge/sync dates and credits: [**docs/DANGEROUS_STRATA_PATCHES.md**](docs/DANGEROUS_STRATA_PATCHES.md).)*

### Local Fork Changes & Cross-Engine Inspirations
- **My Fork Changes & Open Upstream PRs:**
  - **SYCL:** PLE-gather under `STRATA_VERIFY_NO_HOST=1` + Windows `icx` `/fp:precise` ([#8639](https://github.com/Niko1221/Strata/pull/8639)), discrete-only B60 MTP/dense Q8 cache fix ([#8920](https://github.com/Niko1221/Strata/pull/8920)), SYCL Qwen4 DFlash2 TUI enablement ([#8930](https://github.com/Niko1221/Strata/pull/8930)), **DFlash2 BF16 KV ring** ([#9075](https://github.com/Niko1221/Strata/pull/9075), `-50%` ring VRAM/BW, `+2.9–4.0%` decode), `fuse_head_gr` `mix_q8` fix, and **SYCL external LoRA** (`lora.dp.cpp`).
  - **CUDA & TUI:** keep explicit Qwen4 DFlash2 when `qwen4_mtp_mode: "off"` ([#9008](https://github.com/Niko1221/Strata/pull/9008)), QSA `attn_q/k/v` LoRA targets + `tools/peft_lora_to_gguf.py` + serve `--lora` passthrough (consolidated upstream in [#9065](https://github.com/Niko1221/Strata/pull/9065)), `kGdnQkv` LoRA stride fix, and MSVC `/STACK:16777216` for 64-row verify windows.
- **Inspired by Upstream Strata Issues:** Qwen4 cross-session system-prompt root cache ([`#7919`](https://github.com/Niko1221/Strata/issues/7919), [@CyberZenSec](https://github.com/CyberZenSec)), tool calls inside unclosed thinking ([`#8057`](https://github.com/Niko1221/Strata/issues/8057), [@shigeyumunaodai](https://github.com/shigeyumunaodai); now served by upstream PR [`#8073`](https://github.com/Niko1221/Strata/pull/8073)), Qwen4 `ToolMarkupHold` retry ([`#8112`](https://github.com/Niko1221/Strata/issues/8112), [@carry9981](https://github.com/carry9981)), `STRATA_TOOL_ORDER=1` SSE key-order preservation ([`#8394`](https://github.com/Niko1221/Strata/issues/8394), [@leokeba](https://github.com/leokeba)), and Loop + speculation opt-in / standalone DFlash2 `head_native` ([`#8481`](https://github.com/Niko1221/Strata/issues/8481), [@zacharyblasczyk](https://github.com/zacharyblasczyk)).
- **Inspired by Basalt ([`jesdga95/basalt`](https://github.com/jesdga95/basalt)):** Windows Gaming CPU Governor `STRATA_CPU_GOVERNOR=1` ([`basalt#878`](https://github.com/jesdga95/basalt/pull/878), [@Schumi08](https://github.com/Schumi08); proposed upstream as [#8557](https://github.com/Niko1221/Strata/issues/8557)) and opt-in per-phase answer temperature `STRATA_ANSWER_TEMP` ([`basalt#1664`](https://github.com/jesdga95/basalt/issues/1664), [@bcesarx](https://github.com/bcesarx)).
- **Inspired by NInfer ([`Neroued/ninfer`](https://github.com/Neroued/ninfer)):** CUDA RMSNorm weight load hoisting ([`ninfer#150`](https://github.com/Neroued/ninfer/pull/150), [@MichaelDementii](https://github.com/MichaelDementii)) and post-parse missing required tool-arg validation ([`ninfer#451`](https://github.com/Neroued/ninfer/pull/451), [@Copter64](https://github.com/Copter64)).
- **Inspired by XeStrata ([`MistVVK/XeStrata`](https://github.com/MistVVK/XeStrata)):** SYCL Xe2 SIMD16 zero-spill GDN split/commit/replay kernels with SLM barriers (`STRATA_XMX_SG16`, from `XeStrata@29751553`).
- **Model & Drafter Ecosystem:** [**RadixArk/Qwen4-35B-A3B-Dflash2**](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2), **Qwen**, **Unsloth** (`UD-IQ2_XXS`, `UD-IQ3_XXS`, `UD-Q4_K_XL`), and **ISTA-DASLab** (`GSQ-RCO-IQ1_M`).

---

## Environment Switches (Raw Binary Defaults vs My Active Setup Flags)

| Env Var / Flag | Source | Raw Binary Default | Effect |
| :--- | :---: | :---: | :--- |
| `STRATA_TOOL_ORDER=1` | Fork (`#8394`) | Off | Preserve exact model parameter key order in streamed SSE `tool_args` (prefix-cache safe for OpenCode) |
| `STRATA_DF2_HEAD=native` | Upstream + Fork | Off | Share target's native LM head for DFlash2 (saves VRAM; fork allows standalone start without `draft_vocab.bin`) |
| `STRATA_DF2_KV_BF16` | Fork (`#9075`, SYCL) | On | BF16 DFlash2 KV ring on SYCL (`-50%` ring VRAM/BW, `+2.9–4.0%` decode; `0` opts out) |
| `STRATA_HC_BF16TC=1` | Mainline (`#8159`) | Off | 2.3x faster BF16 hyper-connection read on `sm_80+` (RTX 30/40/50; do **not** set on Turing `sm_75`) |
| `STRATA_CPU_GOVERNOR=1` | Fork (Basalt `#878`) | Off | Windows CPU expert-pool workers run at `BelowNormal` priority + `50 us` spin cap |
| `STRATA_RESIDENT_HEADROOM_GIB` | Upstream | `4` (GiB) | Extra RAM headroom for `--resident-experts`; set to `5` on 32 GB Windows PCs to prevent `pinned-memory-exhausted` |
| `STRATA_LOOP_MTP=1` | Fork (`#8481`) | Off | Allow Qwen4 MTP alongside `--loop-adapter` (superseded by faster Loop + DFlash2) |
| `STRATA_ANSWER_TEMP=<float>` | Fork (Basalt `#1664`) | Off | Switch decode temperature right after `</think>` |
| `--spec 7` | Upstream | `4` | 7-draft DFlash2 window on 64-row CUDA builds (replaces legacy `STRATA_DF2_SPEC7=1`) |
| `STRATA_DF2_ATTN_MODE=noncausal` | Upstream | `causal` on `q4_lite` | Non-causal drafter attention; the causal default cost `-4.7%` decode on my 3090 |
| `STRATA_MOE_SH9=1` | alesha-pro + `#8778` | On | SH9 MoE kernels (wins after `#8778`'s rework) |
| `STRATA_Q8_V70`, `STRATA_MMVQ_IL_86Q`, `STRATA_ATTN_PF`, `STRATA_HC_Q8_UP32`, `STRATA_UC_SWZ` | PR `#8778` | Off | Opt-in bit-exact `sm_86` kernel switches (`+2.8%` decode, `+2.3%` cold prefill on `UD-IQ3_XXS`) |
| `STRATA_CUDA_STACK_BYTES=256` | PR `#9092` | Default | Limit per-thread CUDA stack (`-92 MiB` VRAM on 3090; `+1.8%` decode / `-6 s` load on Flash-Next) |
| `STRATA_PF_R16=1`, `STRATA_PF_DM16=1` | PR `#9081` | Off | Zero-VRAM R16 residual & DM16 combine (`+1.6%` Full decode; never enable `STRATA_PF_FUSE_COMBINE_WRITE=1`) |
| `STRATA_NV8211=1` + `sm_120` bit-exact pack | Upstream | Off on `sm_86` | Once `+12.8%` on Turbo; on the 2026-12-24 engines it costs decode (Turbo `348.5` without vs `327.9` with, Full DPO `295.5` vs `286.8`, Full Loop ON `185.2` vs `174.4`; identical decode PPL) |
| `STRATA_BF16_TC=1` | Upstream | Off | BF16 Tensor Core path; neutral on stock boot, best under GPU-Unlock UEFI (`331.5` tg, `5,166.8` cold pp) |
| `STRATA_VHEAD_BITPLANE=1` | Upstream + fork fix (`#9151`) | Off | Exact bit-plane LM head. Needs the fork's per-window fix (unfixed builds blow PPL to `1.81M`); `+3.3%` decode on Turbo, `+285 MiB` VRAM; off on Gaming |
| `STRATA_IQ_SUB64` | PR `#8945` | Auto on `sm_86` | i-quant 64-wide sub-block decode (`+1.4%` decode, `+3.6%` edit on Turbo; `0` turns it off) |
| `STRATA_SYCL_EXPERT_VMM=1` | jielin99 (`b995cc3b6`, SYCL) | Off | Windows UMA: expert cache as one fixed virtual range of 1 GiB Level Zero chunks (`+9%` prompt on Arc 140V) |
| `STRATA_XMXG_SMALL_BELOW=<rows>` | Fork (SYCL) | `96` | Xe2 grouped-XMX prompt kernel uses the Small tile below this mean rows per expert; `100000` (always Small) is `+5%` prompt on Arc 140V |
| `STRATA_STAGER_SLEEP=1`, `STRATA_STAGER_THREADS=8` | Fork (`2ec7e3210`) | Off | Extends `STRATA_CPU_GOVERNOR=1` to prefill Stager threads (`BelowNormal` + sleep), cutting idle/gaming CPU load |
| `STRATA_GDN_SPLIT=16` | alesha-pro (`#8311`) | Auto | Batched GDN QFUSE group split |
| `--lookup-max-t 64` | Upstream | `16` | Let SuffixDrafter fill the 64-row verify window (needs `-DSTRATA_WINDOW_MAX_T=64`) |
| `--qsa-photon` | PR `#8511` | Off | PHOTON-Hopfield Zero-Drop QSA residual for >64K long context (shrinks chunk size under tight VRAM) |
| `idle_unload_s` / `--idle-unload` | Upstream | Off | Unload model after N idle seconds and return VRAM |
| `reasoning_loop_recovery` | Upstream | Off | `stop` or `recover` when thinking repeats itself (checked every 512 tokens) |

### Exact Flags Active on My Setups (ON vs OFF vs Opt-In)
- **RTX 3090 Qwen4 Gaming (`:8084`, 64K, 9 GB reserve, Loop ON + DFlash2 + Knapsack):**
  - **ON:** `STRATA_DF2_HEAD=native`, `STRATA_TOOL_ORDER=1`, `STRATA_HC_BF16TC=1`, `STRATA_CPU_GOVERNOR=1`, `STRATA_STAGER_SLEEP=1`, `STRATA_STAGER_THREADS=8`, `STRATA_CUDA_STACK_BYTES=256`, `STRATA_PF_R16=1`, `STRATA_PF_DM16=1`, Knapsack profile (`expert-profile-q4-knapsack-loop.bin`), `--draft-tap block-input --spec 7 --draft-conf 0.5`, Wave A tuning (`STRATA_DF2_ATTN_MODE=noncausal`, `STRATA_GDN_SPLIT=16`, `--lookup-max-t 64`), and the six `#8778` switches (`STRATA_MOE_SH9=1`, `STRATA_Q8_V70=1`, `STRATA_MMVQ_IL_86Q=1`, `STRATA_ATTN_PF=1`, `STRATA_HC_Q8_UP32=1`, `STRATA_UC_SWZ=1`).
- **RTX 3090 Qwen4 Full-VRAM (`:8085`, 256K, Loop ON + DFlash2 + Knapsack):**
  - **ON:** Same as Gaming with `--draft-conf 0.35`, minus CPU/Stager governor flags, plus `STRATA_VHEAD_BITPLANE=1`.
  - **OFF:** `STRATA_CPU_GOVERNOR` (100% of all `10,240/10,240` experts sit in 24 GB VRAM) and Turbo's `sm_120` unlock pack (slows Loop ON decode `-2%` to `-3.4%`).
- **RTX 3090 Qwen4 Full-VRAM Turbo (`:8085`, 256K, Loop OFF + DFlash2 + Knapsack):**
  - **ON:** Same as Full-VRAM with Loop 2-pass disabled. The 15-flag `sm_86` unlock pack (`STRATA_NV8211` and company) was removed 2026-12-24: on the rebuilt engine it is `3-6%` slower at decode.
  - **Also ON since 2026-12-10:** `STRATA_VHEAD_BITPLANE=1` (with the `#9151` fix).
  - **OFF (tested & rejected):** `STRATA_HC_Q8/SOA128` (`257.8` tg), `STRATA_PF_FUSE_COMBINE_WRITE=1` (broke edit `427.4`), `STRATA_ADAPT_ALL`, `STRATA_BATCH_PLE_OVERLAP=1`, `Q8_0` PLE shard (`-6.1%` speed for `-0.099` PPL).
- **RTX 3090 Flash-Next `IQ1_M` *(retired)*:**
  - Archived after `qwen4_gaming` beat it `6/10` vs `5/10` on hard coding H2H at `1.75×` speed (`107.2` tg with `STRATA_CUDA_STACK_BYTES=256`). Keep `STRATA_CPU_GOVERNOR` **OFF** if re-enabling.
- **Arc 140V SYCL (`:8084`, 64K, `UD-IQ2_XXS`, DFlash2):**
  - **ON:** `SYCL_UR_USE_LEVEL_ZERO_V2=0`, `STRATA_VERIFY_NO_HOST=1`, `STRATA_MIRROR_MIB=11264`, `STRATA_UMA_HEADROOM_GIB=8`, `ZES_ENABLE_SYSMAN=1`, `STRATA_CPU_GOVERNOR=1`, `STRATA_TOOL_ORDER=1`, `SYCL_CACHE_PERSISTENT=0`, `STRATA_SPIN_MAX=100000000`, `ONEAPI_DEVICE_SELECTOR=level_zero:gpu`, `STRATA_PF_XMX=2`, `STRATA_WINDOW_SYNC=0`, `STRATA_SYCL_EXPERT_VMM=1`, `STRATA_XMXG_SMALL_BELOW=100000` (`STRATA_DF2_KV_BF16=1` default on).
  - **OFF (tested & rejected in Rounds 15 & 17):** `GR_*`, `GDN_STATE_COMMIT=1`, `EXPERT_STAGE=1`, `DMA_BATCH=2`, `MIRROR_ADAPT=1` (`-2%`), `--spec 6/7`, `STRATA_SYCL_IQ2_XXS_I8=1`, `STRATA_PRIVATE_GU_XXS_PACKED=1` (`-15%` pp), `STRATA_PRIVATE_B60_DECODE_LAYOUT=1` (fails on iGPU).
- **Kept opt-in across all profiles:** `STRATA_ANSWER_TEMP`, `reasoning_loop_recovery`, `--qsa-photon` (`-25%` prefill on Gaming due to `4096 -> 2048` chunk shrink), `STRATA_LOOP_MTP=1` (Loop + DFlash2 is faster and uses less VRAM).

---

## Building From Source

### NVIDIA CUDA (Windows — RTX 3090 `sm_86`, Turing `sm_75`, etc.)
See upstream [docs/SOURCE_INSTALL.md](docs/SOURCE_INSTALL.md) for prerequisites. Tested with CUDA `13.5.37` + MSVC `14.44`:

```bash
# Qwen4-35B-A3B engine (q4_lite; change 86 -> 75 for Turing, 89 for Ada, 120 for Blackwell)
# Drop -DSTRATA_WINDOW_MAX_T=64 on 6-8 GB cards to keep the 16-row default.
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

### Windows Intel Arc / Lunar Lake (`Core Ultra 258V` / Arc 140V) SYCL Build
Requires **Intel oneAPI DPC++ (`icx` 2026.1+)** + VS Build Tools (`STRATA_SYCL_NO_ONEMKL=ON` is default on Windows):

```bat
cmake -G Ninja -S engine/sycl -B build-q4-sycl-lnl ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=icx -DCMAKE_CXX_COMPILER=icx ^
  -DSTRATA_GEOMETRY=q4_lite -DSTRATA_SYCL_NO_ONEMKL=ON -DSTRATA_SYCL_PARITY=OFF ^
  -DSTRATA_SYCL_AOT=lnl
cmake --build build-q4-sycl-lnl --target strata -j 6
```

---

## License

MIT License — same as upstream [**Niko1221/Strata**](https://github.com/Niko1221/Strata). See [LICENSE](LICENSE).
Copyright (c) 2026 Niko1221 and the Strata contributors.
