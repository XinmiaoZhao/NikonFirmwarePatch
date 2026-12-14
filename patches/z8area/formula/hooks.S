// Entry immediately after CMP w11,#512. Preserve its flags and x12.
// Only photo live geometry (kind 1, area 3) takes the A40 low formula.
.text
.global crop_formula
crop_formula:
    str     x12, [sp, #-16]!
    ldr     w12, [x19, #0x40]
    eor     w12, w12, #1
    cbnz    w12, original
    ldr     w12, [x19, #0x44]
    eor     w12, w12, #3
    cbnz    w12, original
    ldr     x12, [sp], #16
    b       original_410B7C78
original:
    ldr     x12, [sp], #16
    b.lt    low
    b       original_410B7C68
low:
    b       original_410B7C78
// Pair the photo live-view transforms in Nikon's full-frame AF coordinates.
// Both sites are reached only after the factory wide cases (areas 4..7).
.text
.global crop_tracking_to_sensor
crop_tracking_to_sensor:
    cmp w14,#3
    b.ne 1f
    str x16,[sp,#-16]!
    ldr w16,[x22]                // geometry kind
    cmp w16,#1
    ldr x16,[sp],#16
    b.ne 1f
    b original_41056940       // center in a 3:2 canvas, restore full-height scale
1:  cmp w14,#8
    b original_4105697C

.global crop_tracking_from_sensor
crop_tracking_from_sensor:
    cmp w1,#3
    b.ne 1f
    str x16,[sp,#-16]!
    ldr w16,[x21]
    cmp w16,#1
    ldr x16,[sp],#16
    b.ne 1f
    mov w10,#0xd800              // 3456 << 4; native tail converts to Q8
    b original_41055B40          // subtract the centered margin, clamp, scale
1:  cmp w1,#8
    b original_41055B68

// Photo AF reference -> active view (41055A3C). Slots 2 and 6 inherit
// 5:4 and 16:9 constants, respectively. Their reverse path 41056754
// actually centers 1136x852 and 1280x472 in a 3:2 reference. Invert its
// endpoint-preserving scale, not the rounded JPEG dimensions:
// span = 1 + (reference - 1) * (active - 1) / (canvas - 1).
// Horizontal canvas: 852 * 3/2. Vertical canvas: floor(1280*512/3) in Q8.
// Keep Nikon's subtraction, clamp and endpoint math in both continuations.
// x21 is the per-call geometry request, sp+100 the current geometry.
// Both ADD sites follow existing dispatch, with NZCV dead before next CMP.
.macro photo_window slot, width, height, fallback
    cmp w1, #\slot
    b.ne \fallback
    ldr w16, [x21]
    cmp w16, #1
    b.ne \fallback
    ldr w16, [sp, #0x110]    // original sp+100, after saving x16/x17
    mov w17, #\width
    movk w17, #\height, lsl #16
    cmp w16, w17
    b.ne \fallback
    mov w16, #8256
    cmp w11, w16
    b.ne \fallback
.endm

.global af_photo_43_width
af_photo_43_width:
    stp x16, x17, [sp, #-16]!
    photo_window 2, 1136, 852, 1f
    mov w16, #5504
    cmp w10, w16
    b.ne 1f
    // w10 is shifted left by 6 in the factory tail, so supply Q2.
    mov w10, #(4 + ((8256-1)*(1136-1)*4 + 638)/1277)
    b 2f
1:  add w10, w10, w10, lsl #2
2:  ldp x16, x17, [sp], #16
    b original_41055B78

.global af_photo_xpan_height
af_photo_xpan_height:
    stp x16, x17, [sp, #-16]!
    photo_window 6, 1280, 472, 1f
    mov w16, #5504
    cmp w10, w16
    b.ne 1f
    // 218453 - 256 = 218197. Factory tail expects Q4.
    mov w10, #(16 + ((5504-1)*(472-1)*4096 + 109098)/218197)
    b 2f
1:  add w10, w11, w11, lsl #3
2:  ldp x16, x17, [sp], #16
    b original_41055B40

// Automatic-area AF. The playback page and focus zoom share a table of
// 405 rectangles, indexed by the original AFInfo2 focus bits. The stock
// lookup has no row for playback areas 2, 3 or 7. Select an immutable
// crop of the FX table only for a known still size. In particular do
// not classify a native video frame grab as an XPan photograph.
// Both callers already save LR, with x2 and x8..x12 dead at the call.
.global af_grid_page
af_grid_page:
    mov x2, x20
    b af_grid
.global af_grid_zoom
af_grid_zoom:
    mov x2, x19
af_grid:
    cmp w1, #1
    b.hi 9f
    cmp w0, #2
    b.eq 1f
    cmp w0, #3
    b.eq 2f
    cmp w0, #7
    b.ne 9f
    mov w8, #6
    mov w9, #4
    b 3f
1:  mov w8, #2
    mov w9, #0
    b 3f
2:  mov w8, #3
    mov w9, #2
3:  movz x10, #0xa568
    movk x10, #0x0297, lsl #16
    movk x10, #0xa, lsl #32           // L/M/S visible sizes, indexed by slot
    ldr x10, [x10, x8, lsl #3]
    ldr w8, [x2, #0x750]
    ldp w11, w12, [x10]
    cmp w8, w11
    ccmp w8, w12, #4, ne
    b.eq 4f
    ldr w11, [x10, #8]
    cmp w8, w11
    b.ne 9f
4:  add w9, w9, w1
    mov w10, #0x1300
    movz x11, #0x8000
    movk x11, #0x40b8, lsl #16        // 40B88000, six read-only rows
    umaddl x0, w9, w10, x11
    ret
9:  b original_40695C34
