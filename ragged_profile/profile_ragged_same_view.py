"""Host reads of segment offsets on the ragged (camera + LiDAR) same-view path of the sage pass kernel.

usage: profile_ragged_same_view.py <label> <out.json>
Three cameras with control and target items plus one LiDAR view of a different length, BF16, 32 query heads,
8 KV heads, head_dim 128. Runs the full maskless multiview attention (same-view pass on SageAttention, the
other passes and the merge on bundled FlashAttention) 36 times, like the 36 GEN layers of one step.
"""

import json
import sys
import time

import torch

from vllm_omni.diffusion.models.cosmos3 import multiview_maskless_attention as m
from vllm_omni.diffusion.models.cosmos3.multiview_attention import multiview_attention
from vllm_omni.diffusion.models.cosmos3.multiview_flex_attention import (
    MaskItem,
    MultiviewAttentionContext,
    MultiviewLayout,
)

label, out_path = sys.argv[1], sys.argv[2]
views = 3
items = [MaskItem((views * 8, 15, 26), views, is_control=c, seconds_per_frame=0.2) for c in (True, False)]
items += [MaskItem((16, 4, 56), 1, view_offset=views, is_control=c, is_lidar=True, seconds_per_frame=0.1) for c in (True, False)]
spec = MultiviewLayout(tuple(items), cross_view_past_window_seconds=0.4, caption_lengths=(300, 300, 300), max_und_tokens=4098, backend="maskless")
num_und = sum(spec.caption_lengths)
gen = torch.Generator().manual_seed(4)
shapes = ((spec.gen_tokens, 32), (spec.gen_tokens, 8), (spec.gen_tokens, 8), (num_und, 8), (num_und, 8))
qkv = [torch.randn(1, n, h, 128, generator=gen).to(device="cuda", dtype=torch.bfloat16) for n, h in shapes]
context = m.prepare_maskless_context(MultiviewAttentionContext(spec, {}, {}), num_und_tokens=num_und, device="cuda", kernel="sage")
cu_q = context.maskless.plan[2]
lengths = (cu_q[1:] - cu_q[:-1]).tolist()

reads = {"calls": 0, "seconds": 0.0}
original = torch.Tensor.tolist


def counted(self):
    if self.is_cuda:
        start = time.perf_counter()
        value = original(self)
        reads["seconds"] += time.perf_counter() - start
        reads["calls"] += 1
        return value
    return original(self)


def run(layers):
    torch.cuda.synchronize()
    start = time.perf_counter()
    with torch.inference_mode():
        for _ in range(layers):
            multiview_attention(*qkv, context)
    torch.cuda.synchronize()
    return time.perf_counter() - start


run(4)
plain = [run(36) for _ in range(3)]
torch.Tensor.tolist = counted
reads.update(calls=0, seconds=0.0)
counted_run = run(36)
torch.Tensor.tolist = original
with torch.profiler.profile(activities=[torch.profiler.ProfilerActivity.CPU, torch.profiler.ProfilerActivity.CUDA]) as prof:
    run(36)
rows = {e.key: {"count": e.count, "self_cpu_ms": e.self_cpu_time_total / 1e3} for e in prof.key_averages() if any(s in e.key for s in ("_local_scalar_dense", "aten::item", "cudaStreamSynchronize", "cudaMemcpyAsync"))}
no_read = None
if label.startswith("after"):
    cu_k = context.maskless.plan[3]
    host = (cu_q.tolist(), cu_k.tolist())
    m._segment_bounds = lambda *args: host
    no_read = [run(36) for _ in range(3)]
result = {
    "label": label,
    "wall_seconds_36_layers_with_host_offsets_supplied": no_read,
    "gpu": torch.cuda.get_device_name(0),
    "same_view_segment_lengths": lengths,
    "gen_tokens": spec.gen_tokens,
    "passes": context.maskless.num_passes,
    "layers_per_run": 36,
    "wall_seconds_36_layers": plain,
    "cuda_tolist_calls_in_36_layers": reads["calls"],
    "cuda_tolist_seconds_in_36_layers": reads["seconds"],
    "wall_seconds_36_layers_while_counting": counted_run,
    "profiler_rows": rows,
}
json.dump(result, open(out_path, "w"), indent=1)
print(json.dumps(result))
