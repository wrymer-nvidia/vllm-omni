# Evidence files

Base `ea2941630adf`, head `466ec012e5b0`, one NVIDIA B200, one server at a time. Each run directory
holds `measured_0.mp4` (the other requests of the run have the same sha256, see `sha256.txt` and
`requests.jsonl`), `ffprobe.txt`, `request.json`, `env.txt` and `server.log`.

| Directory | Run name in `summary.txt` | Server | Steps | Warm-up + measured |
|---|---|---|---|---|
| `eager-base`, `eager-head` | `pr4f-{base,head}-card-s35-eager` | `--enforce-eager` | 35 | 1 + 2 |
| `compiled-base`, `compiled-head` | `pr4f-{base,head}-card-s35` | default | 35 | 1 + 3 |
| `cond-index-2-base`, `cond-index-2-head` | `pr4f-{base,head}-cond2-s8-eager` | `--enforce-eager` | 8 | 1 + 1 |
| `image-input-base`, `image-input-head` | `pr4f-{base,head}-image-s8-eager` | `--enforce-eager` | 8 | 1 + 1 |
| `stage-head-full-forced`, `stage-head` | `pr4f-instr-{full,head}-card-s2` | default, head + `instr_on_466ec01.diff` | 2 | 1 + 3 |
| `latent-compare` | `pr4f-instr-compare-card-s2` | `--enforce-eager`, head + `instr_on_466ec01.diff` | 2 | 1 + 1 |

`summary.txt` and `stage_summary.txt` are produced by `summarize.py` and `stage_summary.py` from these
records. `gates_base.log` and `gates_head.log` are the unit-test, lint and type-check runs.
`scripts/` holds the launch, queue, gate and build scripts with local paths replaced; `queue.sh` sets
the image and commit that `launch.sh` defaults would otherwise name.
