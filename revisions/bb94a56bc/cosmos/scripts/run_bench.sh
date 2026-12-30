#!/bin/bash
# Inside the container: record the environment, serve as in the model card, run the client.
# usage: run_bench.sh <outdir> [extra vllm serve args...]
# env: IDLE_AFTER (seconds to keep the server idle after the last request, default 0)
set -u
out=$1; shift
mkdir -p $out; cd /tmp
echo "serve_args: $*" > $out/env.txt
{ echo "code: ${CODE_DESC:-image}"; echo "base_sha: ${BASE_SHA:-}"; echo "image: ${IMAGE_ID:-}"
  env | grep -E '^(PYTORCH_ALLOC_CONF|VLLM_OMNI_|NUM_FRAMES|CAMERA_SET|STEPS|SEED|WARMUP|MEASURED|LIDAR_CONTROL|IDLE_AFTER)' | sort
  nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader
  python3 - <<'PY'
import importlib.util, hashlib, os, torch, vllm, diffusers
d = os.path.dirname(importlib.util.find_spec("vllm_omni").origin)
h = hashlib.sha256()
for root, dirs, names in sorted(os.walk(d)):
    dirs.sort()
    for n in sorted(names):
        if n.endswith(".py"):
            p = os.path.join(root, n)
            h.update(os.path.relpath(p, d).encode()); h.update(open(p, "rb").read())
print("vllm_omni_dir:", d); print("vllm_omni_py_tree_sha256:", h.hexdigest())
print("vllm:", vllm.__version__, "torch:", torch.__version__, "diffusers:", diffusers.__version__, "cuda:", torch.version.cuda)
PY
} >> $out/env.txt 2>&1
nvidia-smi --query-gpu=timestamp,memory.used,utilization.gpu --format=csv -l 1 > $out/gpu_memory_1s.csv 2>/dev/null &
smi=$!
# Host-side memory of every process in the container and /dev/shm use, once a second.
(
  echo "unix,rss_total_kb,rss_max_proc_kb,shm_file_kb,shm_segments,mapped_deleted_shm_kb"
  while :; do
    rss=$(ps -eo rss= | awk '{s+=$1; if ($1>m) m=$1} END {print s","m}')
    shm=$(du -sk /dev/shm 2>/dev/null | cut -f1)
    seg=$(ls /dev/shm 2>/dev/null | wc -l)
    del=$(cat /proc/[0-9]*/smaps 2>/dev/null | awk '/\/dev\/shm\/.*\(deleted\)/ {f=1; next} /^[0-9a-f]+-[0-9a-f]+ / {f=0} f && /^Rss:/ {s+=$2} END {print s+0}')
    echo "$(date +%s),$rss,$shm,$seg,$del"
    sleep 1
  done
) > $out/host_memory_1s.csv 2>/dev/null &
mem=$!
( while :; do echo "t $(date +%s)"; ps -eo pid,rss,args --sort=-rss | awk 'NR>1 && $2>500000 {print $1, $2, $3, $4, $5}'; sleep 1; done ) > $out/proc_rss_1s.txt 2>/dev/null &
prs=$!
vllm serve nvidia/Cosmos3-Nano-Transfer-Auto --omni --model-class-name Cosmos3MultiviewPipeline \
  --no-guardrails --host 0.0.0.0 --port 8000 --init-timeout 1800 "$@" > $out/server.log 2>&1 &
pid=$!
python3 /s/monitor.py "$out" "$pid" &
for i in $(seq 1 360); do
  curl -sf -o /dev/null http://localhost:8000/health && break
  kill -0 $pid 2>/dev/null || { echo "server died" > $out/STATUS; kill $smi $mem $prs; exit 1; }
  sleep 5
done
curl -sf -o /dev/null http://localhost:8000/health || exit 2
sleep 10
python3 ${CLIENT:-/h/client_bench.py} $out > $out/client.log 2>&1 || { echo "request failed" > $out/STATUS; kill $pid $smi $mem; exit 1; }
echo "$(date +%s) client finished" >> $out/events.txt
sleep ${IDLE_AFTER:-0}
echo "$(date +%s) idle finished" >> $out/events.txt
kill $pid; wait $pid 2>/dev/null; kill $smi $mem $prs
for f in $out/*.mp4; do echo "$(basename $f) $(ffprobe -v error -count_frames -select_streams v:0 -show_entries stream=codec_name,width,height,r_frame_rate,nb_read_frames,duration -of csv=p=0 $f)"; done > $out/ffprobe.txt
sha256sum $out/*.mp4 > $out/sha256.txt
echo done > $out/STATUS
