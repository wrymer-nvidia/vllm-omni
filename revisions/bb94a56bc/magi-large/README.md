# MAGI-2 Preview • vllm-omni #11928

After #13188, the PR reduced idle API resident memory above startup by 168.72 MiB at 896×512 and 3,016.14 MiB at upscaled 4K. Both measurements are consistent with releasing roughly one decoded video and audio payload. The 4K test uses the MAGI pipeline's output resize from 896×512 to stress output delivery. It makes no claim about native 4K generation.

| Output | Revision | Ready MiB | Idle MiB | Idle minus ready MiB | Sampled peak MiB |
|---|---|---:|---:|---:|---:|
| 896×512 | b8a226ed9 |1572.40|1848.95|276.55|1870.51|
| 896×512 | bb94a56bc |1574.39|1682.23|107.84|1902.65|
| 3840×2160 | b8a226ed9 |1566.71|5093.06|3526.36|10474.27|
| 3840×2160 | bb94a56bc |1565.89|2076.11|510.22|7811.25|

One fresh server per revision per profile, running base and head concurrently on separate H100s with CPU and layerwise offload. Each received a warmup followed by an identical measured request, then 60 seconds idle. Four inference steps, seed 42, 125 RGB uint8 frames at 12.5 fps with 44.1 kHz stereo audio. Raw video alone is 164.06 MiB or 2966.31 MiB respectively. All eight responses returned HTTP 200. Within each profile the four H.264/AAC MP4s matched byte for byte.

The monitor samples API process RSS every 100 ms. Ready is the median over five seconds before warmup. Idle is the median from 50 to 59 seconds after the second response. Peak covers warmup through that window. Differences use unrounded values. Worker memory and GPU VRAM are excluded. Single trials support an idle retention comparison only. Peak and latency can vary.

Both 4K servers exited cleanly. Both 896×512 servers exited 134 during teardown after sampling, with Python reporting a buffered stdout lock failure. See server.log in each run.

See [reproduction instructions](reproduce.md) for setup and offline verification. Each profile contains base and head logs, request records, RSS samples, videos and ffprobe results.

## Client end-to-end latency

| Output | Request | Base (s) | PR (s) | Change |
|---|---|---:|---:|---:|
| 896×512 | Warmup | 61.825 | 61.836 | +0.02% |
| 896×512 | Measured | 58.055 | 58.446 | +0.67% |
| Upscaled 3840×2160 | Warmup | 74.012 | 74.156 | +0.19% |
| Upscaled 3840×2160 | Measured | 71.067 | 70.934 | −0.19% |

Each requests.jsonl records client_wall_s. Change is 100 × (PR / base − 1). The measured request took 391 ms longer at 896×512 and 133 ms less at 4K. With one measured request per revision and profile, these results cannot establish latency equivalence or rule out a regression.
