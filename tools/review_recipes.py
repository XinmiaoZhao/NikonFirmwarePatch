#!/usr/bin/env python3
"""Generate maintainer candidate recipes; independently validate before release."""
import argparse
import itertools
import re
import json
from pathlib import Path
import sys
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from z8prores.package import Package,require_official_input
from features import FEATURES,compose

def format_catalog(catalog):
    # Keep range records readable and wrap profile index lists in groups of 16.
    def wrap(match):
        numbers = re.findall(r'\d+',match[1])
        return '"patches": [\n'+',\n'.join('        '+', '.join(numbers[i:i+16])
                                          for i in range(0,len(numbers),16))+'\n      ]'
    return re.sub(r'"patches": \[([\s\d,]+)\]', wrap, json.dumps(catalog,indent=2))+'\n'


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--stock',type=Path,required=True)
    ap.add_argument('--output',type=Path,required=True,help='New directory for combinations.json and patch-windows.json')
    a=ap.parse_args()
    raw=a.stock.read_bytes();require_official_input(raw);package=Package(raw)
    profiles={}
    # Keep the original combinations and their patch indices first.
    combos = itertools.product((False,True),repeat=len(FEATURES))
    for bits in sorted(combos, key=lambda bits: bits[-1]):
        names=[f for f,on in zip(FEATURES,bits) if on]
        if not names:continue
        _,detail,rows=compose(package.eg,names,check_recipe=False)
        key='+'.join(names)
        identity_bits = bits if bits[-1] else bits[:-1]
        profiles[key]=dict(id='z8-c311-v050-'+''.join('1' if b else '0' for b in identity_bits),features=names,patches=rows)
        print(key,len(rows),flush=True)
    catalog=[];lookup={}
    for profile in profiles.values():
        ids=[]
        for row in profile['patches']:
            key=json.dumps(row,sort_keys=True)
            if key not in lookup:lookup[key]=len(catalog);catalog.append(row)
            ids.append(lookup[key])
        profile['patches']=ids
    a.output.mkdir(parents=True)
    with (a.output/'combinations.json').open('x', encoding='utf-8', newline='\n') as f:
        f.write(format_catalog(dict(schema=3,scope='Pinned C3.11 feature-byte recipes; independent validation and camera coverage are documented separately.',profiles=profiles)))
    with (a.output/'patch-windows.json').open('x', encoding='utf-8', newline='\n') as f:
        f.write(json.dumps(dict(schema=1,scope='Reviewed C3.11 firmware patch windows shared by feature recipes.',patches=catalog),indent=2)+'\n')

if __name__=='__main__':main()
