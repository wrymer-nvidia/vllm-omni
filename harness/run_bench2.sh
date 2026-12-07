#!/bin/bash
# Inside the container: record the environment, serve as in the model card, run client_bench.py.
# usage: run_bench.sh <outdir> [extra vllm serve args...]
set -u
out=$1; shift
mkdir -p $out; cd /tmp
echo "serve_args: $*" > $out/env.txt
{ echo "head_sha: ${HEAD_SHA:-image}"; echo "base_sha: ${BASE_SHA:-}"; echo "image: ${IMAGE_ID:-}"; nvidia-smi --query-gpu=name,uuid,driver_version,memory.total --format=csv,noheader;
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
pip freeze > $out/pip_freeze.txt 2>/dev/null
nvidia-smi --query-gpu=timestamp,memory.used,utilization.gpu --format=csv -l 1 > $out/gpu_memory_1s.csv 2>/dev/null &
smi=$!
vllm serve nvidia/Cosmos3-Nano-Transfer-Auto --omni --model-class-name Cosmos3MultiviewPipeline \
  --no-guardrails --host 0.0.0.0 --port 8000 --init-timeout 1800 "$@" > $out/server.log 2>&1 &
pid=$!
for i in $(seq 1 360); do
  curl -sf -o /dev/null http://localhost:8000/health && break
  kill -0 $pid 2>/dev/null || { echo "server died" > $out/STATUS; kill $smi; exit 1; }
  sleep 5
done
python3 ${CLIENT:-/pa/client_bench.py} $out > $out/client.log 2>&1 || { echo "request failed" > $out/STATUS; kill $pid $smi; exit 1; }
kill $pid; wait $pid 2>/dev/null; kill $smi
for f in $out/*.mp4; do echo "$(basename $f) $(ffprobe -v error -count_frames -select_streams v:0 -show_entries stream=codec_name,width,height,r_frame_rate,nb_read_frames,duration -of csv=p=0 $f)"; done > $out/ffprobe.txt
sha256sum $out/*.mp4 > $out/sha256.txt
echo done > $out/STATUS
