#!/bin/bash
# Start one benchmark container on the upstream base image.
# usage: launch.sh <name> <image|tree-name> <gpu-uuid[,uuid]> <warmup> <measured> [serve args...]
# <tree-name> is a directory under trees/; its vllm_omni/ is mounted read-only over the installed package.
# The container runs private copies of the harness scripts, so editing them does not disturb running jobs.
# env passed through: SIZE RESOLUTION NUM_FRAMES CAMERA_SET STEPS SEED LIDAR_CONTROL IDLE_AFTER SYNC_TIMEOUT, and any VLLM_OMNI_* variable.
W=/workspace
S=/workspace-models
IMG=${IMG:-local/omni-upstream:main-5dd51173a}
P=/usr/local/lib/python3.12/dist-packages/vllm_omni
BASE=${BASE_SHA:-5dd51173a66893a415bfe8c22c389967420f8fd8}
n=$1; code=$2; g=$3; wu=$4; me=$5; shift 5
if [ -e $W/runs/$n ]; then echo "refusing: runs/$n exists" >&2; exit 1; fi
m=""; desc="$BASE (image code)"
if [ "$code" != image ]; then
  [ -d $W/trees/$code/vllm_omni ] || { echo "no tree $code" >&2; exit 1; }
  m="-v $W/trees/$code/vllm_omni:$P:ro"
  desc="tree $code: $(git -C $W/trees/$code rev-parse HEAD) + $(git -C $W/trees/$code diff HEAD --stat -- vllm_omni | tail -1)"
  mkdir -p $W/runs/$n
  git -C $W/trees/$code diff HEAD -- vllm_omni > $W/runs/$n/code.diff
fi
passthrough="-e VISION_MODE=${VISION_MODE:-video} -e COND_INDEXES=${COND_INDEXES:-}"
for v in $(env | grep -E '^VLLM_OMNI_' | cut -d= -f1); do passthrough="$passthrough -e $v"; done
docker run -d --rm --name omni-upstr-$n --gpus "\"device=$g\"" --ipc=host --user $(id -u):$(id -g) \
  -e HOME=/tmp/h -e HF_HOME=/hf -e HF_HUB_OFFLINE=1 -e WARMUP=$wu -e MEASURED=$me -e SEED=${SEED:-0} \
  -e CLIENT=$(echo ${CLIENT:-/h/client_bench.py} | sed "s#^/h/#/tmp/hc/#") -e LIDAR_CONTROL=${LIDAR_CONTROL:-} -e STEPS=${STEPS:-35} \
  -e SIZE=${SIZE:-832x480} -e RESOLUTION=${RESOLUTION:-480} -e NUM_FRAMES=${NUM_FRAMES:-201} -e CAMERA_SET=${CAMERA_SET:-3} -e IDLE_AFTER=${IDLE_AFTER:-0} \
  -e CODE_DESC="$desc" -e BASE_SHA=$BASE -e IMAGE_ID=$(docker images --no-trunc --format '{{.ID}}' $IMG) \
  -e VLLM_OMNI_VIDEO_SYNC_TIMEOUT=${SYNC_TIMEOUT:-1800} -e VLLM_OMNI_DLO_DP_WAVE_TIMEOUT=${SYNC_TIMEOUT:-1800} \
  -e CLIENT_TIMEOUT=$(( ${SYNC_TIMEOUT:-1800} + 60 )) $passthrough \
  $m -v $S/hf-home:/hf:ro -v $W/harness:/h:ro -v $W/runs:/runs -v $S/perf-ab/lidar:/lidar:ro -w /tmp --entrypoint bash $IMG \
  -c "mkdir -p /tmp/h /tmp/hc; cp /h/*.sh /h/*.py /tmp/hc/; bash /tmp/hc/run_bench.sh /runs/$n $*" >/dev/null && echo "started omni-upstr-$n on $g"
