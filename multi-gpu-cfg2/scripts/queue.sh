#!/bin/bash
# #11985 multi-GPU parity (reviewer: owner change). 2x H100, CFG=2, eager; base = PR merge base ea294163 image,
# head = PR head 466ec01 image (not rebased). Instrumented runs mount the same 16-line logging patch on each side.
# usage: queue.sh [first-step]   steps: smoke instr main
A=/workspace
G=<gpu-uuid-0>,<gpu-uuid-1>
export CLIENT=/runs/pr4-clients/client_vision.py NUM_FRAMES=201
BASE_IMG=local/omni-upstream:main-ea294163 HEAD_IMG=local/omni-upstream:pr4-466ec01
BASE_SHA_FULL=ea2941630adf462f69211c8e1f440ef07421057f
PAR="--num-gpus 2 --cfg-parallel-size 2 --enforce-eager"
run() {  # run <name> <img> <code> <warmup> <measured>
  n=$1; img=$2; code=$3; wu=$4; me=$5
  [ -e $A/runs/$n/STATUS ] && { echo "$(date +%T) $n: already done ($(cat $A/runs/$n/STATUS))"; return; }
  [ -e $A/runs/$n ] && { echo "$(date +%T) $n: stale dir exists, stopping"; exit 1; }
  sha=$([ $img = $HEAD_IMG ] && echo 466ec012e5b037dfd2334592a194f774f74da7a3 || echo $BASE_SHA_FULL)
  IMG=$img BASE_SHA=$sha $A/notes/pr4/v5/launch.sh $n $code $G $wu $me $PAR || exit 1
  until [ -e $A/runs/$n/STATUS ] || [ -z "$(docker ps -q -f name=omni-upstr-$n\$)" ]; do python3 -c "import time; time.sleep(10)"; done
  st=$(cat $A/runs/$n/STATUS 2>/dev/null || echo 'container exited without STATUS')
  echo "$(date +%T) $n: $st"; [ "$st" = done ] || exit 1
}
step=${1:-smoke}
if [ $step = smoke ]; then
  STEPS=2 NUM_FRAMES=29 run pr4h-smoke-instr-head-cfg2 $HEAD_IMG pr4h-instr-head-466ec01 0 1
  STEPS=2 NUM_FRAMES=29 run pr4h-smoke-instr-base-cfg2 $BASE_IMG pr4h-instr-base-ea29416 0 1
  step=instr
fi
if [ $step = instr ]; then
  STEPS=2 run pr4h-instr-base-cfg2-s2-eager $BASE_IMG pr4h-instr-base-ea29416 1 1
  STEPS=2 run pr4h-instr-head-cfg2-s2-eager $HEAD_IMG pr4h-instr-head-466ec01 1 1
  step=main
fi
if [ $step = main ]; then
  STEPS=35 run pr4h-base-cfg2-s35-eager $BASE_IMG image 1 2
  STEPS=35 run pr4h-head-cfg2-s35-eager $HEAD_IMG image 1 2
fi
echo "$(date +%T) queue finished"
