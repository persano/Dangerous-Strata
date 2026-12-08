# Example Qwen4 configs (RTX 3090, 24 GB)

The three Qwen4 configs I run every day, with the paths replaced by placeholders. The README benchmark rows come from these.

| File | Profile | Port |
| :--- | :--- | :---: |
| `qwen4-turbo.json` | Full-VRAM Turbo: 256K context, Loop off | `8085` |
| `qwen4-full.json` | Full-VRAM: 256K context, Loop on | `8085` |
| `qwen4-gaming.json` | Gaming: 64K context, 9 GB VRAM reserve, CPU experts, Loop on, CPU governor on | `8084` |

Replace the placeholders before use:

- `<STRATA_DIR>`: the stock Strata install folder, which holds `terminal\` and `Strata-data\`.
- `<FORK_DIR>`: the folder where you keep this fork's binaries (`bin\q4_lite\strata.exe`, built with
  `Build-Engines.ps1`), the DFlash2 pack (`dflash2\qwen4\`), the Knapsack expert profiles (`profiles\`) and the logs.
- `<LOCALAPPDATA>`: `%LOCALAPPDATA%`. Only the vision helper `strata-vision.exe` comes from there.

Start one with this repo's server and the stock Strata Python:
`<STRATA_DIR>\terminal\.venv\Scripts\python.exe -B terminal\serve\server.py --engine strata --config <file> --port <port>`.
All my numbers are at a 250 W GPU power limit (`nvidia-smi -pl 250`).
