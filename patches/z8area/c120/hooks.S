// C120 standalone NEF processing. Physical NEF X/Y, preview X/Y and visible JPEG X/Y are distinct.
// The DCF record and the on-disk NEF remain unchanged.
.text
// Check the actual parsed window, visible bounds, codec and depth. x14 = M.
// Save NZCV and x13..x17 for both inline detours and replaced calls.
.macro unless_small m, miss, active=1
    stp x13,x14,[sp,#-64]!
    stp x15,x16,[sp,#16]
    stp x17,x30,[sp,#32]
    mrs x17,nzcv
    mov x14,\m
    bl .Lsmall
    .if \active
    cbnz w13, 90f
    ldr w13,[x14,#0x2570]
    sub w13,w13,#0x11
90:
    .endif
    msr nzcv,x17
    ldp x17,x30,[sp,#32]
    ldp x15,x16,[sp,#16]
    cbnz w13, 91f
    ldp x13,x14,[sp],#64
    b 92f
91: ldp x13,x14,[sp],#64
    b \miss
92:
.endm
.Lsmall:
    mov w13,#1
    cbz x14,9f
    ldr w15,[x14,#0x26c]
    cbnz w15,9f
    ldr w15,[x14,#0x270]
    ldr w16,.Lfull
    cmp w15,w16
    b.ne 9f
    ldr w15,[x14,#0x274]
    cmp w15,w16
    b.ne 9f
    ldr w15,[x14,#0x278]
    cbnz w15,9f
    ldr w15,[x14,#0x280]
    mov w16,#6
    movk w16,#2,lsl #16
    cmp w15,w16
    b.ne 9f
    ldr w15,[x14,#0x284]
    mov w16,#4134
    movk w16,#2754,lsl #16
    cmp w15,w16
    b.ne 9f
    ldr w15,[x14,#0x2a4]
    sub w15,w15,#3
    cmp w15,#1
    b.hi 9f
    ldr w15,[x14,#0x2a8]
    cmp w15,#1
    b.ne 9f
    ldr w15,[x14,#0x29c]
    cbnz w15,9f
    mov w15,#0x2810
    ldrb w15,[x14,x15]
    cmp w15,#1
    cset w13,hi
9:  ret
.Lfull: .hword 4140,2756
.Lred: .hword 1034,688
.Lvisible: .hword 4128,2752
.Lview: .hword 1032,688

// Work on the command dimensions only. The two stock reader comparisons still run.
.global small_cmd
small_cmd:
    unless_small x9,9f,0
    mov w10,#4140
    mov w11,#2756
    strh w10,[x8,#0x396]
    strh w10,[x28,#0x88]
    b original_407C6A70
9:  ldrh w10,[x8,#0x39a]
    b original_407C6A64

.global small_slot
small_slot:
    unless_small x23,9f,0
    stp x0,x30,[sp,#-16]!
    bl original_407D5CAC
    ldp x8,x30,[sp],#16
    mov w9,#7264
    strh w9,[x8,#8]
    mov w9,#4140
    strh w9,[x8,#10]
    strh w9,[x8,#14]
    mov w9,#2756
    strh w9,[x8,#12]
    strh w9,[x8,#16]
    ret
9:  b original_407D5CAC

.global small_raw
small_raw:
    unless_small x1,9f
    mov w8,#5
    str w8,[x19]
    adr x0,.Lfull
    b original_4105D2D4
9:  ldr w8,[x1,#0x2a8]
    b original_4105D2A8

.global small_reduce
small_reduce:
    mov w8,#4
    unless_small x1,9f
    str w8,[x19]
    adr x0,.Lred
    b original_4105C738
9:  b original_4105C6F0

.global small_plane4
small_plane4:
    unless_small x20,9f
    cbnz w10,1f
    mov w8,#1035
    mov w9,#689
    b 2f
1:  mov w8,#259
    mov w9,#172
2:  orr w11,w8,w9,lsl #16
    b original_4105D560
9:  cbnz w10,8f
    b original_4105D4B8
8:  b original_4105D488

.global small_plane8
small_plane8:
    unless_small x20,9f
    cbnz w9,1f
    mov w8,#518
    mov w9,#345
    b 2f
1:  mov w8,#130
    mov w9,#86
2:  orr w10,w8,w9,lsl #16
    b original_4105D760
9:  cbnz w9,8f
    b original_4105D6B8
8:  b original_4105D5D4

.global small_visible
small_visible:
    mov x22,x0
    unless_small x20,9f
    mov w8,#0x2810
    ldrb w8,[x20,x8]
    adr x22,.Lvisible
    add x22,x22,x8,lsl #2
9:  b original_4105DCFC

.global small_origin
small_origin:
    unless_small x20,9f
    mov w8,#0x2810
    ldrb w8,[x20,x8]
    adr x0,.Lfull
    add x0,x0,x8,lsl #2
9:  ldrsh w8,[x0]
    b original_4105DD74

.global small_output
small_output:
    unless_small x20,9f
    mov w8,#2
9:  str w8,[x20,#0x298]
    b original_40EA58D8

.global small_second
small_second:
    unless_small x20,9f
    adr x0,.Lvisible
    ret
9:  b original_41061AB0
.global small_second_preview
small_second_preview:
    unless_small x20,9f
    adr x0,.Lview
    ret
9:  b original_41061B5C

// Only the synchronous NEF-processing reader sees the private work object.
// Call and return through the two factory dimension checks.
.global small_read
small_read:
    unless_small x23,9f,0
    sub sp,sp,#0x400
    ldr x8,[x0,#0x58]
    add x9,sp,#0x3d0
    stp x0,x30,[x9]
    str x8,[x9,#16]
    mov x10,sp
    mov w11,#60
1:  ldp x12,x13,[x8],#16
    stp x12,x13,[x10],#16
    subs w11,w11,#1
    b.ne 1b
    ldr x12,[x8]
    ldr w13,[x8,#8]
    str x12,[x10]
    str w13,[x10,#8]
    mov x10,sp
    mov w11,#4140
    strh w11,[x10,#0x39a]
    mov w11,#2756
    strh w11,[x10,#0x39c]
    str x10,[x0,#0x58]
    bl original_407D282C
    add x9,sp,#0x3d0
    ldp x10,x30,[x9]
    ldr x8,[x9,#16]
    str x8,[x10,#0x58]
    add sp,sp,#0x400
    ret
9:  b original_407D282C

// Both the cache hit and the just-decoded path arrive after setting op=0x11.
// Pin the working JPEG size for the plan and its initial surface, not the NEF size.
.global small_plan
small_plan:
    unless_small x1,9f
    mov w8,#2
    str w8,[x1,#0x298]
9:  b original_407D5740
