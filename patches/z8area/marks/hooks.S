// Uncropped RAW marks on the shooting screens: while Uncropped RAW is in effect, the image-area icon of the photo
// shooting menu (page 1067 value, page 1068 rows), live view / EVF (element 25h), the i menu (cell, seven-
// choice page, refresh), the f2 Fn action (candidate row, assigned action) and the Fn + dial strip is the area's V7 mark
// (icons_wide 711Ch..712Dh: the area icon without the cut-off band marks, inner crop line dashed), as the playback mark.
//
// In effect = what the next photo does (z8area/rawfx unless_active, plus photo mode):
//   DS 0x06001727 word [A03D6C750] & ~7 == 0x18 (switch on; the low three bits are the quick-picker limits),
//   unless DS 2200 == 1, ignore DS 2126 [A03D7C7A4] values 3..6 (C30 / C120 / C60 / C15 grey the switch and record the area),
//   DS 218C [A03D7C94C] == 0 (photo; the live-view updater's own photo / movie property).
// Otherwise, and for FX, every site leaves the stock / 07.21.i3 value. No private RAM, no call: each decision reads the
// DS words when the stock code builds or refreshes the control, so a toggle changes the number the control compares
// (the setters redraw only on a different number).
//
// Every hook is entered by B from its site, replays the displaced instruction, saves x16 / x17 and NZCV in a 32-byte
// frame (SP stays 16-aligned; nothing else is written), changes only the named destination register
// and returns by B to site + 4 (or to the original continuation).
// The tables are local symbols (no relocation). z8area/shoot_marks.py reads them back and checks them, and the package
// data the hooks name (rows 40B80000, i records 40B92838, quick variants 40B95038, f2 row), against the image.
.text
.macro addr r, low, mid, high=0
    movz    \r, #\low
    movk    \r, #\mid, lsl #16
    movk    \r, #\high, lsl #32
.endm
.macro addr32 r, low, mid
    movz    \r, #\low
    movk    \r, #\mid, lsl #16
.endm
.macro save
    stp     x16, x17, [sp, #-32]!
    mrs     x16, nzcv
    str     x16, [sp, #16]
.endm
.macro restore
    ldr     x16, [sp, #16]
    msr     nzcv, x16
    ldp     x16, x17, [sp], #32
.endm

#define MENU_V7 0x711c                     /* icons_wide MARKS_MENU: 36x36, areas 1 2 3 4 6 8 */
#define LV_V7   0x7122                     /* icons_wide MARKS_LV:   36x32 */
#define F2_V7   0x7128                     /* icons_wide MARKS_F2:   72x36 */

// Branch to \out unless Uncropped RAW is in effect. Uses x17 and NZCV.
.macro unless_effective out
    ldr     x17, .Lmark_pref
    ldr     w17, [x17]
    and     w17, w17, #0xfffffff8
    cmp     w17, #0x18
    b.ne    \out
    ldr     x17, .Lmark_family
    ldr     w17, [x17]
    cmp     w17, #1
    b.ne    98f
    ldr     x17, .Lmark_mode
    ldr     w17, [x17]
    sub     w17, w17, #3
    cmp     w17, #3
    b.ls    \out
98: addr    x17, 0xc94c, 0x03d7, 0xa       // DS 218C: 0 photo
    ldr     w17, [x17]
    cbnz    w17, \out
.endm

// w17 = slot 0..5 of the DS area in w17 (1 2 3 4 6 8); \out for FX, 5, 7 or > 8. Uses x16, x17, NZCV.
.macro slot_of out
    cmp     w17, #8
    b.hi    \out
    adr     x16, slot_by_area
    ldrb    w17, [x16, w17, uxtw]
    cmp     w17, #5
    b.hi    \out
.endm

// w17 = slot of the chosen photo image area (DS 07000603, word [A03D482C4]); \out for FX and others.
.macro current_slot out
    addr    x17, 0x82c4, 0x03d4, 0xa
    ldr     w17, [x17]
    slot_of \out
.endm

// \reg (w): stock icon -> its V7 mark through the pair table \tab (u16 stock, u16 mark; 0 ends); else unchanged.
.macro map reg, tab
    adr     x16, \tab
.Lmap\@:
    ldr     w17, [x16], #4
    cbz     w17, .Lmapdone\@
    cmp     \reg, w17, uxth
    b.ne    .Lmap\@
    lsr     \reg, w17, #16
.Lmapdone\@:
.endm

// \out unless \ptr is one of the seven i-menu icon records (24 bytes each, at 40B92838; z8area/grid icon_cfg).
.macro i_record ptr, out
    addr32  x16, 0x2838, 0x40b9
    sub     x16, \ptr, x16
    cmp     x16, #(6 * 24)
    b.hi    \out
.endm

// ---- photo shooting menu --------------------------------------------------------------------------------------
// 405DBD90 (page 1067 entry 405DBD4C, first nop after A12's 'ldrh w21, [x8, w0, uxtw #1]'; w0 = area 0..8).
// w21 goes to 403F1804 at 405DBDBC; x0 / w1 / w2 are reloaded at 405DBDAC.
.global marks_value_enter
marks_value_enter:
    save
    unless_effective 9f
    mov     w17, w0
    slot_of 9f
    mov     w16, #MENU_V7
    add     w21, w16, w17
9:  restore
    b       original_405DBDAC

// 405D9A0C (page 1067 refresh 405D9808, first nop after 'ldrh w1, [x8, w0, uxtw #1]'): w1 goes to 403F645C.
.global marks_value_refresh
marks_value_refresh:
    save
    unless_effective 9f
    mov     w17, w0
    slot_of 9f
    mov     w16, #MENU_V7
    add     w1, w16, w17
9:  restore
    b       original_405D9A28

// 403A993C (row constructor 403A989C: ldr w9, [x21, #0x14], the row's icon; x21 = row, stored to [x20 + 8]).
// Page 1068 rows (07.21.i3 table 40B80000, 7 x 44 B): each row its own area. f2 photo action candidate row 43ABC354
// (item 3298, action 1Ch "Choose image area"): the chosen area's 72x36 mark.
.global marks_rows
marks_rows:
    ldr     w9, [x21, #0x14]
    save
    addr32  x16, 0xc354, 0x43ab
    cmp     x21, x16
    b.eq    2f
    addr32  x16, 0x0000, 0x40b8
    sub     x16, x21, x16
    cmp     x16, #(6 * 44)
    b.hi    9f
    unless_effective 9f
    map     w9, menu_pairs
    b       9f
2:  unless_effective 9f
    current_slot 9f
    mov     w16, #F2_V7
    add     w9, w16, w17
9:  restore
    b       original_403A9940

// ---- live view / EVF ------------------------------------------------------------------------------------------
// 4041A9D8 (element 25h updater 4041A9AC: ldr w3, [x9, x8, lsl #2]; x8 = GUI index 0..7 of 2507, x9 = 42AE72A0).
// Only when the effective area (2124, [A03D7C79C]) is the one this index shows (area 5 also shows index 1).
.global marks_lv
marks_lv:
    ldr     w3, [x9, x8, lsl #2]
    save
    unless_effective 9f
    addr    x17, 0xc79c, 0x03d7, 0xa
    ldr     w17, [x17]
    cmp     w17, #8
    b.hi    9f
    adr     x16, gui_by_area
    ldrb    w17, [x16, w17, uxtw]
    cmp     w17, w8
    b.ne    9f
    map     w3, lv_pairs
9:  restore
    b       original_4041A9DC

// ---- i menu ---------------------------------------------------------------------------------------------------
// 404CC4C8 (cell draw 404CC308: ldp w21, w22, [x10, #4]; type, icon of the record x10). Only the image-area records,
// and only when the record is the effective area's (2124).
.global marks_i_cell
marks_i_cell:
    ldp     w21, w22, [x10, #4]
    save
    i_record x10, 9f
    unless_effective 9f
    addr    x17, 0xc79c, 0x03d7, 0xa
    ldr     w17, [x17]
    cmp     w17, #8
    b.hi    9f
    adr     x16, lv_by_area
    ldrh    w17, [x16, w17, uxtw #1]
    cmp     w17, w22
    b.ne    9f
    map     w22, lv_pairs
9:  restore
    b       original_404CC4CC

// 404D38C0 (seven-choice page build: ldp w8, w9, [x8, #4]; x8 = record, w9 = icon to [x19 + 8]). Each choice its area.
.global marks_i_build
marks_i_build:
    save
    mov     x17, x8
    ldp     w8, w9, [x8, #4]
    i_record x17, 9f
    unless_effective 9f
    map     w9, lv_pairs
9:  restore
    b       original_404D38C4

// 404D3128 (control refresh: ldr w21, [x8, #8]; compared with the control's +8 at 404D33AC, redrawn when different).
.global marks_i_refresh
marks_i_refresh:
    ldr     w21, [x8, #8]
    save
    i_record x8, 9f
    unless_effective 9f
    map     w21, lv_pairs
9:  restore
    b       original_404D312C

// ---- Fn -------------------------------------------------------------------------------------------------------
// 40535924 (f2 overview, assigned action icon: ldr w26, [x8, #0xc]; x8 = action record). Photo record 42B0EF10
// (3298, action 1Ch, FDEh): the chosen area's 72x36 mark. w26 goes to 403F645C at 40535938.
.global marks_f2
marks_f2:
    ldr     w26, [x8, #0xc]
    save
    addr32  x16, 0xef10, 0x42b0
    cmp     x8, x16
    b.ne    9f
    unless_effective 9f
    current_slot 9f
    mov     w16, #F2_V7
    add     w26, w16, w17
9:  restore
    b       original_40535928

// Fn + dial strip: the four places that publish the icon column of a quick-picker row (z8area/quick: 64 rows of
// 128 B at 40B95000, icons at +56) instead publish the same row of the mark columns below. Entered from the final
// 'b <stock continuation>' of live_picker and of the three x12 trampolines; the row pointer is in \reg.
.macro column reg, back
    save
    unless_effective 9f
    addr32  x16, 0x5038, 0x40b9
    sub     x16, \reg, x16
    cbz     x16, 9f                        // row 0 = FX only: keep
    cmp     x16, #(64 * 128)
    b.hs    9f
    tst     x16, #127
    b.ne    9f
    lsr     x16, x16, #7
    adr     x17, mark_columns
    add     \reg, x17, x16, lsl #4
9:  restore
    b       \back
.endm
.global marks_col_live
marks_col_live:
    column  x21, original_404437A0
.global marks_col_451374
marks_col_451374:
    column  x12, original_40451374
.global marks_col_48cd58
marks_col_48cd58:
    column  x12, original_4048CD58
.global marks_col_49acb4
marks_col_49acb4:
    column  x12, original_4049ACB4

// ---- read-only tables -----------------------------------------------------------------------------------------
slot_by_area:                              // DS area 0..8 -> slot (FF: none)
    .byte   0xff, 0, 1, 2, 3, 0xff, 4, 0xff, 5
gui_by_area:                               // DS area 0..8 -> photo GUI index of 2507 (FF: none)
    .byte   0, 1, 2, 5, 4, 0xff, 7, 0xff, 3
    .balign 2, 0
lv_by_area:                                // DS area 0..8 -> the 36x32 icon of its i-menu record
    .hword  0x84d, 0x84c, 0x84a, 0x7112, 0x84b, 0, 0x7113, 0, 0x849
    .balign 4, 0
menu_pairs:                                // 36x36 area icon -> mark (DX, 4:3, 2.39, 16:9, XPan, 1:1)
    .hword  0xd23, MENU_V7 + 0, 0xd22, MENU_V7 + 1, 0x7110, MENU_V7 + 2
    .hword  0x1173, MENU_V7 + 3, 0x7111, MENU_V7 + 4, 0x1132, MENU_V7 + 5
    .word   0
lv_pairs:                                  // 36x32 area icon -> mark
    .hword  0x84c, LV_V7 + 0, 0x84a, LV_V7 + 1, 0x7112, LV_V7 + 2
    .hword  0x84b, LV_V7 + 3, 0x7113, LV_V7 + 4, 0x849, LV_V7 + 5
    .word   0
// 64 x 16 B: row m of the quick-picker variants with every cropped area's 36x32 icon replaced by its mark. Row m
// holds FX, then (bit 0) DX, (1) 4:3, (2) 1:1, (3) 16:9, (4) 2.39, (5) XPan, as z8area/quick_picker builds it.
    .balign 16, 0
mark_columns:
    .set    mask, 0
    .rept   64
        .hword  0x84d
        .if mask & 1
            .hword  LV_V7 + 0
        .endif
        .if mask & 2
            .hword  LV_V7 + 1
        .endif
        .if mask & 4
            .hword  LV_V7 + 5
        .endif
        .if mask & 8
            .hword  LV_V7 + 3
        .endif
        .if mask & 16
            .hword  LV_V7 + 2
        .endif
        .if mask & 32
            .hword  LV_V7 + 4
        .endif
        .balign 16, 0
        .set    mask, mask + 1
    .endr

// ---- i menu, seven-choice page cells (12-09 follow-up; placed after the tables so every earlier byte stays) -------
// The cells of the "Choose image area" page are painted by the stock option-cell painters, which take each cell's
// record from the widget's table (+8; A12's copies 40B929E0.. point at the i records 40B92838) by the cell's option
// value (404DAA40) and hand type / icon to 403F61EC: 404D6EDC (page kinds other than 21h / 70h / CEh), 404D6A30
// (21h / 70h), 404D7C78 (CEh). 404D3844 (hooked above) only builds a cell whose widget is first set up; QEMU on
// 07.26.i4 saw it once, for FX. Each painter: ldp w1, w2, [x8, #4] (x8 = record, w1 type, w2 icon), x8 dead after
// the call. Each choice its own area's mark, as marks_i_build.
.macro i_painter back
    ldp     w1, w2, [x8, #4]
    save
    i_record x8, 9f
    unless_effective 9f
    map     w2, lv_pairs
9:  restore
    b       \back
.endm
.global marks_i_cells
marks_i_cells:                             // 404D748C in 404D6EDC
    i_painter original_404D7490
.global marks_i_cells_6a30
marks_i_cells_6a30:                        // 404D6D84 in 404D6A30
    i_painter original_404D6D88
.global marks_i_cells_7c78
marks_i_cells_7c78:                        // 404D7F4C in 404D7C78
    i_painter original_404D7F50

.balign 8
.Lmark_pref:   .quad 0xa03d6c750
.Lmark_family: .quad 0xa03d74254
.Lmark_mode:   .quad 0xa03d7c7a4
