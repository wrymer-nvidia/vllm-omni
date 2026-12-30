import hashlib, json, pathlib, subprocess, shutil, sys
from concurrent.futures import ThreadPoolExecutor
P=pathlib.Path
src=P(sys.argv[1])
d=json.load(open('model.json'))
assert d['sha']=='c97cc14de8d87ba1e8aa72e6221165a894ef5fac'
root=P(sys.argv[2])/'hub/models--nvidia--Cosmos3-Nano-Transfer-Auto'
def cache(x):
 f=x['rfilename']
 if f.startswith(('.', 'images/')) or f.endswith('.md') or (f.startswith('assets/') and not any(y in f for y in ['/wsm/','/captions_with_timestamp/','negative_prompt.txt'])):return
 p=root/'snapshots'/d['sha']/f
 p.parent.mkdir(parents=True,exist_ok=True)
 def ok():
  if not p.exists() or p.stat().st_size!=x['size']:return False
  with p.open('rb') as r:
   if 'lfs' in x:return hashlib.file_digest(r,'sha256').hexdigest()==x['lfs']['sha256']
   return hashlib.sha1(('blob %s\0'%x['size']).encode()+r.read()).hexdigest()==x['blobId']
 if not ok():
  if (src/f).is_file() and (src/f).stat().st_size==x['size']:shutil.copyfile(src/f,p)
  if not ok():
   subprocess.run(['curl','-fsSL','--retry','3','-o',str(p),'https://huggingface.co/nvidia/Cosmos3-Nano-Transfer-Auto/resolve/'+d['sha']+'/'+f],check=True)
   assert ok(), f
 print(f,flush=True)
with ThreadPoolExecutor(6) as pool:list(pool.map(cache,d['siblings']))
(root/'refs').mkdir(exist_ok=True)
(root/'refs/main').write_text(d['sha'])
print('Verified',d['sha'])
