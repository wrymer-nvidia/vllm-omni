# MAGI-2 Preview two-request control for vLLM-Omni #11928

[Base b8a226ed9](https://github.com/vllm-project/vllm-omni/commit/b8a226ed9315a3bceda07293efdbaa154bc8a8db) and [head bb94a56bc](https://github.com/wrymer-nvidia/vllm-omni/commit/bb94a56bcddd7925e21aa283fa9d624901c64220) ran sequentially on the same H100 80 GB on a four-H100 node. Each fresh server used one GPU, eager multiprocessing, layerwise CPU offload, deterministic mode and the same Docker image. One warm-up, one measured request, then 60 seconds idle. Each AI-generated video uses the same fox prompt, 448×256, 125 frames, 12.5 fps, four steps and seed 42.

| Revision | Ready MiB | Idle MiB | Peak MiB | Idle above ready MiB | Warm-up s | Measured s |
|---|---:|---:|---:|---:|---:|---:|
| Base | 1577.18 | 1675.53 | 1675.68 | 98.34 | 23.291 | 20.058 |
| Head | 1556.93 | 1610.03 | 1651.06 | 53.10 | 23.338 | 20.038 |

The API process retained **45.25 MiB less above ready** on head. Absolute idle RSS fell by 65.50 MiB, including the difference in starting levels. RSS is read from the API PID's /proc status every 100 ms and excludes the worker. Ready is the median over five seconds immediately before warm-up. Idle is the median from 50 to 59 seconds after the measured response. Peak spans both requests through that idle window. Calculations use unrounded samples. This is one paired control with a small output. It does not establish throughput or a general memory reduction across workloads.

All four requests returned HTTP 200. All four MP4s match SHA-256 `ab94baf7d5ef59d7d38ba76766144ca2d8422499f1ad5bea85761019063ce7da`. FFprobe decoded 125 H.264 frames and stereo 44.1 kHz AAC for each 10-second clip. [Measured output](run/head/measured_0.mp4) · [Base log](run/base/server.log) · [Head log](run/head/server.log).

**Shutdown caveat.** After each idle window, the harness sent SIGTERM. Both logs show a fatal Python buffered stdout lock error during interpreter shutdown and a resource tracker warning about one shared memory object. STATUS=done indicates the client, idle sampling and media checks finished. Neither server shut down cleanly. Both runs used PyTorch fallbacks for causal_conv1d and flash-linear-attention.

## Verify without downloading weights

Run from this directory with Python 3.11 or later. The verification reads saved FFprobe records. To independently decode, run ffprobe on each MP4.

```bash
sha256sum -c manifest.sha256
python3 scripts/verify.py run
for f in run/*/*.mp4; do
  ffprobe -v error -count_frames -show_entries stream=codec_name,width,height,avg_frame_rate,nb_read_frames,sample_rate,channels,duration "$f"
done
```

## Repeat the GPU run

Use a checkout containing both commits. Set REPO to the checkout path and MODEL to an absolute path containing the five Preview directories from [sand-ai/MAGI-2-preview](https://huggingface.co/sand-ai/MAGI-2-preview/tree/2dea51b64db47ee5b4402d36fd90829a0c58913b). The 83-file manifest and retrieval log are included. Only if needed, running fetch.py with Python 3.11+ in a fresh directory containing magi.json downloads about 274 GiB to model/. The refiner is excluded. Set aside at least 640 GiB of host RAM for this harness. The container uses the first visible GPU and no external network.

```bash
export MODEL
docker pull vllm/vllm-omni@sha256:030ec3d57a50603bc146bc961febdf93a8e53c92b3dbc052f16bc12fbf4b10a9
for rev in b8a226ed9 bb94a56bc; do
  mkdir -p "$rev"
  git -C "$REPO" archive "$rev" vllm_omni | tar -xf - -C "$rev"
done
bash scripts/run.sh base repeat
bash scripts/run.sh head repeat
python3 scripts/verify.py repeat
```
