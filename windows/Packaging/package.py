"""Assemble exactly one framework-dependent Windows package and inventory it."""
import json, sys, shutil
from collections import defaultdict
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from pathlib import Path
from hashlib import sha256
from runtime import here, unpack, lock

deps, downloads, out = map(lambda x:Path(x).resolve(),sys.argv[1:])
if not __debug__:
    raise SystemExit('Verification requires assertions')
binding = json.loads((out/'binding.json').read_bytes())
name = 'NikonFirmwarePatch-'+binding['tag']+'-Windows-x64'
base = out/'stage'/name
base.mkdir(parents=True,exist_ok=False)
app = out/'app'
files = {'Z8.Builder.exe','Z8.Builder.dll','Z8.Backend.dll','Z8.Builder.deps.json','Z8.Builder.runtimeconfig.json'}
if {p.name for p in app.iterdir()} != files:
    raise RuntimeError(list(app.iterdir()))
for f in files:
    shutil.copyfile(app/f,base/f)
cfg=json.loads((base/'Z8.Builder.runtimeconfig.json').read_bytes())['runtimeOptions']
assert any(f['name']=='Microsoft.WindowsDesktop.App' and f['version'].startswith('10.') for f in cfg['frameworks'])
assert unpack(deps,base/'runtime')==json.loads(lock.read_bytes())
if downloads.name != binding['file'] or sha256(downloads.read_bytes()).hexdigest() != binding['zip']:
    raise ValueError('Toolkit archive mismatch')
with ZipFile(downloads) as z:
    members=[m for m in z.namelist() if not m.endswith('/')]
    assert len(members)==binding["files"]+1 and sum(m.endswith('.bin') for m in members)==binding['units']
    for m in members:
        prefix,rel=m.split('/',1)
        assert prefix=='NikonFirmwarePatch-'+binding['tag']
        if not rel or rel.startswith('/') or '\\' in rel or ':' in rel or '..' in Path(rel).parts:
            raise ValueError('Unexpected toolkit path')
        p=base/'toolkit'/rel
        p.parent.mkdir(parents=True,exist_ok=True)
        with p.open('xb') as output:
            output.write(z.read(m))
assert sha256((base/'toolkit'/'release-manifest.json').read_bytes()).hexdigest()==binding['manifest']
shutil.copyfile(here.parent.parent/'LICENSE',base/'LICENSE')
shutil.copyfile(here.parent.parent/'NOTICE.md',base/'NOTICE.md')
for name_in_kit in ('LICENSE', 'NOTICE.md'):
    if (base/name_in_kit).read_bytes() != (base/'toolkit'/name_in_kit).read_bytes():
        raise ValueError('Inconsistent license documents')
shutil.copyfile(here/'README.txt',base/'README.txt')
dest=out/(name+'.zip')
inventory=[]
groups=defaultdict(lambda:dict(files=0,bytes=0,compressed=0))
with ZipFile(dest,'x',ZIP_DEFLATED,compresslevel=9) as z:
    for p in sorted(base.rglob('*')):
        if not p.is_file(): continue
        rel=p.relative_to(base).as_posix()
        info=ZipInfo(name+'/'+rel,(2026,12,14,0,0,0))
        info.create_system=0
        info.external_attr=32
        z.writestr(info,p.read_bytes(),compress_type=ZIP_DEFLATED,compresslevel=9)
with ZipFile(dest) as z:
    for entry in z.infolist():
        path=entry.filename.split('/',1)[1]
        data=z.read(entry)
        assert data==(base/path).read_bytes()
        category=path.split('/')[0] if '/' in path else 'app+docs'
        stats=groups[category]
        stats['files']+=1
        stats['bytes']+=len(data)
        stats['compressed']+=entry.compress_size
        inventory.append(dict(path=path,bytes=len(data),compressed=entry.compress_size,sha256=sha256(data).hexdigest()))
digest=sha256(dest.read_bytes()).hexdigest()
(out/'SHA256SUMS.txt').write_text(f'{digest}  {dest.name}\n',encoding='ascii',newline='\n')
summary=dict(filename=dest.name,sha256=digest,bytes=dest.stat().st_size,unpacked=sum(m['bytes'] for m in inventory),
             groups=groups,files=len(inventory),members=inventory)
(out/'inventory.json').write_text(json.dumps(summary,indent=2),encoding='utf8')
print(dest.name,digest,summary['bytes'],summary['unpacked'],summary['files'],dict(groups))
