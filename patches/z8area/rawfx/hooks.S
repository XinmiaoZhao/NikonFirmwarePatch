// Uncropped RAW (photo shooting menu > Image area, third row).
// When on, every photo image area records the full FX RAW (8280 x 5520 at 0, 0); the JPEG, the previews,
// live view and AF keep the chosen area, and the JPEG keeps its place in the full frame.
//
// Switch: bit 3 of the tagged value 0x10..0x1F in DS 0x06001727 (word at 0xA03D6C750). The quick picker
// keeps its three area bits below it. No private RAM: every decision reads stock DS words, so a warm
// restart or a bank change is followed at the next shot.
//
// Geometry rule. The descriptor 0x41059858 fills M+0x270 (full frame, RAW window, window origin, JPEG
// rectangle) from the area tables. A block is "full FX" when the window equals the full frame, the
// origin is 0 and the area is not FX (stock geometry has window == full frame only for FX, area 0).
//  - a new shot (0x40EC8D10) gets the full-FX block when the switch is on, the release mode is not
//    C15/C30/C60/C120, the shot is not a high-speed frame (M+0 != 3) and the kind is 0;
//  - any other run of the descriptor on an M block keeps the shape the block already has, so a NEF read
//    back from the card (its CropHiSpeed and CropArea fill the same block) keeps its own geometry;
//  - the functions that size RAW buffers from the area tables (window, readout, 1/4 RAW, RAW output) use
//    area 0 when their M block is full FX. Area loads are replaced one for one by helpers that change
//    only the destination register and keep NZCV.
.text
.macro addr r, low, mid, high=0
    movz    \r, #\low
    movk    \r, #\mid, lsl #16
    movk    \r, #\high, lsl #32
.endm

// Branch to \label unless the switch is on and the release mode is not a C mode. Uses x16, x17, keeps NZCV.
// (No photo/video test: the shot-setup site and the kind/M+0 tests already limit it to still shots, and
// DS 2200 is the release family. Submode 2126 persists after leaving burst.)
.macro unless_active label
    ldr     x16, .Lraw_pref
    ldr     w17, [x16]
    and     w17, w17, #0xfffffff8
    sub     w17, w17, #0x18
    cbnz    w17, \label                    // not 0x18..0x1F
    ldr     x16, .Lrelease_family
    ldr     w17, [x16]
    sub     w17, w17, #1
    cbnz    w17, 98f                       // S, timer etc. ignore stale C submode
    add     x16, x16, #8, lsl #12
    ldr     w17, [x16, #0x550]             // DS 2126
    sub     w17, w17, #3
    lsr     w17, w17, #2
    cbz     w17, \label
98:
.endm

// \dst = area for RAW geometry of the M block at \base: 0 when the block is full FX, else M+0x26c.
.macro raw_area name, base, dst
.global \name
\name:
    stp     x16, x17, [sp, #-16]!
    ldr     w16, [\base, #0x270]
    cbz     w16, 1f
    ldr     w17, [\base, #0x274]
    eor     w17, w17, w16
    cbnz    w17, 1f
    ldr     w17, [\base, #0x278]
    cbnz    w17, 1f
    mov     \dst, wzr
    ldp     x16, x17, [sp], #16
    ret
1:  ldr     \dst, [\base, #0x26c]
    ldp     x16, x17, [sp], #16
    ret
.endm

    raw_area raw_area_x1_w0, x1, w0
    raw_area raw_area_x1_w1, x1, w1
    raw_area raw_area_x19_w0, x19, w0
    raw_area raw_area_x20_w0, x20, w0
    raw_area raw_area_x20_w1, x20, w1
    raw_area raw_area_x21_w1, x21, w1
    raw_area raw_area_x22_w1, x22, w1
    raw_area raw_area_x23_w1, x23, w1
    raw_area raw_area_x24_w1, x24, w1
    raw_area raw_area_x25_w1, x25, w1

// Block sizes 0x41048A48 / 0x41048AC4 read the area from a parameter copy (x19+4), not from M.
// w0 = 0 when the switch is active, else [x19+4]. Keeps every other register and NZCV.
.global raw_area_param
raw_area_param:
    stp     x16, x17, [sp, #-16]!
    ldr     w0, [x19, #4]
    cbz     w0, 1f
    unless_active 1f
    mov     w0, wzr
1:  ldp     x16, x17, [sp], #16
    ret

// ---- retouch: an Uncropped NEF is retouched as an FX NEF without grey maps (12-09 full-frame retouch) -----------------
// An Uncropped NEF holds the full FX RAW (8280 x 5520 at 0, 0) but its SubIFD3 grey map (and the map margins in its
// MakerNote, M+0x6a0/6a1) covers only the chosen area: DX 480 x 290 (margins 96 / 34), 1:1 320 x 256 (64 / 0), 4:3
// 336 x 256, 2.39 384 x 160, XPan 384 x 144, 16:9 384 x 216, where an FX NEF has 384 x 256. Developed in the area's
// frame from the full RAW (07.21.i3) the DX and 1:1 pictures came out banded and dark on the camera; developed as FX
// with the file's map the map fields of the MIPU request follow the area and the map's content covers the area only
// (Z8FirmwareAnalysis research/still_format_20261106/uncropped_fullframe_fix_20261209). So for retouch such a NEF
// becomes an FX NEF without grey maps, as stock treats a NEF whose SubIFD3 is 0 x 0 (published pre-capture NEFs): the
// complete-parse exit (uncrop_m, below) sets the area slot to 0 (FX), the develop rectangle to the FX one (12, 8) ..
// (8268, 5512) and the counts of the retouch SubIFD3 / SubIFD4 descriptors to 0, only for a parse that fills those
// descriptors (M+0x2558 = 0xA0476CD18: the retouch parses, each after 0x407D4480) of a NEF (non-empty develop
// rectangle) of a slot in FULLFRAME_MASK with full frame and RAW window 8280 x 5520 at (0, 0). Stock code then takes
// its 0 x 0 branches (0x407D47D4, 0x407C7EC8, 0x407CA3EC: buffers released, no map attached, the MIPU map block
// skipped at 0x40E839E4). The develop requests are those of an FX NEF without grey maps.
// The work record's RAW size still comes from the file's attribute block (0x407CF23C, the area's nominal window), so
// raw_job_fix gives an FX M (slot 0, full frame and window 8280 x 5520 at 0, 0, a develop rectangle) the full RAW
// 8280 x 5520 before the stock copy to the reader; an FX NEF already has it. Expected preview sizes, eligibility and
// the playback attribute block keep the file's own area (its embedded previews are the area's).
// FULLFRAME_MASK is the one switch: an Uncropped NEF of a slot outside it is not converted and the RAW reader
// refuses it at its size check (0x407D4A38/48), as stock does (07.26.i4 behaviour for DX and 1:1). The 07.21.i3
// full-decode area develop (record := the physical window, develop in the area's rectangle, also 07.26.i4 for
// 4:3, 2.39, 16:9 and XPan) is gone: with every Uncropped slot in the mask no M reaches it.
#define FULLFRAME_MASK 0x15e               // 1 DX, 2 4:3, 3 2.39, 4 16:9, 6 XPan, 8 1:1

    .balign 4
// The nominal RAW window the attribute block gives an Uncropped NEF of each slot (0x407CF23C from the internal
// area and the visible size; the area tables' window): DX, 1:1, 4:3, 2.39, 16:9, XPan. 0-terminated.
uncrop_nominal:
    .hword 5408, 3608, 5520, 5520, 7360, 5520, 8280, 3472, 8280, 4656, 8280, 3064, 0, 0

// x10 = M, x11 = the work record's RAW (w, h) halfwords (+0x39a). An FX-geometry NEF M (slot 0, full frame and
// RAW window 8280 x 5520 at 0, 0, a develop rectangle) whose record holds an Uncropped area's nominal window
// gets the full RAW 8280 x 5520, the size of its SubIFD and of an FX NEF's record. A genuine FX NEF already
// has it; a cropped NEF (window = the area's), a JPEG or HEIF M (no develop rectangle) and any other record
// size are left alone. Uses x10, x11 and NZCV.
fx_size:
    stp     x2, x3, [sp, #-32]!
    stp     x4, x5, [sp, #16]
    ldr     w2, [x10, #0x26c]
    cbnz    w2, 9f                         // area slot: not converted
    movz    w3, #8280
    movk    w3, #5520, lsl #16
    ldr     w2, [x10, #0x270]              // full frame
    cmp     w2, w3
    b.ne    9f
    ldr     w2, [x10, #0x274]              // RAW window
    cmp     w2, w3
    b.ne    9f
    ldr     w2, [x10, #0x278]              // window origin
    cbnz    w2, 9f
    ldr     w2, [x10, #0x280]
    ldr     w4, [x10, #0x284]
    orr     w2, w2, w4
    cbz     w2, 9f                         // no develop rectangle: a JPEG or HEIF M
    ldrh    w2, [x11]
    ldrh    w4, [x11, #2]
    orr     w2, w2, w4, lsl #16
    adr     x4, uncrop_nominal
1:  ldr     w5, [x4], #4
    cbz     w5, 9f
    cmp     w5, w2
    b.ne    1b
    strh    w3, [x11]
    lsr     w3, w3, #16
    strh    w3, [x11, #2]
9:  ldp     x4, x5, [sp, #16]
    ldp     x2, x3, [sp], #32
    ret

// x8 = work record, x10 = M. Uses x10, x11 and NZCV (dead at both sites: 0x407C6A90 sets the flags before any
// use, and 0x407C7108 follows a call).
raw_job_fix:
    add     x11, x8, #0x39a
    b       fx_size

// 0x407C6A58 (NEF processing): ldr x8, [x22, #0x18], the work record. x9 = M (0x407C6A80 reads M+0x2a4
// through it); x10 is written at 0x407C6A60 before any read.
.global raw_job_cmd
raw_job_cmd:
    ldr     x8, [x22, #0x18]
    mov     x10, x9
    b       .Lfx_command

// 0x407C7108 (0x040E0004 save): ldrh w9, [x0, #0x39a]. x0 = work record, x21 = command, x23 = M (allocated
// at 0x407C683C), [sp+0x2e4] = 0x407BFDB4 result. Only for the executing state (+8 == 2), a NEF source
// (+0x10 == 1) and [sp+0x2e4] == 0. x8 is written at 0x407C710C before any read.
.global raw_job_save
raw_job_save:
    ldr     w9, [x21, #8]
    cmp     w9, #2
    b.ne    1f
    ldr     w9, [x21, #0x10]
    cmp     w9, #1
    b.ne    1f
    ldr     w9, [sp, #0x2e4]
    cbnz    w9, 1f
    mov     x8, x0
    mov     x10, x23
    mov     x9, x30
    bl      raw_job_fix
    mov     x30, x9
1:  ldrh    w9, [x0, #0x39a]
    ret

// ---- retouch: XPan eligibility -----------------------------------------------------------------------
// XPan is image-area slot 6, whose stock CropHiSpeed code is 13 (a stock video-crop slot Z8 never uses for
// stills). Read back, 13 becomes internal area 7 (descriptor word bits 4..7), and 0x406C2DE4 marks internal
// 7 and 13 with descriptor bit 10, a class that retouch refuses for most single-picture items; Trim (mode 2)
// and the overlay items (mode 5) do not test it. For internal area 7 with the XPan visible size 8256 x 3048
// (attribute +0x0c) the class no longer refuses the items Z8 offers for a still: 0 D-Lighting, 3 Monochrome,
// 6 NEF (RAW) processing, 7 Resize, 9 Straighten, 10 / 11 Distortion control (auto / manual) and
// 15 Perspective control. The rest of the eligibility function still runs (file state, ownership, the lens
// and file conditions of mode 10). A stock 16:9 frame grab (code 13, 3856 x 2176) and internal 13 (codes 14,
// 15, 19, 20) stay refused; the bit itself and its other readers stay stock. The descriptor holds no file
// code, so code 8 (internal 7 too, not written by Z8 stills) with the XPan size would pass as well; re-reading
// the file here would re-enter the file service from the eligibility and list paths. The RAW reader still
// checks width and height.
#define XPAN_MODES 0x8ec9                  // bits 0, 3, 6, 7, 9, 10, 11, 15

// 0x407A2898: bl 0x407B5C78 (bit 10 of the file [x0]) in the eligibility function, w20 = the retouch mode.
.global xpan_mode_class
xpan_mode_class:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    stp     x19, x21, [sp, #16]
    mov     x19, x0
    bl      original_407B5C78
    mov     w21, w0
    tbz     w21, #0, 9f                    // not in the class
    cmp     w20, #15
    b.hi    9f
    mov     w8, #XPAN_MODES
    lsr     w8, w8, w20
    tbz     w8, #0, 9f                     // a mode that keeps the stock refusal
    ldr     w0, [x19]
    bl      original_407B9668              // the file's descriptor object (as 0x407B5C78)
    cbz     x0, 9f
    mov     x19, x0
    bl      original_4085C19C              // lock; returns the attribute block
    ldr     w8, [x0]
    ubfx    w8, w8, #4, #4                 // internal area
    cmp     w8, #7
    b.ne    8f
    ldr     w8, [x0, #0xc]                 // visible width | height << 16
    mov     w9, #8256
    movk    w9, #3048, lsl #16
    cmp     w8, w9
    csel    w21, wzr, w21, eq
8:  mov     x0, x19
    bl      original_4085AA7C              // unlock
9:  mov     w0, w21
    ldp     x19, x21, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret

// 0x407A1FD8: bl 0x406BC6E0 (bit 10 of the attribute block x0) in the retouch selection list 0x407A1DA0
// (x22 = its context, selector byte at +0x3d0); the result greys the row at 0x407A25F0. For the NEF
// processing selectors 0x0D, 0x2D and 0x3C an internal-area-7 file of the XPan visible size gives 0. Like
// the stock reader it changes only w0 and w8 (the caller masks w0 and reloads w8 at 0x407A1FDC); it also
// keeps NZCV. x0 stays the attribute pointer until the result is set.
.global xpan_list_class
xpan_list_class:
    ldrb    w8, [x0, #1]
    tbz     w8, #2, 0f                     // bit 10 clear: 0, as stock
    ldr     w8, [x0]
    ubfx    w8, w8, #4, #4
    sub     w8, w8, #7
    cbnz    w8, 1f                         // not internal area 7
    ldrh    w8, [x0, #0xc]
    sub     w8, w8, #2, lsl #12
    sub     w8, w8, #0x40
    cbnz    w8, 1f                         // visible width 8256
    ldrh    w8, [x0, #0xe]
    sub     w8, w8, #3048
    cbnz    w8, 1f                         // visible height 3048
    ldrb    w8, [x22, #0x3d0]
    sub     w8, w8, #0x0d
    cbz     w8, 0f
    sub     w8, w8, #(0x2d - 0x0d)
    cbz     w8, 0f
    sub     w8, w8, #(0x3c - 0x2d)
    cbz     w8, 0f
1:  mov     w0, #1
    ret
0:  mov     w0, wzr
    ret

// ---- retouch: preview class and RAW size of the new image areas ------------------------------------
// A retouch job keeps its source's preview class in M+0x28c (0 3:2, 1 16:9, 2 5:4, 3 4:3, 4 1:1, 5 2.39,
// 6 XPan), which sizes the previews it requests. Stock code takes the class from the slot table 0x440E98B0
// (4:3 slot 2 -> 2, 2.39 slot 3 -> 0, XPan slot 6 -> 1, the 16:9 video crop of that slot) or from the
// width / height ratio of the input (2.39 and XPan wrap to 4). For a source of a new area the stores below
// write the class its shots use (0x40F2F96C): 4:3 3, 2.39 5, XPan 6. Every other source (FX, DX, 16:9,
// 1:1, a stock frame grab, any other geometry) keeps the stock value. Trim keeps its target class
// (0x407C075C): the 0x040E0004 stores below skip kind 4 as stock does.
//
// Source test (area_match), on the M parsed from the source file: its slot, full frame 8280 x 5520 and RAW
// window are those of a new area, the window being the area's own at its origin or, for Uncropped RAW, the
// full frame at (0, 0). Stock Z8 has no geometry for slots 2 and 3, and its slot 6 window is 3856 x 2176.
// Then the visible size: a NEF M has the develop rectangle M+0x280..+0x287, which must lie in the window
// and have the area's size. A JPEG or HEIF M leaves the rectangle zero; where the site has the work record
// of the same source, its +0x39a/+0x39c (the JPEG's own size) must be the area's L, M or S size, and
// elsewhere the window decides.
//
// An Uncropped NEF read for retouch is an FX M by then (uncrop_m), so area_match does not match it and its class
// is the stock one, 0. An unconverted M (the overlay preview's, parsed without the retouch descriptors at
// 0x407D5F44) keeps the area class above.
//
// Multi-picture operands (overlay, lighten / darken, motion blend), 12-09 (MULTI_FULLFRAME 1): an Uncropped NEF is an
// FX NEF here too, so two operands develop at the same 8256 x 5504. Three places, all on the retouch side:
//  - pairing (0x4079630C and the first-picture store at 0x407953D4..0x4079551C): the class, area and visible size it
//    reads for an Uncropped L NEF are FX's (pair_* below), so it pairs with FX NEFs and other Uncropped NEFs of any
//    area, and is refused with the switch-off files of its area and every other non-FX picture, as stock FX is;
//  - the operands' post-parse setup 0x407D6598 writes the slot from the playback descriptor (0x407D6724); a converted
//    M keeps slot 0 there (slot_site; also at the same store 0x407D18E0 of 0x407D1724, inert: see slot_site);
//  - the operand sites (fix=1) give a converted operand the full RAW size in its work record with fx_size (the
//    reader then reads its 8280 x 5520 SubIFD) and the class stock gives an FX record (OP_FX_CLASS).
// After the pair check the lighten / darken service compares only the size tier (0x407CFD58: the first's tier at
// 0xA0476CE88 + 0x1c against M+0x298 of the second), which an Uncropped L NEF shares with FX L.
#define MULTI_FULLFRAME 1
// The class the operand sites' stock code gives an 8280 x 5520 record: (w << 7) / h = 192 lies in (0xB7, 0xD2]
// (0x407CFD80..0x407CFE08), class 0, which the FX NEF operands store (8551 in every leg).
#define OP_FX_CLASS 0
//
// Each site's str becomes a b to its trampoline, which keeps x0-x30, SP, NZCV and the SIMD registers, does
// the store (with the class it chose) and returns with b to the next instruction.

// Single-picture kinds (command +0xc) of the 0x040E0004 save: 1 D-Lighting, 5/6/7 Monochrome, 18 Resize,
// 20 Straighten, 21/22 Distortion control auto/manual, 26 Perspective control (immediates stored by the
// save leaves of modes 0, 3, 7, 9, 10, 11 and 15). Kind 4 (Trim) never reaches these stores.
#define RETOUCH_KINDS 0x047400e2

    .balign 4
// slot, class (0xffff: keep), RAW window w/h, window origin x/y, visible L, M and S w/h
area_rows:
    .hword 1, 0xffff, 5408, 3608, 1436,  956, 5392, 3592, 4032, 2688, 2688, 1792   // DX
    .hword 2,      3, 7360, 5520,  460,    0, 7344, 5504, 5504, 4128, 3664, 2752   // 4:3
    .hword 3,      5, 8280, 3472,    0, 1024, 8256, 3456, 6192, 2592, 4128, 1728   // 2.39
    .hword 6,      6, 8280, 3064,    0, 1228, 8256, 3048, 6192, 2280, 4128, 1520   // XPan
#define AREA_ROWS 4
#define ROW 24

// x7 = M, x6 = the source's own (w, h) halfwords or 0. x4 = the matching row of area_rows, or 0.
// Uses x0-x4 and NZCV; no stack.
area_match:
    adr     x4, area_rows
    ldr     w0, [x7, #0x26c]               // slot
    mov     w1, #AREA_ROWS
1:  ldrh    w2, [x4]
    cmp     w2, w0
    b.eq    2f
    add     x4, x4, #ROW
    subs    w1, w1, #1
    b.ne    1b
    b       9f
2:  mov     w1, #8280
    movk    w1, #5520, lsl #16
    ldr     w0, [x7, #0x270]               // full frame
    cmp     w0, w1
    b.ne    9f
    ldr     w0, [x7, #0x274]               // RAW window
    ldr     w2, [x7, #0x278]               // its origin
    cmp     w0, w1
    b.ne    3f
    cbz     w2, 4f                         // Uncropped RAW: the full frame at (0, 0)
    b       9f
3:  ldr     w1, [x4, #4]
    cmp     w0, w1
    b.ne    9f                             // not the area's window
    ldr     w1, [x4, #8]
    cmp     w2, w1
    b.ne    9f                             // not at the area's origin
4:  ldr     w0, [x7, #0x280]
    ldr     w1, [x7, #0x284]
    orr     w0, w0, w1
    cbz     w0, 6f                         // no develop rectangle: a JPEG or HEIF M
    ldrh    w0, [x7, #0x280]               // left
    ldrh    w1, [x7, #0x284]               // right (exclusive)
    cmp     w0, w1
    b.hs    9f
    ldrh    w2, [x7, #0x274]
    cmp     w1, w2
    b.hi    9f                             // past the window
    sub     w3, w1, w0
    ldrh    w0, [x7, #0x282]               // top
    ldrh    w1, [x7, #0x286]               // bottom (exclusive)
    cmp     w0, w1
    b.hs    9f
    ldrh    w2, [x7, #0x276]
    cmp     w1, w2
    b.hi    9f
    sub     w1, w1, w0
    orr     w3, w3, w1, lsl #16
    ldr     w0, [x4, #12]                  // visible L
    cmp     w3, w0
    b.ne    9f
    ret
6:  cbz     x6, 8f                         // no size at this site: the window decides
    ldrh    w0, [x6]
    ldrh    w1, [x6, #2]
    orr     w0, w0, w1, lsl #16
    ldr     w1, [x4, #12]
    cmp     w0, w1
    b.eq    8f
    ldr     w1, [x4, #16]
    cmp     w0, w1
    b.eq    8f
    ldr     w1, [x4, #20]
    cmp     w0, w1
    b.ne    9f
8:  ret
9:  mov     x4, xzr
    ret

// Trampoline \name of "str \v, [\m, #0x28c]"; returns to original_\next (the site + 4).
//   \o: the same source's work record: none, a register, or global ([0xA047BFE50], as 0x407DBB40 returns).
//   \cmd: none, or the 0x040E0004 command, whose kind must be one of RETOUCH_KINDS.
//   \fix: 1 also gives a converted Uncropped NEF operand the full RAW size in O (fx_size) and the FX class, if
//         MULTI_FULLFRAME.
// Keeps x0-x30, SP (80 bytes, 16-aligned, released), NZCV and the SIMD registers.
.macro class_site name, next, m, v, o=none, cmd=none, fix=0
.global \name
\name:
    sub     sp, sp, #80
    stp     x0, x1, [sp]
    stp     x2, x3, [sp, #16]
    stp     x4, x5, [sp, #32]
    stp     x6, x7, [sp, #48]
    mov     x7, \m
    mov     w5, \v
.ifc \o, none
    mov     x6, xzr
.else
.ifc \o, global
    addr    x6, 0xfe50, 0x047b, 0xa
    ldr     x6, [x6]
.else
    mov     x6, \o
.endif
.endif
    mrs     x0, nzcv
    stp     x0, x30, [sp, #64]
    cbz     x6, 1f
    add     x6, x6, #0x39a
1:
.ifnc \cmd, none
    ldr     w0, [\cmd, #0xc]               // kind
    cmp     w0, #26
    b.hi    3f
    mov     w1, #(RETOUCH_KINDS & 0xffff)
    movk    w1, #(RETOUCH_KINDS >> 16), lsl #16
    lsr     w1, w1, w0
    tbz     w1, #0, 3f
.endif
    bl      area_match
    cbz     x4, 3f
    ldrh    w0, [x4, #2]
    cmp     w0, #7
    b.hi    2f                             // DX: the stock class
    mov     w5, w0
2:
3:
.if \fix && MULTI_FULLFRAME
    cbz     x6, 4f
    ldr     w0, [x6]                       // the record before
    stp     x10, x11, [sp, #-16]!
    mov     x10, x7
    mov     x11, x6
    bl      fx_size
    ldp     x10, x11, [sp], #16
    ldr     w1, [x6]
    cmp     w0, w1
    mov     w0, #OP_FX_CLASS
    csel    w5, w0, w5, ne                 // converted: the FX record's class, not the area window's
4:
.endif
    str     w5, [x7, #0x28c]
    ldp     x0, x30, [sp, #64]
    msr     nzcv, x0
    ldp     x6, x7, [sp, #48]
    ldp     x4, x5, [sp, #32]
    ldp     x2, x3, [sp, #16]
    ldp     x0, x1, [sp]
    add     sp, sp, #80
    b       original_\next
.endm

// Single picture. 0x407C6538: NEF processing (0x040E000C) cold entry, x9 = M, w10 = table class.
    class_site class_6538, 407C653C, x9, w10
// 0x407C7F18: 0x040E0004 save, new source M (x23) parsed from the file (only when a new M is allocated or
// the file changes, in whatever phase +8 the command is: no phase test), x21 = command, w8 = table class.
    class_site class_7f18, 407C7F1C, x23, w8, cmd=x21
// 0x407CC8D4: the same save, every call before the effect parameters (0x407C0090); w8 = ratio class of the
// input plane (4 for 2.39 and XPan, also for their Resize sizes).
    class_site class_c8d4, 407CC8D8, x23, w8, cmd=x21
// Multi picture, class only. 0x407D5F9C: composite preview from the slot table, x21 = M (w0 is live).
    class_site class_5f9c, 407D5FA0, x21, w8
// 0x407D8408: motion blend step 7 from the slot table, x20 = M.
    class_site class_8408, 407D840C, x20, w8
// 0x407D69E4: motion blend step 0 from the ratio of O (x0), x28 = M.
    class_site class_69e4, 407D69E8, x28, w8, o=x0
// Multi picture, one store per operand (each followed by the stock copy of O+0x39a and the RAW read).
// 0x407CFE14: overlay, first picture: x22 = M, O = [0xA047BFE50] (w0, w24 are live).
    class_site op_fe14, 407CFE18, x22, w8, o=global, fix=1
// 0x407D0B20: overlay, second picture: x24 = M, x27 = O.
    class_site op_0b20, 407D0B24, x24, w8, o=x27, fix=1
// 0x407D0060: lighten / darken, first picture: x23 = M, O = [0xA047BFE50].
    class_site op_0060, 407D0064, x23, w8, o=global, fix=1
// 0x407D0380: lighten / darken, second picture: x21 = M, x22 = O.
    class_site op_0380, 407D0384, x21, w8, o=x22, fix=1
// 0x407D7098: motion blend step 1: x21 = M, x22 = O.
    class_site op_7098, 407D709C, x21, w8, o=x22, fix=1
// 0x407D7C9C: motion blend step 4: x21 = M, x22 = O.
    class_site op_7c9c, 407D7CA0, x21, w8, o=x22, fix=1

// Descriptor entry (0x41059858; its first instruction moves to desc_stock).
.global desc_entry
desc_entry:
    stp     x29, x30, [sp, #-48]!
    stp     x19, x20, [sp, #16]
    str     x21, [sp, #32]
    mov     x19, x0
    mov     x20, x1
    mov     w21, wzr
    add     x8, x19, #4
    cmp     x8, x20
    b.ne    1f                             // not an M+0x26c / M+0x270 pair
    ldr     w8, [x20]
    cbz     w8, 1f
    ldr     w9, [x20, #4]
    cmp     w9, w8
    b.ne    1f
    ldr     w9, [x20, #8]
    cbnz    w9, 1f
    ldr     w9, [x19]
    cmp     w9, #0
    cset    w21, ne
1:  mov     x0, x19
    mov     x1, x20
    bl      desc_stock
    cbz     w21, 2f
    mov     x0, x20
    mov     x1, x19
    bl      full_fx
2:  ldr     x21, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// Shot setup 0x40EC8D10: bl 0x41059858 with x0 = M+0x26c, x1 = M+0x270.
.global desc_shot
desc_shot:
    stp     x29, x30, [sp, #-48]!
    stp     x19, x20, [sp, #16]
    str     x21, [sp, #32]
    mov     x19, x0
    mov     x20, x1
    mov     w21, wzr
    add     x8, x19, #4
    cmp     x8, x20
    b.ne    1f
    ldr     w8, [x19]                      // area
    cbz     w8, 1f
    ldr     w8, [x19, #0x44]               // kind (M+0x2b0)
    cbnz    w8, 1f
    sub     x8, x19, #0x26c
    ldr     w8, [x8]                       // M+0: 3 = high-speed frame capture
    cmp     w8, #3
    b.eq    1f
    unless_active 1f
    mov     w21, #1
1:  mov     x0, x19
    mov     x1, x20
    bl      desc_stock
    cbz     w21, 2f
    mov     x0, x20
    mov     x1, x19
    bl      full_fx
2:  ldr     x21, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

desc_stock:
    str     x22, [sp, #-0x30]!
    b       original_4105985C

// x0 = descriptor output. RAW window := full frame at (0, 0); the JPEG centre, top-left and bottom-right
// move by the old origin, so the JPEG stays where it was in the full frame. The stock body leaves the
// rectangle zero for JPEG M/S and for context +0x28 >= 2; a zero rectangle stays zero.
full_fx:
    ldrh    w8, [x0, #8]
    ldrh    w9, [x0, #10]
    ldr     w10, [x0]
    str     w10, [x0, #4]
    str     wzr, [x0, #8]
    ldr     w10, [x0, #0x10]
    ldr     w11, [x0, #0x14]
    orr     w10, w10, w11
    cbz     w10, 1f
    .irp o, 0xc, 0x10, 0x14
    ldrh    w10, [x0, #\o]
    add     w10, w10, w8
    strh    w10, [x0, #\o]
    ldrh    w10, [x0, #\o+2]
    add     w10, w10, w9
    strh    w10, [x0, #\o+2]
    .endr
1:  ret

// ---- NEF CropArea of an Uncropped shot, and its read-back (12-08) ----------------------------------------
// NX Studio 1.11 decodes only CropArea's height + 16 rows from the top of the RAW and takes the picture at
// CropArea's x / y, so an Uncropped NEF whose MakerNote 0x0045 CropArea holds the JPEG rectangle develops with
// a smeared lower part (DX y 964, 2.39 1032, XPan 1236). Written as the full FX area (12, 8, 8256, 5504) the
// whole FX frame develops correctly (hsfc-nef nx_studio_hn_nef_20261207, files E2 / E3).
//
// Writers. MakerNote 0x0045 (0x406E9B90, table 0x440CD4B8) and NEFInfo 0x000B (0x406E7420, table 0x440CDD58)
// both take the JPEG rectangle's endpoints with "add xN, x9, #0x280" (x9 = M); the stock leaves then derive
// origin and size, and 0x000B its CRC-16. For a single-shot Uncropped M the pointer is the constant full FX
// endpoints instead. Only NEFs carry these two tags (camera JPEG and HEIF MakerNotes have no 0x0045). The JPEG,
// CropHiSpeed, the previews, the XMP crop and SubIFD 3 keep their values, and M keeps the JPEG rectangle for
// the writers after these. Single-shot Uncropped M: M+0 != 3 (not a high-speed frame), kind M+0x2b0 = 0, slot
// M+0x26c 1, 2, 3, 4, 6 or 8, full frame and RAW window 8280 x 5520, window origin 0 (stock geometry has a full
// window only in FX, slot 0). Each site's add becomes a b to its trampoline, which keeps every other register
// and NZCV and returns with b to the next instruction.
//
// Read-back. The camera keeps working in the JPEG's frame: the two parse exits put the area's size and JPEG
// rectangle back where the new CropArea gave the full FX one, so the info page, Resize, the retouch eligibility
// (XPan's 8256 x 3048), the AF frame and every other reader see what they saw with the old tag (executed in
// image-area uncropped_nx_playback_mark_20261207: the parsed objects then equal the old file's byte for byte).
//  - profile-0 exit 0x406C92D0 (types 1 and 2, 0x440C7098 / 0x440C70E8): result bit 0 set, P = [request+8]
//    of a "NIKON Z 8" file with a physical 8280 x 5520 RAW, CropHiSpeed (code, 8280, 5520, 8280, 5520, 0, 0)
//    for code 2, 3, 4, 6, 13 or 17 (slot 1, 2, 3, 4, 6, 8), size tier P+0x48 1..3 and CropArea size P+8 / P+0xc
//    8256 x 5504: P+8 / P+0xc := the slot's size of that tier (0x4106195C). A CropArea already of that size
//    (an Uncropped NEF of an earlier package) is left alone.
//  - complete-parse exit 0x406CB384 (w23 = result, x25 = M): result bit 0 set, slot 1/2/3/4/6/8, size tier
//    M+0x29c = 0 (L), full frame and window 8280 x 5520 at (0, 0) and the full FX endpoints at M+0x280: the
//    endpoints := the slot's L rectangle, origin 0x41061A98(slot) plus half the difference of the window
//    0x41061A4C(0, slot, 0) and the L size 0x4106195C(slot, 0). M and S keep the full endpoints, as the
//    Uncropped geometry of those tiers has none (shots write a zero rectangle).

    .balign 8
full_endpoints:
    .hword 12, 8, 8268, 5512                // FX: (12, 8) .. (8268, 5512) exclusive = 8256 x 5504 at (12, 8)
code_slots:
    .byte 2, 1, 3, 2, 4, 3, 6, 4, 13, 6, 17, 8   // CropHiSpeed code, image-area slot
#define CODE_SLOTS 6
    .balign 4

// Branch to \label unless \m is a single-shot Uncropped M. Uses w16, w17; no flags.
.macro uncropped_shot m, label
    ldr     w16, [\m]
    sub     w16, w16, #3
    cbz     w16, \label                    // high-speed frame
    ldr     w16, [\m, #0x2b0]
    cbnz    w16, \label                    // kind
    ldr     w16, [\m, #0x26c]
    lsr     w17, w16, #4
    cbnz    w17, \label
    mov     w17, #0x15e                    // slots 1, 2, 3, 4, 6, 8
    lsr     w17, w17, w16
    tbz     w17, #0, \label
    movz    w17, #8280
    movk    w17, #5520, lsl #16
    ldr     w16, [\m, #0x270]
    eor     w16, w16, w17
    cbnz    w16, \label                    // full frame
    ldr     w16, [\m, #0x274]
    eor     w16, w16, w17
    cbnz    w16, \label                    // RAW window
    ldr     w16, [\m, #0x278]
    cbnz    w16, \label                    // window origin
.endm

.macro tag_site name, dst, next
.global \name
\name:
    stp     x16, x17, [sp, #-16]!
    uncropped_shot x9, 1f
    adr     \dst, full_endpoints
    ldp     x16, x17, [sp], #16
    b       original_\next
1:  add     \dst, x9, #0x280
    ldp     x16, x17, [sp], #16
    b       original_\next
.endm
// 0x406E9BB8 (MakerNote 0x0045): add x21, x9, #0x280.
    tag_site crop_tag_0045, x21, 406E9BBC
// 0x406E7444 (NEFInfo 0x000B): add x22, x9, #0x280.
    tag_site crop_tag_000b, x22, 406E7448

// 0x406C92D0: ldp x19, x30, [sp, #0xc0], the profile-0 exit (w0 = result, x19 = request). After it the
// function reloads x20 / x21, masks w0 and returns: x1-x18, x19-x21 and x30 are dead here, w0 is kept.
.global uncrop_p
uncrop_p:
    tbz     w0, #0, 9f
    ldr     x1, [x19, #8]                  // P
    cbz     x1, 9f
    ldrh    w2, [x1, #0x1d2]               // model "NIKON Z 8" (P+0x1d2, 2-byte aligned)
    mov     w3, #0x494e                    // "NI"
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x1d4]
    mov     w3, #0x4f4b                    // "KO"
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x1d6]
    mov     w3, #0x204e                    // "N "
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x1d8]
    mov     w3, #0x205a                    // "Z "
    cmp     w2, w3
    b.ne    9f
    ldrb    w2, [x1, #0x1da]
    cmp     w2, #'8'
    b.ne    9f
    ldrb    w2, [x1, #0x1db]
    cbz     w2, 1f
    cmp     w2, #' '
    b.ne    9f
1:  ldr     w2, [x1]                       // physical RAW
    mov     w3, #8280
    cmp     w2, w3
    b.ne    9f
    ldr     w2, [x1, #4]
    mov     w3, #5520
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x16]                // CropHiSpeed after the code
    mov     w3, #8280
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x1a]
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x18]
    mov     w3, #5520
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x1c]
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x1, #0x1e]
    cbnz    w2, 9f
    ldrh    w2, [x1, #0x20]
    cbnz    w2, 9f
    ldr     w2, [x1, #8]                   // CropArea size: the full FX one only
    mov     w3, #8256
    cmp     w2, w3
    b.ne    9f
    ldr     w2, [x1, #0xc]
    mov     w3, #5504
    cmp     w2, w3
    b.ne    9f
    ldr     w4, [x1, #0x48]                // size tier 1..3
    sub     w4, w4, #1
    cmp     w4, #2
    b.hi    9f
    ldrh    w2, [x1, #0x14]                // code -> slot
    adr     x5, code_slots
    mov     w6, #CODE_SLOTS
2:  ldrb    w3, [x5], #2
    cmp     w3, w2
    b.eq    3f
    subs    w6, w6, #1
    b.ne    2b
    b       9f
3:  ldurb   w2, [x5, #-1]                  // slot
    stp     x0, x1, [sp, #-16]!
    mov     w0, w2
    mov     w1, w4
    bl      original_4106195C              // -> (w, h) of the slot's size of that tier
    ldrh    w2, [x0]
    ldrh    w3, [x0, #2]
    ldp     x0, x1, [sp], #16
    cbz     w2, 9f
    cbz     w3, 9f
    str     w2, [x1, #8]
    str     w3, [x1, #0xc]
9:  ldp     x19, x30, [sp, #0xc0]
    b       original_406C92D4

// 0x406CB384: and w0, w23, #1, the complete-parse exit (w23 = result, x25 = M). After it the function reloads
// x19-x30 and returns: x0-x18 and x30 are dead here; the calls below keep x19-x28 (stock leaves using x0, x8).
.global uncrop_m
uncrop_m:
    tbz     w23, #0, 9f
    cbz     x25, 9f
    bl      original_40B9ED00              // af_parse_start: refresh provenance and load size tier
    cbnz    w1, 9f
    ldr     w1, [x25, #0x26c]              // slot
    cmp     w1, #8
    b.hi    9f
    mov     w2, #0x15e
    lsr     w2, w2, w1
    tbz     w2, #0, 9f
    movz    w2, #8280
    movk    w2, #5520, lsl #16
    ldr     w3, [x25, #0x270]
    cmp     w3, w2
    b.ne    9f
    ldr     w3, [x25, #0x274]
    cmp     w3, w2
    b.ne    9f
    ldr     w3, [x25, #0x278]
    cbnz    w3, 9f
    // 12-09 full-frame retouch (see the retouch section above): a retouch parse of an Uncropped NEF of a
    // FULLFRAME_MASK slot. 0x407D4480(M, i) sets M+0x2558 / M+0x2560 to the retouch SubIFD3 / SubIFD4
    // descriptors 0xA0476CD18 + 0x28 i / 0xA0476CD78 + 0x28 i, i = 0 or 1 (second multi-picture operand),
    // right after M is cleared (0x410476B8, or 0x407C644C..54); other parses leave them 0 or on the stack.
    ldr     x3, [x25, #0x2558]             // the parse's SubIFD3 descriptor
    addr    x4, 0xcd18, 0x0476, 0xa
    sub     x4, x3, x4
    cbz     x4, 1f                         // i = 0
    cmp     x4, #0x28
    b.ne    5f                             // not a retouch parse
1:  ldr     x4, [x25, #0x2560]
    sub     x4, x4, x3
    cmp     x4, #0x60                      // its SubIFD4 descriptor, same i
    b.ne    5f
    mov     w2, #FULLFRAME_MASK
    lsr     w2, w2, w1
    tbz     w2, #0, 5f
    ldr     w2, [x25, #0x280]
    ldr     w4, [x25, #0x284]
    orr     w2, w2, w4
    cbz     w2, 5f                         // no develop rectangle: a JPEG or HEIF M
    bl      original_40B9ED20              // af_promote: store FX slot and remember DX coordinate origin
    adr     x4, full_endpoints
    ldr     x2, [x4]
    str     x2, [x25, #0x280]              // develop rectangle (12, 8) .. (8268, 5512)
    str     wzr, [x3, #0xc]                // SubIFD3 strip bytes, width, height 0, as a 0 x 0 map leaves them
    str     wzr, [x3, #0x10]
    str     wzr, [x3, #0x6c]               // SubIFD4 (+0x60) too
    str     wzr, [x3, #0x70]
    b       9f
5:  adr     x4, full_endpoints
    ldrh    w2, [x25, #0x280]
    ldrh    w3, [x4]
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x25, #0x282]
    ldrh    w3, [x4, #2]
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x25, #0x284]
    ldrh    w3, [x4, #4]
    cmp     w2, w3
    b.ne    9f
    ldrh    w2, [x25, #0x286]
    ldrh    w3, [x4, #6]
    cmp     w2, w3
    b.ne    9f
    stp     x29, x30, [sp, #-48]!
    str     w1, [sp, #16]                  // slot
    mov     w0, w1
    mov     w1, wzr
    bl      original_4106195C              // L size
    ldr     w0, [x0]
    str     w0, [sp, #20]
    ldr     w1, [sp, #16]
    mov     w0, wzr
    mov     w2, wzr
    bl      original_41061A4C              // RAW window of the slot
    ldr     w0, [x0]
    str     w0, [sp, #24]
    ldr     w0, [sp, #16]
    bl      original_41061A98              // window origin
    ldr     w0, [x0]
    str     w0, [sp, #28]
    ldrh    w2, [sp, #20]                  // size w
    ldrh    w3, [sp, #22]                  //      h
    ldrh    w4, [sp, #24]                  // window w
    ldrh    w5, [sp, #26]                  //        h
    ldrh    w6, [sp, #28]                  // origin x
    ldrh    w7, [sp, #30]                  //        y
    ldp     x29, x30, [sp], #48
    cbz     w2, 9f
    cbz     w3, 9f
    cmp     w4, w2
    b.lo    9f
    cmp     w5, w3
    b.lo    9f
    sub     w4, w4, w2
    add     w6, w6, w4, lsr #1             // left
    sub     w5, w5, w3
    add     w7, w7, w5, lsr #1             // top
    add     w2, w6, w2                     // right (exclusive)
    add     w3, w7, w3                     // bottom (exclusive)
    mov     w8, #8280
    cmp     w2, w8
    b.hi    9f
    mov     w8, #5520
    cmp     w3, w8
    b.hi    9f
    strh    w6, [x25, #0x280]
    strh    w7, [x25, #0x282]
    strh    w2, [x25, #0x284]
    strh    w3, [x25, #0x286]
9:  and     w0, w23, #1
    b       original_406CB388

// ---- playback mark of an Uncropped group (12-08) ---------------------------------------------------------
// A group whose NEF holds the full FX RAW of a non-FX area shows the area's V7 mark (z8area/icons_wide.py
// 7116h..711Bh, the area icon with its crop line dashed) in place of the area icon; no text. NEF alone,
// NEF + JPEG and NEF + HEIF; a JPEG or HEIF left alone keeps the stock icon.
//
// Flag: byte +0x1A of the still playback descriptor D (28 bytes, the file object +0x50) = 0xD0 | D's internal
// area (D word 0 bits 4..7); 0 otherwise. Stock clears and copies D whole and has no reader of +0x1A (image-area
// uncropped_flag_locate_20261208; +0x1B is in use). Nothing of it reaches the card (NC_FLLST.DAT rows do not
// take D). The geometry is the group's: an Uncropped shot writes CropHiSpeed (area code, 8280, 5520, 8280, 5520,
// 0, 0) into every member (NEF, JPEG and HEIF alike), stock single shots have a full window only in FX, and the
// C15/C30 DX frames of this package a DX one. Whether the group still has its NEF is read when drawing.
//  - capture 0x406C2258 bl 0x406C2290 (w0 kind, x1 M, x4 D = the file object's own D, published next by
//    0x406BC380): the flag from M as the NEF writers' gate (uncropped_shot). Each member registered first or
//    replacing the primary builds D from the same M; a NEF after its companion returns early in 0x406C2140 and
//    keeps the companion's D.
//  - cold 0x406CB788 bl 0x406C2B68 (w0 primary kind, x1 P = the primary's compact parse, x3 D; the only caller,
//    whose prologue clears D+0x14..0x1B): on success, the flag from P: "NIKON Z 8", CropHiSpeed code 2, 3, 4, 6,
//    13 or 17 with frame and window 8280 x 5520 at (0, 0). P is the NEF's own or the companion's.
//  - record 0x407A8154 bl 0x40799CE8 (12-09; the playback logic layer building the 0x1F18-byte UI record x19 for
//    the file record x0 = x22, whose +0 is the file id): after the stock area getter (w0 = the UI area it then
//    stores at UI+0x7DC), for one of the six non-FX UI areas, the file: a still kind, not a special record
//    (0x407B84CC, where stock getters give 0), D valid (C+0x26 bit 0), the NEF member present (C+0x24 bit 2) and
//    D+0x1A = 0xD0 | D's area, read like the stock getter 0x407B5C78 (0x407B9668 object, D at +0x50, released by
//    0x4085AA7C), as the stock area getter has just done for the same file in the same layer. UI+0x881 := 0xD0 |
//    UI area when it holds, else 0. UI+0x881..0x883 is the padding after the byte field UI+0x880 (u32 +0x87C, u8
//    +0x880, u32 +0x884, u8 +0x888); no code reads or writes it field by field (Z8FirmwareAnalysis still-format
//    rawfx_fixes_20261209 ui_census.py), the builder clears the record (0x407A778C) and the publisher copies it
//    whole (0x403FB4AC), so a record built without this point carries 0.
//  - draw 0x4064E86C mov x0, x19 (w1 = the area icon resource of the published playback record; the join of the
//    area icon tables 0x42B35290 / 0x42B35220 and A12's 7114h / 7115h caves): for one of the six area icons, the
//    published record (0x4063468C, a constant address) must hold UI+0x881 = 0xD0 | UI+0x7DC. No lock, no file
//    I/O, no object reference: the draw reads only the published record. Before 12-09 the draw looked the file up
//    itself (0x407B9668 takes the DCF mutex 0x4085D348); on the body that cost about 6.9 s of card writing in a
//    DX Uncropped burst reviewed while writing (still-format body_0721_20261208 steps 12, 12b, 12c).

#define MARK_SIG 0xd0
#define MARKS 6
    .balign 4
uncrop_marks:                               // area icon -> mark (raw_fx.py checks it against icons_wide.UNCROPPED_PB)
    .hword 0x13c9, 0x7116                   // DX
    .hword 0x13c8, 0x7117                   // 4:3
    .hword 0x7114, 0x7118                   // 2.39
    .hword 0x1434, 0x7119                   // 16:9
    .hword 0x7115, 0x711a                   // XPan
    .hword 0x142d, 0x711b                   // 1:1

// x0 = D, w1 = 1 to flag: D+0x1A := 0xD0 | area, else 0. Uses w8 only.
mark_store:
    cbz     w1, 1f
    ldr     w8, [x0]
    ubfx    w8, w8, #4, #4
    add     w8, w8, #MARK_SIG            // area < 16: same as orr
    strb    w8, [x0, #0x1a]
    ret
1:  strb    wzr, [x0, #0x1a]
    ret

// 0x406C2258: bl 0x406C2290 (capture registration of an ordinary DCF file).
.global uncrop_capture
uncrop_capture:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    str     x21, [sp, #32]
    mov     x19, x1                        // M
    mov     x20, x4                        // D
    bl      original_406C2290
    mov     w21, w0
    cbz     x20, 9f
    mov     w1, wzr
    cbz     x19, 1f
    uncropped_shot x19, 1f
    mov     w1, #1
1:  mov     x0, x20
    bl      mark_store
9:  mov     w0, w21
    ldr     x21, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// 0x406CB788: bl 0x406C2B68 (D from the primary's compact parse P, cold).
.global uncrop_cold
uncrop_cold:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    str     x21, [sp, #32]
    mov     x19, x1                        // P
    mov     x20, x3                        // D
    bl      original_406C2B68
    mov     w21, w0
    tbz     w21, #0, 9f
    cbz     x20, 9f
    mov     w1, wzr
    cbz     x19, 1f
    ldrh    w2, [x19, #0x1d2]              // "NIKON Z 8" (as uncrop_p)
    mov     w3, #0x494e
    cmp     w2, w3
    b.ne    1f
    ldrh    w2, [x19, #0x1d4]
    mov     w3, #0x4f4b
    cmp     w2, w3
    b.ne    1f
    ldrh    w2, [x19, #0x1d6]
    mov     w3, #0x204e
    cmp     w2, w3
    b.ne    1f
    ldrh    w2, [x19, #0x1d8]
    mov     w3, #0x205a
    cmp     w2, w3
    b.ne    1f
    ldrb    w2, [x19, #0x1da]
    cmp     w2, #'8'
    b.ne    1f
    ldrb    w2, [x19, #0x1db]
    cbz     w2, 2f
    cmp     w2, #' '
    b.ne    1f
2:  mov     w3, #8280
    ldrh    w2, [x19, #0x16]               // CropHiSpeed after the code: frame, window, origin
    cmp     w2, w3
    b.ne    1f
    ldrh    w2, [x19, #0x1a]
    cmp     w2, w3
    b.ne    1f
    mov     w3, #5520
    ldrh    w2, [x19, #0x18]
    cmp     w2, w3
    b.ne    1f
    ldrh    w2, [x19, #0x1c]
    cmp     w2, w3
    b.ne    1f
    ldrh    w2, [x19, #0x1e]
    cbnz    w2, 1f
    ldrh    w2, [x19, #0x20]
    cbnz    w2, 1f
    ldrh    w2, [x19, #0x14]               // a non-FX area code
    adr     x4, code_slots
    mov     w5, #CODE_SLOTS
3:  ldrb    w3, [x4], #2
    cmp     w3, w2
    b.eq    4f
    subs    w5, w5, #1
    b.ne    3b
    b       1f
4:  mov     w1, #1
1:  mov     x0, x20
    bl      mark_store
9:  mov     w0, w21
    ldr     x21, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

#define UI_MARK 0x881                       // the UI record's padding byte after the u8 field +0x880
#define UI_AREA 0x7dc                       // the UI area (u32), written only by 0x407A8168

// 0x407A8154: bl 0x40799CE8 in the UI record builder 0x407A7750; x0 = x22 = the file record (+0 = file id, as the
// getter 0x407B58C0 reads it), x19 = the UI record. After the call only w0 (the area, stored at 0x407A8168), x19..x23
// and sp are live: x1..x18, x30 and NZCV are written before any read (0x407A8158..0x407A8170 bl 0x407996E8).
// AAPCS (x19..x29 kept); returns the stock area.
.global uncrop_ui
uncrop_ui:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    mov     x21, x19                       // the UI record
    ldr     w20, [x0]                      // the file id
    bl      original_40799CE8              // stock: the UI area of the file
    mov     w19, w0
    strb    wzr, [x21, #UI_MARK]
    cmp     w19, #8
    b.hi    9f
    mov     w8, #0x19e                     // UI areas 1 DX, 2 4:3, 3 2.39, 4 16:9, 7 XPan, 8 1:1 (the six icons)
    lsr     w8, w8, w19
    tbz     w8, #0, 9f
    and     w8, w20, #15                   // still kinds 0..2, or 14 (as 0x4086CD48 for 15)
    cmp     w8, #2
    b.ls    1f
    cmp     w8, #14
    b.ne    9f
1:  mov     w0, w20
    bl      original_407B84CC              // special record: stock getters give 0
    tbnz    w0, #0, 9f
    mov     w0, w20
    bl      original_407B9668              // the file object, referenced (as 0x407B58C0 just did)
    cbz     x0, 9f
    mov     x22, x0
    ldrb    w8, [x22, #0x4e]               // C+0x26 (C = object+0x28, 0x4086D6F0): bit 0 = D valid
    tbz     w8, #0, 8f
    ldrh    w8, [x22, #0x4c]               // C+0x24 members (0x4086D820): bit 2 = NEF
    tbz     w8, #2, 8f
    ldr     w8, [x22, #0x50]               // D (0x4085C19C) word 0
    ubfx    w8, w8, #4, #4
    add     w8, w8, #MARK_SIG              // area < 16: same as orr
    ldrb    w9, [x22, #0x6a]               // D+0x1A
    cmp     w9, w8
    b.ne    8f
    add     w8, w19, #MARK_SIG             // UI area < 16: same as orr
    strb    w8, [x21, #UI_MARK]
8:  mov     x0, x22
    bl      original_4085AA7C              // release
9:  mov     w0, w19
    ldp     x21, x22, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// w0 = the area icon resource about to be drawn; returns the resource to draw. Reads only the published UI record
// (0x4063468C returns the constant 0xA032CDA00): no lock, no object, no file I/O. AAPCS (x19..x29 kept).
uncrop_icon:
    adr     x8, uncrop_marks
    mov     w9, #MARKS
1:  ldrh    w10, [x8], #4
    cmp     w10, w0
    b.eq    2f
    subs    w9, w9, #1
    b.ne    1b
    ret                                    // not one of the six area icons
2:  stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    mov     w19, w0                        // result: the stock icon unless marked
    ldurh   w20, [x8, #-2]                 // the mark
    bl      original_4063468C              // the published playback record
    cbz     x0, 9f
    ldr     w9, [x0, #UI_AREA]
    cmp     w9, #15
    b.hi    9f
    add     w9, w9, #MARK_SIG
    ldrb    w8, [x0, #UI_MARK]
    cmp     w8, w9
    csel    w19, w20, w19, eq
9:  mov     w0, w19
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret

// 0x4064E86C: mov x0, x19, then 0x4064E870 bl 0x403F645C (x0 control, w1 resource). x0, x2..x18, x30 and NZCV are
// dead here (the setter takes x0 and w1; x30 is reloaded from the frame before the return).
.global uncrop_draw
uncrop_draw:
    stp     x29, x30, [sp, #-16]!
    mov     w0, w1
    bl      uncrop_icon
    mov     w1, w0
    ldp     x29, x30, [sp], #16
    mov     x0, x19
    b       original_4064E870

// ---- 12-09: 14-bit RAW row pitch of the 4:3 area (7360 wide) ---------------------------------------------------
// Three writers size a 14-bit lossless RAW row as 7w/4 rounded up to 16 bytes; the develop reader 0x4105D294 and the
// HE decoder (0x407C3434 / 0x407C343C) round to 32. 8280, 5408 and 5520 give the same pitch either way; 7360 gives
// 12880 against 12896, so NEF processing and Resize of a 4:3 file (Uncropped RAW off) read lossless rows 16 bytes
// off, and the 1544 preview of NEF processing reads HE* rows 16 bytes off (still-format raw43_stride_locate_20261208,
// he43_retouch_locate_20261209). For descriptor type 5 (14 bit) the writers now round to 32: 12896 x 5520 = 71,185,920
// bytes, within the RAW input capacity 91,411,200. 12-bit rows (type 3: 3w/2) and the readers are unchanged. Each
// site's "add wD, wS, #0xf" becomes a bl; the stock "and wD, wD, #0xfff0" after it leaves a multiple of 32 as is.
// 0x407C32E0 (lossless decode request 0x407C2F1C, request x19 = 0xA04760420, its type at +0x10: 3 or 5): add w9, w21,
// #0xf. x30 is dead (bl 0x41064C08 at 0x407C3300 before any read). Writes only w9; keeps NZCV.
.global stride_req
stride_req:
    ldr     w9, [x19, #0x10]
    sub     w9, w9, #5
    cbnz    w9, 1f
    add     w9, w21, #0x1f
    and     w9, w9, #0xffe0
    ret
1:  add     w9, w21, #0xf
    ret

// 0x407D5D34 (RAW slot descriptor 0x407D5CAC) and 0x407D46AC (multi-picture descriptor 0x407D464C): w19 = the
// 12-bit flag tested by "tst w19, #1" at 0x407D5CF8 / 0x407D466C, whose NZCV the csel after the site reads (eq: 7w/4
// and type 5). The helpers test w19 itself and keep NZCV. x30 is dead (ldp x19, x30 at 0x407D5D48 / 0x407D46C0).
// 0x407D5D34: add w8, w8, #0xf. Writes only w8.
.global stride_slot
stride_slot:
    tbnz    w19, #0, 1f
    add     w8, w8, #0x1f
    and     w8, w8, #0xffe0
    ret
1:  add     w8, w8, #0xf
    ret
// 0x407D46AC: add w8, w10, #0xf. Writes only w8.
.global stride_multi
stride_multi:
    tbnz    w19, #0, 1f
    add     w8, w10, #0x1f
    and     w8, w8, #0xffe0
    ret
1:  add     w8, w10, #0xf
    ret

// ---- 12-09: expected preview sizes of the 4:3, 2.39 and XPan pictures (single-picture retouch, overlay) ---------
// The worker 0x407CEEC0 stores the size its reader then requires of a file's preview (O+0x39A / +0x39C, compared at
// 0x407D4A38 width / 0x407D4A48 height). It takes a class from the internal area (0x407CD99C, table 0x440E9850) and a
// size from the class: VGA (rep 1) and full HD (rep 2) through 0x407CD9C8 (0x407CF434..40, 0x407CF408..14, both at
// the bl 0x407CF440), and for an HEIF file (D+0x18 bits 12..13 = 1, w21) a 320-wide VGA tier from table 0x440E9578
// (0x407CF3B0..D8). The stock classes read internal 3 as 5:4, 4 as 1.2x and 7 as a 16:9 frame grab, so a 4:3, 2.39
// or XPan picture of this camera is refused before its preview is read: single-picture retouch (still-format
// single_retouch_locate_20261208) and the overlay preview (overlay_add_locate_20261209). When the file's internal area
// (D word 0 bits 4..7) is 3, 4 or 7 and its visible size (D+0x0C / +0x0E) is that area's L, M or S size, the expected
// size becomes the one the shots write: VGA 640 x 480, 640 x 264, 640 x 236; full HD 1440 x 1080, 1920 x 800,
// 1920 x 708; HEIF small 320 x 240, 320 x 132, 352 x 130 (z8area/thumbnail.py and the capture class tables). Every
// other file keeps the stock value: FX, DX, 16:9, 1:1, a stock 16:9 frame grab (internal 7, 1920 x 1080 or
// 3840 x 2160) and the 5:4 / 1.2x files of other cameras. The class table 0x440E9850 is unchanged (it has other
// readers). The reader's comparison is unchanged.
    .balign 4
// internal area, 0, then word-aligned (w, h) pairs: visible L, M, S; VGA; full HD; HEIF small
exp_rows:
    .hword 3, 0, 7344, 5504, 5504, 4128, 3664, 2752,  640, 480, 1440, 1080, 320, 240   // 4:3
    .hword 4, 0, 8256, 3456, 6192, 2592, 4128, 1728,  640, 264, 1920,  800, 320, 132   // 2.39
    .hword 7, 0, 8256, 3048, 6192, 2280, 4128, 1520,  640, 236, 1920,  708, 352, 130   // XPan
#define EXP_ROWS 3
#define EXP_ROW 28
#define EXP_VGA 16
#define EXP_FHD 20
#define EXP_HIF 24

// x20 = D (the worker's attribute block from 0x407CD844 at 0x407CF070; on the paths to both sites it is only read).
// Returns x10 = the matching row of exp_rows, or 0. Uses x9..x13 and NZCV only (x8 is live at 0x407CF3B8).
exp_match:
    ldr     w13, [x20]
    ubfx    w13, w13, #4, #4               // internal area
    ldr     w9, [x20, #0xc]                // visible width | height << 16
    adr     x10, exp_rows
    mov     w11, #EXP_ROWS
1:  ldrh    w12, [x10]
    cmp     w12, w13
    b.ne    3f
    ldr     w12, [x10, #4]                 // L
    cmp     w12, w9
    b.eq    9f
    ldr     w12, [x10, #8]                 // M
    cmp     w12, w9
    b.eq    9f
    ldr     w12, [x10, #12]                // S
    cmp     w12, w9
    b.eq    9f
3:  add     x10, x10, #EXP_ROW
    subs    w11, w11, #1
    b.ne    1b
    mov     x10, xzr
9:  ret

// 0x407CF440: bl 0x407CD9C8 (x0 = O+0x39A, w1 = class, w2 = 1 VGA / 0 full HD) for the VGA and full-HD tiers. After it
// 0x407CF444 b 0x407CF4A8, where w8, x9 and x0 are reloaded: the return value, x1..x18 and NZCV are dead. AAPCS.
.global exp_size
exp_size:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    stp     x0, x2, [sp, #16]
    bl      original_407CD9C8              // stock: the class's size
    bl      exp_match
    ldp     x0, x2, [sp, #16]
    ldp     x29, x30, [sp], #32
    cbz     x10, 9f
    mov     x8, #EXP_FHD
    mov     x9, #EXP_VGA
    tst     w2, #1
    csel    x8, x9, x8, ne
    ldr     w9, [x10, x8]                  // (w, h)
    strh    w9, [x0]
    lsr     w9, w9, #16
    strh    w9, [x0, #2]
9:  ret

// 0x407CF3B8: cmp w23, #8 (the HEIF VGA tier: w21 == 1, x8 = O loaded at 0x407CF3AC, w23 = class); the next stock
// instruction b.hi 0x407CF4A8 skips the table for a class above 8. Live here: x8, x19..x23, sp. x9..x18 and x30 are
// written before any read on every path to the worker's return (0x407CF3C0.. and 0x407CF4A8..; x30 is reloaded by
// the epilogue 0x407CF0FC). A matching file gets its size at O+0x39A / +0x39C and continues at 0x407CF4A8, as the table
// entries do after their stores; any other file runs the stock compare and continues at 0x407CF3BC.
.global exp_hif
exp_hif:
    bl      exp_match
    cbz     x10, 1f
    ldr     w9, [x10, #EXP_HIF]
    strh    w9, [x8, #0x39a]
    lsr     w9, w9, #16
    strh    w9, [x8, #0x39c]
    b       original_407CF4A8
1:  cmp     w23, #8
    b       original_407CF3BC

// ---- menu -----------------------------------------------------------------
#define ITEM 0x2de7

// w0 = 1 when the switch is on
rawfx_on:
    addr    x8, 0xc750, 0x03d6, 0xa
    ldr     w8, [x8]
    and     w8, w8, #0xfffffff8
    cmp     w8, #0x18
    cset    w0, eq
    ret

// w0 = 1 with release mode C30, C120, C60 or C15
c_mode:
    ldr     x8, .Lrelease_family
    ldr     w9, [x8]
    cmp     w9, #1
    add     x8, x8, #8, lsl #12
    ldr     w9, [x8, #0x550]
    sub     w9, w9, #3
    ccmp    w9, #3, #2, eq                 // HI if family != continuous
    b       .Lrelease_result               // keep menu and RAW entries at their old offsets

// OK (events 0x286, 0x28B, 0x2AE) on the row; x0 = event context, [x0] = the list node (as 0x4051226C).
.global rawfx_ok
rawfx_ok:
    stp     x19, x30, [sp, #-32]!
    stp     x20, x21, [sp, #16]
    ldr     x19, [x0]
    bl      c_mode
    mov     w21, w0
    mov     w0, #0x1727
    movk    w0, #0x600, lsl #16
    bl      original_403EC398
    sub     w8, w0, #0x10
    cmp     w8, #0xf
    b.ls    1f                             // tagged: three area bits, switch in bit 3
    cmp     w0, #0
    mov     w8, #7
    csel    w8, wzr, w8, eq                // legacy 0 / 1: no or all custom areas, switch off
1:  and     w20, w8, #0xf
    cbnz    w21, 2f                        // C modes: the row is grey and keeps its value
    eor     w20, w20, #8
    orr     w1, w20, #0x10
    mov     w0, #0x1727
    movk    w0, #0x600, lsl #16
    bl      original_403EC39C
2:  ubfx    w1, w20, #3, #1
    mov     x0, x19
    ldp     x20, x21, [sp, #16]
    ldp     x19, x30, [sp], #32
    b       original_40512068

// Page 1067 entry, at 0x405DBDC4 (mov w1, #0x2d19) with the stock frame of 0x405DBD4C on the stack
// and x19 = the page: draw ON/OFF on the new row, grey it in the C modes, then continue with the stock
// DX crop alert row.
.global rawfx_enter
rawfx_enter:
    mov     w1, #ITEM
    mov     w2, #0x4ba7
    mov     x0, x19
    bl      original_4050A6F0
    cbz     x0, 1f
    mov     x20, x0
    bl      rawfx_on
    mov     w1, w0
    mov     x0, x20
    bl      original_405121E4
1:  bl      c_mode
    mov     w2, w0
    mov     w1, #ITEM
    mov     x0, x19
    bl      original_403B1A5C
    mov     w1, #0x2d19
    b       original_405DBDC8

// ---- NEF XMP --------------------------------------------------------------
// 0x406E4F48 builds the XMP packet; for a NEF (its w0 == 1) it inserts the camera-raw-defaults Description
// held at M+0x6d4 with 0x406F3764 at 0x406E5124 (x21 = M there). Only NEFs get that branch: camera JPEGs carry
// no crd block. For a full-FX M a camera-raw-settings crop follows it, so Adobe software opens the NEF framed
// as the JPEG; resetting the crop shows the whole FX frame. Values are fractions of Adobe's default crop of an
// FX NEF, 8256 x 5504 at (12, 8), in sensor orientation.
#define CROP_X 12
#define CROP_Y 8
#define CROP_W 8256
#define CROP_H 5504
.global xmp_nef
xmp_nef:
    sub     sp, sp, #0x200
    stp     x29, x30, [sp]
    stp     x19, x20, [sp, #16]
    stp     x22, x23, [sp, #32]
    str     x24, [sp, #48]
    mov     w20, w1
    mov     x22, x2
    mov     x23, x3
    bl      original_406F3764              // the stock crd Description
    mov     w24, w0
    ldr     w8, [x21, #0x270]
    cbz     w8, 9f
    ldr     w9, [x21, #0x274]
    cmp     w9, w8
    b.ne    9f
    ldr     w9, [x21, #0x278]
    cbnz    w9, 9f
    ldr     w9, [x21, #0x26c]
    cbz     w9, 9f
    ldr     w9, [x21, #0x280]
    ldr     w10, [x21, #0x284]
    orr     w9, w9, w10
    cbz     w9, 9f
    add     x19, sp, #64
    mov     x0, x19
    adr     x1, crs_head
    bl      copy_str
    adr     x1, crs_top
    bl      copy_str
    ldrh    w1, [x21, #0x282]
    sub     w1, w1, #CROP_Y
    mov     w2, #CROP_H
    bl      fmt6
    adr     x1, crs_left
    bl      copy_str
    ldrh    w1, [x21, #0x280]
    sub     w1, w1, #CROP_X
    mov     w2, #CROP_W
    bl      fmt6
    adr     x1, crs_bottom
    bl      copy_str
    ldrh    w1, [x21, #0x286]
    sub     w1, w1, #CROP_Y
    mov     w2, #CROP_H
    bl      fmt6
    adr     x1, crs_right
    bl      copy_str
    ldrh    w1, [x21, #0x284]
    sub     w1, w1, #CROP_X
    mov     w2, #CROP_W
    bl      fmt6
    adr     x1, crs_tail
    bl      copy_str
    strb    wzr, [x0]
    mov     x0, x19
    mov     w1, w20
    mov     x2, x22
    mov     x3, x23
    bl      original_406F3764
9:  mov     w0, w24
    ldr     x24, [sp, #48]
    ldp     x22, x23, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp]
    add     sp, sp, #0x200
    ret

// x0 = destination, x1 = NUL-terminated source; x0 = end of the copy (at its NUL, not written)
copy_str:
    ldrb    w9, [x1], #1
    cbz     w9, 1f
    strb    w9, [x0], #1
    b       copy_str
1:  ret

// x0 = destination; writes w1 / w2 (clamped to 0..1) as "d.dddddd", rounded; x0 = end
fmt6:
    cmp     w1, #0
    csel    w1, wzr, w1, lt
    movz    x9, #0x4240
    movk    x9, #0xf, lsl #16              // 1000000
    umull   x10, w1, w9
    mov     w11, w2
    add     x10, x10, x11, lsr #1
    udiv    x10, x10, x11
    cmp     x10, x9
    csel    x10, x9, x10, hi
    mov     w12, #'0'
    cmp     x10, x9
    b.lo    1f
    mov     w12, #'1'
    mov     x10, xzr
1:  strb    w12, [x0]
    mov     w12, #'.'
    strb    w12, [x0, #1]
    add     x13, x0, #7                    // six digits at x0+2 .. x0+7, last first
    add     x16, x0, #1
    mov     x14, #10
2:  udiv    x15, x10, x14
    msub    x12, x15, x14, x10
    add     w12, w12, #'0'
    strb    w12, [x13], #-1
    mov     x10, x15
    cmp     x13, x16
    b.hi    2b
    add     x0, x0, #8
    ret

crs_head:
    .asciz "<rdf:Description rdf:about=\"\" xmlns:crs=\"http://ns.adobe.com/camera-raw-settings/1.0/\"><crs:HasCrop>True</crs:HasCrop>"
crs_top:
    .asciz "<crs:CropTop>"
crs_left:
    .asciz "</crs:CropTop><crs:CropLeft>"
crs_bottom:
    .asciz "</crs:CropLeft><crs:CropBottom>"
crs_right:
    .asciz "</crs:CropBottom><crs:CropRight>"
crs_tail:
    .asciz "</crs:CropRight><crs:CropAngle>0</crs:CropAngle><crs:CropConstrainToWarp>0</crs:CropConstrainToWarp></rdf:Description>"
    .balign 4

// ---- 12-09: multi-picture items take an Uncropped NEF as an FX NEF (MULTI_FULLFRAME) ---------------------------
// Slot. The operands' post-parse setup 0x407D6598 (callers 0x407CFA94, 0x407CFBD8, 0x407CFCC8, 0x407D01DC, 0x407D054C,
// 0x407D6ECC, 0x407D7A7C, each right after 0x407D4480 and the complete parse of the same M) ends a NEF descriptor's
// branch with "bl 0x406BC688; bl 0x407CD99C; str w0, [x19, #0x26c]": the slot of the playback descriptor's area. For
// a converted Uncropped M (slot 0, full frame and window 8280 x 5520 at 0, 0, the full FX endpoints) whose new slot
// is an Uncropped area, the store is skipped and the M stays FX; every other M gets w0 as stock. 0x407D1724 has the
// same store at 0x407D18E0, but its seven callers (0x407C7CD4, 0x407C846C, 0x407CA340, 0x407CCBF8, 0x407CE5F8,
// 0x407CE81C, 0x407CEA34) take an M just allocated and cleared by 0x410476B8 (0x4490 bytes zeroed but +0x28B8..+0x2A77
// and +0x35B0..+0x35DF): six set it from the descriptor alone (no geometry: the test fails) and 0x407CE5F8 parses it
// without 0x407D4480 first (uncrop_m does not convert it; the slot is the area's): there the hook keeps the stock
// store. x19 = M, w0 = new slot. After the store both sites branch to code that loads w8 and compares before reading
// flags (0x407D6664 / 0x407D17E4); x16, x17 and NZCV are dead there.
.macro slot_site name, next
.global \name
\name:
    ldr     w16, [x19, #0x26c]
    cbnz    w16, 1f                        // not an FX M
    cmp     w0, #8
    b.hi    1f
    mov     w16, #FULLFRAME_MASK
    lsr     w16, w16, w0
    tbz     w16, #0, 1f                    // the descriptor's slot is not an Uncropped area (FX: stores 0)
    movz    w17, #8280
    movk    w17, #5520, lsl #16
    ldr     w16, [x19, #0x270]             // full frame
    cmp     w16, w17
    b.ne    1f
    ldr     w16, [x19, #0x274]             // RAW window
    cmp     w16, w17
    b.ne    1f
    ldr     w16, [x19, #0x278]             // window origin
    cbnz    w16, 1f
    ldr     x16, [x19, #0x280]             // develop rectangle
    adr     x17, full_endpoints
    ldr     x17, [x17]
    cmp     x16, x17
    .ifc \name,slot_6724
    b.eq    .Lfx_operand
    .else
    b.eq    2f
    .endif
1:  str     w0, [x19, #0x26c]
2:  b       original_\next
.endm
    slot_site slot_6724, 407D6728
    slot_site slot_18e0, 407D18E4

// Pairing. The pair check 0x4079630C (callers 0x40793B6C, 0x40793C04, 0x40793D6C, 0x40795560; x0 = the work
// record, +0 the file id) keeps the first picture's ratio class (0xA02983F20), area (0xA04733388) and visible size
// (0xA04733380 / 0xA04733384) and asks of the next one the same class and then the same area or the same size;
// 0x40795294 stores the same four for its first picture itself (0x407953D4..0x4079551C) before checking the next.
// At these 12 calls the getters (0x4078E150 class of the record's +0x39a/+0x39c, which its callers set from
// 0x407B5568 / 0x407B55DC; 0x407B58C0 area; 0x407B5568 / 0x407B55DC visible width / height of the descriptor) answer
// for an Uncropped L NEF what they answer for an FX L NEF: the class of 8256 x 5504 (0x4078E194, the same table),
// the area of internal area 1 (0x407B5938) and 8256 x 5504 (0x4106195C(0, 0)). The other getters, the records'
// +0x39a/+0x39c, playback, the V7 mark and every other reader of the descriptor stay stock. Each site is a bl;
// after it only w0 and x19..x29 are read (x1..x18 and NZCV are written first or passed to calls that read x0 only).
.macro pair_getter name, getter, kind
.global \name
\name:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    mov     x19, x0
    bl      original_\getter
    mov     w20, w0
    mov     x0, x19
    bl      pair_uncropped
    cbz     w0, 9f
.ifc \kind, class
    bl      fx_l_size
    bl      original_4078E194              // ratio class of (w0, w1), table 0x440E3398 as 0x4078E150
.endif
.ifc \kind, area
    mov     w0, #1                         // internal area 1: FX
    bl      original_407B5938              // UI area of an internal area (as 0x407B58C0)
.endif
.ifc \kind, width
    bl      fx_l_size
.endif
.ifc \kind, height
    bl      fx_l_size
    mov     w0, w1
.endif
    mov     w20, w0
9:  mov     w0, w20
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret
.endm
    pair_getter pair_class, 4078E150, class
    pair_getter pair_area, 407B58C0, area
    pair_getter pair_width, 407B5568, width
    pair_getter pair_height, 407B55DC, height

// w0, w1 = the FX L size (0x4106195C(slot 0, tier L): 8256 x 5504). AAPCS.
fx_l_size:
    stp     x29, x30, [sp, #-16]!
    mov     x29, sp
    mov     w0, wzr
    mov     w1, wzr
    bl      original_4106195C
    ldrh    w1, [x0, #2]
    ldrh    w0, [x0]
    ldp     x29, x30, [sp], #16
    ret

// x0 = work record. w0 = 1 for the NEF (DCF type 2, 0x407B9BE4 as 0x40796458) of an Uncropped L group: its playback
// descriptor, read as the getters read it (the cache 0x407B5250, else the file object 0x407B9668 / 0x4085C19C,
// released by 0x4085AA7C), has the mark D+0x1A = 0xD0 | its internal area (uncrop_capture / uncrop_cold), the
// area's slot (0x407CD99C) is in FULLFRAME_MASK and the visible size is that slot's L size (0x4106195C(slot, 0)),
// i.e. a NEF that uncrop_m converts. A JPEG or HEIF of the group (type 0 / 1) stays its area. AAPCS.
pair_uncropped:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, xzr, [sp, #32]            // [sp, #40]: the cached descriptor
    mov     x19, x0
    ldr     w0, [x19]
    bl      original_407B9BE4              // DCF type of the file id
    cmp     w0, #2
    b.ne    8f                             // not the NEF
    ldr     w0, [x19]
    add     x1, sp, #40
    bl      original_407B5250
    tbz     w0, #0, 1f
    ldr     x0, [sp, #40]
    bl      d_uncropped
    b       9f
1:  ldr     w0, [x19]
    bl      original_407B9668              // the file object, referenced
    cbz     x0, 8f
    mov     x20, x0
    bl      original_4085C19C              // its descriptor
    bl      d_uncropped
    mov     w21, w0
    mov     x0, x20
    bl      original_4085AA7C              // release
    mov     w0, w21
    b       9f
8:  mov     w0, wzr
9:  ldr     x21, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// x0 = playback descriptor or 0. w0 = 1 if it is an Uncropped L NEF's (see pair_uncropped). AAPCS.
d_uncropped:
    cbz     x0, 7f
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    mov     x19, x0
    ldr     w8, [x19]
    ubfx    w0, w8, #4, #4                 // internal area
    ldrb    w9, [x19, #0x1a]
    add     w10, w0, #MARK_SIG
    cmp     w9, w10
    b.ne    6f                             // no Uncropped mark of this area
    bl      original_407CD99C              // its image-area slot (as 0x407D6720)
    cmp     w0, #8
    b.hi    6f
    mov     w8, #FULLFRAME_MASK
    lsr     w8, w8, w0
    tbz     w8, #0, 6f
    mov     w1, wzr
    bl      original_4106195C              // the slot's L size
    ldrh    w8, [x0]
    ldrh    w9, [x0, #2]
    ldrh    w10, [x19, #0xc]               // visible width
    ldrh    w11, [x19, #0xe]               // visible height
    cmp     w8, w10
    ccmp    w9, w11, #0, eq
    cset    w0, eq
    b       5f
6:  mov     w0, wzr
5:  ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret
7:  mov     w0, wzr
    ret

// 0x4105D384. SFLT intermediate planes for cropped still retouch.
// The two switches only know FX, DX, 16:9 and square. Otherwise the pool
// still sets both addresses but leaves the two pitches and sizes at zero.
// Use the actual window before trimming the image border. Stage one has
// ceil(input/4) 36-bit samples, stage two ceil(input/8) 24-bit samples.
// Both original tails set the extents and align row bytes to 16.
// B in and out. w11..w16 and NZCV are scratch on both switch entries.
// No new calls, no change to either buffer's address, allocation or flags.
.global sflt_quarter
sflt_quarter:
    ldr     w9, [x20, #0x26c]             // displaced load, w10 is preview
    mov     w12, w9
    mov     w11, #2
    b       sflt_window
.global sflt_eighth
sflt_eighth:
    ldr     w8, [x20, #0x26c]             // displaced load, w9 is preview
    mov     w12, w8
    mov     w11, #3
sflt_window:
    ldr     w13, [x20, #0x2570]
    cmp     w13, #0x11
    b.ne    8f
    adr     x13, area_rows
    add     x13, x13, #ROW                 // skip DX
    mov     w14, #(AREA_ROWS - 1)
1:  ldrh    w15, [x13]
    cmp     w12, w15
    b.eq    2f
    add     x13, x13, #ROW
    subs    w14, w14, #1
    b.ne    1b
    b       8f
2:  ldr     w14, [x20, #0x270]
    mov     w15, #8280
    movk    w15, #5520, lsl #16
    cmp     w14, w15
    b.ne    8f
    ldp     w14, w15, [x13, #4]
    ldr     w16, [x20, #0x274]
    cmp     w16, w14
    b.ne    8f
    ldr     w16, [x20, #0x278]
    cmp     w16, w15
    b.ne    8f
    mov     w13, #0x2810
    ldrb    w13, [x20, x13]
    cmp     w13, #1
    b.hi    8f
    add     w12, w11, w13, lsl #1         // preview RAW dimensions are quarter scale
    mov     w15, #1
    lsl     w15, w15, w12
    sub     w15, w15, #1
    uxth    w8, w14
    lsr     w9, w14, #16
    add     w8, w8, w15
    add     w9, w9, w15
    lsr     w8, w8, w12
    lsr     w9, w9, w12
    tbnz    w11, #0, 3f
    orr     w11, w8, w9, lsl #16
    b       original_4105D560
3:  orr     w10, w8, w9, lsl #16
    b       original_4105D760
8:  tbnz    w11, #0, 9f
    b       original_4105D484
9:  b       original_4105D5D0

// Only final FX paths. The single-picture crop worker deliberately keeps
// its own shooting-area correction. Retain all existing unit entry offsets.
.Lfx_command:
    ldrh    w12, [x8, #0x39a]
    ldrh    w13, [x8, #0x39c]
    orr     w12, w12, w13, lsl #16
    mov     x14, x30
    bl      raw_job_fix
    mov     x30, x14
    ldrh    w13, [x8, #0x39a]
    ldrh    w14, [x8, #0x39c]
    orr     w13, w13, w14, lsl #16
    cmp     w12, w13
    b.eq    9f
    // Only a nominal window upgraded to FX by fx_size can get here.
    adr     x13, uncrop_nominal
    mov     w14, wzr
1:  ldr     w15, [x13, w14, uxtw #2]
    cbz     w15, 9f
    cmp     w15, w12
    b.eq    2f
    add     w14, w14, #1
    b       1b
2:  adr     x13, 3f
    ldrb    w1, [x13, w14, uxtw]
    mov     x0, x9
    stp     x8, x9, [sp, #-32]!
    str     x30, [sp, #16]
    bl      .Lfx_recompute
    ldr     x30, [sp, #16]
    ldp     x8, x9, [sp], #32
9:  ret
3:  .byte   1, 8, 2, 3, 4, 6
    .balign 4
.Lfx_operand:
    mov     w1, w0
    mov     x0, x19
    bl      .Lfx_recompute
    b       original_407D6728               // epilogue restores caller LR
// Require exact reconstruction of the original 11 parameters. Use the
// file's own lens terms, with the margin converted to the FX scale.
.Lfx_recompute:
    ldr     w8, [x0, #0x51c]
    cmp     w8, #3
    b.ne    9f
    ldr     w9, [x0, #0x548]
    cbz     w9, 9f
    cmp     w9, #0x1000
    b.hs    9f
    add     x8, x0, #0x520
    ldp     w10, w11, [x8, #28]
    ldr     w12, [x8, #36]
    orr     w13, w10, w11
    orr     w13, w13, w12
    cbz     w13, 9f
    mov     w14, #0x100000
    add     w15, w10, w14
    cmp     w15, #0x200, lsl #12
    b.hs    9f
    add     w15, w11, w14
    cmp     w15, #0x200, lsl #12
    b.hs    9f
    add     w15, w12, w14
    cmp     w15, #0x200, lsl #12
    b.hs    9f
    stp     x19, x20, [sp, #-32]!
    str     x30, [sp, #16]
    mov     x19, x8
    sub     sp, sp, #112
    stp     xzr, xzr, [sp]
    stp     xzr, xzr, [sp, #16]
    stp     xzr, xzr, [sp, #32]
    mov     w8, #1
    str     w8, [sp]
    strb    w8, [sp, #0x20]
    stp     w10, w11, [sp, #8]
    stp     w12, w9, [sp, #16]
    mov     x13, #0x6828
    movk    x13, #0x29d, lsl #16
    movk    x13, #0xa, lsl #32
    mov     x14, #0xc2c8
    movk    x14, #0x29c, lsl #16
    movk    x14, #0xa, lsl #32
    ldrh    w15, [x13, w1, uxtw #1]
    ldrh    w16, [x14, w1, uxtw #1]
    cbz     w15, 8f
    cbz     w16, 8f
    strh    w15, [sp, #24]
    strh    w16, [sp, #26]
    mov     w8, #4096
    strh    w8, [sp, #28]
    mul     w20, w9, w15
    lsr     w20, w20, #12
    cbz     w20, 8f
    mov     x0, sp
    add     x1, sp, #60
    add     x2, sp, #64
    mov     x3, xzr
    bl      original_40E75260
    add     x8, sp, #64
    mov     x9, xzr
1:  ldr     w10, [x19, x9]
    ldr     w11, [x8, x9]
    cmp     w10, w11
    b.ne    8f
    add     x9, x9, #4
    cmp     x9, #44
    b.ne    1b
    str     w20, [sp, #20]
    mov     w8, #4096
    movk    w8, #2272, lsl #16
    str     w8, [sp, #24]
    mov     x0, sp
    add     x1, sp, #60
    add     x2, sp, #64
    mov     x3, xzr
    bl      original_40E75260
    ldr     w8, [sp, #104]
    cmp     w8, w20
    b.ne    8f
    add     x8, sp, #64
    mov     x9, xzr
2:  ldr     w10, [x8, x9]
    str     w10, [x19, x9]
    add     x9, x9, #4
    cmp     x9, #28
    b.ne    2b
    str     w20, [x19, #40]
8:  add     sp, sp, #112
    ldr     x30, [sp, #16]
    ldp     x19, x20, [sp], #32
9:  ret

.balign 8
.Lraw_pref:       .quad 0xa03d6c750
.Lrelease_family: .quad 0xa03d74254
.Lrelease_result:
    cset    w0, ls
    ret
