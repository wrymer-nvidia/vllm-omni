import time, requests, hashlib, json, os, sys
from pathlib import Path
out = Path(sys.argv[1])
NUM_FRAMES, SEED, WARMUP, MEASURED = 125, 42, 1, 1
extra = {"resolution": "540p"}
if os.environ["PROFILE"] == "4k":
    extra.update(output_width=3840, output_height=2160)
data = dict(prompt="A red fox walks through fresh snow while wind moves the pine branches. Only wind and footsteps are audible.",
            seconds=10, size="896x512", num_frames=125, fps=12.5, num_inference_steps=4, seed=42,
            extra_params=json.dumps(extra))
files = [(key, (None, str(value))) for key,value in data.items()]
(out / "request.json").write_text(json.dumps({k: v for k, v in data.items()}, indent=1))

plan = [("warmup", i) for i in range(WARMUP)] + [("measured", i) for i in range(MEASURED)]
with (out / "requests.jsonl").open("a") as log:
    for kind, index in plan:
        start = time.monotonic()
        response = requests.post("http://127.0.0.1:8000/v1/videos/sync", files=files, timeout=int(os.environ.get("CLIENT_TIMEOUT", "1860")))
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
            "model": "sand-ai/MAGI-2-preview",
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
