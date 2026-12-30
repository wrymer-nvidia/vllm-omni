"""Check client records and summarize API server RSS in MiB."""
from pathlib import Path
import csv, hashlib, json, statistics, sys

root=Path(sys.argv[1])
request=None
hashes=[]
retained=[]
for side,rev in [('base','b8a226ed9315a3bceda07293efdbaa154bc8a8db'),('head','bb94a56bcddd7925e21aa283fa9d624901c64220')]:
    d=root/side
    assert (d/'STATUS').read_text().strip()=='done'
    env=(d/'env.txt').read_text()
    assert rev in env and 'vllm_omni_dir: /src/vllm_omni' in env
    body=json.loads((d/'request.json').read_text())
    if request is None: request=body
    assert request==body
    extra=json.loads(body['extra_params'])
    dims=(extra.get('output_width',896),extra.get('output_height',512))
    assert body['size']=='896x512' and extra['resolution']=='540p'
    assert dims==((3840,2160) if root.name=='4k' else (896,512))
    rows=[json.loads(x) for x in (d/'requests.jsonl').read_text().splitlines()]
    assert len(rows)==2
    print(side,rev)
    for r in rows:
        assert r['status']==200
        p=d/r['file']
        sha=hashlib.sha256(p.read_bytes()).hexdigest()
        assert r['sha256']==sha and r['bytes']==p.stat().st_size
        hashes.append(sha)
        streams=json.loads(Path(str(p)+'.json').read_text())['streams']
        v,a=({s['codec_type']:s for s in streams}[k] for k in ['video','audio'])
        assert (v['width'],v['height'],v['avg_frame_rate'],int(v['nb_read_frames']))==(*dims,'25/2',125), v
        assert (int(a['sample_rate']),a['channels'])==(44100,2) and int(a['nb_read_frames'])>0,a
        print(r['kind'],r['client_wall_s'],sha,v['codec_name'],a['codec_name'])
    start=rows[0]['unix_end']-rows[0]['client_wall_s']
    end=rows[-1]['unix_end']
    stop=int((d/'events.txt').read_text().splitlines()[-1].split()[0])
    assert stop-end>=59
    with (d/'api_rss.csv').open() as fp:
        rss=[(float(x['unix']),int(x['rss_kib'])/1024) for x in csv.DictReader(fp)]
    def window(lo,hi):
        return [v for t,v in rss if lo<=t<hi]
    ready=statistics.median(window(start-5,start))
    idle=statistics.median(window(end+50,end+59))
    peak=max(window(start, end+59))
    retained.append(idle-ready)
    print('Ready, idle, peak, idle minus ready (MiB):',*(round(x,2) for x in [ready,idle,peak,idle-ready]))
print('All MP4 files byte-identical:',len(set(hashes))==1)

print('Reduction above ready (MiB):',round(retained[0]-retained[1],2))
