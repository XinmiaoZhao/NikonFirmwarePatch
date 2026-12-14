"""Validate a separately supplied release archive and generate WPF build constants."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import re
import sys
import zipfile
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.check_release import MANIFEST, check_release


def bind(archive, commit, expected_sha, output):
    if not re.fullmatch('[0-9a-f]{40}', commit) or not re.fullmatch('[0-9a-f]{64}', expected_sha):
        raise ValueError('Expected a full source commit and toolkit SHA-256')
    if sha256(archive.read_bytes()).hexdigest() != expected_sha:
        raise ValueError('Toolkit digest mismatch')
    result = check_release(archive, commit)
    version = ElementTree.parse(ROOT / 'windows/Builder/Builder.csproj').findtext('./PropertyGroup/Version')
    tag = 'v' + version
    prefix = 'NikonFirmwarePatch-' + tag
    if result['tag'] != tag or archive.name != prefix + '-toolkit.zip' or result['archive_sha256'] != expected_sha:
        raise ValueError('The Windows project and toolkit must use the same release')
    with zipfile.ZipFile(archive) as package:
        manifest = package.read(prefix + '/' + MANIFEST)
    doc = json.loads(manifest)
    binding = dict(tag=tag, commit=commit, manifest=sha256(manifest).hexdigest(),
                   catalog=doc['files']['resources/gui-catalog.json']['sha256'],
                   file=archive.name, zip=expected_sha, files=len(doc['files']),
                   units=len(doc['compiled_units']))
    lines = ['// Generated from a verified release archive.', 'namespace Z8.Backend;',
             'internal static class BuildIdentity', '{']
    for name in ('Manifest', 'Catalog', 'Commit', 'Tag'):
        lines.append(f'    internal const string {name} = "{binding[name.lower()]}";')
    lines.extend([f'    internal const int Files = {binding["files"]};', '}'])
    output.mkdir(parents=True, exist_ok=False)
    (output / 'BuildIdentity.g.cs').write_text('\n'.join(lines)+'\n', encoding='utf-8', newline='\n')
    for name, values in [('release', result), ('binding', binding)]:
        (output / (name+'.json')).write_text(json.dumps(values, indent=2)+'\n', encoding='utf-8')
    return binding


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--toolkit', type=Path, required=True)
    parser.add_argument('--commit', required=True)
    parser.add_argument('--sha256', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(bind(args.toolkit, args.commit, args.sha256, args.output), indent=2))
