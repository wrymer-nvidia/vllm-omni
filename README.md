# Evidence for vllm-project/vllm-omni PR #11416

SeaCache for `Cosmos3MultiviewPipeline` (Cosmos3-Nano-Transfer-Auto). The videos are model-generated output.

## Tested revisions

| | |
| --- | --- |
| Base | `5dd51173a66893a415bfe8c22c389967420f8fd8` (`main`) |
| Test head (measured commit) | `2bc99b1d406e59b5bf5b7c0eabfef1cfdd94aaff` |
| PR head | `4f4c76ecb10645e8f2346c9492f4c78851486fae` |

"Head" in the run and result tables below means the test head. Commits after it add tests, plus one commit (`4f4c76ecb`) whose only runtime change is the
cache-backend check in the pipeline constructor: `git diff 2bc99b1d4 4f4c76ecb -- vllm_omni` is 2 insertions
and 3 deletions in `_validate_multiview_cache_backend`. That code runs once when the pipeline is built and
is not on the request path. `runs/fix-before-off` and `runs/fix-after-off` run the same request on the
commit before it and on the head.

## Setup

- Image built from the base commit with `docker/Dockerfile.cuda`. Base runs use the code in the image; head
  runs mount the branch's `vllm_omni/` over the installed package.
- NVIDIA H200 NVL, driver 615.71.10. vLLM 0.34.0, torch 2.14.0+cu130, diffusers 0.42.1, CUDA 13.0. Each
  run's `env.txt` and `pip_freeze.txt` record its own environment; the two `fix-*` runs used NVIDIA H100
  80GB HBM3 GPUs with a later build of the same image recipe.
- Model `nvidia/Cosmos3-Nano-Transfer-Auto`, revision `29c7f8ca`.
- Server: `vllm serve nvidia/Cosmos3-Nano-Transfer-Auto --omni --model-class-name Cosmos3MultiviewPipeline --no-guardrails --host 0.0.0.0 --port 8000 --init-timeout 1800`,
  plus the flags listed per run below (`serve_args` in each `env.txt`).
- Request (`runs/*/request.json`): the model card's quick start on `/v1/videos/sync`, three cameras
  (front-wide, cross-right, cross-left), 201 frames per camera, 832x480, 30 fps, 35 steps, guidance 3,
  flow shift 10, seed 0. The two `fix-*` runs use 29 frames.
- Timing is client wall time; memory is the server's `X-Peak-Memory-MB`. Both are in `requests.jsonl`.

## Files

| Path | Content |
| --- | --- |
| `clips/cache_off.mp4`, `clips/sea_cache.mp4` | Unmodified server outputs of the head, first measured request of `head-off` and `head-sea`. 832x480, 30 fps, 603 frames (3 cameras x 201, camera-major), 20.1 s. |
| `runs/<run>/` | `requests.jsonl` (wall time, `X-Inference-Time-S`, `X-Peak-Memory-MB`, `X-Stage-Durations`, output SHA-256 per request), `server.log`, `env.txt`, `pip_freeze.txt`, `request.json`, `ffprobe.txt`, `gpu_memory_1s.csv`. The Ulysses and `fix-*` runs also hold their output `measured_0.mp4`. |
| `runs/psnr.json` | File identity and PSNR on decoded frames for the pairs quoted below. |
| `harness/` | Client, server wrapper, launcher, PSNR script, `logging_overlay.diff`. |
| `SHA256SUMS` | Checksums of every file. |

Host name, user name and workspace paths in text records are replaced with placeholders.

## Runs

| Run | Code | Extra flags | GPU | Requests |
| --- | --- | --- | --- | --- |
| `main-off` | base | | 0 | 1 warm-up + 3 |
| `head-off` | head | | 0 | 1 warm-up + 3 |
| `head-sea` | head | `--cache-backend sea_cache` | 0 | 1 warm-up + 3 |
| `head-off-prof`, `head-sea-prof` | head | `--enable-diffusion-pipeline-profiler` (and `--cache-backend sea_cache`) | 1 | 1 warm-up + 1 |
| `main-off-start2`, `head-off-start2` | base, head | | 1 | 1 |
| `cfgp-off`, `cfgp-sea` | head | `--num-gpus 2 --cfg-parallel-size 2` (and `--cache-backend sea_cache`) | 0+1 | 1 |
| `uly-off`, `uly-sea` | head | `--num-gpus 2 --ulysses-degree 2` (and `--cache-backend sea_cache`) | 0+1 | 1 |
| `fix-before-off`, `fix-after-off` | `ca79fc5b0`, `4f4c76ecb` | | H100 | 1 |

`main-off`, `head-off` and `head-sea` ran one after another on the same GPU. `cfgp-sea` and `uly-sea` ran
with two `logger.info` lines added to the SeaCache hook (`harness/logging_overlay.diff`) to record the
skip decision per rank; that overlay is not part of the PR and was not used in any other run.

## Results

### Latency and peak memory (compiled, 1 warm-up + 3 measured)

| Column | Warm-up | Measured (s) | Mean | P50 | Max | Peak memory |
| --- | --- | --- | --- | --- | --- | --- |
| base, cache off | 591.2 | 575.3, 573.3, 574.5 | 574.4 | 574.5 | 575.3 | 43,274 MB |
| head, cache off | 591.7 | 574.1, 572.4, 572.7 | 573.0 | 572.7 | 574.1 | 43,274 MB |
| head, `sea_cache` | 324.4 | 306.1, 305.5, 306.6 | 306.1 | 306.1 | 306.6 | 49,490 MB |

### Stage attribution (head)

| Stage | Cache off | `sea_cache` | Source |
| --- | --- | --- | --- |
| Request total | 573.0 s | 306.1 s | measured mean |
| Denoising loop, 35 steps | 550 s | 283 s | progress lines in `server.log` of the timed runs |
| VAE encode / decode | 3.3 s / 10.1 s | 3.0 s / 10.1 s | profiler runs |
| Remainder | about 10 s | about 10 s | difference |

### Cache-off equivalence

| Runs | Output |
| --- | --- |
| `main-off`, `head-off` (all requests), `main-off-start2`, `head-off-start2`, `cfgp-off` | one identical file, `028a09997984…` (`clips/cache_off.mp4`) |
| `fix-before-off`, `fix-after-off` | one identical file, `702de6a90b1a…` |

### SeaCache against the uncached output

PSNR on decoded frames, same request and seed (`runs/psnr.json`). PSNR measures divergence from the
uncached sample; the clips are the quality artifact.

| Pair | PSNR | Per camera |
| --- | --- | --- |
| `head-off` vs `head-sea` | 24.85 dB | 25.30 / 26.37 / 23.40 |
| `uly-off` vs `uly-sea` | 24.12 dB | 24.34 / 24.49 / 23.59 |

### Parallel topologies (one request each)

| Case | Cache off | `sea_cache` | Peak memory off / on | Skipped evaluations |
| --- | --- | --- | --- | --- |
| 2-way CFG parallel | 327.2 s | 192.4 s | 43,056 / 46,166 MB per GPU | 17 of 35 on each rank |
| Ulysses degree 2 | 397.8 s | 228.6 s | 39,696 / 42,028 MB per GPU | 34 of 70 on each rank |

The CFG-parallel outputs are byte-identical to `clips/cache_off.mp4` and `clips/sea_cache.mp4`, so they are
not duplicated here. The Ulysses outputs are in `runs/uly-off` and `runs/uly-sea`; the Ulysses uncached
output differs from the single-GPU uncached output (26.53 dB).
