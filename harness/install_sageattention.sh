#!/bin/bash
# Run as root inside an image built with docker/Dockerfile.cuda; the result was committed as the "-sage" image.
# The c++20 edit and CPATH are needed to compile SageAttention against torch 2.14.
git clone -q https://github.com/thu-ml/SageAttention.git /opt/SageAttention && cd /opt/SageAttention
git checkout -q eed55afe8c3213a2e32a7d6aec150fd79d6e49f5
sed -i "s/-std=c++17/-std=c++20/g" setup.py
PYTHON_SITE=$(python3 -c "import sysconfig; print(sysconfig.get_paths()['purelib'])")
export CPATH="${PYTHON_SITE}/nvidia/cu13/include:${PYTHON_SITE}/nvidia/cusparselt/include"
export EXT_PARALLEL=4 NVCC_APPEND_FLAGS="--threads 8" MAX_JOBS=32 TORCH_CUDA_ARCH_LIST=9.0
pip install . --no-build-isolation
