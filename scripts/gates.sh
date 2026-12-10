#!/bin/bash
# usage: gates.sh <tree-name> <label>   CPU-only: touched test files, pinned ruff, pre-commit checks, mypy. Prints the tree's commit.
W=/workspace
T=$W/trees/$1; L=$2
TESTS="tests/diffusion/distributed/test_wan_vae_encoder_fastpath.py tests/diffusion/models/cosmos3/test_multiview_vae.py tests/diffusion/models/cosmos3/test_cosmos3_pipeline.py"
SRC="vllm_omni/diffusion/models/cosmos3/multiview_vae.py vllm_omni/diffusion/models/cosmos3/pipeline_cosmos3_multiview.py"
docker run --rm --name omni-upstr-pr4f-gates-$L -e CUDA_VISIBLE_DEVICES="" --user $(id -u):$(id -g) -e HOME=/tmp/h -e UV_CACHE_DIR=/tmp/uv -e MYPY_CACHE_DIR=/tmp/mypy \
  -e TREE_SHA=$(git -C $T rev-parse HEAD) -e TREE_DIRTY=$(git -C $T status --porcelain | wc -l) \
  -v $T:/t:ro -v $T/vllm_omni:/usr/local/lib/python3.12/dist-packages/vllm_omni:ro \
  -w /t --entrypoint bash local/omni-upstream:pr4-466ec01-test -c "
mkdir -p /tmp/h; echo \"commit: \$TREE_SHA  uncommitted files: \$TREE_DIRTY\"
python3 -c 'import torch;print(\"cuda available:\",torch.cuda.is_available())' 2>/dev/null
echo '\$ pytest -n 0 $TESTS'
python3 -m pytest -p no:cacheprovider -q -n 0 $TESTS 2>&1 | tail -3
uv venv -q /tmp/v --python 3.12 && uv pip install -q --python /tmp/v/bin/python ruff==0.14.10 mypy==1.11.1 msgspec regex types-cachetools types-setuptools types-PyYAML types-requests types-torch pydantic
echo '--- ruff'; /tmp/v/bin/ruff --version
/tmp/v/bin/ruff check --no-cache $SRC $TESTS; echo ruff-check-exit=\$?
/tmp/v/bin/ruff format --no-cache --check $SRC $TESTS; echo ruff-format-exit=\$?
for c in check_test_marks check_spdx_header check_forbidden_imports check_torch_cuda; do /tmp/v/bin/python tools/pre_commit/\$c.py $SRC $TESTS >/tmp/c.out 2>&1; echo \"\$c exit=\$?\"; tail -3 /tmp/c.out; done
echo '--- mypy 1.11.1 via tools/pre_commit/mypy.py'; PATH=/tmp/v/bin:\$PATH /tmp/v/bin/python tools/pre_commit/mypy.py local $SRC $TESTS 2>&1 | tail -8; echo mypy-exit=\${PIPESTATUS[0]}
" 2>&1 | tee $W/notes/pr4/logs/gates_466ec01_$L.log
