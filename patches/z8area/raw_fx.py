"""Uncropped RAW: photo shooting menu > Image area gets a third row (after DX crop alert).

When on, every photo image area records the full FX RAW (8280 x 5520 at 0, 0). The JPEG, the previews, live
view and AF keep the chosen area, and the JPEG keeps its place in the full frame, so the NEF's CropHiSpeed
reads (area code, 8280, 5520, 8280, 5520, 0, 0) and its CropArea (MakerNote 0x0045, NEFInfo 0x000B) the full FX
area (12, 8, 8256, 5504), with which NX Studio develops the whole frame; read back, the camera puts the JPEG's frame
in its place (z8area/rawfx/hooks.S), so playback and the retouch menus keep working in the chosen area.
In playback such a group (NEF alone, NEF + JPEG, NEF + HEIF) shows the area's mark (icons_wide 7116h..711Bh) in
place of the area icon; a JPEG or HEIF left without its NEF shows the stock icon. The playback logic layer decides the
mark when it builds the UI record (padding byte +0x881); the drawing code reads only the published record.
Greyed, and without effect, in C15/C30/C60/C120. Adobe software opens such a NEF cropped as the JPEG (a camera-raw-settings crop in the
NEF's own XMP); resetting the crop shows the full frame. NEF processing and the single-picture items (Trim,
Resize, D-Lighting and the others) treat such a NEF as an FX NEF without grey maps: the whole 8256 x 5504 frame, as
stock develops a NEF whose SubIFD3 map is 0 x 0 (published pre-capture NEFs); developed in its area's frame with the
file's area-sized grey map, DX and 1:1 came out banded and dark. The multi-picture items (overlay, lighten/darken,
motion blend) take it as an FX NEF too: it pairs with FX NEFs and with other Uncropped NEFs of any area, not with the
switch-off pictures of its area, and develops at 8256 x 5504. Retouch of 4:3,
2.39 and XPan pictures uses their own preview class and expects their own preview sizes (single-picture items and
the overlay preview), and XPan pictures get the single-picture items Z8 offers for a still (stock XPan-slot files
are refused as a video-crop class). 14-bit RAW rows of the 4:3 area (7360 wide) are laid out 32-byte aligned for NEF
processing and the multi-picture items, as the develop stage reads them. The switch is bit 3 of the tagged value in DS 0x06001727,
the slot the quick picker already uses (z8area/quick keeps the bit). z8area/rawfx/hooks.S has the rules.
"""
import struct
from patches.z8patch.image import BASE, branch
from patches.z8prores.package import require
from .icons_wide import UNCROPPED_PB

UNIT_AT, UNIT_LIMIT = 0x40B98000, 0x40B9A000
MENU_AT, MENU_LIMIT = 0x40B9A000, 0x40B9A400  # followed by HLG full-size NEF development
ITEM = 0x2DE7                         # census: in no row record, no MOVZ immediate, no aligned u32 of the payload
LABEL = 3250                          # z8patch.shared STRING_IDS['photo-raw']
PAGES, PAGE = 0x4BC2C10, 1067
PAGE_REC = PAGES + 0x50 * PAGE
ROWS, EVPTR, ROW_BYTES = 0x43DD28D0, 0x43DD2928, 44
ALERT_ITEM, ALERT_LABEL, ALERT_EVENTS = 0x2D19, 0x6EB, 0x43E304E0
OK_EVENTS, STOCK_TOGGLE = (0x286, 0x28B, 0x2AE), 0x4051226C
ZH_HANS, ZH_HANT = 8, 9
TEXT = {ZH_HANS: 'RAW不裁切', ZH_HANT: 'RAW不裁剪'}
ENGLISH = 'Uncropped RAW'

# (site, stock word, unit symbol, link): the stock instruction is replaced by a branch to the symbol.
SITES = (
    (0x41059858, 0xF81D0FF6, 'desc_entry', False),      # descriptor entry: str x22, [sp, #-0x30]!
    (0x40EC8D10, 0x940642D2, 'desc_shot', True),        # shot setup: bl 0x41059858 (M+0x26c, M+0x270)
    (0x4105C704, 0xB9426C20, 'raw_area_x1_w0', True),   # RAW buffer 0x4105C6D4: 1/4 RAW area
    (0x4105C724, 0xB9426C21, 'raw_area_x1_w1', True),   #   window area
    (0x4105D294 + 0x20, 0xB9426C21, 'raw_area_x1_w1', True),   # RAW buffer 0x4105D294: window area
    (0x4105DD3C, 0xB9426E80, 'raw_area_x20_w0', True),  # JPEG-in-RAW 0x4105DAD8: 1/4 RAW area
    (0x4105DD60, 0xB9426E81, 'raw_area_x20_w1', True),  #   window area
    (0x4105DE90, 0xB9426E81, 'raw_area_x20_w1', True),  # RAW buffer 0x4105DE50: readout area
    (0x4105EFFC, 0xB9426C21, 'raw_area_x1_w1', True),   # RAW buffer 0x4105EF78: window area
    (0x4104908C, 0xB9426E60, 'raw_area_x19_w0', True),  # allocation 0x41048D78: RAW output size area
    (0x41048A58, 0xB9400660, 'raw_area_param', True),   # block size 0x41048A48: RAW output size area
    (0x41048AD4, 0xB9400660, 'raw_area_param', True),   # block size 0x41048AC4: RAW output size area
    (0x407CFF54, 0xB9426EC1, 'raw_area_x22_w1', True),  # playback RAW buffers 0x407D464C / 0x407D5CAC
    (0x407D02E8, 0xB9426EE1, 'raw_area_x23_w1', True),
    (0x407D06CC, 0xB9426EA1, 'raw_area_x21_w1', True),
    (0x407D0C14, 0xB9426F01, 'raw_area_x24_w1', True),
    (0x407D2598, 0xB9426EA1, 'raw_area_x21_w1', True),
    (0x407D723C, 0xB9426EA1, 'raw_area_x21_w1', True),
    (0x407D7DE0, 0xB9426EA1, 'raw_area_x21_w1', True),
    (0x407D56CC, 0xB9426E81, 'raw_area_x20_w1', True),
    (0x407C6FE8, 0xB9426E81, 'raw_area_x20_w1', True),
    (0x407C6B60, 0xB9426EE1, 'raw_area_x23_w1', True),
    (0x407C0B2C, 0xB9426F21, 'raw_area_x25_w1', True),  # playback readout size 0x41061928
    (0x407C6A58, 0xF9400EC8, 'raw_job_cmd', True),      # NEF processing 0x040E000C: ldr x8, [x22, #0x18]
    (0x407C7108, 0x79473409, 'raw_job_save', True),     # Trim/Resize NEF source 0x040E0004: ldrh w9, [x0, #0x39a]
    (0x405DBDC4, 0x5285A321, 'rawfx_enter', False),     # page 1067 entry: mov w1, #0x2d19
    (0x406E5124, 0x94003B3D, 'xmp_nef', True),          # NEF XMP: bl 0x406F3E18 (crd Description), then the crs crop
    (0x407A2898, 0x94004CF8, 'xpan_mode_class', True),  # retouch eligibility: bl 0x407B5C78 (class bit 10)
    (0x407A1FD8, 0x97FC69C2, 'xpan_list_class', True),  # retouch selection list: bl 0x406BC6E0 (class bit 10)
    # Retouch preview class (M+0x28c) of 4:3 / 2.39 / XPan sources; b to a trampoline that returns to site + 4.
    (0x407C6538, 0xB9028D2A, 'class_6538', False),      # NEF processing cold entry: str w10, [x9, #0x28c]
    (0x407C7F18, 0xB9028EE8, 'class_7f18', False),      # 0x040E0004 save, new source: str w8, [x23, #0x28c]
    (0x407CC8D4, 0xB9028EE8, 'class_c8d4', False),      #   ratio class before the effect: str w8, [x23, #0x28c]
    (0x407D5F9C, 0xB9028EA8, 'class_5f9c', False),      # composite preview: str w8, [x21, #0x28c]
    (0x407D8408, 0xB9028E88, 'class_8408', False),      # motion blend step 7: str w8, [x20, #0x28c]
    (0x407D69E4, 0xB9028F88, 'class_69e4', False),      # motion blend step 0: str w8, [x28, #0x28c]
    # Multi-picture operands: preview class and the Uncropped NEF RAW size (work record +0x39a/+0x39c).
    (0x407CFE14, 0xB9028EC8, 'op_fe14', False),         # overlay, first picture: str w8, [x22, #0x28c]
    (0x407D0B20, 0xB9028F08, 'op_0b20', False),         # overlay, second picture: str w8, [x24, #0x28c]
    (0x407D0060, 0xB9028EE8, 'op_0060', False),         # lighten/darken, first: str w8, [x23, #0x28c]
    (0x407D0380, 0xB9028EA8, 'op_0380', False),         # lighten/darken, second: str w8, [x21, #0x28c]
    (0x407D7098, 0xB9028EA8, 'op_7098', False),         # motion blend step 1: str w8, [x21, #0x28c]
    (0x407D7C9C, 0xB9028EA8, 'op_7c9c', False),         # motion blend step 4: str w8, [x21, #0x28c]
    # NEF CropArea of an Uncropped shot (full FX, for NX Studio) and the read-back of the JPEG's frame.
    (0x406E9BB8, 0x910A0135, 'crop_tag_0045', False),   # MakerNote 0x0045 writer: add x21, x9, #0x280
    (0x406E7444, 0x910A0136, 'crop_tag_000b', False),   # NEFInfo 0x000B writer: add x22, x9, #0x280
    (0x406C92D0, 0xA94C7BF3, 'uncrop_p', False),        # profile-0 exit: ldp x19, x30, [sp, #0xc0]
    (0x406CB384, 0x120002E0, 'uncrop_m', False),        # complete-parse exit: and w0, w23, #1
    # Playback mark of an Uncropped group: D+0x1A from M (capture) or P (cold), the V7 icon when drawing.
    (0x406C2258, 0x9400000E, 'uncrop_capture', True),   # capture registration: bl 0x406C2290
    (0x406CB788, 0x97FFDCF8, 'uncrop_cold', True),      # cold descriptor: bl 0x406C2B68
    (0x4064E86C, 0xAA1303E0, 'uncrop_draw', False),     # area icon join: mov x0, x19
    (0x407A8154, 0x97FFC6E5, 'uncrop_ui', True),        # UI record builder: bl 0x40799CE8 (the mark into UI+0x881)
    # Native still retouch on the three added RAW windows, SFLT to MIPU.
    (0x4105D480, 0xB9426E89, 'sflt_quarter', False),    # ldr w9, [x20, #0x26c]
    (0x4105D5CC, 0xB9426E88, 'sflt_eighth', False),     # ldr w8, [x20, #0x26c]
    # 12-09: 14-bit (type 5) RAW row pitch rounded to 32 bytes, as the develop reader and the HE decoder do (4:3 off)
    (0x407C32E0, 0x11003EA9, 'stride_req', True),       # lossless decode request 0x407C2F1C: add w9, w21, #0xf
    (0x407D5D34, 0x11003D08, 'stride_slot', True),      # RAW slot descriptor 0x407D5CAC: add w8, w8, #0xf
    (0x407D46AC, 0x11003D48, 'stride_multi', True),     # multi-picture descriptor 0x407D464C: add w8, w10, #0xf
    # 12-09: expected preview sizes of 4:3 / 2.39 / XPan pictures in the retouch worker 0x407CEEC0
    (0x407CF440, 0x97FFF962, 'exp_size', True),         # VGA and full HD: bl 0x407CD9C8
    (0x407CF3B8, 0x710022FF, 'exp_hif', False),         # HEIF VGA tier: cmp w23, #8
    # 12-09: multi-picture items take an Uncropped NEF as FX: the operand M keeps slot 0 after the post-parse setup
    (0x407D6724, 0xB9026E60, 'slot_6724', False),       # 0x407D6598: str w0, [x19, #0x26c]
    (0x407D18E0, 0xB9026E60, 'slot_18e0', False),       # 0x407D1724: str w0, [x19, #0x26c]
    #   and pairs as FX: the getters the pair check and its first-picture store call
    (0x40796358, 0x97FFDF7E, 'pair_class', True),       # pair check 0x4079630C, first: bl 0x4078E150
    (0x40796364, 0x94007D57, 'pair_area', True),        #   first: bl 0x407B58C0
    (0x407963C0, 0x97FFDF64, 'pair_class', True),       #   next: bl 0x4078E150
    (0x407963D4, 0x94007D3B, 'pair_area', True),        #   next: bl 0x407B58C0
    (0x407963E0, 0x94007C62, 'pair_width', True),       #   next: bl 0x407B5568
    (0x407963EC, 0x94007C7C, 'pair_height', True),      #   next: bl 0x407B55DC
    (0x407964DC, 0x94007C23, 'pair_width', True),       #   first: bl 0x407B5568
    (0x407964F8, 0x94007C39, 'pair_height', True),      #   first: bl 0x407B55DC
    (0x407953D4, 0x97FFE35F, 'pair_class', True),       # first-picture store 0x40795294: bl 0x4078E150
    (0x407953E0, 0x94008138, 'pair_area', True),        #   bl 0x407B58C0
    (0x40795510, 0x94008016, 'pair_width', True),       #   bl 0x407B5568
    (0x4079551C, 0x94008030, 'pair_height', True),      #   bl 0x407B55DC
)


def labels(stock):
    """36 languages: Simplified and Traditional Chinese in the stock wording, English elsewhere."""
    out = []
    for lang in range(36):
        table = struct.unpack_from('<Q', stock, 0x311C5A0 + lang * 8)[0] - BASE
        blob = struct.unpack_from('<Q', stock, 0x387AF58 + lang * 8)[0] - BASE
        offs = struct.unpack_from('<3137i', stock, table)
        chars = set(''.join(stock[blob + offs[i]:blob + offs[i + 1]].decode('utf-16le') for i in range(3136)))
        text = TEXT.get(lang, ENGLISH)
        require(set(text) <= chars, f'Uncropped RAW label glyphs, language {lang}')
        out.append([text])
    return out


def apply(img, stock, unit):
    code, entries = unit('area-rawfx')
    require(len(code) <= UNIT_LIMIT - UNIT_AT, 'Uncropped RAW unit size')
    img.put(UNIT_AT, code, 'Uncropped RAW: geometry helpers, descriptor wrappers, menu row handlers', expect_zero=True)
    marks = struct.unpack_from('<12H', code, entries['uncrop_marks'] - UNIT_AT)
    require(dict(zip(marks[0::2], marks[1::2])) == UNCROPPED_PB, 'Uncropped mark table differs from icons_wide')
    for va, word, name, link in SITES:
        img.put(va, branch(va, entries[name], link), f'Uncropped RAW {name} at {va:#x}', expect=struct.pack('<I', word))
    # page 1067: rows 0/1 stock, row 2 = the DX crop alert row with the new label and item
    rec = stock[PAGE_REC:PAGE_REC + 0x50]
    require(struct.unpack_from('<2Q', rec, 0x10) == (ROWS, EVPTR) and struct.unpack_from('<H', rec, 0x20)[0] == 2,
            'Image area page record')
    rows = [list(struct.unpack_from('<11I', stock, ROWS - BASE + ROW_BYTES * r)) for r in range(2)]
    require(rows[1][0] == ALERT_LABEL and rows[1][6] == ALERT_ITEM, 'DX crop alert row')
    new = list(rows[1]); new[0] = LABEL; new[6] = ITEM
    ptrs = list(struct.unpack_from('<2Q', stock, EVPTR - BASE))
    require(ptrs[1] == ALERT_EVENTS, 'DX crop alert events')
    events, at = [], ALERT_EVENTS - BASE
    while True:
        e = struct.unpack_from('<4Q', stock, at + 32 * len(events)); events.append(e)
        if e[0] == 0x3BB or len(events) > 64:
            break
    require(events[-1][0] == 0x3BB and {e[0]: e[1] for e in events if e[0] in OK_EVENTS} == {k: STOCK_TOGGLE for k in OK_EVENTS},
            'DX crop alert event table')
    table = b''.join(struct.pack('<4Q', e[0], entries['rawfx_ok'] if e[0] in OK_EVENTS else e[1], e[2], e[3]) for e in events)
    rows_va = MENU_AT
    ev_va = rows_va + 0x90                               # 3 rows (132 B), 16-byte aligned
    ptr_va = ev_va + len(table)
    blob = b''.join(struct.pack('<11I', *r) for r in rows + [new]).ljust(0x90, b'\0') + table
    blob += struct.pack('<3Q', ptrs[0], ptrs[1], ev_va)
    require(MENU_AT + len(blob) <= MENU_LIMIT, 'Uncropped RAW menu data size')
    img.put(MENU_AT, blob, 'Uncropped RAW: page 1067 rows (FX/DX area, DX crop alert, Uncropped RAW), '
            'the new row event table (OK -> rawfx_ok) and the row event pointers', expect_zero=True)
    img.put(PAGE_REC + 0x10, struct.pack('<2QH', rows_va, ptr_va, 3),
            'page 1067 record +0x10/+0x18/+0x20: row table, event pointers and 3 rows',
            expect=rec[0x10:0x22], offset=True)
    return dict(unit=[hex(UNIT_AT), hex(UNIT_AT + len(code))], menu=[hex(MENU_AT), hex(MENU_AT + len(blob))],
                item=hex(ITEM), label=LABEL, events=len(events), sites=len(SITES))
