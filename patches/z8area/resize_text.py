"""Retouch > Resize: size rows of their own for 4:3 (playback category 2), 65:24 (5) and 2.39:1 (7) pictures.

Stock C3.11: the two size pages 1429 (set 0) and 1430 (set 1) each have 12 rows, 4 sizes for each of 3:2, 1:1 and 16:9
(items 46B2h..46BDh / 46BEh..46C9h, labels 66Ch 2C9h 2CAh 2CBh / 66Dh 624h 625h 626h / 66Eh 627h 628h 629h). The
page entries 0x4065FA7C / 0x4065FBCC call the helper 0x4065FB3C, which hides every row and shows the four rows of the
picture's playback category 0x4063B79C (0x4065FB54..9C: 4 -> 1:1, 1 -> 16:9, any other -> 3:2), then put the cursor on
the stored size 0x1E59 (0x4065FAA4 / 0x4065FBF4: only categories 0, 4, 1; others leave the cursor). The row OK handler
stores its value 0..3, and the job takes the output size from the decode-size table row of the category (0x40795A9C,
table at 0x40B7E000 since A12). So 4:3, 65:24 and 2.39:1 pictures were resized to their own shape under 3:2 labels.

This module (applied after playback_wide, which owns that table) gives the three categories their own rows:
  strings  12 labels (z8patch.shared 'photo-resize', 3251..3262) per language, written from that language's own stock
           3:2 labels with the height and the megapixels of the table row (padding of a 3- or 4-digit height and the
           decimal sign as the stock labels have them; the same rule rebuilds every stock 1:1 and 16:9 label)
  rows     pages 1429 / 1430: new 24-row tables (rows 0..11 stock, 12..23 = the page's 3:2 rows 0..3 with the new label
           and a new item), 24-entry event-pointer arrays (new rows use the 3:2 row of the same value: OK stores it), page
           record +0x10 / +0x18 / +0x20 (12 -> 24)
  items    24 new items (NEW_ITEMS, in the per-item range 0x2921..0x4B98 of 0x403B1ED0). Census on the stock EG and the
           07.21.i3 all-feature EG: in no row of any page, no MOVZ immediate; 21 are no aligned u32 anywhere, 0x2ECB,
           0x3BB3, 0x43C7 only once each in non-GUI data (0x420FF844, 0x421A1158, 0x4178E2A8, stock bytes). Not used:
           the sdr-heif tone rows' 0x2DDE / 0x2DE1, area-rawfx's 0x2DE7, A12's 0x2C35 / 0x2C37 and the items the h265
           4.1K 3:2 line adds (0x378F, 0x3B85..0x3B99). A feature composed apart from photo-areas can only be checked on
           the final image (Z8FirmwareAnalysis still-format playback_fixes_20261209/check_resize.py, census)
  tables   the item -> (value, set) table 0x42B346C8 (24 x 12 B, reader 0x4063878C, the OK-time size check) and the
           item -> handler table 0x42B3C2D8 (79 x 16 B, reader 0x40693B70: disabled-row OK) moved here with the new
           items appended (value / set / handler of the 3:2 row they stand for); readers' base and count patched
  groups   0x4065FB54..9C: category 0..7 -> 32-byte group of a new table (8 groups; > 7 -> 3:2), 3 and 6 keep 3:2;
           0x4065FAA4..E4 / 0x4065FBF4..C34: category -> (value, item) group of a new table per page; 3, 6 and > 7 leave
           the cursor as stock
The stock rows, event pointers, groups and the two item tables stay in place, unreferenced. New data: [at, limit) of
the playback block (static, below the loader copy end; nothing writes it at run time).
"""
import struct
from patches.z8patch.image import BASE
from patches.z8prores.package import require
from capstone import CS_ARCH_ARM64, CS_MODE_ARM, Cs

md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
PAGES, ROW_BYTES, STOCK_COUNT = 0x4BC2C10, 44, 12
PAGE = {0: 1429, 1: 1430}
ROWS = {0: 0x43F16AA8, 1: 0x43F16EB0}
EVPTR = {0: 0x43F16CB8, 1: 0x43F170C0}
TABLE_DIR, BLOB_DIR, LANGUAGES = 0x311C5A0, 0x387AF58, 36
LABELS = {0: (0x66C, 0x2C9, 0x2CA, 0x2CB), 4: (0x66D, 0x624, 0x625, 0x626), 1: (0x66E, 0x627, 0x628, 0x629)}
STOCK_SIZES = {0: ((2304, 1536), (1920, 1280), (1280, 856), (960, 640)), 4: ((2304, 2304), (1920, 1920), (1280, 1280), (960, 960)),
               1: ((2304, 1296), (1920, 1080), (1280, 720), (960, 544))}
ITEMS = {0: {0: (0x46B2, 0x46B3, 0x46B4, 0x46B5), 4: (0x46B6, 0x46B8, 0x46B7, 0x46B9), 1: (0x46BA, 0x46BB, 0x46BC, 0x46BD)},
         1: {0: (0x46BE, 0x46BF, 0x46C0, 0x46C1), 4: (0x46C3, 0x46C4, 0x46C5, 0x46C6), 1: (0x46C7, 0x46C8, 0x46C9, 0x46C2)}}
CATEGORIES = (2, 5, 7)                     # 4:3, 65:24, 2.39:1: label order of 'photo-resize'
NEW_ITEMS = (0x29FD, 0x2ECB, 0x3903, 0x3995, 0x3B9D, 0x3BA6, 0x3BB1, 0x3BB3, 0x3BBC, 0x3BC1, 0x3CC3, 0x3CCC,
             0x3CCD, 0x3F29, 0x3F2A, 0x40B7, 0x41FA, 0x43C7, 0x4437, 0x4439, 0x4451, 0x4463, 0x4464, 0x44DD)
ITEM_RANGE = (0x2921, 0x4B99)              # 0x403B1ED0 keeps a per-item byte for items in this range only
SHOW_GROUPS = {0: 0x42B3943C, 4: 0x42B3945C, 1: 0x42B3947C}            # set 0 items x 4, set 1 items x 4
CURSOR_GROUPS = {0: 0x42B39040, 1: 0x42B390A0}                         # category 0, 4, 1 at +0x00 / +0x20 / +0x40
VALUE_TABLE, VALUE_COUNT, VALUE_SITES = 0x42B346C8, 24, (0x406387C4, 0x406387C8, 0x406387D4)
CHECK_TABLE, CHECK_COUNT, CHECK_SITES = 0x42B3C2D8, 0x4F, (0x40693B8C, 0x40693B90, 0x40693B98)
SHOW_SITE, SHOW_END, SHOW_JOIN = 0x4065FB58, 0x4065FBA0, 0x4065FBA0
CURSOR_SITES = {0: (0x4065FAA8, 0x4065FAE8, 0x4065FB2C), 1: (0x4065FBF8, 0x4065FC38, 0x4065FC7C)}
SETTING = 0x1E59
NOP = 0xD503201F
GUI_LO, GUI_HI, RAM_DATA = 0x42A00000, 0x44200000, (0x4B13000, 0x4DC0000)


def W(*ws): return struct.pack('<%dI' % len(ws), *ws)
def text(code, at): return [f'{i.mnemonic} {i.op_str}'.strip() for i in md.disasm(code, at)]
def movz(rd, imm, x=True): return (0xD2800000 if x else 0x52800000) | imm << 5 | rd
def movk16(rd, imm, x=True): return (0xF2A00000 if x else 0x72A00000) | imm << 5 | rd
def cmpw(n, imm): return 0x7100001F | imm << 10 | n << 5
def bcond(at, to, c): d = (to - at) >> 2; require(-(1 << 18) <= d < 1 << 18, 'b.cond range'); return 0x54000000 | (d & 0x7FFFF) << 5 | c
def b(at, to): d = (to - at) >> 2; require(-(1 << 25) <= d < 1 << 25, 'b range'); return 0x14000000 | d & 0x3FFFFFF
def add_lsl(d, n, m, sh): return 0x8B000000 | m << 16 | sh << 10 | n << 5 | d        # add xd, xn, xm, lsl #sh
CSEL_W8_W0_WZR_LS = 0x1A9F9008                                                       # csel w8, w0, wzr, ls
MOV_W8_W0 = 0x2A0003E8                                                               # mov w8, w0 (zero-extends x8)
EQ, HI = 0, 8


def megapixels(w, h): return (w * h + 50000) // 100000


def _language(stock, lang):
    t = struct.unpack_from('<Q', stock, TABLE_DIR + 8 * lang)[0] - BASE
    blob = struct.unpack_from('<Q', stock, BLOB_DIR + 8 * lang)[0] - BASE
    offs = struct.unpack_from('<3137i', stock, t)
    return lambda i: stock[blob + offs[i]:blob + offs[i + 1]].decode('utf-16le')


def derive(stock32, sizes):
    """One language's labels for `sizes` (widths 2304 / 1920 / 1280 / 960, as the stock rows) from its own 3:2 labels."""
    import re
    m = re.search(r'2(\D?)304', stock32[0]); require(m, '3:2 label shape'); sep = m[1]
    fmt = lambda n: f'{n // 1000}{sep}{n % 1000:03}' if n >= 1000 else str(n)      # noqa: E731

    def height(label, h):
        mp = list(re.finditer(r'(\d)([.,])(\d)', label)); require(mp, 'megapixel token'); mp = mp[-1]
        i = label.rfind(fmt(h), 0, mp.start()); require(i > 0, 'height token')
        j = i
        while label[j - 1] == ' ':
            j -= 1
        return j, i, i + len(fmt(h)), mp
    pad = {}
    for (w, h), label in zip(STOCK_SIZES[0], stock32):
        j, i, _, _ = height(label, h)
        require(pad.setdefault(len(str(h)), label[j:i]) == label[j:i], 'height padding differs within the 3:2 labels')
    out = []
    for (w, h), (w2, h2), label in zip(STOCK_SIZES[0], sizes, stock32):
        require(w == w2, 'resize width tier')
        j, _, e, mp = height(label, h)
        v = megapixels(w2, h2)
        out.append(label[:j] + pad[len(str(h2))] + fmt(h2) + label[e:mp.start()] + f'{v // 10}{mp[2]}{v % 10}' + label[mp.end():])
    return out


def labels(stock, rows):
    """36 x 12 labels in CATEGORIES order; `rows` = the decode-size table rows (category -> 4 (w, h))."""
    out = []
    for lang in range(LANGUAGES):
        get = _language(stock, lang)
        s32 = [get(i) for i in LABELS[0]]
        for cat in (4, 1):              # the rule must rebuild the stock 1:1 and 16:9 labels exactly
            require(derive(s32, STOCK_SIZES[cat]) == [get(i) for i in LABELS[cat]], f'resize label rule, language {lang}')
        chars = set(''.join(get(i) for ids in LABELS.values() for i in ids))
        labs = []
        for cat in CATEGORIES:
            labs += derive(s32, [tuple(x) for x in rows[cat]])
        require(all(set(x) <= chars for x in labs), f'resize label glyphs, language {lang}')
        out.append(labs)
    return out


class Area:
    def __init__(self, at, limit): self.at, self.limit, self.used = at, limit, []
    def take(self, n, why, align=16):
        self.at = -(-self.at // align) * align; a = self.at; self.at += n
        require(self.at <= self.limit, 'playback block full: ' + why); self.used.append([hex(a), n, why]); return a


def _census(img, eg):
    """New items: in range, distinct, in no row of any page, absent (aligned u32) from the GUI tables and RAM data."""
    require(len(set(NEW_ITEMS)) == 24 and all(ITEM_RANGE[0] <= i < ITEM_RANGE[1] for i in NEW_ITEMS), 'new item range')
    used = set()
    for image in (eg, bytes(img.new)):
        for k in range(2082):
            rec = image[PAGES + 0x50 * k:PAGES + 0x50 * (k + 1)]
            rows, n = struct.unpack_from('<Q', rec, 0x10)[0], struct.unpack_from('<H', rec, 0x20)[0]
            if BASE <= rows < 0x45000000 and 0 < n < 400:
                used.update(struct.unpack_from('<I', image, rows - BASE + ROW_BYTES * r + 0x18)[0] for r in range(n))
    require(not used & set(NEW_ITEMS), 'new resize item already in a menu row')
    for lo, hi in ((GUI_LO - BASE, GUI_HI - BASE), RAM_DATA):
        region = eg[lo:hi]
        for item in NEW_ITEMS:
            pat = struct.pack('<I', item)
            at = region.find(pat)
            while at >= 0:
                require((lo + at) % 4 != 0, f'new item {item:#x} is a u32 of the stock GUI tables or RAM data')
                at = region.find(pat, at + 1)
    return len(used)


def apply(img, eg, rows, at, limit):
    eg = bytes(eg); al = Area(at, limit); det = dict(region=[hex(at), hex(limit)])
    det['rows_census'] = _census(img, eg)
    new = {s: {c: NEW_ITEMS[12 * s + 4 * i:12 * s + 4 * i + 4] for i, c in enumerate(CATEGORIES)} for s in (0, 1)}
    label = {c: tuple(3251 + 4 * i + k for k in range(4)) for i, c in enumerate(CATEGORIES)}
    # 1. rows, event pointers, page records
    page_det = {}
    for s in (0, 1):
        rec_at = PAGES + 0x50 * PAGE[s]
        rec = eg[rec_at:rec_at + 0x50]
        require(struct.unpack_from('<2Q', rec, 0x10) == (ROWS[s], EVPTR[s]) and struct.unpack_from('<H', rec, 0x20)[0] == STOCK_COUNT,
                f'page {PAGE[s]} record')
        require(bytes(img.new[rec_at:rec_at + 0x50]) == rec, f'page {PAGE[s]} record already edited')
        o = ROWS[s] - BASE
        stock_rows = [list(struct.unpack_from('<11I', eg, o + ROW_BYTES * r)) for r in range(STOCK_COUNT)]
        require(bytes(img.new[o:o + ROW_BYTES * STOCK_COUNT]) == eg[o:o + ROW_BYTES * STOCK_COUNT], f'page {PAGE[s]} rows already edited')
        order = [it for c in (0, 4, 1) for it in ITEMS[s][c]]
        require([r[6] for r in stock_rows] == order, f'page {PAGE[s]} items')
        by_item = {r[6]: i for i, r in enumerate(stock_rows)}
        for c in (0, 4, 1):
            for k in range(4):
                r = stock_rows[by_item[ITEMS[s][c][k]]]
                require(r[0] == LABELS[c][k] and r[1:6] == [0xFFFF, 0xFFFF, 0, 0x101000, 0xFFFF], f'page {PAGE[s]} row shape')
        ev = list(struct.unpack_from(f'<{STOCK_COUNT}Q', eg, EVPTR[s] - BASE))
        rows_out, ev_out = [list(r) for r in stock_rows], list(ev)
        for c in CATEGORIES:
            for k in range(4):
                src = by_item[ITEMS[s][0][k]]                # the 3:2 row of value k
                r = list(stock_rows[src]); r[0] = label[c][k]; r[6] = new[s][c][k]
                rows_out.append(r); ev_out.append(ev[src])
        rt = al.take(ROW_BYTES * len(rows_out), f'page {PAGE[s]} rows')
        img.put(rt, W(*sum(rows_out, [])), f'resize page {PAGE[s]} row table (24 rows): stock 0..11, then 4:3 / 65:24 / 2.39:1 '
                f'rows (labels {label[2][0]}..{label[7][3]}, items {", ".join(hex(i) for c in CATEGORIES for i in new[s][c])}) as copies of the 3:2 rows',
                expect_zero=True)
        et = al.take(8 * len(ev_out), f'page {PAGE[s]} event pointers', align=8)
        img.put(et, struct.pack(f'<{len(ev_out)}Q', *ev_out), f'resize page {PAGE[s]} event-table pointers (new rows: the 3:2 row of the same value)',
                expect_zero=True)
        img.put(rec_at + 0x10, struct.pack('<2Q', rt, et), f'page {PAGE[s]} record +0x10/+0x18: row table and event pointers -> {rt:#x} / {et:#x}',
                expect=struct.pack('<2Q', ROWS[s], EVPTR[s]), offset=True)
        img.put(rec_at + 0x20, struct.pack('<H', len(rows_out)), f'page {PAGE[s]} record +0x20 row count 12 -> {len(rows_out)}',
                expect=struct.pack('<H', STOCK_COUNT), offset=True)
        page_det[PAGE[s]] = dict(rows=hex(rt), events=hex(et), count=len(rows_out),
                                 new_rows={str(c): [dict(item=hex(new[s][c][k]), label=label[c][k], value=k) for k in range(4)] for c in CATEGORIES})
    det['pages'] = page_det
    # 2. item -> (value, set) and item -> handler tables
    va = list(struct.unpack_from(f'<{3 * VALUE_COUNT}I', eg, VALUE_TABLE - BASE))
    ventries = [tuple(va[3 * i:3 * i + 3]) for i in range(VALUE_COUNT)]
    require({e[0]: (e[1], e[2]) for e in ventries} == {ITEMS[s][c][k]: (k, s) for s in (0, 1) for c in (0, 4, 1) for k in range(4)},
            'item value table')
    ventries += [(new[s][c][k], k, s) for s in (0, 1) for c in CATEGORIES for k in range(4)]
    vt = al.take(12 * len(ventries), 'item value table')
    img.put(vt, W(*sum(map(list, ventries), [])), f'resize item -> (value, set) table {VALUE_TABLE:#x} moved to {vt:#x} with the 24 new items',
            expect_zero=True)
    ce = [struct.unpack_from('<2Q', eg, CHECK_TABLE - BASE + 16 * i) for i in range(CHECK_COUNT)]
    handler = dict(ce)
    require(all(handler.get(ITEMS[s][c][k]) for s in (0, 1) for c in (0, 4, 1) for k in range(4)), 'item handler table')
    ce += [(new[s][c][k], handler[ITEMS[s][0][k]]) for s in (0, 1) for c in CATEGORIES for k in range(4)]
    ct = al.take(16 * len(ce), 'item handler table')
    img.put(ct, b''.join(struct.pack('<2Q', *e) for e in ce), f'disabled-row item -> handler table {CHECK_TABLE:#x} moved to {ct:#x} '
            'with the 24 new items (handler of their 3:2 row)', expect_zero=True)
    for (lo_site, hi_site, n_site), table, reg, n_reg, old_count, count, tab in (
            (VALUE_SITES, VALUE_TABLE, 20, 1, VALUE_COUNT, len(ventries), vt), (CHECK_SITES, CHECK_TABLE, 1, 2, CHECK_COUNT, len(ce), ct)):
        got = [text(eg[a - BASE:a - BASE + 4], a)[0] for a in (lo_site, hi_site, n_site)]
        require(got == [f'mov x{reg}, #{table & 0xFFFF:#x}', f'movk x{reg}, #{table >> 16:#x}, lsl #16', f'mov w{n_reg}, #{old_count:#x}'],
                f'{table:#x} reader')
        require(tab >> 32 == 0, 'table address')
        img.put(lo_site, W(movz(reg, tab & 0xFFFF)), f'{table:#x} reader: table low half -> {tab:#x}', expect=eg[lo_site - BASE:lo_site - BASE + 4])
        img.put(hi_site, W(movk16(reg, tab >> 16)), f'{table:#x} reader: table high half -> {tab:#x}', expect=eg[hi_site - BASE:hi_site - BASE + 4])
        img.put(n_site, W(movz(n_reg, count, False)), f'{table:#x} reader: count {old_count} -> {count}', expect=eg[n_site - BASE:n_site - BASE + 4])
    det['value_table'], det['handler_table'] = dict(va=hex(vt), entries=len(ventries)), dict(va=hex(ct), entries=len(ce))
    # 3. show groups: category -> 8 items (set 0 x 4, set 1 x 4)
    show = []
    for cat in range(8):
        if cat in SHOW_GROUPS:
            g = list(struct.unpack_from('<8I', eg, SHOW_GROUPS[cat] - BASE))
            require(g == list(ITEMS[0][cat]) + list(ITEMS[1][cat]), f'show group {cat}')
        elif cat in CATEGORIES:
            g = list(new[0][cat]) + list(new[1][cat])
        else:
            g = list(struct.unpack_from('<8I', eg, SHOW_GROUPS[0] - BASE))     # 3 and 6: stock default (3:2)
        show.append(g)
    st = al.take(32 * 8, 'show groups')
    img.put(st, W(*sum(show, [])), 'resize show groups by category 0..7 (0, 3, 6: 3:2; 1: 16:9; 4: 1:1; 2: 4:3; 5: 65:24; 7: 2.39:1)',
            expect_zero=True)
    stock_show = eg[SHOW_SITE - 4 - BASE:SHOW_END + 16 - BASE]
    require(text(stock_show, SHOW_SITE - 4)[:4] == ['bl #0x4063b79c', 'cmp w0, #4', 'b.eq #0x4065fb7c', 'cmp w0, #1'] and
            text(stock_show, SHOW_SITE - 4)[-4:-1] == ['mov x0, x19', 'ldp x19, x30, [sp, #0x10]', 'add x1, x8, w20, uxtw #4'],
            'show helper 0x4065FB54')
    code = [cmpw(0, 7), CSEL_W8_W0_WZR_LS, movz(9, st & 0xFFFF), movk16(9, st >> 16), add_lsl(8, 9, 8, 5)]
    code.append(b(SHOW_SITE + 4 * len(code), SHOW_JOIN))
    code += [NOP] * ((SHOW_END - SHOW_SITE) // 4 - len(code))
    want = ['cmp w0, #7', 'csel w8, w0, wzr, ls', f'mov x9, #{st & 0xFFFF:#x}', f'movk x9, #{st >> 16:#x}, lsl #16',
            'add x8, x9, x8, lsl #5', f'b #{SHOW_JOIN:#x}'] + ['nop'] * ((SHOW_END - SHOW_SITE) // 4 - 6)
    require(text(W(*code), SHOW_SITE) == want, 'show helper code')
    img.put(SHOW_SITE, W(*code), f'resize show helper 0x4065FB54: category (> 7 -> 0) -> group {st:#x} + 32 x category', expect=eg[SHOW_SITE - BASE:SHOW_END - BASE])
    det['show'] = dict(table=hex(st), code=want[:6])
    # 4. cursor groups per page: category -> 4 x (value, item)
    det['cursor'] = {}
    for s in (0, 1):
        stock_groups = {c: list(struct.unpack_from('<8I', eg, CURSOR_GROUPS[s] + 0x20 * i - BASE)) for i, c in enumerate((0, 4, 1))}
        for c, g in stock_groups.items():
            require(sorted(zip(g[0::2], g[1::2])) == sorted(zip(range(4), ITEMS[s][c])), f'cursor group {s}/{c}')
        groups = []
        for cat in range(8):
            if cat in stock_groups:
                groups.append(stock_groups[cat])
            elif cat in CATEGORIES:
                groups.append(sum([[k, new[s][cat][k]] for k in range(4)], []))
            else:
                groups.append([0] * 8)                                    # 3, 6: never read (the code leaves first)
        ct2 = al.take(32 * 8, f'cursor groups page {PAGE[s]}')
        img.put(ct2, W(*sum(groups, [])), f'resize cursor groups of page {PAGE[s]} by category 0..7 ((value, item) x 4; 3, 6 unused)',
                expect_zero=True)
        site, end, leave = CURSOR_SITES[s]
        stock_code = eg[site - 4 - BASE:end + 4 - BASE]
        t = text(stock_code, site - 4)
        require(t[0] == 'bl #0x4063b79c' and t[1] == 'cbz w0, #%#x' % (site + 0x1C) and t[-2] == 'add x20, x9, x8, lsl #5' and
                t[-1] == 'bl #0x403ec398' and f'mov w0, #{SETTING:#x}' in t, f'cursor code page {PAGE[s]}')
        c0 = site
        code = [cmpw(0, 7), bcond(c0 + 4, leave, HI), cmpw(0, 3), bcond(c0 + 12, leave, EQ), cmpw(0, 6), bcond(c0 + 20, leave, EQ),
                MOV_W8_W0, movz(9, ct2 & 0xFFFF), movk16(9, ct2 >> 16), add_lsl(20, 9, 8, 5), movz(0, SETTING, False)]
        code.append(b(c0 + 4 * len(code), end))
        code += [NOP] * ((end - site) // 4 - len(code))
        want = ['cmp w0, #7', f'b.hi #{leave:#x}', 'cmp w0, #3', f'b.eq #{leave:#x}', 'cmp w0, #6', f'b.eq #{leave:#x}',
                'mov w8, w0', f'mov x9, #{ct2 & 0xFFFF:#x}', f'movk x9, #{ct2 >> 16:#x}, lsl #16', 'add x20, x9, x8, lsl #5',
                f'mov w0, #{SETTING:#x}', f'b #{end:#x}'] + ['nop'] * ((end - site) // 4 - 12)
        require(text(W(*code), site) == want, f'cursor code page {PAGE[s]}')
        img.put(site, W(*code), f'resize cursor of page {PAGE[s]} ({site - 4:#x}): category 0..7 -> group {ct2:#x} + 32 x category; '
                '3, 6, > 7 leave the cursor (stock)', expect=eg[site - BASE:end - BASE])
        det['cursor'][PAGE[s]] = dict(table=hex(ct2), site=hex(site), code=want[:12])
    det['labels'] = {str(c): list(label[c]) for c in CATEGORIES}
    det['sizes'] = {str(c): [list(x) for x in rows[c]] for c in CATEGORIES}
    det['regions'] = al.used
    det['next_free'] = hex(al.at)
    return det
