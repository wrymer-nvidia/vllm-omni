#!/bin/bash
# Validation of the committed #4 head 466ec01 against upstream main ea294163, one GPU, one server at a time.
# usage: queue.sh <gpu-uuid>
# Head runs use the image built from the head (code "image"); base and instrumented runs mount a tree over it.
A=/workspace
export IMG=local/omni-upstream:pr4-466ec01 BASE_SHA=466ec012e5b037dfd2334592a194f774f74da7a3
export CLIENT=/runs/pr4-clients/client_vision.py NUM_FRAMES=201
G=$1
run() {
  n=$1; code=$2; wu=$3; me=$4; shift 4
  $A/notes/pr4/v3/launch.sh $n $code $G $wu $me "$@" || exit 1
  until [ -e $A/runs/$n/STATUS ] || [ -z "$(docker ps -q -f name=omni-upstr-$n\$)" ]; do python3 -c "import time; time.sleep(10)"; done
  echo "$(date +%T) $n: $(cat $A/runs/$n/STATUS 2>/dev/null || echo 'container exited without STATUS')"
}
BASE=main-ea294163; INSTR=pr4-instr-466ec01
STEPS=4 NUM_FRAMES=29 run pr4f-smoke-head image 0 1
STEPS=35 run pr4f-base-card-s35-eager $BASE 1 2 --enforce-eager
STEPS=35 run pr4f-head-card-s35-eager image 1 2 --enforce-eager
STEPS=35 run pr4f-base-card-s35 $BASE 1 3
STEPS=35 run pr4f-head-card-s35 image 1 3
VLLM_OMNI_PR4_FULL=1 STEPS=2 run pr4f-instr-full-card-s2 $INSTR 1 3
STEPS=2 run pr4f-instr-head-card-s2 $INSTR 1 3
VLLM_OMNI_PR4_COMPARE=1 STEPS=2 run pr4f-instr-compare-card-s2 $INSTR 1 1 --enforce-eager
COND_INDEXES=2 STEPS=8 run pr4f-base-cond2-s8-eager $BASE 1 1 --enforce-eager
COND_INDEXES=2 STEPS=8 run pr4f-head-cond2-s8-eager image 1 1 --enforce-eager
VISION_MODE=image STEPS=8 run pr4f-base-image-s8-eager $BASE 1 1 --enforce-eager
VISION_MODE=image STEPS=8 run pr4f-head-image-s8-eager image 1 1 --enforce-eager
