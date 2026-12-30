#!/bin/bash
set -eu
side=$1
case $side in
base) rev=b8a226ed9315a3bceda07293efdbaa154bc8a8db;;
head) rev=bb94a56bcddd7925e21aa283fa9d624901c64220;;
*) exit 2;;
esac
if [[ "$side" == base ]]; then index=0; cpus=0-27,112-139; else index=1; cpus=28-55,140-167; fi
gpu=$(nvidia-smi --query-gpu=uuid --format=csv,noheader | sed -n "$((index+1))p")
test -n "$gpu"
case "$2" in 540p|4k) ;; *) exit 2;; esac
img=$(cat image.id)
dest=$PWD/${2:-run}
mkdir -p "$dest"
test ! -e "$dest/$side"
test -f "$MODEL/preview/model.safetensors.index.json"
docker run --rm --network none --shm-size 16g --memory 478g --memory-swap 478g --ulimit memlock=-1 \
  --cpuset-cpus "$cpus" \
  --user "$(id -u):$(id -g)" --gpus "device=$gpu" --name "magi-11928-$side-$$" \
  -v "$MODEL:/model:ro" -v "$PWD/scripts:/s:ro" -v "$dest:/runs" \
  -v "$PWD/${rev:0:9}/vllm_omni:/src/vllm_omni:ro" \
  -e PROFILE="$2" -e PYTHONPATH=/src -e HOME=/tmp -e HF_HUB_OFFLINE=1 -e MAGI2_DETERMINISTIC=1 -e OMP_NUM_THREADS=8 \
  -e IDLE_AFTER=60 -e CLIENT=/s/client.py -e CODE_DESC="$rev git archive" -e IMAGE_ID="$img" \
  -e VLLM_OMNI_VIDEO_SYNC_TIMEOUT=1800 -e VLLM_OMNI_DLO_DP_WAVE_TIMEOUT=1800 \
  -w /tmp --entrypoint bash "$img" /s/bench.sh /runs/$side --distributed-executor-backend mp --enforce-eager --enable-cpu-offload --enable-layerwise-offload
cat "$dest/$side/STATUS"
