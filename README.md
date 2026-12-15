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

## Multi-GPU owner change (`multi-gpu-cfg2/`)

Added for the review question whether the shorter vision tasks, which move to other owner ranks,
still give the same conditioned latents and output. Same base `ea2941630adf` and head `466ec012e5b0`,
two NVIDIA H100 80GB, `--num-gpus 2 --cfg-parallel-size 2 --enforce-eager` (SP=1 x CFG=2 grid), the
request above (3 cameras, 201 frames, 832x480, seed 0, default conditioning prefix). Base and head
each run on an image built from their own commit (`scripts/build.sh`), one server at a time, base first.

| Directory | Code | Steps | Warm-up + measured |
|---|---|---|---|
| `eager-s35-base`, `eager-s35-head` | image as built | 35 | 1 + 2 |
| `instr-s2-base`, `instr-s2-head` | image + `instrumentation.diff` (same 16 lines on both sides) | 2 | 1 + 1 |

The instrumented servers log, on every grid rank, the owner of each VAE task (`PR4INSTR owners`) and
sha256 of the conditioned vision latent frames, `condition_latents`, the control latents and the
initial latents (`PR4INSTR latents`, `PR4INSTR frame`). `compare.txt` is `scripts/compare.py` over
these four runs: owner maps differ (base: vision/0,1,2 on ranks 0,1,0; head: all on rank 1), latent
hashes are equal between base and head and between ranks, and every MP4 of a pair has the same sha256.
