"""Retouch preview geometry (P2, P4) and Uncropped single-picture retouch (P3) hooks.

Places the retouch unit `area-retouch` in the reserved tail cave 0x40B9D000..0x40BA0000
(already inside still-photo-tools's 0x40BA0000 loader floor) with two calls from the area-rawfx parse exit.
"""
import hashlib
import struct
from . import trim_sizes
from patches.z8patch.image import branch, data_off
from patches.z8prores.package import require

UNIT_AT, UNIT_LIMIT = 0x40B9D000, 0x40BA0000

C120 = (
    (0x407c6a60, 0x7947350a, 'small_cmd', False),
    (0x407c8188, 0x940036c9, 'small_slot', True),
    (0x407c81d4, 0x9400355b, 'small_plan', True),
    (0x407c8200, 0x9400298b, 'small_read', True),
    (0x40ea58d4, 0xb9029a88, 'small_output', False),
    (0x4105c6ec, 0x321e03e8, 'small_reduce', False),
    (0x4105d2a4, 0xb942a828, 'small_raw', False),
    (0x4105d484, 0x340001aa, 'small_plane4', False),
    (0x4105d5d0, 0x34000749, 'small_plane8', False),
    (0x4105dcf8, 0xaa0003f6, 'small_visible', False),
    (0x4105dd70, 0x79c00008, 'small_origin', False),
    (0x4105f164, 0x94000a7e, 'small_second_preview', True),
    (0x4105f26c, 0x94000a11, 'small_second', True),
)

OVERLAY = (
    (0x4079029C, 0x94003D0A, 'pair_fit'),
    (0x407CFFE4, 0x94000A12, 'read_a'),
    (0x407D0CA0, 0x940006E3, 'read_b'),
    (0x407D0028, 0x940011A9, 'decode_a'),
    (0x407D0CD0, 0x94000E7F, 'decode_b'),
    (0x407D1170, 0x94000D86, 'bind_map'),
    (0x407D1390, 0x94000CFE, 'bind_map'),
    (0x407D123C, 0x94000DAF, 'develop_a'),
    (0x407D1458, 0x94000D28, 'develop_b'),
    (0x407D15C0, 0x97FFBAF3, 'require_both'),
    (0x407D60FC, 0x97FFEE15, 'preview_a'),
    (0x407D62B8, 0x97FFEDA6, 'preview_b'),
)

SITES = (
    (0x406ED45C, 0x39012AA9, 'af_write_fx', True, 'Map a DX coordinate AF box into its full-frame NEF Processing output'),
    (0x407C8F98, 0xF9421BF8, 'full_trim', False, 'Clear stale preview flag for full-resolution SDR Trim'),
    (0x40EA9BBC, 0x2A1403E0, 'sflt', False, 'Latch failed SFLT completion'),
    (0x40EAA4F0, 0x2A1503E0, 'mipu', False, 'Latch failed MIPU completion'),
    (0x40EB4EC0, 0x9400030B, 'transfer', True, 'Latch final transfer timeout'),
    (0x40EB4F20, 0x940002F3, 'transfer', True, 'Latch intermediate transfer timeout'),
    (0x407C8F4C, 0x94002638, 'retouch_single_read', True,
     'Verify requested and returned full-size lossless RAW source and strip length before single retouch'),
    (0x4063CA34, 0xB40002C0, 'overlay_ref', False,
     'Compare an Uncropped NEF group as FX when publishing the overlay reference'),
    (0x4063CAF4, 0xA9BE53F5, 'overlay_pair', False,
     'Use matching FX geometry for Uncropped NEFs in the overlay picker'),
    (0x4063CD10, 0xA9BE53F5, 'overlay_motion', False,
     'Use matching FX geometry for Uncropped NEFs in the motion blend picker'),
    (0x40567410, 0x940350E3, 'trim_initial_class', True,
     'Trim initial target ratio for added shooting areas'),
    # (site, stock_word, entry, link, purpose)
    (0x40790350, 0x94003CDD, 'retouch_p4_fit', True,
     'P4: NEF processing (mode 6) display-box aspect fit uses FX 3:2 copy of O for Uncropped L NEFs'),
    (0x407D19E0, 0x14000A73, 'retouch_p2_jpeg_uv', False,
     'P2: separate tight-UV buffer during 15E2 JPEG preview decode when MCU-padded height > visible height'),
    (0x407CC8E8, 0x97FFCDEA, 'retouch_p3_crop_call', True,
     'P3 (Option B): crop completed FX develop plane to shooting area before single-picture retouch effect'),
)

# Expected shooting-area rows cross-checked against composed image size tables (0xA0297A568).
P3_EXPECTED_CLASSES = {1: 0, 2: 3, 3: 5, 4: 1, 6: 6, 8: 4}


def _check_p3_table(img, code, entries):
    off = entries['p3_area_table'] - UNIT_AT
    require(struct.unpack_from('<H', code, off)[0] == 1, 'AF conversion expects the DX row first')
    seen = set()
    for i in range(6):
        slot, cls, win_w, win_h, ox, oy, vw, vh, fx_x0, fx_y0, p8, p10 = struct.unpack_from('<12H', code, off + 24 * i)
        seen.add(slot)
        require(cls == P3_EXPECTED_CLASSES.get(slot), f'P3 area class mismatch for slot {slot}')
        ptr = struct.unpack_from('<Q', img.new, data_off(0xA0297A568 + slot * 8))[0]
        tbl_w, tbl_h = struct.unpack_from('<HH', img.new, data_off(ptr))
        require((vw, vh) == (tbl_w, tbl_h), f'P3 L size mismatch for slot {slot}: {(vw, vh)} vs {(tbl_w, tbl_h)}')
        require(fx_x0 == ox + (win_w - vw) // 2 - 12 and fx_y0 == oy + (win_h - vh) // 2 - 8, f'P3 FX origin for slot {slot}')
        require(fx_x0 % 8 == 0 and vw % 16 == 0 and p8 == ((vw + 63) & ~63), f'P3 alignment for slot {slot}')
        want_p10 = (((4 * vw + 2) // 3 + 63) & ~63)
        require(fx_y0 % 2 == 0 and vh % 2 == 0, 'Packed 4:2:0 chroma rows')
        if fx_x0 % 3:
            require((fx_x0, vw) in ((1432,5392), (1376,5504)), 'Packed vector phases')
            loads = (vw - 5) // 48
            require((fx_x0 // 3 * 4 & ~15) + (loads - 1) * 64 + 80 <= 11008, 'Packed vector read range')
            require(fx_x0 > 0 and fx_x0 + vw <= 8256 and fx_y0 + vh <= 5504 and vw >= 8,
                    f'Packed source bounds for slot {slot}')
        require(p10 == want_p10, f'P3 10-bit pitch for slot {slot}')
    require(seen == set(P3_EXPECTED_CLASSES), 'P3 area table slots')


def apply(img, unit):
    code, entries = unit('area-retouch')
    require(len(code) <= 0x2000, 'Retouch fixes unit size')
    _check_p3_table(img, code, entries)
    img.put(UNIT_AT, code, 'Retouch preview geometry and Uncropped single-picture retouch fixes', expect_zero=True)
    img.put(0x40B9F000, bytes(24), 'Trim active request, command and member', expect_zero=True)
    for at in (0x40EA9C0C, 0x40EA9C28):
        img.put(at, struct.pack('<I', 0xA9BF03FE), 'Retain SFLT job beside LR in existing 16-byte frame',
                expect=struct.pack('<I', 0xF81F0FFE))
    sizes = trim_sizes.apply(img)
    hooks = []
    for va, word, name, link, purpose in SITES:
        img.put(va, branch(va, entries[name], link=link), purpose, expect=struct.pack('<I', word))
        hooks.append(dict(site=hex(va), stock=f'{word:08x}', entry=hex(entries[name]), link=link))
    # Overlay calls uncropped_nef_slot in the reviewed parent at 0x40B9D088.
    require(entries['af_parse_start'] == 0x40B9ED00 and entries['af_promote'] == 0x40B9ED20,
            'Uncropped RAW parser AF entry points changed')
    require(hashlib.sha256(code[:0x400]).hexdigest() == 'beea5020f1b63f2c47b6ba05a6627d082c271f745839dd4b6824a2179e515856',
            'Review the overlay dependency on uncropped_nef_slot')
    extra, symbols = unit('area-overlay')
    require(len(extra) <= 0xF80, 'Overlay code reaches working state')
    img.put(0x40B9B000, extra, 'NEF pair verification, development and common preview field', expect_zero=True)
    img.put(0x40B9BF80, bytes(24), 'Overlay first preview dimensions and key', expect_zero=True)
    for va, word, name in OVERLAY:
        img.put(va, branch(va, symbols[name], link=True), 'NEF overlay ' + name, expect=struct.pack('<I', word))
        hooks.append(dict(site=hex(va), stock=f'{word:08x}', entry=hex(symbols[name]), link=True))
    # Uses the same pinned Uncropped NEF helper as the overlay unit.
    hlg, hlg_symbols = unit('area-hlg-develop')
    require(len(hlg) <= 0xB80, 'HLG develop code reaches working state')
    img.put(0x40B9A400, hlg, 'HLG uncropped NEF full development and completion check', expect_zero=True)
    img.put(0x40B9AF80, bytes(24), 'HLG in-flight job and completion latch', expect_zero=True)
    require(entries['trim_map'] == 0x40B9EA00 and entries['uncropped_nef_slot'] == 0x40B9D088,
            'HLG and Trim hook dispatch changed')
    for va, word, name in ((0x407CA634, 0x94002855, 'hlg_save'),
                           (0x40EAA4EC, 0x97FF6034, 'hlg_submit'),
                           (0x407C8FEC, 0x94002DE7, 'hlg_effect'),
                           (0x40EAE514, 0x94001D76, 'hlg_transfer_fail'),
                           (0x40EAE564, 0x94001D62, 'hlg_transfer_fail')):
        img.put(va, branch(va, hlg_symbols[name], link=True), 'Single HLG ' + name, expect=struct.pack('<I', word))
        hooks.append(dict(site=hex(va), stock=f'{word:08x}', entry=hex(hlg_symbols[name]), link=True))
    small, symbols = unit('area-c120')
    require(len(small) <= 0x7A0, 'C120 unit reaches reserved tail')
    img.put(0x40B9F020, small, 'C120 NEF processing dimensions, visible window and S output', expect_zero=True)
    for va, word, name, link in C120:
        img.put(va, branch(va, symbols[name], link=link), 'C120 single NEF ' + name, expect=struct.pack('<I', word))
        hooks.append(dict(site=hex(va), stock=f'{word:08x}', entry=hex(symbols[name]), link=link))
    return dict(c120_bytes=len(small), hlg_bytes=len(hlg), overlay_bytes=len(extra), unit_at=hex(UNIT_AT), bytes=len(code), hooks=hooks, trim_sizes=sizes)
