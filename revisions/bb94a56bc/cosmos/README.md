# Cosmos3 post-#13188 eager multiprocessing comparison for #11928

Base `b8a226ed9315a3bceda07293efdbaa154bc8a8db` and head `bb94a56bcddd7925e21aa283fa9d624901c64220` both include #13188. Their respective Python source hashes and container image ID match the MAGI-2 control. The runs used different nodes of the same GPU type. This measures the effect of #11928 with #13188 present, without isolating the effect of #13188 itself.

| API process | Base | Head |
|---|---:|---:|
| Ready (MiB) | 1599.93 | 1599.22 |
| Idle (MiB) | 24066.53 | 1781.66 |
| Idle above ready (MiB) | 22466.59 | 182.44 |
| Peak (MiB) | 39927.82 | 25063.36 |
| Measured request (s) | 435.010 | 437.913 |

One fresh server per revision, same H100 80 GB, eager MP, same input, one warm-up and one measured request, then 60 seconds idle. The API PID's VmRSS was sampled every 100 ms. Ready and idle are medians over the last 5 seconds before warm-up and seconds 50–59 after the measured response. Peak covers the request window through second 59. Deltas use unrounded data. The legacy one-second timeline in verification.txt divides KiB by 1,000,000 and uses point samples, so its values differ from the table. Allocation retries near the H100 limit occurred on both sides. All requests returned HTTP 200. One pair does not establish latency equivalence.

Idle above ready fell by 22,284.15 MiB (21.76 GiB, 99.2%). The MAGI-2 control fell by 45.25 MiB on unrounded data. Cosmos3 delivered 1,407 RGB 1280×720 float32 frames (14.49 GiB), versus 125 RGB 448×256 uint8 frames (41.02 MiB) plus audio for MAGI-2. These are decoded payload sizes. RSS also includes other process memory. The measurements do not establish exact copy counts.

All four AI-generated MP4s match the earlier eager output, SHA-256 db8c6f39c75353207564e86948c685ec4390d45e2116167b1d174759ac7b8466. FFprobe counted 1,407 H.264 frames per clip at 30 fps. The archive includes one copy of the identical video and the raw logs for all requests. To verify from an extracted archive, run the following in its root.

```bash
cat video.part-* > runs/eager-head/measured_0.mp4
sha256sum -c manifest.sha256
for dir in runs/eager-{base,head}; do
  for kind in warmup measured; do
    test -e "$dir/${kind}_0.mp4" || cp runs/eager-head/measured_0.mp4 "$dir/${kind}_0.mp4"
  done
done
python3 scripts/check_results.py runs/eager-{base,head}
python3 scripts/matched_rss.py runs/eager-{base,head}
python3 scripts/matched_rss.py magi/{base,head}
```

For a new run, use two clean absolute checkout paths BASE and HEAD at the commits above and HF_HOME containing nvidia/Cosmos3-Nano-Transfer-Auto snapshot c97cc14de8d87ba1e8aa72e6221165a894ef5fac with daytime_scene assets. From a fresh directory containing scripts/ and no runs/ directory, run sequentially on one idle H100 with Docker and the NVIDIA runtime.

```bash
export IMG=vllm/vllm-omni@sha256:030ec3d57a50603bc146bc961febdf93a8e53c92b3dbc052f16bc12fbf4b10a9
export HF_HOME
docker pull "$IMG"
bash scripts/expandable.sh eager-base "$BASE" 0 --distributed-executor-backend mp --enforce-eager
bash scripts/expandable.sh eager-head "$HEAD" 0 --distributed-executor-backend mp --enforce-eager
```

The MAGI-2 samples are from the separate 272p four-step layerwise-offloaded control. Both MAGI-2 servers logged a Python shutdown error after their idle windows. Neither Cosmos3 server logged that error.
