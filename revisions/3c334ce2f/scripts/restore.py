"""Restore original outputs from the repository root of this revision."""
import hashlib
import json
import os
from pathlib import Path

for run in sorted(Path("runs").iterdir()):
    for line in (run / "requests.jsonl").read_text().splitlines():
        record = json.loads(line)
        digest = record["sha256"]
        dest = run / record["file"]
        if not dest.exists():
            tmp = dest.with_suffix(".tmp")
            with tmp.open("xb") as out:
                for part in sorted((Path("outputs") / digest[:12]).glob("part-*")):
                    out.write(part.read_bytes())
            with tmp.open("rb") as f:
                assert hashlib.file_digest(f, "sha256").hexdigest() == digest
            os.replace(tmp, dest)
        with dest.open("rb") as f:
            assert hashlib.file_digest(f, "sha256").hexdigest() == digest
        print(dest, digest)
