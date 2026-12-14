// NEF processing to SDR HEIF (0712 round-1 fixes).  Own unit at 0x40B72000..0x40B74000, zero in every feature combination
// of 5a6c688; z8heif/format keeps its layout because z8heif/drive_policy.py patches it at fixed offsets.
//
// NEF processing (operation 11h: M+0x2570 written at 0x407C8BA8) of a NEF whose 0059 tone is not HLG (M+0x2808 == 0:
// the cold read 0x406DEDB8 maps tone 1, 2 and unknown values to 0 through 0x42AA4F90, tone 3 and 4 to 1) with HEIF
// output (M+0x2fc == 1) is an SDR job: developed and labelled as the JPEG output of the same NEF.  An HLG NEF keeps the
// stock HLG HEIF.
    .text

// Must stay the first word of the unit: z8heif/format f2_label calls it (bl 0x40B72000) with x0 = M and M+0x2fc == 1,
// after saving x9..x17 and x30.  w0 = f2_sdr_plain (z8heif/format's first word, checked by the patcher) for a capture
// (M+0x2570 == 0), else rt_sdr_job; f2_label then takes 0 instead of M+0x2fc when w0 != 0, so for an SDR job the 001E
// and Exif ColorSpace writers take M+0x4d4 (1/1 sRGB, 2/0xffff Adobe RGB) as for a JPEG.  Uses x9, x11..x17.
    .global rt_label_pred
rt_label_pred:
    ldr     w9, [x0, #0x2570]
    cbnz    w9, rt_sdr_job
    b       original_40B70000

// x0 = M -> w0 = 1 for an SDR job, else 0.  Uses x9 only; NZCV is not kept.
rt_sdr_job:
    ldr     w9, [x0, #0x2fc]
    cmp     w9, #1
    b.ne    9f
    ldr     w9, [x0, #0x2570]
    cmp     w9, #0x11
    b.ne    9f
    ldr     w9, [x0, #0x2808]
    cbnz    w9, 9f
    mov     w0, #1
    ret
9:  mov     w0, wzr
    ret

// Replaces ldr w8,[x1,#0x2fc] at 0x41053674 in the develop-source builder 0x41053348 (x1 = the job's M; the stock
// code turns w8 == 1 into source input +0xFC = 2, which 0x4111431C moves to S+0xBC and 0x4111381C to the curve family
// G+0x31, and which also selects the front-end tables at 0x41129170).  w8 = 0 for an SDR job, so the develop input is
// that of the JPEG output; the encoder and the writers still read M+0x2fc = 1.  x9 (live, stored at 0x4105367C) and
// x1 are kept; x10 is free (next written after the call at 0x410536AC); NZCV is dead (0x41053694 sets it).
    .global rt_devfmt
rt_devfmt:
    ldr     w8, [x1, #0x2fc]
    cmp     w8, #1
    b.ne    1f
    ldr     w10, [x1, #0x2570]
    cmp     w10, #0x11
    b.ne    1f
    ldr     w10, [x1, #0x2808]
    cbnz    w10, 1f
    mov     w8, wzr
1:  ret

// ---------------------------------------------------------------------------------------------------------------------
// Encoder and container colour of the retouch job.  The 07.12 hooks f7_rec, f2_tmpl, f2_nclx, f5_colr, f8_thmb, f7_ipma
// and srgb_register decide SDR / HLG and sRGB / Adobe RGB from the current shooting settings, which a NEF-processing job
// does not have.  Their sites now come here first: the job's M is recovered from the calling stacks (each step checked
// against the stock return addresses; research/still_format_20261106/retouch_heif_bind_20261206 in Z8FirmwareAnalysis),
// or, for the encoder template in the HEVCSTL service task, from the message the job sends.  No M found, or M not a
// recognised HEIF job (rt_state 0): the 07.12 hook runs as before (captures).  HLG NEF (state 1): the stock path.
// SDR (2 sRGB, 3 Adobe RGB): what the 07.12 hooks do for an SDR HEIF capture with that colour space.
// Fixed addresses of the 07.12 units (z8heif/format, z8heif/srgb; checked by the patcher):
//   f2_nclx 40B70154, f2_tmpl 40B70120, f7_rec 40B70220, f5_colr 40B70758, f7_ipma 40B707D4, f7_ipma_sort 40B707F0,
//   f8_thmb 40B709AC, f5_adobe_template 40B70B30, f2_template 40B70BA8, srgb_register 40B71980.

.macro mov64 r, v
    movz    \r, #((\v) & 0xffff)
    movk    \r, #(((\v) >> 16) & 0xffff), lsl #16
    movk    \r, #(((\v) >> 32) & 0xffff), lsl #32
.endm

// \out = rt_state of the M in \m (0 when \m is 0).  Uses w9.
.macro state m, out
    mov     \out, wzr
    cbz     \m, 89f
    ldr     w9, [\m, #0x2fc]
    cmp     w9, #1
    b.ne    89f
    ldr     w9, [\m, #0x2570]
    cmp     w9, #0x11
    b.eq    87f
    // 407C00EC publishes operation 1 for standalone D-Lighting.
    // Use stock HLG only for an HLG source. Leave SDR and other operations alone.
    cmp     w9, #1
    b.ne    89f
    ldr     w9, [\m, #0x2808]
    cmp     w9, #1
    cset    \out, eq
    b       89f
87: mov     \out, #1
    ldr     w9, [\m, #0x2808]
    cbnz    w9, 89f
    ldr     w9, [\m, #0x4d4]
    cmp     w9, #1
    mov     \out, #2
    cinc    \out, \out, eq
89:
.endm

// x11 = M of the HEIF header build 40CCF2CC (sp = its frame: [sp+1D8] = 406C4538, the return into 406C4534;
// [sp+1C8] = H, the head record with H+220 == x20 and [H+8] = M), else 0.  Uses x9, x10.
.macro hdr_m
    mov     x11, xzr
    ldr     x9, [sp, #0x1d8]
    mov64   x10, 0x406C4538
    cmp     x9, x10
    b.ne    88f
    ldr     x9, [sp, #0x1c8]
    add     x10, x9, #0x220
    cmp     x10, x20
    b.ne    88f
    ldr     x11, [x9, #8]
88:
.endm

// 40CCF368 (bl 40C977A0 -> 40C99508 nclx from the descriptor's w0, w1; x2 out).  SDR: w0 = 1 (1/13/6 full, as f2_nclx).
    .global rt_nclx
rt_nclx:
    hdr_m
    state   x11, w12
    cbz     w12, 9f
    cmp     w12, #2
    b.lo    1f
    mov     w0, #1
1:  b       original_40C99508
9:  b       original_40B70154

// 40CCF440 (bl 40CD343C colr; x2 = descriptor).  SDR Adobe RGB: the factory Nikon ICC (as f5_colr).
    .global rt_colr
rt_colr:
    hdr_m
    state   x11, w12
    cbz     w12, 9f
    cmp     w12, #3
    b.ne    1f
    mov     w9, #2
    str     w9, [x2]
    mov     x9, #492
    str     x9, [x2, #8]
    mov64   x9, 0x440CA638
    str     x9, [x2, #0x10]
1:  b       original_40CD343C
9:  b       original_40B70758

// 40CCFBB8 (bl 40CD44C4 iref thmb of item w2 = 8194; x19 = builder context).  SDR Adobe RGB: no thmb, item hidden with
// 40CD2188(x19+8D8, id, 1), its status returned (as f8_thmb).
    .global rt_thmb
rt_thmb:
    hdr_m
    state   x11, w12
    cbz     w12, 9f
    cmp     w12, #3
    b.ne    1f
    add     x0, x19, #0x8d8
    mov     w1, w2
    mov     w2, #1
    b       original_40CD2188
1:  b       original_40CD44C4
9:  b       original_40B709AC

// 40CD3E84 (bl 40CD3A60 ipma).  The serialiser 406C4558 -> 40CCDB94 -> 40CD00A8 -> 40CCE328 -> 40CD0E8C -> 40CD3E44:
// [sp+18/38/78/B8/E8] = 40CD0F1C, 40CCE440, 40CD0100, 40CCDBF8, 406C455C; H = [sp+E0].  SDR: f7_ipma's sort (tiles,
// grid, rest) entered after its f2_sdr_plain test with its own frame; HLG: the factory writer.
    .global rt_ipma
rt_ipma:
    mov     x11, xzr
    adr     x12, ipma_lr
    mov     x10, sp
    mov     w9, #5
1:  ldr     x13, [x12], #8
    lsr     x15, x13, #32
    ldr     x14, [x10, x15]
    and     x13, x13, #0xffffffff
    cmp     x13, x14
    b.ne    2f
    subs    w9, w9, #1
    b.ne    1b
    ldr     x11, [sp, #0xe0]
    cbz     x11, 2f
    ldr     x11, [x11, #8]
2:  state   x11, w12
    cbz     w12, 9f
    cmp     w12, #2
    b.lo    3f
    stp     x0, x1, [sp, #-0x40]!
    str     x30, [sp, #0x10]
    b       original_40B707F0
3:  b       original_40CD3A60
9:  b       original_40B707D4
    .balign 8
ipma_lr:                                        // (stack offset << 32) | return address
    .quad   (0x18 << 32) | 0x40CD0F1C, (0x38 << 32) | 0x40CCE440, (0x78 << 32) | 0x40CD0100
    .quad   (0xb8 << 32) | 0x40CCDBF8, (0xe8 << 32) | 0x406C455C

// 40CB9D8C, the leaf's first instruction (mov x8,#5B14; w0 = conversion mode, x1 = record destination; x30 = return into
// one of five callers in 40E85E0C).  For modes 3 / 4: the caller frame from x30 (frame length L, saved return [S+L-8]),
// then [S+L+28] = 40E8611C with [S+L+68] = 40EAB2CC (main image, R = saved x19 at S+L+60) or 40E85D80 with
// [S+L+C8] = 40EAB914 (thumbnail, R = saved x21 at S+L+B0).  SDR: mode 0 (record 0, as f7_rec); HLG: the mode as is.
    .global rt_rec
rt_rec:
    cmp     w0, #3
    b.eq    1f
    cmp     w0, #4
    b.ne    9f
1:  adr     x9, rec_tab
    mov     w10, #5
2:  ldr     x11, [x9]
    cmp     x11, x30
    b.eq    3f
    add     x9, x9, #24
    subs    w10, w10, #1
    b.ne    2b
    b       9f
3:  ldr     x10, [x9, #8]
    add     x10, sp, x10
    ldur    x11, [x10, #-8]
    ldr     x12, [x9, #16]
    cmp     x11, x12
    b.ne    9f
    ldr     x11, [x10, #0x28]
    mov64   x12, 0x40E8611C
    cmp     x11, x12
    b.ne    4f
    ldr     x11, [x10, #0x68]
    mov64   x12, 0x40EAB2CC
    cmp     x11, x12
    b.ne    .Lexternal_rec
    ldr     x11, [x10, #0x60]
    b       5f
4:  mov64   x12, 0x40E85D80
    cmp     x11, x12
    b.ne    9f
    ldr     x11, [x10, #0xc8]
    mov64   x12, 0x40EAB914
    cmp     x11, x12
    b.ne    9f
    ldr     x11, [x10, #0xb0]
5:  cbz     x11, 9f
    ldr     x11, [x11, #0x790]
    state   x11, w12
    cbz     w12, 9f
    cmp     w12, #2
    b.lo    6f
    mov     w0, wzr
6:
.Lstock_rec:
    movz    x8, #0x5b14
    b       original_40CB9D90
9:  b       original_40B70220
    .balign 8
rec_tab:                                        // return address, frame length, the frame's saved return
    .quad   0x40E86518, 0x20, 0x40E85F5C
    .quad   0x40E86704, 0x30, 0x40E85FAC
    .quad   0x40E8679C, 0x30, 0x40E85FC4
    .quad   0x40E8684C, 0x40, 0x40E85FDC
    .quad   0x40E868F4, 0x30, 0x40E85FF4

// 40E81E08 in the HEVCSTL sender 40E81DCC (replays add x8,x21,#50; x21 = G = A03B67150, E = G+18).  Its frame holds the
// producer's x19 = R at [sp+20] and return at [sp+28] (40EAF0B4, 40EB061C, 40EB0AAC or 40EB0F30).  E+24, the unused
// word between the command (E+20, u32) and Q (E+28), gets rt_state of [R+790] for every send (0 for other producers).
    .global rt_send
rt_send:
    stp     x9, x10, [sp, #-32]!
    stp     x11, x12, [sp, #16]
    mov     w12, wzr
    ldr     x9, [sp, #0x48]
    mov64   x10, 0x40EAF0B4
    cmp     x9, x10
    b.eq    1f
    mov64   x10, 0x40EB061C
    cmp     x9, x10
    b.eq    1f
    mov64   x10, 0x40EB0AAC
    cmp     x9, x10
    b.eq    1f
    mov64   x10, 0x40EB0F30
    cmp     x9, x10
    b.ne    2f
1:  ldr     x11, [sp, #0x40]
    cbz     x11, 2f
    ldr     x11, [x11, #0x790]
    state   x11, w12
2:  str     w12, [x21, #0x3c]
    ldp     x11, x12, [sp, #16]
    ldp     x9, x10, [sp], #32
    add     x8, x21, #0x50
    ret

// 40C96DA0 in the HEVCSTL receiver 40C96D80 (replays ldr x0,[x19,#28]; x19 = E, w20 = 422B0001; its 20h frame has
// +8..+F unused).  [sp+8] = E+24 for this sender's message, else 0; the template site reads it at [sp+1E8].
    .global rt_recv
rt_recv:
    mov     w9, wzr
    mov64   x10, 0xA03B67168
    cmp     x19, x10
    b.ne    1f
    mov     w10, #1
    movk    w10, #0x422b, lsl #16
    cmp     w20, w10
    b.ne    1f
    ldr     w9, [x19, #0x24]
1:  str     w9, [sp, #8]
    ldr     x0, [x19, #0x28]
    ret

// 40C98DD4 (mov x1,#DD90..; x19 = template destination, x20 = Q; then 40C98E10 copies 78h bytes from x1).  From the
// receiver only ([sp+18] = 40C977FC, [sp+158] = 40C97144 or 40C97248, [sp+1D8] = 40C96DA8): the sent state at [sp+1E8].
// SDR sRGB: f2_template (VUI 1/13/6), SDR Adobe RGB: f5_adobe_template (2/2/6), HLG: the stock template 41F1DD90.
    .global rt_tmpl
rt_tmpl:
    ldr     x9, [sp, #0x18]
    mov64   x10, 0x40C977FC
    cmp     x9, x10
    b.ne    9f
    ldr     x9, [sp, #0x158]
    mov64   x10, 0x40C97144
    cmp     x9, x10
    b.eq    1f
    mov64   x10, 0x40C97248
    cmp     x9, x10
    b.ne    9f
1:  ldr     x9, [sp, #0x1d8]
    mov64   x10, 0x40C96DA8
    cmp     x9, x10
    b.ne    9f
    ldr     w9, [sp, #0x1e8]
    cbz     w9, 9f
    cmp     w9, #3
    b.hi    9f
    mov64   x1, 0x41F1DD90
    cmp     w9, #2
    b.lo    2f
    mov64   x1, 0x40B70BA8
    b.eq    2f
    mov64   x1, 0x40B70B30
2:  b       original_40C98E10
9:  b       original_40B70120

// 406C2304 (bl 406BC450 file colour, w1; w8 = colour from M+4D4: 1 sRGB, 2 Adobe RGB, else 0; x20 = M).  The F9 hooks
// register a NEF-processing HEIF as 3 (HLG); an SDR job gets w8.  Others: srgb_register.  w9, w10 are free (a call site;
// 406BC450 sets both).
    .global rt_register
rt_register:
    cmp     w1, #3
    b.ne    9f
    state   x20, w10
    cmp     w10, #2
    b.lo    9f
    cbz     w8, 9f
    mov     w1, w8
    b       original_406BC450
9:  b       original_40B71980

// 40EA597C (str w9,[x10,#4D4] in the job setup 40EA5844; x10 = the job's M, w9 = J+671C): an HLG NEF to HEIF keeps
// colour space 0, the value the stock settings page always sends for it, whatever the page now offers an SDR NEF.
// x8 is written at 40EA5980 before any read; NZCV untouched.
    .global rt_hlgcs
rt_hlgcs:
    ldr     w8, [x10, #0x2fc]
    sub     w8, w8, #1
    cbnz    w8, 1f
    ldr     w8, [x10, #0x2570]
    sub     w8, w8, #0x11
    cbnz    w8, 1f
    ldr     w8, [x10, #0x2808]
    cbz     w8, 1f
    mov     w9, wzr
1:  str     w9, [x10, #0x4d4]
    ret

// ---------------------------------------------------------------------------------------------------------------------
// Settings page.  The retouch page shows Active D-Lighting and colour space grey for HEIF output and fixes them to Off and
// BT.2100: every test reads the output byte A032FC9E1 (0 JPEG, 1 HEIF).  For an SDR NEF those tests read 0, so the two
// rows work as for JPEG output (the JPEG keys 1E51, 1E56/1E57; the job's M+4D4 / ADL follow).  The output itself stays
// HEIF (4055BFD4 and every other reader keep the real byte).  The source is the file of the last successful 3F/0 query
// into the page reply A03300380 (rt_snap: file id, raw 0059 tone byte), used only when its id is the page's file
// (A033002F8) or, per picture in multiple NEF processing, the command's file ([x19+10] at 4055C9D0).  SDR = the cold-read
// rule of M+2808: tone 3 and 4 are HLG, every other byte (1, 2, missing) SDR.
// Snapshot: private RAM A10173F00, the RAM alias of 40B73F00 (zero in the package, inside this unit's reservation).

.macro priv r
    mov64   \r, 0xA10173F00
.endm

// 407ABB98 (str w0,[x26,#114], the last field of a successful 3F/0 reply; x21 = B the file's metadata, x19 = the
// service message, request [[x19+28]+10] with the caller's file id first).  Keeps every register.
    .global rt_snap
rt_snap:
    str     w0, [x26, #0x114]
    stp     x9, x10, [sp, #-16]!
    mov64   x9, 0xA03300380
    sub     x9, x26, x9
    cbnz    x9, 9f
    ldr     x9, [x19, #0x28]
    cbz     x9, 9f
    ldr     x9, [x9, #0x10]
    cbz     x9, 9f
    priv    x10
    strb    wzr, [x10, #5]
    ldr     w9, [x9]
    str     w9, [x10]
    add     x9, x21, #1, lsl #12
    ldrb    w9, [x9, #0xa6a]                 // B+1A6A, the raw 0059 tone byte
    strb    w9, [x10, #4]
    mov     w9, #1
    strb    w9, [x10, #5]
9:  ldp     x9, x10, [sp], #16
    ret

// ldrb w8,[\base] at a settings site; w8 = 0 instead of 1 for an SDR source.  Keeps every other register and NZCV.
// x30 is free at every site (each function saved it and has called before).
.macro ui_gate name, base, batch
    .global \name
\name:
    ldrb    w8, [\base]
    cbz     w8, 9f
    stp     x9, x10, [sp, #-32]!
    stp     x11, x12, [sp, #16]
    mrs     x12, nzcv
    cmp     w8, #1
    b.ne    8f
.if \batch
    ldr     w9, [x19, #0x10]
.else
    mov64   x9, 0xA033002F8
    ldr     w9, [x9]
.endif
    priv    x10
    ldrb    w11, [x10, #5]
    cbz     w11, 8f
    ldr     w11, [x10]
    cmp     w11, w9
    b.ne    8f
    ldrb    w11, [x10, #4]
    sub     w11, w11, #3
    cmp     w11, #1
    b.ls    8f
    mov     w8, wzr
8:  msr     nzcv, x12
    ldp     x11, x12, [sp, #16]
    ldp     x9, x10, [sp], #32
    ret
9:  ret
.endm

    ui_gate rt_ui_x8, x8, 0                     // 405543A0 row enable, 4055A810 ADL choice keys, 4055EDA4 ADL value
    ui_gate rt_ui_x27, x27, 0                   // 40553AE0 colour value, 40553C7C / 40553C94 ADL value keys and Off
    ui_gate rt_ui_x20, x20, 0                   // 405567B8 / 405567D0 ADL sub-page cursor keys
    ui_gate rt_ui_batch, x23, 1                 // 4055C9D0 multiple NEF processing: per-picture ADL key

// ---------------------------------------------------------------------------------------------------------------------
// Picture Control on the settings page (07.22).  The stock page decides the Picture Control row by the output byte as
// well: HEIF loads only the HLG slots 28Ah/28Bh/28Ch (40551BAC), reads DS 0x1001E5D limited to 1/4/7 (405534A8,
// 40555E18), offers original/SD/MC/FL under the "(HLG)" title (40555D90, 40556078) and writes 1E5D (4056346C,
// 4055B7CC/818); an edit is saved to the HLG slot (4055B640).  An SDR job develops with the SDR curve family (rt_devfmt),
// so with the HLG Picture Control it lost the STANDARD contrast curve.  The same snapshot test as the rows above makes
// these reads JPEG for an SDR NEF: SDR slots 190h.., DS 0x1001E28 / 1E29, the full list.  An HLG NEF keeps the stock
// page.  The stock rules that drop "original" for a HEIF-format source (clear 1E29 at 40553460, hide item 3BFFh at
// 4055610C, no source name at 4055EBDC) read the format class D+1EF4; for an SDR NEF they now see class 1 (as a JPEG
// source), so only an HLG source loses "original".

// ldrb \dst,[\base] at a settings site whose destination is not w8: \dst = 0 instead of 1 for an SDR source.  Keeps every
// other register and NZCV.  \base may be one of x9..x13 (read before any of them changes).
.macro ui_gate_r name, dst, base
    .global \name
\name:
    stp     x9, x10, [sp, #-48]!
    stp     x11, x12, [sp, #16]
    str     x13, [sp, #32]
    ldrb    w9, [\base]
    mrs     x13, nzcv
    cmp     w9, #1
    b.ne    8f
    mov64   x10, 0xA033002F8
    ldr     w10, [x10]
    priv    x11
    ldrb    w12, [x11, #5]
    cbz     w12, 8f
    ldr     w12, [x11]
    cmp     w12, w10
    b.ne    8f
    ldrb    w12, [x11, #4]
    sub     w12, w12, #3
    cmp     w12, #1
    b.ls    8f
    mov     w9, wzr
8:  msr     nzcv, x13
    str     w9, [sp, #40]
    ldr     x13, [sp, #32]
    ldp     x11, x12, [sp, #16]
    ldp     x9, x10, [sp]
    ldr     \dst, [sp, #40]
    add     sp, sp, #48
    ret
.endm

    ui_gate rt_ui_x26, x26, 0                   // 40551BAC Picture Control table load
    ui_gate rt_ui_x25, x25, 0                   // 40555D90 sub-page title, 40556130 sub-page cursor key
    ui_gate rt_ui_x24, x24, 0                   // 40556078 sub-page list (HEIF: original/SD/MC/FL only)
    ui_gate_r rt_pc_w23_x27, w23, x27           // 405534A8 row value: format branch
    ui_gate_r rt_pc_w21_x25, w21, x25           // 40555E18 sub-page cursor: format branch
    ui_gate_r rt_pc_w9_x9, w9, x9               // 4056346C choice keys (1E29 / 1E28 or 1E5D)
    ui_gate_r rt_pc_w10_x21, w10, x21           // 4055B7CC choice from the edit list: format branch
    ui_gate_r rt_pc_w21_x21, w21, x21           // 4055B818 choice from the edit list: 1E28 or 1E5D
    ui_gate_r rt_pc_w10_x10, w10, x10           // 4055B640 edit saved to slot (HEIF: 191h/194h/19Ah -> 28Ah/28Bh/28Ch)

// ldr w8,[x0,#0x1EF4] (x0 = D, the playback record 4063468C; 2 = HEIF-format source) at 40553448, 405560E0 and
// 4055EBA4: w8 = 1 for an SDR NEF of the page.  Keeps every other register and NZCV.
    .global rt_srcfmt
rt_srcfmt:
    stp     x9, x10, [sp, #-32]!
    stp     x11, x12, [sp, #16]
    mrs     x12, nzcv
    ldr     w8, [x0, #0x1ef4]
    cmp     w8, #2
    b.ne    8f
    mov64   x9, 0xA033002F8
    ldr     w9, [x9]
    priv    x10
    ldrb    w11, [x10, #5]
    cbz     w11, 8f
    ldr     w11, [x10]
    cmp     w11, w9
    b.ne    8f
    ldrb    w11, [x10, #4]
    sub     w11, w11, #3
    cmp     w11, #1
    b.ls    8f
    mov     w8, #1
8:  msr     nzcv, x12
    ldp     x11, x12, [sp, #16]
    ldp     x9, x10, [sp], #32
    ret

// Multiple NEF processing (4055C4E0, once per picture: x19 = A033023B8 with the picture's file id at +10, its 3F/0 reply
// in A03300380 and so in the snapshot; U = A033001C8 was filled by the settings page for its own file).  With HEIF
// output the page's Picture Control and ADL belong to that file's family; each picture now gets its own.

// \out = 1 for an HLG picture, 0 for SDR; branches to \fail unless the output byte is HEIF and the snapshot is this
// picture's.  Uses x9..x12.
.macro batch_tone out, fail
    mov64   x9, 0xA032FC9E1
    ldrb    w9, [x9]
    cmp     w9, #1
    b.ne    \fail
    ldr     w10, [x19, #0x10]
    priv    x11
    ldrb    w12, [x11, #5]
    cbz     w12, \fail
    ldr     w12, [x11]
    cmp     w12, w10
    b.ne    \fail
    ldrb    w12, [x11, #4]
    sub     w12, w12, #3
    cmp     w12, #1
    cset    \out, ls
.endm

// U field from page-table entry field (x22 = entry, x26 = U), as the page refresh 4055371C..405538D8:
// in range [\lo, \lo+\n) the value, else 0xFF.
.macro u_clamp e, u, lo, n
    ldr     w8, [x22, #\e]
    sub     w9, w8, #\lo
    cmp     w9, #\n
    mov     w9, #0xff
    csel    w8, w8, w9, lo
    str     w8, [x26, #\u]
.endm
// ... in range the value, else 0 stays 0 and any other value becomes \r.
.macro u_clampz e, u, lo, n, r
    ldr     w8, [x22, #\e]
    sub     w9, w8, #\lo
    cmp     w9, #\n
    b.lo    1f
    cbz     w8, 1f
    mov     w8, #\r
1:  str     w8, [x26, #\u]
.endm

// 4055C6B0 (cbz w0,4055C944; w0 = DS 1E29 "use original").  Non-zero: the stock copy of the picture's own Picture
// Control (4055C6B4).  Zero with HEIF output: when the family of U's Picture Control (base code bit 12, 1001h.. HLG) is
// not the picture's, U is refilled for the picture.  The choice is the page's key (its family = page-table entry 2:
// 1001E28 for the SDR list, 1001E5D for the HLG list), limited to 1/4/7 (else 1, as 405534F8) when either side is HLG;
// its record in 42B19CE8 gives c (U+34) and the SDR slot, the HLG slot is the stock pairing of 4055B64C (191h/194h/19Ah
// -> 28Ah/28Bh/28Ch).  Target = page family: the page's own entry; else 403F9724 loads the slot.  U is filled from the
// entry as the page refresh does (405536A8..40553908).  Anything not found: U as it was (stock).
    .global rt_batch_pc
rt_batch_pc:
    cbz     w0, 1f
    b       original_4055C6B4
1:  sub     sp, sp, #0x180
    stp     x21, x22, [sp]
    stp     x25, x26, [sp, #0x10]
    batch_tone w21, 9f
    mov64   x26, 0xA033001C8
    ldrh    w9, [x26, #0xb6]
    ubfx    w9, w9, #12, #1
    cmp     w9, w21
    b.eq    9f
    mov64   x22, 0xA032FCA38
    ldrh    w9, [x22, #0x3c0]                   // entry 2 (+2B0h) base code (+110h)
    ubfx    w25, w9, #12, #1
    mov     w0, #0x1e28
    movk    w0, #0x100, lsl #16
    cbz     w25, 2f
    add     w0, w0, #0x35
2:  bl      original_403EC398
    and     w0, w0, #0xffff
    orr     w9, w25, w21
    cbz     w9, 3f
    cmp     w0, #1
    b.eq    3f
    cmp     w0, #4
    b.eq    3f
    cmp     w0, #7
    b.eq    3f
    mov     w0, #1
3:  mov64   x10, 0x42B19CE8
    mov     w11, #1
    mov     w13, #0x1c
4:  umaddl  x12, w11, w13, x10
    ldrh    w14, [x12, #4]
    cmp     w14, w0
    b.eq    5f
    add     w11, w11, #1
    cmp     w11, #0x28
    b.ls    4b
    b       9f
5:  ldr     w9, [x12, #0xc]
    str     w9, [sp, #0x178]
    cmp     w21, w25
    b.ne    6f
    ldrsw   x9, [x12, #0x10]
    mov     w10, #0x158
    madd    x22, x9, x10, x22
    b       7f
6:  ldr     w0, [x12]
    cbz     w21, 63f
    mov     w9, #0x28a
    cmp     w0, #0x191
    b.eq    62f
    mov     w9, #0x28b
    cmp     w0, #0x194
    b.eq    62f
    mov     w9, #0x28c
    cmp     w0, #0x19a
    b.ne    9f
62: mov     w0, w9
63: add     x22, sp, #0x20
    mov     x1, x22
    bl      original_403F9724
    tbz     w0, #0, 9f
7:  ldr     w9, [sp, #0x178]
    strb    wzr, [x26, #0xb8]
    str     w9, [x26, #0x34]
    add     x0, x26, #0x98
    mov     x1, x22
    mov     w2, #0x14
    bl      original_4127A900
    ldrb    w8, [x22, #0x14]
    strb    w8, [x26, #0xac]
    ldr     w8, [x22, #0x18]
    str     w8, [x26, #0xb0]
    ldr     w8, [x22, #0x1c]
    strb    w8, [x26, #0xb4]
    ldrh    w8, [x22, #0x110]
    strh    w8, [x26, #0xb6]
    u_clamp  0x54, 0x38, 0x80, 0xb
    u_clampz 0x20, 0x3c, 0x7e, 5, 0xff
    u_clampz 0x24, 0x40, 0x74, 0x31, 0xa5
    u_clampz 0x28, 0x44, 0x6c, 0x29, 0xff
    u_clampz 0x2c, 0x58, 0x6c, 0x29, 0x95
    ldr     w8, [x22, #0x30]                    // 40553D14: out of range, 0 and 1 stay
    sub     w9, w8, #0x74
    cmp     w9, #0x19
    b.lo    1f
    cmp     w8, #2
    b.lo    1f
    mov     w8, #0xff
1:  str     w8, [x26, #0x48]
    u_clamp  0x38, 0xf8, 0x74, 0x19
    u_clamp  0x3c, 0xfc, 0x74, 0x19
    ldr     w8, [x22, #0x34]                    // 405539AC: out of range, 1 stays
    sub     w9, w8, #0x7a
    cmp     w9, #0xd
    b.lo    1f
    cmp     w8, #1
    b.eq    1f
    mov     w8, #0xff
1:  str     w8, [x26, #0x4c]
    u_clampz 0x40, 0x50, 0x74, 0x19, 0xff
    u_clamp  0x44, 0x54, 0x74, 0x19
    u_clamp  0x48, 0x5c, 0x80, 5
    u_clamp  0x4c, 0x60, 0x80, 0xa
    u_clamp  0x50, 0x64, 0x80, 0x1d
    u_clamp  0x58, 0x68, 0x7e, 5
    u_clamp  0x5c, 0x6c, 0x7e, 5
    u_clamp  0x60, 0x70, 0x7e, 5
    u_clamp  0x64, 0x74, 0x7e, 5
    u_clamp  0x68, 0x78, 0x7e, 5
    u_clamp  0x6c, 0x7c, 0x7e, 5
    ldrh    w0, [x22, #0x110]
    bl      original_403F9880
    cmp     w0, #0x20
    b.ne    8f
    add     x0, x22, #0x12c
    bl      original_405666C8
    b       9f
8:  add     x0, x26, #0xba
    mov     w1, #0xff
    mov     w2, #0x2c
    bl      original_4127AB40
9:  ldp     x25, x26, [sp, #0x10]
    ldp     x21, x22, [sp], #0x180
    b       original_4055C944

// 4055C9E8 (cbz w0,4055CA10; w0 = the ADL "use original" key rt_ui_batch chose: 1E57 for an SDR picture, else 1E9C).
// Non-zero: the stock copy of the picture's ADL (4055C9EC).  Zero with HEIF output: U+8C as the page computes it for
// this picture's family (40553CAC..40553D4C): DS 1E56 (SDR) or 1E9B (HLG) through 42B2F190 when valid (0xDD mask);
// an invalid value keeps U+8C for SDR (as the page) and gives Off (7) for HLG.
    .global rt_batch_adl
rt_batch_adl:
    cbz     w0, 1f
    b       original_4055C9EC
1:  str     x21, [sp, #-16]!
    batch_tone w21, 9f
    mov     w0, #0x1e56
    cbz     w21, 2f
    mov     w0, #0x1e9b
2:  bl      original_403EC398
    mov     w8, #7
    cmp     w0, #7
    b.hi    3f
    mov     w9, #0xdd
    lsr     w9, w9, w0
    tbz     w9, #0, 3f
    mov64   x9, 0x42B2F190
    ldr     w8, [x9, w0, uxtw #2]
    b       4f
3:  cbz     w21, 9f
4:  mov64   x9, 0xA033001C8
    str     w8, [x9, #0x8c]
9:  ldr     x21, [sp], #16
    b       original_4055CA10

// 40EA7D80..40EA7DF4: x20 = worker job J, x19 = J->request R = [x0].
// 407C03C0 has cleared the operation before the external develop request.
// Its HLG source must keep the original curve even under an SDR HEIF menu.
// Do not change the descriptor, the capture snapshot, or any global setting.
// Both destinations have the original call ABI and return to 40EA7ED4.
    .global rt_source_dev
rt_source_dev:
    cbz     x20, 9f
    ldr     x9, [x0]
    cbz     x9, 9f
    cmp     x9, x19
    b.ne    9f
    ldr     x10, [x20, #0x18]
    cmp     x10, x9
    b.ne    9f
    mov     w10, #0x6578
    ldr     w10, [x20, x10]
    cmp     w10, #2
    b.ne    9f
    ldr     x10, [x20, #0x6560]
    cbz     x10, 9f
    ldr     x9, [x9, #0x790]
    cbz     x9, 9f
    ldr     w10, [x9, #0x2570]
    cbnz    w10, 9f
    ldr     w10, [x9, #0x2fc]
    cmp     w10, #1
    b.ne    9f
    ldr     w10, [x9, #0x2808]
    cmp     w10, #1
    b.ne    9f
    ldrh    w10, [x9, #0x516]
    mov     w9, #0x5348
    cmp     w10, w9
    b.eq    9f
    b       original_410539B8
9:  b       original_40B70694

// C120: constrain only the single-file RAW processing page. The existing
// operation-11h image pipeline already selects S. Don't change the user's
// JPEG / HEIF size preferences, shooting mode, or the NEF's size tag.
//
// 407AB6D8: x0 = x22 (resolved playback object), x26 = reply. Preserve
// the stock NEF size code, including "no NEF". Use the page service's own
// file context, never do I/O in a draw or input handler. Only a displayed
// 4128 x 2752 candidate needs a compact NEF read: a companion JPEG S can
// have that same size with a full-resolution NEF.
.global rt_size_probe
rt_size_probe:
    stp     x19, x30, [sp, #-16]!
    bl      original_407B582C
    mov     w19, w0
    mov64   x9, 0xA03300380
    cmp     x26, x9
    b.ne    9f
    priv    x9
    strb    wzr, [x9, #6]
    cbnz    w19, 9f
    mov     x0, x22
    bl      original_407B5568
    uxth    w8, w0
    mov     w9, #4128
    cmp     w8, w9
    b.ne    9f
    mov     x0, x22
    bl      original_407B55DC
    uxth    w8, w0
    cmp     w8, #2752
    b.ne    9f
    // Profile 0 uses a cleared 0x2D4-byte output (406CB67C). Select
    // the NEF member of this group as at 406CB6D8. Never parse the JPEG.
    sub     sp, sp, #0x300
    add     x0, sp, #0x20
    mov     w1, wzr
    mov     w2, #0x2d4
    bl      original_4127AB40
    ldr     w0, [x22]
    mov     w1, #2
    bl      original_4086CD20
    add     x8, sp, #0x20
    stp     x0, x8, [sp]
    mov     w0, wzr
    mov     w1, #1
    mov     x2, sp
    bl      original_407B4F9C
    tbz     w0, #0, 8f
    // Check the physical strip, active width/height, CropHiSpeed
    // (FX, full and window size, origin), depth and RAW size code.
    add     x10, sp, #0x20
    adr     x11, .Lsize_wanted
    ldp     x8, x9, [x10]
    ldp     x12, x13, [x11]
    cmp     x8, x12
    ccmp    x9, x13, #0, eq
    b.ne    8f
    ldr     w8, [x10, #0x14]
    ldr     w9, [x10, #0x18]
    ldp     w12, w13, [x11, #16]
    cmp     w8, w12
    ccmp    w9, w13, #0, eq
    b.ne    8f
    ldr     w8, [x10, #0x1c]
    ldr     w9, [x11, #24]
    ldrh    w12, [x10, #0x20]
    cmp     w8, w9
    ccmp    w12, #0, #0, eq
    b.ne    8f
    ldr     w8, [x10, #0x38]
    ldr     w9, [x10, #0x48]
    cmp     w8, #14
    ccmp    w9, #1, #0, eq
    b.ne    8f
    priv    x9
    mov     w8, #1
    strb    w8, [x9, #6]
8:  add     sp, sp, #0x300
9:  mov     w0, w19
    ldp     x19, x30, [sp], #16
    ret
.balign 8
.Lsize_wanted:
    .word 4140,2756,4128,2752
    .hword 11,4140,2756,4140,2756,0,0
.balign 4

// Only consume the probe once the existing rt_snap and the caller have
// both completed the same page request. The batch reply lives on its stack.
.macro unless_c120_page skip
    mov64   x9, 0xA03300380
    ldrb    w10, [x9, #0x118]
    cbnz    w10, \skip
    ldur    w10, [x9, #-0x88]       // A033002F8 single page file ID
    cbz     w10, \skip
    priv    x9
    ldrb    w12, [x9, #5]
    cmp     w12, #1
    b.ne    \skip
    ldrb    w12, [x9, #6]
    cmp     w12, #1
    b.ne    \skip
    ldr     w12, [x9]
    cmp     w10, w12
    b.ne    \skip
.endm

// 405525B4: the result drives both the row label and U+10 in the job.
.global rt_size_value
rt_size_value:
    unless_c120_page 9f
    mov     w0, #2
    ret
9:  b       original_403EC398

// 40554570: page 3BDE / 3BDF / 3BE0, before initial cursor and focus.
// Restore normal row availability on the next non-C120 page.
.global rt_size_choices
rt_size_choices:
    stp     x19, x30, [sp, #-32]!
    stp     x20, x21, [sp, #16]
    mov     w20, w0
    mov     w21, wzr
    unless_c120_page 1f
    mov     w21, #1
1:  mov     x0, x19
    mov     w1, #0x3bde
    mov     w2, w21
    bl      original_403B1A5C
    mov     x0, x19
    mov     w1, #0x3bdf
    mov     w2, w21
    bl      original_403B1A5C
    mov     w0, w20
    cbnz    w21, 2f
    bl      original_403EC398
    b       3f
2:  mov     w0, #2
3:  ldp     x20, x21, [sp, #16]
    ldp     x19, x30, [sp], #32
    ret

// 4055A33C: don't write the fixed S back to either shared preference.
// Use the factory no-write epilogue, preserving the earlier cancel path.
.global rt_size_accept
rt_size_accept:
    unless_c120_page 1f
    mov     w0, wzr
    b       original_4055A2E0
1:  cbnz    w11, 2f
    b       original_4055A34C
2:  b       original_4055A340

// Standalone retouch uses a full-size intermediate before operation 1
// is published. 40EAE58C -> 40EADE18 -> 40EAE300 -> 40E86068.
// At rt_rec's validated 40E8611C frame, x10 = SP + leaf length.
// +40/+60/+68 are saved x23 (destination), x19 (R) and LR.
// +70 is the caller SP, whose +08 holds J (40EAE1E4). x27 = J+656E.
// Require the same HLG external develop job as rt_source_dev. Keep its
// mode 3 even when current shooting settings would bypass the conversion.
// All other producers still use f7_rec, including the ordinary preview.
.Lexternal_rec:
    mov64   x12, 0x40EAE304
    cmp     x11, x12
    b.ne    9f
    cmp     w0, #3
    b.ne    9f
    ldr     x11, [x10, #0x78]
    cbz     x11, 9f
    mov     w9, #0x656e
    add     x12, x11, x9
    cmp     x12, x27
    b.ne    9f
    ldr     x12, [x10, #0x60]
    cbz     x12, 9f
    ldr     x9, [x11, #0x18]
    cmp     x9, x12
    b.ne    9f
    mov     w9, #0x6578
    ldr     w9, [x11, x9]
    cmp     w9, #2
    b.ne    9f
    ldr     x9, [x11, #0x6560]
    cbz     x9, 9f
    ldr     x10, [x10, #0x40]
    cmp     x9, x10
    b.ne    9f
    ldr     x11, [x12, #0x790]
    cbz     x11, 9f
    ldr     w9, [x11, #0x2570]
    cbnz    w9, 9f
    ldr     w9, [x11, #0x2fc]
    cmp     w9, #1
    b.ne    9f
    ldr     w9, [x11, #0x2808]
    cmp     w9, #1
    b.ne    9f
    ldrh    w9, [x11, #0x516]
    mov     w10, #0x5348
    cmp     w9, w10
    b.ne    .Lstock_rec
9:  b       original_40B70220
