import concurrent.futures as cf,hashlib,json,subprocess,time
from pathlib import Path
info=json.load(open('magi.json'))
assert info['sha']=='2dea51b64db47ee5b4402d36fd90829a0c58913b'
def get(x):
 f=x['rfilename']
 p=Path('model')/f
 p.parent.mkdir(parents=True,exist_ok=True)
 if p.exists() and p.stat().st_size==x['size']:return
 tmp=p.with_suffix(p.suffix+'.partial')
 url='https://huggingface.co/sand-ai/MAGI-2-preview/resolve/'+info['sha']+'/'+f
 for i in range(3):
  r=subprocess.run(['curl','-fsSL','--max-time','1200','--retry','2','-o',str(tmp),url+'?download=true'])
  if r.returncode or tmp.stat().st_size!=x['size']:continue
  with tmp.open('rb') as fp:
   ok=hashlib.file_digest(fp,'sha256').hexdigest()==x['lfs']['sha256'] if 'lfs' in x else hashlib.sha1(('blob %s\0'%x['size']).encode()+fp.read()).hexdigest()==x['blobId']
  if ok:
   tmp.rename(p)
   print(time.ctime(),f,x['size'],flush=True)
   return
 raise ValueError(f)
files=[x for x in info['siblings'] if x['rfilename'].split('/')[0] in ['text_encoder','preview','vae','turbo_vae','stable-audio-open-1.0']]
with cf.ThreadPoolExecutor(6) as pool:list(pool.map(get,files))
print('verified',len(files),sum(x['size'] for x in files))
