"""Uncropped RAW marks on the shooting screens (12-09): while Uncropped RAW is in effect (switch on, release mode not
C15 / C30 / C60 / C120, photo mode), the image-area icon of the photo shooting menu (page 1067 value, page
1068 rows), live view / EVF, the i menu (cell, seven-choice page, refresh) and the f2 / Fn + dial controls is the area's
V7 mark (icons_wide 711Ch..712Dh), the same design as the playback mark 7116h..711Bh. FX and every other state keep
the stock / A12 icons. The rules and the register use of every hook are in z8area/marks/hooks.S. The seven-choice
page's cells (12-09) are hooked in the three stock option-cell painters that read them, not only in the cell build.

apply(img, unit, refine) installs the unit, checks every constant it carries against the composed image (page 1068
rows, the i-menu records, the live-view table, the quick-picker variants, the f2 row) and hooks:
  9 stock sites (the displaced instruction is replayed in the unit),
  2 nops of A12's page 1067 value switches (after its ldrh, w0 = area 0..8),
  the final 'b <stock continuation>' of z8area/quick's live_picker and of its three x12 trampolines that publish a
  quick-picker icon column (the unit publishes the same row of its mark columns instead).
Locate record: Z8FirmwareAnalysis still-format research/still_format_20261106/uncropped_icons_locate_20261209.
"""
import struct
from patches.z8patch.image import BASE, branch, data_off
from patches.z8prores.package import require
from .icons_wide import MARK_AREAS, MARKS_F2, MARKS_LV, MARKS_MENU

UNIT_AT, UNIT_LIMIT = 0x40B9C000, 0x40B9D000
ROWS, ROW_BYTES = 0x40B80000, 44                 # page 1068 rows (z8area/menu), icon at +20, label at +0
I_RECORDS, I_DIRS = 0x40B92838, (0x43A18350, 0x43A18890)   # z8area/grid icon_cfg (7 x 24 B) and its two directories
LV_TABLE = 0x42AE72A0                            # element 25h icons by GUI index (A12 adds 5 and 7)
VARIANTS, QUICK_TRAMPOLINES = 0x40B95000, (0x40B92000, 0x40B92800)   # z8area/quick_picker
ROOT_ROW, F2_ROW, F2_RECORD = 0x43DCF8C4, 0x43ABC354, 0x42B0EF10
AREA_ORDER = (0, 1, 2, 8, 4, 3, 6)               # page 1068 rows, i records and quick options
NOP, ADD_X21_X19_38, ADD_X12_X12_38, LDR_X9_POP = 0xD503201F, 0x9100E275, 0x9100E18C, 0xF84107E9
SITES = (                                        # (site, 07.21.i3 = stock word, unit entry)
    (0x403A993C, 0xB94016A9, 'marks_rows'),       # ldr w9, [x21, #0x14]
    (0x4041A9D8, 0xB8687923, 'marks_lv'),         # ldr w3, [x9, x8, lsl #2]
    (0x404CC4C8, 0x2940D955, 'marks_i_cell'),     # ldp w21, w22, [x10, #4]
    (0x404D38C0, 0x2940A508, 'marks_i_build'),    # ldp w8, w9, [x8, #4]
    (0x404D3128, 0xB9400915, 'marks_i_refresh'),  # ldr w21, [x8, #8]
    (0x40535924, 0xB9400D1A, 'marks_f2'),         # ldr w26, [x8, #0xc]
    # 12-09: the i menu seven-choice page's cells come from the stock option-cell painters (QEMU on 07.26.i4: the
    # build site above ran once, for FX); x8 = the cell's record, w2 = its icon to 403F61EC
    (0x404D748C, 0x29408901, 'marks_i_cells'),        # ldp w1, w2, [x8, #4] in 404D6EDC
    (0x404D6D84, 0x29408901, 'marks_i_cells_6a30'),   # same in 404D6A30 (i page kinds 21h / 70h)
    (0x404D7F4C, 0x29408901, 'marks_i_cells_7c78'),   # same in 404D7C78 (kind CEh)
)
VALUE_NOPS = (                                   # (first nop, A12 ldrh before it, continuation, unit entry)
    (0x405DBD90, 0x78605915, 0x405DBDAC, 'marks_value_enter'),     # ldrh w21, [x8, w0, uxtw #1]
    (0x405D9A0C, 0x78605901, 0x405D9A28, 'marks_value_refresh'),   # ldrh w1, [x8, w0, uxtw #1]
)
COLUMNS = ((0x404437A0, 'marks_col_live'), (0x40451374, 'marks_col_451374'),
           (0x4048CD58, 'marks_col_48cd58'), (0x4049ACB4, 'marks_col_49acb4'))


def u32(img, va):
    return struct.unpack_from('<I', img.new, data_off(va))[0]


def movz_w16(imm):
    return 0x52800010 | imm << 5


def apply(img, unit, refine):
    code, entries = unit('area-marks')
    require(len(code) <= UNIT_LIMIT - UNIT_AT, 'Shooting-screen marks unit size')
    img.put(UNIT_AT, code, 'Uncropped RAW shooting-screen marks: menu / live view / i menu / f2 hooks, pair tables and '
            'the 64 mark columns of the Fn + dial strip', expect_zero=True)
    at = lambda name: entries[name] - UNIT_AT
    new = bytes(img.new)
    # --- the unit's constants against the composed image
    rows = [struct.unpack_from('<11I', new, data_off(ROWS + ROW_BYTES * i)) for i in range(7)]
    menu_icon = {AREA_ORDER[i]: rows[i][5] for i in range(7)}
    recs = [struct.unpack_from('<6I', new, data_off(I_RECORDS + 24 * i)) for i in range(7)]
    require([r[:2] for r in recs] == [(i, 1) for i in range(7)] and all(r[3:] == (0, 0, 0) for r in recs), 'i-menu icon records')
    require(all(struct.unpack_from('<Q', new, data_off(d))[0] == I_RECORDS for d in I_DIRS), 'i-menu icon record directories')
    lv_icon = {AREA_ORDER[i]: recs[i][2] for i in range(7)}
    pairs = lambda name: struct.unpack_from('<13H', code, at(name))
    menu_pairs, lv_pairs = pairs('menu_pairs'), pairs('lv_pairs')
    require(menu_pairs == sum(((menu_icon[a], MARKS_MENU[a]) for a in MARK_AREAS), ()) + (0,), 'menu pair table')
    require(lv_pairs == sum(((lv_icon[a], MARKS_LV[a]) for a in MARK_AREAS), ()) + (0,), 'live-view pair table')
    lv_map = dict(zip(lv_pairs[0:12:2], lv_pairs[1:12:2]))
    slot = struct.unpack_from('<9B', code, at('slot_by_area'))
    require(slot == tuple(MARK_AREAS.index(a) if a in MARK_AREAS else 0xFF for a in range(9)), 'area slot table')
    lv_table = struct.unpack_from('<8I', new, data_off(LV_TABLE))
    gui = struct.unpack_from('<9B', code, at('gui_by_area'))
    require(all(lv_table[gui[a]] == lv_icon[a] for a in AREA_ORDER) and gui[5] == gui[7] == 0xFF, 'GUI index table')
    by_area = struct.unpack_from('<9H', code, at('lv_by_area'))
    require(by_area == tuple(lv_icon.get(a, 0) for a in range(9)), 'i-menu record icon by area')
    for v7, uses in ((min(MARKS_MENU.values()), 2), (min(MARKS_F2.values()), 2)):
        require(sum(1 for i in range(0, len(code), 4)
                    if struct.unpack_from('<I', code, i)[0] == movz_w16(v7)) == uses, f'mark base {v7:#x} in the unit')
    columns = []
    for mask in range(64):
        stock = struct.unpack_from('<8H', new, data_off(VARIANTS + 128 * mask + 56))
        want = tuple(lv_map.get(x, x) for x in stock)
        got = struct.unpack_from('<8H', code, at('mark_columns') + 16 * mask)
        require(got == want and want[0] == lv_icon[0], f'mark column {mask}')
        columns.append(got)
    # Page 1051 only navigates to Image area. Its dormant DX ID must remain hidden.
    require(u32(img, ROOT_ROW + 24) == 0x2D1A and not (u32(img, ROOT_ROW + 16) & 1)
            and u32(img, 0x403A99DC) == 0xB9000E9F, 'Image area root row must keep the stock icon clear')
    require(struct.unpack_from('<7I', new, data_off(F2_ROW))[5:7] == (0xFDE, 0x3298), 'f2 candidate row icon / item')
    require(struct.unpack_from('<4I', new, data_off(F2_RECORD)) == (0x3298, 0x1C, 0x2E0, 0xFDE), 'f2 action record')
    # --- hooks
    hooks = []
    for va, word, name in SITES:
        img.put(va, branch(va, entries[name]), f'Uncropped RAW marks: {name} at {va:#x}', expect=struct.pack('<I', word))
        hooks.append(dict(site=hex(va), stock=f'{word:08x}', entry=hex(entries[name])))
    for va, ldrh, cont, name in VALUE_NOPS:
        require(u32(img, va - 4) == ldrh and all(u32(img, x) == NOP for x in range(va, cont, 4)), name + ' nops')
        refine(img, va, branch(va, entries[name]), struct.pack('<I', NOP), f'Uncropped RAW marks: {name} (back to {cont:#x})')
        hooks.append(dict(site=hex(va), stock=f'{NOP:08x}', entry=hex(entries[name]), returns=hex(cont)))
    _, quick = unit('area-quick')
    found = {}
    live = quick['live_picker']
    for pc in range(live, live + 0x80, 4):
        if u32(img, pc - 4) == ADD_X21_X19_38 and img.new[data_off(pc):data_off(pc) + 4] == branch(pc, COLUMNS[0][0]):
            found.setdefault(COLUMNS[0][0], []).append(pc)
    for pc in range(*QUICK_TRAMPOLINES, 4):
        for cont, _ in COLUMNS[1:]:
            if (img.new[data_off(pc):data_off(pc) + 4] == branch(pc, cont) and u32(img, pc - 4) == LDR_X9_POP
                    and u32(img, pc - 8) == ADD_X12_X12_38):
                found.setdefault(cont, []).append(pc)
    for cont, name in COLUMNS:
        require(len(found.get(cont, ())) == 1, f'quick column publisher before {cont:#x}')
        pc = found[cont][0]
        refine(img, pc, branch(pc, entries[name]), branch(pc, cont),
               f'Uncropped RAW marks: quick icon column published by {name} (then {cont:#x})')
        hooks.append(dict(site=hex(pc), stock=branch(pc, cont).hex(), entry=hex(entries[name]), returns=hex(cont)))
    return dict(unit=[hex(UNIT_AT), hex(UNIT_AT + len(code))], hooks=hooks,
                menu={hex(k): hex(v) for k, v in zip(menu_pairs[0:12:2], menu_pairs[1:12:2])},
                live_view={hex(k): hex(v) for k, v in lv_map.items()}, f2={a: hex(v) for a, v in MARKS_F2.items()},
                columns=64)
