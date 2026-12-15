#!/bin/bash
# HOST (4x H200): PR evidence at the exact head, restart of the interrupted run on HOST.
# Images from docker/Dockerfile.cuda at base 6435c0443 and head 082e1312f, each + SageAttention 2.2 eed55afe; no code
# mounts. Model card request (3 cam 832x480, 201 frames, 35 steps, seed 0), compiled mode, 1 warm-up + 3 measured.
# base, head with nothing selected, head with --diffusion-attention-backend SAGE_ATTN: each once on GPUs 0, 1, 2.
W=/WORKSPACE; HN=$(hostname)
G=(GPU-8a4966c1-bdb3-bade-9f8b-a7eecfdec75d GPU-032c2ffc-d5bb-edd7-a930-d02a5cbb7e01 GPU-a185dd18-b58d-7023-eae3-fa26a64a0ad9)
B=USER/omni-upstream:main-6435c04-sage; H=USER/omni-upstream:pr7-082e131-sage
SAGE_CMD='git clone -q https://github.com/thu-ml/SageAttention.git /opt/SageAttention && cd /opt/SageAttention && git checkout -q eed55afe8c3213a2e32a7d6aec150fd79d6e49f5 && sed -i "s/-std=c++17/-std=c++20/g" setup.py &&
PYTHON_SITE=$(python3 -c "import sysconfig; print(sysconfig.get_paths()[\"purelib\"])") &&
export CPATH="${PYTHON_SITE}/nvidia/cu13/include:${PYTHON_SITE}/nvidia/cusparselt/include" EXT_PARALLEL=4 NVCC_APPEND_FLAGS="--threads 8" MAX_JOBS=32 TORCH_CUDA_ARCH_LIST=9.0 &&
pip install . --no-build-isolation -v 2>&1 | grep -vE "ptxas|stack frame" && cd / && python3 -c "import sageattention, vllm_omni; print(sageattention.__file__, vllm_omni.__version__)"'
build() { tree=$1; tag=$2; cd $W/trees/$tree; L=$W/logs/image-build-$HN-pr7-$tag-20261215.log
  docker build -f docker/Dockerfile.cuda -t USER/omni-upstream:$tag . > $L 2>&1; echo "exit $?" >> $L; tail -1 $L
  L2=$W/notes/pr7/logs/sage-image-build-$HN-$tag.log
  docker run --name USER-omni-upstr-pr7-sagebuild-$tag --user root --entrypoint bash USER/omni-upstream:$tag -c "$SAGE_CMD" > $L2 2>&1; rc=$?; echo "run exit $rc" >> $L2; tail -2 $L2 | cut -c1-160
  [ $rc = 0 ] || exit 1
  docker commit USER-omni-upstr-pr7-sagebuild-$tag USER/omni-upstream:$tag-sage >/dev/null && docker rm USER-omni-upstr-pr7-sagebuild-$tag >/dev/null; }
cd $W/trees/pr7-rebased && [ "$(git rev-parse --short=7 HEAD)" = 082e131 ] && [ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "head tree is not clean 082e131"; exit 1; }
cd $W/trees/main-6435c04 && [ "$(git rev-parse --short=7 HEAD)" = 6435c04 ] && [ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "base tree is not clean 6435c04"; exit 1; }
build pr7-rebased pr7-082e131; build main-6435c04 main-6435c04
docker images --no-trunc --format '{{.Repository}}:{{.Tag}} {{.ID}}' | grep -E '082e131|6435c04'
cd $W
go() { arm=$1; tag=$2; g=$3; shift 3; case $arm in
  base) IMG=$B BASE_SHA=6435c04 bash harness/launch.sh $tag-base image $g "$@";;
  head-off)  IMG=$H BASE_SHA=082e131 bash harness/launch.sh $tag-head-off image $g "$@";;
  head-sage) IMG=$H BASE_SHA=082e131 bash harness/launch.sh $tag-head-sage image $g "$@" --diffusion-attention-backend SAGE_ATTN;;
esac; }
w() { for n in "$@"; do while [ ! -e runs/$n/STATUS ]; do sleep 20; done; echo "$(date +%T) $n: $(cat runs/$n/STATUS) $(cut -c1-16 runs/$n/sha256.txt 2>/dev/null | sort -u | tr '\n' ' ')"; done; sleep 20; }
NUM_FRAMES=57 STEPS=4 go base eager ${G[0]} 1 1 --enforce-eager; NUM_FRAMES=57 STEPS=4 go head-off eager ${G[1]} 1 1 --enforce-eager
w eager-base eager-head-off
round() { names=(); for i in 0 1 2; do a=${@:$((i+1)):1}; go $a mc-gpu$i ${G[$i]} 1 3; names+=(gpu$i-$a); done; w "${names[@]}"; }
round base head-off head-sage
round head-sage base head-off
round head-off head-sage base
