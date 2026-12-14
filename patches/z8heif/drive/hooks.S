// Photo/drive properties read by the factory GUI and the RAW pre-capture patch.
// A single scratch register retains the calling contracts of the F9 name hooks.
.macro branch_if_hsfc reg, word, dest
    movz    \reg, #0x4254
    movk    \reg, #0x03d7, lsl #16
    movk    \reg, #0xa, lsl #32
    ldr     \word, [\reg]
    cmp     \word, #1
    b.ne    99f
    movz    \reg, #0xc7a4
    movk    \reg, #0x03d7, lsl #16
    movk    \reg, #0xa, lsl #32
    ldr     \word, [\reg]
    sub     \word, \word, #3
    cmp     \word, #3
    b.ls    \dest
99:
.endm

.text
.global drive_choice
drive_choice:
    branch_if_hsfc x0, w0, jpeg
    movz    x0, #0x82ba
    movk    x0, #0x3d4, lsl #16
    movk    x0, #0xa, lsl #32
    ldrb    w0, [x0]
    cmp     w0, #1
    cset    w0, eq
    ret
jpeg:
    mov     w0, wzr
    ret

.global drive_tone
drive_tone:
    str     x30, [sp, #-16]!
    bl      drive_choice
    mov     w9, w0
    ldr     x30, [sp], #16
    b       original_40B70680

.global drive_enter
drive_enter:
    str     x30, [sp, #-16]!
    branch_if_hsfc x2, w2, grey
    mov     w2, wzr
    b       set_grey
grey:
    mov     w2, #1
set_grey:
    mov     x0, x19
    mov     w1, #0x2de1
    bl      original_403B1A5C
    ldr     x30, [sp], #16
    b       drive_choice

.global drive_ok
drive_ok:
    branch_if_hsfc x9, w9, keep_preference
    ldr     x9, [x0]
    b       original_40B703E8
keep_preference:
    ret

.global drive_snap
drive_snap:
    // Use the captured kind as well as the drive at submission. An in-flight
    // frame keeps its format for later encoding and metadata processing.
    ldr     w9, [x19]
    cmp     w9, #3
    b.eq    keep_native
    branch_if_hsfc x9, w9, keep_native
    ldr     w9, [x19, #0x294]
    b       original_40B700DC
keep_native:
    b       original_40B700FC

// For a captured SDR HEIF, ISO metadata uses the SDR range even though the
// encoder consumes M+0x2fc == 1. srgb_shutter binds 0x5348 to this exposure.
// Keep the factory value for card-derived jobs, HSFC and unmarked snapshots.
.macro photo_iso_tone result
    cmp     \result, #1
    b.ne    9f
    ldr     \result, [x8, #0x2570]
    cbnz    \result, 8f
    ldr     \result, [x8]
    cmp     \result, #3
    b.eq    8f
    str     x12, [sp, #-16]!
    ldrh    w12, [x8, #0x516]
    mov     \result, #0x5348
    cmp     w12, \result
    cset    \result, ne
    ldr     x12, [sp], #16
    b       9f
8:  mov     \result, #1
9:
.endm

// Nikon ISOInfo and the minimum/maximum ISO record both take the selected
// factory class in w20. Replay the displaced comparison for the next cset.
.global iso_range_tone
iso_range_tone:
    photo_iso_tone w20
    cmp     w10, #0x1d
    ret

// NEFInfo block 0x11 selects its ISO-dependent calibration using a boolean.
// Its following leaf consumes w0, x1 (shot ISO) and x2 (block destination).
.global nef_iso_calibration
nef_iso_calibration:
    cset    w0, eq
    photo_iso_tone w0
    ret
