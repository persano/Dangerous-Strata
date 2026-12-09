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
>   - `bleeding-edge` *(default)* — synced to upstream **`v0.2.29`** (`3c18849d1`) with active fork patches on top.
>   - `main` — clean mirror of `Niko1221/Strata@main` (`209be8e61`, untouched).
>   - `backup/bleeding-edge-pre0176` — historical `0.1.75` snapshot.
> - **Full history & credits:** See [**docs/DANGEROUS_STRATA_PATCHES.md**](docs/DANGEROUS_STRATA_PATCHES.md) for the complete PR ledger (merged-to-mainline vs fork-only) and [**docs/DANGEROUS_STRATA_FINDINGS.md**](docs/DANGEROUS_STRATA_FINDINGS.md) for all A/B logs.

---

## Current Benchmarks

### Desktop — RTX 3090 24 GB (`sm_86` @ 250 W, Ryzen 7 5800X3D, CUDA `13.5.37`, `v0.2.29` + `#8778`)
Measured back to back on an idle PC (`Run-BaselineAB.py` 3.8K LRU prompt + code-edit + ~11.4K cold prefill, and `Run-QualityEval.py` 8-tool / 8-intel greedy eval; `0` JSON errors and `0` leaked XML across all rows):

| Profile | Build & Active Stack | Decode (`tg`) | Code-Edit | Cold Prefill (`pp`) | Peak VRAM | 16-Task Eval (Tool / Intel) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Qwen4 Gaming (`:8084`, 64K)** | Stock `0.1.74` · 15 GB reserve · No Draft *(baseline)* | `65.2 tok/s` | — | `1,437.2 tok/s` | `9,516 MiB` | `14/16` (`7/8` · `7/8`) |
| **Qwen4 Gaming (`:8084`, 64K)** | **Dangerous Strata** · 9 GB reserve · Loop ON · DFlash2 · `#8778` · Gov ON | **`194.4 tok/s`** | **`720.1 tok/s`** | **`2,947.9 tok/s`** | `15,374 MiB` | **`16/16`** (`8/8` · `8/8`) |
| **Qwen4 Full (`:8085`, 256K)** | Stock `0.1.74` · Loop ON · No Draft *(baseline)* | `98.7 tok/s` | — | `1,637.5 tok/s` | `22,774 MiB` | — |
| **Qwen4 Full (`:8085`, 256K)** | **Dangerous Strata** · Loop ON · DFlash2 · `#8778` · Gov OFF | **`195.3 tok/s`** | **`741.8 tok/s`** | **`3,001.5 tok/s`** | `22,564 MiB` | **`16/16`** (`8/8` · `8/8`) |
| **Qwen4 Turbo (`:8085`, 256K)** | **Dangerous Strata** · Loop OFF · DFlash2 · `#8778` · Gov OFF | **`289.2 tok/s`** | **`882.1 tok/s`** | **`4,460.6 tok/s`** | `21,324 MiB` | **`16/16`** (`8/8` · `8/8`) |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | Stock `0.1.70` · DFlash2 *(baseline)* | `70.0 tok/s` | — | `1,956.2 tok/s` | `22,434 MiB` | `14/16` (`7/8` · `7/8`) |
| **Flash-Next `IQ1_M` (`:8080`, 256K)** | **Dangerous Strata** · DFlash2 · `SPEC_FIXED=1` · Headroom 5 GiB · Gov OFF | **`105.5 tok/s`** | **`161.4 tok/s`** | **`2,171.6 tok/s`** | `22,034 MiB` | **`15/16`** (`8/8` · `7/8`) |

*(Both Loop ON and Loop OFF Qwen4 profiles run DFlash2 + Knapsack + `#8778`. Gaming retains `99.5%` of Full's decode while freeing `7.2 GiB` VRAM, with foreground 60 fps CPU chunk p50 `5.74 ms` vs `5.67 ms` idle under `STRATA_CPU_GOVERNOR=1`.)*

### Laptop — Intel Core Ultra 7 258V / Arc 140V iGPU (`lnl`, 32 GB Unified RAM, SYCL `v0.2.29`)
Driver `32.0.101.9175`, ~70% (`22 GB`) Shared GPU Memory Override, `--kv k8v4`, `--spec 4`, DFlash2 + `bleeding-edge` `terminal/` (`STRATA_TOOL_ORDER=1`):

| Setup | 6-Task Harness | 16-Task Eval (Tool / Intel) | RAM Used (Free) | Prefill (`t2pp` / 4.5K Needle) | Decode (`t1` / `t2` / `t4` · 16-Task Avg) | Draft Accept |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Upstream `v0.2.29` + `#8639` · `UD-IQ3_XXS` MTP** *(before `#8920`)* | `6/6` | — | — | `314.9 tok/s` | `24.5 / 20.0 / 24.0 tok/s` | `28%` |
| **`bleeding-edge` (`v0.2.29` + `#8920`) · `UD-IQ3_XXS` MTP** | `6/6` | — | — | `323.2 tok/s` | `34.4 / 29.9 / 34.0 tok/s` | `58%` |
| **`sycl-live` · `UD-IQ3_XXS` (32K, DFlash2)** | `6/6` | `15/16` (`7/8` · `8/8`) | `20.1 GB` (`3.4 GB`) | `315.8–318.7` / `315.3 tok/s` | `41.7 / 36.1 / 43.4` · `37.5 tok/s` | `76%` |
| **`bleeding-edge` (`build-sycl-fork`) · `UD-IQ2_XXS` (64K, DFlash2 + BF16 KV ring, daily default)** | **`6/6`** | **`16/16`** (**`8/8`** · **`8/8`**) | **`14.2 GB`** (**`11.5–11.9 GB`**) | **`270.6–310.3`** / **`312.0 tok/s`** | **`40.9 / 38.0 / 42.1`** · **`37.1–38.0 tok/s`** | **`77%`** |

### Runtime LoRA Adapters (`--lora` / `--lora-scaled`, Both CUDA & SYCL)
Loads llama.cpp-format LoRA GGUFs at startup (`tools/peft_lora_to_gguf.py` converts PEFT `q/k/v/o_proj` + `lm_head`) and applies them on GDN `ssm_out`, QSA `attn_q/k/v/o`, `output.weight`, and MTP/DFlash2 draft heads with per-request `lora=0|1` switching:
- **RTX 3090 CUDA:** `26 MiB` VRAM, `~1.7%` decode overhead, `1.000` top-1 agreement vs offline merge, byte-identical output at `scale=0` (`16/16` on Turbo/Full/Gaming).
- **Arc 140V SYCL:** `26.3 MiB` VRAM, `~1.5–3%` decode overhead (`39.5 / 38.8 / 41.1 tok/s`), `6/6` pass, exact base output lengths at `scale=0`.

---

## What's Active on Top of Upstream `v0.2.29`

- **CUDA `sm_86` & Speculation:** nentor's `#8778` kernel switches (`SH9`, `Q8_V70`, `MMVQ_IL_86Q`, `ATTN_PF`, `HC_Q8_UP32`, `UC_SWZ`), `alesha-pro` Wave A (`SuffixDrafter` v5 + 64-row verify windows + batched GDN QFUSE + `w2_3090` GR), Knapsack `hits/MiB` profiling (`#8213`), `STRATA_HC_BF16TC=1` (`#8159`), Windows buffered PLE I/O (`#8456`), and standalone DFlash2 `head_native` with Loop ON.
- **Intel Arc / Lunar Lake SYCL:** Windows shared-memory iGPU port (`#4712`), Qwen4 DFlash2 geometry (`#8484`), PLE-gather + `/fp:precise` fix (`#8639`), discrete-only B60 Q8 cache fix (`#8920`), SYCL DFlash2 TUI enablement (`#8930`), **DFlash2 BF16 KV ring** (`#9075`, `-50%` ring VRAM/BW, `+2.9–4.0%` decode), `fuse_head_gr` `mix_q8` fix, and **external LoRA** (`lora.dp.cpp`).
- **Tool Calling, Caching & Desktop UX:** `STRATA_TOOL_ORDER=1` (prefix-cache-safe SSE key order), Qwen4 cross-session root cache (`#7919`), `ToolMarkupHold` + inline `<tool_call>` rescue, `qwen4_mtp_mode: "off"` DFlash2 preservation (`#9008`), Windows Gaming CPU Governor (`STRATA_CPU_GOVERNOR=1`, Basalt `#878`), and 6 open frontend/parser PRs.

*(Full PR-by-PR attribution, upstream sync dates, and merged-to-mainline archive: [**docs/DANGEROUS_STRATA_PATCHES.md**](docs/DANGEROUS_STRATA_PATCHES.md).)*

---

## Key Active Flags

| Setup | Active Flags |
| :--- | :--- |
| **RTX 3090 Qwen4 Gaming (`:8084`, 9 GB reserve)** | `STRATA_DF2_HEAD=native`, `STRATA_TOOL_ORDER=1`, `STRATA_HC_BF16TC=1`, `STRATA_CPU_GOVERNOR=1`, `STRATA_DF2_ATTN_MODE=noncausal`, `STRATA_GDN_SPLIT=16`, `--draft-tap block-input --spec 7 --draft-conf 0.5 --lookup-max-t 64`, six `#8778` switches (`STRATA_MOE_SH9=1`, `STRATA_Q8_V70=1`, `STRATA_MMVQ_IL_86Q=1`, `STRATA_ATTN_PF=1`, `STRATA_HC_Q8_UP32=1`, `STRATA_UC_SWZ=1`), Knapsack profile. |
| **RTX 3090 Qwen4 Full / Turbo (`:8085`)** | Same as Gaming with `STRATA_CPU_GOVERNOR` **OFF**, `--draft-conf 0.35`, and Loop ON (Full) or OFF (Turbo). |
| **RTX 3090 Flash-Next `IQ1_M` (`:8080`)** | `STRATA_L3_PF=1`, `STRATA_TOOL_ORDER=1`, `STRATA_HC_BF16TC=1`, `STRATA_SPEC_FIXED=1`, `STRATA_RESIDENT_HEADROOM_GIB=5`, `STRATA_CPU_GOVERNOR` **OFF** (costs `-15%` when 48% of experts run on CPU). |
| **Arc 140V SYCL (`:8084`, 64K)** | `SYCL_UR_USE_LEVEL_ZERO_V2=0`, `STRATA_VERIFY_NO_HOST=1`, `STRATA_MIRROR_MIB=11264`, `STRATA_UMA_HEADROOM_GIB=8`, `ZES_ENABLE_SYSMAN=1`, `STRATA_CPU_GOVERNOR=1`, `STRATA_TOOL_ORDER=1`, `SYCL_CACHE_PERSISTENT=0`, `STRATA_SPIN_MAX=100000000`, `ONEAPI_DEVICE_SELECTOR=level_zero:gpu`, `STRATA_PF_XMX=2`, `STRATA_WINDOW_SYNC=0` (`STRATA_DF2_KV_BF16=1` is on by default). |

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
