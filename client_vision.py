"""harness/client_bench.py plus per-camera RGB vision inputs, so the camera vision VAE encode runs.

Extra env: VISION_MODE = video (default; default condition latent frames 0 and 1), image
(condition_video_as_image, latent frame 0), none (same request as client_bench.py);
COND_INDEXES = optional CSV for multiview.condition_frame_indexes_vision.
The RGB clips are the checkpoint's own assets/sample_data/daytime_scene/rgb/*.mp4 (local cache, offline).

Model-card quick start for nvidia/Cosmos3-Nano-Transfer-Auto, three cameras, repeated and recorded.

usage: client_bench.py <outdir>; env: WARMUP (default 1), MEASURED (default 3), SEED (default 0), NUM_FRAMES (default 201)
Writes <outdir>/requests.jsonl (one record per request) and <outdir>/<kind>_<n>.mp4.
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
scene = Path(snapshot_download(MODEL, allow_patterns=[
    "assets/sample_data/daytime_scene/wsm/*.mp4",
    "assets/sample_data/daytime_scene/rgb/*.mp4",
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
VISION_MODE = os.environ.get("VISION_MODE", "video")
multiview = {"views": views}
if VISION_MODE != "none":
    for index, camera in enumerate(CAMERAS):
        views[index]["vision_reference_index"] = len(files)
        files.append(("input_references", (f"rgb_{camera}.mp4", (scene / "rgb" / f"{camera}.mp4").read_bytes(), "video/mp4")))
    if VISION_MODE == "image":
        multiview["condition_video_as_image"] = True
    if os.environ.get("COND_INDEXES"):
        multiview["condition_frame_indexes_vision"] = os.environ["COND_INDEXES"]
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
        "multiview": multiview,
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
        response = requests.post("http://127.0.0.1:8000/v1/videos/sync", data=data, files=files, timeout=int(os.environ.get("CLIENT_TIMEOUT", "1860")))
        elapsed = time.monotonic() - start
        record = {
            "kind": kind,
            "index": index,
            "status": response.status_code,
            "client_wall_s": round(elapsed, 3),
            "unix_end": time.time(),
            "x_inference_time_s": response.headers.get("X-Inference-Time-S"),
            "x_stage_durations": response.headers.get("X-Stage-Durations"),
            "x_peak_memory_mb": response.headers.get("X-Peak-Memory-MB"),
            "x_request_id": response.headers.get("X-Request-Id"),
            "seed": SEED,
            "num_frames": NUM_FRAMES,
            "cameras": len(CAMERAS),
        }
        if response.status_code == 200:
            name = f"{kind}_{index}.mp4"
            (out / name).write_bytes(response.content)
            record.update(file=name, bytes=len(response.content), sha256=hashlib.sha256(response.content).hexdigest())
        else:
            record["error"] = response.text[:2000]
        log.write(json.dumps(record) + "\n")
        log.flush()
        print(json.dumps(record), flush=True)
        if response.status_code != 200:
            sys.exit(1)
