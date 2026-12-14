"""Extend the factory Trim page to L/M/S files from the three added image areas."""
import struct

from patches.z8patch.image import data_off, movk, movz
from patches.z8prores.package import require

SIZE_TABLE = 0x42B1D4D8
LIMIT_TABLE = 0x42B1D82C
NEW_SIZES = 0x40B9F800
NEW_LIMITS = 0x40B9F900
STOCK_COUNT = 18
RATIOS = ((3, 2), (4, 3), (5, 4), (1, 1), (16, 9))


def largest_box(width, height, num, den):
    # Largest exact target aspect with both dimensions divisible by eight.
    scale = min(width // (8 * num), height // (8 * den)) * 8
    return num * scale, den * scale


def apply(img):
    sizes = []
    for slot in (2, 3, 6):
        table = struct.unpack_from('<Q', img.new, data_off(0xA0297A568 + 8 * slot))[0]
        sizes.extend(struct.iter_unpack('<HH', img.new[data_off(table):data_off(table) + 12]))
    stock = bytes(img.new[data_off(SIZE_TABLE):data_off(SIZE_TABLE) + STOCK_COUNT * 8])
    old_sizes = {(w, h) for w, h, _ in struct.iter_unpack('<HHI', stock)}
    require(len(set(sizes)) == 9 and old_sizes.isdisjoint(sizes), 'Trim source sizes overlap')
    size_rows = stock + b''.join(struct.pack('<HHI', w, h, idx)
                                 for idx, (w, h) in enumerate(sizes, STOCK_COUNT))
    count = STOCK_COUNT + len(sizes)
    stock_stride = STOCK_COUNT * 20
    limit_rows = bytearray()
    for orientation in (0, 1):
        offset = data_off(LIMIT_TABLE) + orientation * stock_stride
        limit_rows.extend(img.new[offset:offset + stock_stride])
        for w, h in sizes:
            for a, b in RATIOS:
                box = largest_box(w, h, b, a) if orientation else largest_box(w, h, a, b)
                limit_rows.extend(struct.pack('<HH', *box))
    require(NEW_SIZES + len(size_rows) <= NEW_LIMITS and NEW_LIMITS + len(limit_rows) <= 0x40BA0000,
            'Trim tables exceed reserved space')
    img.put(NEW_SIZES, size_rows, 'Trim source dimensions and indices', expect_zero=True)
    img.put(NEW_LIMITS, limit_rows, 'Trim per-source maximum boxes, two orientations', expect_zero=True)

    def table_ptr(lo, hi, rd, before, after):
        img.put(lo, movz(rd, after & 0xffff), 'Trim table address low', expect=movz(rd, before & 0xffff))
        img.put(hi, movk(rd, after >> 16, 16), 'Trim table address high', expect=movk(rd, before >> 16, 16))

    def immediate(pc, old_word, old_imm, new_imm, purpose):
        require((old_word >> 10) & 0xfff == old_imm, 'Unexpected original immediate')
        new = (old_word & ~(0xfff << 10)) | (new_imm << 10)
        img.put(pc, struct.pack('<I', new), purpose, expect=struct.pack('<I', old_word))

    table_ptr(0x405673BC, 0x405673C4, 9, SIZE_TABLE, NEW_SIZES)
    immediate(0x405673FC, 0xF100491F, STOCK_COUNT, count, 'Trim source lookup count')
    # enable-zoom, zoom transition, size clamp, and convert target box to index
    for cmp_pc, cmp_word, bound, ptr, rd, stride_pc, stride_rd in (
        (0x40567B28, 0x7100459F, 17, 0x40567B30, 13, 0x40567B38, 10),
        (0x405685BC, 0x7100495F, 18, 0x405685C4, 12, 0x405685CC, 11),
        (0x405691E0, 0x7100455F, 17, 0x405691E8, 11, 0x405691F0, 9),
        (0x40569680, 0x7100445F, 17, 0x40569688, 8, 0x40569690, 9),
    ):
        immediate(cmp_pc, cmp_word, bound, bound + len(sizes), 'Trim source-index bound')
        table_ptr(ptr, ptr + 4, rd, LIMIT_TABLE, NEW_LIMITS)
        img.put(stride_pc, movz(stride_rd, count * 20, w=True), 'Trim orientation stride',
                expect=movz(stride_rd, stock_stride, w=True))
    return sizes
