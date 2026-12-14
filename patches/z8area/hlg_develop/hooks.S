// HLG lossless Uncropped, full-size NEF processing and independent D-Lighting.
// The worker may receive a copy. Keep only in-flight state at the writable
// alias: +7 completion latch, +8 active request, +16 expected map plane.
// No original NEF data is written.
.text
.macro state reg
    mov \reg, #0xaf80
    movk \reg, #0x1019, lsl #16
    movk \reg, #0xa, lsl #32
.endm
.global hlg_save
hlg_save:
    // 407CA634: x0=x23=R, w1=0. R+790 points at this file's M.
    cbnz w1, .Lnative
    cbz x0, .Lnative
    cmp x0, x23
    b.ne .Lnative
    cbz x28, .Lnative
    ldr w9, [x28, #16]
    cmp w9, #1
    b.ne .Lnative
    ldr x8, [x23, #0x790]
    cbz x8, .Lnative
    ldr w9, [x8, #0x2570]
    cmp w9, #0x11
    b.ne .Lnative
    ldr w9, [x8, #0x2fc]
    cmp w9, #1
    b.ne .Lnative
    ldr w9, [x8, #0x2a4]
    cmp w9, #1
    b.ne .Lnative
    ldr w9, [x8, #0x26c]
    ldr w10, [x8, #0x29c]
    orr w9, w9, w10
    ldr w10, [x8, #0x278]
    orr w9, w9, w10
    cbnz w9, .Lnative
    ldr w9, [x8, #0x270]
    ldr w10, [x8, #0x274]
    mov w11, #8280
    movk w11, #5520, lsl #16
    cmp w9, w11
    ccmp w10, w11, #0, eq
    b.ne .Lnative
    ldr w9, [x8, #0x280]
    ldr w10, [x8, #0x284]
    mov w11, #12
    movk w11, #8, lsl #16
    mov w12, #8268
    movk w12, #5512, lsl #16
    cmp w9, w11
    ccmp w10, w12, #0, eq
    b.ne .Lnative
    mov x9, #0xcd18
    movk x9, #0x0476, lsl #16
    movk x9, #0xa, lsl #32
    ldr x10, [x8, #0x2558]
    cmp x10, x9
    b.ne .Lnative
    ldr x10, [x8, #0x2560]
    add x11, x9, #0x60
    cmp x10, x11
    b.ne .Lnative
    ldr w10, [x9, #12]
    ldr w11, [x9, #16]
    orr w10, w10, w11
    ldr w11, [x9, #0x6c]
    orr w10, w10, w11
    ldr w11, [x9, #0x70]
    orr w10, w10, w11
    cbnz w10, .Lnative
    ldr x10, [x23, #0x750]
    cbnz x10, .Lnative
    stp x19, x21, [sp, #-80]!
    stp x22, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    stp x27, x30, [sp, #48]
    mov x21, x8
    mov x22, x9
    ldr w0, [x28]
    bl original_40B9D088       // pinned Uncropped NEF helper
    cbz w0, .Lbypass
    state x19
    ldr x8, [x19, #8]
    cbnz x8, .Lbusy
    ldur x24, [x22, #-16]
    cbz x24, .Linvalid
    ldr x9, [x24, #8]
    cbz x9, .Linvalid
    ldr x25, [x9]
    cbz x25, .Linvalid
    tst x25, #511
    b.ne .Linvalid
    ldr x10, [x22]
    cmp x10, x25
    b.ne .Linvalid
    ldr w10, [x9, #8]
    ldr w11, [x22, #8]
    cmp w10, w11
    b.ne .Linvalid
    cmp w10, #0x18000
    b.lo .Linvalid
    mov x0, x25
    mov w1, #128
    mov w2, #0x18000
    bl original_4127AB40
    mov x0, x25
    mov w1, #0x18000
    bl original_40D2B9C8
    mov w8, #0x18000
    mov w9, #384
    movk w9, #256, lsl #16
    str w8, [x22, #12]
    str w9, [x22, #16]
    ldrh w26, [x21, #0x6a0]
    strh wzr, [x21, #0x6a0]
    mov x0, x23
    mov w1, wzr
    bl original_407D4788
    str wzr, [x22, #12]
    str wzr, [x22, #16]
    ldr x8, [x23, #0x750]
    cmp x8, x24
    b.ne .Lunbound
    mov w8, #7               // no matching driver completion yet
    strb w8, [x19, #7]
    str x25, [x19, #16]
    add x8, x19, #8
    stlr x23, [x8]
    // Original 407CA638..54, preserve original controls, force full mode.
    mov w8, #1
    str x23, [x20]
    mov w9, #0x2810
    mov x0, x20
    str w8, [x20, #8]
    strb wzr, [x21, x9]
    bl original_407C04C8
    and w27, w0, #255
    dmb ish
    str xzr, [x19, #8]
    str xzr, [x19, #16]
    strh w26, [x21, #0x6a0]
    ldrb w8, [x19, #7]
    cbnz w27, .Lreport
    cmp w8, #0
    cset w27, ne
    b .Lreport
.Lunbound:
    strh w26, [x21, #0x6a0]
.Linvalid:
    mov w27, #1
.Lreport:
    strb wzr, [x19, #7]
    b .Ldone
.Lbusy:
    mov w27, #1
.Ldone:
    mov w0, w27
    ldp x27, x30, [sp, #48]
    ldp x25, x26, [sp, #32]
    ldp x22, x24, [sp, #16]
    ldp x19, x21, [sp], #80
    // Use the original status, association and release code, with original LR.
    mov x30, #0xa658
    movk x30, #0x407c, lsl #16
    b original_407CA658
.Lbypass:
    mov x0, x23
    mov w1, wzr
    ldp x27, x30, [sp, #48]
    ldp x25, x26, [sp, #32]
    ldp x22, x24, [sp, #16]
    ldp x19, x21, [sp], #80
.Lnative:
    b original_407D4788

// 40EAA4EC: a single lane-0 MIPU submit. Preserve the service and the
// original 40EAA4F0 Trim hook. Unrelated operations just tail-call stock.
.global hlg_submit
hlg_submit:
    state x9
    add x8, x9, #8
    ldar x8, [x8]
    cbz x8, .Lother
    tbz x8, #0, .Lsingle_request
    ldr x10, [x19, #0x6560]
    add x10, x10, #1
    cmp x10, x8
    b.ne .Lother
    mov x8, x20              // The worker holds a private copy of the caller's job.
.Lsingle_request:
    cmp x8, x20
    b.ne .Lother
    ldr x10, [x19, #0x18]
    cmp x8, x10
    b.ne .Lother
    cbnz w0, .Lother
    cmp x1, x22
    b.ne .Lother
    ldr x10, [x22, #0x440]
    cmp x10, x8
    b.ne .Lother
    stp x23, x24, [sp, #-64]!
    stp x25, x26, [sp, #16]
    stp x27, x30, [sp, #32]
    mov x23, x9
    mov w24, #2
    ldr w8, [x22, #0x184]
    mov w10, #8256
    movk w10, #5504, lsl #16
    cmp w8, w10
    b.ne .Lsubmit
    ldr w8, [x22, #0x180]
    mov w10, #12384
    movk w10, #12384, lsl #16
    cmp w8, w10
    b.ne .Lsubmit
    mov w24, #3
    ldr x8, [x22, #0x2a0]
    ldr x9, [x23, #16]
    cmp x8, x9
    b.ne .Lsubmit
    mov w24, #6
    ldr x8, [x20, #0x688]
    cbz x8, .Lsubmit
    ldr x9, [x8, #8]
    cbz x9, .Lsubmit
    ldr x25, [x22, #0x1a0]
    ldr x26, [x22, #0x1c0]
    cbz x25, .Lsubmit
    cbz x26, .Lsubmit
    orr x10, x25, x26
    tst x10, #63
    b.ne .Lsubmit
    ldp x10, x11, [x8, #0x48]
    cmp x10, x25
    ccmp x11, x26, #0, eq
    b.ne .Lsubmit
    ldr x10, [x9]
    sub x11, x25, x10
    cmp x11, #511
    b.hi .Lsubmit
    sub x11, x26, x25
    mov w12, #0x1f0
    lsl x12, x12, #16
    cmp x11, x12
    b.lo .Lsubmit
    sub x11, x26, x10
    ldr w9, [x9, #8]
    add x11, x11, x12
    cmp x11, x9
    b.hi .Lsubmit
    mov x0, x25
    mov w1, wzr
    bl .Ltiles
    mov x0, x26
    mov w1, wzr
    bl .Ltiles
    mov w24, wzr
.Lsubmit:
    mov x1, x22
    mov w0, wzr
    bl original_40E825BC
    mov w27, w0
    cbnz w27, 1f
    mov w24, #4
    b .Lcomplete
1:  cbnz w24, .Lcomplete
    mov x0, x25
    mov w1, #1
    bl .Ltiles
    str w0, [sp, #48]
    mov x0, x26
    mov w1, #1
    bl .Ltiles
    ldr w8, [sp, #48]
    and w8, w8, w0
    cmp w8, #7
    b.eq .Lcomplete
    mov w24, #5
.Lcomplete:
    // Latch the first mismatch, even when a later transfer claims success.
    ldrb w8, [x23, #7]
    cbz w8, 2f
    cmp w8, #7
    b.ne 3f
2:  strb w24, [x23, #7]
3:  cbz w24, 4f
    ldr x8, [x23, #8]
    tbnz x8, #0, 4f          // The effect caller consumes our private status.
    mov x8, #0x6750
    strb wzr, [x19, x8]
4:  dmb ish
    mov w0, w27
    ldp x27, x30, [sp, #32]
    ldp x25, x26, [sp, #16]
    ldp x23, x24, [sp], #64
    ret
.Lother:
    b original_40E825BC

// Only a verified leased FX intermediate destination; never the NEF, input
// RAW slot, or a display surface. Offsets 4 KiB, 12 MiB, 30 MiB.
.Ltiles:
    stp x19, x20, [sp, #-48]!
    stp x21, x22, [sp, #16]
    stp x23, x30, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov w21, wzr
    mov w22, #1
    add x23, x19, #1, lsl #12
1:  mov x0, x23
    mov w1, #64
    tbnz w20, #0, 2f
    mov x8, #0x5555555555555555
    mvn x9, x8
    stp x8, x9, [x23]
    bl original_40D2B9C8
    b 3f
2:  bl original_40D2B940
    ldp x8, x9, [x23]
    mov x10, #0x5555555555555555
    mvn x11, x10
    cmp x8, x10
    ccmp x9, x11, #0, eq
    orr w8, w21, w22
    csel w21, w21, w8, eq
3:  lsl w22, w22, #1
    cmp w22, #8
    b.eq 4f
    mov w8, #0xc00000
    mov w9, #0x1e00000
    tbz w20, #1, 5f
    mov w9, #0x1800000       // final UV is only 11008 x 2752 bytes
5:
    cmp w22, #2
    csel x8, x8, x9, eq
    add x23, x19, x8
    b 1b
4:  mov w0, w21
    ldp x23, x30, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp], #48
    ret

// J3. At 407C8FEC the single-effect output has been configured by
// 407D5740. Bind the real map lease and rejoin the normal cleanup path.
// State +8: original NEF-processing request, or (external descriptor | 1)
// for a copied HLG effect job. No asynchronous job pointer is dereferenced
// after the caller resumes. Only the submitting thread writes CMD.status.
.global hlg_effect
hlg_effect:
    cbnz w1, .Ltrim
    cbz x0, .Ltrim
    cmp x0, x22
    b.ne .Ltrim
    cbz x21, .Ltrim
    cbz x23, .Ltrim
    ldp w8, w9, [x21, #8]
    cmp w8, #2
    ccmp w9, #1, #0, eq
    b.ne .Ltrim
    ldr w9, [x21, #16]
    cmp w9, #1
    b.ne .Ltrim
    ldr x9, [x22, #0x790]
    cmp x9, x23
    b.ne .Ltrim
    ldr w8, [x23, #0x2fc]
    ldr w9, [x23, #0x2a4]
    cmp w8, #1
    ccmp w9, #1, #0, eq
    b.ne .Ltrim
    ldr w9, [x23, #0x26c]
    ldr w10, [x23, #0x29c]
    orr w9, w9, w10
    ldr w10, [x23, #0x278]
    orr w9, w9, w10
    cbnz w9, .Ltrim
    ldr w8, [x23, #0x270]
    ldr w9, [x23, #0x274]
    mov w10, #8280
    movk w10, #5520, lsl #16
    cmp w8, w10
    ccmp w9, w10, #0, eq
    b.ne .Ltrim
    ldr x8, [x23, #0x280]
    mov x9, #12
    movk x9, #8, lsl #16
    movk x9, #8268, lsl #32
    movk x9, #5512, lsl #48
    cmp x8, x9
    b.ne .Ltrim
    mov x8, #0xcd18
    movk x8, #0x0476, lsl #16
    movk x8, #0xa, lsl #32
    ldr x9, [x23, #0x2558]
    cmp x9, x8
    b.ne .Ltrim
    ldr x9, [x23, #0x2560]
    add x10, x8, #0x60
    cmp x9, x10
    b.ne .Ltrim
    ldp w9, w10, [x8, #12]
    orr w9, w9, w10
    ldp w10, w11, [x8, #0x6c]
    orr w9, w9, w10
    orr w9, w9, w11
    cbnz w9, .Ltrim
    ldr x9, [x22, #0x750]
    cbnz x9, .Ltrim
    stp x19, x25, [sp, #-80]!
    stp x26, x27, [sp, #16]
    stp x28, x30, [sp, #32]
    mov x25, x8
    ldr w0, [x21]
    bl original_40B9D088
    cbz w0, .Le_bypass
    state x19
    ldr x8, [x19, #8]
    cbnz x8, .Le_busy
    ldur x26, [x25, #-16]
    cbz x26, .Le_invalid
    ldr x9, [x26, #8]
    cbz x9, .Le_invalid
    ldr x27, [x9]
    cbz x27, .Le_invalid
    tst x27, #511
    b.ne .Le_invalid
    ldr x10, [x25]
    cmp x10, x27
    b.ne .Le_invalid
    ldr w10, [x9, #8]
    ldr w11, [x25, #8]
    cmp w10, w11
    b.ne .Le_invalid
    cmp w10, #0x18000
    b.lo .Le_invalid
    mov w9, #0x2810
    ldrb w8, [x23, x9]
    cmp w8, #1
    b.hi .Le_invalid
    cbz x24, .Le_invalid
    add x8, x21, #24
    cmp x8, x20
    b.ne .Le_invalid
    ldr x8, [sp, #0x448]
    cbz x8, .Le_invalid
    ldr w9, [x8, #0x30]
    cmp w9, #5
    b.ne .Le_invalid
    ldur w9, [x8, #0x3a]
    mov w10, #8280
    movk w10, #5520, lsl #16
    cmp w9, w10
    b.ne .Le_invalid
    bl .Le_check
    cbz w0, .Le_invalid
    stp x10, x11, [sp, #48]
    ldrh w28, [x23, #0x6a0]
    mov x0, x27
    mov w1, #128
    mov w2, #0x18000
    bl original_4127AB40
    mov x0, x27
    mov w1, #0x18000
    bl original_40D2B9C8
    mov w8, #0x18000
    mov w9, #384
    movk w9, #256, lsl #16
    stp w8, w9, [x25, #12]
    strh wzr, [x23, #0x6a0]
    mov w9, #0x2810
    strb wzr, [x23, x9]
    mov x0, x22
    mov w1, wzr
    bl original_407D4788
    stp wzr, wzr, [x25, #12]
    ldr x8, [x22, #0x750]
    cmp x8, x26
    b.ne .Le_bound_error
    ldr x0, [sp, #48]
    mov w1, #2
    bl .Ltiles
    ldr x0, [sp, #56]
    mov w1, #2
    bl .Ltiles
    mov w8, #7
    strb w8, [x19, #7]
    str x27, [x19, #16]
    add x8, x19, #8
    add x9, x24, #0x31
    stlr x9, [x8]
    ldr x2, [sp, #0x448]
    add x3, x24, #0x30
    mov x0, x20
    mov x1, x22
    bl original_407D48F8
    dmb ish
    strh w28, [x23, #0x6a0]
    str xzr, [x19, #8]
    str xzr, [x19, #16]
    ldrb w9, [x20]
    cbnz w9, .Le_report
    ldrb w9, [x19, #7]
    cbnz w9, .Le_failed
    bl .Le_check
    cbz w0, .Le_layout
    ldp x8, x9, [sp, #48]
    cmp x8, x10
    ccmp x9, x11, #0, eq
    b.ne .Le_layout
    mov x0, x10
    mov w1, #3
    bl .Ltiles
    str w0, [sp, #64]
    ldr x0, [sp, #56]
    mov w1, #3
    bl .Ltiles
    ldr w8, [sp, #64]
    and w8, w8, w0
    cmp w8, #7
    b.eq .Le_report
    b .Le_failed
.Le_layout:
    b .Le_failed
.Le_bound_error:
    strh w28, [x23, #0x6a0]
    b .Le_failed
.Le_invalid:
    mov x0, x22
    mov w1, wzr
    bl original_407D4788
    b .Le_failed
.Le_failed:
    mov w8, #1
    strb w8, [x20]
.Le_report:
    strb wzr, [x19, #7]
.Le_return:
    ldp x28, x30, [sp, #32]
    ldp x26, x27, [sp, #16]
    ldp x19, x25, [sp], #80
    mov x30, #0x9004
    movk x30, #0x407c, lsl #16
    b original_407C9004
.Le_busy:
    mov x0, x22
    mov w1, wzr
    bl original_407D4788
    mov w8, #1
    strb w8, [x20]
    b .Le_return
.Le_bypass:
    mov x0, x22
    mov w1, wzr
    ldp x28, x30, [sp, #32]
    ldp x26, x27, [sp, #16]
    ldp x19, x25, [sp], #80
.Ltrim:
    b original_40B9EA00

// Reject incompatible output before writing sentinels. Both planes must
// belong to the same leased 10-bit FX slot and fit its advertised capacity.
.Le_check:
    mov w0, wzr
    ldr x8, [x24, #8]
    cbz x8, 1f
    ldr x9, [x24, #0x30]
    mov x10, #2
    movk x10, #1, lsl #32
    cmp x9, x10
    b.ne 1f
    ldr w9, [x24, #0x38]
    mov w10, #11008
    movk w10, #11008, lsl #16
    cmp w9, w10
    b.ne 1f
    ldp w8, w9, [x24, #0x3c]
    mov w10, #8256
    movk w10, #5504, lsl #16
    cmp w8, w10
    ccmp w9, w10, #0, eq
    b.ne 1f
    ldr x8, [x24, #8]
    ldp x10, x11, [x24, #0x48]
    cbz x10, 1f
    cbz x11, 1f
    orr x9, x10, x11
    tst x9, #63
    b.ne 1f
    ldr x12, [x8]
    cbz x12, 1f
    sub x9, x10, x12
    cmp x9, #511
    b.hi 1f
    sub x9, x11, x10
    mov w13, #0x39c8
    lsl x13, x13, #12
    cmp x9, x13
    b.lo 1f
    sub x9, x11, x12
    add x9, x9, x13, lsr #1
    ldr w12, [x8, #8]
    cmp x9, x12
    b.hi 1f
    mov w0, #1
1:  ret

// Native HLG queue reports transfer timeouts here and continues cleanup.
// Preserve the original log arguments. Ignore all other tasks.
.global hlg_transfer_fail
hlg_transfer_fail:
    state x9
    add x8, x9, #8
    ldar x8, [x8]
    tbz x8, #0, 1f
    ldr x10, [x27, #0x6560]
    add x10, x10, #1
    cmp x10, x8
    b.ne 1f
    mov w8, #9
    strb w8, [x9, #7]
    dmb ish
1:  b original_40EB5AEC
