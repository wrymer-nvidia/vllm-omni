"""Check a base/head pair against its saved request records and decoded frames."""
import hashlib, json, sys, subprocess
from pathlib import Path

base, head = map(Path, sys.argv[1:3])
assert (base/'request.json').read_bytes() == (head/'request.json').read_bytes()
for d, commit in [(base,'5b4685dcf6880e1525385fe9d799378b1fa715d1'),(head,'3c334ce2fef807a4f2b44aa3755350ae3751310c')]:
    assert 'code: '+commit+' 0 uncommitted' in (d/'env.txt').read_text()
    assert (d/'STATUS').read_text().strip()=='done'
    rows=[json.loads(line) for line in (d/'requests.jsonl').read_text().splitlines()]
    assert [r['kind'] for r in rows]==['warmup','measured']
    events=[int(s.split()[0]) for s in (d/'events.txt').read_text().splitlines()]
    assert events[1]-events[0]>=60
    for row in rows:
        assert row['status']==200
        p=d/row['file']
        with p.open('rb') as f:
            digest=hashlib.file_digest(f,'sha256').hexdigest()
        assert digest==row['sha256'] and row['bytes']==p.stat().st_size
        line=next(l for l in (d/'ffprobe.txt').read_text().splitlines() if l.startswith(p.name+' '))
        assert int(line.split(',')[-1])==row['cameras']*row['num_frames']
        print(d,p.name,row['client_wall_s'],digest,line,flush=True)
    if d==base:
        ref=digest
    else:
        print('Measured outputs identical:',digest==ref,flush=True)
subprocess.run([sys.executable,str(Path(__file__).with_name('rss_timeline.py')),str(base),str(head)],check=True)
