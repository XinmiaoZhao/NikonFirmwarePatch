// RAW-only with SDR HEIF selected needs a packed 10-bit movie but an
// ordinary SDR NEF. The format of the still image stays in M+2FC.
// M+516 is already reserved by srgb_shutter and refreshed for EVERY shot.
// Its other value, 0x5348, belongs only to the still HEIF path.
.text
#define MOVIE_ONLY 0xd10

// f9_movie_info reads the copy of M from the same exposure. No menu reads.
.global movie_info_format
movie_info_format:
    ldr     w14, [x13, #0x2fc]
    cbnz    w14, 1f
    ldrh    w14, [x13, #0x516]
    cmp     w14, #MOVIE_ONLY
    cset    w14, eq
1:  ret

// Tail of srgb_shutter, w8 original tone. Its incoming w9 was just saved
// by the displaced store. f5_selected includes the HSFC drive policy.
// 40F1AE50 uses state +10 bit 7 AND cache +94 == 1 for interval video,
// otherwise state bits 5/6 for photo-menu time-lapse. Interval alone
// must not change any descriptor. NZCV dead before the next BL.
.global movie_mark
movie_mark:
    strh    wzr, [x19, #0x516]
    cbnz    w8, 9f
    ldr     w9, [x19, #0x2fc]
    cbnz    w9, 9f
    ldr     w9, [x19, #0x294]
    cmp     w9, #1
    b.ne    9f
    ldr     w9, [x19]
    cmp     w9, #3
    b.eq    9f
    ldrb    w9, [x19, #0x2ce]
    cbnz    w9, 9f
    ldr     w9, [x19, #0x2c0]
    sub     w9, w9, #1
    cmp     w9, #2
    b.hi    9f
    stp     x0, x30, [sp, #-16]!
    movz    x0, #0x8570
    movk    x0, #0x3b9, lsl #16
    movk    x0, #0xa, lsl #32
    ldr     w9, [x0, #0xbfc]       // 0xA03B9916C
    tst     w9, #0x60
    b.ne    2f
    tbz     w9, #7, 3f
    ldr     w9, [x0, #0x94]
    cmp     w9, #1
    b.ne    3f
2:  bl      original_40B7044C      // f5_selected, as for the movie file type
    cbz     w0, 3f
    mov     w9, #MOVIE_ONLY
    strh    w9, [x19, #0x516]
3:  ldp     x0, x30, [sp], #16
9:  ldr     w9, [sp, #0x78]
    ret

// Pool format, then the two R+6F8 acquisition paths. x8 is M, w9
// is immediately compared to 1. Each caller saved LR in its prologue.
.global movie_plane_format
movie_plane_format:
    ldr     w9, [x8, #0x2fc]
    cbnz    w9, 1f
    ldrh    w9, [x8, #0x516]
    cmp     w9, #MOVIE_ONLY
    cset    w9, eq
1:  ret
