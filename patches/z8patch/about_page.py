"""One read-only Setup > About NFP page for every nonempty Z8 C 3.11 selection."""
import struct

from patches.z8prores.package import require, sha
from .image import BASE, branch, table_copy

CODE = 0x40BA0000
STATE = 0x701
SETUP_PAGE = 0x4BD5040
ROWS, POINTERS = 0x43D596D8, 0x43D59E68
ITEM = 0x383F
ENTER = (0x286, 0x28B, 0x29F, 0x2AE)
# One shared UTF-16 block for all languages. The Build line is filled after
# composition, just like the two ordinary package identity strings.
COMMON = 0x40BA2000
FIXED = ('NikonFirmwarePatch', 'Z8 C 3.11   NFP 0.5.2',
         '(C) 2026 Xinmiao Zhao', 'and contributors', 'Patch: GPL-3.0-only')
BUILD = COMMON + sum(len(v.encode('utf-16le')) for v in FIXED)
REPOSITORY = 'github.com/XinmiaoZhao/NikonFirmwarePatch'
FIRST = 3263
FEATURES = {
    'video-recording': ('Video', '视频', '短片'),
    'log-colour': ('Log', 'Log', 'Log'),
    'still-photo-tools': ('Photo', '照片', '相片'),
    'raw-precapture': ('RAW Pre', 'RAW 预拍', 'RAW 預拍'),
}


def localized(chosen, language):
    # A static widget selects one font for the whole string. Keep the
    # ordinary feature line outside Chinese and split only the mixed text.
    if language not in (8, 9):
        groups = '  '.join(FEATURES[key][0] for key in chosen)
        return ['About NFP', groups, '', '', '', '', '']
    i = 1 if language == 8 else 2
    words = [values[i] if key in chosen else '' for key, values in FEATURES.items()]
    raw, space, translated = words.pop().partition(' ')
    return [('关于NFP', '關於NFP')[i-1], '', *words, raw+space, translated]


def chinese_runs(chosen):
    # Center the selected runs on the 720-wide canvas. The last Latin
    # run includes a space before the two ideographs. Give each box
    # four units of padding on either side for the glyph bearings.
    widths = (76, 54, 76, 86, 76)
    keys = (*FEATURES, 'raw-precapture')
    active = [i for i, key in enumerate(keys) if key in chosen]
    gap = 26
    width = sum(widths[i] for i in active) + gap*(len(chosen)-1)
    x = (76+720-width)//2
    for i in active:
        yield i, x-4, x+widths[i]+4
        x += widths[i] + (0 if i == 3 else gap)


def stamp(img, identity, catalog):
    # Catalog ID is identical for git checkouts, release ZIPs and the Mac app.
    # Keep the existing display convention across all languages. The
    # package always retains its original lowercase tag.
    printed = identity.translate(str.maketrans('jq', 'JQ'))
    line = 'Build ' + printed
    require(len(line) == 14, 'About build label length')
    img.put(BUILD-BASE, line.encode('utf-16le'), 'About NFP build identity', expect_zero=True)
    return dict(identity=identity, catalog_sha256=sha(catalog), line=line)


def emit(img, strings, chosen, unit):
    code, entries = unit('about')
    require(len(code) <= 0x100, 'About dispatch exceeds reserve')
    img.put(CODE-BASE, code, 'About NFP state dispatch', expect_zero=True)
    for site, original, name in ((0x403AF654, 0x6B1402DF, 'about_accept'),
                                 (0x403DB694, 0x7100181F, 'about_lookup')):
        img.put(site-BASE, branch(site, entries[name]), name, expect=struct.pack('<I', original))

    title, features, *runs = strings.add('about', [localized(chosen, k) for k in range(36)])
    require(title == FIRST and runs[-1] == 3269, 'About string layout')
    # 3270 is the gap after the localized text bank. IDs 3271..3277 share
    # the same bytes across languages.
    common = bytearray()
    offsets = []
    for text in FIXED:
        offsets.append(COMMON + len(common))
        common.extend(text.encode('utf-16le'))
    url = REPOSITORY.encode('utf-16le')
    strings.suffix = [*offsets, BUILD, BUILD+28, BUILD+28+len(url)]
    img.put(BUILD+28-BASE, url, 'About NFP repository address', expect_zero=True)
    # Class 16 is shared by factory text. Class 14 has the same Latin face
    # and no users in the C 3.11 string map. Reserve it for the address.
    classes = 0x4320A3CC - BASE
    require(not {7,14}.intersection(img.new[classes:classes+3279]), 'About NFP font class already used')
    # Class 7 is unused. Retain the normal language defaults except for
    # Simplified and Traditional Chinese, which use the English metrics here.
    fonts = 0x42AD5CB0 - BASE
    normal = bytearray(img.old[fonts:fonts+288])
    stock_class = normal.copy()
    stock_class[29*8+2] = 80  # Class 7 differs from class 0 in this scale only.
    normal[8*8:10*8] = normal[8:16]*2
    img.put(fonts+7*288, normal, 'About NFP Latin metrics for Chinese', expect=stock_class)
    for ident in (runs[1], runs[3]):
        img.put(classes+ident, bytes([7]), 'About NFP Latin feature text', expect_zero=True)
    img.put(classes+3271, bytes([7])*6, 'About NFP Latin body text', expect_zero=True)
    img.put(classes+3277, bytes([14]), 'About NFP address font', expect_zero=True)
    img.put(0x42AD6C70-BASE, bytes([18,24,100,100,0,0,0,0])*36,
            'About NFP address size in all languages',
            expect=bytes([18,30,100,100,0,0,0,0])*36)
    img.put(COMMON-BASE, common, 'About NFP project and patch credits', expect_zero=True)

    def stock(va, size):
        return img.old[va-BASE:va-BASE+size]

    data = bytearray(96)

    def place(raw):
        data.extend(bytes(-len(data) % 8))
        address = CODE+0x100+len(data)
        data.extend(raw)
        return address

    # Use the ordinary navigation events of Conformity marking. The firmware
    # version row has a special entry action with side effects; never clone it.
    rows = [stock(ROWS+i*44, 44) for i in range(44)]
    pointers = list(struct.unpack('<44Q', stock(POINTERS, 44*8)))
    items = [struct.unpack_from('<I', row, 24)[0] for row in rows]
    require(items[34] == 0x38C4 and items[-2:] == [0x3894, 0x3968] and ITEM not in items, 'Setup anchor')
    row = bytearray(rows[34])
    struct.pack_into('<I', row, 0, title)
    struct.pack_into('<I', row, 24, ITEM)

    def open_event(event, action, guard, target):
        if event in ENTER:
            require((action, target) == (0x403B1BA8, 0x2D8), 'Unexpected Setup action')
            return event, entries['about_open'], guard, STATE
        return event, action, guard, target

    rows.insert(43, row)
    pointers.insert(43, place(table_copy(img.old, pointers[34], open_event)))
    new_rows = place(b''.join(rows))
    new_pointers = place(struct.pack('<45Q', *pointers))
    img.put(SETUP_PAGE+16, struct.pack('<QQH', new_rows, new_pointers, 45),
            'Setup: About NFP after firmware version', expect=struct.pack('<QQH', ROWS, POINTERS, 44))

    # Use the stock information-page renderer (Battery info). Its single
    # invisible event target is separate from the static text resources.
    # Only retain exit/navigation events, never any battery callbacks.
    control = bytearray(stock(0x43D683A8, 44))
    require(struct.unpack_from('<I', control, 16)[0] == 0x400, 'Expected an information page')
    struct.pack_into('<III', control, 4, 0xFFFF, 0xFFFF, 0)
    struct.pack_into('<II', control, 20, 0xFFFF, 0x3AD5)
    target_ptr = place(control)
    exit_table = bytearray()
    for j in (0, 1, 2, 3, 4, 8, 9, 11):
        exit_table.extend(stock(0x43DA5BA0+32*j, 32))
    exit_table.extend(struct.pack('<4Q', 0x3BB, 0, 0, 0x68C))
    close = place(exit_table)
    events = place(struct.pack('<Q', close))

    # Both orientations share the 720 x 480 menu canvas. Center text in
    # the content pane to the right of the native 76-pixel navigation strip.
    # Type 1, alignment 0 uses the camera's own string width in each language.
    def text(label, center_y, colour, widget, left=76, right=720):
        top = center_y-21
        rect = (left | (top << 16), right | ((top+42) << 16))
        return struct.pack('<17I', label, 1, 0, 0, 0, 0, *rect, *rect,
                           colour, colour, 0, 0, widget, 0, 0)

    # Native information-page header and left-aligned title. Only the
    # resource reference changes. Keep both rectangles and the style.
    layout = bytearray(stock(0x43D67330, 68))
    heading = bytearray(stock(0x43D67330+2*68, 68))
    struct.pack_into('<I', heading, 0, title)
    layout.extend(heading)
    def make_page(chinese):
        # An empty static label still clears its rectangle. Give the two
        # layouts distinct resources so the feature rows never overlap.
        body = layout.copy()
        for k, (label, y, colour) in enumerate((
                (3271, 93, 60), (3272, 145, 56), (3276, 188, 56),
                (features, 240, 56), (3273, 300, 23), (3274, 343, 23),
                (3275, 394, 23), (3277, 445, 23))):
            if chinese and label == features:
                for i, left, right in chinese_runs(chosen):
                    body.extend(text(runs[i], y, colour, 0xED2+i, left, right))
            else:
                body.extend(text(label, y, colour, 0xECA+k))
        body.extend(stock(0x43D67330+60*68, 68))  # original touch target
        body.extend(bytes(68))
        page = bytearray(img.old[0x4BD64E0:0x4BD6530])
        struct.pack_into('<QQQ', page, 8, place(body), target_ptr, events)
        return place(page)

    page_ptr = make_page(False)
    callbacks = place(struct.pack('<5Q', 0x403B1BA8, 0x4056C954, 0x403B2210, 0x4056C958, 0x4056C960))
    state = list(struct.unpack_from('<12Q', img.old, 0x4BFFCC0+96*0x2D9))
    state[0], state[5], state[10] = STATE << 16 | 2, callbacks, page_ptr
    struct.pack_into('<12Q', data, 0, *state)
    # The two templates differ only in the read-only page pointer.
    require(len(data) <= 0x1700, 'About page reaches Chinese state template')
    data.extend(bytes(0x1700-len(data)))
    data.extend(bytes(96))
    state[10] = make_page(True)
    struct.pack_into('<12Q', data, 0x1700, *state)
    require(CODE+0x100+len(data) <= COMMON, 'About page exceeds reserve')
    img.put(CODE+0x100-BASE, data, 'About NFP Setup and centered information page', expect_zero=True)
    return dict(state=hex(STATE), item=hex(ITEM), rows=hex(new_rows), events=hex(new_pointers),
                page=hex(page_ptr), features=list(chosen), labels=localized(chosen, 1)[:2], repository=REPOSITORY, dispatch=entries)
