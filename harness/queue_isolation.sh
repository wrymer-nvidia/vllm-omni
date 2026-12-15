#!/bin/bash
# Same node, GPUs and images as queue_exact_head.sh. Isolates the same-view kernel from the
# understanding attention: head with per-role cosmos3.gen SAGE_ATTN, then base with the global SAGE_ATTN flag
# (base has no multiview Sage kernel, so only cosmos3.und / multi-control change). 1 warm-up + 3 measured.
W=/WORKSPACE; cd $W
G=(GPU-8a4966c1-bdb3-bade-9f8b-a7eecfdec75d GPU-032c2ffc-d5bb-edd7-a930-d02a5cbb7e01 GPU-a185dd18-b58d-7023-eae3-fa26a64a0ad9)
B=USER/omni-upstream:main-6435c04-sage; H=USER/omni-upstream:pr7-082e131-sage
w() { for n in "$@"; do while [ ! -e runs/$n/STATUS ]; do sleep 20; done; echo "$(date +%T) $n: $(cat runs/$n/STATUS) $(cut -c1-16 runs/$n/sha256.txt 2>/dev/null | sort -u | tr '\n' ' ')"; done; sleep 20; }
for i in 0 1 2; do IMG=$H BASE_SHA=082e131 bash harness/launch.sh gpu$i-head-sage-gen image ${G[$i]} 1 3 --diffusion-attention-config.per_role.cosmos3.gen.backend SAGE_ATTN; done
w gpu0-head-sage-gen gpu1-head-sage-gen gpu2-head-sage-gen
for i in 0 1 2; do IMG=$B BASE_SHA=6435c04 bash harness/launch.sh gpu$i-base-sage-global image ${G[$i]} 1 3 --diffusion-attention-backend SAGE_ATTN; done
w gpu0-base-sage-global gpu1-base-sage-global gpu2-base-sage-global
