# TODO

Pending work for this fork. Read the fork rules in [AGENTS.md](AGENTS.md) first.

## Laptop with the Core Ultra 7 258V: run Uni-Merge through SYCL (for AGY)

Asked by the owner on 2026-12-29. Done on the laptop (Windows 11, Arc 140V, 32 GB shared memory), not on the 3090 desktop.
Uni-Merge IQ3_XXS replaced Qwen4 UD-IQ3_XXS in the desktop launchers on 2026-12-29.

### 1. Copy the files from the desktop (about 53 GB with everything)

| File | Size | Needed |
| --- | --- | --- |
| `L:\unimerge-iq3\final\trunk40-UNI-IQ3_XXS.gguf` | 15.6 GB | yes: `--native` and `--native-dense-gguf` |
| `L:\unimerge-iq3\final\pack\` (whole folder) | 0.7 GB | yes: `--pack` |
| `L:\unimerge-iq3\uni-iq3-completo.gguf` | 35.8 GB | only for `--ple-gguf`. If the disk is short, use the PLE file of the Qwen4 setup already on the laptop and write down which one was used |
| `E:\strata\Strata-data\models\qwen4-35b-a3b\mmproj-BF16.gguf` | 0.84 GB | for vision; it is the original Qwen4 one |
| the `tokenizer` folder of the Qwen4 pack | small | yes: Uni-Merge uses the original tokenizer |
| `E:\strata-fork\dflash2\qwen4\qwen4-35b-a3b-dflash2.q4_0.pack` | | for DFlash2 |
| `E:\strata-fork\dflash2\qwen4\vocab-corto\en-es.bin` | small | for step 3 |

A new calibration of Uni-Merge is planned on the desktop. Check with the owner whether the trunk file was replaced before copying it.
The weights are not in this repository and must not be added to it.

### 2. Does it load, and how does it compare

- [ ] Back up the current laptop engine and config. Build with "Windows Intel Arc / Lunar Lake SYCL Build" in the README.
- [ ] First measure how much fits. Memory is shared between CPU and GPU: write down free RAM, the GPU share and the largest context that loads without paging.
- [ ] Load Uni-Merge with the config used today for Qwen4 IQ3, changing only the model paths.
- [ ] Compare against the original Qwen4 IQ3 on the same laptop, same settings, same power mode and plugged in: prefill, decode, first token, peak memory. Three runs each, alternating the order.
- [ ] Check quality too: Spanish text, a short program, a tool call and one picture. The engine log must say `DFlash2 drafter on`.

### 3. Bring over what worked on the 3090, one at a time

- [ ] Short draft vocabulary: `--mtp-draft-vocab en-es.bin`. One file and one option, so try it first.
- [ ] Wider lookup windows and `--spec 8`: `--lookup-sizes 16,24,32,48,64 --lookup-max-t 64`.
- [ ] Resident experts in 16-row tiles (`STRATA_EXPERT_STILE`, PR #5). The CUDA kernels cannot be copied: they need an XMX version. Only worth starting if the two above are done and expert time still dominates.

Keep a change only if it is faster in the A/B and the answers do not get worse. If the output is not identical, say so.

### 4. Leave written

- [ ] Numbers, driver, commit and exact config in the laptop section of the README and in `docs/DANGEROUS_STRATA_FINDINGS.md`, including what did not help.
- [ ] A launcher on the laptop for the setup that wins, and the previous one kept to go back.
- [ ] Work on a branch and open a PR to `bleeding-edge` in this fork. Nothing to upstream without the owner's OK.

## To look into later

### STRATA_KQP_XE2 on the 140V (PR #12679, closed on 2027-01-01)
- Gave 3-4 % faster decode on v0.2.47. On v0.2.49 it is slower: prose 36.9 to 30.7 tok/s, code 66.9 to 62.5, copy 87.0 to 82.1 (same text). Reading is equal.
- First suspect: it does not add up with STRATA_MMVQ_KREG and the newer decode defaults. Start with both switches on and off, forced text (STRATA_FOLLOW), then turn off one kernel at a time.
- Branch kept. Raw numbers on the laptop: C:\strata-fork\lbench\abxe2.jsonl

### A loaded LoRA costs speed while it is off (2027-01-02)
- RTX 3090, v0.2.49, `--lora` with `"lora_default": false`, same text with and without the adapter: prose 196 to 164 tok/s, code 438 to 380, copy 629 to 554. Reading is equal.
- Why: `Lora::covers()` is true from load time, so the decode windows are captured without the fused kernels, and the flag only skips the add.
- Idea: when a request changes the switch, make `covers()` follow it and capture the windows again (about 0.6 s for all widths). Check the prompt path and the parked chats.
