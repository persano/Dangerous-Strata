# Dangerous Strata — Test Findings

Everything I measured while building the `bleeding-edge` branch: what helped, what did not, what regressed, and a few
things that surprised me. Written so that upstream Strata (or anyone porting these patches) can reuse the numbers
without repeating the work.

**Hardware for every number below:** Windows 11, RTX 3090 24 GB (`sm_86`, 82 SMs), Ryzen 7 5800X3D (AVX2), 32 GB RAM,
CUDA 13.5.37, MSVC 14.44. Model: Qwen4-35B-A3B `UD-IQ3_XXS` unless stated otherwise.

## How I measured

- **Speed A/B** (`scripts/Run-BaselineAB.py` in my workspace): every arm starts its own server, runs a 3.8K-token code
  prompt three times (decode `tg`, cold prefill `pp`), a code-edit probe twice (`edit`, the SuffixDrafter case: the
  answer mostly repeats the prompt), and the I2 modular-math task at 512 and 1024 output tokens. Then it stops the
  server and the next arm starts on an idle GPU.
- **Quality, teacher-forced** (`terminal/tools/quant_quality.py`): 4,995 positions over five segments (code, docs,
  English, multilingual, agent transcripts). Reports perplexity, top-1 agreement and KL against a reference run.
  There is no BF16 reference on my machine; the reference is the `UD-IQ3_XXS` Turbo config (Loop off).
- **Quality, end to end**: my 16-task greedy eval (8 tool-calling, 8 reasoning/coding tasks, auto-graded).
- **Noise:** decode is stable to about ±1–2% run to run. Code-edit to about ±2%. Cold prefill to about ±1%.
  The *cached-prompt* prefill number (second and third run of the same prompt) swings between 60k and 120k tok/s
  for the same binary, so I do not use it for decisions — I made that mistake once (see PR14 below).

## Summary table (Turbo profile: Loop off, DFlash2, 256K, all experts in VRAM)

| Arm | Build | Flags | Decode | Code-edit | Cold prefill | VRAM |
| :--- | :--- | :--- | ---: | ---: | ---: | ---: |
| `base` | pre-Wave-A (`pre-wave-ab`) | none | 271.0 | 545.5 | 3,576 | 22,052 MiB |
| `base_again` | same, rerun at the end | none | 275.0 | 553.1 | 3,797 | 21,198 MiB |
| `w16_noflags` | Wave A+B, 16-row windows | none | 270.0 | 568.1 | 3,640 | 22,046 MiB |
| `w16_sh9off_gdn16` | Wave A+B, 16-row | `SH9=0`, `GDN_SPLIT=16` | 279.2 | 571.1 | 3,801 | 21,200 MiB |
| `w64_noflags` | Wave A+B, 64-row windows | none | **252.7** | 582.8 | 3,830 | 21,172 MiB |
| **`w64_current`** | **Wave A+B, 64-row (shipped)** | **`SPEC7=1`, `SH9=0`, `GDN_SPLIT=16`, `--lookup-max-t 64`** | **282.0–285.4** | **707.7–721.5** | **3,822–3,887** | 21,448 MiB |
| `w64_sh9on` | 64-row | as shipped but `SH9=1` | 273.2 | 710.5 | 3,830 | 21,440 MiB |

Shipped config versus the old binary: decode **+3–5%**, code-edit **+30%** (≈550 → ≈714 tok/s), cold prefill
**+1–7%**, VRAM about +250 MiB (21,448 vs 21,198 MiB for `base_again`). VRAM here is whole-GPU `nvidia-smi` read after each arm;
the idle desktop baseline dropped ~850 MiB between arms 2 and 3, so compare against `base_again`, not the first `base` row.

## Findings

### 1. The 64-row verify window only pays off together with the tuning flags

- 64-row windows **without** the flags lose 6% decode against 16-row (252.7 vs 270.0).
- 64-row windows **with** `STRATA_DF2_SPEC7=1`, `STRATA_MOE_SH9=0`, `STRATA_GDN_SPLIT=16` and `--lookup-max-t 64`
  are the fastest arm on both decode and code-edit.
- `SPEC7=1` is required on 64-row builds: upstream `dbe93dbba` turns the 7-draft DFlash2 path off by default there.
- The 64-row build needs `-DSTRATA_WINDOW_MAX_T=64` *and* a bigger MSVC main stack: without `/STACK:16777216` the
  server dies at startup with `0xC00000FD` (stack overflow). Fix: `286369f47`.

### 2. `STRATA_MOE_SH9` hurts on `UD-IQ3_XXS`

`SH9=1` costs about 3% decode on Turbo (273.2 vs 282.0) and 3–4% with the RadixArk drafter variants. The SH9 kernels
were written for the GSQ-RCO `IQ2_*` experts; on Unsloth's i-quants the default path is better. I ship `SH9=0`.

### 3. The tuning flags matter for the drafter too

Removing all three flags from the DFlash2 Turbo run costs 5% decode (260.1 vs 272.9) and **20% code-edit**
(569.8 vs 707.6). Turning only `SPEC7` off costs about 3% decode with code-edit unchanged.

### 4. "300 → 700 tok/s" was an overstatement; the real Wave A gain is +30% on code edits

An earlier summary of this work claimed code-edit speed went from about 300 to about 700 tok/s. The old binary
measured on the same probe gives 545–553 tok/s, so the real gain from Wave A (SuffixDrafter v5 + 64-row windows +
flags) is about +30%. The ~300 number was plain decode on a different prompt.

### 5. The "I2 regression" was a token budget, not a numerics bug

After Wave A the 16-task eval dropped to 15/16 because the I2 modular-math task failed. Every binary — including the
pre-Wave-A one — fails I2 at 512 output tokens and passes at 1024: the model's reasoning is correct (`4^4 ≡ 9 mod 13`)
but it runs out of budget before printing `ANSWER:`. The answer sits right at the 512-token edge, so some runs
(mostly Gaming) just fit and others just miss. Not a correctness regression.

### 6. GSQ-RCO `IQ3_XXS` (ISTA-DASLab, 15.5 GB): faster on Turbo, worse quality, much slower on Gaming — rejected

| | `UD-IQ3_XXS` | GSQ-RCO | GSQ-RCO + Q8_0 n-gram table |
| :--- | ---: | ---: | ---: |
| Perplexity (all) | 5.820 | 6.205 (+6.6%) | 6.154 (+5.7%) |
| Perplexity (agent transcripts) | 26.11 | 30.45 | 30.26 |
| Top-1 agreement vs UD | — | 85.4% | 85.9% |
| Turbo decode | 282–285 | 321–329 (+14–16%) | — |
| Turbo code-edit | 708–721 | 734–773 | — |
| Gaming decode | 118.3 | 88.7 (−25%) | — |
| Gaming code-edit | 308.4 | 134.2 (−56%) | — |

GSQ-RCO is smaller, so on a full-VRAM card it speeds Turbo up. On Gaming (15 GB reserve, 81% expert hit rate) the
`IQ1_M` CPU path is far slower than the `IQ3_XXS` AVX2 path and the speedup reverses. The 6% perplexity hit — worse on
agent transcripts, which is what I use the model for — is not worth +15% on one profile. alesha's `spec8` flag set
(tuned for GSQ) gives nothing on `UD-IQ3_XXS` either (273.4 vs 284.2 decode, same code-edit).

### 7. The "sel4" DFlash2 pack is the same drafter, and the DFlash2 port costs 4%

alesha's `dflash2-q4_0-sel4.pack` (244 MB vs 267 MB for mine) produced **exactly** the same draft-acceptance counts
as my `q4_0.pack` on every prompt. It is the same RadixArk drafter with its token-selector table stored at 4 bits,
not a better-trained drafter. Speed: 272.9 vs 273.8 decode, 707.6 vs 713.0 code-edit — a wash.

The DFlash2 port commit that comes with it (alesha `e02fabb3d`: 8-KV-head geometry, q4_0 selector, 0-ULP chunk skip)
cost about 4% decode on my setup (273.8 vs 285.4) with identical acceptance. I did not adopt either.

### 8. Loop 2-pass measurably improves quality

Teacher-forced, same weights, Loop on (Gaming/Full config) versus Loop off (Turbo config):

| Segment | Loop off | Loop on | Change |
| :--- | ---: | ---: | ---: |
| code | 1.909 | 1.902 | −0.4% |
| docs | 8.633 | 8.638 | +0.1% |
| English | 5.367 | 5.332 | −0.7% |
| multilingual | 2.892 | 2.875 | −0.6% |
| agent transcripts | 26.108 | 24.777 | **−5.1%** |
| all | 5.820 | 5.742 | −1.3% |

Top-1 agreement between the two is 95.9%, so the Loop changes about one token in 25 — mostly on agent transcripts.

### 9. The Loop adapter fixes (alesha PR16 / PR1) are correct but change nothing for the shipped adapter

- `0a38b1dc2` (Alex Iordanescu): upload GDN LoRAs in the GGUF's value-head order (tiled vs grouped `v` heads).
- `3351f14cb` + `42ea5c48c`: pass the qkv width as the `kGdnQkv` LoRA stride in prefill (a local `C`, the chunk size, shadowed the qkv width; the first fix used `D`, which matches it on every shipped geometry except q4_big).

Both bugs are real but live in the **per-projection** LoRA loader (`upload_folded_lora`, the `*.lora_a/b` format).
The shipped `Qwen4-35B-A3B-Loop.safetensors` is the `strata_dual_coda_loop_v1` format (residual `attn/mlp` LoRAs +
mixers), which never reaches that code. Old and new binaries produce **bit-identical** logits (KL 0, top-1 100%,
4,995 positions) on both the Gaming and Full configs, and identical speed. I merged them anyway: they fix the other
adapter format and cost nothing.

Upstream status (checked 2026-12-07 against `Niko1221/Strata` main `209be8e61`, open PRs and issues):
- Value-head order: upstream fixed it for **Metal only** (`c85300891`, `loop_vhead_tile` in `engine/metal/src/engine/loop.inc`).
  The CUDA `loop_adapter.cu` on main still uploads in HF order. The only CUDA fix is alesha-pro's `pr16` branch, which was never opened upstream.
  PR #7610 (Looped Qwen3.8-27B) carries its own `permute_hf_to_gguf_vhead_rows` for its adapter path, but not for `upload_folded_lora`.
- `kGdnQkv` stride: main still passes `C` (`engine/src/prefill/prefill.cpp:5398`). No open PR or issue mentions it.
- Related open work on Loop, none of which touches either bug: #8336 (Loop with `--batch > 0`, five batch-path gaps),
  #8197 (alesha-v3 looped Qwen4), #8464 (keep Loop on under file aliases), #8403 (Loop silently off on a 3090 when `model_name` changes).
- I opened both fixes upstream on 2026-12-07, each on a clean branch from main: [#8548](https://github.com/Niko1221/Strata/pull/8548)
  (value-head order, authored by Alex Iordanescu) and [#8549](https://github.com/Niko1221/Strata/pull/8549) (stride, using
  `g.ssm_conv_channels`, credited to @ambu50). That build loads the shipped Loop file and gives bit-identical logits to the build without the fixes. HIP compiles the same `loop_adapter.cu` and `prefill.cpp`, so both fixes cover it; SYCL and Metal link `loop_adapter_stub.cpp` (no Loop), so they are unaffected.

### 10. PR14 (keep the expert cache at its planned size) is neutral here

Cold prefill with and without it: 3,832 vs 3,803 tok/s (Turbo), 2,589 vs 2,571 tok/s (Gaming); decode and code-edit
identical. It guards a case where the prompt-loan reserve would starve the expert cache, which none of my configs
hit. I first thought it cost 7–18% prefill, but that was the cached-prompt number (see "Noise"). Left out to keep the
stack small; harmless to add.

### 11. Wave D scan (2026-12-07): nothing new worth porting

I checked upstream, the specialized forks, Basalt / NInfer and four cross-engine ideas against my setup: RTX 3090
(`sm_86`), Qwen4 Gaming (part of the experts on CPU) and Full / Turbo (all experts in VRAM), and Flash-Next `IQ1_M`
(about 48% of experts on CPU). Upstream main is still `209be8e61`; nothing was merged since.

| # | Item | Source | Relevance to my setup | Expected gain | Bit-exact | Risk | Verdict |
| :-: | :--- | :--- | :--- | :--- | :-: | :-: | :--- |
| 1 | Loop CUDA value-head order + `kGdnQkv` stride | alesha-pro #16 / #1 | Loop configs (no effect on the shipped dual-coda file) | correctness for per-projection adapters | yes for my file | low | **Done**: in the fork, opened as #8548 / #8549 |
| 2 | MSVC `/STACK:16777216` | mine (`286369f47`) | needed by the 64-row build | crash fix | yes | none | **Done**: in the fork, posted on #8341 |
| 3 | #8212 kvg_trim refill / #8399 `--kv-grow` expert loss | upstream PRs | only with `--kv-grow`, which my configs don't use | claimed +19.8% post-peak decode | n/a | medium (overlaps #8435) | Skip (already evaluated, conflicts) |
| 4 | #8491 68 fewer kernels per round | upstream PR (draft) | decode on main | within noise, by its author | yes | medium (conflicts #8341) | Skip |
| 5 | #8416 DFlash2 Qwen4 geometry | upstream PR | DFlash2 | none: #8341 already has it | — | — | Skip (redundant) |
| 6 | #8336 Loop + `--batch` | upstream issue | only for `--batch` serving | enables a mode I don't run | — | high | Skip (no code yet) |
| 7 | #8546 3090 prefill regression in q4-lite 0.1.75.1 | upstream issue | my exact card | the report is on UD-IQ4_XS; on my UD-IQ3_XXS Turbo config the fused prompt kernels are faster (cold prefill 3,785 vs 3,333 tok/s with `STRATA_PF_FUSED=0`) | — | — | Measured: does not affect my setup |
| 8 | `--kv k8v5` | 4gbVramStrata `1ec548150` | it lives in their separate `src/fourgbvram` engine (qwen35 / gemma4), not q4_lite | VRAM between k8v4 and int8; I already have k8v4 and 24 GB | no | high (new KV format) | Skip |
| 9 | AVX2 IQ1_M / IQ4_NL multi-token, Q2_0 unpack | 4gbVramStrata `edd89b7b3`, Lamina | CPU experts (Flash-Next IQ1_M) | none: Strata already has multi-token IQ1_M (`iq_avx2_rows.inl`, `dot_rows_wide_iq1m`); I use no Q2_0 | — | — | Skip (redundant) |
| 10 | PolyStrata AVX2 IQ4_XS / Q4_K multi-row (`0d32efd40`, `c721c9836`) | PolyStrata | CPU experts | none: they live in Poly's `quant/x86/dot_avx2.cpp`; Strata has the same in `kq_avx2.cpp` / `kq_dots_avx2.cpp` and `iq_avx2_rows.inl` | — | — | Confirmed redundant |
| 11 | DACAN, FastStrata, 8rapid-strata | forks | Flash-Next / small-VRAM setups | mostly setup scripts, docs and multi-GPU; DACAN shares no history with Strata | — | — | Skip |
| 12 | P100 special kernels | zzzprojectpage | `sm_60` only | none on `sm_86` | — | — | Skip |
| 13 | Basalt #1697 / #1705 (`tool_choice=required` opens with `<tool_call>` only) | Basalt | tool calling | none: Strata's `forced_call` already does this | — | — | Skip (redundant) |
| 14 | Basalt #1683 / #1677, NInfer Dec 5–6 commits | Basalt, NInfer | KV-grow eviction, no-VMM arenas, DGX Spark (GB10) FP8 / NVFP4 kernels | none on a 3090 | — | — | Skip |
| 15 | Async next-layer expert prefetch | KTransformers, llama.cpp | Gaming and Flash-Next (CPU experts) | none measured: Strata already prefetches the next layer (`STRATA_L3_PF`); on Flash-Next, L3 prefetch on (shipped, top 4) / off / top 8 decode 102.6–105.9 tok/s and code-edit 164–167 tok/s when the order effect is removed | yes | high | **Measured, nothing to win**: keep as shipped |
| 16 | Asymmetric KV | ik_llama.cpp, 4gbVram | long context | already there (`--kv k8v4` on Flash-Next, `int8` on Qwen4) | — | — | Skip |
| 17 | Grammar / JSON FSM constrained decoding | llama.cpp, SGLang, vLLM | tool calls, JSON mode | low for me: 0 JSON errors in every eval row; `serve/structured.py` validates after generation | yes | high (masks must reach drafts and every verify row) | **Measured in §12: ≤2.3% (strict) to 5.4% (loose) — not built** |
| 18 | Radix prefix cache | SGLang | multi-session serving | low for one user: `--prompt-cache N` with tail / spread already reuses prefixes; GDN layers only allow reuse at saved state checkpoints, not at any token | yes | high (KV + GDN state ownership) | **Measured in §12: 2–4% — not built** |

Ported this wave: nothing new in engine code, so there was no rebuild and no A/B. Items 1–2 were already in the fork.
For item 15 I ran the existing prefetch switches on Flash-Next instead of profiling. The first pass made prefetch-off look
11% faster on code-edit (165 vs 148 tok/s), but the shipped arm ran first; in reverse order on wins (166 vs 164). It was a
warm-up effect, so a deeper prefetch has nothing to win here. Item 7 is measured too: my build is not hit by #8546.

The CPU governor proposal is now upstream issue [#8557](https://github.com/Niko1221/Strata/issues/8557), with a synthetic
60 fps CPU-loop proxy: on Qwen4 Gaming decode the foreground chunk takes +4.0 ms over idle with the governor off and +1.9 ms
with it on (median), with no missed frames and no decode cost on that config.

### 12. Engine and fork survey, grammar and radix bounds, causal drafter attention (2026-12-07)

I surveyed repos that run Qwen4-35B-A3B on consumer GPUs, the major engines (llama.cpp, ik_llama.cpp, vLLM, SGLang,
ExLlamaV3, KTransformers: about 200 PRs on Qwen4 / gated delta / DFlash), the Strata forks pushed in the last 30 days
(860 listed, 23 ahead of upstream with engine changes) and the open Strata PRs. Other projects' tok/s numbers below are
their own claims; I did not reproduce them. Not done: a pass over the major engines' issues (only their PRs) and a
dedicated MTP search, since I run DFlash2.

Decision rule for grammar decoding and the radix cache, set before measuring: measure an upper bound first, and build an
opt-in prototype only if the bound is at least 5% end to end on agent turns. Otherwise record the numbers and stop.

| # | Item | Source | Relevance to my setup | Expected gain | Bit-exact | Risk | Verdict |
| :-: | :--- | :--- | :--- | :--- | :-: | :-: | :--- |
| 1 | DFlash2 causal block attention (`STRATA_DF2_ATTN_MODE`) | upstream PR #7810 (also in Sisyphbaous' 4070-laptop patches) | the RadixArk Qwen4 drafter config says `is_causal: true`; my tree ran it non-causal only | +2–3% claimed on a 3090 | no (different drafts) | low | **Measured, rejected**: Turbo decode 263.9 / 263.6 causal vs 277.7 / 275.6 non-causal (nc, c, c, nc order; −4.7%), code-edit −0.5%; Gaming decode is bimodal noise (115–140 in both arms), Gaming code-edit 292 vs 308 (−5%). Kept on branch `wip/df2-causal`, not merged |
| 2 | Grammar jump-forward for XML tool calls | llama.cpp, SGLang, vLLM | tool turns | see below | yes | high | **Measured, not built** (below 5%) |
| 3 | Radix prefix cache | SGLang | agent turns, sub-agents | see below | yes | high | **Measured, not built** (below 5%) |
| 4 | #8484 SYCL DFlash2 geometry | Archmonger fork = upstream PR | the 258V: `engine/sycl/src/core/dflash2.cpp` refuses any geometry but Flash-Next's, so the Qwen4 drafter cannot load | enables DFlash2 on the 258V | yes | low | **Merged** 2026-12-07 with #8570 / #8603 (#8605 dropped); see §13 |
| 5 | #8211 consolidated Qwen4 CUDA stack | upstream | the maintainer takes it instead of #8341 | sync | — | medium | On the next sync, repack the DFlash2 pack (#8211 keeps 2 K/V heads, my pack repeats them to 4) |
| 6 | GDN decode fusions | llama.cpp #33868, ExLlamaV3 #679 / #680 | decode | none | — | — | Redundant: Strata has fused conv / step / split / megakernel GDN paths |
| 7 | Hot PLE rows in RAM | llama.cpp #33976 | Gemma-style PLE models | none | — | — | Redundant: `--ple-row-cache` |
| 8 | DFlash drafter layer-input source | llama.cpp #33879, SGLang #55681, vLLM #72364, Splash #951 | DFlash2 | none | — | — | Redundant: `--draft-tap block-input` |
| 9 | fp32 GDN state replay | vLLM #71166 | GDN | none | — | — | Redundant: Strata's GDN state is fp32 |
| 10 | int8 tensor-core grouped MoE prefill | seppia (BSL 1.1, ideas only) | cold prefill (mine 3,785 tok/s on Turbo) | their 3090 claim: 7,706 vs 2,846 on UD-IQ4_XS | no | high | Measured in §13 for the existing tile 6 kernel: no gain over the fused default |
| 11 | Idle VRAM release (`--idle-sleep`) | extensa | Gaming profile | VRAM back to games when idle | — | medium | Already in the server (`idle_unload_s`); opt-in, see §13 |
| 12 | Repetition / loop breaker in the main Qwen4 engine | Speedy, ignis, Strata inkling2 #6620 | long thinking | quality | — | medium | Already in the server (`reasoning_loop_recovery`); opt-in, see §13 |
| 13 | #8617 / #8562 prompt-cache hit-rate fixes | upstream PRs | alternating chats / spent thinking budget | small (see radix below) | yes | low | Skip for now |
| 14 | Forks lask3802, GowayLee, Noir-Lime, multi-GPU and V100 / P40 / P100 forks | forks | — | none for one 3090 / 2060 / 258V | — | — | Skip (upstream already or other hardware) |

**Radix bound.** I sent agent-style turns (8–11K-token prompts with four tools) to Turbo and compared the engine's
reused tokens with the ideal. Linear agent turns reuse everything up to the previous prompt and lose only the previous
answer (50–70 tokens per turn, 141 in the worst case). A sub-agent between two main-agent turns does not evict the main
prefix (10,104 of 10,108 reused); a branch from an earlier turn and a thinking turn reuse correctly; two tiny alternating
chats re-read about 125 tokens. The miss costs 15–40 ms on turns of 0.45–1.1 s, about 2–4%. Reuse stops at the last GDN
state checkpoint (the end of the previous prompt), so a radix tree would not change it; a checkpoint after generation
would, but the gain is under the bar.

**Radix follow-up (2026-12-07, no GPU).** A checkpoint after generation only helps if the next prompt re-renders the
previous answer token for token. I checked the three places that could break it. (1) OpenCode's openai-compatible
client sends the reasoning back as `reasoning_content`, and the Qwen4 template keeps it (`preserve_thinking` defaults to
true). (2) On tool turns the generated sequence (from the `STRATA_SPEC_TRACE` log) is `.` `</think>` `<tool_call>` ...
`</tool_call>` `<|im_end|>` with no whitespace between, which is exactly what the template writes back. (3) On long
thinking turns, 55 of 132 reasoning blocks end with a newline before `</think>`; the template trims it, so the
re-rendered prompt diverges at the last reasoning token and a post-generation checkpoint could not be resumed. Reuse
also resumes 4 tokens before the end of the previous prompt (before `<|im_start|>assistant
<think>`), where the engine
places its checkpoint. Not checked: whether re-tokenizing the reasoning text gives the same token ids (upstream #8166)
and whether numeric tool arguments keep their spelling. Verdict unchanged: tool turns could gain the 2–4% ceiling,
thinking turns often nothing, so it stays unbuilt.

**Grammar bound.** With `STRATA_SPEC_TRACE` I logged all 470 draft rounds of the same probe and counted the rounds whose
first rejected token sits in a span the Qwen4 XML tool-call grammar forces (`
<function=` after `<tool_call>`, `
` after
`</parameter>`, `
</tool_call>` after `</function>`): 16 rounds, 199 ms of about 8.5 s of tool turns, 2.3%. Counting
optional tags too gives 34 rounds and 5.4%, a ceiling that jump-forward would not reach, since the forced tokens still
pass through the target. The drafter accepts about 37% of drafts on tool-call turns against about 66% on plain chat, but
the misses are on arguments (paths, commands) that no grammar fixes. JSON errors stay at 0 in every eval.

### 13. Deferred upstream PRs, tile 6 on IQ3, and the §12 ideas and fork tips, measured (2026-12-07)

All speed numbers are on my RTX 3090, ABBA order, with the bleeding flags and `--lookup-max-t 64`. In this session every
Turbo run was about 3% slower than in §11 (Teams was open in the background), so only numbers within one table compare.

| # | Item | What I ran | Result | Verdict |
| :-: | :--- | :--- | :--- | :--- |
| 1 | Upstream PRs #8570, #8603, #8484 | `q4_lite` and `main` rebuilt with them, against the shipped build | Turbo decode 277.6 / 276.2 vs 275.9 / 278.8 tok/s, cold 9K prefill 4,135 / 4,133 vs 4,120 / 4,121, code edit 689 / 688 vs 684 / 691, I2 the same. Flash-Next (warm cache): decode 80.5 / 90.9 vs 89.6 / 87.7 (run-to-run noise), cold prefill 2,073 / 2,069 vs 2,086 / 2,056, code edit 141 / 140 vs 143 / 124, I2 all pass | **Merged**: neutral here; they help other builds (#8484 makes the SYCL DFlash2 accept the Qwen4 drafter geometry; compiled for CUDA only here, SYCL untested) |
| 2 | Upstream PR #8605 | read the diff | HIP-only, and conflicts with my 4-K/V drafter pack layout; the 2060 uses the scalar attention path that `STRATA_Q4_OPT` already covers | **Dropped** |
| 3 | Tile 6 (int8 tensor-core experts) on the UD-IQ3_XXS pairs (IQ3_XXS / IQ3_S, IQ3_S / IQ4_XS) | two entries added to `i8t_pair` (branch `wip/i8t-iq3`); the kernels already compile for these formats | with the fused prompt kernels off: cold prefill 4,146 vs 3,541 / 3,503 tok/s on the dp4a tiles (+17%). Against the shipped default (fused kernels): 4,146 vs about 4,130 prefill, code edit 647 vs about 688 (-6%) | **Not shipped**: the fused kernels already match it on prefill and win on edits. This answers §12 item 10 for my pack |
| 4 | Idle VRAM release (§12 item 11) | already in the server: `idle_unload_s` in the config or `--idle-unload` | Gaming, 60 s idle: VRAM 10,358 -> 1,748 MiB; the next request reloads (38.5 s to first token), the one after is 0.05 s | **Opt-in**, documented; no code needed |
| 5 | Loop breaker (§12 item 12) | already in the server: `reasoning_loop_recovery` ("stop" or "recover"; checks every 512 tokens, 25% repeated 12-word passages) | My 16-task eval caps answers at 512 tokens, so it never triggers there; "recover" also needs a "Reasoning effort is set to xhigh/high" sentence in the system prompt | **Measured (§13a), keep off**: no accuracy or speed gain; `"stop"` would have cut 3 of 8 correct answers |
| 6 | Fork tip: `presence_penalty` 1.5 against thinking loops | 16-task eval, Turbo, greedy, with and without | 15/16 vs 16/16 (I4 fails), tok/s the same (232.9 vs 232.8) | **Not a default**; the loop breaker already raises it to 1.5 only during a recovery |
| 7 | Fork tip: separate answer temperature | already in the fork: `STRATA_ANSWER_TEMP` (patch 04) | needs sampled runs over many seeds; my eval is greedy | **Measured (§13a), keep off**: 27/36 vs 26/36 accuracy, answer speed +1%, tool calls 30/30 in both |
| 8 | Arc 140V (Core Ultra 7 258V) SYCL report | a review run on the laptop against `bleeding-edge` before these merges | three bugs found and fixed there: (a) with `STRATA_VERIFY_NO_HOST=1` and experts spilling to the pinned host mirror, `verify.cpp` never gathered the PLE rows during decode, so output collapsed after about 15 tokens; (b) `icx` on Windows is `clang-cl` and ignored `-fp-model=precise`, so device code built with fast math (36/36 `native_multi_parity` failures); (c) the SYCL copies of `DirectFile` / `PleReader` lacked the `os_cache` parameter from #8456 and did not compile | **Merged** (commit after the PR merge); not compiled on my PC (no oneAPI), tested on the laptop by the reporter. (a) and (b) are upstream PR [#8639](https://github.com/Niko1221/Strata/pull/8639); the pipelined verify path (`pl_launch` / `service`, issue #8601) does not have this bug as far as I can read: its `gather_ple` runs in both the all-resident and the per-layer branch, with no `STRATA_VERIFY_NO_HOST` gate (code reading only, not run). Upstream #8633 (cherry-picked) keeps plain SYCL decode without a drafter at T=1 windows; it was T=2 with an empty draft every round (+14.6% decode on an A770, the author's number) |
| 9 | Upstream #8443 (closed): persistent single-launch MoE kernel `pk_moe_q4`, which its author suggested re-testing on GPUs without PDL such as `sm_86` | applied on branch `wip/pk-moe`, built only `native_grouped_parity`, ran `--pk-only --bench` twice on the RTX 3090 (synthetic, 8 tokens, 28 groups, per layer) | bitwise equal to the current kernels (0 failures), but slower: Q4_K/Q5_K 108.4 -> 132.5 / 142.4 us per layer (+22% / +31%), Q5_K/Q6_K 120.5 -> 210.1 (+74%), Q4_K/Q6_K 109.0 -> 154.2 / 156.5 (+40% / +44%) | **Dropped.** Missing PDL is not what limits these kernels on the 3090, so porting it to the IQ3_XXS / IQ3_S / IQ4_XS experts of my configs (where it never launches today) is not worth it |

The laptop numbers (reporter's, unverified by me): with those fixes, Qwen4 UD-IQ4_XS on SYCL passes 6/6 of its tests,
decodes at 20 tok/s plain and 28-31 tok/s with the native MTP layer, but prefills 4.5K tokens at about 170 tok/s
against about 327 on llama.cpp Vulkan, and short prompts take 4-6 s to first token against 1-2 s. The report traces the
prefill gap to IQ4_XS (type 23) missing from the Xe2 int8 ESIMD expert path (`ok_i8_fmt` in `prefill.cpp`), grouped XMX
(`STRATA_PF_XMX=2`) being off by default, and staging copies of host-mirror experts on a unified-memory iGPU. The
cheap next steps there are `STRATA_PF_XMX=2` and UD-IQ3_XXS (whose formats the int8 ESIMD path already covers); the
rest (zero-copy mirror, IQ4_XS in ESIMD, a grouped small-batch kernel) is larger work I have not started.

### 13a. Loop recovery and answer temperature, measured (2026-12-07)

Setup: Turbo bleeding on the 3090, thinking on, effort high, `max_tokens` 16384. Twelve problems with known answers
(digit counts and digit sums of large powers, a 9-digit product, prime count, coin change, a knights-and-knaves puzzle,
a Python trace, a modular power), each run greedy once and at temperature 0.55 with three seeds. 0.55 is OpenCode's
built-in default for Qwen models; my OpenCode config sets none. The tool-call stress used five tool tasks at
temperature 1.0 with six seeds. Script: `scripts/Run-LoopAnswerTemp.py`, summary: `scripts/analyze-loopat.py`, logs in
`logs/loopat/`.

Runs are not paired. The same seed reproduces only for the first request after a server start; later requests drift
after a few hundred tokens, with or without the prompt cache. Each arm is therefore a separate sample, and differences
of one or two answers out of 48 are noise.

Decision rule, set before running: suggest `reasoning_loop_recovery: "recover"` if it rescues at least half of the
looping runs at no cost elsewhere; suggest `STRATA_ANSWER_TEMP` if accuracy is no worse and answer speed is at least 5%
higher.

| Arm | Correct (greedy + 0.55) | Hit the 16K cap | Loop detector fired (correct among them) | Mean tokens | Answer speed (median) |
|---|---|---|---|---|---|
| A: baseline | 8/12 + 26/36 = 34/48 | 0 | 8 (3) | 6,920 | 274–283 |
| B: `reasoning_loop_recovery: "recover"` | 9/12 + 27/36 = 36/48 | 2 | 9 (5); the server logged 10 recoveries | 6,980 | 278–282 |
| C: `STRATA_ANSWER_TEMP=0` (0.55 only) | 27/36 | 3 | 10 (6) | 7,319 | 277 |
| Tool calls at temperature 1.0 | A: 30/30, C: 30/30 | | | | |

- At these settings the model never loops forever: no baseline run hit the cap. What the detector sees is repeated
  re-verification of long arithmetic, which ends on its own, and 3 of the 8 baseline runs it flagged were correct.
  `"stop"` would have thrown those answers away. `"recover"` was 2 answers better, which is within the noise, and it
  does not shorten replies. The scan itself costs about 17 ms on 30,000 words, once every 512 tokens (under 1%).
- `STRATA_ANSWER_TEMP=0` changed neither accuracy nor answer speed: the DFlash2 acceptance gain from a greedy answer is
  too small to see. The switch log line appeared in 21 of the 33 runs that closed their thinking (all 30 tool runs). The other 12
  reached the 12,288-token thinking budget: the server then closes the thinking itself and starts a second pass with `</think>` already in its prompt, so the engine, which switches only on a `</think>` it generates, never switches and the answer keeps 0.55 (15 runs reached the budget; 3 of them then hit the 16K cap, leaving 12). The 21 runs that did switch show no gain either, so the verdict stands. Tokens after `</think>` in the same verify window still use the old temperature.
- Verdict: both stay off. Neither meets its bar. `"recover"` is harmless if someone sees real endless loops (for
  example with greedy decoding on very long arithmetic, as upstream #1753 describes).

### 13b. Arc 140V SYCL Round 2 (laptop agent's run, 2026-12-07)

The laptop rebuilt `bleeding-edge` at `72b629f` (AOT `lnl`, 135/135 targets, no `-fp-model=precise` warning, so
`/fp:precise` is active) and ran one change at a time against llama.cpp Vulkan on a 6-task harness with a strict
2 GB free-RAM stop. These numbers are the laptop agent's; I have not reproduced them. That build predates the #8633
cherry-pick, so plain decode there still ran T=2 windows.

| Arm | Change | Pass | 4.5K prefill tok/s | Short TTFT s | Decode tok/s | Min free RAM GB |
|---|---|---|---|---|---|---|
| A0-plain | UD-IQ4_XS, NO_HOST=1, neutral profile | 2/2 (RAM stop) | 181.1 | 4.85 | 20.4 | 1.76 |
| A1 | + `STRATA_PF_XMX=2` | 2/2 (RAM stop) | 307.1 | 2.07 | 20.3 | 1.93 |
| A3a | + `STRATA_WINDOW_SYNC=0` | 6/6 | 313.0 | 2.04 | 20.4 | 2.41 |
| A3b | `STRATA_WINDOW_SYNC=2` instead | 6/6 | 256.1 | 2.58 | 20.3 | 2.21 |
| A4 | + real routing profile (7,799 traced pairs) | 6/6 | 316.2 | 1.99 | 20.3 | 2.10 |
| A5 | + `--kv k8v4` + MTP | 1/1 (RAM stop at 1.99) | — | 2.05 | 34.1 | 1.99 |
| A5-plain | + `--kv k8v4`, no MTP | 6/6 | 306.3 | 1.97 | 20.3 | 2.37 |
| A6 | A5-plain + `--spec 4 --suffix-draft 4` (server stripped DFlash2) | 6/6 | 310.8 | 1.45–2.48 | 26.1 | 2.46 |
| A6 CLI | DFlash2 direct, `--draft-conf 0.6` | runs | — | — | 25.3 (82.5% accepted) | — |
| A2 | UD-IQ3_XXS | refused at start | — | — | — | — |
| Vulkan b12992 (round 1) | UD-Q3_K_XL, MTP n=2 | 6/6 | 326.8 | 0.73–1.93 | 29.0 | 0.05 |

- Strata SYCL cleared three of the laptop's four gates (6/6, prefill >= 250 tok/s, short TTFT <= 2.5 s) and missed
  free RAM >= 4 GB. Vulkan stays the laptop's daily driver.
- `STRATA_PF_XMX=2` is the big win (+70% prefill, 2.3x faster short TTFT). `STRATA_WINDOW_SYNC=0` ran 6/6 with no hang
  or TDR on Windows and beat `=2`.
- A2 is refused with `layer 0's experts are IQ3_XXS/IQ3_S (ggml types 18/21), which this engine has no GPU kernels
  for`. Its experts are 3.05 GiB smaller (the laptop agent estimates about 5.5 GB free RAM with it), the only route to the RAM gate in sight.
  The cause is narrow: the SYCL port already had IQ3_XXS / IQ3_S dot products for gate/up, but its down-projection
  list (`STRATA_D_FMTS` in `engine/sycl/src/kernels/cuda/iq_kernels.dp.cpp`) left out types 18 and 21, which the
  CUDA list has. Branch `sycl-iq3s-down` adds them (same generic kernels, no new code paths for other types). It is
  added, unverified on hardware: I cannot compile SYCL here, so it stays off `bleeding-edge` until the laptop builds it
  and `native_expert_parity` passes on the UD-IQ3_XXS layers.
- DFlash2 (#8484) loads and runs on Xe2 but is slower than MTP (25.3 vs 34.1 tok/s). Two rough edges: the fork's
  `terminal/strata_control/drafting.py` (q4_lite branch, `backend != "cuda"`) strips `--draft dflash2` on SYCL, and the
  SYCL build reads only bf16 selector codebooks, so packs made with `--q4_0-selector` are refused. I left the gate as
  is: lifting it would make Auto pick the slower drafter.
- Vulkan side: on b13046, `--spec-draft-n-max 3` and `4` are slower than `2` (27.9 and 20.6 vs 29.7 tok/s) and
  `-ctv q4_0` decoded 30.2 tok/s; every Vulkan arm hit the 2 GB RAM stop (mmap plus WDDM shared memory).

### 13c. Arc 140V SYCL Rounds 3-5: UD-IQ3_XXS, launchers, parity fix, 0.1.76 (2026-12-07)

Round 3 built `sycl-iq3s-down` (AOT `lnl`) and ran UD-IQ3_XXS, which Round 2's build refused. Rounds 3 and 4 are the
laptop agent's numbers; Round 5 I ran myself on the laptop over SSH.

| Arm | Model / drafting | Pass | 4.5K prefill tok/s | Decode T1 / T2 tok/s | Min free RAM GB |
|---|---|---|---|---|---|
| Vulkan `b12992` (round 1) | UD-Q3_K_XL, MTP n=2 | 6/6 | 326.8 | 29.0 / 25.1 | 0.05 |
| R2 A6 | UD-IQ4_XS, suffix 4 | 6/6 | 310.8 | 26.1 / 22.0 | 2.46 |
| R3 B1 | UD-IQ3_XXS, suffix 4 | 6/6 | 321.5 | 24.6 / 23.4 | 4.49 |
| **R3 B2 (shipped)** | **UD-IQ3_XXS, MTP + suffix 4** | **6/6** | **311.7** | **34.2 / 30.8** | **3.93** |
| R4 B2, `STRATA_MIRROR_MIB=10240` | same | 6/6 | 319.9 | 33.5 / 30.6 | 3.87 |
| R5 B2, shipped build (mine) | same | 5/5, 5/5 | 320.6 / 317.6 | 34.2 / 31.1, 34.1 / 30.9 | 3.13-3.67 after load |
| R5 B2, `0.1.76` build (mine) | same | 5/5, 5/5 | 316.9 / 318.3 | 34.1 / 30.8, 34.2 / 30.6 | 3.33-3.77 after load |

- B2 beats the laptop's Vulkan setup on decode (+18% / +23%) with a 6/6 pass and about 4 GB free RAM instead of 0.05.
  It now runs from `Qwen4-IntelSYCL-Start.bat` on `:8084` (MTP + suffix-draft 4, `k8v4`, 32K, `STRATA_MIRROR_MIB=11264`)
  with an additive OpenCode provider; the Vulkan launcher stays as the fallback.
- `STRATA_MIRROR_MIB=10240` freed no RAM (3.87 vs 3.91 GB min free) and was about 2% slower, so it stays at `11264`.
- The `iq3_xxs avx2 gate rows vs ggml vec_dot: rel 1e+33` failures in the SYCL `native_expert_parity` were a harness bug,
  not a kernel bug: the SYCL copy of the test never called `ggml_cpu_init()`, so ggml's `vec_dot` reference returned 0.
  `STRATA_NO_AVXVNNI=1` and `STRATA_IQ256_GATHER=0` gave identical numbers, which pointed at the reference. With the
  call added (`372f0cdc7`) the check reads 3e-8 and the run is 0 failures on layers 0/12/23/24/32/39 and synthetic.
  The test needs `Q4KQ_PARITY_EMBD=2048 Q4KQ_PARITY_FF=512` for Qwen4; without them it stops at "expert geometry is
  not whole blocks".
- Upstream `0.1.76` does not compile for SYCL: `kv_stream.hpp` uses `kWindowMaxT`, which the SYCL copy of
  `qsa_decode_attn.hpp` does not pull in. Including `window_limits.hpp` in `kv_stream.hpp` fixes it (`693f7b95a`).
- Branch `sycl-iq3s-down-0176` (the IQ3 down kernels plus both fixes on `0.1.76`) matches the shipped build within
  noise, so the laptop stays on the shipped build for now; the branch is ready for a PR.

### 13d. Arc 140V SYCL Rounds 6-10: upstream engine `0.1.78` (app `v0.2.29`), MTP cache, DFlash2 (2026-12-08)

I ran these on the laptop over SSH: UD-IQ3_XXS, 32K, `k8v4`, the 6-task terminal harness, and two runs per arm. "Upstream"
means upstream `main` `3c18849d1` (v0.2.29) plus the #8639 PLE fix, built with `STRATA_SYCL_AOT=lnl`. Acceptance is
the number of accepted draft tokens divided by the number drafted, summed over all tasks.

| Arm | Pass | 4.5K prefill tok/s | Decode t1 / t2 / t4 tok/s | Draft accept |
|---|---|---|---|---|
| R6 fork build (`sycl-iq3s-down`), MTP + suffix 4 | 6/6, 6/6 | 325.2 / 307.0 | 34.3 / 31.3 / 34.2 | 60% |
| R7 upstream, MTP, default env | 6/6, 6/6 | 321.2 / 315.4 | 24.3 / 19.8 / 24.2 | 29% |
| R9 upstream, MTP, `STRATA_PRIVATE_MTP_Q8_SOA=0` | 6/6, 6/6 | 323.0 / 317.3 | 34.5 / 29.9 / 34.4 | 58% |
| **R7 upstream, DFlash2 (`--draft-tap block-input`, drafting manual)** | **6/6, 6/6** | **319.7 / 316.7** | **40.3 / 35.0 / 39.6** | **87%** |
| R10 upstream + PLE-gather half of #8639 only | 6/6 | 317.8 | 24.5 / 19.9 / 21.8 | 28% |
| R10 upstream + `/fp:precise` half of #8639 only | 1/5 | 322.0 | 24.7 / 19.0 / 23.7 | 28% |
| R11 upstream + PLE-gather half + #8914 fix (PR #8920), default env | 6/6, 6/6 | 314.9 / 317.4 | 33.2 / 31.7 / 32.8 | 59% |
| R12 same build as R11, `STRATA_PRIVATE_MTP_Q8_SOA=0` | 6/6 | 320.5 | 32.5 / 31.4 / 32.5 | 60% |
| **R13 upstream + #8915 fix, DFlash2 picked by the terminal** | **6/6, 6/6** | **315.8 / 318.7** | **41.7 / 36.1 / 43.4** | **76%** |

- **Upstream MTP on the 140V is about 30% slower than my fork. The cause is `B60_MTP_Q8_CACHE`.**
  `b60_mtp_q8_cache_requested()` turns the cache on whenever `n_embd != 2560`, which is true for Qwen4. The Lunar Lake
  iGPU also reports as Battlemage. With the cache on, MTP acceptance halves, from 58% to 29%. With
  `STRATA_PRIVATE_MTP_Q8_SOA=0`, upstream matches the fork. I reported this upstream as #8914, and my fix keeps the
  cache off integrated GPUs (PR #8920). R10-up-ple and R11 differ only by that fix. R11 and R12 produce the same
  completion lengths on every task, so the fix behaves exactly like the env switch.
- **DFlash2 is the fastest drafter on the laptop: +17% over the fork's MTP on t1 and t4, at 87% acceptance.**
  Upstream's terminal strips `--draft` on anything but CUDA on the q4_lite path (`drafting.py`, `apply()`), although the
  SYCL engine runs the Qwen4 drafter. R7 therefore used `"drafting": "manual"`. I reported this as #8915, with a
  two-line fix. With the fix, the terminal adds its own flags (`--draft-fallback none`, `--mtp-draft-vocab`,
  `--draft-conf 0.35`). In R13 that gave +3% on t1 and +10% on t4 over my manual flags in R7, at 76% acceptance.
- **The PLE-gather half of #8639 is the whole fix for the garbage output; `/fp:precise` alone does not fix it.** Unfixed
  v0.2.29 passed 2/6 at 21 tok/s.
- **R8 (fork engine + DFlash2) is invalid.** The fork terminal has the same CUDA-only gate, and the fork SYCL engine
  lacks upstream `708f480a1`, so it ran suffix-only (22-26 tok/s).
- **The laptop's default launcher now runs upstream v0.2.29 + #8639 + the #8915 terminal fix, with `"drafting": "dflash2"`.**
  The engine and terminal live in `sycl-live` / `build-sycl-live`. I checked the launcher end to end. The previous MTP
  config stays as `.bak-pre-df2` for rollback.

### 14. Rebase onto upstream 0.1.76 (2026-12-07)

The maintainer closed `#8341` because upstream `#8211` (engine `0.1.76`, release `v0.2.28`) covers it, so I rebuilt
the stack on upstream `7f7dda380` as `sync-0176` and compared it with the previous `bleeding-edge` binary (`e0b0e8834`,
kept as `backup/bleeding-edge-pre0176`) on the same harness. Turbo, `UD-IQ3_XXS`, 3 runs per arm, two rounds:

| Measure | Previous `bleeding-edge` | `0.1.76` stack | Change |
| :--- | :---: | :---: | :---: |
| Plain decode (A/B prompt) | 279.8–281.9 tok/s | 274.7–275.5 tok/s | -2% |
| Code-edit decode | ~697–703 tok/s | ~850–855 tok/s | +22% |
| Cold prefill | ~4,120–4,135 tok/s | ~4,310–4,335 tok/s | +4.6% |
| 16-task eval, avg decode | 239.7 tok/s | 252.3 tok/s | +5.3% |
| 16-task eval, score | 16/16 | 16/16 | same |
| 4.5K needle prefill / TTFT | 3,569 tok/s / 1.163 s | 3,816 tok/s / 1.088 s | +6.9% |
| Gaming plain decode | 115.8–116.6 tok/s | 128.4–130.4 tok/s | up, but bimodal (112–134 in single runs) |

What I changed to get there:

- Upstream defaults DFlash2 attention to causal on `q4_lite`; on `0.1.76` causal measured 272.2 vs 275.4 tok/s
  non-causal (and -4.7% in §12), so the configs set `STRATA_DF2_ATTN_MODE=noncausal`.
- `STRATA_DF2_SPEC7` no longer exists; `--spec 7` does the same thing, so it replaces `--spec 4` in `args` and
  `user_args`.
- `#8323` (`STRATA_KV_SHORT_FAST`) is not carried: on the previous binary it measured 280.1 off vs 280.9 on.
- `#7862` is superseded by upstream's `--strip-unused-embd`; `#8159` keeps upstream's dense INT8 thresholds and only
  adds the bf16 tensor-core HC branch.
- The DFlash2 pack loads unchanged (16 heads, 4 K/V, `kv_dup 2` passes upstream's geometry check) and draft
  acceptance is the same, so no repack.

Most of the -2% plain decode came from `#8517`, which the first `0.1.76` stack did not carry. Before that port, per draft round the new stack takes about 6% longer (1,235 ms for 86 rounds vs
1,212 ms for 90 rounds on the same 340 tokens), with the same acceptance, so the cost sits in verify or drafter compute.
What I ruled out: dense INT8 tensor cores (turning them off costs code-edit, not decode), `STRATA_HC_BF16TC`, the
`sm_86` BV=8 and NT512 unlocks (+0.4%, noise), the `w2_3090` kernels (opt-in, off in my configs) and the empty-chunk
skip (upstream already bounds it). `STRATA_DECODE_TIMING` prints nothing on the DFlash2 path. Upstream `0.1.76` already
has its own sub-16/sub-8 kernels, so I ported only `#8517`'s SWAR sign negation for `IQ3_XXS`/`IQ3_S` (the quants this
model uses) into `Split<18>`/`Split<21>`. A/B on Turbo, base/test/base/test: plain decode 282.1/280.6 -> 286.4/285.3
tok/s (+1.6%), code-edit 877/870 -> 899/895 tok/s (+2.7%), cold prefill unchanged. 16-task eval: 16/16, avg decode
252.3 -> 260.9 tok/s, needle TTFT 1.088 -> 1.063 s. Adopted. With it the stack sits within about 0.5% of the previous
`bleeding-edge` on plain decode. Not tried: the remaining alesha-pro ports (`22e2cc22d`, `3a0f1a97b`, `bddccd5ba`, the SuffixDrafter commits). The bleeding-only
kernels `vhead_q6k16`, `route_plan16` and `i8t_ampere` are also not on the new branch.

I adopted the `0.1.76` stack anyway: quality is equal and every real-use number is up except this one.

### 14a. Gaming VRAM reserve and Flash-Next on 0.1.76 (2026-12-07)

Gaming kept 15 GB of VRAM free (`--vram-reserve-mib 15360`), which left only 3.3 GiB for experts (70-83% hit rate in
real agentic use). 8 GB free is enough for the games I play, so I measured smaller reserves on the same harness,
base/test/base/test:

| Reserve | Decode | Code-edit | Cold prefill | VRAM used | Free |
| :--- | ---: | ---: | ---: | ---: | ---: |
| 15 GB (`15360`) | 120.8 / 121.2 | 302 / 304 | 2,535 / 2,439 | 9,986 MiB | 14.3 GiB |
| 8 GB (`8192`) | 194.8 / 195.0 | 758 / 743 | 2,972 / 2,986 | 17,142 MiB | 7.3 GiB |
| **9 GB (`9216`, shipped)** | **193.1 / 194.1** | **725 / 730** | **2,975 / 2,980** | 16,130 MiB | **8.2 GiB** |

`8192` leaves only 7.3 GiB free once the desktop takes its share, so I ship `9216`: +60% decode, +140% code-edit and
+18% cold prefill against `15360`, for 6 GB more VRAM. 16-task eval on the shipped config: 16/16, avg decode 156.0 tok/s,
4.5K needle prefill 2,527 tok/s.

Flash-Next (`main` target) rebuilt on `0.1.76` is slower: decode 102.6/101.2 -> 95.6/93.5 tok/s (-7%), code-edit -6%,
cold prefill unchanged. `STRATA_KV_SHORT_FAST`, which I did not carry to `0.1.76`, is not the cause: on the old build it
measures 105.0/104.4 on vs 104.6/104.8 off. Pure upstream is not the cause either: `0.1.75` vs `0.1.76` without my
patches measured 97.6/100.8 vs 102.7/99.6. So the loss sits in my `0.1.76` patch stack. A bisect over that stack was
inconclusive: several commits do not build on their own (an `iq_avx512.cpp` merge slip fixed later in `708f0e561`), and
a game held the GPU at 91% during most steps, so even the reference arm swung from 100 to 34 tok/s. `bin\main` stays on
the pre-`0.1.76` build for now.

I reran the bisect on an idle PC overnight (2026-12-08), this time over the old stack, to find the commit that made it
fast. It points to `bddccd5ba` ("wave4"), which turned on three batch defaults for sm_86 (`STRATA_BATCH_SIDE_MIXER`,
`STRATA_BATCH_QSA_STREAM_OPT`, `STRATA_BATCH_SLOT_RUNS`), added a QFUSE self-commit path to the grouped GDN step, and
made the batch window size tunable. On `0.1.76` those three defaults are only on for the sm_120 card. Setting them by
hand on the `0.1.76` build did not change anything: code-edit 160.0 / 161.2 with them vs 162.2 / 160.5 without.

The repeat runs explain most of the gap differently. Each run is one server start, old and new builds interleaved:

| Run (time) | Old build decode / edit | `0.1.76` decode / edit |
| :--- | :--- | :--- |
| 00:14-00:27, 4 pairs | 100.8-101.2 / 158-164 | 94.1-94.9 / 140-152 |
| 03:30-03:41, 2 pairs + 2 forced-default arms | 102.3-104.0 / 163-165 | 102.5-106.0 / 160-162 |
| 03:42-04:00, 4 pairs | 103.2-104.2 / 162-165 | 1st: 94.2 / 134-147, others 104.1-104.2 / 161 |

So the `0.1.76` build is bimodal. Some server starts run 7-9% slower for the whole session, and others match the old
build on decode and are about 2% behind on code-edit. The old build never landed in the slow mode in the same runs.
The startup lines of a slow and a fast start of the same binary only differ in timings: same expert cache, same lend
slots, same RAM copy and same VRAM. 7 of the first 14 `0.1.76` starts were slow.

Eight back-to-back starts of the `0.1.76` build reproduced it: three landed at about 151 tok/s code-edit and five at
about 161. The two modes are deterministic. Every slow start accepts 736-737 drafts on the edit task and runs 109
suffix-draft windows, and every fast start accepts 764-767 and runs 88. The draft policy picks each verify window's
size from live round times, so a few milliseconds of noise early in the session send it down one path or the other.
The old build lands on the fast path in almost every start (767-776 accepted). With `STRATA_SPEC_FIXED=1` the policy
uses its fixed cost table instead of the round times, and the bimodality goes away:

| Build | Policy | Starts | Decode | Code-edit |
| :--- | :--- | :---: | ---: | ---: |
| old (`bin\main`) | live round times | 2 | 104.3 / 104.5 | 163.1 / 164.1 |
| old | `STRATA_SPEC_FIXED=1` | 2 | 104.9 / 104.7 | 160.2 / 160.1 |
| `0.1.76` | live round times | 8 | 98.8-104.4 | 150.1-161.6 |
| `0.1.76` | `STRATA_SPEC_FIXED=1` | 6 | 104.6-105.1 | 160.9-162.1 |

`0.1.76` with the fixed table is steady and about 1.5% behind the old build on code-edit. I took that cost so Qwen4 and
Flash-Next run the same engine base: `bin\main` is now the `0.1.76` build, and the Flash-Next config sets
`STRATA_SPEC_FIXED=1`. The previous build stays in `bin\main_pre0176`. 16-task eval after the switch: 15/16, 0 JSON
errors, 0 leaked XML; the miss is `I8_format_constraint`, as before.

### 14b. Community Loop adapter on Gaming (2026-12-08)

I tried the alesha-v3 Loop adapter (`ckpt_best_alesha_v3.safetensors`, format `alesha-v3`, which the engine loads
through its `core_steps.*.mixer` path) in place of the Strata Loop adapter on the Gaming-Loop config. I ran the 16-task
eval twice per arm, in alternating order, on an idle PC:

| Adapter | Passes | Total | Avg decode | 4.5K needle prefill | Leaked XML |
| :--- | :---: | :---: | ---: | ---: | ---: |
| Strata Loop (shipped) | 2 | **16/16, 15/16** | 147.0 / 150.8 | 2,482 / 2,478 | 0 / 0 |
| alesha-v3 | 2 | 12/16, 12/16 | 173.3 / 155.8 | 2,590 / 2,607 | 0 / 2 |
| alesha-v3 | 3 | 14/16, 13/16 | 132.0 / 132.8 | 2,026 / 2,038 | 0 / 1 |

alesha-v3 fails `T3_key_order_cache` in every run, plus `T5_xml_in_string_arg`, `I4_algo_exec`, `I1_logic_knights`
and the strict-format tasks in some. Two passes are faster but lose four tasks; three passes are slower and still lose
two or three. The Strata Loop adapter stays.

### 14c. Upstream 0.1.77, #8804 and #8778 (2026-12-08)

I merged upstream `0.1.77` (app `0.2.29`, 79 commits, mostly the Qwen4 DFlash2 path) into the stack, then merged
nentor's `#8778` (seven opt-in sm_86 kernel switches, bit-exact) on top. The two conflicts were small: in
`native_mmvq.cu` I kept both the fork's `STRATA_Q8_HOIST` hook and the PR's `STRATA_Q8_V70` hook, and I regenerated
`docs/SETTINGS.md`. I also restored 16 fork entries in the settings register that the `0.1.77` merge had dropped.

A/B on the shipped Turbo config, only the engine folder and the switches changed, two rounds per arm, decode median
tok/s, cold prefill tok/s, code-edit tok/s:

| Arm | Decode | Cold prefill | Code-edit |
| :--- | ---: | ---: | ---: |
| Previous build (`0.1.76` stack) | 280.8 / 281.7 | 4,397 | 881 |
| `0.1.77` | 281.9 / 280.9 | 4,410 | 881 |
| `0.1.77` + `#8804` switches | 277.8 / 278.8 | 4,553 | 887 |
| `0.1.77` + `#8778`, switches off | 281.6 / 282.4 | 4,425 | 885 |
| **`0.1.77` + `#8778` switches on** | **289.1 / 289.6** | **4,498** | **884** |
| `0.1.77` + `#8778` + `#8804` | 284.5 / 286.3 | 4,534 | 887 |

`0.1.77` alone is flat. `#8778` with `STRATA_Q8_V70`, `STRATA_MMVQ_IL_86Q`, `STRATA_ATTN_PF`, `STRATA_MOE_SH9`,
`STRATA_HC_Q8_UP32` and `STRATA_UC_SWZ` gives +2.8% decode and +2.3% cold prefill on `UD-IQ3_XXS` (the PR measured
+8.6% on `UD-IQ4_XS`, where the shared-expert fusion applies fully). `#8804`'s three prefill switches lift cold prefill
by 3.5% but cost about 1.2% decode on both builds, so I leave them off. I also ran them one at a time on the shipped
Turbo build, two rounds each (decode / cold prefill; the PC was in a video call, so the noise is higher): base
283.2 / 4,419 and 287.5 / 4,417; `PF_HC_REGION` 283.5 / 4,340 and 281.5 / 4,490; `PF_FUSE_COMBINE_WRITE` 273.4 / 4,092
and 282.4 / 4,101; `PF_FUSE_INJECT` 282.2 / 4,138 and 279.3 / 4,496; both fuse switches 280.3 / 4,567 and 280.0 / 4,574.
Only the two fuse switches together lift prefill reliably (+3.4%), and they still cost about 1.7% decode. No subset
keeps the prefill gain without the decode loss, so all three stay off. I skipped `STRATA_I8_MMA` (it only acts on
`Q4_K` experts). The six switches include `STRATA_MOE_SH9=1`, which I had shipped off since §2 because it cost about 3%
decode on `UD-IQ3_XXS`. `#8778` reworks that kernel, and it now wins: with the other five switches on, `SH9=1` against
`SH9=0` gave 289.3 against 287.9 and 273.0 against 269.0 decode in two rounds (the second round ran with another app on
the GPU). So I ship `SH9=1` with this build. 16-task eval with the new engine: Turbo 16/16 (267.1 avg tok/s), Gaming-Loop 15/16 (154.2 avg
tok/s; the miss, `I4_algo_exec`, also failed one of the two earlier runs on the old engine). All Qwen4 configs now
set the six switches.

Flash-Next on `0.1.77` (with `STRATA_SPEC_FIXED=1`): decode 101.9 / 102.2 against 86.7 / 101.4 (the first previous-
build run was cold), code-edit 154.5-158.3 against 146.8-157.0. Flat to slightly better, so Flash-Next moves too.

### 14d. Runtime LoRA adapters (2026-12-08)

I merged rik150188's `lora-qwen4` branch (upstream PR #3267 by agrogov plus agrogov/Strata#4: LoRA on the mixer output
projections, the output head and the MTP draft head) and added `attn_q` / `attn_k` / `attn_v` on the QSA layers, a
PEFT-to-GGUF converter (`tools/peft_lora_to_gguf.py`) and the serve passthrough for `--lora` / `--lora-scaled`. The
same three commits went upstream as rik150188/Strata#1. My test adapter is a PEFT r=32 adapter on the QSA layers'
`q/k/v/o_proj`; no config loads it.

Checks, all on the shipped launcher configs unless noted:

- Runtime vs an offline-merged copy (`W + s B A`, requantized to Q8_0), next-token logits over 40 prompts, scale
  raised so the effect clears the requantization noise: KL(runtime, merged) q 0.014, k 0.027, v 0.061, o 0.0045, all
  0.0066, against KL(base, merged) 0.064, 0.134, 0.187, 0.049, 0.073. Top-1 agreement 1.000 everywhere.
- Without `--lora`: byte-identical text and logits, same speed. With the adapter at scale 0: byte-identical with
  DFlash2, with drafting off, and with Loop when every expert is VRAM-resident. On a tighter VRAM split the adapter's
  26 MiB moves the expert cache by a few slots, and that alone can move a token.
- On rik's branch (older base, drafting off) scale 0 first changed one late word. The first 175 verify windows'
  logits were bit-identical; then the draft policy picked a 2-row window where the no-adapter run picked 1 row. The
  policy learns window sizes from measured round times, so extra kernel time can change the window shape and with it
  the sums. With `STRATA_SPEC_FIXED=1` the outputs were byte-identical in two rounds.
- Speed, median decode of three runs of the "LRU cache with TTL expiry" 3.8K prompt (the Wave A+B prompt, not the
  throughput table's):

| Config | Current engine | LoRA engine, no `--lora` | Adapter at scale 0 | Adapter on |
| :--- | ---: | ---: | ---: | ---: |
| Turbo | 289.1 | 289.2 | 282.4 (287.4 without, same run) | 301.7 |
| Full (Loop) | 191.5 | 192.3 | — | 183.1 |
| Gaming (Loop) | 197.1 / 197.3 | 197.6 / 197.1 | — | 189.1 / 187.2 |

- 16-task eval without / with the adapter: Turbo 15/16 → 16/16 (183 → 172 avg tok/s), Full 15/16 → 16/16 (104.1 →
  100.2), Gaming 16/16 → 16/16 (70.3 → 67.3). No JSON errors or leaked XML.

So without `--lora` nothing changes, and an adapter costs 26 MiB of VRAM, about 2% decode when loaded and 4-5% on the Loop configs when on (Turbo ran faster with it on, from drafter acceptance).
A Loop adapter and a regular LoRA stack: Loop's own per-pass deltas use `--loop-adapter`, and `--lora` adds on top.

### 14e. Upstream engine `0.1.78` (app `v0.2.29`) merge (`sync-0229`, 2026-12-09)

I merged upstream `main` (`3c18849d1`, engine `0.1.78` / app `v0.2.29`, including `#8873`) into `bleeding-edge` along with my two SYCL fixes (`#8914` / PR `#8920` and `#8915` / PR `#8930`).

ABBA on an idle PC against the previous production binaries (3.8K code prompt, 2x cold prefill, 2x code-edit):

- **Turbo (`q4_lite`, DFlash2 active, `--spec 7`):** decode `287.0` vs `287.5 tok/s` (-0.2%, noise), code-edit `877.4` vs `878.7 tok/s`, cold prefill `4,435` vs `4,496 tok/s`, VRAM `21,324 MiB` (identical).
- **Flash-Next (`main`, `STRATA_SPEC_FIXED=1`):** decode `96.2` vs `93.9 tok/s` (+2.5%), code-edit `150.4` vs `148.5 tok/s` (+1.3%), cold prefill `2,163` vs `2,156 tok/s`, VRAM `22,293 MiB` (identical).
- **Config bug caught during testing:** upstream `0.1.77` (`a2234385e`) made `draft_layer_off(cfg)` in `terminal/serve/qwen4_kind.py` strip `--draft dflash2` and force `--spec 2` whenever `"qwen4_mtp_mode": "off"` is present, even after `server.py` printed `drafting: DFlash2 alone`. Removing the stale `"qwen4_mtp_mode": "off"` key from my four Qwen4 configs restored DFlash2 (Turbo `155 -> 287 tok/s`, Full `90 -> ~192 tok/s`).
- **Laptop (Arc 140V, SYCL MTP, r14):** 6/6, `34.4 / 29.9 / 34.0 tok/s`, 58% acceptance (same as r11, confirming `#8914` survived the merge).

All five production launchers (Turbo, Gaming, Gaming-Loop, Full, Flash-Next) passed live smoke tests on the new binaries (`bin\q4_lite`, `bin\main`; rollback in `*.bak-20261209`).

### 14f. Bartowski IQ3_XXS, 250 W Rebench, Governor & `--loop-coda` (2026-12-09)

- **Bartowski `Qwen4-35B-A3B-IQ3_XXS.gguf` (27.9 GB):** rejected before perplexity. `terminal/tools/qwen4_intake.py` classifies it as **CASE C (incompatible on all backends)**: 11 of 40 layers mix `ffn_gate_exps` and `ffn_up_exps` quant types (`IQ3_XXS/IQ4_XS` on 10 layers, `IQ4_XS/Q4_K` on layer 39), and Strata's fused gate/up expert kernels require matching types per layer (`iq_pack.py`: `layer 0: gate and up differ in type`). Deleted the Bartowski files; `UD-IQ3_XXS` stays the default.
- **250 W full rebench (`logs/readme-rebench-20261209.json`, engine `0.1.78` + `#8778`, DFlash2 active):**
  - **Turbo (`:8085`, Loop OFF):** `289.2 tok/s` decode, `882.1` code-edit, `4,460.6` cold prefill, `21,324 MiB` VRAM, **`16/16`** (`8/8` tool, `8/8` intel, `263.8` avg decode, `4,047.0` 4.5K needle pp, `0.149 s` turn-2 TTFT).
  - **Full (`:8085`, Loop ON):** `195.3 tok/s` decode, `741.8` code-edit, `3,001.5` cold prefill, `22,564 MiB` VRAM, **`16/16`** (`164.2` avg decode, `2,621.6` needle pp, `0.198 s` turn-2 TTFT).
  - **Gaming (`:8084`, 9 GB reserve, Loop ON, Gov ON):** `194.4 tok/s` decode, `720.1` code-edit, `2,947.9` cold prefill, `15,374 MiB` VRAM, **`16/16`** (`154.7` avg decode, `2,495.8` needle pp, `0.221 s` turn-2 TTFT). Gaming retains `99.5%` of Full's decode while freeing `7.2 GiB` VRAM.
  - **Flash-Next `IQ1_M` (`:8080`, `SPEC_FIXED=1`, Gov OFF):** `105.5 tok/s` decode, `161.4` code-edit, `2,171.6` cold prefill, `22,034 MiB` VRAM, **`15/16`** (`8/8` tool, `7/8` intel, `98.8` avg decode, `2,009.6` needle pp, `0.356 s` turn-2 TTFT).
  - **RTX 3090 250 W `nvidia-smi` telemetry during Turbo (`logs/nvidia-smi-turbo-250w.csv`, 500 ms):** median `1,395 MHz` SM clock (`1,230–1,935 MHz`), `9,501 MHz` memory clock, `247.8 W` median (`251.6 W` max), `SwPowerCap` only (no thermal throttling).
- **Gaming CPU governor (`STRATA_CPU_GOVERNOR`, `Run-GovernorProxy.py`, 45 s per arm, 9 GB reserve):** foreground 60 fps CPU chunk p50 `5.67 ms` idle, `8.46 / 8.31 ms` with governor off (`+2.7 ms`), and **`5.74 ms`** with governor on (`+0.07 ms` over idle, 0 missed frames), at `143.1` vs `143.9 tok/s` decode (`-0.6%`, noise). Stays **ON** for Gaming, **OFF** elsewhere.
- **`--loop-coda` (`quant_quality.py` on Full, `UD-IQ3_XXS`):** `universal` (`5.843` overall / `27.209` agent PPL) beats `compact` (`5.871` / `27.434`, `+0.48%` / `+0.83%` worse). Stays default `universal`.
- **Arc 140V SYCL Round 15 (`laptop-r6/bench_r15-*.json`, live `sycl-live` DFlash2, `32.0.101.9175`, 70% Shared GPU Memory Override):** tested 5 SYCL opt-ins (`6/6` and `76%` acceptance on every arm): control `base1`/`base2` `t2pp 311.5–316.6`, `t1/t2/t4 41.4–41.5 / 36.0–36.2 / 43.2–43.6 tok/s`; `GR_CACHED_NORM=3`+`GR_LO_ONCE=1`+`GR_NORM_BOUNDS=1` (`41.4/36.1/43.5`), `GDN_STATE_COMMIT=1` (`41.3/36.2/43.5`), `EXPERT_STAGE=1` (`41.5/36.3/43.5`), `DMA_BATCH=2` (`41.1/36.3/43.3`) all flat; `MIRROR_ADAPT=1` (`40.6/35.5/42.7`) `-2%` slower.
- **Arc 140V SYCL Round 16 (`laptop-r6/bench_r16-iq2xxs*.json`, `qe16_*.json`):** switched laptop daily driver to Unsloth **`UD-IQ2_XXS` (`11.88 GB`) at `64K` context** (`--kv k8v4`, DFlash2): `6/6` twice (`39.7 / 36.7 / 40.6 tok/s`, `43.7 tok/s` live 64K), **`15/16` (`8/8` intel, `7/8` tool — identical to `UD-IQ3_XXS`, only missing `T3_key_order_cache` on upstream terminal)**, `36.8 tok/s` avg decode, `312.0 tok/s` 4.5K needle pp, using `15.16 GB` RAM (`8.51 GB` free, `9,479/10,240` experts resident in VRAM at 64K) vs `UD-IQ3_XXS` (`20.12 GB` RAM, `3.43 GB` free at 32K) and Bonsai 2.5 Ternary 27B (`14.00 GB` RAM, `14/16`, `26.8 tok/s` decode, `225.9 tok/s` needle pp). Removed `UD-IQ3_XXS`, Bonsai 2.5, and Vulkan fallback from the laptop.
- **Arc 140V SYCL Round 17 + `bleeding-edge` parity (`ed21a8812`..`e01f243f5`):**
  - Round 17 flag sweep on `UD-IQ2_XXS` (64K): `--spec 4` (`base1`/`base2`: `6/6`, `t2pp 309.7–310.3`, `t1/t2/t4 39.7–41.2 / 36.7–37.2 / 40.6–42.0`, `77%` acc) beats `--spec 6` (mixed: `t4 43.8`, `t2pp 300.0`, `74%` acc), `--spec 7` (`t2pp 292.7`, `71%` acc), `STRATA_SYCL_IQ2_XXS_I8=1` (`t2pp 297.9`, `t4 39.5`), `STRATA_PRIVATE_GU_XXS_PACKED=1` (`-15%` prefill, `t2pp 263.9`), and `STRATA_PRIVATE_B60_DECODE_LAYOUT=1` (fails to start on iGPU).
  - Upgraded laptop `terminal/` to `bleeding-edge` (`STRATA_TOOL_ORDER=1`) -> **`16/16` (`8/8` tool, `8/8` intel, `0` JSON errors, `0` leaked XML, `38.0 tok/s` avg, `T3` turn-2 `1.181 s`)**.
  - Ported **external LoRA** (`--lora` / `--lora-scaled` in `engine/sycl/src/kernels/cuda/lora.dp.cpp` + `layer.cpp`/`verify.cpp`/`mtp.cpp`/`dflash2.cpp`/`prefill.cpp`/`generate.cpp`) + `fuse_head_gr` `mix_q8` fix: verified `6/6` on `build-sycl-fork` (`base`: `41.0/37.5/42.0`, `14.24 GB` RSS; `--lora opencode-lora.gguf`: `6/6`, `26.3 MiB` VRAM, `39.5/38.8/41.1`, coherent output shift; `scale=0`: `6/6`, exact base token counts).
  - Ported **DFlash2 BF16 KV ring** (`df2_kv_ring_bf16` + `df2_attention_bf16`, `STRATA_DF2_KV_BF16=0` opt-out): A/B on `build-sycl-fork` (`20.2 MiB` vs `40.4 MiB`, identical output lengths) gained **`+3.0%` (`T2` `38.0` vs `36.9`), `+3.3%` (`T3a` `31.1` vs `30.1`), `+2.9%` (`T3b` `39.4` vs `38.3`), `+4.0%` (`T4` `42.1` vs `40.5`)**. Swapped laptop live launcher to `build-sycl-fork\strata.exe` (keeping `build-sycl-live` as rollback) and verified **`16/16`** live (`t3_turn2_ttft_s 1.179 s`, `37.1 tok/s` avg).

### 14g. Wave E+E2, `sm_86` Unlocks (`329.3 -> 331.5 tok/s`), GPU-Unlock UEFI & Coding H2H (2026-12-10)

- **Wave E+E2 (`2ec7e3210`, 9 CUDA PRs `#9067..#9095` + Stager CPU governor):**
  - `STRATA_CUDA_STACK_BYTES=256` (`#9092`): `-92 MiB` VRAM on Turbo/Full, Flash-Next `107.2` (`+1.8%`) / `163.4` edit (`+2.2%`) / `-6 s` load.
  - `STRATA_PF_R16=1 + STRATA_PF_DM16=1` (`#9081`): Full `215.5 tok/s` (`+1.6%`), `3,101.2` cold pp. (`STRATA_PF_FUSE_COMBINE_WRITE=1` broke Turbo edit `427.4` -> rejected.)
  - `STRATA_HC_Q8/SOA128` (`#9069`) collapsed Turbo to `257.8` tg / `117` edit -> rejected.
- **`sm_86` Unlock Pack & `quant_quality.py` PPL Bisect:**
  - Unlocking `STRATA_NV8211=1` + `sm_120` bit-exact pack + `STRATA_QSA_PA_V3=2` + `STRATA_SELECT_F16=3` + `STRATA_DF2_GEMM_TC=1` + `STRATA_GDN_W64_PIPE=8` jumped Turbo initially to `339.5`, but `quant_quality.py` caught `PPL = 1,621,488` (`top1 = 0.92%`).
  - 5-group bisect isolated exact culprit: **`STRATA_VHEAD_BITPLANE=1`** (`PPL 1,811,084`, `top1 0.90%` -> rejected). All other 4 groups verified **100% bit-exact** (`PPL 5.890`, `top1 94.25%`).
  - Clean promoted Turbo (stock boot, 250 W): **`329.3 tok/s`** (`+12.8%` vs `291.9`), **`956.0`** edit (`+6.5%`), **`4,790.5`** cold pp (`+4.7%`), `21,039 MiB` VRAM (`-92 MiB`), **`16/16`** eval. Kept off Full/Gaming (`STACK_CORE` slowed Loop ON decode `-2%` to `-3.4%`).
- **Rejected Probes:**
  - Unsloth `Q8_0` PLE shard (`21.76 GB`): `PPL 5.791` vs `5.890` (`-0.099`), but cost `-20.1 tok/s` (`329.3 -> 309.2`, `-6.1%`) -> dropped & deleted.
  - `--kv`: `int8` (`195.7` / `3,006.6`) beat `k8v4` (`182.9`), `q4_0` (`182.0`), `fp8` (`178.0`).
  - `STRATA_ADAPT_ALL` (regressed Gaming `162.6`, crashed Flash-Next) and `STRATA_BATCH_PLE_OVERLAP=1` (slightly slower) -> rejected.
- **GPU-Unlock UEFI A/B (RTX 3090 @ `250 W`, apples-to-apples vs promoted stock configs):**
  - Turbo default: cold pp `4,790.5 -> 5,147.4` (**`+7.5%`**), tg `329.3 -> 329.8`, edit `956.0 -> 960.2`.
  - Turbo + `STRATA_BF16_TC=1` (promoted): cold pp **`5,166.8`** (**`+7.9%`**), tg **`331.5`** (peak `332.0`), edit **`962.3`**, `i2 2/2` pass.
  - Full default: cold pp `3,101.2 -> 3,304.9` (**`+6.6%`**), tg `215.5 -> 214.6`.
- **Coding Quality Head-to-Head (`code_h2h`, 10 hard unit-tested Python tasks, `max_tokens=8192`):**
  - `qwen4_gaming` (Loop OFF): **`6/10`** (`42/46` subtests, `158.3` avg tok/s) — **#1**.
  - `flash_next`: `5/10` (`46/52` subtests, `90.2` avg tok/s) -> **retired** (`qwen4_gaming` beat it at `1.75×` speed).
  - `qwen4_full` (Loop ON): `4/10` (`32/39`, `167.9` avg, only config passing C01 `7/7`, 3× 8K cap).
  - `qwen4_turbo` (Loop OFF): `3/10` (`23/30`, `266.4` avg, 4× 8K cap).
  - `qwen4_gaming_loop` (Loop ON): `3/10` (`17/24`, `155.9` avg, 4× 8K cap).

### 14h. Upstream v0.2.34 sync, RTX30 Q4 flag, new quants, opencode token bench (2026-12-18)

I merged upstream v0.2.34 (`eb6613fa6`) into bleeding-edge and kept the default-on sm_86 IL tables over upstream's opt-in
`STRATA_RTX30_Q4`. ABBA on the four shipped configs, live build against the merge build (decode tok/s, median of two
runs each): Turbo 348.1 -> 351.1, Max 210.4 -> 213.5, Gaming 193.0 -> 194.3, Gaming-Loop 193.7 -> 194.6. No regression.

`STRATA_RTX30_Q4=1` on the merge build: decode +0.3% (Turbo) and +1.4% (Gaming), but the copy-heavy edit probe drops from
about 1000 to 455 tok/s (Turbo) and 825 to 418 (Gaming). I did not adopt it.

New quants against UD-IQ3_XXS (same engine, flags and n-gram table): the K-quants decode 6 to 8% slower (ISTA Q3_K 319 vs
339, Fable-5 Q3_K_M 324 vs 353 tok/s on Turbo) and Fable-5 cold prefill is 45% slower. QUASAR IQ3_XXS and Ora 3.5bpw cannot
be packed: `iq_pack` refuses layers whose gate and up experts differ in type.

Opencode token bench (8 small fix/feature tasks through the real agent, isolated config, `scripts/Run-OpencodeBench.py`):
UD-IQ3_XXS at effort low and high both pass 8/8 at about the same cost (7.7k and 8.7k generated tokens, 56 and 45 steps).
Fable-5 Q3_K_M writes about 47% fewer tokens on 7 of 8 tasks but hit one runaway tool loop (380 to 440 steps) in each run,
and its wall time per task is higher. UD stays live.

### 14i. `--lora` restored and extended, Fable-5 adapter on UD (2026-12-18)

My 12-15 merge of upstream into bleeding-edge replaced `generate.cpp` and dropped the LoRA hooks in `core/layer.cpp`,
`core/mtp.cpp`, `core/verify.cpp` and `prefill/prefill.cpp`, so later builds either rejected `--lora` or accepted it and
applied nothing. I restored them (`43addad39`) and added GDN `attn_qkv` / `attn_gate` and the shared expert's gate, up and
down as targets; `tools/peft_lora_to_gguf.py` maps them and reorders the GDN value heads to the GGUF's tiled order.
Without `--lora`, decode matches the previous build (ABBA, four profiles, within noise).

Fable-5 adapter (rank 32) on UD-IQ3_XXS, one run each: opencode bench 8/8 for plain UD (45 steps), full adapter (low: one
658-step runaway on `dates`, 705 steps total; high: 51 steps) and partial q/k/v/o (43 steps). The 16-task eval is 15/16 for
both UD and UD + full adapter, with different misses; decode averages 208 against 263 tok/s with the adapter. No gain, so
UD stays live without it. The value-head reorder is not checked numerically against the Hugging Face checkpoint.

Cost of the adapter on decode (UD, 3 timed runs each, tok/s): none 252-256, attention q/k/v/o (40 projections) 256-258,
GDN qkv/z (90) 243-247, shared expert (120) 235-238, all 250 projections 204-207 (-19%). That is about 2 us per adapted
projection, which I read as the launch cost of two small kernels at n = 1 (not profiled); attention-only is free. A fused
A-then-B launch per projection would be the fix, and I did not write it because the adapter gave no quality gain.
Upstream already has open LoRA PRs (#3267, #9065, #9310, #10241), so I am sharing these findings as comments, not a PR.

## Final quality check (shipped configs, 16-task eval, greedy)

| Profile | Tool | Reasoning | Total | Avg decode | 4.5K needle prefill | Turn-2 tool TTFT |
| :--- | :---: | :---: | :---: | ---: | ---: | ---: |
| Qwen4 Full (`:8085`, Loop on) | 8/8 | 8/8 | **16/16** | 166.4 | 2,526 | 0.210 s |
| Qwen4 Turbo (`:8085`, Loop off) | 8/8 | 8/8 | **16/16** | 242.2 | 3,565 | 0.161 s |
| Qwen4 Gaming (`:8084`, Loop on, 9 GB reserve) | 8/8 | 8/8 | **16/16** | 156.0 | 2,527 | 0.218 s |
| Flash-Next `IQ1_M` (`:8080`) | 8/8 | 7/8 | 15/16 | 90.3 | 1,985 | 0.361 s |

0 JSON errors and 0 leaked XML in every row. Flash-Next misses the strict format task, same as before this work.

## Known issues

- Fixed in `7f6ff101f`: `test_drafting.py::test_the_engine_takes_the_vocabulary_file_alone` now expects the
  `STRATA_DF2_HEAD=native` standalone condition. The `test_drafting*` files pass (443 passed, 1 skipped).
- The 64-row window allocates about 360 MiB of verify buffers (the whole-GPU nvidia-smi delta in the A/B was about +250 MiB). Fine on 24 GB; on 6–8 GB cards use a 16-row build.

## Ideas for upstream

1. Ship `STRATA_MOE_SH9` gated by expert type, not globally: it helps GSQ `IQ2_*`, and before `#8778` it hurt Unsloth i-quants.
2. When `STRATA_WINDOW_MAX_T > 16` on MSVC, set `/STACK:16777216` in `strata_gpu_engine.cmake`. Main refuses widths
   over 16, so this only matters for #8341's 32 / 64-row build; I posted it there
   ([comment](https://github.com/Niko1221/Strata/pull/8341#issuecomment-7472081065)) instead of opening a PR against main.
3. Default to 7 drafts (`--spec 7`) and non-causal drafter attention for DFlash2 on 64-row `sm_86` builds.
4. Raise the I2-style eval budgets: 512 tokens is right at the edge for Qwen4's reasoning on that task.
5. `quant_quality.py` compare would benefit from a "Loop on vs off" preset — the 5% agent-transcript perplexity win
   is the clearest evidence for the Loop adapter I have seen.
