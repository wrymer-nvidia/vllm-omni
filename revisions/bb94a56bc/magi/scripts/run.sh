#!/bin/bash
set -eu
side=$1
case $side in
base) rev=b8a226ed9315a3bceda07293efdbaa154bc8a8db;;
head) rev=bb94a56bcddd7925e21aa283fa9d624901c64220;;
*) exit 2;;
esac
gpu=$(nvidia-smi --query-gpu=uuid --format=csv,noheader | head -1)
img=$(cat image.id)
dest=$PWD/${2:-run}
mkdir -p "$dest"
test ! -e "$dest/$side"
test -f "$MODEL/preview/model.safetensors.index.json"
docker run --rm --network none --shm-size 8g --memory 640g --memory-swap 640g --ulimit memlock=-1 \
  --cpuset-cpus "$(awk '/Cpus_allowed_list/ {print $2}' /proc/self/status)" \
  --user "$(id -u):$(id -g)" --gpus "device=$gpu" --name "magi-11928-$side-$$" \
  -v "$MODEL:/model:ro" -v "$PWD/scripts:/s:ro" -v "$dest:/runs" \
  -v "$PWD/${rev:0:9}/vllm_omni:/src/vllm_omni:ro" \
  -e PYTHONPATH=/src -e HOME=/tmp -e HF_HUB_OFFLINE=1 -e MAGI2_DETERMINISTIC=1 -e OMP_NUM_THREADS=8 \
  -e IDLE_AFTER=60 -e CLIENT=/s/client.py -e CODE_DESC="$rev git archive" -e IMAGE_ID="$img" \
  -e VLLM_OMNI_VIDEO_SYNC_TIMEOUT=1800 -e VLLM_OMNI_DLO_DP_WAVE_TIMEOUT=1800 \
  -w /tmp --entrypoint bash "$img" /s/bench.sh /runs/$side --distributed-executor-backend mp --enforce-eager --enable-cpu-offload --enable-layerwise-offload
cat "$dest/$side/STATUS"
