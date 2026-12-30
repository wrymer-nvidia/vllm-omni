# Reproduce the MAGI-2 comparison for vllm-omni #11928

Run from the unpacked evidence directory on Linux with Python 3, git, NVIDIA Container Toolkit, Docker and a local vllm-omni checkout containing both commits. Use an empty work directory. Set REPO to your absolute checkout path and MODEL to your absolute sand-ai/MAGI-2-preview directory at 2dea51b64db47ee5b4402d36fd90829a0c58913b. If the model is unavailable, running python3 fetch.py from this directory fetches about 273 GiB into ./model using curl. The checkpoint is excluded from this bundle.

Each pair used two H100 80 GB GPUs on a four-GPU node. Check CPU numbering and host memory before running. scripts/run.sh pins disjoint CPU sets and allows each container 478 GiB of host RAM for offload. Adjust the CPU sets to suit your host.

```bash
set -eu
export MODEL REPO
test -f "$MODEL/preview/model.safetensors.index.json"
docker pull vllm/vllm-omni@sha256:030ec3d57a50603bc146bc961febdf93a8e53c92b3dbc052f16bc12fbf4b10a9
docker image inspect "$(cat image.id)" >/dev/null
work=$(mktemp -d)
cp -r scripts image.id "$work/"
cd "$work"
for rev in b8a226ed9315a3bceda07293efdbaa154bc8a8db bb94a56bcddd7925e21aa283fa9d624901c64220; do
  mkdir "${rev:0:9}"
  git -C "$REPO" archive "$rev" vllm_omni | tar -C "${rev:0:9}" -xf -
done
for profile in 540p 4k; do
  bash scripts/run.sh base "$profile" & a=$!
  bash scripts/run.sh head "$profile" & b=$!
  wait "$a"
  wait "$b"
  python3 scripts/verify.py "$profile"
  cat "$profile"/*/server_exit_code
done
```

To verify the saved results without GPUs or model weights, run these commands in the unpacked evidence directory.

```bash
sha256sum --quiet -c manifest.sha256
python3 scripts/verify.py 540p
python3 scripts/verify.py 4k
```

STATUS records completion of the measurements and media checks. Inspect server_exit_code and server.log separately for shutdown failures.
