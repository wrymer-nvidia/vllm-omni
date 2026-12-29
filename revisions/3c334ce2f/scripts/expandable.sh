#!/bin/bash
# Run one side of the comparison in a container and write the records to ./runs/<name>.
# usage: repro.sh <name> <path-to-vllm-omni-checkout> <gpu-uuid-or-index> [extra vllm serve args...]
# The checkout's vllm_omni/ is mounted read-only over the package installed in the image.
# env: IMG (image built from docker/Dockerfile.cuda), HF_HOME (cache holding nvidia/Cosmos3-Nano-Transfer-Auto),
#      WARMUP MEASURED IDLE_AFTER CAMERA_SET NUM_FRAMES SIZE RESOLUTION STEPS SEED (defaults below).
set -eu
name=$1; tree=$2; gpu=$3; shift 3
here=$(cd "$(dirname "$0")" && pwd)
pkg=/usr/local/lib/python3.12/dist-packages/vllm_omni
mkdir -p runs
[ -e runs/$name ] && { echo "runs/$name exists" >&2; exit 1; }
docker run --network none -e PYTORCH_ALLOC_CONF=expandable_segments:True --rm --name ${NAME_PREFIX:-omni-evidence}-$name --gpus "\"device=$gpu\"" --ipc=host --user $(id -u):$(id -g) \
  -e HOME=/tmp/h -e HF_HOME=/hf -e HF_HUB_OFFLINE=1 \
  -e WARMUP=${WARMUP:-1} -e MEASURED=${MEASURED:-1} -e IDLE_AFTER=${IDLE_AFTER:-60} -e SEED=${SEED:-0} \
  -e CAMERA_SET=${CAMERA_SET:-7} -e NUM_FRAMES=${NUM_FRAMES:-201} -e SIZE=${SIZE:-1280x720} \
  -e RESOLUTION=${RESOLUTION:-720} -e STEPS=${STEPS:-2} -e CLIENT=/s/client_bench.py \
  -e CODE_DESC="$(git -C "$tree" rev-parse HEAD) $(git -C "$tree" status --porcelain -- vllm_omni | wc -l) uncommitted" -e IMAGE_ID="$(docker image inspect --format '{{.Id}}' "$IMG")" \
  -e VLLM_OMNI_VIDEO_SYNC_TIMEOUT=1800 -e VLLM_OMNI_DLO_DP_WAVE_TIMEOUT=1800 -e CLIENT_TIMEOUT=1860 \
  -v "$tree/vllm_omni:$pkg:ro" -v "$HF_HOME:/hf:ro" -v "$here:/s:ro" -v "$PWD/runs:/runs" \
  -w /tmp --entrypoint bash "$IMG" -c "mkdir -p /tmp/h; bash /s/run_bench.sh /runs/$name $*"
