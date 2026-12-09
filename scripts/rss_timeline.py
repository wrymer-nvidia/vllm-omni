"""API-server RSS (GB) around each request of a run. usage: rss_timeline.py <run-dir>..."""
import re
import sys

for r in sys.argv[1:]:
    server = open(r + "/server.log", errors="replace").read()
    pid = re.search(r"APIServer pid=(\d+)", server).group(1)
    t, series = None, []
    for line in open(r + "/proc_rss_1s.txt"):
        p = line.split()
        if p[0] == "t":
            t = int(p[1])
        elif p[0] == pid:
            series.append((t, int(p[1]) / 1e6))
    log = open(r + "/client.log").read()
    ends = [int(float(x)) for x in re.findall(r'"unix_end": ([0-9.]+)', log)]
    walls = [float(x) for x in re.findall(r'"client_wall_s": ([0-9.]+)', log)]
    ready = [v for (tt, v) in series if tt < ends[0] - walls[0]]
    idle_end = int(open(r + "/events.txt").read().split("\n")[1].split()[0])

    def at(x):
        c = [v for (tt, v) in series if tt >= x]
        return round(c[0], 2) if c else None

    print(r.split("/")[-1], open(r + "/STATUS").read().strip())
    print("  ready, before the first request", round(ready[-1], 2), "| after each request +30s", [at(e + 30) for e in ends],
          "| idle end-3", at(idle_end - 3), "| peak", round(max(v for _, v in series), 2))
    print("  sha", [l[:12] for l in open(r + "/sha256.txt")])
