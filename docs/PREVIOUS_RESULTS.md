# Dangerous Strata — Previous & Historical Benchmark Results

Archived baselines, superseded setups, and intermediate A/B tables moved out of [`README.md`](../README.md) so the main README stays focused on the latest active numbers. For full per-round experiment notes and rejected flags, see [`docs/DANGEROUS_STRATA_FINDINGS.md`](DANGEROUS_STRATA_FINDINGS.md).

---

## Pre-Wave-E Desktop Results (2026-12-09, engine `0.1.78` + `#8778`, RTX 3090 @ 250 W)

| Profile | Active Stack | Decode (`tg`) | Code-Edit | Cold Prefill (`pp`) | Peak VRAM | 16-Task Eval (Tool / Intel) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming (`:8084`, 64K)** | `UD-IQ3_XXS` · 9 GB reserve · Loop ON · DFlash2 · `#8778` · Gov ON | `194.4 tok/s` | `720.1 tok/s` | `2,947.9 tok/s` | `15,374 MiB` | `16/16` (`8/8` · `8/8`) |
| **Qwen4 Full (`:8085`, 256K)** | `UD-IQ3_XXS` · Loop ON · DFlash2 · `#8778` · Gov OFF | `195.3 tok/s` | `741.8 tok/s` | `3,001.5 tok/s` | `22,564 MiB` | `16/16` (`8/8` · `8/8`) |
| **Qwen4 Turbo (`:8085`, 256K)** | `UD-IQ3_XXS` · Loop OFF · DFlash2 · `#8778` · Gov OFF | `289.2 tok/s` | `882.1 tok/s` | `4,460.6 tok/s` | `21,324 MiB` | `16/16` (`8/8` · `8/8`) |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | `GSQ-RCO-IQ1_M` · DFlash2 · `SPEC_FIXED=1` · Headroom 5 GiB · Gov OFF | `105.5 tok/s` | `161.4 tok/s` | `2,171.6 tok/s` | `22,034 MiB` | `15/16` (`8/8` · `7/8`) |

---

## Historical Stock Baselines (RTX 3090 24 GB, `sm_86`, Windows 11)

| Profile | Stock Build | Decode (`tg`) | Cold Prefill (`pp`) | Peak VRAM | 16-Task Eval (Tool / Intel) |
| :--- | :--- | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming (`:8084`, 64K, 15 GB reserve)** | Stock engine `0.1.74` · Loop ON · No Draft | `65.2 tok/s` | `1,437.2 tok/s` | `9,516 MiB` | `14/16` (`7/8` · `7/8`) |
| **Qwen4 Full-VRAM (`:8085`, 256K)** | Stock engine `0.1.74` · Loop ON · No Draft | `98.7 tok/s` | `1,637.5 tok/s` | `22,774 MiB` | — |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | Stock engine `0.1.70` · DFlash2 | `70.0 tok/s` | `1,956.2 tok/s` | `22,434 MiB` | `14/16` (`7/8` · `7/8`) |

---

## Wave A+B A/B (`3.8K` LRU Prompt + Code-Edit Probe, RTX 3090, Turbo, Loop OFF)

| Build | Flags | Decode | Code-Edit Decode | Cold Prefill | VRAM |
| :--- | :--- | :---: | :---: | :---: | :---: |
| Before Wave A (16-row) | — | `271.0–275.0 tok/s` | `545.5–553.1 tok/s` | `3,576–3,797 tok/s` | `21.2–22.1 GB` |
| Wave A+B, 64-row | none | `252.7 tok/s` | `582.8 tok/s` | `3,830 tok/s` | `21.2 GB` |
| **Wave A+B, 64-row (shipped)** | `SPEC7=1` · `SH9=0` · `GDN_SPLIT=16` · `--lookup-max-t 64` | **`282.0–285.4 tok/s`** | **`707.7–721.5 tok/s`** | **`3,822–3,887 tok/s`** | `21.4 GB` |

*(Gaming `:8084` with the old 15 GB reserve ran `118.3–119.3 tok/s` decode, `304–313` code-edit, and `2,585 tok/s` cold prefill before cutting reserve to 9 GB.)*

---

## Runtime LoRA A/B (`--lora`, RTX 3090, 2026-12-08)

3.8K "LRU cache with TTL expiry" prompt, median of 3 runs:

| Config | Before (pre-LoRA engine) | LoRA engine, no `--lora` | LoRA engine, adapter at `scale=0` | Adapter on |
| :--- | :---: | :---: | :---: | :---: |
| Turbo | `289.1 tok/s` | `289.2 tok/s` | `282.4 tok/s` (`287.4` without, same run), byte-identical | `301.7 tok/s` |
| Full (Loop) | `191.5 tok/s` | `192.3 tok/s` | — | `183.1 tok/s` |
| Gaming (Loop) | `197.1 / 197.3 tok/s` | `197.6 / 197.1 tok/s`, byte-identical | — | `189.1 / 187.2 tok/s` |

---

## 16-Task Auto-Graded Tool-Calling & Intelligence Eval Breakdown (RTX 3090, Greedy `temp=0.0`)

| Model & Build | Peak VRAM | Tool (`8`) | Intel (`8`) | Total (`16`) | Avg Decode | 4.5K Needle `pp` | Turn-2 Tool TTFT |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming** · Stock engine `0.1.74` (15 GB reserve) | `9.5 GB` | `7/8` | `7/8` | `14/16` | `72.6 tok/s` | `1,346.1 tok/s` | `0.664 s` |
| **Qwen4 Gaming** · **Dangerous Strata** engine `0.1.78` (9 GB reserve, Loop ON) | `15.0 GB` | **`8/8`** | **`8/8`** | **`16/16`** | **`154.7 tok/s`** | **`2,495.8 tok/s`** | **`0.221 s`** |
| **Qwen4 Full-VRAM** · **Dangerous Strata** engine `0.1.78` (Loop ON) | `22.0 GB` | **`8/8`** | **`8/8`** | **`16/16`** | **`164.2 tok/s`** | **`2,621.6 tok/s`** | **`0.198 s`** |
| **Qwen4 Full-VRAM Turbo** · **Dangerous Strata** engine `0.1.78` (Loop OFF) | `20.8 GB` | **`8/8`** | **`8/8`** | **`16/16`** | **`263.8 tok/s`** | **`4,047.0 tok/s`** | **`0.149 s`** |
| **Flash-Next `IQ1_M`** · Stock engine `0.1.70` | `22.4 GB` | `7/8` | `7/8` | `14/16` | `89.2 tok/s` | `1,958.5 tok/s` | `0.375 s` |
| **Flash-Next `IQ1_M`** · **Dangerous Strata** engine `0.1.78` (`SPEC_FIXED=1`) | `21.5 GB` | **`8/8`** | `7/8` | **`15/16`** | **`98.8 tok/s`** | **`2,009.6 tok/s`** | **`0.356 s`** |

---

## Previous Laptop SYCL Setups (Intel Core Ultra 7 258V / Arc 140V, 32 GB Unified RAM)

| Setup (Superseded) | 6-Task Harness | 16-Task Eval (Tool / Intel) | RAM Used (Free) | Prefill (`t2pp` / 4.5K Needle) | Decode (`t1` / `t2` / `t4` · 16-Task Avg) | Draft Accept |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Upstream engine `0.1.78` + `#8639` · `UD-IQ3_XXS` MTP** *(before `#8920`)* | `6/6` | — | — | `314.9 tok/s` | `24.5 / 20.0 / 24.0 tok/s` | `28%` |
| **`bleeding-edge` (engine `0.1.78` + `#8920`) · `UD-IQ3_XXS` MTP** | `6/6` | — | — | `323.2 tok/s` | `34.4 / 29.9 / 34.0 tok/s` | `58%` |
| **`sycl-live` · `UD-IQ3_XXS` (32K, DFlash2, upstream terminal)** | `6/6` | `15/16` (`7/8` · `8/8`) | `20.1 GB` (`3.4 GB`) | `315.8–318.7` / `315.3 tok/s` | `41.7 / 36.1 / 43.4` · `37.5 tok/s` | `76%` |
| **`sycl-live` · `UD-IQ2_XXS` (64K, DFlash2, upstream terminal)** | `6/6` | `15/16` (`7/8` · `8/8`) | `15.2 GB` (`8.5 GB`) | `310.0–328.0` / `312.0 tok/s` | `39.7 / 36.7 / 40.6` · `36.8 tok/s` | `76–84%` |
| **Bonsai 2.5 Ternary 27B (128K, llama.cpp Vulkan)** | — | `14/16` (`7/8` · `7/8`) | `14.0 GB` (`9.6 GB`) | — / `225.9 tok/s` | — · `26.8 tok/s` | — |
