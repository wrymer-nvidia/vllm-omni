#!/bin/bash
# Build base (PR merge base ea294163) and head (PR head 466ec01, as on GitHub) images with upstream's Dockerfile.cuda.
# Standalone clones: worktrees lack .git metadata for setuptools-scm.
W=/workspace
for pair in build-main-ea294163:ea29416 build-pr4-466ec01:466ec01; do
  tree=${pair%%:*}; sha=${pair##*:}; tag=local/omni-upstream:${tree#build-}
  L=$W/logs/image-build-$(hostname)-$tree.log
  cd $W/trees/$tree && [ "$(git rev-parse --short=7 HEAD)" = $sha ] && [ -z "$(git status --porcelain)" ] || { echo "$tree is not a clean $sha"; exit 1; }
  echo "$(date +%T) building $tag"
  { git rev-parse HEAD; date; } > $L
  docker build -f docker/Dockerfile.cuda -t $tag . >> $L 2>&1 || { echo "BUILD_FAILED $tag"; tail -20 $L; exit 1; }
  date >> $L
  echo "$(date +%T) built $tag $(docker images --no-trunc --format '{{.ID}}' $tag)" | tee -a $L
done
