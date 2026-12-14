// Only machine 2, state 0x701. The caller's stock flags are recreated on miss.
// State is private RAM beyond the loader copy, never initialized by a boot hook.
.text
.balign 8
.global about_accept
about_accept:
    cmp w20, #0x701
    b.ne 1f
    ldrh w8, [x19]
    cmp w8, #2
    b.eq original_403AF674_local
1:  cmp w22, w20
    b original_403AF658
original_403AF674_local:
    b original_403AF674

.global about_lookup
about_lookup:
    cmp w0, #2
    b.ne 1f
    uxth w8, w1
    cmp w8, #0x701
    b.ne 1f
    ldr x0, =0xA101A4000
    ldr x9, =0x40BA0100
    ldr w8, [x0]
    ldr w10, [x9]
    cmp w8, w10
    b.ne restore
    ret
1:  cmp w0, #6
    b original_403DB698

// Fresh cursor and widget pointers on each explicit entry, including warm starts.
// No calls or writes to settings. Only use the state lookup's scratch registers.
.global about_open
about_open:
    ldr x0, =0xA101A4000
    ldr x9, =0x40BA0100
restore:
    // Same language word read by the native menu getter at 0x4032DB54.
    // Select the mixed Chinese layout only for languages 8 and 9.
    ldr x8, =0xA02F2AB70
    ldr w8, [x8]
    sub w8, w8, #8
    lsr w8, w8, #1
    cbnz w8, 2f
    ldr x9, =0x40BA1800
2:  mov x8, #96
1:  sub x8, x8, #8
    ldr x10, [x9, x8]
    str x10, [x0, x8]
    cbnz x8, 1b
    ret
.ltorg
