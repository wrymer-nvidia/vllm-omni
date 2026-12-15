"""Per-camera PSNR of one multiview MP4 against a reference MP4 (same request, same seed).

usage: psnr_per_camera.py <reference.mp4> <other.mp4> <cameras> [out.json]

The Cosmos3 multiview output is one camera-major clip: `cameras` equal runs of frames. Both
files are decoded completely with ffmpeg to RGB24 (no trimming, no rescaling). PSNR is computed
per frame on the 8-bit RGB values; each camera reports mean and min over its frames, plus the
PSNR of the pooled MSE. Identical frames give inf.
"""

import json
import math
import subprocess
import sys

import numpy as np


def probe(path: str) -> tuple[int, int]:
    out = subprocess.check_output(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
         "-of", "csv=p=0", path], text=True)
    width, height = out.strip().split(",")[:2]
    return int(width), int(height)


def decode(path: str) -> np.ndarray:
    width, height = probe(path)
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-vsync", "passthrough", "-"])
    return np.frombuffer(raw, np.uint8).reshape(-1, height, width, 3)


def psnr(mse: float) -> float:
    return math.inf if mse == 0 else 10 * math.log10(255.0**2 / mse)


def main() -> None:
    ref_path, other_path, cameras = sys.argv[1], sys.argv[2], int(sys.argv[3])
    ref, other = decode(ref_path), decode(other_path)
    if ref.shape != other.shape or ref.shape[0] % cameras:
        raise SystemExit(f"shape mismatch or frames not divisible by cameras: {ref.shape} vs {other.shape}")
    per_camera_frames = ref.shape[0] // cameras
    mse = ((ref.astype(np.float32) - other.astype(np.float32)) ** 2).mean(axis=(1, 2, 3))
    result = {"reference": ref_path, "other": other_path, "frames_total": int(ref.shape[0]),
              "frames_per_camera": per_camera_frames, "height": int(ref.shape[1]), "width": int(ref.shape[2]),
              "identical_frames": int((mse == 0).sum()), "cameras": []}
    for camera in range(cameras):
        part = mse[camera * per_camera_frames : (camera + 1) * per_camera_frames]
        values = [psnr(float(x)) for x in part]
        result["cameras"].append({
            "camera": camera,
            "psnr_mean_db": float(np.mean(values)),
            "psnr_min_db": float(np.min(values)),
            "psnr_min_frame": int(np.argmin(values)),
            "psnr_pooled_db": psnr(float(part.mean())),
        })
    result["all_cameras_psnr_mean_db"] = float(np.mean([psnr(float(x)) for x in mse]))
    result["all_cameras_psnr_min_db"] = float(np.min([psnr(float(x)) for x in mse]))
    text = json.dumps(result, indent=1)
    print(text)
    if len(sys.argv) > 4:
        with open(sys.argv[4], "w") as f:
            f.write(text + "\n")


if __name__ == "__main__":
    main()
