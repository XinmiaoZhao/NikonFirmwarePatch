#!/usr/bin/env python3
"""All 15 feature selections and integrity failures using an external stock fixture."""
import argparse,binascii,concurrent.futures,itertools,json,os,subprocess,sys,tempfile
from pathlib import Path
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
from features import FEATURES,build,compatibility,selected_features
from patches.z8prores.package import Package,require_official_input,sha
from verify import verify_pair

def need(ok,message):
    if not ok:raise RuntimeError(message)

# One stock package per process: workers decode it once in the initializer, not per selection.
WORK={}
def load_stock(path):
    original=Path(path).read_bytes();WORK.update(original=original,pkg=Package(original))

def check_selection(names):
    """Build one selection, verify it by request and by detection, and refuse a wrong feature claim."""
    original,pkg=WORK['original'],WORK['pkg']
    eg,meta=build(pkg.eg,'00.00','t0',names)
    packet,_=pkg.replace_eg(eg,'eg2070_0000t0.bi')
    verified=verify_pair(original,packet,names,expected_version='00.00',expected_tag='t0')
    auto=verify_pair(original,packet)
    need(set(auto['features'])==set(names) and not auto['requested_features_checked'],'Automatic detection')
    need(verified['composition_contract']['about'] and meta['details']['about']['features']==names,'Missing About NFP')
    need(meta['features']==names and verified['status']=='PASS','Selection mismatch')
    rows=[dict(test='+'.join(names),result='PASS',payload_sha256=sha(eg),package_sha256=sha(packet))]
    wrong=[f for f in FEATURES if f not in names] or ['video-recording']
    try:verify_pair(original,packet,wrong)
    except (ValueError,KeyError):rows.append(dict(test='+'.join(names)+' wrong feature claim',result='REJECTED'))
    else:raise RuntimeError('Accepted negative control: '+'+'.join(names)+' wrong feature claim')
    return rows,((eg,packet) if names==list(FEATURES) else None)

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--stock',type=Path,required=True)
    ap.add_argument('--report',type=Path,required=True);ap.add_argument('--compiler',default='/usr/bin/clang')
    ap.add_argument('--jobs',type=int,default=min(6,os.cpu_count() or 1),help='selections checked in parallel; each worker peaks near 1.5 GB')
    a=ap.parse_args();need(a.jobs>=1,'--jobs must be at least 1')
    need(not a.report.exists(),'Report exists')
    original=a.stock.read_bytes();require_official_input(original);pkg=Package(original)
    rows=[];failures=[]
    def reject(name,fn):
        try:fn()
        except (ValueError,KeyError):rows.append(dict(test=name,result='REJECTED'))
        else:raise RuntimeError('Accepted negative control: '+name)
    try:
        selections=[[f for f,on in zip(FEATURES,bits) if on] for bits in itertools.product((False,True),repeat=4)][1:]
        pool=concurrent.futures.ProcessPoolExecutor(a.jobs,initializer=load_stock,initargs=(str(a.stock),)) if a.jobs>1 else None
        try:
            if pool is None:WORK.update(original=original,pkg=pkg);results=map(check_selection,selections)
            else:results=pool.map(check_selection,selections)
            # Results come back in selection order, so the report lists them as the serial loop did.
            for names,(found,full) in zip(selections,results):
                rows.extend(found);print('+'.join(names)+': PASS',flush=True)
                if full:eg,packet=full
        finally:
            if pool is not None:pool.shutdown(cancel_futures=True)
        # The last selection is all features. Source mode must give the same bytes.
        source,_=build(pkg.eg,'00.00','t0',list(FEATURES),a.compiler,'source')
        need(source==eg,'Source/prebuilt mismatch')
        rows.append(dict(test='all features source/prebuilt equivalence',result='PASS',payload_sha256=sha(source)))
        for suffix in ('j0', 'q0'):
            alt, label = build(pkg.eg,'00.00',suffix,['raw-precapture'])
            pkt,_=pkg.replace_eg(alt,'eg2070_0000'+suffix+'.bi')
            verify_pair(original,pkt,['raw-precapture'],expected_version='00.00',expected_tag=suffix)
            need(suffix.upper() in label['details']['about']['line'],'CJK tag fallback')
            del alt,pkt
        rows.append(dict(test='CJK tag fallback without changing package identity',result='PASS'))
        reject('empty selection',lambda:selected_features([]))
        reject('duplicate selection',lambda:selected_features(['raw-precapture','raw-precapture']))
        reject('unknown selection',lambda:selected_features(['unknown']))
        reject('patched input',lambda:compatibility(eg,list(FEATURES)))
        reject('wrong version',lambda:verify_pair(original,packet,list(FEATURES),expected_version='00.01',expected_tag='t0'))
        reject('wrong tag',lambda:verify_pair(original,packet,list(FEATURES),expected_version='00.00',expected_tag='t1'))
        reject('tag without version',lambda:verify_pair(original,packet,list(FEATURES),expected_tag='t0'))
        for name,at in [('About address',0xa420da),('URL font',0x30ab099),('About label',0xa42000),('About identity',0xa420ca),('About action',0xa40160+32*5+8),('About Setup entry',0x4bd5050),('unrelated data',0x2400000),('pre-capture code',0x890010),('shared strings',0x8F0010),('shared bank',0x820000),('D10 hook',0x62E150),('PS11 callback',0x4BF1670)]:
            bad=bytearray(eg);bad[at]^=1;bad[-2:]=binascii.crc_hqx(bad[:-2],0).to_bytes(2,'big')
            damaged,_=pkg.replace_eg(bytes(bad),'eg2070_0000t0.bi')
            reject('valid checksums with '+name+' changed',lambda:verify_pair(original,damaged,list(FEATURES)))
        # Exercise the structural verifier separately from the pinned hashes.
        from patches.z8patch.contract import verify_about
        from struct import unpack_from
        offset = lambda address: unpack_from('<Q',eg,address)[0]-0x40160000
        page = offset(0xa40150)
        layout = offset(page+8)
        mixed = offset(offset(0xa41850)+8)
        events = offset(offset(page+24))
        for label, at in [('header alignment',layout+68+8), ('body alignment',layout+136+8),
                          ('URL colour',layout+9*68+40), ('URL position',layout+9*68+26),
                          ('URL font class',0x30ab099), ('English URL size',0x2976c70+8+1),
                          ('Simplified Chinese URL size',0x2976c70+8*8+1),
                          ('Traditional Chinese URL size',0x2976c70+9*8+1),
                          ('shared factory font',0x2976eb0+1),
                          ('Chinese Latin size',0x29764d1), ('Chinese Latin width',0x29764da),
                          ('feature text alignment',mixed+5*68+8), ('RAW run',mixed+8*68),
                          ('feature background',mixed+5*68+48), ('title font class',0x30ab08b),
                          ('Chinese title',mixed+68), ('Chinese back button',mixed+14*68),
                          ('back button',layout+10*68), ('left return',events+2*32+24),
                          ('Setup entry',offset(0x4bd5050)+43*44+24)]:
            bad = bytearray(eg)
            bad[at] ^= 1
            reject('About structure: '+label,lambda:verify_about(pkg.eg,bad))
        with tempfile.TemporaryDirectory(prefix='nikon-combinations-') as folder:
            temp=Path(folder);out=temp/'cli'
            cmd=[sys.executable,'-B',str(ROOT/'patch.py'),str(a.stock.resolve()),'--features',*FEATURES,'--version','00.00','--tag','t0','--output',str(out)]
            r=subprocess.run(cmd,capture_output=True,text=True,env=dict(os.environ,PATH=''))
            need(r.returncode==0,r.stderr)
            got=(out/'Z_8_0000.bin').read_bytes();need(got==packet,'CLI output differs')
            need({p.name for p in out.iterdir()}=={'Z_8_0000.bin','manifest.json','SHA256SUMS.txt'},'Unexpected CLI output')
            manifest=json.loads((out/'manifest.json').read_text())
            need(not manifest['capture_control']['diagnostic_footer'] and not manifest['capture_control']['configuration_required'],'Public capture options')
            need(manifest['capture_control']['modes']=={'C15':{'history_ceiling':30,'areas':['FX','DX']},'C30':{'history_ceiling':30,'areas':['FX','DX']},
                                                         'C60':{'history_ceiling':60,'areas':['DX']},'C120':{'history_ceiling':120,'areas':['FX']}},'Pre-capture mode summary')
            r=subprocess.run(cmd,capture_output=True,text=True)
            need(r.returncode!=0 and (out/'Z_8_0000.bin').read_bytes()==got,'Existing output overwritten')
            rows.append(dict(test='CLI prebuilt with empty PATH; readback; exclusive output',result='PASS'))
            invalid=temp/'wrong.bin';invalid.write_bytes(original[:-1]+bytes([original[-1]^1]))
            cmd=[sys.executable,'-O',str(ROOT/'patch.py'),str(invalid),'--features','video-recording','--version','00.00','--output',str(temp/'rejected')]
            r=subprocess.run(cmd,capture_output=True,text=True)
            need(r.returncode!=0 and not (temp/'rejected').exists(),'Optimized Python skipped input guard')
            rows.append(dict(test='input guard under python -O; no output',result='PASS'))
    except Exception as exc:
        failures.append(str(exc));raise
    finally:
        a.report.write_text(json.dumps(dict(status='FAIL' if failures else 'PASS',scope='15 offline build/envelope checks and explicit negative controls; no camera or CPU execution',tests=rows,failures=failures,checker_sha256=sha(Path(__file__).read_bytes()),input_sha256=sha(original)),indent=2)+'\n')

if __name__=='__main__':main()
