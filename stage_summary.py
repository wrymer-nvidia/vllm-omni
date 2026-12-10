"""usage: stage_summary.py <run dir>...  Per-request sums of the instrumentation lines in server.log; P50 over measured requests."""
import re
import statistics
import sys
from pathlib import Path

for run in map(Path, sys.argv[1:]):
    text = re.sub(r"\x1b\[[0-9;]*m", "", (run / "server.log").read_text(errors="replace"))
    requests, current = [], {}
    for line in text.splitlines():
        m = re.search(r"PR4 task=(vision|control)/\d+ (prepare|run)_ms=([0-9.]+)", line)
        if m:
            key = f"{m.group(1)}_{m.group(2)}"
            current[key] = current.get(key, 0.0) + float(m.group(3))
        m = re.search(r"PR4 encode_inputs_ms=([0-9.]+) vision_frames=(\d+)", line)
        if m:
            current["total"] = float(m.group(1))
            current["vision_frames"] = int(m.group(2))
            requests.append(current)
            current = {}
    measured = requests[1:]
    row = {k: round(statistics.median(r[k] for r in measured)) for k in ("vision_run", "vision_prepare", "control_run", "control_prepare", "total")}
    print(run.name, f"requests={len(requests)} measured={len(measured)} vision_frames={sorted({r['vision_frames'] for r in requests})}", row)
