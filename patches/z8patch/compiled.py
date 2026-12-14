"""Compile original patch source or read its matching reviewed Release bytes.

No compiler fallback, downloads, firmware reads or writes to the repository.
"""
import json
from pathlib import Path
import struct
import subprocess
import tempfile
from patches.z8prores.package import require, sha
from .linker import link

ROOT = Path(__file__).resolve().parents[2]
FLAGS = ['--target=aarch64-none-elf','-O2','-ffreestanding','-fno-builtin','-fno-stack-protector',
         '-fno-unwind-tables','-fno-asynchronous-unwind-tables','-mgeneral-regs-only','-mstrict-align',
         '-Wall','-Wextra','-Werror']
SPECS = {
    'precapture': dict(source='patches/z8precapture/firmware.c', flags=FLAGS, cave=0x409F0000, limit=0x40A00000, entry='precapture_history_entry'),
    'pixelshift': dict(source='patches/z8pixelshift/src/ps8.c', flags=FLAGS+['-DPS11_REVIEW_LAYOUT=0x409ec800ull'], cave=0x40990000, limit=0x409D8000, entry='psm_menu_action'),
    'pixelshift-af': dict(source='patches/z8pixelshift/src/af_unit.c', flags=[f for f in FLAGS if f!='-mgeneral-regs-only']+['-ffp-contract=off'], cave=0x409D8000, limit=0x409DA000, entry='ps8_af_one_batch'),
    'opengate': dict(source='patches/z8opengate/src/d10_hooks.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp','-DFULL_OUTPUT=1','-DWITH_Q3=1','-DQ3_STASH_RAM=0xa0ff50000','-DQ3_FINE_TABLE=0x40953000','-DQ3_BASIC_TABLE=0x409533f0','-DOG_TIER_DELTA=0x4000']),
}
SPECS.update({
    'anamorphic':dict(source='patches/z8anamorphic/src/hooks.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'],asm_base=0x40970000,limit=0x40974000,folder='patches/z8anamorphic'),
    'h265':dict(source='patches/z8h265/src/hooks.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'],asm_base=0x40A10000,limit=0x40A12000,folder='patches/z8h265'),
    'log':dict(source='patches/z8log/src/hooks.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'],asm_base=0x40B00000,limit=0x40B08000,folder='patches/z8log'),
    'quality':dict(source='patches/z8quality/src/hooks.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'],asm_base=0x40A41000,limit=0x40A50000,folder='patches/z8quality'),
    'shared':dict(source='patches/z8patch/src/shared.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'],asm_base=0x40980000,limit=0x40980F00,folder='patches/z8patch/src'),
    'framing-fixes':dict(source='patches/z8opengate/fixes/hooks.S', flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'],asm_base=0x40968000,limit=0x4096F000,folder='patches/z8opengate/fixes'),
})


for _name, _folder, _base, _limit in (
    ('about','patches/z8patch/about',0x40BA0000,0x40BA0100),
    ('precapture-menu','patches/z8precapture/menu',0x409FF000,0x40A00000),
    ('heif-icc','patches/z8heif/icc',0x40B71D00,0x40B72000),
    ('heif-format','patches/z8heif/format',0x40B70000,0x40B718D0),
    ('heif-capture','patches/z8heif/capture',0x40B718D0,0x40B71950),
    ('heif-movie','patches/z8heif/movie',0x40B71A20,0x40B71B00),
    ('heif-drive','patches/z8heif/drive',0x40B71B00,0x40B71D00),
    ('area-thumbnail','patches/z8area/thumbnail',0x40B91200,0x40B91400),
    ('area-quick','patches/z8area/quick',0x40B91800,0x40B92000),
    ('heif-srgb','patches/z8heif/srgb',0x40B71950,0x40B71A00),
    ('heif-retouch','patches/z8heif/retouch',0x40B72000,0x40B74000),
    ('area-sizes','patches/z8area/sizes',0x40B82000,0x40B84000),
    ('area-formula','patches/z8area/formula',0x40B7D800,0x40B7E000),
    ('area-rawfx','patches/z8area/rawfx',0x40B98000,0x40B9A000),
    ('area-marks','patches/z8area/marks',0x40B9C000,0x40B9D000),
    ('area-c120','patches/z8area/c120',0x40B9F020,0x40B9F7C0),
    ('area-hlg-develop','patches/z8area/hlg_develop',0x40B9A400,0x40B9AF80),
    ('area-overlay','patches/z8area/overlay',0x40B9B000,0x40B9BF80),
    ('area-retouch','patches/z8area/retouch',0x40B9D000,0x40BA0000),
):
    SPECS[_name] = dict(source=_folder+'/hooks.S',folder=_folder,asm_base=_base,limit=_limit,
                        flags=['-target','aarch64-none-elf','-x','assembler-with-cpp'])


def source_files(name):
    if 'folder' in SPECS[name]:
        folder=ROOT/SPECS[name]['folder']
        return {p.relative_to(ROOT).as_posix():sha(p.read_bytes()) for p in sorted(folder.rglob('*'))
                if p.is_file() and p.suffix in ('.py','.S','.json','.png')}
    folder = ROOT/('patches/z8precapture' if name=='precapture' else 'patches/z8opengate/src' if name=='opengate' else 'patches/z8pixelshift/src')
    return {p.relative_to(ROOT).as_posix():sha(p.read_bytes()) for p in sorted(folder.iterdir()) if p.suffix in ('.c','.h','.inc','.S')}



def compile_unit(name, compiler='clang'):
    """Maintainer primitive; callers must compare output against a reviewed recipe."""
    spec = dict(SPECS[name])
    if name=='log':
        from patches.z8log.patcher import asm_defines
        spec['flags']=[*spec['flags'],*[f'-D{k}={v:#x}' for k,v in sorted(asm_defines().items())]]
    with tempfile.TemporaryDirectory(prefix='nikon-patch-compile-') as folder:
        obj = Path(folder)/'patch.o'
        cmd = [compiler,*spec['flags'],'-c',str(ROOT/spec['source']),'-o',str(obj)]
        result = subprocess.run(cmd, capture_output=True, text=True)
        require(result.returncode==0, 'Compiler failed: '+result.stderr[-5000:])
        if 'asm_base' in spec:
            from .asm import link_elf
            code, entries, relocations=link_elf(obj.read_bytes(),spec['asm_base'])
            require(spec['asm_base']+len(code)<=spec['limit'],'Assembly exceeds its reserved area')
            symbols={k:dict(va=hex(v),bytes=0) for k,v in entries.items()}
        elif name=='opengate':
            from patches.z8opengate.linker import link_elf
            raw, entries, relocations = link_elf(obj.read_bytes())
            code = bytearray(raw)
            offset = 0x40960CBC-0x40960000
            require(code[offset:offset+4]==bytes.fromhex('1f1100b9'), 'D9 display seam differs')
            target = entries['og_leave_display_hook']
            struct.pack_into('<I', code, offset, 0x94000000 | (((target-0x40960CBC)//4)&0x3FFFFFF))
            code = bytes(code)
            require(len(code)<0xF000, 'Open-gate code reaches private state')
            symbols = {k:dict(va=hex(v),bytes=0) for k,v in entries.items()}
        else:
            code, sections, symbols, relocations = link(obj.read_bytes(), spec['cave'], spec['limit'], spec['entry'])
    return code, dict(bytes=len(code),sha256=sha(code),symbols=symbols,source_sha256=source_files(name),
                      compiler=subprocess.check_output([compiler,'--version'],text=True).splitlines()[0],
                      flags=spec['flags'],resource='resources/'+name+'.bin')


def load(name, code_source='prebuilt', compiler='clang'):
    profile = json.loads((ROOT/'resources/compiled.json').read_text())['units'][name]
    require(source_files(name)==profile['source_sha256'], 'Compiled patch source does not match the reviewed recipe: '+name)
    if code_source=='source':
        code, observed = compile_unit(name, compiler)
        require(observed['symbols']==profile['symbols'], 'Compiled symbols differ: '+name)
    else:
        require(code_source=='prebuilt', 'Select prebuilt or source code')
        path = ROOT/profile['resource']
        require(path.is_file(), 'Precompiled patch missing: '+profile['resource']+'; extract the complete matching Release toolkit or explicitly select --code-source source')
        require(path.stat().st_size==profile['bytes'], 'Precompiled patch size differs: '+name)
        code = path.read_bytes()
    require(len(code)==profile['bytes'] and sha(code)==profile['sha256'], 'Patch code differs from the reviewed recipe: '+name)
    return code, profile
