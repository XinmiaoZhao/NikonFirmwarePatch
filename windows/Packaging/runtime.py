"""Build a private 3.12 interpreter from pinned archives. No pip or installed packages."""
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile
import json, sys

here = Path(__file__).resolve().parent
deps = json.loads((here/'dependencies.json').read_text())
lock = here.parent/'Backend'/'runtime-lock.json'

def checked(folder, key):
    dep = deps[key]
    path = folder/dep['file']
    if sha256(path.read_bytes()).hexdigest() != dep['sha256']:
        raise ValueError(dep['file'])
    return path

def unpack(deps_dir, folder, cap='capstone'):
    folder.mkdir(parents=True, exist_ok=False)
    with ZipFile(checked(deps_dir, 'python')) as z:
        for f in z.namelist():
            if f not in ('pythonw.exe', 'python.cat', 'python312._pth'):
                z.extract(f, folder)
    # No site processing, user directories, working directory or environment search.
    (folder/'python312._pth').write_bytes(b'python312.zip\n.\npackages\n..\\toolkit\n')
    with ZipFile(checked(deps_dir, cap)) as z:
        z.extractall(folder/'packages')
    return {p.relative_to(folder).as_posix():sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.rglob('*')) if p.is_file()}

if __name__ == '__main__':
    mode, source, dest = sys.argv[1:]
    files = unpack(Path(source), Path(dest), 'negativeOnly' if mode=='negative' else 'capstone')
    if mode == 'lock':
        with lock.open('x', newline='\n') as f:
            json.dump(files, f, indent=2)
            f.write('\n')
    elif mode != 'negative' and files != json.loads(lock.read_bytes()):
        raise ValueError("runtime lock mismatch")
    print(mode, len(files))
