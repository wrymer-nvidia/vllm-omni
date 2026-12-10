"""usage: summarize.py <run dir>...  Prints P50/P100 of measured requests, peak memory header, output hashes."""
import json
import statistics
import sys
from pathlib import Path

for run in map(Path, sys.argv[1:]):
    records = [json.loads(line) for line in (run / "requests.jsonl").read_text().splitlines()]
    measured = [r for r in records if r["kind"] == "measured"]
    wall = [1e3 * r["client_wall_s"] for r in measured]
    inference = [1e3 * float(r["x_inference_time_s"]) for r in measured]
    gen = [json.loads(r["x_stage_durations"])["stage_0_gen_ms"] for r in measured]
    print(
        f"{run.name}: n={len(measured)} client_wall_ms P50={statistics.median(wall):.0f} P100={max(wall):.0f} | "
        f"x_inference_ms P50={statistics.median(inference):.0f} P100={max(inference):.0f} | "
        f"stage_0_gen_ms P50={statistics.median(gen):.0f} P100={max(gen):.0f} | "
        f"peak_mb={sorted({r['x_peak_memory_mb'] for r in records})} | "
        f"sha256={sorted({r['sha256'][:16] for r in records})} warmup_ms={[1e3 * r['client_wall_s'] for r in records if r['kind'] == 'warmup']}"
    )
