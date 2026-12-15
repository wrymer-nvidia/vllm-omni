"""client_lidar.py with LiDAR output requested, through the async job endpoints (the sync endpoint rejects it).

usage: client_lidar.py <outdir>; env: LIDAR_CONTROL (required, .safetensors with frames [3,T,128,1800]),
WARMUP (default 1), MEASURED (default 3), SEED (default 0), NUM_FRAMES (default 201)
Writes <outdir>/requests.jsonl (one record per request), <outdir>/<kind>_<n>.mp4 and <outdir>/<kind>_<n>.lidar.safetensors.
"""

import hashlib
import json
import os
import sys
import time
from pathlib import Path

import requests
from huggingface_hub import snapshot_download

MODEL = "nvidia/Cosmos3-Nano-Transfer-Auto"
CAMERAS = [
    "camera_front_wide_120fov",
    "camera_cross_right_120fov",
    "camera_cross_left_120fov",
]
if os.environ.get("CAMERA_SET", "3") == "7":
    # The model card's seven cameras, in the checkpoint's camera order.
    CAMERAS = [
        "camera_front_wide_120fov",
        "camera_cross_right_120fov",
        "camera_rear_right_70fov",
        "camera_rear_tele_30fov",
        "camera_rear_left_70fov",
        "camera_cross_left_120fov",
        "camera_front_tele_30fov",
    ]
NUM_FRAMES = int(os.environ.get("NUM_FRAMES", "201"))
SEED = int(os.environ.get("SEED", "0"))
WARMUP = int(os.environ.get("WARMUP", "1"))
MEASURED = int(os.environ.get("MEASURED", "3"))
CAPTION_FOLDER = "captions_with_timestamp"

out = Path(sys.argv[1])
lidar_control = Path(os.environ["LIDAR_CONTROL"])
lidar_bytes = lidar_control.read_bytes()
scene = Path(snapshot_download(MODEL, allow_patterns=[
    "assets/sample_data/daytime_scene/wsm/*.mp4",
    f"assets/sample_data/daytime_scene/{CAPTION_FOLDER}/*.json",
    "assets/sample_data/daytime_scene/captions/negative_prompt.txt",
])) / "assets/sample_data/daytime_scene"


def caption(camera):
    data = json.loads((scene / CAPTION_FOLDER / f"{camera}.json").read_text())
    return data["caption_structured"]["chunk_0_300"]["caption"]


negative_prompt = (scene / "captions" / "negative_prompt.txt").read_text().strip()
views = [
    {"camera_key": camera, "prompt": caption(camera), "control_reference_index": index}
    for index, camera in enumerate(CAMERAS)
]
files = [
    ("input_references", (f"{camera}.mp4", (scene / "wsm" / f"{camera}.mp4").read_bytes(), "video/mp4"))
    for camera in CAMERAS
]
# The LiDAR control is the upload after the camera controls; the server requires a .safetensors filename.
files.append(("input_references", ("lidar_control.safetensors", lidar_bytes, "application/octet-stream")))
data = {
    "model": MODEL,
    "prompt": views[0]["prompt"],
    "size": "832x480",
    "num_frames": NUM_FRAMES,
    "fps": 30,
    "num_inference_steps": int(os.environ.get("STEPS", "35")),
    "guidance_scale": 3,
    "flow_shift": 10,
    "seed": SEED,
    "extra_params": json.dumps({
        "wsm": {},
        "lidar": {"control_reference_index": len(CAMERAS), "return_output": True},
        "multiview": {"views": views},
        "per_view_negative_prompt": negative_prompt,
        "resolution": "480",
        "aspect_ratio": "16,9",
    }),
}
(out / "request.json").write_text(json.dumps({k: v for k, v in data.items()}, indent=1))

plan = [("warmup", i) for i in range(WARMUP)] + [("measured", i) for i in range(MEASURED)]
with (out / "requests.jsonl").open("a") as log:
    for kind, index in plan:
        start = time.monotonic()
        base = "http://127.0.0.1:8000/v1/videos"
        response = requests.post(base, data=data, files=files, timeout=120)
        job = response.json() if response.status_code == 200 else {}
        deadline = start + int(os.environ.get("CLIENT_TIMEOUT", "1860"))
        while response.status_code == 200 and job.get("status") not in ("completed", "failed"):
            if time.monotonic() > deadline:
                job = {"status": "client timeout"}
                break
            time.sleep(2)
            job = requests.get(f"{base}/{job['id']}", timeout=60).json()
        elapsed = time.monotonic() - start
        record = {
            "kind": kind,
            "index": index,
            "status": response.status_code,
            "job_status": job.get("status"),
            "client_wall_s": round(elapsed, 3),
            "unix_end": time.time(),
            "job": {k: v for k, v in job.items() if k not in ("prompt",)},
            "seed": SEED,
            "num_frames": NUM_FRAMES,
            "cameras": len(CAMERAS),
            "lidar_control": lidar_control.name,
            "lidar_control_sha256": hashlib.sha256(lidar_bytes).hexdigest(),
        }
        ok = job.get("status") == "completed"
        if ok:
            for variant, name in (("video", f"{kind}_{index}.mp4"), ("lidar", f"{kind}_{index}.lidar.safetensors")):
                content = requests.get(f"{base}/{job['id']}/content", params={"variant": variant}, timeout=600)
                if content.status_code != 200:
                    ok = False
                    record["error"] = f"{variant}: {content.status_code} {content.text[:500]}"
                    break
                (out / name).write_bytes(content.content)
                record[f"{variant}_file"] = name
                record[f"{variant}_sha256"] = hashlib.sha256(content.content).hexdigest()
        elif "error" not in record:
            record["error"] = response.text[:2000] if response.status_code != 200 else json.dumps(job)[:2000]
        log.write(json.dumps(record) + "\n")
        log.flush()
        print(json.dumps(record), flush=True)
        if not ok:
            sys.exit(1)
