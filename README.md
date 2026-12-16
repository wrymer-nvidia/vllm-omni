# Evidence for vllm-project/vllm-omni: SageAttention same-view pass for Cosmos3 multiview

Opt-in SageAttention 2.2 kernel for the same-view pass of `Cosmos3MultiviewPipeline`
(Cosmos3-Nano-Transfer-Auto), branch `cosmos3-multiview-sage-same-view`. The videos are model-generated output.

## Revisions

| | |
| --- | --- |
| Base | `6435c04434bc572723ea336556a4293ad2d63bec` (`main`) |
| Measured commit | `082e1312f4bb153b85fc3a3c890ee782f894adef` |
| PR head | `6ad12db889a8b62832cacb6887e47760a13f5303` |

The commits after the measured commit share the `cosmos3.gen` backend lookup between the kernel selection
and the load-time warning, reject the `sage` kernel outside the multiview op, add tests, move the user note
to the recipe, and read ragged same-view segment offsets from the device once instead of twice. For uniform
segments (camera-only requests, as in the timed runs) the attention computation is unchanged:
`runs/head-6ad12db-smoke-sage` at the PR head and `runs/measured-082e131-smoke-sage` at the measured commit
produce the same file.

## What each artifact was produced on

| Artifact | vllm-omni code | Image |
| --- | --- | --- |
| `runs/gpu*-base`, `runs/gpu*-base-sage-global`, `runs/eager-base`, `clips/base.mp4`, `clips/base_with_sage_attn_flag.mp4` | base `6435c0443` | built from the base commit, id `36c09afbbd6f…` |
| `runs/gpu*-head-off`, `runs/gpu*-head-sage-gen`, `runs/gpu*-head-sage`, `runs/eager-head-off`, `clips/sage_attn_generation_only.mp4`, `clips/sage_attn.mp4`, `pair_videos/` | measured commit `082e1312f` | built from that commit, id `5ee06a664c30…` |
| `test_logs/` | base `6435c0443`, `e6e81d9f8` and, for `unittest_head_6ad12db_gpu.log`, the PR head; checkout mounted over the `5ee06a664c30…` image | |
| `runs/head-6ad12db-*`, `ragged_profile/after_single_read.json` | PR head `6ad12db88`, checkout mounted over the `5ee06a664c30…` image | |
| `runs/measured-082e131-smoke-sage` | measured commit `082e1312f` | built from that commit, id `5ee06a664c30…` |
| `ragged_profile/before_783dcd7.json` | `783dcd730`, the commit before the single read, mounted over the same image | |
| `runs/func-sp2-sage`, `runs/func-cfg2-sage` | `vllm_omni/` identical to the measured commit, mounted over an image built from `060840446` | id `85396f92db0f…` |
| `runs/func-lidar-sage`, `runs/func-7cam720p-s6-sage` | `060840446` plus the load-time warning (`code.diff` in each run), mounted over the same image | id `85396f92db0f…` |
| `runs/func-*-base` | base `6435c0443` | built from the base commit on the second node, id `3483e6008c66…` |

`060840446` is the first revision of this branch; the measured commit differs from it in the kernel
selection (read from the configured spec), the load-time warning and a refactor of the pass-0 routing.
Every image has SageAttention 2.2 (`eed55afe`) installed on top with `harness/install_sageattention.sh`.

## Setup

- Images built with `docker/Dockerfile.cuda`. The timed and identity runs use the code inside the image, with
  nothing mounted; `env.txt` of each run records the image id and code.
- NVIDIA H200, driver 620.70.10, x86_64. vLLM 0.35.0, torch 2.14.0+cu132, diffusers 0.42.1, CUDA 13.2.
  `env/pip_freeze_base.txt` and `env/pip_freeze_head.txt` list the packages of the two timed images.
- Model `nvidia/Cosmos3-Nano-Transfer-Auto`, revision `29c7f8ca`.
- Server: `vllm serve nvidia/Cosmos3-Nano-Transfer-Auto --omni --model-class-name Cosmos3MultiviewPipeline --no-guardrails --host 0.0.0.0 --port 8000 --init-timeout 1800`,
  plus the flags listed per run (`serve_args` in each `env.txt`).
- Request (`runs/*/request.json`): the model card's quick start on `/v1/videos/sync`, three cameras
  (front-wide, cross-right, cross-left), 201 frames per camera, 832x480, 30 fps, 35 steps, seed 0.
- Timing is the server's `stage_0_gen_ms` from `X-Stage-Durations`; client wall time and
  `X-Peak-Memory-MB` are in `requests.jsonl` as well.

## Files

| Path | Content |
| --- | --- |
| `clips/` | Unmodified server outputs, first measured request on GPU 0 of the four arms named in the table above. 832x480, 30 fps, 603 frames (3 cameras x 201, camera-major), 20.1 s. |
| `pair_videos/` | Per-camera side-by-side clips, `clips/base.mp4` on the left and `clips/sage_attn.mp4` on the right, re-encoded (`harness/pair_videos.sh`). |
| `runs/<run>/` | `requests.jsonl` (wall time, `X-Inference-Time-S`, `X-Peak-Memory-MB`, `X-Stage-Durations`, output SHA-256 per request), `server.log`, `env.txt`, `request.json`, `ffprobe.txt`, `gpu_memory_1s.csv`, `sha256.txt`. The LiDAR, Ulysses and CFG-parallel `func-*` runs also hold their output `measured_0.mp4`. |
| `runs/psnr.json` | Per-camera PSNR on decoded frames for the pairs quoted below. |
| `test_logs/` | Unit-test and pre-commit output; each log starts with the commit and the command. |
| `ragged_profile/` | Script and results for the host reads on the camera + LiDAR same-view path. |
| `harness/` | Client, server wrapper, launcher, queue scripts, PSNR script, SageAttention install, pair-video recipe. |
| `SHA256SUMS` | Checksums of every file. |

Host name, user name and workspace paths in text records are replaced with placeholders.

## Results

### Latency and peak memory (compiled, 1 warm-up + 3 measured, `stage_0_gen` seconds)

Each arm ran once on each of three GPUs of one node, three servers at a time, so each row compares with the
base row of the same GPU.

| GPU | Arm | Warm-up | Measured (s) | Mean | P50 | Max | vs base | Peak memory | Output sha256 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | base | 538.3 | 516.9, 520.2, 519.7 | 519.0 | 519.7 | 520.2 |  | 43,274 MB | `f44b7ae7606f…` |
| 0 | head, nothing selected | 533.5 | 520.3, 517.0, 520.4 | 519.2 | 520.3 | 520.4 | +0.1% | 43,274 MB | `f44b7ae7606f…` |
| 0 | base, `--diffusion-attention-backend SAGE_ATTN` | 538.8 | 520.5, 520.3, 520.6 | 520.5 | 520.5 | 520.6 | +0.3% | 43,274 MB | `deca4add4a3a…` |
| 0 | head, `per_role.cosmos3.gen.backend SAGE_ATTN` | 492.1 | 477.5, 477.0, 477.2 | 477.2 | 477.2 | 477.5 | -8.0% | 43,274 MB | `6ff2a543ac13…` |
| 0 | head, `--diffusion-attention-backend SAGE_ATTN` | 494.3 | 477.3, 476.9, 477.2 | 477.1 | 477.2 | 477.3 | -8.1% | 43,274 MB | `ce05e4d79fd6…` |
| 1 | base | 544.1 | 527.9, 527.8, 527.8 | 527.8 | 527.8 | 527.9 |  | 43,274 MB | `f44b7ae7606f…` |
| 1 | head, nothing selected | 547.9 | 529.5, 530.0, 529.9 | 529.8 | 529.9 | 530.0 | +0.4% | 43,274 MB | `f44b7ae7606f…` |
| 1 | base, `--diffusion-attention-backend SAGE_ATTN` | 548.3 | 528.1, 528.2, 529.4 | 528.6 | 528.2 | 529.4 | +0.1% | 43,274 MB | `deca4add4a3a…` |
| 1 | head, `per_role.cosmos3.gen.backend SAGE_ATTN` | 503.1 | 484.8, 486.1, 486.7 | 485.8 | 486.1 | 486.7 | -8.0% | 43,274 MB | `6ff2a543ac13…` |
| 1 | head, `--diffusion-attention-backend SAGE_ATTN` | 502.8 | 487.0, 484.5, 487.0 | 486.1 | 487.0 | 487.0 | -7.9% | 43,274 MB | `ce05e4d79fd6…` |
| 2 | base | 540.0 | 524.0, 523.7, 523.2 | 523.7 | 523.7 | 524.0 |  | 43,274 MB | `f44b7ae7606f…` |
| 2 | head, nothing selected | 540.2 | 524.6, 524.1, 524.2 | 524.3 | 524.2 | 524.6 | +0.1% | 43,274 MB | `f44b7ae7606f…` |
| 2 | base, `--diffusion-attention-backend SAGE_ATTN` | 542.6 | 524.3, 524.2, 524.2 | 524.2 | 524.2 | 524.3 | +0.1% | 43,274 MB | `deca4add4a3a…` |
| 2 | head, `per_role.cosmos3.gen.backend SAGE_ATTN` | 495.9 | 480.2, 480.2, 480.1 | 480.1 | 480.2 | 480.2 | -8.3% | 43,274 MB | `6ff2a543ac13…` |
| 2 | head, `--diffusion-attention-backend SAGE_ATTN` | 497.4 | 480.3, 480.4, 479.8 | 480.1 | 480.3 | 480.4 | -8.3% | 43,274 MB | `ce05e4d79fd6…` |

Base with the flag has no multiview SageAttention kernel: there the flag only moves the understanding and
multi-control attention to SageAttention. The per-role arm changes only the same-view pass added by the PR.

### Nothing selected: head against base

| Runs | Output |
| --- | --- |
| `gpu{0,1,2}-base`, `gpu{0,1,2}-head-off`, all requests | one identical file, `f44b7ae7606f…` (`clips/base.mp4`) |
| `eager-base`, `eager-head-off` (`--enforce-eager`, 57 frames, 4 steps) | one identical file, `65232f9b5f17…` |

### Output against the default kernel

Each arm produced one identical file on all three GPUs and all requests. PSNR on decoded 8-bit RGB frames,
same request and seed, against `clips/base.mp4` (`runs/psnr.json`). PSNR measures divergence from the
default-kernel sample; the clips are the quality artifact.

| Arm | Clip | PSNR, mean over cameras | Per camera | Minimum frame |
| --- | --- | --- | --- | --- |
| head, generation role only | `clips/sage_attn_generation_only.mp4` | 24.80 dB | 23.76 / 25.22 / 25.41 | 18.52 dB |
| base with the global flag | `clips/base_with_sage_attn_flag.mp4` | 24.99 dB | 25.46 / 23.64 / 25.87 | 17.28 dB |
| head with the global flag | `clips/sage_attn.mp4` | 22.65 dB | 22.51 / 22.29 / 23.15 | 17.00 dB |

### Unit tests and pre-commit (`test_logs/`)

| Log | Result |
| --- | --- |
| `unittest_head_6ad12db_gpu.log` (PR head) and `unittest_head_gpu.log` (`e6e81d9f8`), H200, `sageattention` installed | 325 passed each |
| `unittest_base_gpu.log` | 310 passed |
| `unittest_head_gpu_pipeline_subset.log` | 44 passed |
| `unittest_head_cpu.log`, `unittest_base_cpu.log` (GPUs hidden) | 297 and 283 passed; the same 19 tests fail on both for lack of a CUDA device |
| `precommit_head.log` | repository pre-commit scripts, `ruff check`, `ruff format --check` pass; mypy reports 3 errors on lines of `test_cosmos3_pipeline.py` that the PR does not touch |

### PR head against the measured commit

Same request and node, `--diffusion-attention-backend SAGE_ATTN`, 57 frames, 4 steps, compiled mode.

| Run | Code | Output |
| --- | --- | --- |
| `measured-082e131-smoke-sage` | measured commit, image code | `575e97f33bfe…` |
| `head-6ad12db-smoke-sage` | PR head | `575e97f33bfe…` |

### Ragged same-view segments (camera + LiDAR)

`ragged_profile/profile_ragged_same_view.py` runs the full maskless attention 36 times on three camera
views and one LiDAR view of a different length (segments of 6240, 6240, 6240 and 7168 tokens, BF16), with the
same-view pass on SageAttention.

| Code | Device reads of segment offsets per 36 calls | Wall time of 36 calls |
| --- | --- | --- |
| `783dcd730` | 72 | 0.260 s |
| PR head | 36 | 0.261 s |
| PR head with host offsets supplied to the kernel | 0 | 0.255 s |

`runs/head-6ad12db-lidar-sage` is a LiDAR request served by the PR head (29 frames, 4 steps, 14.2 s,
40,074 MB).

### Functional checks

One request each after a warm-up, on a second H200 node, on the code listed in the table at the top. These
show that the paths generate; the seven-camera pair is not a verified comparison and its timings are not
quoted, because its outputs cannot be included.

| Case | Request | Base | `SAGE_ATTN` |
| --- | --- | --- | --- |
| LiDAR control, 3 cameras (`func-lidar-*`) | 29 frames, 4 steps | 14.7 s, 40,074 MB | 14.4 s, 40,074 MB |
| 2 GPUs, Ulysses degree 2 strict (`func-sp2-*`) | 29 frames, 4 steps | 4.5 s, 36,474 MB per GPU | 4.7 s, 36,474 MB per GPU |
| 2 GPUs, CFG parallel 2 (`func-cfg2-sage`) | 29 frames, 4 steps | not run | 4.3 s, 36,426 MB per GPU |
| 7 cameras, 1280x720 (`func-7cam720p-s6-*`) | 201 frames, 6 steps | generates | generates |

The Ulysses and CFG-parallel `SAGE_ATTN` runs produced the same file. The LiDAR base and `SAGE_ATTN` runs
used different GPUs. The two seven-camera outputs are 232.4 MB and 231.5 MB (1407 frames at 1280x720), above
the 100 MB file limit; their SHA-256 and records are in `runs/func-7cam720p-s6-*`.
