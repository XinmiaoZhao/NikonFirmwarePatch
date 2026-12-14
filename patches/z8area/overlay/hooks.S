// 07.36 dual NEF Image Overlay, no changes to single Trim or Lighten/Darken.
.text
.macro state reg
    mov \reg, #0xbf80
    movk \reg, #0x1019, lsl #16
    movk \reg, #0xa, lsl #32
.endm
.macro both fallback
    ldp w8, w9, [x19, #16]
    cmp w8, #1
    ccmp w9, #1, #0, eq
    b.ne \fallback
.endm
.global read_a
read_a:
    both .Lread_native
    mov w3, wzr
    mov x4, x26
    mov x5, x22
    b .Lread
.global read_b
read_b:
    both .Lread_native
    mov w3, #1
    mov x4, x28
    mov x5, x24
.Lread:
    // Check only the SDR full FX lossless path.
    ldr w8, [x5, #0x26c]
    cbnz w8, .Lread_native
    ldr w8, [x5, #0x2a4]
    cmp w8, #1
    b.ne .Lread_native
    ldr w8, [x5, #0x2fc]
    cbnz w8, .Lread_native
    ldr w8, [x5, #0x274]
    mov w9, #8280
    movk w9, #5520, lsl #16
    cmp w8, w9
    b.ne .Lread_native
    stp x0, x1, [sp, #-80]!
    stp x3, x4, [sp, #16]
    str x30, [sp, #32]
    add x8, x19, x3, lsl #2
    ldr w9, [x8, #4]
    ldr w10, [x0]
    cmp w9, w10
    b.ne .Lbad_read
    ldr w10, [x1]
    cmp w9, w10
    b.ne .Lbad_read
    ldr w10, [x1, #8]
    cbnz w10, .Lbad_read
    ldr x10, [x1, #40]
    ldr w11, [x1, #48]
    cbz x10, .Lbad_read
    cbz w11, .Lbad_read
    stp x10, x11, [sp, #40]
    str w9, [sp, #56]
    // The compressed strip also has a leased, shared staging buffer. An
    // unchanged read must not masquerade as a fresh decode on the next leg.
    str wzr, [sp, #60]
    cmp w11, #0xd00, lsl #12
    b.lo 1f
    ldr w8, [x1, #52]
    cmp w11, w8
    b.hi .Lbad_read
    tst x10, #63
    b.ne 1f
    str w11, [sp, #60]
    mov x0, x10
    mov w1, wzr
    bl .Lprobe
    ldp x0, x1, [sp]
1:  bl original_407D282C
    ldp x0, x1, [sp]
    ldp x3, x4, [sp, #16]
    ldrb w8, [x0, #24]
    cbnz w8, .Lread_done
    ldp x10, x11, [sp, #40]
    ldr x8, [x1, #40]
    ldr w9, [x1, #48]
    cmp x8, x10
    ccmp w9, w11, #0, eq
    b.ne .Lbad_read
    ldr w8, [sp, #56]
    ldr w9, [x0]
    ldr w10, [x1]
    cmp w8, w9
    ccmp w8, w10, #0, eq
    b.ne .Lbad_read
    add x9, x19, x3, lsl #2
    ldr w10, [x9, #4]
    cmp w8, w10
    b.ne .Lbad_read
    cbz x4, .Lbad_read
    ldr x8, [x4, #0x48]
    ldr x9, [x1, #56]
    cbz x8, .Lbad_read
    cmp x8, x9
    b.ne .Lbad_read
    cbz w3, 1f
    ldr x9, [x26, #0x48]
    cmp x8, x9
    b.eq .Lbad_read
1:  ldr w8, [sp, #60]
    cbz w8, 2f
    ldr x0, [sp, #40]
    mov w1, #1
    bl .Lprobe
    cbz w0, 2f
    ldr x0, [sp]
    mov w9, #1
    strb w9, [x0, #24]
    b .Lread_done
2:  b .Lread_done
.Lbad_read:
    mov w12, #3
    strb w12, [x0, #24]
.Lread_done:
    ldr x30, [sp, #32]
    add sp, sp, #80
    ret
.Lread_native:
    b original_407D282C

// Probe two cache lines INSIDE a newly leased destination, never the file
// input or any existing source. The consumer must not see either sentinel.
// x0 base. w1 0 arm, 1 verify. Each location is in the visible area.
.Lprobe:
    stp x19, x20, [sp, #-48]!
    stp x21, x30, [sp, #16]
    add x19, x0, #1, lsl #12
    mov w20, w1
    mov w21, #2
1:  mov x0, x19
    mov w1, #64
    cbnz w20, 2f
    mov x8, #0x5555555555555555
    mvn x9, x8
    stp x8, x9, [x19]
    bl original_40D2B9C8
    b 3f
2:  bl original_40D2B940
    ldp x8, x9, [x19]
    mov x10, #0x5555555555555555
    // An exact sentinel has complementary halves.
    mvn x11, x10
    cmp x8, x10
    ccmp x9, x11, #0, eq
    b.eq 4f
3:  add x19, x19, #0xc00, lsl #12
    subs w21, w21, #1
    b.ne 1b
4:  mov w0, w21
    ldp x21, x30, [sp, #16]
    ldp x19, x20, [sp], #48
    ret

.global decode_a
decode_a:
    mov x3, x26
    mov w4, wzr
    b .Ldecode
.global decode_b
decode_b:
    mov x3, x28
    mov w4, #1
.Ldecode:
    both .Ldecode_native
    ldr w8, [x1, #8]
    cbnz w8, .Ldecode_native
    ldr w8, [x2, #0x2a4]
    cmp w8, #1
    b.ne .Ldecode_native
    ldr w8, [x2, #0x2fc]
    cbnz w8, .Ldecode_native
    ldr w8, [x2, #0x26c]
    cbnz w8, .Ldecode_native
    ldr w8, [x1, #0x68]
    mov w9, #8280
    movk w9, #5520, lsl #16
    cmp w8, w9
    b.ne .Ldecode_native
    stp x0, x1, [sp, #-64]!
    stp x2, x30, [sp, #16]
    ldr x8, [x1, #56]
    stp x8, x4, [sp, #32]
    cbz x8, 4f
    tst x8, #63
    b.ne 4f
    ldr x9, [x3, #8]
    cbz x9, 4f
    ldr x10, [x9]
    cmp x10, x8
    b.ne 4f
    ldr w10, [x9, #8]
    cmp w10, #0xd00, lsl #12
    b.lo 4f
    ldr x11, [x1, #40]
    ldr w9, [x1, #48]
    add x9, x11, x9
    cmp x8, x9
    b.hs 1f
    add x10, x8, x10
    cmp x11, x10
    b.lo 4f
1:  mov x0, x8
    mov w1, wzr
    bl .Lprobe
    ldp x0, x1, [sp]
    ldr x2, [sp, #16]
    bl original_407D46CC
    ldr x8, [sp]
    ldrb w8, [x8, #24]
    cbnz w8, 5f
    ldr x0, [sp, #32]
    mov w1, #1
    bl .Lprobe
    cbnz w0, 4f
    b 5f
4:  ldr x8, [sp]
    mov w9, #1
    strb w9, [x8, #24]
5:
    ldr x30, [sp, #24]
    add sp, sp, #64
    ret
.Ldecode_native:
    b original_407D46CC

.global bind_map
bind_map:
    both .Lbind_native
    stp x19, x20, [sp, #-80]!
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    stp x25, x30, [sp, #48]
    mov x21, x0
    mov w22, w1
    mov w24, #1
    ldr x23, [x21, #0x790]
    ldr w8, [x23, #0x26c]
    cbnz w8, .Lbind
    ldr w8, [x23, #0x2a4]
    cmp w8, #1
    b.ne .Lbind
    ldr w8, [x23, #0x2fc]
    cbnz w8, .Lbind
    ldr w8, [x23, #0x274]
    mov w9, #8280
    movk w9, #5520, lsl #16
    cmp w8, w9
    b.ne .Lbind
    add x8, x19, x22, lsl #2
    ldr w0, [x8, #4]
    bl original_40B9D088       // pinned uncropped_nef_slot in the retained Trim unit
    cbz w0, .Lbind
    mov w24, #3
    mov x8, #0xcd08
    movk x8, #0x0476, lsl #16
    movk x8, #0xa, lsl #32
    ldr x25, [x8, x22, lsl #3]
    cbz x25, .Lbind
    add x8, x8, #16
    mov x9, #40
    madd x8, x22, x9, x8
    ldr x9, [x23, #0x2558]
    ldr x10, [x23, #0x2560]
    add x11, x8, #0x60
    cmp x9, x8
    ccmp x10, x11, #0, eq
    b.ne .Lbind
    ldr w9, [x8, #12]
    ldr w10, [x8, #16]
    ldr w11, [x8, #0x6c]
    orr w9, w9, w10
    orr w9, w9, w11
    cbnz w9, .Lbind
    ldr x9, [x25, #8]
    cbz x9, .Lbind
    ldr x0, [x9]
    ldr w10, [x9, #8]
    ldr x11, [x8]
    ldr w12, [x8, #8]
    cmp x0, x11
    ccmp w10, w12, #0, eq
    b.ne .Lbind
    cbz x0, .Lbind
    tst x0, #0x1ff
    b.ne .Lbind
    cmp w10, #0x18000
    b.lo .Lbind
    stp x0, x8, [sp, #64]
    mov w1, #128
    mov w2, #0x18000
    bl original_4127AB40
    ldr x0, [sp, #64]
    mov w1, #0x18000
    bl original_40D2B9C8
    ldr x8, [sp, #72]
    mov w9, #0x18000
    mov w10, #384
    movk w10, #256, lsl #16
    str w9, [x8, #12]
    str w10, [x8, #16]
    strh wzr, [x23, #0x6a0]     // owned by this operation until stock release
    mov w24, #2
.Lbind:
    mov x0, x21
    mov w1, w22
    bl original_407D4788
    cmp w24, #2
    b.ne 1f
    ldr x8, [sp, #72]
    str wzr, [x8, #12]
    str wzr, [x8, #16]
    ldr x8, [x21, #0x750]
    cmp x8, x25
    b.eq 1f
    mov w24, #3
1:  cmp w24, #3
    b.ne 2f
    strb w24, [x20]
2:
    ldp x25, x30, [sp, #48]
    ldp x23, x24, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp], #80
    ret
.Lbind_native:
    b original_407D4788

.global develop_a
develop_a:
    mov w4, wzr
    b .Ldevelop
.global develop_b
develop_b:
    mov w4, #1
.Ldevelop:
    both .Ldevelop_native
    ldrb w8, [x0]
    cbnz w8, .Lskip
    stp x0, x1, [sp, #-80]!
    stp x2, x3, [sp, #16]
    stp x4, x30, [sp, #32]
    str xzr, [sp, #48]
    ldr x8, [x1, #0x790]
    ldr w9, [x8, #0x2fc]
    cbnz w9, .Lsubmit
    ldr w9, [x8, #0x2a4]
    cmp w9, #1
    b.ne .Lsubmit
    ldr w9, [x8, #0x26c]
    cbnz w9, .Lsubmit
    ldr w9, [x3, #16]
    mov w10, #8256
    movk w10, #5504, lsl #16
    cmp w9, w10
    b.ne .Lsubmit
    ldp x0, x10, [x3, #24]
    cbz x0, .Ldev_error
    cbz x10, .Ldev_error
    orr x8, x0, x10
    tst x8, #63
    b.ne .Ldev_error
    sub x8, x10, x0
    cmp x8, #0xd00, lsl #12
    b.lo .Ldev_error
    ldur x9, [x3, #-40]        // slot + 8
    cbz x9, .Ldev_error
    ldr x11, [x9]
    sub x13, x0, x11
    cmp x13, #511
    b.hi .Ldev_error
    ldr w9, [x9, #8]
    add x8, x8, #0xd00, lsl #12
    add x8, x8, x13
    cmp x9, x8
    b.lo .Ldev_error
    cbz w4, 1f
    mov x9, #0xd748
    movk x9, #0x0476, lsl #16
    movk x9, #0xa, lsl #32
    ldr x9, [x9]
    cbz x9, .Ldev_error
    ldp x8, x11, [x9, #24]
    cmp x8, x0
    b.eq .Ldev_error
    cmp x11, x10
    b.eq .Ldev_error
1:  stp x0, x10, [sp, #48]
    mov w1, wzr
    bl .Lprobe
    ldr x0, [sp, #56]
    mov w1, wzr
    bl .Lprobe
.Lsubmit:
    ldp x0, x1, [sp]
    ldp x2, x3, [sp, #16]
    bl original_407D48F8
    ldrb w12, [x20]
    cbnz w12, .Ldev_return
    ldr x0, [sp, #48]
    cbz x0, .Ldev_return
    ldr x8, [sp, #24]
    ldp x9, x10, [x8, #24]
    ldr x11, [sp, #56]
    cmp x0, x9
    ccmp x11, x10, #0, eq
    b.ne .Ldev_error
    mov w1, #1
    bl .Lprobe
    cbnz w0, .Ldev_error
    ldr x0, [sp, #56]
    mov w1, #1
    bl .Lprobe
    cbnz w0, .Ldev_error
    b .Ldev_return
.Ldev_error:
    mov w8, #1
    strb w8, [x20]
.Ldev_return:
    ldr x30, [sp, #40]
    add sp, sp, #80
.Lskip:
    ret
.Ldevelop_native:
    b original_407D48F8

.global require_both
require_both:
    both 1f
    ldrb w9, [x20]
    cbz w9, 1f
    mov w0, wzr
    ret
1:  b original_407C018C

// The NEF previews are already cropped. Project both onto a common central
// window with the first preview's aspect. Keep the FX save completely separate.
// Only 640-wide VGA, SDR JPEG decoder, proven FX/DX/4:3 pairs.
.global preview_a
preview_a:
    // Retain the worker dimensions for the native fallback and comparison.
    ldp w8, w9, [x19, #16]
    orr w8, w8, w9
    cmp w8, #1
    b.hi 1f
    state x8
    ldr x9, [x0, #0x58]
    add x9, x9, #0x390
    ldur w10, [x9, #6]
    ldr w11, [x0]
    stp w10, w11, [x8, #16]
1:  b original_407D1950

.global preview_b
preview_b:
    ldp w8, w9, [x19, #16]
    orr w8, w8, w9
    cmp w8, #1
    b.hi .Lp_native
    stp x19, x20, [sp, #-128]!
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    stp x25, x26, [sp, #48]
    stp x27, x28, [sp, #64]
    stp x29, x30, [sp, #80]
    mov x20, x0
    mov x21, x1
    bl original_407D1950
    ldrb w8, [x20, #24]
    cbnz w8, .Lp_end
    add x24, x21, #0x128
    ldp w10, w11, [x19, #4]
    ldr w8, [x24]
    ldr w9, [x21]
    cmp w8, w10
    ccmp w9, w11, #0, eq
    b.ne .Lp_end
    ldr w12, [x20]
    cmp w11, w12
    b.ne .Lp_end
    state x8
    ldp w22, w9, [x8, #16]
    cmp w9, w10
    b.ne .Lp_end
    ldr x8, [x20, #0x58]
    add x8, x8, #0x390
    ldur w23, [x8, #6]
    mov w0, w10
    ldr w1, [x19, #16]
    mov w2, w22
    bl .Larea
    cbz w0, .Lp_end
    mov w22, w0
    ldr w0, [x19, #8]
    ldr w1, [x19, #20]
    mov w2, w23
    bl .Larea
    cbz w0, .Lp_end
    mov w23, w0
    cmp w22, w23
    b.eq .Lp_end
    mov x0, x24
    mov w1, w22
    bl .Lvga
    cbz w0, .Lp_end
    mov w25, w0
    mov x0, x21
    mov w1, w23
    bl .Lvga
    cbz w0, .Lp_end
    mov w26, w0
    mov x8, #0xe660
    movk x8, #0x0476, lsl #16
    movk x8, #0xa, lsl #32
    ldr x27, [x8]
    cbz x27, .Lp_end
    tst x27, #63
    b.ne .Lp_end
    add x8, x27, #0x96, lsl #12
    ldp x9, x10, [x24, #0x48]
    ldp x11, x12, [x21, #0x48]
    cmp x8, x9
    b.ne .Lp_end
    add x8, x8, #0x4b, lsl #12
    cmp x8, x10
    b.ne .Lp_end
    add x8, x8, #0x4b, lsl #12
    cmp x8, x11
    b.ne .Lp_end
    add x8, x8, #0x4b, lsl #12
    cmp x8, x12
    b.ne .Lp_end
    // Only the first metadata record survives the preview worker. Parse
    // the second file with a separate stock lease, just like the first
    // preview (no raw grey-map descriptors), before reusing the output.
    // An absent or unsupported correction keeps the nominal field.
    mov w8, #0x100000
    stp w8, w8, [sp, #100]
    ldr x9, [sp, #16]
    ldr w8, [x9, #0x51c]
    cmp w8, #3
    b.ne .Lnominal
    ldr w8, [x9, #0x538]
    add w8, w8, #0x100, lsl #12
    sub w10, w8, #0xe0, lsl #12
    cmp w10, #0x40, lsl #12
    b.hs .Lnominal
    mov w0, #1
    mov w1, #1
    bl original_41047370
    cbz x0, .Lnominal
    ldr x9, [sp, #16]
    cmp x0, x9
    b.eq .Lnominal
    mov x28, x0
    bl original_410476B8
    sub sp, sp, #16
    ldr w8, [x19, #8]
    str x8, [sp]
    str x28, [sp, #8]
    ldr w0, [x19, #20]
    mov x1, sp
    bl original_406BD3D0
    add sp, sp, #16
    tbz w0, #0, .Lrelease
    ldr w8, [x28, #0x51c]
    cmp w8, #3
    b.ne .Lrelease
    ldr w8, [x28, #0x538]
    add w8, w8, #0x100, lsl #12
    sub w9, w8, #0xe0, lsl #12
    cmp w9, #0x40, lsl #12
    b.hs .Lrelease
    ldr x9, [sp, #16]
    ldr w9, [x9, #0x538]
    add w9, w9, #0x100, lsl #12
    stp w9, w8, [sp, #100]
.Lrelease:
    mov x0, x28
    bl original_4104778C
.Lnominal:
    // Compute the central field ratio from the two actual MakerNote gains.
    // Coordinate units are Q16 times pixels, effective field proportional
    // to W/(1+g). Round downward so the last sample stays inside each plane.
    ldp w8, w9, [sp, #100]
    lsl x8, x8, #20
    udiv x8, x8, x9
    str w8, [sp, #100]
    uxth w9, w23
    umull x9, w9, w8
    lsr x9, x9, #4
    lsr w12, w23, #16
    umull x12, w12, w8
    lsr x12, x12, #4
    uxth w8, w22
    udiv w10, w9, w8
    lsr w11, w22, #16
    udiv w13, w12, w11
    mov w14, #65536
    cmp w10, w13
    csel w10, w10, w13, lo
    cmp w10, w14
    csel w10, w10, w14, lo
    mul w28, w8, w10
    mul w29, w11, w10
    str w26, [sp, #96]
    mov w26, w25
    mov w19, wzr
1:  ldr x0, [x24, #0x48]
    mov w1, #0xb000
    movk w1, #4, lsl #16
    bl original_40D2B940
    ldr x0, [x24, #0x50]
    mov w1, #0xb000
    movk w1, #4, lsl #16
    bl original_40D2B940
    uxth w8, w22
    lsr w9, w22, #16
    mov w12, #0x100000
    ldr w13, [sp, #100]
    cmp w19, #0
    csel w12, w12, w13, eq
    umull x8, w8, w12
    umull x9, w9, w12
    lsl x10, x28, #20
    lsl x11, x29, #20
    udiv x10, x10, x8
    udiv x11, x11, x9
    mul w11, w11, w26
    udiv w11, w11, w25
    mov w20, wzr
2:  add x8, x24, x20, lsl #3
    ldr x0, [x8, #0x48]
    mov x1, x27
    mov w2, w20
    mov w3, w25
    mov w4, w26
    mov w5, w10
    mov w6, w11
    bl .Lsample
    cbnz w20, 3f
    mov w20, #1
    b 2b
3:  ldr x0, [x24, #0x48]
    mov w1, #0xb000
    movk w1, #4, lsl #16
    bl original_40D2B9C8
    ldr x0, [x24, #0x50]
    mov w1, #0xb000
    movk w1, #4, lsl #16
    bl original_40D2B9C8
    cbz w19, 4f
    b .Lp_end
4:  mov w19, #1
    mov x24, x21
    mov w22, w23
    ldr w26, [sp, #96]
    b 1b
.Lp_end:
    ldp x29, x30, [sp, #80]
    ldp x27, x28, [sp, #64]
    ldp x25, x26, [sp, #48]
    ldp x23, x24, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp], #128
    ret
.Lp_native:
    b original_407D1950

// w0 service key, w1 service type, w2 worker dimensions. Return packed
// dimensions and slot, or zero. Only grouped JPEGs with an actual NEF
// member may reach the common-field code. Never substitute the JPEG key
// for a RAW decode. No file object is held across another file lookup.
.Larea:
    stp x19, x30, [sp, #-32]!
    stp x20, x21, [sp, #16]
    mov w19, w2
    cbz w1, .Ljpeg
    and w8, w0, #15
    cmp w8, #2
    b.ne .Ldeny
    bl original_40B9D088
    cbnz w0, .Lslot
    // No Uncropped marker. Preserve the previous NEF size whitelist.
    mov w8, #5392
    movk w8, #3592, lsl #16
    cmp w19, w8
    mov w0, #1
    b.eq .Lslot
    mov w8, #7344
    movk w8, #5504, lsl #16
    cmp w19, w8
    mov w0, #2
    b.eq .Lslot
    mov w8, #8256
    movk w8, #5504, lsl #16
    cmp w19, w8
    b.ne .Ldeny
    mov w0, wzr
    b .Lslot
.Ljpeg:
    tst w0, #15
    b.ne .Ldeny
    bl original_407B9668
    cbz x0, .Ldeny
    mov x20, x0
    mov w21, #9
    ldrb w8, [x20, #0x4e]
    tbz w8, #0, .Ldrop
    ldrh w8, [x20, #0x4c]
    tbz w8, #0, .Ldrop
    tbz w8, #2, .Ldrop
    ldr w8, [x20, #0x50]
    ubfx w8, w8, #4, #4
    ldr w9, [x20, #0x5c]
    cmp w9, w19
    b.ne .Ldrop
    cmp w8, #1
    b.ne 1f
    mov w8, #8256
    movk w8, #5504, lsl #16
    cmp w9, w8
    csel w21, wzr, w21, eq
    b .Ldrop
1:  add x0, x20, #0x50
    bl original_40B9D000
    cmp w0, #0
    csel w21, w0, w21, ne
.Ldrop:
    mov x0, x20
    bl original_4085AA7C
    mov w0, w21
.Lslot:
    cmp w0, #2
    b.hi .Ldeny
    mov w19, w0
    mov w1, wzr
    bl original_4106195C
    ldr w0, [x0]
    mov w1, w19
    b 1f
.Ldeny:
    mov w0, wzr
1:  ldp x20, x21, [sp, #16]
    ldp x19, x30, [sp], #32
    ret

.Lvga:
    ldr w8, [x0, #8]
    cmp w8, #3
    b.ne 9f
    ldr w8, [x0, #0x68]
    ldr w9, [x0, #0x64]
    cmp w8, w9
    b.ne 9f
    uxth w9, w8
    cmp w9, #640
    b.ne 9f
    lsr w0, w8, #16
    mov w8, #7344
    movk w8, #5504, lsl #16
    cmp w1, w8
    b.ne 1f
    cmp w0, #480
    b.eq 2f
    b 9f
1:  mov w8, #8256
    movk w8, #5504, lsl #16
    mov w9, #5392
    movk w9, #3592, lsl #16
    cmp w1, w8
    ccmp w1, w9, #4, ne
    b.ne 9f
    cmp w0, #424
    b.ne 9f
2:  ret
9:  mov w0, wzr
    ret

// Scratch is the future mix output, only before the mix. Sample pairs for
// interleaved chroma. Keep w10/w11 live locally, no calls in the pixel loop.
.Lsample:
    mov w7, #640
    lsr w8, w7, w2
    lsl w9, w4, #16
    msub w9, w6, w3, w9
    add w9, w9, w6
    lsr w9, w9, #1
    mov w12, #65536
    sub w12, w12, w5
    mul w12, w12, w8
    add w12, w12, w5
    lsr w12, w12, #1
    mov w13, w3
    mov x14, x1
1:  lsr w15, w9, #16
    madd x15, x15, x7, x0
    mov w16, w12
    mov w17, w8
    cbnz w2, 3f
2:  lsr w4, w16, #16
    ldrb w4, [x15, x4]
    add w16, w16, w5
    strb w4, [x14], #1
    subs w17, w17, #1
    b.ne 2b
    b 4f
3:  lsr w4, w16, #16
    ldrh w4, [x15, x4, lsl #1]
    add w16, w16, w5
    strh w4, [x14], #2
    subs w17, w17, #1
    b.ne 3b
4:  add w9, w9, w6
    subs w13, w13, #1
    b.ne 1b
    // Byte-exact copy back. 640 bytes/row, original pointer and pitch.
    sub x14, x14, x1
5:  ldp q0, q1, [x1], #32
    stp q0, q1, [x0], #32
    subs x14, x14, #32
    b.ne 5b
    ret

// Fit the settings-page and zoom rectangles to the first (destination)
// preview. Both source members must match the supported RAW-group geometry.
// Use the normal display routine and a private 0x3cc-byte record, like mode 6.
.global pair_fit
pair_fit:
    cbz x21, .Lfit_stock
    ldr w8, [x21]
    cmp w8, #5
    b.ne .Lfit_stock
    cbz x1, .Lfit_stock
    ldp w8, w9, [x21, #0x38]
    cbz w8, .Lfit_stock
    cbz w9, .Lfit_stock
    cmp w8, w9
    b.eq .Lfit_stock
    ldr w10, [x1]
    cmp w9, w10
    b.ne .Lfit_stock
    ldr w10, [x21, #0x40]
    cmp w10, #1
    b.hi .Lfit_stock
    stp x29, x30, [sp, #-64]!
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    str x4, [sp, #48]
    mov w0, w8
    bl .Lfit_height
    cbz w0, .Lfit_skip
    str w0, [sp, #56]
    ldr w0, [x21, #0x3c]
    bl .Lfit_height
    cbz w0, .Lfit_skip
    ldr w9, [sp, #56]
    cmp w9, w0
    b.eq .Lfit_skip
    ldr x1, [sp, #24]
    // Accept VGA, preview or full dimensions only with the matching ratio.
    ldrh w10, [x1, #0x39a]
    ldrh w11, [x1, #0x39c]
    cmp w10, #320
    b.lo .Lfit_skip
    mov w12, #640
    mul w12, w11, w12
    msub w12, w10, w0, w12
    add w12, w12, w10, lsl #3
    cmp w12, w10, lsl #4
    b.hi .Lfit_skip
    sub sp, sp, #0x3d0
    mov x0, sp
    mov w2, #0x3cc
    bl original_4127A900
    ldr w9, [sp, #0x408]
    mov w8, #640
    strh w8, [sp, #0x39a]
    strh w9, [sp, #0x39c]
    ldr x0, [sp, #0x3e0]
    mov x1, sp
    ldr x2, [sp, #0x3f0]
    ldr x3, [sp, #0x3f8]
    ldr x4, [sp, #0x400]
    bl original_4079F6C4
    add sp, sp, #0x3d0
    ldp x29, x30, [sp], #64
    ret
.Lfit_skip:
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldr x4, [sp, #48]
    ldp x29, x30, [sp], #64
.Lfit_stock:
    b original_4079F6C4

// A standalone JPEG or an unmarked non-FX image has no verified full frame.
.Lfit_height:
    and w8, w0, #15
    tst w8, #0xfffffffd
    b.ne .Lfit_bad
    stp x19, x30, [sp, #-32]!
    stp x20, x21, [sp, #16]
    mov w19, w0
    mov w21, wzr
    bl original_407B9668
    cbz x0, .Lfit_out
    mov x20, x0
    ldrb w8, [x20, #0x4e]
    tbz w8, #0, .Lfit_drop
    ldrh w8, [x20, #0x4c]
    tbz w8, #2, .Lfit_drop
    tbnz w19, #1, 1f
    tbz w8, #0, .Lfit_drop
1:  ldrb w8, [x20, #0x50]
    lsr w8, w8, #4
    cmp w8, #1
    b.ne 2f
    ldr w8, [x20, #0x5c]
    mov w9, #8256
    movk w9, #5504, lsl #16
    cmp w9, w8
    b.ne .Lfit_drop
    mov w21, #424
    b .Lfit_drop
2:  add x0, x20, #0x50
    bl original_40B9D000
    sub w9, w0, #1
    cmp w9, #1
    b.hi .Lfit_drop
    mov w8, #424
    mov w9, #480
    csel w21, w9, w8, eq
.Lfit_drop:
    mov x0, x20
    bl original_4085AA7C
.Lfit_out:
    mov w0, w21
    ldp x20, x21, [sp, #16]
    ldp x19, x30, [sp], #32
    ret
.Lfit_bad:
    mov w0, wzr
    ret
