#!/usr/bin/env python3
"""Check index content without printing potential credential values."""
import argparse
import hashlib
import pathlib
import re
import subprocess
import sys
import zlib

MAX_BYTES = 512 * 1024
RECIPE, RECIPE_MAX_BYTES = 'resources/combinations.json', 1024 * 1024   # generated recipe; user decision 2026-11-23
SCREENSHOTS = {
    'docs/images/prores-quality-options.png',
    'docs/images/log-settings.png',
    'docs/images/h265-bitrate.png',
    'docs/images/desqueeze-options.png',
    'docs/images/video-menu-values.png',
    'docs/images/prores-quality-value.png',
    'docs/images/pixelshift-groups.png',
    'docs/images/nraw-quality-tiers.png',
    'docs/images/opengate-frame-rates.png',
    'docs/images/video-file-type-nraw32.png',
    'docs/images/sdr-heif-format.png',
    'docs/images/tone-mode-heif.png',
    'docs/images/image-area-crops.png',
    'docs/images/photo-menu-values.png',
}
SCREENSHOTS.update({
    'patches/z8area/icons/0-7100_menu_36x36_2.39x1.png',
    'patches/z8area/icons/1-7101_menu_36x36_XPan.png',
    'patches/z8area/icons/2-7102_lv_36x32_2.39x1.png',
    'patches/z8area/icons/3-7103_lv_36x32_XPan.png',
    'patches/z8area/icons/4-7104_pb_28x28_2.39x1.png',
    'patches/z8area/icons/5-7105_pb_28x28_XPan.png',
    'patches/z8area/icons/6-7116_pb_28x28_uncropped_DX.png',
    'patches/z8area/icons/7-7117_pb_28x28_uncropped_4x3.png',
    'patches/z8area/icons/8-7118_pb_28x28_uncropped_2.39.png',
    'patches/z8area/icons/9-7119_pb_28x28_uncropped_16x9.png',
    'patches/z8area/icons/10-711a_pb_28x28_uncropped_XPan.png',
    'patches/z8area/icons/11-711b_pb_28x28_uncropped_1x1.png',
    'patches/z8area/icons/12-711c_menu_36x36_uncropped_DX.png',
    'patches/z8area/icons/13-711d_menu_36x36_uncropped_4x3.png',
    'patches/z8area/icons/14-711e_menu_36x36_uncropped_2.39.png',
    'patches/z8area/icons/15-711f_menu_36x36_uncropped_16x9.png',
    'patches/z8area/icons/16-7120_menu_36x36_uncropped_XPan.png',
    'patches/z8area/icons/17-7121_menu_36x36_uncropped_1x1.png',
    'patches/z8area/icons/18-7122_lv_36x32_uncropped_DX.png',
    'patches/z8area/icons/19-7123_lv_36x32_uncropped_4x3.png',
    'patches/z8area/icons/20-7124_lv_36x32_uncropped_2.39.png',
    'patches/z8area/icons/21-7125_lv_36x32_uncropped_16x9.png',
    'patches/z8area/icons/22-7126_lv_36x32_uncropped_XPan.png',
    'patches/z8area/icons/23-7127_lv_36x32_uncropped_1x1.png',
    'patches/z8area/icons/24-7128_f2_72x36_uncropped_DX.png',
    'patches/z8area/icons/25-7129_f2_72x36_uncropped_4x3.png',
    'patches/z8area/icons/26-712a_f2_72x36_uncropped_2.39.png',
    'patches/z8area/icons/27-712b_f2_72x36_uncropped_16x9.png',
    'patches/z8area/icons/28-712c_f2_72x36_uncropped_XPan.png',
    'patches/z8area/icons/29-712d_f2_72x36_uncropped_1x1.png',
    'patches/z8area/icons/new/059f_43.png',
    'patches/z8area/icons/new/05a0_43.png',
    'patches/z8area/icons/new/084a_43.png',
    'patches/z8area/icons/new/0d22_43.png',
    'patches/z8area/icons/new/13c8_43.png',
})
# Reviewed small UI source assets, not firmware inputs.
SCREENSHOTS.update({'patches/z8opengate/icons/og32_menu.png', 'patches/z8opengate/icons/og32_lv_solid.png', 'patches/z8opengate/icons/og32_lv_outline.png',
                    'patches/z8opengate/icons/og32_blank.png'})
SCREENSHOTS.update({'patches/z8log/icons/slog3_fill.png', 'patches/z8quality/icons/fill_0a5e.png', 'patches/z8quality/icons/menu_1289.png', 'patches/z8log/icons/slog3_outline.png', 'patches/z8quality/icons/outline_0769.png', 'patches/z8quality/icons/fill_0a5b.png', 'patches/z8quality/icons/fill_0a5c.png', 'patches/z8quality/icons/fill_0a5d.png', 'patches/z8log/icons/log3g10_fill.png', 'patches/z8quality/icons/menu_1288.png', 'patches/z8quality/icons/outline_0aa1.png', 'patches/z8quality/icons/outline_0a9e.png', 'patches/z8quality/icons/menu_1285.png', 'patches/z8quality/icons/menu_1286.png', 'patches/z8quality/icons/menu_10f4.png', 'patches/z8quality/icons/outline_0765.png', 'patches/z8quality/icons/menu_1287.png', 'patches/z8quality/icons/outline_0a9f.png', 'patches/z8quality/icons/fill_0a5f.png', 'patches/z8log/icons/log3g10_outline.png', 'patches/z8quality/icons/menu_10f0.png', 'patches/z8quality/icons/menu_10f2.png', 'patches/z8quality/icons/outline_0a9d.png', 'patches/z8quality/icons/outline_0aa0.png', 'patches/z8quality/icons/outline_0761.png'})


SCREENSHOTS.update({'docs/images/log-slog3-errors.png', 'docs/images/log-slog3-chromaticity.png', 'docs/images/log-slog3-errors-zh.png', 'docs/images/log-rwg-conditions-zh.png', 'docs/images/log-rwg-conditions.png', 'docs/images/log-colour-spaces-zh.png', 'docs/images/log-rwg-prediction.png', 'docs/images/log-colour-spaces.png', 'docs/images/log-slog3-chromaticity-zh.png', 'docs/images/log-rwg-prediction-zh.png'})
# Mac app window captures in docs/macos-app.md (release build, light appearance).
SCREENSHOTS.update({'docs/images/macos-app-main-zh.png', 'docs/images/macos-app-main-en.png', 'docs/images/macos-app-risk-zh.png', 'docs/images/macos-app-risk-en.png', 'docs/images/macos-app-result-zh.png', 'docs/images/macos-app-result-en.png', 'docs/images/macos-app-settings-zh.png', 'docs/images/macos-app-settings-en.png'})

SCREENSHOTS.update({'docs/images/log-measured-conditions.png', 'docs/images/log-slog3-revised-codes-zh.png', 'docs/images/log-measured-distribution.png', 'docs/images/log-measured-conditions-zh.png', 'docs/images/log-measured-chromaticity-zh.png', 'docs/images/log-measured-chromaticity.png', 'docs/images/log-slog3-revised-codes.png', 'docs/images/log-measured-distribution-zh.png'})

SCREENSHOTS.update({
    'docs/images/log-camera-xy-zh.png',
    'docs/images/log-camera-xy.png',
    'docs/images/log-camera-de-cdf-zh.png',
    'docs/images/log-camera-de-cdf.png',
    'docs/images/log-camera-xy-log3g10-zh.png',
    'docs/images/log-camera-xy-log3g10.png',
    'docs/images/log-camera-xy-slog3-zh.png',
    'docs/images/log-camera-xy-slog3.png',
    'docs/images/log-control-xy-log3g10-zh.png',
    'docs/images/log-control-xy-log3g10.png',
    'docs/images/log-control-xy-slog3-zh.png',
    'docs/images/log-control-xy-slog3.png',
    'docs/images/log-control-errors-zh.png',
    'docs/images/log-control-errors.png',
    'docs/images/log-control-xy-zh.png',
    'docs/images/log-control-xy.png',
})

# Exact public colour-transform asset; never a general exemption for .cube inputs.
PUBLIC_LUT = "luts/RWG_Log3G10_F_v1_65.cube"
PUBLIC_LUT_SHA = "2862a0c6ee17f73d9e83fcee04a706413742b00d53bc538d224a6a70bb3f93da"

# Windows application icon resources. Only the reviewed streams qualify.
WPF_ICONS = {
    "windows/Builder/Assets/Z8.ico": "2edb7284e9e3e0629ee26c4ac313fdadd7bf9e328cc5a52705a9b62890733846",
    "windows/Builder/Assets/Z8.png": "52223a652f0655141b4306c52734cdb8c0b56379a98fa3c9d0171feeeea90024"
}

def plain_png(data):
    """Accept small screenshots with valid chunks and no embedded metadata."""
    if not data.startswith(b'\x89PNG\r\n\x1a\n'):
        return False
    at, chunks = 8, []
    while at + 12 <= len(data):
        n = int.from_bytes(data[at:at+4], 'big')
        kind = data[at+4:at+8]
        if kind not in (b'IHDR', b'IDAT', b'IEND') or at + n + 12 > len(data):
            return False
        payload = data[at+8:at+8+n]
        stored = int.from_bytes(data[at+8+n:at+12+n], 'big')
        if zlib.crc32(kind + payload) & 0xffffffff != stored:
            return False
        if kind == b'IHDR':
            if chunks or n != 13 or not all(0 < int.from_bytes(payload[k:k+4], 'big') <= 4096 for k in (0, 4)):
                return False
        chunks.append(kind)
        at += n + 12
        if kind == b'IEND':
            return n == 0 and at == len(data) and chunks[0] == b'IHDR' and b'IDAT' in chunks
    return False


BLOCKED_SUFFIXES = {
    '.bin', '.payload', '.bi', '.elf', '.dtb', '.img', '.iso', '.dmg',
    '.zip', '.tar', '.tgz', '.7z', '.cube', '.dylib', '.so', '.dll', '.a',
    '.o', '.class', '.nef', '.dng', '.dmp', '.cfg', '.mov', '.mp4', '.nev', '.r3d', '.rmd', '.exr', '.mxf', '.avi', '.wav',
    '.yuv', '.rgb', '.npz', '.npy', '.gpr', '.gzf', '.idb', '.i64', '.pem', '.key',
}
BLOCKED_PARTS = {
    'vendor', '.runtime', 'ghidra_work', '.ghidra', '.venv', 'venv',
    'node_modules', '__pycache__', '.aws', '.ssh', 'frames', 'cache', 'local_data', '.codex', '.agents',
}
SECRET_PATTERNS = [
    re.compile(rb'-----BEGIN (?:RSA |OPENSSH |EC |DSA )?PRIVATE KEY-----'),
    re.compile(rb'\bgh[pousr]_[A-Za-z0-9]{30,}\b'),
    re.compile(rb'\bgithub_pat_[A-Za-z0-9_]{50,}\b'),
    re.compile(rb'\b(?:AKIA|ASIA)[A-Z0-9]{16}\b'),
    re.compile(rb'\bsk-(?:proj-)?[A-Za-z0-9_-]{30,}\b'),
    re.compile(rb'\bolp_[A-Za-z0-9]{25,}\b'),
]
EXECUTABLE_MAGIC = (b'\x7fELF', b'\xcf\xfa\xed\xfe', b'\xce\xfa\xed\xfe',
                    b'\xfe\xed\xfa\xcf', b'\xfe\xed\xfa\xce', b'\xca\xfe\xba\xbe')


def git(*args, data=None):
    return subprocess.run(['git', *args], input=data, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, check=True).stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--staged', action='store_true')
    group.add_argument('--all', action='store_true')
    args = parser.parse_args()
    command = ('ls-files', '-z', '--cached') if args.all else (
        'diff', '--cached', '--name-only', '--diff-filter=ACMR', '-z')
    names = sorted(set(filter(None, git(*command).split(b'\0'))))
    if any(b'\n' in name or b'\r' in name for name in names):
        raise ValueError('Newline-containing filenames are not supported')
    raw = git('cat-file', '--batch', data=b''.join(b':'+name+b'\n' for name in names)) if names else b''
    position = 0
    total = 0
    issues = []
    largest = ('', 0)
    for name in names:
        end = raw.index(b'\n', position)
        header = raw[position:end].rsplit(b' ', 2)
        if len(header) != 3 or header[1] != b'blob':
            raise ValueError('Unexpected index object: '+name.decode('utf-8', 'replace'))
        size = int(header[2])
        content = raw[end+1:end+1+size]
        if len(content) != size or raw[end+1+size:end+2+size] != b'\n':
            raise ValueError('Truncated Git object stream')
        position = end+2+size
        path = name.decode('utf-8', 'strict')
        item = pathlib.PurePosixPath(path)
        total += size
        if size > largest[1]:
            largest = (path, size)
        blocked = item.suffix.lower() in BLOCKED_SUFFIXES or any(p in BLOCKED_PARTS for p in item.parts)
        blocked |= item.name in {'.DS_Store', '.env', 'credentials.json', 'secrets.json'}
        blocked |= item.name.startswith('.env.') and item.name != '.env.example'
        public_lut = path == PUBLIC_LUT and hashlib.sha256(content).hexdigest() == PUBLIC_LUT_SHA
        if public_lut:
            blocked = False
        if blocked:
            issues.append((path, 'excluded input, private record, or runtime path'))
        limit = 8 * 1024 * 1024 if public_lut else RECIPE_MAX_BYTES if path == RECIPE else MAX_BYTES
        if size > limit:
            issues.append((path, f'file exceeds the {limit // 1024} KiB source-resource limit'))
        screenshot = path in SCREENSHOTS and plain_png(content)
        if path in SCREENSHOTS and not screenshot:
            issues.append((path, 'invalid screenshot or embedded PNG metadata'))
        app_icon = path in WPF_ICONS and hashlib.sha256(content).hexdigest() == WPF_ICONS[path]
        if path in WPF_ICONS and not app_icon:
            issues.append((path, 'Windows application icon differs from the reviewed resource'))
        if not screenshot and not app_icon:
            try:
                content.decode('utf-8')
            except UnicodeDecodeError:
                issues.append((path, 'only reviewed PNG figures, screenshots and UI assets may contain binary content'))
            if b'\0' in content:
                issues.append((path, 'NUL bytes suggest binary content'))
        if content.startswith(EXECUTABLE_MAGIC):
            issues.append((path, 'compiled executable magic'))
        for pattern in SECRET_PATTERNS:
            match = pattern.search(content)
            if match:
                line = content.count(b'\n', 0, match.start())+1
                issues.append((path, f'possible credential at line {line} (value withheld)'))
    if position != len(raw):
        raise ValueError('Unconsumed Git object data')
    for path, reason in issues:
        print(f'{path}: {reason}', file=sys.stderr)
    print(f'Checked {len(names)} indexed files, {total/1024**2:.2f} MiB; issues: {len(issues)}.')
    if largest[0]:
        print(f'Largest: {largest[0]} ({largest[1]/1024**2:.2f} MiB).')
    return 1 if issues else 0


if __name__ == '__main__':
    raise SystemExit(main())
