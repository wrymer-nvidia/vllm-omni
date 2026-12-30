import time,sys
from pathlib import Path
root=Path(sys.argv[1])
with (root/'api_rss.csv').open('w',buffering=1) as f:
    f.write('unix,rss_kib\n')
    while True:
        try:
            status=Path('/proc',sys.argv[2],'status').read_text()
            rss=next(x.split()[1] for x in status.splitlines() if x.startswith('VmRSS:'))
            f.write(f'{time.time():.3f},{rss}\n')
        except (FileNotFoundError, StopIteration):
            break
        time.sleep(0.1)
