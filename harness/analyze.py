"""Pairwise output comparison for the perf-ab runs: file identity and per-camera PSNR.

usage: analyze.py <runs dir> <ref run>:<other run> [...]
Each run directory must hold measured_0.mp4 (camera-major).
"""

import hashlib
import json
import sys
from pathlib import Path

import av
import numpy as np


def frames(path: Path) -> np.ndarray:
    with av.open(str(path)) as container:
        return np.stack([f.to_ndarray(format="rgb24") for f in container.decode(video=0)])


def psnr(a: np.ndarray, b: np.ndarray) -> float:
    mse = float(((a.astype(np.float32) - b.astype(np.float32)) ** 2).mean())
    return float("inf") if mse == 0 else 10 * np.log10(255.0**2 / mse)


def cameras(run: Path) -> int:
    record = json.loads((run / "requests.jsonl").read_text().splitlines()[-1])
    return int(record.get("cameras", 3))


def main() -> None:
    runs = Path(sys.argv[1])
    cache: dict[str, np.ndarray] = {}
    rows = []
    for pair in sys.argv[2:]:
        ref, other = pair.split(":")
        files = [runs / ref / "measured_0.mp4", runs / other / "measured_0.mp4"]
        if not all(f.exists() for f in files):
            rows.append({"ref": ref, "other": other, "error": "missing output"})
            continue
        digests = [hashlib.sha256(f.read_bytes()).hexdigest() for f in files]
        for name, f in zip((ref, other), files):
            if name not in cache:
                cache[name] = frames(f)
        a, b = cache[ref], cache[other]
        row = {"ref": ref, "other": other, "same_file": digests[0] == digests[1], "sha": [d[:12] for d in digests]}
        if a.shape != b.shape:
            row["error"] = f"shape {a.shape} vs {b.shape}"
        else:
            n = cameras(runs / ref)
            per = a.shape[0] // n
            row["frames"] = int(a.shape[0])
            row["psnr_db"] = round(psnr(a, b), 2)
            row["psnr_per_camera_db"] = [round(psnr(a[i * per : (i + 1) * per], b[i * per : (i + 1) * per]), 2) for i in range(n)]
            row["max_abs_diff"] = int(np.abs(a.astype(np.int16) - b.astype(np.int16)).max())
        rows.append(row)
        print(json.dumps(row), flush=True)
    (runs / "analysis.json").write_text(json.dumps(rows, indent=1))


if __name__ == "__main__":
    main()
