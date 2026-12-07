#!/bin/bash
# Second measurement pass (base 5dd51173a, head read from the worktree at launch).
# usage: launch3.sh <name> <main|head|instr> <gpu-uuid[,uuid]> <warmup> <measured> <seed> [serve args...]
# env: NUM_FRAMES, CAMERA_SET, CLIENT, LIDAR_CONTROL, SYNC_TIMEOUT
A=<workspace>
IMG=local/omni-upstream:main-5dd51173a
P=/usr/local/lib/python3.12/dist-packages/vllm_omni
BASE=5dd51173a66893a415bfe8c22c389967420f8fd8
HEAD=$(git -C $A/vllm-omni rev-parse HEAD)
if [ -n "$(git -C $A/vllm-omni status --short -- vllm_omni)" ]; then
  echo "refusing to launch: uncommitted changes under vllm_omni/" >&2
  exit 1
fi
n=$1; code=$2; g=$3; wu=$4; me=$5; seed=$6; shift 6
m=""; sha="$BASE (image code)"
if [ "$code" != main ]; then m="-v $A/vllm-omni/vllm_omni:$P:ro"; sha=$HEAD; fi
if [ "$code" = instr ]; then
  m="$m -v $A/perf-ab/overlay2/hook.py:$P/diffusion/cache/seacache/hook.py:ro"
  sha="$HEAD+logging-overlay"
fi
docker run -d --rm --name <user>-omni-seacache-pb-$n --gpus "\"device=$g\"" --ipc=host --user $(id -u):$(id -g) \
  -e HOME=/tmp/h -e HF_HOME=/hf -e HF_HUB_OFFLINE=1 -e WARMUP=$wu -e MEASURED=$me -e SEED=$seed \
  -e CLIENT=${CLIENT:-/pa/client_bench.py} -e LIDAR_CONTROL=${LIDAR_CONTROL:-} \
  -e NUM_FRAMES=${NUM_FRAMES:-201} -e CAMERA_SET=${CAMERA_SET:-3} \
  -e HEAD_SHA="$sha" -e BASE_SHA=$BASE -e IMAGE_ID=$(docker images --no-trunc --format '{{.ID}}' $IMG) \
  -e VLLM_OMNI_VIDEO_SYNC_TIMEOUT=${SYNC_TIMEOUT:-1800} -e VLLM_OMNI_DLO_DP_WAVE_TIMEOUT=${SYNC_TIMEOUT:-1800} \
  -e CLIENT_TIMEOUT=$(( ${SYNC_TIMEOUT:-1800} + 60 )) \
  $m -v $A/hf-home:/hf -v $A/perf-ab:/pa -w /tmp --entrypoint bash $IMG \
  -c "mkdir -p /tmp/h; /pa/run_bench2.sh /pa/runs2/$n $*" >/dev/null
