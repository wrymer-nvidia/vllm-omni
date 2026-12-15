# Evidence for vllm-project/vllm-omni: SageAttention same-view pass for Cosmos3 multiview

Opt-in SageAttention 2.2 kernel for the same-view pass of `Cosmos3MultiviewPipeline`
(Cosmos3-Nano-Transfer-Auto), branch `cosmos3-multiview-sage-same-view`. The videos are model-generated output.

## Tested revisions

| | |
| --- | --- |
| Base | `6435c04434bc572723ea336556a4293ad2d63bec` (`main`) |
| Head (measured commit, PR head) | `082e1312f4bb153b85fc3a3c890ee782f894adef` |

## Setup

- One image built from the base commit and one from the head commit with `docker/Dockerfile.cuda`, each with
  SageAttention 2.2 (`eed55afe`) installed on top (`harness/install_sageattention.sh`). No code is mounted
  over either image in the timed and identity runs; `env.txt` of each run records the image id.
- NVIDIA H200, driver 620.70.10, x86_64. vLLM 0.35.0, torch 2.14.0+cu132, diffusers 0.42.1, CUDA 13.2.
  `env/pip_freeze_base.txt` and `env/pip_freeze_head.txt` list the packages of the two images.
- Model `nvidia/Cosmos3-Nano-Transfer-Auto`, revision `29c7f8ca`.
- Server: `vllm serve nvidia/Cosmos3-Nano-Transfer-Auto --omni --model-class-name Cosmos3MultiviewPipeline --no-guardrails --host 0.0.0.0 --port 8000 --init-timeout 1800`,
  plus the flags listed per run below (`serve_args` in each `env.txt`).
- Request (`runs/*/request.json`): the model card's quick start on `/v1/videos/sync`, three cameras
  (front-wide, cross-right, cross-left), 201 frames per camera, 832x480, 30 fps, 35 steps, seed 0.
- Timing is the server's `stage_0_gen_ms` from `X-Stage-Durations`; client wall time and
  `X-Peak-Memory-MB` are in `requests.jsonl` as well.

## Files

| Path | Content |
| --- | --- |
| `clips/base.mp4`, `clips/sage_attn.mp4` | Unmodified server outputs, first measured request of `gpu0-base` and `gpu0-head-sage`. 832x480, 30 fps, 603 frames (3 cameras x 201, camera-major), 20.1 s. |
| `pair_videos/` | Per-camera side-by-side clips, base on the left and `SAGE_ATTN` on the right, cut from the two clips above and re-encoded (`harness/pair_videos.sh`). |
| `runs/<run>/` | `requests.jsonl` (wall time, `X-Inference-Time-S`, `X-Peak-Memory-MB`, `X-Stage-Durations`, output SHA-256 per request), `server.log`, `env.txt`, `request.json`, `ffprobe.txt`, `gpu_memory_1s.csv`, `sha256.txt`. `func-*-sage` runs also hold `code.diff`. |
| `runs/psnr.json` | Per-camera PSNR on decoded frames, `gpu0-base` against `gpu0-head-sage`. |
| `harness/` | Client, server wrapper, launcher, queue script, PSNR script, SageAttention install, pair-video recipe. |
| `SHA256SUMS` | Checksums of every file. |

Host name, user name and workspace paths in text records are replaced with placeholders.

## Runs

| Run | Code | Extra flags | Requests |
| --- | --- | --- | --- |
| `gpu{0,1,2}-base` | base image | | 1 warm-up + 3 |
| `gpu{0,1,2}-head-off` | head image | | 1 warm-up + 3 |
| `gpu{0,1,2}-head-sage` | head image | `--diffusion-attention-backend SAGE_ATTN` | 1 warm-up + 3 |
| `eager-base`, `eager-head-off` | base image, head image | `--enforce-eager` | 1 warm-up + 1, 57 frames, 4 steps |
| `func-*` | see "Functional checks" | | 1 warm-up + 1 |

Each of the three arms ran once on each of three GPUs of one node, three servers at a time on different
GPUs, so every comparison below is between runs on the same GPU.

## Results

### Latency and peak memory (compiled, 1 warm-up + 3 measured, `stage_0_gen` seconds)

| GPU | Arm | Warm-up | Measured (s) | Mean | P50 | Max | vs base | Client wall mean | Peak memory | Output sha256 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | base | 538.3 | 516.9, 520.2, 519.7 | 519.0 | 519.7 | 520.2 |  | 520.7 | 43,274 MB | `f44b7ae7606f…` |
| 0 | head, nothing selected | 533.5 | 520.3, 517.0, 520.4 | 519.2 | 520.3 | 520.4 | +0.1% | 521.0 | 43,274 MB | `f44b7ae7606f…` |
| 0 | head, `SAGE_ATTN` | 494.3 | 477.3, 476.9, 477.2 | 477.1 | 477.2 | 477.3 | -8.1% | 478.8 | 43,274 MB | `ce05e4d79fd6…` |
| 1 | base | 544.1 | 527.9, 527.8, 527.8 | 527.8 | 527.8 | 527.9 |  | 529.6 | 43,274 MB | `f44b7ae7606f…` |
| 1 | head, nothing selected | 547.9 | 529.5, 530.0, 529.9 | 529.8 | 529.9 | 530.0 | +0.4% | 531.6 | 43,274 MB | `f44b7ae7606f…` |
| 1 | head, `SAGE_ATTN` | 502.8 | 487.0, 484.5, 487.0 | 486.1 | 487.0 | 487.0 | -7.9% | 487.8 | 43,274 MB | `ce05e4d79fd6…` |
| 2 | base | 540.0 | 524.0, 523.7, 523.2 | 523.7 | 523.7 | 524.0 |  | 525.4 | 43,274 MB | `f44b7ae7606f…` |
| 2 | head, nothing selected | 540.2 | 524.6, 524.1, 524.2 | 524.3 | 524.2 | 524.6 | +0.1% | 526.1 | 43,274 MB | `f44b7ae7606f…` |
| 2 | head, `SAGE_ATTN` | 497.4 | 480.3, 480.4, 479.8 | 480.1 | 480.3 | 480.4 | -8.3% | 481.9 | 43,274 MB | `ce05e4d79fd6…` |

### Nothing selected: head against base

| Runs | Output |
| --- | --- |
| `gpu{0,1,2}-base`, `gpu{0,1,2}-head-off`, all requests | one identical file, `f44b7ae7606f…` (`clips/base.mp4`) |
| `eager-base`, `eager-head-off` | one identical file, `65232f9b5f17…` |

### `SAGE_ATTN` against the default kernel

`gpu{0,1,2}-head-sage` produce one identical file on all requests, `ce05e4d79fd6…` (`clips/sage_attn.mp4`).
PSNR on decoded 8-bit RGB frames, same request and seed (`runs/psnr.json`). PSNR measures divergence from
the default-kernel sample; the clips are the quality artifact.

| Pair | PSNR, mean over cameras | Per camera | Minimum frame |
| --- | --- | --- | --- |
| `gpu0-base` vs `gpu0-head-sage` | 22.65 dB | 22.51 / 22.29 / 23.15 | 17.00 dB |

### Functional checks

These ran on another H200 node before the head commit was made, with the branch's working tree mounted over
an image built at the previous revision of the branch (`060840446`); `code.diff` in each `func-*-sage` run
is that tree's difference to `060840446`. Base runs use the base image. They show that the paths generate;
they are not latency claims, and their outputs are not included.

| Case | Request | Base | `SAGE_ATTN` |
| --- | --- | --- | --- |
| LiDAR control, 3 cameras (`func-lidar-*`) | 29 frames, 4 steps | 14.7 s, 40,074 MB | 14.4 s, 40,074 MB |
| 2 GPUs, Ulysses degree 2 strict (`func-sp2-*`) | 29 frames, 4 steps | 4.5 s, 36,474 MB per GPU | 4.7 s, 36,474 MB per GPU |
| 2 GPUs, CFG parallel 2 (`func-cfg2-sage`) | 29 frames, 4 steps | not run | 4.3 s, 36,426 MB per GPU |
| 7 cameras, 1280x720 (`func-7cam720p-s6-*`) | 201 frames, 6 steps | 1024.0 s, 77,414 MB | 901.5 s, 78,148 MB |

The seven-camera base and `SAGE_ATTN` runs used different GPUs and one measured request each.
