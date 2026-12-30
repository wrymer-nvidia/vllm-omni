# PR #11928 • Idle API memory and request latency

Both base `b8a226ed9315a3bceda07293efdbaa154bc8a8db` and PR head `bb94a56bcddd7925e21aa283fa9d624901c64220` include #13188. Each H100 eager multiprocessing server received a warmup and one measured synchronous request followed by 60 seconds idle.

| Workload | Base retained | PR retained | Saved | Base latency | PR latency | Change |
|---|---:|---:|---:|---:|---:|---:|
| [MAGI-2 448×256](magi/README.md) | 98.34 MiB | 53.10 MiB | 45.25 MiB | 20.058 s | 20.038 s | −0.10% |
| [MAGI-2 896×512](magi-large/README.md) | 276.55 MiB | 107.84 MiB | 168.72 MiB | 58.055 s | 58.446 s | +0.67% |
| [MAGI-2 upscaled 3840×2160](magi-large/README.md) | 3526.36 MiB | 510.22 MiB | 3016.14 MiB | 71.067 s | 70.934 s | −0.19% |
| [Cosmos3 1280×720](cosmos/README.md) | 22466.59 MiB | 182.44 MiB | 21.76 GiB | 435.010 s | 437.913 s | +0.67% |

Retained memory is API process RSS above ready, excluding the worker and GPU. Savings use unrounded samples. Latency is client wall time for the second request. All measured differences were below 1% in magnitude. One pair per workload cannot establish latency equivalence. All 16 requests succeeded and MP4 hashes matched within each workload.

MAGI-2 returned 125 frames plus audio. The pipeline resized 896×512 generation to 4K before delivery. Cosmos3 returned 1,407 frames. Both smaller MAGI-2 profiles logged Python stdout lock errors on both revisions during teardown after idle sampling. The 4K and Cosmos3 runs did not show this error.

## Focused regression tests

[Base](unit-tests/b8a226ed9.log) passed 532 tests. [PR head](unit-tests/bb94a56bc.log) passed 539. The [control](unit-tests/control.log) ran the four changed test files from head on base alongside the unchanged tests. All seven new idle retention cases failed there and the remaining 532 passed.

To reproduce, use the Docker image in [MAGI-2 setup](magi-large/reproduce.md) on CPU with pytest-asyncio 1.3.0 and pytest-mock 3.15.1. In clean source trees for each revision, run [test.sh](unit-tests/test.sh) with bash from the checkout root and the checkout first on PYTHONPATH. For the control, copy the head versions of [these files](unit-tests/changed.txt) into a disposable base tree before running the same command.

## Verify the evidence

Run `sha256sum -c manifest.sha256` here first. Follow each workload link for reproduction steps. The Cosmos3 instructions reassemble the MP4 from six parts before checking its local manifest. The MAGI-2 4K and 896×512 profiles share [verification instructions](magi-large/reproduce.md). Weights are excluded.
