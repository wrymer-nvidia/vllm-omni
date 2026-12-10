#!/bin/bash
# Build the serving image from the committed #4 head 466ec01 (git checkout) with upstream's Dockerfile, then the test image.
W=/workspace
L=$W/logs/image-build-$(hostname)-pr4-466ec01.log
cd $W/trees/pr4-vision-trunc && [ "$(git rev-parse --short=7 HEAD)" = 466ec01 ] && [ -z "$(git status --porcelain)" ] || { echo "tree is not a clean 466ec01"; exit 1; }
git rev-parse HEAD > $L && docker build -f docker/Dockerfile.cuda -t local/omni-upstream:pr4-466ec01 . >> $L 2>&1 || { echo BUILD_FAILED; tail -20 $L; exit 1; }
cd $W/notes/pr4/v3/docker-test && docker build -f Dockerfile.test -t local/omni-upstream:pr4-466ec01-test . >> $L 2>&1 || { echo TEST_BUILD_FAILED; tail -20 $L; exit 1; }
docker images --no-trunc --format '{{.Repository}}:{{.Tag}} {{.ID}}' | grep pr4-466ec01 | tee -a $L
