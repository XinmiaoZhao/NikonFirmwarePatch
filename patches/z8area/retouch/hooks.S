// Retouch preview geometry & Uncropped single-picture retouch fixes (12-12, unit area-retouch at 0x40B9D000).
// Self-contained: calls only stock C3.11 firmware entry points (original_*), no cross-unit symbol offsets.
.text

.macro addr r, low, mid, high=0
    movz    \r, #\low
    movk    \r, #\mid, lsl #16
    movk    \r, #\high, lsl #32
.endm

#define MARK_SIG        0xd0
#define FULLFRAME_MASK  0x15e               // slots 1 DX, 2 4:3, 3 2.39, 4 16:9, 6 XPan, 8 1:1

// ---- Common helper: identify an Uncropped L NEF and return its shooting area slot (1/2/3/4/6/8), else 0 ----
// x0 = playback descriptor D (or 0). Returns w0 = slot (1, 2, 3, 4, 6, 8) if D carries the Uncropped mark
// D+0x1A == 0xD0 | internal_area, maps to a slot in FULLFRAME_MASK, and has visible size equal to that slot's
// L size (0x4106195C(slot, 0)); otherwise 0. AAPCS.
d_uncropped_slot:
    cbz     x0, 7f
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    mov     x19, x0
    ldr     w8, [x19]
    ubfx    w0, w8, #4, #4                  // internal area
    ldrb    w9, [x19, #0x1a]                // Uncropped mark byte
    add     w10, w0, #MARK_SIG
    cmp     w9, w10
    b.ne    6f
    bl      original_407CD99C               // internal area -> image-area slot
    cmp     w0, #8
    b.hi    6f
    mov     w8, #FULLFRAME_MASK
    lsr     w8, w8, w0
    tbz     w8, #0, 6f
    mov     w20, w0                         // keep slot
    mov     w1, wzr                         // size tier L
    bl      original_4106195C               // -> &(w, h)
    ldrh    w8, [x0]
    ldrh    w9, [x0, #2]
    ldrh    w10, [x19, #0xc]                // visible width
    ldrh    w11, [x19, #0xe]                // visible height
    cmp     w8, w10
    ccmp    w9, w11, #0, eq
    csel    w0, w20, wzr, eq
    b       5f
6:  mov     w0, wzr
5:  ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret
7:  mov     w0, wzr
    ret

// w0 = file id. Returns w0 = shooting area slot (1/2/3/4/6/8) if file id is the NEF member (DCF type 2) of
// an Uncropped L group, else 0. Reads the descriptor cache 0x407B5250 first, else the file object
// 0x407B9668 / 0x4085C19C and releases it via 0x4085AA7C. Never reads the global shooting switch. AAPCS.
uncropped_nef_slot:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, xzr, [sp, #32]             // [sp, #40] = cached D pointer
    mov     w19, w0
    bl      original_407B9BE4               // DCF file type
    cmp     w0, #2
    b.ne    8f                              // not a NEF
    mov     w0, w19
    add     x1, sp, #40
    bl      original_407B5250               // cached playback descriptor
    tbz     w0, #0, 1f
    ldr     x0, [sp, #40]
    bl      d_uncropped_slot
    b       9f
1:  mov     w0, w19
    bl      original_407B9668               // referenced file object
    cbz     x0, 8f
    mov     x20, x0
    bl      original_4085C19C               // its descriptor D
    bl      d_uncropped_slot
    mov     w21, w0
    mov     x0, x20
    bl      original_4085AA7C               // release
    mov     w0, w21
    b       9f
8:  mov     w0, wzr
9:  ldr     x21, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// ---- P4: NEF processing (mode 6) display-box aspect fit for Uncropped L NEFs ----
// Hook site: 0x40790350 (stock/i4: bl 0x4079F6C4, word 0x94003CDD).
// Inputs: x0 = x20 (output box), x1 = x23 (shared O, 0x3CC B), w2 = 0, w3 = orient, w4 = w22, x21 = IPC args.
// When [x21] == 6 (NEF processing), [x21+0x44] == 0 (developed preview, not worker comparison), and [x1] is an
// Uncropped L NEF, pass a stack-local 0x3CC-byte copy of O with +0x39A/+0x39C set to FX L (8256 x 5504) to
// original_4079F6C4, leaving shared O completely untouched. All other modes/files pass straight through. AAPCS.
.global retouch_p4_fit
retouch_p4_fit:
    cbz     x21, 9f
    ldr     w8, [x21]
    cmp     w8, #6
    b.ne    9f
    ldr     w8, [x21, #0x44]
    cbnz    w8, 9f
    cbz     x1, 9f
    sub     sp, sp, #0x420
    stp     x29, x30, [sp]
    mov     x29, sp
    stp     x19, x20, [sp, #0x10]
    stp     x22, x23, [sp, #0x20]
    str     x24, [sp, #0x30]
    mov     x19, x0                         // box
    mov     x20, x1                         // shared O
    mov     w22, w2                         // flag
    mov     w23, w3                         // orient
    mov     w24, w4                         // ctx
    ldr     w0, [x20]                       // file id
    bl      uncropped_nef_slot
    cbz     w0, 2f                          // not an Uncropped L NEF
    // Copy 0x3CC bytes of O to [sp + 0x40 .. sp + 0x40C)
    add     x8, sp, #0x40
    mov     x9, x20
    mov     w10, #0x3c0
1:  ldp     x11, x12, [x9], #16
    stp     x11, x12, [x8], #16
    subs    w10, w10, #16
    b.ne    1b
    ldr     x11, [x9]
    ldr     w12, [x9, #8]
    str     x11, [x8]
    str     w12, [x8, #8]
    add     x1, sp, #0x40
    ldrh    w8, [x1, #0x39a]
    ldrh    w9, [x1, #0x39c]
    mov     w10, #8256
    mov     w11, #5504
    cmp     w8, w9
    csel    w12, w11, w10, lo
    csel    w13, w10, w11, lo
    strh    w12, [x1, #0x39a]
    strh    w13, [x1, #0x39c]
    b       3f
2:  mov     x1, x20
3:  mov     x0, x19
    mov     w2, w22
    mov     w3, w23
    mov     w4, w24
    bl      original_4079F6C4
    ldr     x24, [sp, #0x30]
    ldp     x22, x23, [sp, #0x20]
    ldp     x19, x20, [sp, #0x10]
    ldp     x29, x30, [sp]
    add     sp, sp, #0x420
    ret
9:  b       original_4079F6C4

// ---- P2: Separate tight-UV buffer during 15E2 JPEG preview decode when MCU-padded height > visible height ----
// Hook site: 0x407D19E0 (stock/i4: b 0x407D43AC, word 0x14000A73, tail-call of 0x407D1950 case [R+8] == 3).
// Inputs: x0 = Q, x1 = R.
// For XPan VGA (640x236, padded 640x240) and FHD (1920x708, padded 1920x712), R+0x50 (UV) is placed tightly
// at Y + vis_w * vis_h, so 15E2 writing full 8-row MCUs can overwrite the first 4 UV rows with Y tail rows.
// When orig_y is one of the two retouch DMA pool buffers ([0xA0476E660] 40.8 MiB or [0xA0476E680] 0x3FC300 B)
// and 2 * pad_bytes <= 0x3FC000, redirect R+0x50 to orig_y + pad_bytes during 15E2, then copy vis_bytes back
// to orig_uv with firmware D-cache maintenance and restore R+0x50. Zero extra allocation; fast path unchanged.
.global retouch_p2_jpeg_uv
retouch_p2_jpeg_uv:
    cbz     x0, 9f
    cbz     x1, 9f
    ldrh    w8, [x1, #0x64]                 // padded_w
    ldrh    w9, [x1, #0x66]                 // padded_h
    ldrh    w10, [x1, #0x68]                // vis_w
    ldrh    w11, [x1, #0x6a]                // vis_h
    cbz     w10, 9f
    cbz     w11, 9f
    cmp     w8, w10                         // padded_w == vis_w
    b.ne    9f
    tst     w8, #0xf                        // width multiple of 16
    b.ne    9f
    cmp     w9, w11                         // padded_h > vis_h
    b.ls    9f
    sub     w12, w9, w11
    cmp     w12, #15                        // 1..15 MCU padding rows
    b.hi    9f
    mul     w12, w10, w11                   // vis_bytes
    mul     w13, w8, w9                     // pad_bytes
    sub     w14, w13, w12
    cmp     w14, #64                        // gap >= 64 B so 64 B forward copy is strictly non-overlapping
    b.lo    9f
    orr     w14, w12, w13
    tst     w14, #0x3f                      // both 64-byte aligned (cache line & 64 B copy loop)
    b.ne    9f
    movz    w14, #0xe000
    movk    w14, #0x1f, lsl #16             // 0x1FE000 (2 * pad_bytes <= 0x3FC000 < 0x3FC300)
    cmp     w13, w14
    b.hi    9f
    ldr     x14, [x1, #0x48]                // orig_y
    cbz     x14, 9f
    ldr     x15, [x1, #0x50]                // orig_uv
    add     x16, x14, w12, uxtw             // orig_y + vis_bytes
    cmp     x15, x16                        // tight UV layout
    b.ne    9f
    addr    x16, 0xe660, 0x0476, 0xa        // retouch pool primary buffer [0xA0476E660] (0x02700A80 B)
    ldr     x16, [x16]
    cmp     x14, x16
    b.eq    1f
    addr    x16, 0xe680, 0x0476, 0xa        // retouch pool secondary buffer [0xA0476E680] (0x003FC300 B)
    ldr     x16, [x16]
    cmp     x14, x16
    b.ne    9f
1:  stp     x29, x30, [sp, #-64]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    mov     x19, x0                         // Q
    mov     x20, x1                         // R
    mov     x21, x15                        // orig_uv = orig_y + vis_bytes
    add     x22, x14, w13, uxtw             // tmp_uv  = orig_y + pad_bytes
    mov     w23, w12                        // vis_bytes
    mov     w24, w13                        // pad_bytes
    mov     x0, x22
    mov     w1, w24
    bl      original_40D2B9C8               // clean+invalidate tmp_uv before 15E2 DMA
    str     x22, [x20, #0x50]               // separate UV plane for 15E2
    mov     x0, x19
    mov     x1, x20
    bl      original_407D43AC               // stock 15E2 JPEG decode
    str     x21, [x20, #0x50]               // always restore orig_uv
    ldrb    w8, [x19, #0x18]                // error flag
    cbnz    w8, 3f
    mov     x0, x21
    mov     w1, w24                         // [orig_uv .. orig_uv + pad_bytes) == [orig_uv .. tmp_uv + vis_bytes)
    bl      original_40D2B940               // invalidate before CPU read
    mov     x8, x21
    mov     x9, x22
    mov     w10, w23
2:  ldp     x11, x12, [x9]
    ldp     x13, x14, [x9, #16]
    stp     x11, x12, [x8]
    stp     x13, x14, [x8, #16]
    ldp     x11, x12, [x9, #32]
    ldp     x13, x14, [x9, #48]
    stp     x11, x12, [x8, #32]
    stp     x13, x14, [x8, #48]
    add     x8, x8, #64
    add     x9, x9, #64
    subs    w10, w10, #64
    b.ne    2b
    mov     x0, x21
    mov     w1, w23
    bl      original_40D2B8B8               // clean orig_uv for downstream A1 DMA
3:  ldp     x23, x24, [sp, #48]
    ldp     x21, x22, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #64
    ret
9:  b       original_407D43AC

// ---- P3 (Option B): Uncropped NEF single-picture retouch keeps shooting aspect ratio ----
// Hook site: 0x407CC8E8 (stock/i4: bl 0x407C0090, word 0x97FFCDEA; the sole caller of 0x407C0090).
// Inputs: x0 = x22 (JOB, [JOB+0x790] = M), x1 = sp+0x438 (0x28-byte plane struct), x2 = 0, w3 = kind,
//         x4 = [x21+0x50] (effect param), caller live x21 = command struct (+0 file_id, +8 phase, +0xc kind, +0x10 src).
//
// Cold NEF develop (0x407C8F98..9004) remains byte-identical FX no-aux-map (8256 x 5504), and the developed
// plane slot is unconditionally freed immediately after 0x407CC8E8 at 0x407CC91C (bl 0x407D9AE0), never cached.
// For an Uncropped L NEF (verified via playback descriptor D, never the global shooting switch) in a single-picture
// save (phase == 2, src == 1, kind in {1, 4, 5, 6, 7, 18, 20, 21, 22, 26}), this hook:
//   1) cleans+invalidates D-cache, compacts Y and UV in place from FX (8256x5504) to the shooting area's
//      (fx_x0, fx_y0, vis_w, vis_h) with dst_pitch = align64(vis_w) (or 10-bit packed pitch),
//      replicates right-edge pixels into [copy_bytes .. dst_pitch), and cleans D-cache;
//   2) updates the plane descriptor (+0x08..+0x13);
//   3) saves M+0x26c/274/278/27c/280..287/28c on stack and temporarily restores the shooting area's M geometry
//      (keeping Trim's own target class store intact);
//   4) calls original_407C0090 and restores M back to clean FX before returning w0.
// Single/batch NEF processing (0x040E000C) and multi-picture items do not call 0x407CC8E8 and stay FX.

#define RETOUCH_SAVE_KINDS_LO 0x00f2        // bits 1, 4, 5, 6, 7
#define RETOUCH_SAVE_KINDS_HI 0x0474        // bits 18, 20, 21, 22, 26
#define P3_ROWS               6
#define P3_ROW_BYTES          24

    .balign 8
p3_fx_rect:
    .hword 12, 8, 8268, 5512                // FX develop rectangle (12, 8) .. (8268, 5512)

    .balign 4
// Row layout (24 B = 12 halfwords):
//   +0 slot, +2 class, +4 win_w, +6 win_h, +8 orig_x, +10 orig_y,
//   +12 vis_w, +14 vis_h, +16 fx_x0, +18 fx_y0, +20 pitch8, +22 pitch10
.global p3_area_table
p3_area_table:
p3_area_table_local:
    .hword 1, 0, 5408, 3608, 1436,  956, 5392, 3592, 1432,  956, 5440,  7232   // DX
    .hword 2, 3, 7360, 5520,  460,    0, 7344, 5504,  456,    0, 7360,  9792   // 4:3
    .hword 3, 5, 8280, 3472,    0, 1024, 8256, 3456,    0, 1024, 8256, 11008   // 2.39
    .hword 4, 1, 8280, 4656,    0,  432, 8256, 4640,    0,  432, 8256, 11008   // 16:9
    .hword 6, 6, 8280, 3064,    0, 1228, 8256, 3048,    0, 1228, 8256, 11008   // XPan
    .hword 8, 4, 5520, 5520, 1380,    0, 5504, 5504, 1376,    0, 5504,  7360   // 1:1

// In-place top-to-bottom row compaction of one semi-planar surface (Y or interleaved CbCr UV).
//   x0 = plane base (512-byte aligned), w1 = src_pitch, w2 = dst_pitch (<= src_pitch),
//   w3 = src_x_bytes (multiple of 8), w4 = src_y_rows, w5 = copy_bytes (positive multiple of 16),
//   w6 = rows (> 0), w7 = pad_unit (1 for Y byte, 2 for UV CbCr pair).
// Leaf helper; uses x8..x15 and NZCV only.
p3_crop_plane:
    uxtw    x1, w1
    uxtw    x2, w2
    uxtw    x3, w3
    uxtw    x4, w4
    madd    x8, x4, x1, x0                  // src_row = base + src_y * src_pitch
    add     x8, x8, x3                      //         + src_x_bytes
    mov     x9, x0                          // dst_row = base
    sub     w10, w2, w5                     // pad_bytes = dst_pitch - copy_bytes
    cbz     w6, 9f
1:  mov     x11, x8                         // src
    mov     x12, x9                         // dst
    mov     w13, w5                         // rem
2:  ldp     x14, x15, [x11], #16
    stp     x14, x15, [x12], #16
    subs    w13, w13, #16
    b.ne    2b
    cbz     w10, 5f
    mov     w13, w10
    cmp     w7, #2
    b.eq    4f
    ldurb   w14, [x12, #-1]                 // replicate last Y byte
3:  strb    w14, [x12], #1
    subs    w13, w13, #1
    b.ne    3b
    b       5f
4:  ldurh   w14, [x12, #-2]                 // replicate last (Cb, Cr) pair
6:  strh    w14, [x12], #2
    subs    w13, w13, #2
    b.ne    6b
5:  add     x8, x8, x1                      // src_row += src_pitch
    add     x9, x9, x2                      // dst_row += dst_pitch
    subs    w6, w6, #1
    b.ne    1b
9:  ret

.global retouch_p3_crop_call
retouch_p3_crop_call:
    cbz     x0, 9f
    cbz     x1, 9f
    cbz     x21, 9f
    ldr     w8, [x21, #8]                   // phase
    cmp     w8, #2                          // SAVE only
    b.ne    9f
    ldr     w8, [x21, #0x10]                // source type
    cmp     w8, #1                          // RAW/NEF only
    b.ne    9f
    ldr     w8, [x21, #0xc]                 // command kind
    cmp     w8, w3
    b.ne    9f
    cmp     w3, #26
    b.hi    9f
    movz    w9, #RETOUCH_SAVE_KINDS_LO
    movk    w9, #RETOUCH_SAVE_KINDS_HI, lsl #16
    lsr     w9, w9, w3
    tbz     w9, #0, 9f
    // Check M = [JOB + 0x790] is a converted FX NEF M
    ldr     x8, [x0, #0x790]
    cbz     x8, 9f
    ldr     w9, [x8, #0x26c]                // slot == 0 (converted to FX by uncrop_m)
    cbnz    w9, 9f
    movz    w10, #8280
    movk    w10, #5520, lsl #16
    ldr     w9, [x8, #0x270]                // full frame
    cmp     w9, w10
    b.ne    9f
    ldr     w9, [x8, #0x274]                // RAW window
    cmp     w9, w10
    b.ne    9f
    ldr     w9, [x8, #0x278]                // window origin (0, 0)
    cbnz    w9, 9f
    ldr     x9, [x8, #0x280]                // develop rect == (12, 8, 8268, 5512)
    adr     x10, p3_fx_rect
    ldr     x10, [x10]
    cmp     x9, x10
    b.ne    9f
    // A failed develop returns its status through CMD+0x18. Preserve
    // that failure at the effect boundary instead of reusing old pixels.
    ldrb    w9, [x21, #0x18]
    cbz     w9, .Lp3_developed
    mov     w0, w9
    ret
.Lp3_developed:
    // Check plane is a completed 8256 x 5504 FX plane (8-bit SDR or 10-bit packed HLG)
    ldrh    w9, [x1, #0x10]
    mov     w10, #8256
    cmp     w9, w10
    b.ne    9f
    ldrh    w9, [x1, #0x12]
    mov     w10, #5504
    cmp     w9, w10
    b.ne    9f
    ldr     x9, [x1, #0x18]                 // y_ptr
    cbz     x9, 9f
    ldr     x9, [x1, #0x20]                 // uv_ptr
    cbz     x9, 9f
    ldrh    w11, [x1, #8]                   // y_pitch
    ldrh    w12, [x1, #0xa]                 // uv_pitch
    cmp     w11, w12
    b.ne    9f
    ldr     w9, [x1]                        // format
    ldr     w10, [x1, #4]                   // pack_flag
    cmp     w9, #1
    b.ne    0f
    cbnz    w10, 9f
    mov     w12, #8256
    cmp     w11, w12
    b.ne    9f
    b       1f
0:  cmp     w9, #2
    b.ne    9f
    cmp     w10, #1
    b.ne    9f
    mov     w12, #11008
    cmp     w11, w12
    b.ne    9f
1:  sub     sp, sp, #0x80
    stp     x29, x30, [sp]
    mov     x29, sp
    stp     x19, x20, [sp, #0x10]
    stp     x21, x22, [sp, #0x20]
    stp     x23, x24, [sp, #0x30]
    stp     x25, x26, [sp, #0x40]
    stp     x27, x28, [sp, #0x50]
    mov     x19, x0                         // JOB
    mov     x20, x1                         // plane
    mov     x22, x2                         // arg2 (0)
    mov     w23, w3                         // kind
    mov     x24, x4                         // param
    mov     x25, x8                         // M = [JOB + 0x790]
    // Verify file_id [x21] via playback descriptor D -> shooting slot (1/2/3/4/6/8)
    ldr     w0, [x21]
    bl      uncropped_nef_slot
    cbz     w0, 8f                          // genuine FX or non-Uncropped NEF
    adr     x26, p3_area_table_local
    mov     w8, #P3_ROWS
2:  ldrh    w9, [x26]
    cmp     w9, w0
    b.eq    3f
    add     x26, x26, #P3_ROW_BYTES
    subs    w8, w8, #1
    b.ne    2b
    b       8f
3:  // Compute format-specific src_pitch (w28), dst_pitch (w27), src_x_bytes (w19->stack? keep in regs!)
    // Use [sp+0x60..0x7F] for M backup; keep format params in w27/w28 + reload row from x26 as needed.
    ldr     w8, [x20]                       // format: 1 (8-bit) or 2 (10-bit packed)
    cmp     w8, #1
    b.ne    4f
    mov     w28, #8256                      // src_pitch
    ldrh    w27, [x26, #20]                 // dst_pitch = pitch8 = align64(vis_w)
    b       5f
4:  ldrh    w27, [x26, #22]                 // dst_pitch = pitch10
    cbz     w27, 8f                         // reject a missing pitch
    mov     w28, #11008                     // src_pitch
5:  // Clean+invalidate full D-cache before CPU reads MIPU-developed FX Y & UV from DRAM
    ldr     x0, [x20, #0x18]
    movz    w1, #0x8000
    movk    w1, #8, lsl #16                 // 0x88000 -> full D-cache clean+invalidate (0x4016F418(7))
    bl      original_40D2B9C8
    // Compute src_x_bytes (w3) and copy_bytes (w5) from x26 and format [x20]
    ldr     w8, [x20]
    ldrh    w3, [x26, #16]                  // fx_x0
    ldrh    w5, [x26, #12]                  // vis_w
    cmp     w8, #1
    b.eq    6f
    mov     w9, #3
    udiv    w3, w3, w9
    lsl     w3, w3, #2                      // (fx_x0 / 3) * 4
    mov     w5, w27                         // pitch10 for aligned rows; dispatcher handles unaligned rows
6:  // Crop Y plane in place
    ldr     x0, [x20, #0x18]                // y_ptr
    mov     w1, w28                         // src_pitch
    mov     w2, w27                         // dst_pitch
    ldrh    w4, [x26, #18]                  // fx_y0
    ldrh    w6, [x26, #14]                  // vis_h
    mov     w7, #1                          // 1-byte Y edge replication
    bl      p3_crop_dispatch
    // Recompute w3/w5 (w3/w4 were zero-extended in p3_crop_plane; reload cleanly) and crop UV plane in place
    ldr     w8, [x20]
    ldrh    w3, [x26, #16]
    ldrh    w5, [x26, #12]
    cmp     w8, #1
    b.eq    7f
    mov     w9, #3
    udiv    w3, w3, w9
    lsl     w3, w3, #2
    mov     w5, w27
7:  ldr     x0, [x20, #0x20]                // uv_ptr
    mov     w1, w28                         // src_pitch
    mov     w2, w27                         // dst_pitch
    ldrh    w4, [x26, #18]                  // fx_y0
    ldrh    w6, [x26, #14]                  // vis_h
    mov     w7, #2                          // 2-byte (Cb, Cr) edge replication
    bl      p3_crop_dispatch
    // Clean full D-cache so hardware effect engines read cropped Y & UV from DRAM
    ldr     x0, [x20, #0x18]
    movz    w1, #0x8000
    movk    w1, #8, lsl #16                 // 0x88000 -> full D-cache clean (0x4016F368(7))
    bl      original_40D2B8B8
    // Update plane struct (+0x08..+0x13)
    ldrh    w8, [x26, #20]                  // buf_w = align64(vis_w)
    ldrh    w9, [x26, #12]                  // vis_w
    ldrh    w10, [x26, #14]                 // vis_h
    strh    w27, [x20, #8]                  // y_pitch
    strh    w27, [x20, #0xa]                // uv_pitch
    strh    w8, [x20, #0xc]                 // buf_w
    strh    w10, [x20, #0xe]                // buf_h
    strh    w9, [x20, #0x10]                // vis_w
    strh    w10, [x20, #0x12]               // vis_h
    // Save original FX fields of M onto [sp+0x60..0x7B]
    ldr     w8, [x25, #0x26c]
    str     w8, [sp, #0x60]
    ldr     w8, [x25, #0x274]
    str     w8, [sp, #0x64]
    ldr     w8, [x25, #0x278]
    str     w8, [sp, #0x68]
    ldr     w8, [x25, #0x27c]
    str     w8, [sp, #0x6c]
    ldr     x8, [x25, #0x280]
    str     x8, [sp, #0x70]
    ldr     w8, [x25, #0x28c]
    str     w8, [sp, #0x78]
    // Temporarily restore shooting-area geometry in M (matches a cropped NEF of that area)
    ldrh    w8, [x26]                       // slot
    str     w8, [x25, #0x26c]
    ldr     w8, [x26, #4]                   // win_w | win_h << 16
    str     w8, [x25, #0x274]
    ldr     w8, [x26, #8]                   // orig_x | orig_y << 16
    str     w8, [x25, #0x278]
    ldrh    w8, [x26, #4]                   // win_w
    ldrh    w9, [x26, #6]                   // win_h
    lsr     w10, w8, #1
    lsr     w11, w9, #1
    strh    w10, [x25, #0x27c]              // window-relative JPEG center x
    strh    w11, [x25, #0x27e]              // window-relative JPEG center y
    ldrh    w10, [x26, #12]                 // vis_w
    ldrh    w11, [x26, #14]                 // vis_h
    sub     w12, w8, w10
    lsr     w12, w12, #1                    // dx = (win_w - vis_w) / 2
    sub     w13, w9, w11
    lsr     w13, w13, #1                    // dy = (win_h - vis_h) / 2
    add     w14, w12, w10                   // right
    add     w15, w13, w11                   // bottom
    strh    w12, [x25, #0x280]
    strh    w13, [x25, #0x282]
    strh    w14, [x25, #0x284]
    strh    w15, [x25, #0x286]
    cmp     w23, #4                         // Trim writes its own target class in 0x407C075C
    b.eq    70f
    ldrh    w8, [x26, #2]                   // shooting preview class
    str     w8, [x25, #0x28c]
70: mov     x0, x19
    mov     x1, x20
    mov     x2, x22
    mov     w3, w23
    mov     x4, x24
    bl      original_407C0090
    mov     w27, w0                         // keep return status
    // Restore cached M back to clean FX so subsequent operations on the same file see FX
    ldr     w8, [sp, #0x60]
    str     w8, [x25, #0x26c]
    ldr     w8, [sp, #0x64]
    str     w8, [x25, #0x274]
    ldr     w8, [sp, #0x68]
    str     w8, [x25, #0x278]
    ldr     w8, [sp, #0x6c]
    str     w8, [x25, #0x27c]
    ldr     x8, [sp, #0x70]
    str     x8, [x25, #0x280]
    ldr     w8, [sp, #0x78]
    str     w8, [x25, #0x28c]
    mov     w0, w27
    b       80f
8:  mov     x0, x19
    mov     x1, x20
    mov     x2, x22
    mov     w3, w23
    mov     x4, x24
    bl      original_407C0090
80: ldp     x27, x28, [sp, #0x50]
    ldp     x25, x26, [sp, #0x40]
    ldp     x23, x24, [sp, #0x30]
    ldp     x21, x22, [sp, #0x20]
    ldp     x19, x20, [sp, #0x10]
    ldp     x29, x30, [sp]
    add     sp, sp, #0x80
    ret
9:  b       original_407C0090

// Trim's 18 original source indices retain the factory default-class getter.
// The nine new rows are 4:3, 2.39 and XPan, in L/M/S order. Use one of the
// five existing Trim targets. The wide sources start with a 16:9 box.
.global trim_initial_class
trim_initial_class:
    ldr     w8, [x20, #0xc]
    cmp     w8, #18
    b.hs    1f
    b       original_4063B79C
1:  cmp     w8, #21
    mov     w0, #1
    cinc    w0, w0, lo
    ret

// Image overlay: the picker compares its own 0x114-byte row before the later
// retouch pair check. Only substitute geometry in a temporary copy. Publishing
// the reference and evaluating the other row must use the same convention.
.global overlay_ref
overlay_ref:
    cbz     x0, .Lempty_ref
    mov     w2, #0
    b       .Lpicker
.Lempty_ref:
    ret

.global overlay_pair
overlay_pair:
    mov     x1, x0
    mov     w2, #1
    b       .Lpicker

.global overlay_motion
overlay_motion:
    mov     x1, x0
    mov     w2, #2

.Lpicker:
    stp     x19, x20, [sp, #-48]!
    stp     x21, x22, [sp, #16]
    stp     x29, x30, [sp, #32]
    mov     x29, sp
    mov     x19, x0
    mov     x20, x1
    mov     w21, w2
    cbz     x20, .Ldispatch
    ldr     w8, [x20, #0xc]
    tbz     w8, #1, .Ldispatch             // row has NEF, including a JPG+NEF group
    mov     w9, #0x314c                    // special, unsupported or ineligible
    tst     w8, w9
    b.ne    .Ldispatch
    ldr     w8, [x20, #0x34]
    cbz     w8, .Ldispatch                 // already FX
    ldr     w8, [x20, #0x4c]
    cbz     w8, .Ldispatch
    ldr     w0, [x20]
    cbz     w0, .Ldispatch
    bl      original_407B84CC
    tbnz    w0, #0, .Ldispatch
    ldr     w0, [x20]
    bl      original_407B9668              // same referenced node as playback mark
    cbz     x0, .Ldispatch
    mov     x22, x0
    ldrb    w8, [x22, #0x4e]
    tbz     w8, #0, .Lrelease
    ldrh    w8, [x22, #0x4c]
    tbz     w8, #2, .Lrelease              // NEF is still a member
    add     x0, x22, #0x50
    bl      d_uncropped_slot
    cbz     w0, .Lrelease
    add     x0, x22, #0x50
    bl      original_406BC688
    bl      original_407B5938
    ldr     w8, [x20, #0x34]
    cmp     w0, w8
    b.ne    .Lrelease                      // stale row
    mov     x0, x22
    bl      original_4085AA7C
    sub     sp, sp, #0x120
    mov     x0, sp
    mov     x1, x20
    mov     w2, #0x114                     // through final history entry
    bl      original_4127A900
    mov     x20, sp
    mov     w8, #8256
    movk    w8, #5504, lsl #16
    str     w8, [x20, #0xfc]
    str     wzr, [x20, #0x34]             // FX area
    str     wzr, [x20, #0x5c]             // FX aspect
    b       .Ldispatch
.Lrelease:
    mov     x0, x22
    bl      original_4085AA7C
.Ldispatch:
    mov     x0, x20
    cbz     w21, .Lref
    cmp     w21, #1
    b.ne    .Lmotion
    bl      .Lpair_body
    b       .Ldone
.Lmotion:
    bl      .Lmotion_body
    b       .Ldone
.Lref:
    mov     x0, x19
    mov     x1, x20
    bl      original_4063CA38              // x0 non-null; stock x1 check and pack
.Ldone:
    mov     sp, x29
    ldp     x29, x30, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #48
    ret
.Lpair_body:
    stp     x21, x20, [sp, #-0x20]!
    b       original_4063CAF8
.Lmotion_body:
    stp     x21, x20, [sp, #-0x20]!
    b       original_4063CD14

// p3_crop_plane takes byte offsets. For packed DX / square the crop starts
// inside a 32-bit word. Recover the exact sample coordinate from the row.
// Each little-endian word has samples at bits 0, 10 and 20; never shift its
// top two bits into visible pixels. Both planes use the same even horizontal origin.
p3_crop_dispatch:
    mov     w8, #11008
    cmp     w1, w8
    b.ne    p3_crop_plane
    // Packed HLG uses 4:2:0. Convert luma lines to interleaved chroma
    // rows before both copy paths. Keep horizontal offsets in samples.
    cmp     w7, #2
    b.ne    .Lp3_rows_ready
    lsr     w4, w4, #1
    lsr     w6, w6, #1
.Lp3_rows_ready:
    ldrh    w8, [x26, #16]
    mov     w15, #3
    udiv    w9, w8, w15
    msub    w10, w9, w15, w8
    cbz     w10, p3_crop_plane
    mov     w3, w8                         // original FX x in samples
    ldrh    w5, [x26, #12]                 // visible sample count
    madd    x8, x4, x1, x0                 // start of source scanline
    mov     x9, x0                         // start of destination scanline
    mov     w4, #10
    mul     w16, w10, w4
    mov     w17, #30
    sub     w17, w17, w16
1:  udiv    w10, w3, w15
    add     x10, x8, x10, lsl #2
    mov     x11, x9
    mov     w12, w5
    // Vector batches for the two unaligned 10-bit origins. Keep 16-byte
    // accesses aligned, including the look-ahead, and retain the scalar tail.
    // The two upper pad bits of each source word are discarded by SLI.
    orr     x13, x8, x9
    tst     x13, #15
    b.ne    2f
    cmp     w3, #1432
    b.eq    .Ldx
    cmp     w3, #1376
    b.ne    2f
    b       .Lsquare
.macro three_pixels a, b, dst, off, phase
    ext     v5.16b, \a\().16b, \b\().16b, #\off
    ext     v6.16b, \a\().16b, \b\().16b, #(\off+4)
    ushr    \dst\().4s, v5.4s, #\phase
    sli     \dst\().4s, v6.4s, #(30-\phase)
    bic     \dst\().4s, #0xc0, lsl #24
.endm
.macro p3_batch off, phase
    sub     x10, x10, #\off
8:  ldp     q0, q1, [x10]
    ldp     q2, q3, [x10, #32]
    ldr     q4, [x10, #64]
    add     x10, x10, #64
    three_pixels v0,v1,v0,\off,\phase
    three_pixels v1,v2,v1,\off,\phase
    three_pixels v2,v3,v2,\off,\phase
    three_pixels v3,v4,v3,\off,\phase
    stp     q0, q1, [x11], #32
    stp     q2, q3, [x11], #32
    sub     w12, w12, #48
    cmp     w12, #53
    b.hs    8b
    add     x10, x10, #\off
    b       2f
.endm
.Ldx:
    p3_batch 4,10
.Lsquare:
    p3_batch 8,20
    // Two adjacent source words supply three samples. Reserve the last
    // two visible samples for the tail, even if they cross a word boundary.
2:  ldp     w13, w14, [x10]
    add     x10, x10, #4
    and     w13, w13, #0x3fffffff
    lsr     w13, w13, w16
    lsl     w14, w14, w17
    orr     w13, w13, w14
    and     w13, w13, #0x3fffffff
    str     w13, [x11], #4
    sub     w12, w12, #3
    cmp     w12, #5
    b.hs    2b
    // Pack the remaining samples, then repeat the last Y or last UV pair
    // up to the actual byte pitch. The input is strictly ahead of output.
    sub     w10, w5, w12
3:  mov     w12, wzr
    mov     w13, wzr
4:  mov     w14, w10
    cmp     w10, w5
    b.lo    5f
    sub     w14, w5, #1
    cmp     w7, #2
    b.ne    5f
    tbnz    w10, #0, 5f
    sub     w14, w14, #1
5:  add     w14, w14, w3
    udiv    w0, w14, w15
    msub    w14, w0, w15, w14
    ldr     w0, [x8, x0, lsl #2]
    mul     w14, w14, w4
    lsr     w0, w0, w14
    and     w0, w0, #0x3ff
    lsl     w0, w0, w13
    orr     w12, w12, w0
    add     w10, w10, #1
    add     w13, w13, #10
    cmp     w13, #30
    b.lo    4b
    str     w12, [x11], #4
    add     x0, x9, x2
    cmp     x11, x0
    b.lo    3b
    add     x8, x8, x1
    mov     x9, x0
    subs    w6, w6, #1
    b.ne    1b
    ret

// The worker measures the selected lossless strip before allocating its
// buffers. The stock reader overwrites R+0x30 with the actual count and
// compares width/height only. Keep the original count across the call.
// At 407c8f4c X0=Q, X1=R, X21=command, X23=M. Q and R are local to this job.
.global retouch_single_read
retouch_single_read:
    ldr     w8, [x21, #8]
    cmp     w8, #2
    b.ne    9f
    ldr     w8, [x21, #0x10]
    cmp     w8, #1
    b.ne    9f
    ldr     w8, [x0, #0x14]
    cbnz    w8, 9f
    ldr     w8, [x1, #8]
    cbnz    w8, 9f
    ldr     w8, [x23, #0x2a4]
    cmp     w8, #1
    b.ne    9f
    ldr     w8, [x23, #0x26c]
    cbnz    w8, 9f
    ldr     w8, [x23, #0x274]
    mov     w9, #8280
    movk    w9, #5520, lsl #16
    cmp     w8, w9
    b.ne    9f
    ldr     w8, [x0]
    ldr     w9, [x21]
    cmp     w8, w9
    b.ne    7f
    ldr     w9, [x1, #0x30]
    cbz     w9, 7f
    ldr     x10, [x1, #0x28]
    cbz     x10, 7f
    stp     x0, x1, [sp, #-48]!
    stp     x8, x9, [sp, #16]
    stp     x10, x30, [sp, #32]
    bl      original_407D282C
    ldp     x10, x30, [sp, #32]
    ldp     x8, x9, [sp, #16]
    ldp     x0, x1, [sp], #48
    ldrb    w11, [x0, #0x18]
    cbnz    w11, 8f                         // keep native read/cancel result
    ldr     w11, [x0]
    cmp     w8, w11
    b.ne    7f
    ldr     w11, [x21]
    cmp     w8, w11
    b.ne    7f
    ldr     w11, [x1, #0x30]
    cmp     w9, w11
    b.ne    7f
    ldr     x11, [x1, #0x28]
    cmp     x10, x11
    b.ne    7f
    ldr     x10, [sp, #0x3f8]              // slot from 407d56c4
    cbz     x10, 7f
    ldr     x10, [x10, #0x48]
    cbz     x10, 7f
    ldr     x11, [x1, #0x38]                // same destination as the develop job
    cmp     x10, x11
    b.eq    8f
7:  mov     w8, #1
    strb    w8, [x0, #0x18]                 // normal worker read-error exit
8:  ret
9:  b       original_407D282C

// Single-use identity for the full-size Trim hand-off.
.macro state reg
    addr    \reg, 0xf000, 0x1019, 0xa
.endm
.org 0x1000
// Keep the native waits, logs and cleanup. Only clear the job's success latch.
// x8-x12 are dead at the service-return sites, x0-x7 preserved for logging.
// CBZ, TBZ, EOR and non-SUBS comparisons keep NZCV intact.
.text
.macro fail_job job
    mov     w10, #0x6578
    ldr     w9, [\job, x10]
    eor     w9, w9, #2
    cbnz    w9, 9f
    mov     w10, #0x6758
    ldrb    w9, [\job, x10]
    eor     w9, w9, #1
    cbnz    w9, 9f
    ldr     x9, [\job, #0x6748]
    cbz     x9, 9f
    ldr     x10, [\job, #0x18]
    cbz     x10, 9f
    ldr     x11, [x10, #0x790]
    cbz     x11, 9f
    ldr     w12, [x11, #0x2570]
    cbnz    w12, 9f
    mov     w10, #0x2810
    ldrb    w12, [x11, x10]
    cbnz    w12, 9f
    ldr     w12, [x11, #0x2fc]
    cbnz    w12, 9f
    ldr     w12, [x11, #0x26c]
    cbnz    w12, 9f
    ldr     w12, [x11, #0x29c]
    cbnz    w12, 9f
    ldr     w12, [x11, #0x278]
    cbnz    w12, 9f
    mov     w10, #8280
    movk    w10, #5520, lsl #16
    ldr     w12, [x11, #0x270]
    eor     w12, w12, w10
    cbnz    w12, 9f
    ldr     w12, [x11, #0x274]
    eor     w12, w12, w10
    cbnz    w12, 9f
    mov     w9, #0x6750
    strb    wzr, [\job, x9]
9:
.endm

.global mipu
mipu:
    cbnz    w0, 1f
    fail_job x19
1:  mov     w0, w21
    b       original_40EAA4F4

.global transfer
transfer:
    fail_job x19
    b       original_40EB5AEC

.global sflt
sflt:
    cbnz    w0, 1f
    // Both original parity wrappers reserve 16 bytes for a single LR store.
    // This wrapper pairs it with x0. Check the caller before using that copy.
    ldr     x9, [sp, #0x28]
    mov     w10, #0x9c14
    movk    w10, #0x40ea, lsl #16
    eor     x11, x9, x10
    cbz     x11, 2f
    add     x10, x10, #0x1c
    eor     x11, x9, x10
    cbnz    x11, 1f
2:  ldr     x8, [sp, #0x38]
    fail_job x8
1:  mov     w0, w20
    b       original_40EA9BC0

// Clear stale preview geometry only for verified full sized SDR Trim.
.org 0x1400
.text
.global full_trim
full_trim:
    state   x12
    stp     xzr, xzr, [x12]
    str     wzr, [x12, #16]
    ldr     x24, [sp, #0x430]
    cbz     x24, 1f
    ldr     w8, [x21, #8]
    eor     w8, w8, #2
    cbnz    w8, 1f
    ldr     w8, [x21, #12]
    eor     w8, w8, #4
    cbnz    w8, 1f
    ldr     w8, [x21, #16]
    eor     w8, w8, #1
    cbnz    w8, 1f
    mov     w9, #0x2810
    ldrb    w8, [x23, x9]
    lsr     w8, w8, #1
    cbnz    w8, 1f
    ldr     w8, [x23, #0x2fc]
    cbnz    w8, 1f
    ldr     w8, [x23, #0x26c]
    cbnz    w8, 1f
    ldr     w8, [x23, #0x29c]
    cbnz    w8, 1f
    ldr     w8, [x23, #0x278]
    cbnz    w8, 1f
    mov     w10, #8280
    movk    w10, #5520, lsl #16
    ldr     w8, [x23, #0x270]
    eor     w8, w8, w10
    cbnz    w8, 1f
    ldr     w8, [x23, #0x274]
    eor     w8, w8, w10
    cbnz    w8, 1f
    ldr     x11, [sp, #0x3f8]
    cbz     x11, 1f
    ldr     w8, [x11, #0x30]
    sub     w8, w8, #5
    cbnz    w8, 1f
    ldur    w8, [x11, #0x3a]
    eor     w8, w8, w10
    cbnz    w8, 1f
    ldrh    w8, [x11, #0x38]
    sub     w8, w8, #0x3000
    sub     w8, w8, #2208
    cbnz    w8, 1f
    mov     w10, #8256
    movk    w10, #5504, lsl #16
    ldr     w8, [x24, #0x3c]
    eor     w8, w8, w10
    cbnz    w8, 1f
    ldrb    w8, [x23, x9]
    cbz     w8, 2f
    strb    wzr, [x23, x9]
2:  ldr     w10, [x21]
    str     w10, [x12, #16]
    stp     x22, x21, [x12]
1:  b       original_407C8F9C

// The metadata parser promotes DX Uncropped NEFs to FX. Recheck the
// original playback descriptor and file member before reusing a grey map.
.org 0x1a00
.global trim_map
trim_map:
    cbnz    w1, .Lnative
    cmp     x0, x22
    b.ne    .Lnative
    cbz     x22, .Lnative
    cbz     x21, .Lnative
    cbz     x23, .Lnative
    mov     x8, #0xf000
    movk    x8, #0x1019, lsl #16
    movk    x8, #0xa, lsl #32
    ldp     x9, x10, [x8]
    cmp     x9, x22
    ccmp    x10, x21, #0, eq
    b.ne    .Lnative
    ldr     w9, [x8, #16]
    ldr     w10, [x21]
    cmp     w9, w10
    stp     xzr, xzr, [x8]
    str     wzr, [x8, #16]
    b.ne    .Lnative
    ldp     w9, w10, [x21, #8]
    cmp     w9, #2
    ccmp    w10, #4, #0, eq
    b.ne    .Lnative
    ldr     w9, [x21, #16]
    cmp     w9, #1
    b.ne    .Lnative
    stp     x0, x30, [sp, #-16]!
    ldr     w0, [x21]
    bl      original_40B9D088
    cmp     w0, #1                        // Uncropped DX L only
    ldp     x0, x30, [sp], #16
    mov     w1, wzr
    b.ne    .Lnative
    ldr     x9, [x22, #0x790]
    cmp     x9, x23
    b.ne    .Lnative
    ldr     w8, [x23, #0x2fc]
    cbnz    w8, .Lnative
    mov     w9, #0x2810
    ldrb    w8, [x23, x9]
    cbnz    w8, .Lnative
    ldrh    w8, [x23, #0x6a0]
    mov     w10, #0x2260
    cmp     w8, w10
    b.ne    .Lnative
    ldr     x9, [x22, #0x750]
    cbnz    x9, .Lnative
    mov     x10, #0xcd08
    movk    x10, #0x476, lsl #16
    movk    x10, #0xa, lsl #32
    add     x11, x10, #16
    ldr     x12, [x23, #0x2558]
    cmp     x12, x11
    b.ne    .Lnative
    ldr     x9, [x23, #0x2560]
    add     x12, x11, #0x60
    cmp     x9, x12
    b.ne    .Lnative
    ldr     w9, [x11, #0xc]
    cbnz    w9, .Lnative
    ldr     w9, [x11, #0x10]
    cbnz    w9, .Lnative
    ldr     w9, [x11, #0x6c]
    cbnz    w9, .Lnative
    ldr     x12, [x10]
    cbz     x12, .Lnative
    ldr     x9, [x12, #8]
    cbz     x9, .Lnative
    ldr     x13, [x9]
    cbz     x13, .Lnative
    tst     x13, #0x1ff
    b.ne    .Lnative
    ldr     x14, [x11]
    cmp     x13, x14
    b.ne    .Lnative
    ldr     w14, [x9, #8]
    ldr     w15, [x11, #8]
    cmp     w14, w15
    b.ne    .Lnative
    cmp     w14, #0x18000
    b.lo    .Lnative
    // Preserve the live lease and descriptor across the isolated call.
    stp     x11, x12, [sp, #-32]!
    stp     x13, x8, [sp, #16]
    mov     x0, x13
    mov     w1, #128
    mov     w2, #0x18000
    bl      original_4127AB40
    ldr     x0, [sp, #16]
    mov     w1, #0x18000
    bl      original_40D2B9C8
    ldr     x11, [sp]
    mov     w8, #0x18000
    mov     w9, #384
    movk    w9, #256, lsl #16
    str     w8, [x11, #12]
    str     w9, [x11, #16]
    strh    wzr, [x23, #0x6a0]
    mov     x0, x22
    mov     w1, wzr
    bl      original_407D4788
    // Replay 407C8FF0..407C9000, allowing for 32 bytes on the stack.
    ldr     x2, [sp, #0x418]
    add     x3, x24, #0x30
    mov     x0, x20
    mov     x1, x22
    bl      original_407D48F8
    ldp     x11, x12, [sp]
    ldp     x13, x8, [sp, #16]
    add     sp, sp, #32
    strh    w8, [x23, #0x6a0]
    ldur    x9, [x11, #-16]
    cmp     x9, x12
    b.ne    1f
    ldr     x9, [x11]
    cmp     x9, x13
    b.ne    1f
    str     wzr, [x11, #12]
    str     wzr, [x11, #16]
1:  mov     x30, #0x9004
    movk    x30, #0x407c, lsl #16
    b       original_407C9004
.Lnative:
    b       original_407D4788
// DX NEF processing. The reader promotes the visible rectangle to FX
// before the writer sees it. Remember provenance in this parsed M only,
// using a value distinct from the shutter marks 0x5348 and 0x0d10.
// The caller is at the full parse exit with x25=M, LR saved. Never edit
// the source AF record: a subsequent DX effect can use the same M.
#define AF_DX_SOURCE 0xaf01
.org 0x1d00
.global af_parse_start
af_parse_start:
    ldrh    w2, [x25, #0x516]
    mov     w1, #AF_DX_SOURCE
    cmp     w2, w1
    b.ne    1f
    strh    wzr, [x25, #0x516]
1:  ldr     w1, [x25, #0x29c]        // displaced tier load
    ret

.org 0x1d20
.global af_promote
af_promote:
    str     wzr, [x25, #0x26c]       // displaced FX slot store
    cmp     w1, #1                    // original shooting slot DX
    b.ne    1f
    ldrh    w2, [x25, #0x1a18]
    lsr     w2, w2, #8
    cmp     w2, #1                    // AFInfo2 coordinates, no grid
    b.ne    1f
    mov     w2, #AF_DX_SOURCE
    strh    w2, [x25, #0x516]
1:  ret

// Only the coordinate arm of MakerNote B7, after all four halfwords
// are populated. x24=M, x21=tag. The parent restores LR, consumes no
// x8..x17 here and compares w23 immediately on return. Keep focus status.
// Centers are fractions of the selected view. Scale extents separately
// and translate centers only. Round half up in the 8256 x 5504 AF plane.
.global af_write_fx
af_write_fx:
    strb    w9, [x21, #0x4a]          // displaced FocusResult
    cmp     w23, #0x11                // NEF Processing
    b.ne    9f
    ldrh    w8, [x24, #0x516]
    mov     w9, #AF_DX_SOURCE
    cmp     w8, w9
    b.ne    9f
    ldr     w8, [x24, #0x26c]
    ldr     w9, [x24, #0x278]
    orr     w8, w8, w9
    cbnz    w8, 9f
    ldr     w8, [x24, #0x270]
    ldr     w9, [x24, #0x274]
    mov     w10, #8280
    movk    w10, #5520, lsl #16
    cmp     w8, w10
    ccmp    w9, w10, #0, eq
    b.ne    9f
    ldrh    w8, [x21, #0x3e]
    ldrh    w9, [x21, #0x40]
    mov     w10, #8256
    mov     w11, #5504
    cmp     w8, w10
    ccmp    w9, w11, #0, eq
    b.ne    9f
    ldrh    w10, [x21, #0x42]
    ldrh    w11, [x21, #0x44]
    ldrh    w12, [x21, #0x46]
    ldrh    w13, [x21, #0x48]
    cbz     w12, 9f
    cbz     w13, 9f
    cmp     w10, w8
    b.hs    9f
    cmp     w11, w9
    b.hs    9f
    cmp     w12, w8
    b.hi    9f
    cmp     w13, w9
    b.hi    9f
    adr     x14, p3_area_table_local  // DX visible width/height and origin
    ldrh    w15, [x14, #12]
    ldrh    w16, [x14, #14]
    lsr     w17, w8, #1
    madd    w10, w10, w15, w17
    madd    w12, w12, w15, w17
    lsr     w17, w9, #1
    madd    w11, w11, w16, w17
    madd    w13, w13, w16, w17
    udiv    w10, w10, w8
    udiv    w11, w11, w9
    udiv    w12, w12, w8
    udiv    w13, w13, w9
    ldrh    w15, [x14, #16]
    ldrh    w16, [x14, #18]
    add     w10, w10, w15
    add     w11, w11, w16
    strh    w10, [x21, #0x42]
    strh    w11, [x21, #0x44]
    strh    w12, [x21, #0x46]
    strh    w13, [x21, #0x48]
9:  ret
