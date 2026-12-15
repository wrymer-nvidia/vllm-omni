"""Compare #11985 2-GPU base/head runs: owner maps, per-rank conditioned latent hashes, output MP4 hashes.

usage: python3 -I compare.py <runs-dir> <base-run> <head-run> [<base-run> <head-run> ...]
"""

import re
import sys
from pathlib import Path


def sha_map(run: Path) -> dict[str, str]:
    out = {}
    for line in (run / "sha256.txt").read_text().splitlines():
        digest, path = line.split()
        out[Path(path).name] = digest
    return out


def instr(run: Path) -> dict:
    owners, latents, frames = {}, {}, {}
    for line in (run / "server.log").read_text(errors="replace").splitlines():
        m = re.search(r"PR4INSTR owners grid_rank=(\d+) tasks=(.*)$", line)
        if m:
            owners.setdefault(int(m.group(1)), []).append(m.group(2))
        m = re.search(r"PR4INSTR latents grid_rank=(-?\d+) (.*)$", line)
        if m:
            latents.setdefault(int(m.group(1)), []).append(m.group(2))
        m = re.search(r"PR4INSTR frame grid_rank=(-?\d+) index=(\d+) sha=(\w+)", line)
        if m:
            frames.setdefault(int(m.group(1)), []).append((int(m.group(2)), m.group(3)))
    return {"owners": owners, "latents": latents, "frames": frames}


def main() -> None:
    runs = Path(sys.argv[1])
    pairs = list(zip(sys.argv[2::2], sys.argv[3::2]))
    ok = True
    for base_name, head_name in pairs:
        base, head = runs / base_name, runs / head_name
        print(f"== {base_name} vs {head_name}")
        bs, hs = sha_map(base), sha_map(head)
        for name in sorted(set(bs) | set(hs)):
            print(f"  {name}: base {bs.get(name, '-')[:16]}  head {hs.get(name, '-')[:16]}")
        measured = sorted({v for k, v in bs.items() if k.startswith("measured")} | {v for k, v in hs.items() if k.startswith("measured")})
        same = len(measured) == 1
        ok &= same
        print(f"  all measured MP4s identical across base and head: {same}")
        bi, hi = instr(base), instr(head)
        if not (bi["latents"] or hi["latents"]):
            continue
        for label, info in (("base", bi), ("head", hi)):
            for rank in sorted(info["owners"]):
                print(f"  {label} rank {rank} owners (last request): {info['owners'][rank][-1]}")
        for rank in sorted(set(bi["latents"]) | set(hi["latents"])):
            b, h = bi["latents"].get(rank, []), hi["latents"].get(rank, [])
            print(f"  rank {rank} requests base={len(b)} head={len(h)}")
            for i, (x, y) in enumerate(zip(b, h)):
                same = x == y
                ok &= same
                print(f"    request {i}: latent hashes equal: {same}")
                if not same:
                    print(f"      base {x}\n      head {y}")
        ranks = sorted(set(bi["latents"]) | set(hi["latents"]))
        if len(ranks) > 1:
            across = all(len({tuple(info["latents"][r]) for r in ranks}) == 1 for info in (bi, hi))
            ok &= across
            print(f"  latent hashes equal across ranks within each server: {across}")
    print("PASS" if ok else "FAIL")


if __name__ == "__main__":
    main()
