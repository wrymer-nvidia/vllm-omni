"""Compare API-process residency using the MAGI-2 control's fixed windows."""
import csv, json, statistics, sys
from pathlib import Path
values=[]
for path in sys.argv[1:]:
    d=Path(path)
    rows=[json.loads(s) for s in (d/'requests.jsonl').read_text().splitlines()]
    assert len(rows)==2 and all(r['status']==200 for r in rows)
    start=rows[0]['unix_end']-rows[0]['client_wall_s']
    end=rows[1]['unix_end']
    stop=int((d/'events.txt').read_text().splitlines()[-1].split()[0])
    assert stop-end>=59
    with (d/'api_rss.csv').open() as fp:
        rss=[(float(x['unix']),int(x['rss_kib'])/1024) for x in csv.DictReader(fp)]
    def window(lo,hi):
        return [v for t,v in rss if lo<=t<hi]
    ready=statistics.median(window(start-5,start))
    idle=statistics.median(window(end+50,end+59))
    peak=max(window(start, end+59))
    values.append([ready,idle,peak,idle-ready])
    print(d.name,'ready, idle, peak, idle above ready (MiB):',*(round(x,2) for x in values[-1]))
if len(values)==2:
    print('Reduction above ready (MiB):',round(values[0][-1]-values[1][-1],2))
