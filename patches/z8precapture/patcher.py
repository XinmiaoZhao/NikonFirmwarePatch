"""Pre-capture HN11 public adapter (HN13: DX; C60, C120; 0721: DX RAW from the full readout): feature windows only;
no identity or loader edits."""
import re
import struct
from pathlib import Path
from patches.z8prores.package import require
BASE=0x40160000
SOURCE=Path(__file__).resolve().parent/'firmware.c'


def capture_modes():
    """Build summary per pre-capture mode, read from firmware.c: the most pre-release frames one full press may drain
    (history_max) and the image areas a NEF is written for (C60's readout is DX; C120 writes FX only)."""
    text = SOURCE.read_text()
    define = lambda name: int(re.search(r'^#define %s (\d+)u\b' % name, text, re.M).group(1))
    require('static u32 history_max(u32 mode) { return mode==MODE_C120?HISTORY_MAX_C120:mode==MODE_C60?HISTORY_MAX_C60:'
            'HISTORY_MAX; }' in text, 'Pre-capture history_max changed: update the build summary')
    require('if(mode==MODE_C120 && LOAD32(m+0x26c)!=0) return;' in text, 'Pre-capture C120 area rule changed')
    require('static int hn_mode(u32 mode) { return mode==6 || mode==3 || mode==MODE_C60 || mode==MODE_C120; }' in text,
            'Pre-capture modes changed')
    base, c60, c120 = define('HISTORY_MAX'), define('HISTORY_MAX_C60'), define('HISTORY_MAX_C120')
    return dict(C15=dict(history_ceiling=base, areas=['FX', 'DX']), C30=dict(history_ceiling=base, areas=['FX', 'DX']),
                C60=dict(history_ceiling=c60, areas=['DX']), C120=dict(history_ceiling=c120, areas=['FX']))

def edits(code, symbols):
    entries = {k: int(v['va'], 16) for k, v in symbols.items()}

    def branch(at, to, tail=False):
        d = to-at
        require(d % 4 == 0 and -(1 << 27) <= d < (1 << 27), 'Branch target out of range')
        return struct.pack('<I', (0x14000000 if tail else 0x94000000) | ((d // 4) & 0x3ffffff))

    def bl(at, to):
        return branch(at, to)

    values = {
        0xe0fe90: bl(0x40f6fe90, entries['precapture_history_entry']),
        0xd4915c: bytes.fromhex('e00317aa') + bl(0x40ea9160, entries['precapture_tdec_release']) + bytes.fromhex('1f2003d5'),
        0xd43638: bl(0x40ea3638, entries['precapture_write_file']),
        0xd4eb60: bl(0x40eaeb60, entries['precapture_main_rc']),
        0xe0ff38: bl(0x40f6ff38, entries['precapture_current_entry']),
        0xee8e1c: bl(0x41048e1c, entries['precapture_y_size_entry']),
        0xd49fac: bl(0x40ea9fac, entries['precapture_y_alloc_entry']),
        0xd4eeec: bl(0x40eaeeec, entries['precapture_main_step']),
        0xd4ef10: bl(0x40eaef10, entries['precapture_main_step']),
        # E request table 0xa02a24fc0 by HSFC mode 3..6 (C30, C120, C60, C15), each the stock request + the record's
        # 512 bytes: C30/C15 0x1082400, C120 0x41f080 (one pool unit either way), C60 0x70c000 (HN23). One 16-byte edit.
        0x4d2ffc0: struct.pack('<4I', 0x1082600, 0x41f280, 0x70c200, 0x1082600),
        0x890000: code,
    }
    # HN13's hook Z at 0x41059c60 is gone: the HSFC mode normaliser is stock, so C30 DX reads the full frame again.
    for at, entry in (
        (0x40e99798, 'precapture_tenc_config'),
        (0x4104df14, 'precapture_e_alloc'),
        (0x40e997c8, 'precapture_e_size'),
        (0x40f98c4c, 'precapture_e_size'),
        (0x40f9a0b4, 'precapture_e_size'),
        (0x40ea9048, 'precapture_tdec_sel_entry'),
        (0x403acce8, 'precapture_gui_mode'),
        (0x40f96c90, 'precapture_ready_margin'),
        (0x40d49044, 'precapture_ui_mode'),
        (0x40d424f0, 'precapture_ui_mode'),
    ):
        values[at - 0x40160000] = bl(at, entries[entry])
    for at in (0x40ec4640, 0x40ec6a8c, 0x40f24e08, 0x41014b1c, 0x410e71f8):
        values[at - 0x40160000] = branch(at, entries['precapture_cap_update'], tail=at == 0x40ec4640)
    # 0721: C15/C30 DX record a DX RAW from the full readout (hooks DK, DP, DS, DE, DB, DO and M's lifecycle), each with
    # the stock instruction it replaces (checked against the stock EG by the build).
    stock = {}
    for at, entry, old in (
        (0x40f88a68, 'precapture_dx_capture', '24770394'),         # bl 0x410666f8, capture selector
        (0x41063ce4, 'precapture_dx_profile_entry', 'dfd7ff97'),   # bl 0x41059c60, profile normaliser
        (0x40e8dd14, 'precapture_dx_source_entry', 'c03a0794'),    # bl 0x4105c814, encoder source
        (0x4104df38, 'precapture_dx_e_desc', 'b43a0094'),          # bl 0x4105ca08, E descriptor
        (0x4105bce0, 'precapture_dx_out_entry', '862a0094'),       # bl 0x410666f8, B
        (0x4105d40c, 'precapture_dx_out_entry', 'bb240094'),       # bl 0x410666f8, work image
        (0x4105d664, 'precapture_dx_out_entry', '25240094'),       # bl 0x410666f8, work image
        (0x4105dba8, 'precapture_dx_out_entry', 'd4220094'),       # bl 0x410666f8, main JPEG
        (0x40f6f9e8, 'precapture_dx_bind_entry', '60f244f9'),      # ldr x0,[x19,#0x9e0], replayed by the stub
        (0x41047448, 'precapture_dx_clear', 'becd0894'),           # bl 0x4127ab40, M allocation
        (0x41047710, 'precapture_dx_clear', '0ccd0894'),           # bl 0x4127ab40, M reset
        (0x4104762c, 'precapture_dx_copy', 'b5cc0894'),            # bl 0x4127a900, M copy
    ):
        values[at - 0x40160000] = bl(at, entries[entry])
        stock[at - 0x40160000] = bytes.fromhex(old)
    # C120 size labels, playback (hooks PN, PM): a C120 RAW-only NEF shows S, not L.
    for at, entry, old in (
        (0x40797218, 'precapture_pb_nef_size', '85790094'),        # bl 0x407b582c, NEF size of the quality text
        (0x40797058, 'precapture_pb_main_size', 'd5790094'),       # bl 0x407b57ac, main size of the size class
    ):
        values[at - 0x40160000] = bl(at, entries[entry])
        stock[at - 0x40160000] = bytes.fromhex(old)
    values[0x4104778c - 0x40160000] = branch(0x4104778c, entries['precapture_dx_free_entry'], tail=True)
    stock[0x4104778c - 0x40160000] = bytes.fromhex('084d83d2')  # mov x8,#0x1a68, replayed by the stub
    # These are callback pointers in the initialized-data image, not AArch64 branches.
    callbacks = {93: 'precapture_display_mode', 112: 'precapture_quality_code',
                 113: 'precapture_quality_code', 114: 'precapture_ordinary_code',
                 115: 'precapture_ordinary_code', 116: 'precapture_quality_star',
                 117: 'precapture_ordinary_star', 129: 'precapture_display_mode',
                 130: 'precapture_display_mode',
                 118: 'precapture_quality_size',   # C120 size labels, live view (hook QS)
                 120: 'precapture_raw_size'}       # C120 size labels, live view RAW only (hook QR)
    for index, entry in callbacks.items():
        at = 0x4b13000 + 0xa0295c558 + 0x68 * index + 0x30 - 0xa02808000
        values[at] = struct.pack('<Q', entries[entry])
    stock[0x4b13000 + 0xa0295c558 + 0x68 * 118 + 0x30 - 0xa02808000] = struct.pack('<Q', 0x406a8afc)  # record 118's callback
    stock[0x4b13000 + 0xa0295c558 + 0x68 * 120 + 0x30 - 0xa02808000] = struct.pack('<Q', 0x406a8b28)  # record 120's callback
    values[0x704938] = bl(0x40864938,entries['precapture_expand'])
    values[0x7103E4] = bl(0x408703E4,entries['precapture_dcf_item'])
    ids=entries['precapture_dcf_ids']
    require(0x409F0000<=ids<0x40A00000 and ids%4==0,'Pre-capture subscription table')
    require(code[ids-0x409F0000:ids-0x409F0000+36]==struct.pack('<9I',0x601,0x2000688,0x6000689,0x200172A,0x2000600,0x6000604,0x6000608,0x6000605,0x6000606),'Pre-capture subscription contents')
    values[0x70E908]=struct.pack('<I',0xD2800002|((ids&65535)<<5))
    values[0x70E918]=struct.pack('<I',0xF2A00002|((ids>>16)<<5))
    values[0x70E94C]=struct.pack('<I',0x52800003|(9<<5))
    return [dict(offset=at,new=raw,purpose='pre-capture code' if at==0x890000 else 'pre-capture hook/data '+hex(at),
                 expect=stock.get(at)) for at,raw in sorted(values.items())]
