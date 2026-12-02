# run this in a terminal, not the MARS gui:
#   stty -icanon -echo min 1; java -jar Mars4_5.jar nc game.asm; stty sane
#
# the world is 32x32x14 blocks stored in a 64x64x16 byte array
# block (x,y,z) is at world + z*4096 + (y+1)*64 + (x+1)
# everything around the edges is 255 (SENTINEL) so rays always stop
# without us having to check bounds
# world size stuff
.eqv YS        64         # +1 in y
.eqv ZS        4096       # +1 in z
.eqv MAX_BUILD 13         # tallest a block can be
.eqv MAX_FEET  12         # tallest the player's feet can be
.eqv SENTINEL  255

# block types
.eqv B_AIR    0
.eqv B_GRASS  1
.eqv B_DIRT   2
.eqv B_STONE  3
.eqv B_WOOD   4
.eqv B_LEAF   5
.eqv B_CIG    6           # item, you can walk through it
.eqv B_VEG    7           # item

# color ids
# id = (type*4 + face)*8 + fog   face: 0 top, 1 x side, 2 y side, 3 edge
.eqv FOGN      8
.eqv SKY_BASE  256        # 8 types * 4 faces * 8 fog levels
.eqv ID_CROSS  264        # the 8 sky colors come right before this
# colors for the smoking animation (light, mid, dark)
.eqv ID_PAPER  265        # paper
.eqv ID_FILT   268        # filter
.eqv ID_EMBER  271
.eqv ID_EMBHOT 272        # ember when you inhale
.eqv ID_ASH    273
.eqv ID_SKIN   274        # hand
.eqv ID_SMOKE  277        # smoke
.eqv ID_SMOKE_M 278
.eqv ID_SMOKE_D 279
.eqv ID_FILT_D  270
.eqv N_IDS     280
.eqv SLOT_SZ   24         # size of each saved color code string

# gameplay numbers, change these to tweak the game
.eqv HP_START     60
.eqv HP_MAX       100
.eqv HP_CIG       25      # health from a cigarette
.eqv HP_VEG       20      # health lost from a vegetable
.eqv CRAVE_STEPS  6       # lose 1 health every 6 steps
.eqv N_CIGS       10      # cigarettes on the map
.eqv N_VEGS       12      # vegetables on the map
.eqv N_TREES      10
.eqv RES_DEFAULT  1       # starting resolution (index into res_w/res_h)
.eqv RES_MAX      3
.eqv KEYS_PER_FRAME 2      # max keys per frame, extra repeats get thrown out
.eqv ANIM_FRAMES  52      # frames in the smoking animation
.eqv ANIM_MS      15      # ms to wait between animation frames

.data
world:      .space 65536          # keep this first so it's word aligned
idbuf:      .space 48000          # color id for each pixel
scenebuf:   .space 48000          # saved copy of the 3d view for the animation
fgtab:      .space 7680           # color codes for text color
bgtab:      .space 7680           # color codes for background color
fbuf:       .space 600000         # the whole frame gets built here then printed at once
numtmp:     .space 16
keybuf:     .space 64             # key input buffer
ctrl:       .space 100            # 5x5 grid of random hill heights
dda_save:   .space 24

# resolutions, height has to be even
res_w:      .word 80, 120, 160, 200
res_h:      .word 48,  72,  96, 120
res_lvl:    .word RES_DEFAULT
kb_pos:     .word 0               # where we are in keybuf
kb_len:     .word 0               # how many bytes are in keybuf
dirty:      .word 0               # 1 if something changed and we need to redraw
batch_n:    .word 0               # keys handled since the last frame
last_key:   .word 0               # last key we handled

# player
px:         .float 16.5
py:         .float 16.5
feet:       .word 0               # z of the block your feet are in
yaw:        .word 4               # 0-31, each step is 11.25 degrees
pitch:      .word 0               # -4 to 4, 15 degrees each
health:     .word HP_START
cigs:       .word 0
vegs:       .word 0
steps:      .word 0
cause:      .word 0               # what killed you: 0 withdrawal, 1 vegetables
msgp:       .word msg_start

# item the crosshair is on (render sets this)
tgt_addr:   .word 0               # 0 if nothing

# camera stuff, render fills these in
kx:         .float 0.0            # screen units per pixel
left:       .float 0.0
vtop:       .float 0.0
fwd:        .float 0.0, 0.0, 0.0
rb:         .float 0.0, 0.0, 0.0  # ray for the left edge of the screen
uv:         .float 0.0, 0.0, 0.0  # camera up direction

# float constants (MARS has no li.s so they live here)
c_one:      .float 1.0
c_two:      .float 2.0
c_eps:      .float 0.000001
c_half:     .float 0.5
c_edge:     .float 0.46           # how close to a block edge counts as outline
c_edgemax:  .float 9.0            # no outlines past this distance
c_grass:    .float 0.80           # grass sides look like dirt below this
c_fogstart: .float 6.0
c_fogscale: .float 0.5            # how fast the fog builds up
c_fogend:   .float 22.0           # past this it's just sky
c_skyscale: .float 6.0
c_eye:      .float 1.6            # eye height
c_step:     .float 0.4            # how far one step moves you
c_minb:     .float 0.3
c_maxb:     .float 31.7
c_reach:    .float 5.0            # how far away you can use an item

# lookup tables
cos_yaw: .float 1.000000, 0.980785, 0.923880, 0.831470, 0.707107, 0.555570, 0.382683, 0.195090, 0.000000, -0.195090, -0.382683, -0.555570, -0.707107, -0.831470, -0.923880, -0.980785, -1.000000, -0.980785, -0.923880, -0.831470, -0.707107, -0.555570, -0.382683, -0.195090, -0.000000, 0.195090, 0.382683, 0.555570, 0.707107, 0.831470, 0.923880, 0.980785
sin_yaw: .float 0.000000, 0.195090, 0.382683, 0.555570, 0.707107, 0.831470, 0.923880, 0.980785, 1.000000, 0.980785, 0.923880, 0.831470, 0.707107, 0.555570, 0.382683, 0.195090, 0.000000, -0.195090, -0.382683, -0.555570, -0.707107, -0.831470, -0.923880, -0.980785, -1.000000, -0.980785, -0.923880, -0.831470, -0.707107, -0.555570, -0.382683, -0.195090
cos_pit: .float 0.500000, 0.707107, 0.866025, 0.965926, 1.000000, 0.965926, 0.866025, 0.707107, 0.500000
sin_pit: .float -0.866025, -0.707107, -0.500000, -0.258819, 0.000000, 0.258819, 0.500000, 0.707107, 0.866025

# item box sizes (first = cigarette, second = vegetable)
# above the tip height it uses the tip color
item_lo:  .float 0.40, 0.22
item_hi:  .float 0.60, 0.78
item_h:   .float 0.90, 0.75
item_tip: .float 0.74, 0.58

# colors as 0xRRGGBB, 4 per block: top, x side, y side, edge
rgb_tab:
    .word 0x000000, 0x000000, 0x000000, 0x000000   # air, never drawn
    .word 0x6AAA3C, 0x5A9132, 0x4B782A, 0x34561E   # grass
    .word 0x86603F, 0x735239, 0x60442F, 0x46321F   # dirt
    .word 0x8C8C8C, 0x787878, 0x646464, 0x4B4B4B   # stone
    .word 0xA08250, 0x664C2E, 0x564026, 0x3C2D1C   # wood
    .word 0x3C8C32, 0x307628, 0x286422, 0x1C4618   # leaves
    .word 0xFF781E, 0xF0F0EB, 0xD7D7D2, 0xE68C3C   # cigarette
    .word 0x46A03C, 0x6E288C, 0x5A1E73, 0x3C8C32   # vegetable (eggplant)
c_horizon:  .word 0xBEDCF5        # fog/horizon color
c_zenith:   .word 0x5A96E6
special_rgb:                      # crosshair + animation colors
    .word 0xFFFFFF                                 # crosshair
    .word 0xFAFAF5, 0xDCDCD7, 0xAFAFAA             # paper
    .word 0xE6AA5F, 0xC88C46, 0x96643C             # filter
    .word 0xE6501E, 0xFFE18C, 0x828282             # ember, hot ember, ash
    .word 0xF0C3A0, 0xD7A582, 0xAF7D5F             # skin
    .word 0xF5F5F5, 0xD2D2D7, 0xA5A5AF             # smoke

# smoking animation
anim_pending: .word 0
aW_i:       .word 0               # screen size as int and float
aH_i:       .word 0
aW:         .float 0.0
aH:         .float 0.0
cap_x0:     .float 0.0            # args for fill_capsule
cap_y0:     .float 0.0
cap_x1:     .float 0.0
cap_y1:     .float 0.0
cap_r0:     .float 0.0
cap_r1:     .float 0.0
cap_mode:   .word 0               # 0 = cigarette, 1 = hand
cap_ember:  .word ID_EMBER
cig_save:   .float 0.0, 0.0, 0.0, 0.0
anim_cx:    .float 0.0            # where the fingers are
anim_cy:    .float 0.0
cir_x:      .float 0.0            # args for dither_circle
cir_y:      .float 0.0
cir_r:      .float 0.0
cir_dens:   .float 0.0
pf_x:       .float 0.0            # args for draw_puff
pf_y:       .float 0.0
pf_r:       .float 0.0
pf_d:       .float 0.0
# positions are fractions of the screen size so it works at any resolution
#          x0    y0    x1    y1   how far below it starts (x, y)
ac_cig:   .float 0.44, 1.12, 0.58, 0.56, 0.15, 0.80
ac_cr:    .float 0.075, 0.050                     # thickness at the mouth end and at the tip
#          grip point, palm start, palm end, palm thickness
ac_hand:  .float 0.30, 0.04, 0.07, 0.18, 0.45, 0.13, 0.19
#          finger start, finger end, thickness
ac_fing:  .float -0.08, 0.06, 0.07, -0.02, 0.05
#          drift, rise speed, start size, growth, density, lifetime
ac_wisp:  .float 0.004, 0.035, 0.020, 0.007, 1.0, 10.0
#          mouth x,y, spread, rise, slow down, start size, growth, lifetime, fade
ac_puff:  .float 0.52, 1.00, 0.005, -0.032, 50.0, 0.06, 0.011, 22.0, 9.0
#          offset and size of each circle in a puff
puff_shape: .float -0.55, 0.25, 0.70,  0.60, 0.20, 0.65,  0.10, -0.45, 0.60,  0.0, 0.0, 1.0
# 4x4 bayer dither pattern
bayer:    .float 0.03125, 0.53125, 0.15625, 0.65625, 0.78125, 0.28125, 0.90625, 0.40625
          .float 0.21875, 0.71875, 0.09375, 0.59375, 0.96875, 0.46875, 0.84375, 0.34375
c_three:  .float 3.0
c_eight:  .float 8.0
c_small:  .float 0.02
c_2p5:    .float 2.5
c_1p2:    .float 1.2
c_0p7:    .float 0.7
c_0p3:    .float 0.3
c_0p35:   .float 0.35
c_0p55:   .float 0.55
c_filt:   .float 0.28             # filter ends here
c_paper:  .float 0.92             # paper ends here, then ash
c_ashend: .float 0.95             # then the ember
c_rs2:    .float 0.7071

# strings
s_init:   .byte 27
          .ascii "[2J"
          .byte 27
          .asciiz "[?25l"
s_clear:  .byte 27
          .asciiz "[2J"
s_home:   .byte 27
          .asciiz "[H"
s_fgpre:  .byte 27
          .asciiz "[38;2;"
s_bgpre:  .byte 27
          .asciiz "[48;2;"
s_rowend: .byte 27
          .asciiz "[0m\r\n"
s_reset:  .byte 27
          .asciiz "[0m"
s_eolk:   .byte 27
          .asciiz "[K\r\n"
s_endk:   .byte 27
          .ascii "[K"
          .byte 27
          .asciiz "[J"
s_barfull: .byte 27
          .asciiz "[41m"
s_barempty: .byte 27
          .asciiz "[100m"
s_bye:    .byte 27
          .ascii "[0m"
          .byte 27
          .ascii "[2J"
          .byte 27
          .ascii "[H"
          .byte 27
          .asciiz "[?25h"
s_over_pos: .byte 27
          .ascii "[13;20H"
          .byte 27
          .asciiz "[41;97;1m"
s_over_pos2: .byte 27
          .ascii "[14;20H"
          .byte 27
          .asciiz "[41;97m"
s_over_txt:  .asciiz "                G A M E   O V E R               "
s_over_veg:  .asciiz "   Death by vegetables. Press any key to quit.  "
s_over_wd:   .asciiz "   Nicotine withdrawal. Press any key to quit.  "

s_hp:     .asciiz " HEALTH "
s_hp2:    .asciiz "/100    Cigarettes smoked: "
s_hp3:    .asciiz "    Vegetables eaten: "
s_ctrl:   .asciiz " WASD move  J/L turn  I/K look  F smoke/eat  -/= resolution  Q quit"

msg_none:  .asciiz ""
msg_start: .asciiz "Find cigarettes (white sticks). Avoid vegetables (purple)."
msg_cig:   .asciiz "You smoked a cigarette.  +25 health"
msg_veg:   .asciiz "Ugh! You ate a vegetable.  -20 health"
msg_crave: .asciiz "You are craving a smoke...  -1 health"
msg_far:   .asciiz "No item in reach."

.text
.globl main

# checks if the hit point is close to the edge of a block face (for outlines)
.macro EDGE(%d, %e)
    mul.s     $f15, $f12, %d
    add.s     $f15, $f15, %e
    floor.w.s $f19, $f15
    cvt.s.w   $f19, $f19
    sub.s     $f15, $f15, $f19
    sub.s     $f15, $f15, $f13
    abs.s     $f15, $f15
    c.lt.s    $f6, $f15
    bc1t      is_edge
.end_macro

# copy a string into the output buffer
.macro EMIT(%src)
emit_loop:
    lbu   $t3, 0(%src)
    beqz  $t3, emit_done
    sb    $t3, 0($s2)
    addi  %src, %src, 1
    addi  $s2, $s2, 1
    j     emit_loop
emit_done:
.end_macro

# macros to cut down on repeated code
# PUSHn/POPn save and restore $ra and n $s registers, POPn also returns
.macro PUSH0
    addi  $sp, $sp, -4
    sw    $ra, 0($sp)
.end_macro
.macro POP0
    lw    $ra, 0($sp)
    addi  $sp, $sp, 4
    jr    $ra
.end_macro
.macro PUSH3
    addi  $sp, $sp, -16
    sw    $ra, 0($sp)
    sw    $s0, 4($sp)
    sw    $s1, 8($sp)
    sw    $s2, 12($sp)
.end_macro
.macro POP3
    lw    $ra, 0($sp)
    lw    $s0, 4($sp)
    lw    $s1, 8($sp)
    lw    $s2, 12($sp)
    addi  $sp, $sp, 16
    jr    $ra
.end_macro
.macro PUSH4
    addi  $sp, $sp, -20
    sw    $ra, 0($sp)
    sw    $s0, 4($sp)
    sw    $s1, 8($sp)
    sw    $s2, 12($sp)
    sw    $s3, 16($sp)
.end_macro
.macro POP4
    lw    $ra, 0($sp)
    lw    $s0, 4($sp)
    lw    $s1, 8($sp)
    lw    $s2, 12($sp)
    lw    $s3, 16($sp)
    addi  $sp, $sp, 20
    jr    $ra
.end_macro
.macro KEY(%c, %lbl)               # if key == c goto lbl
    li    $t0, %c
    beq   $v0, $t0, %lbl
.end_macro
.macro ARROW(%c, %key)             # arrow key letter -> game key
    li    $t0, %c
    li    $t1, %key
    beq   $v0, $t0, rk_map
.end_macro
.macro MSG(%m)                     # set the message line
    la    $t0, %m
    sw    $t0, msgp
.end_macro
.macro SCREEN(%w, %h, %t)          # current screen width/height
    lw    %t, res_lvl
    sll   %t, %t, 2
    lw    %w, res_w(%t)
    lw    %h, res_h(%t)
.end_macro
.macro XY(%x, %y)                  # x,y into $a0,$a1
    move  $a0, %x
    move  $a1, %y
.end_macro
.macro FLOORI(%r, %f)              # float to int, rounding down
    floor.w.s %f, %f
    mfc1  %r, %f
.end_macro
.macro CLAMP0(%r)                  # if < 0 make it 0
    bgez  %r, ok
    li    %r, 0
ok:
.end_macro
.macro CLAMPHI(%r, %n, %t)         # keep it under n
    addi  %t, %n, -1
    ble   %r, %t, ok
    move  %r, %t
ok:
.end_macro
.macro PUTC(%c, %t)                # add one char to the output
    li    %t, %c
    sb    %t, 0($s2)
    addi  $s2, $s2, 1
.end_macro
.macro EMITID(%id, %tab)           # add a color code to the output
    sll   $t2, %id, 4
    sll   $t3, %id, 3
    addu  $t2, $t2, $t3
    la    $t3, %tab
    addu  $t2, $t2, $t3
    EMIT($t2)
.end_macro
# raycaster macros
.macro AXIS(%ray, %d, %inv, %td, %tm, %step, %pos, %neg, %fp, %fn)
    mov.s %d, %ray                 # avoid dividing by 0
    abs.s $f15, %d
    c.lt.s $f15, $f14
    bc1f  ok
    mov.s %d, $f14
ok:
    div.s %inv, $f31, %d
    abs.s %td, %inv                # distance between grid lines on this axis
    mfc1  $t7, %d
    bltz  $t7, back
    li    %step, %pos
    mul.s %tm, %fp, %td            # distance to the first grid line
    j     done
back:
    li    %step, %neg
    mul.s %tm, %fn, %td
done:
.end_macro
.macro FRAC(%e, %cell, %fr, %inv)  # split eye position into cell + fraction
    floor.w.s $f9, %e
    mfc1  %cell, $f9
    cvt.s.w $f9, $f9
    sub.s %fr, %e, $f9
    sub.s %inv, $f31, %fr
.end_macro
.macro SORT2                       # make sure $f9 <= $f10
    c.lt.s $f9, $f10
    bc1t  sorted
    mov.s $f11, $f9
    mov.s $f9, $f10
    mov.s $f10, $f11
sorted:
.end_macro
# animation macros, $t1 points at one of the ac_ tables
.macro REL(%off, %scale, %base, %dst)   # table value * scale + base
    l.s   $f4, %off($t1)
    mul.s $f4, $f4, %scale
    add.s $f4, $f4, %base
    s.s   $f4, %dst
.end_macro
.macro SCALED(%off, %scale, %dst)       # table value * scale
    l.s   $f4, %off($t1)
    mul.s $f4, $f4, %scale
    s.s   $f4, %dst
.end_macro
.macro POSE(%a, %b, %scale, %dst)  # cigarette position for the current lift amount
    l.s   $f4, %a($t0)
    l.s   $f5, %b($t0)
    mul.s $f5, $f5, $f1
    add.s $f4, $f4, $f5
    mul.s $f4, $f4, %scale
    s.s   $f4, %dst
.end_macro

main:
    # random seed from the clock
    li    $v0, 30
    syscall
    move  $a1, $a0
    li    $a0, 0
    li    $v0, 40
    syscall

    jal   init_world
    jal   gen_world
    jal   build_colors

    # start in the middle of the map on top of the ground
    li    $a0, 16
    li    $a1, 16
    jal   column_top
    addi  $v0, $v0, 1
    sw    $v0, feet

    li    $s0, N_CIGS
spawn_c:
    li    $a0, B_CIG
    jal   spawn_item
    addi  $s0, $s0, -1
    bgtz  $s0, spawn_c
    li    $s0, N_VEGS
spawn_v:
    li    $a0, B_VEG
    jal   spawn_item
    addi  $s0, $s0, -1
    bgtz  $s0, spawn_v

    li    $v0, 4
    la    $a0, s_init
    syscall

# main loop. MARS only draws ~3 frames a second but holding a key sends ~30,
# so we handle whatever keys are waiting (max 2), throw out extra repeats,
# then draw once. otherwise frames pile up and the game lags way behind.
game_loop:
    jal   render
    sw    $zero, dirty
    sw    $zero, batch_n
    lw    $t0, anim_pending
    beqz  $t0, gl_noanim
    sw    $zero, anim_pending
    jal   anim_play
gl_noanim:
    MSG(msg_none)
input_loop:
    lw    $t0, health
    blez  $t0, game_over

    jal   read_key
    bltz  $v0, quit
    sw    $v0, last_key
    lw    $t0, batch_n
    addi  $t0, $t0, 1
    sw    $t0, batch_n

    KEY('w', k_fwd)
    KEY('s', k_back)
    KEY('a', k_left)
    KEY('d', k_right)
    KEY('j', k_turnl)
    KEY('l', k_turnr)
    KEY('i', k_up)
    KEY('k', k_down)
    KEY('f', k_use)
    KEY('-', k_resdn)
    KEY('=', k_resup)
    KEY('+', k_resup)
    KEY('q', quit)
    j     key_nop

key_done:                          # something changed
    li    $t0, 1
    sw    $t0, dirty
key_nop:                           # any more keys waiting?
    lw    $t0, kb_pos
    lw    $t1, kb_len
    bge   $t0, $t1, kn_draw
    lw    $t2, batch_n
    li    $t3, KEYS_PER_FRAME
    blt   $t2, $t3, input_loop
    # already did 2 keys, skip repeats of the same key
    lbu   $t2, keybuf($t0)
    li    $t3, 27                  # arrow keys are 3 bytes, make sure they're all here
    bne   $t2, $t3, kn_peek
    addi  $t2, $t0, 3
    bgt   $t2, $t1, kn_draw
kn_peek:
    move  $s0, $t0
    jal   read_key
    lw    $t0, last_key
    beq   $v0, $t0, key_nop        # same key, skip it
    sw    $s0, kb_pos              # different key, save it for next frame
kn_draw:
    lw    $t0, dirty
    bnez  $t0, game_loop
    j     input_loop

# forward is (cos, sin), right is (sin, -cos)
k_fwd:
    jal   load_dir             # $f8, $f9 = direction * step
    mov.s $f0, $f8
    mov.s $f1, $f9
    j     k_move
k_back:
    jal   load_dir
    neg.s $f0, $f8
    neg.s $f1, $f9
    j     k_move
k_left:
    jal   load_dir
    neg.s $f0, $f9
    mov.s $f1, $f8
    j     k_move
k_right:
    jal   load_dir
    mov.s $f0, $f9
    neg.s $f1, $f8
k_move:
    jal   do_move
    j     key_done
k_turnl:
    lw    $t0, yaw
    addi  $t0, $t0, 1
    andi  $t0, $t0, 31
    sw    $t0, yaw
    j     key_done
k_turnr:
    lw    $t0, yaw
    addi  $t0, $t0, -1
    andi  $t0, $t0, 31
    sw    $t0, yaw
    j     key_done
k_up:
    lw    $t0, pitch
    li    $t1, 4
    bge   $t0, $t1, key_nop
    addi  $t0, $t0, 1
    sw    $t0, pitch
    j     key_done
k_down:
    lw    $t0, pitch
    li    $t1, -4
    ble   $t0, $t1, key_nop
    addi  $t0, $t0, -1
    sw    $t0, pitch
    j     key_done
k_use:
    jal   do_use
    j     key_done
k_resdn:
    lw    $t0, res_lvl
    blez  $t0, key_nop
    addi  $t0, $t0, -1
    j     k_res_set
k_resup:
    lw    $t0, res_lvl
    li    $t1, RES_MAX
    bge   $t0, $t1, key_nop
    addi  $t0, $t0, 1
k_res_set:
    sw    $t0, res_lvl
    li    $v0, 4
    la    $a0, s_clear
    syscall
    j     key_done

game_over:
    la    $s2, fbuf
    la    $a1, s_over_pos
    jal   put_str
    la    $a1, s_over_txt
    jal   put_str
    la    $a1, s_over_pos2
    jal   put_str
    la    $a1, s_over_wd
    lw    $t0, cause
    beqz  $t0, go_msg
    la    $a1, s_over_veg
go_msg:
    jal   put_str
    la    $a1, s_reset
    jal   put_str
    sb    $zero, 0($s2)
    li    $v0, 4
    la    $a0, fbuf
    syscall
    jal   read_key
quit:
    li    $v0, 4
    la    $a0, s_bye
    syscall
    li    $v0, 10
    syscall

# load_dir: direction you're facing times the step size
load_dir:
    lw    $t0, yaw
    sll   $t0, $t0, 2
    l.s   $f8, cos_yaw($t0)
    l.s   $f9, sin_yaw($t0)
    l.s   $f10, c_step
    mul.s $f8, $f8, $f10
    mul.s $f9, $f9, $f10
    jr    $ra

# read_key: returns the key in lowercase (-1 at end of input), arrows become w/s/j/l
read_key:
    PUSH0
    jal   read_byte
    bltz  $v0, rk_done
    li    $t0, 27
    bne   $v0, $t0, rk_lower
    jal   read_byte            # skip the '['
    bltz  $v0, rk_done
    jal   read_byte
    bltz  $v0, rk_done
    ARROW('A', 'w')
    ARROW('B', 's')
    ARROW('C', 'l')
    ARROW('D', 'j')
    li    $v0, 0
    j     rk_done
rk_map:
    move  $v0, $t1
    j     rk_done
rk_lower:
    li    $t0, 'A'
    blt   $v0, $t0, rk_done
    li    $t0, 'Z'
    bgt   $v0, $t0, rk_done
    addi  $v0, $v0, 32
rk_done:
    POP0

# read_byte: reads up to 64 bytes at once so we get every key that's waiting
read_byte:
    lw    $t0, kb_pos
    lw    $t1, kb_len
    blt   $t0, $t1, rb_have
    li    $v0, 14
    li    $a0, 0
    la    $a1, keybuf
    li    $a2, 64
    syscall
    blez  $v0, rb_eof
    sw    $v0, kb_len
    li    $t0, 0
rb_have:
    lbu   $v0, keybuf($t0)
    addi  $t0, $t0, 1
    sw    $t0, kb_pos
    jr    $ra
rb_eof:
    li    $v0, -1
    jr    $ra

# rand: random number from 0 to $a1-1
rand:
    li    $a0, 0
    li    $v0, 42
    syscall
    move  $v0, $a0
    jr    $ra

# block_addr: x,y,z in $a0-$a2 -> address
# get_block: same but returns the block type
# solid_at: same but returns 1 if you can't walk through it
block_addr:
    sll   $v0, $a2, 12
    addi  $t9, $a1, 1
    sll   $t9, $t9, 6
    or    $v0, $v0, $t9
    addi  $t9, $a0, 1
    or    $v0, $v0, $t9
    la    $t9, world
    addu  $v0, $v0, $t9
    jr    $ra

get_block:
    bltz  $a2, gb_stone
    li    $t9, 16
    bge   $a2, $t9, gb_sent
    li    $t9, 32
    bgeu  $a0, $t9, gb_stone
    bgeu  $a1, $t9, gb_stone
    sll   $v0, $a2, 12
    addi  $t9, $a1, 1
    sll   $t9, $t9, 6
    or    $v0, $v0, $t9
    addi  $t9, $a0, 1
    or    $v0, $v0, $t9
    lbu   $v0, world($v0)
    jr    $ra
gb_stone:
    li    $v0, B_STONE
    jr    $ra
gb_sent:
    li    $v0, SENTINEL
    jr    $ra

solid_at:
    PUSH0
    jal   get_block
    beqz  $v0, sa_no
    li    $t9, B_CIG
    beq   $v0, $t9, sa_no
    li    $t9, B_VEG
    beq   $v0, $t9, sa_no
    li    $v0, 1
    j     sa_done
sa_no:
    li    $v0, 0
sa_done:
    POP0

# column_top: highest block in column x,y
column_top:
    addi  $t2, $a1, 1
    sll   $t2, $t2, 6
    addi  $t3, $a0, 1
    or    $t2, $t2, $t3
    li    $t0, MAX_BUILD
ct_loop:
    sll   $t1, $t0, 12
    or    $t1, $t1, $t2
    lbu   $t1, world($t1)
    bnez  $t1, ct_done
    addi  $t0, $t0, -1
    bgtz  $t0, ct_loop
ct_done:
    move  $v0, $t0
    jr    $ra

# init_world: fill with 255 then clear out the playable area
init_world:
    la    $t0, world
    li    $t1, 16384               # 65536 bytes / 4
    li    $t2, -1
iw_fill:
    sw    $t2, 0($t0)
    addi  $t0, $t0, 4
    addi  $t1, $t1, -1
    bgtz  $t1, iw_fill
    li    $t3, 0                   # z
iw_z:
    li    $t4, 1                   # y
iw_y:
    sll   $t0, $t3, 12
    sll   $t1, $t4, 6
    or    $t0, $t0, $t1
    la    $t1, world+1
    addu  $t0, $t0, $t1
    li    $t5, 32
iw_x:
    sb    $zero, 0($t0)
    addi  $t0, $t0, 1
    addi  $t5, $t5, -1
    bgtz  $t5, iw_x
    addi  $t4, $t4, 1
    li    $t1, 32
    ble   $t4, $t1, iw_y
    addi  $t3, $t3, 1
    li    $t1, MAX_BUILD
    ble   $t3, $t1, iw_z
    jr    $ra

# gen_world: random hills (smoothed between a 5x5 grid of heights) and trees
gen_world:
    PUSH4

    # random heights 2-8
    li    $s0, 0
gw_ctrl:
    li    $a1, 7
    jal   rand
    addi  $v0, $v0, 2
    sll   $t0, $s0, 2
    sw    $v0, ctrl($t0)
    addi  $s0, $s0, 1
    li    $t0, 25
    blt   $s0, $t0, gw_ctrl

    li    $s1, 0                  # y
gw_y:
    li    $s0, 0                  # x
gw_x:
    srl   $t0, $s0, 3             # which grid square
    andi  $t1, $s0, 7             # how far into it
    srl   $t2, $s1, 3
    andi  $t3, $s1, 7
    li    $t4, 5
    mul   $t5, $t2, $t4
    addu  $t5, $t5, $t0
    sll   $t5, $t5, 2
    lw    $t6, ctrl($t5)          # the 4 corner heights
    lw    $t7, ctrl+4($t5)
    lw    $t8, ctrl+20($t5)
    lw    $t9, ctrl+24($t5)
    li    $t4, 8
    sub   $a0, $t4, $t1
    sub   $a1, $t4, $t3
    mul   $t6, $t6, $a0
    mul   $t6, $t6, $a1
    mul   $t7, $t7, $t1
    mul   $t7, $t7, $a1
    mul   $t8, $t8, $a0
    mul   $t8, $t8, $t3
    mul   $t9, $t9, $t1
    mul   $t9, $t9, $t3
    addu  $t6, $t6, $t7
    addu  $t6, $t6, $t8
    addu  $t6, $t6, $t9
    sra   $s2, $t6, 6             # height here

    li    $s3, 0                  # z
gw_z:
    li    $t0, B_GRASS
    beq   $s3, $s2, gw_put
    li    $t0, B_DIRT
    addi  $t1, $s2, -2
    bge   $s3, $t1, gw_put
    li    $t0, B_STONE
gw_put:
    sll   $t1, $s3, 12
    addi  $t2, $s1, 1
    sll   $t2, $t2, 6
    or    $t1, $t1, $t2
    addi  $t2, $s0, 1
    or    $t1, $t1, $t2
    sb    $t0, world($t1)
    addi  $s3, $s3, 1
    ble   $s3, $s2, gw_z

    addi  $s0, $s0, 1
    li    $t0, 32
    blt   $s0, $t0, gw_x
    addi  $s1, $s1, 1
    blt   $s1, $t0, gw_y

    # trees
    li    $s3, N_TREES
gw_tree:
    li    $a1, 28
    jal   rand
    addi  $s0, $v0, 2             # random spot, not right at the edge
    li    $a1, 28
    jal   rand
    addi  $s1, $v0, 2
    # no trees on top of the player
    addi  $t0, $s0, -16
    abs   $t0, $t0
    addi  $t1, $s1, -16
    abs   $t1, $t1
    li    $t2, 2
    bgt   $t0, $t2, gw_tok
    ble   $t1, $t2, gw_tnext
gw_tok:
    XY($s0, $s1)
    jal   column_top
    move  $s2, $v0                # ground height
    XY($s0, $s1)
    move  $a2, $s2
    jal   get_block
    li    $t0, B_GRASS
    bne   $v0, $t0, gw_tnext
    # trunk is 3 blocks tall
    li    $t3, 1
gw_trunk:
    addu  $a2, $s2, $t3
    XY($s0, $s1)
    jal   block_addr
    li    $t0, B_WOOD
    sb    $t0, 0($v0)
    addi  $t3, $t3, 1
    li    $t0, 3
    ble   $t3, $t0, gw_trunk
    # leaves
    li    $t4, -1
gw_ly:
    li    $t5, -1
gw_lx:
    li    $t6, 3
gw_lz:
    addu  $a0, $s0, $t5
    addu  $a1, $s1, $t4
    addu  $a2, $s2, $t6
    jal   block_addr
    lbu   $t0, 0($v0)
    bnez  $t0, gw_lskip
    li    $t0, B_LEAF
    sb    $t0, 0($v0)
gw_lskip:
    addi  $t6, $t6, 1
    li    $t0, 4
    ble   $t6, $t0, gw_lz
    addi  $t5, $t5, 1
    li    $t0, 1
    ble   $t5, $t0, gw_lx
    addi  $t4, $t4, 1
    ble   $t4, $t0, gw_ly
    XY($s0, $s1)
    addi  $a2, $s2, 5
    jal   block_addr
    li    $t0, B_LEAF
    sb    $t0, 0($v0)
gw_tnext:
    addi  $s3, $s3, -1
    bgtz  $s3, gw_tree

    POP4

# build_colors: make the color code string for every color id ahead of time
build_colors:
    PUSH3
    li    $s0, 0
bc_loop:
    li    $t0, SKY_BASE
    bge   $s0, $t0, bc_sky
    srl   $t1, $s0, 3              # block colors fade into the fog color
    sll   $t1, $t1, 2
    lw    $t2, rgb_tab($t1)
    lw    $t4, c_horizon
    andi  $t3, $s0, 7
    li    $t5, FOGN
    j     bc_blend
bc_sky:
    li    $t0, ID_CROSS
    bge   $s0, $t0, bc_special
    lw    $t2, c_horizon           # sky goes from the horizon color to the top color
    lw    $t4, c_zenith
    addi  $t3, $s0, -SKY_BASE
    li    $t5, 7
    j     bc_blend
bc_special:
    addi  $t0, $s0, -ID_CROSS
    sll   $t0, $t0, 2
    lw    $s1, special_rgb($t0)
    j     bc_write
bc_blend:
    # blend each channel
    li    $s1, 0
    li    $t6, 16
bc_chan:
    srlv  $a0, $t2, $t6
    andi  $a0, $a0, 255
    srlv  $a1, $t4, $t6
    andi  $a1, $a1, 255
    sub   $a1, $a1, $a0
    mul   $a1, $a1, $t3
    div   $a1, $t5
    mflo  $a1
    add   $a0, $a0, $a1
    sllv  $a0, $a0, $t6
    or    $s1, $s1, $a0
    addi  $t6, $t6, -8
    bgez  $t6, bc_chan
bc_write:
    li    $t0, SLOT_SZ
    mul   $t0, $s0, $t0
    la    $s2, fgtab
    addu  $s2, $s2, $t0
    la    $a1, s_fgpre
    jal   put_str
    jal   put_rgb
    li    $t0, SLOT_SZ
    mul   $t0, $s0, $t0
    la    $s2, bgtab
    addu  $s2, $s2, $t0
    la    $a1, s_bgpre
    jal   put_str
    jal   put_rgb
    addi  $s0, $s0, 1
    li    $t0, N_IDS
    blt   $s0, $t0, bc_loop
    POP3

# put_rgb: writes "r;g;bm" for the color in $s1
put_rgb:
    addi  $sp, $sp, -4
    sw    $ra, 0($sp)
    srl   $a0, $s1, 16
    andi  $a0, $a0, 255
    jal   put_uint
    PUTC(';', $t0)
    srl   $a0, $s1, 8
    andi  $a0, $a0, 255
    jal   put_uint
    PUTC(';', $t0)
    andi  $a0, $s1, 255
    jal   put_uint
    li    $t0, 'm'
    sb    $t0, 0($s2)
    sb    $zero, 1($s2)
    POP0

# spawn_item: put an item (type in $a0) somewhere random on the ground
spawn_item:
    PUSH4
    move  $s3, $a0
si_try:
    li    $a1, 30
    jal   rand
    addi  $s0, $v0, 1
    li    $a1, 30
    jal   rand
    addi  $s1, $v0, 1
    # not right where the player is
    l.s   $f0, px
    FLOORI($t0, $f0)
    l.s   $f0, py
    FLOORI($t1, $f0)
    bne   $t0, $s0, si_ok
    beq   $t1, $s1, si_try
si_ok:
    XY($s0, $s1)
    jal   column_top
    move  $s2, $v0
    li    $t0, MAX_BUILD
    bge   $s2, $t0, si_try
    XY($s0, $s1)
    move  $a2, $s2
    jal   get_block
    li    $t0, B_GRASS             # only on grass/dirt/stone
    beq   $v0, $t0, si_put
    li    $t0, B_DIRT
    beq   $v0, $t0, si_put
    li    $t0, B_STONE
    beq   $v0, $t0, si_put
    j     si_try
si_put:
    XY($s0, $s1)
    addi  $a2, $s2, 1
    jal   block_addr
    sb    $s3, 0($v0)
    POP4

# consume: if $a0 points at an item, use it up and spawn a new one somewhere
consume:
    PUSH0
    lbu   $t0, 0($a0)
    li    $t1, B_CIG
    beq   $t0, $t1, cs_cig
    li    $t1, B_VEG
    beq   $t0, $t1, cs_veg
    j     cs_done
cs_cig:
    sb    $zero, 0($a0)
    lw    $t0, health
    addi  $t0, $t0, HP_CIG
    li    $t1, HP_MAX
    ble   $t0, $t1, cs_c1
    move  $t0, $t1
cs_c1:
    sw    $t0, health
    lw    $t0, cigs
    addi  $t0, $t0, 1
    sw    $t0, cigs
    MSG(msg_cig)
    li    $t0, 1
    sw    $t0, anim_pending        # start the smoking animation
    li    $a0, B_CIG
    jal   spawn_item
    j     cs_done
cs_veg:
    sb    $zero, 0($a0)
    lw    $t0, health
    addi  $t0, $t0, -HP_VEG
    CLAMP0($t0)
    sw    $t0, health
    li    $t0, 1
    sw    $t0, cause
    lw    $t0, vegs
    addi  $t0, $t0, 1
    sw    $t0, vegs
    MSG(msg_veg)
    li    $a0, B_VEG
    jal   spawn_item
cs_done:
    POP0

# do_move: try to move, if blocked try sliding along x or y
do_move:
    addi  $sp, $sp, -12
    sw    $ra, 0($sp)
    s.s   $f0, 4($sp)
    s.s   $f1, 8($sp)
    jal   try_move
    bnez  $v0, dm_moved
    l.s   $f0, 4($sp)              # try just x
    mtc1  $zero, $f1
    jal   try_move
    bnez  $v0, dm_moved
    mtc1  $zero, $f0               # try just y
    l.s   $f1, 8($sp)
    jal   try_move
    beqz  $v0, dm_done
dm_moved:
    lw    $t0, steps
    addi  $t0, $t0, 1
    sw    $t0, steps
    li    $t1, CRAVE_STEPS
    rem   $t0, $t0, $t1
    bnez  $t0, dm_done
    lw    $t0, health
    addi  $t0, $t0, -1
    sw    $t0, health
    sw    $zero, cause
    lw    $t0, msgp
    lbu   $t0, 0($t0)
    bnez  $t0, dm_done             # don't cover up the pickup message
    MSG(msg_crave)
dm_done:
    lw    $ra, 0($sp)
    addi  $sp, $sp, 12
    jr    $ra

# try_move: returns 1 if it worked
try_move:
    PUSH3
    l.s   $f2, px
    add.s $f2, $f2, $f0
    l.s   $f3, py
    add.s $f3, $f3, $f1
    l.s   $f4, c_minb
    l.s   $f5, c_maxb
    c.lt.s $f2, $f4
    bc1t  tm_fail
    c.lt.s $f5, $f2
    bc1t  tm_fail
    c.lt.s $f3, $f4
    bc1t  tm_fail
    c.lt.s $f5, $f3
    bc1t  tm_fail
    floor.w.s $f6, $f2
    mfc1  $s0, $f6
    floor.w.s $f6, $f3
    mfc1  $s1, $f6
    lw    $s2, feet

    XY($s0, $s1)
    move  $a2, $s2
    jal   solid_at
    beqz  $v0, tm_head
    # blocked, see if we can step up
    addi  $t0, $s2, 1
    li    $t1, MAX_FEET
    bgt   $t0, $t1, tm_fail
    XY($s0, $s1)
    addi  $a2, $s2, 1
    jal   solid_at
    bnez  $v0, tm_fail
    XY($s0, $s1)
    addi  $a2, $s2, 2
    jal   solid_at
    bnez  $v0, tm_fail
    addi  $s2, $s2, 1
    j     tm_ok
tm_head:
    XY($s0, $s1)
    addi  $a2, $s2, 1
    jal   solid_at
    bnez  $v0, tm_fail
tm_ok:
    s.s   $f2, px
    s.s   $f3, py
    sw    $s2, feet
    jal   settle
    li    $v0, 1
    j     tm_ret
tm_fail:
    li    $v0, 0
tm_ret:
    POP3

# settle: fall if nothing is below us, then pick up items we're standing in
settle:
    PUSH3
    l.s   $f6, px
    FLOORI($s0, $f6)
    l.s   $f6, py
    FLOORI($s1, $f6)
    lw    $s2, feet
st_fall:
    li    $t0, 1
    ble   $s2, $t0, st_pick
    XY($s0, $s1)
    addi  $a2, $s2, -1
    jal   solid_at
    bnez  $v0, st_pick
    addi  $s2, $s2, -1
    j     st_fall
st_pick:
    sw    $s2, feet
    XY($s0, $s1)
    move  $a2, $s2
    jal   block_addr
    move  $a0, $v0
    jal   consume
    XY($s0, $s1)
    addi  $a2, $s2, 1
    jal   block_addr
    move  $a0, $v0
    jal   consume
    POP3

# do_use: F key, use the item you're looking at
do_use:
    PUSH0
    lw    $a0, tgt_addr
    bnez  $a0, du_item
    MSG(msg_far)
    j     du_done
du_item:
    jal   consume
du_done:
    POP0

# put_str: copy string $a1 into the output
# put_uint: write the number in $a0 into the output
put_str:
    lbu   $t7, 0($a1)
    beqz  $t7, ps_done
    sb    $t7, 0($s2)
    addi  $a1, $a1, 1
    addi  $s2, $s2, 1
    j     put_str
ps_done:
    jr    $ra

put_uint:
    la    $t9, numtmp+15
    sb    $zero, 0($t9)
    move  $t8, $a0
    li    $t7, 10
pu_loop:
    divu  $t8, $t7
    mfhi  $t6
    mflo  $t8
    addi  $t6, $t6, '0'
    addi  $t9, $t9, -1
    sb    $t6, 0($t9)
    bnez  $t8, pu_loop
    move  $a1, $t9
    j     put_str

# cast: shoots one ray through the grid and returns the color id
# in: $f16-$f18 ray direction
# out: $v0 color id, $v1 block address (0 = sky), $f12 distance
# render sets up the eye position etc in $f14-$f31 and $s4 before calling
# this, so don't touch those
cast:
    # set up the stepping for x, y and z
    AXIS($f16, $f0, $f3, $f6, $f9,  $t3, 1,  -1,  $f26, $f23)
    AXIS($f17, $f1, $f4, $f7, $f10, $t4, YS, -YS, $f27, $f24)
    AXIS($f18, $f2, $f5, $f8, $f11, $t5, ZS, -ZS, $f28, $f25)
    move  $t0, $s4

    # keep stepping to the next grid line until we hit something (DDA)
dda:
    c.lt.s $f9, $f10
    bc1f  dda_yz
    c.lt.s $f9, $f11
    bc1f  dda_z
    addu  $t0, $t0, $t3
    add.s $f9, $f9, $f6
    lbu   $t8, 0($t0)
    beqz  $t8, dda
    li    $t6, 0
    sub.s $f12, $f9, $f6
    j     hit
dda_yz:
    c.lt.s $f10, $f11
    bc1f  dda_z
    addu  $t0, $t0, $t4
    add.s $f10, $f10, $f7
    lbu   $t8, 0($t0)
    beqz  $t8, dda
    li    $t6, 1
    sub.s $f12, $f10, $f7
    j     hit
dda_z:
    addu  $t0, $t0, $t5
    add.s $f11, $f11, $f8
    lbu   $t8, 0($t0)
    beqz  $t8, dda
    li    $t6, 2
    sub.s $f12, $f11, $f8

hit:
    li    $t7, SENTINEL
    beq   $t8, $t7, miss
    l.s   $f15, c_fogend
    c.lt.s $f15, $f12
    bc1t  miss
    li    $t7, B_CIG                # cigarette or vegetable
    bge   $t8, $t7, hit_item

    # normal block
hit_block:
    li    $t9, 0                   # top face
    li    $t7, 2
    beq   $t6, $t7, hb_grass
    addi  $t9, $t6, 1              # side faces
    # grass sides are dirt except near the top
    li    $t7, B_GRASS
    bne   $t8, $t7, hb_grass
    mul.s $f15, $f12, $f2
    add.s $f15, $f15, $f22
    floor.w.s $f19, $f15
    cvt.s.w $f19, $f19
    sub.s $f15, $f15, $f19
    l.s   $f19, c_grass
    c.lt.s $f15, $f19
    bc1f  hb_grass
    li    $t8, B_DIRT
hb_grass:
    l.s   $f15, c_edgemax
    c.lt.s $f15, $f12
    bc1t  hb_fog
    l.s   $f13, c_half
    l.s   $f6, c_edge
    li    $t7, 1
    beqz  $t6, edge_yz
    beq   $t6, $t7, edge_xz
    EDGE($f0, $f20)
    EDGE($f1, $f21)
    j     hb_fog
edge_yz:
    EDGE($f1, $f21)
    EDGE($f2, $f22)
    j     hb_fog
edge_xz:
    EDGE($f0, $f20)
    EDGE($f2, $f22)
    j     hb_fog
is_edge:
    li    $t9, 3                   # edge of a block, use the dark color

    # pick the color with fog
hb_fog:
    sll   $t7, $t8, 2
    addu  $t7, $t7, $t9
    sll   $t7, $t7, 3
    l.s   $f15, c_fogstart
    sub.s $f15, $f12, $f15
    mtc1  $zero, $f19
    c.lt.s $f15, $f19
    bc1t  hf_done
    l.s   $f19, c_fogscale
    mul.s $f15, $f15, $f19
    FLOORI($t9, $f15)
    li    $a0, 7
    ble   $t9, $a0, hf_add
    move  $t9, $a0
hf_add:
    addu  $t7, $t7, $t9
hf_done:
    move  $v0, $t7
    move  $v1, $t0
    jr    $ra

    # items are smaller than a block so check the ray against their box
hit_item:
    la    $t7, dda_save
    s.s   $f6, 0($t7)
    s.s   $f7, 4($t7)
    s.s   $f8, 8($t7)
    s.s   $f9, 12($t7)
    s.s   $f10, 16($t7)
    s.s   $f11, 20($t7)
    la    $t7, world               # get x,y,z back from the address
    subu  $t7, $t0, $t7
    andi  $a0, $t7, 63
    addi  $a0, $a0, -1
    srl   $a1, $t7, 6
    andi  $a1, $a1, 63
    addi  $a1, $a1, -1
    srl   $a3, $t7, 12
    addi  $a2, $t8, -B_CIG
    sll   $a2, $a2, 2
    l.s   $f6, item_lo($a2)
    l.s   $f7, item_hi($a2)
    l.s   $f8, item_h($a2)
    # x
    mtc1  $a0, $f15
    cvt.s.w $f15, $f15
    sub.s $f15, $f15, $f20
    add.s $f9, $f15, $f6
    mul.s $f9, $f9, $f3
    add.s $f10, $f15, $f7
    mul.s $f10, $f10, $f3
    SORT2
    mov.s $f12, $f9
    mov.s $f13, $f10
    li    $t6, 0
    # y
    mtc1  $a1, $f15
    cvt.s.w $f15, $f15
    sub.s $f15, $f15, $f21
    add.s $f9, $f15, $f6
    mul.s $f9, $f9, $f4
    add.s $f10, $f15, $f7
    mul.s $f10, $f10, $f4
    SORT2
    c.lt.s $f12, $f9
    bc1f  iy_n
    mov.s $f12, $f9
    li    $t6, 1
iy_n:
    c.lt.s $f10, $f13
    bc1f  iy_f
    mov.s $f13, $f10
iy_f:
    # z, box sits on the floor
    mtc1  $a3, $f15
    cvt.s.w $f15, $f15
    sub.s $f15, $f15, $f22
    mul.s $f9, $f15, $f5
    add.s $f10, $f15, $f8
    mul.s $f10, $f10, $f5
    SORT2
    c.lt.s $f12, $f9
    bc1f  iz_n
    mov.s $f12, $f9
    li    $t6, 2
iz_n:
    c.lt.s $f10, $f13
    bc1f  iz_f
    mov.s $f13, $f10
iz_f:
    c.lt.s $f13, $f12
    bc1t  item_miss
    # which part got hit
    li    $t9, 0
    li    $t7, 2
    beq   $t6, $t7, hb_fog
    mul.s $f15, $f12, $f2
    add.s $f15, $f15, $f22
    mtc1  $a3, $f19
    cvt.s.w $f19, $f19
    sub.s $f15, $f15, $f19
    l.s   $f19, item_tip($a2)
    li    $t9, 3
    c.lt.s $f19, $f15
    bc1t  hb_fog
    addi  $t9, $t6, 1
    j     hb_fog
item_miss:
    la    $t7, dda_save
    l.s   $f6, 0($t7)
    l.s   $f7, 4($t7)
    l.s   $f8, 8($t7)
    l.s   $f9, 12($t7)
    l.s   $f10, 16($t7)
    l.s   $f11, 20($t7)
    j     dda

    # missed everything, sky color based on how high the ray points
miss:
    l.s   $f15, c_skyscale
    mul.s $f15, $f2, $f15
    FLOORI($t7, $f15)
    CLAMP0($t7)
    li    $t9, 7
    ble   $t7, $t9, ms_2
    move  $t7, $t9
ms_2:
    addi  $v0, $t7, SKY_BASE
    li    $v1, 0
    jr    $ra

# render: cast a ray for every pixel, then draw it
render:
    PUSH0

    # screen setup
    SCREEN($s5, $s6, $t0)
    mtc1  $s5, $f9
    cvt.s.w $f9, $f9
    l.s   $f10, c_two
    div.s $f9, $f10, $f9           # 90 degree field of view
    s.s   $f9, kx
    l.s   $f10, c_half
    mul.s $f11, $f9, $f10
    l.s   $f12, c_one
    sub.s $f11, $f11, $f12
    s.s   $f11, left
    mtc1  $s6, $f12
    cvt.s.w $f12, $f12
    mul.s $f12, $f12, $f10
    sub.s $f12, $f12, $f10
    mul.s $f12, $f12, $f9
    s.s   $f12, vtop

    # camera directions
    lw    $t0, yaw
    sll   $t0, $t0, 2
    l.s   $f0, cos_yaw($t0)
    l.s   $f1, sin_yaw($t0)
    lw    $t1, pitch
    addi  $t1, $t1, 4
    sll   $t1, $t1, 2
    l.s   $f2, cos_pit($t1)
    l.s   $f3, sin_pit($t1)
    mul.s $f4, $f2, $f0            # forward
    mul.s $f5, $f2, $f1
    s.s   $f4, fwd
    s.s   $f5, fwd+4
    s.s   $f3, fwd+8
    mul.s $f7, $f3, $f0            # up
    neg.s $f7, $f7
    mul.s $f8, $f3, $f1
    neg.s $f8, $f8
    s.s   $f7, uv
    s.s   $f8, uv+4
    s.s   $f2, uv+8
    l.s   $f9, left                # right
    mul.s $f10, $f9, $f1
    add.s $f10, $f4, $f10
    s.s   $f10, rb
    mul.s $f10, $f9, $f0
    sub.s $f10, $f5, $f10
    s.s   $f10, rb+4
    s.s   $f3, rb+8
    l.s   $f9, kx
    mul.s $f29, $f9, $f1           # step between columns
    mul.s $f30, $f9, $f0
    neg.s $f30, $f30

    # eye position
    l.s   $f20, px
    l.s   $f21, py
    lw    $t0, feet
    mtc1  $t0, $f22
    cvt.s.w $f22, $f22
    l.s   $f9, c_eye
    add.s $f22, $f22, $f9
    l.s   $f31, c_one
    FRAC($f20, $a0, $f23, $f26)
    FRAC($f21, $a1, $f24, $f27)
    FRAC($f22, $a2, $f25, $f28)
    jal   block_addr
    move  $s4, $v0
    l.s   $f14, c_eps

    # what are we looking at
    sw    $zero, tgt_addr
    l.s   $f16, fwd
    l.s   $f17, fwd+4
    l.s   $f18, fwd+8
    jal   cast
    beqz  $v1, no_tgt
    l.s   $f15, c_reach
    c.lt.s $f15, $f12
    bc1t  no_tgt
    lbu   $t7, 0($v1)              # only items count
    li    $t9, B_CIG
    blt   $t7, $t9, no_tgt
    sw    $v1, tgt_addr
no_tgt:

    # one ray per pixel
    la    $s2, idbuf
    li    $s1, 0
p1_row:
    mtc1  $s1, $f15
    cvt.s.w $f15, $f15
    l.s   $f19, kx
    mul.s $f15, $f15, $f19
    l.s   $f19, vtop
    sub.s $f15, $f19, $f15
    l.s   $f19, uv
    mul.s $f19, $f19, $f15
    l.s   $f16, rb
    add.s $f16, $f16, $f19
    l.s   $f19, uv+4
    mul.s $f19, $f19, $f15
    l.s   $f17, rb+4
    add.s $f17, $f17, $f19
    l.s   $f19, uv+8
    mul.s $f19, $f19, $f15
    l.s   $f18, rb+8
    add.s $f18, $f18, $f19
    li    $s0, 0
p1_col:
    jal   cast
    sh    $v0, 0($s2)
    addi  $s2, $s2, 2
    add.s $f16, $f16, $f29
    add.s $f17, $f17, $f30
    addi  $s0, $s0, 1
    blt   $s0, $s5, p1_col
    addi  $s1, $s1, 1
    blt   $s1, $s6, p1_row

    jal   save_scene
    jal   draw_cross
    jal   present
    POP0

# draw_cross: little + in the middle of the screen
draw_cross:
    SCREEN($s5, $s6, $t0)
    srl   $t0, $s6, 1
    mul   $t0, $t0, $s5
    srl   $t1, $s5, 1
    addu  $t0, $t0, $t1
    sll   $t0, $t0, 1
    la    $t1, idbuf
    addu  $t0, $t0, $t1
    li    $t1, ID_CROSS
    sh    $t1, 0($t0)
    sh    $t1, -2($t0)
    sh    $t1, 2($t0)
    sll   $t2, $s5, 1
    subu  $t3, $t0, $t2
    sh    $t1, 0($t3)
    addu  $t3, $t0, $t2
    sh    $t1, 0($t3)
    jr    $ra

# save/restore the 3d view (the animation uses this)
save_scene:
    la    $t0, idbuf
    la    $t1, scenebuf
    j     copy_screen
restore_scene:
    la    $t0, scenebuf
    la    $t1, idbuf
copy_screen:
    SCREEN($t3, $t4, $t2)
    mul   $t2, $t3, $t4
    srl   $t2, $t2, 1
cs_loop:
    lw    $t3, 0($t0)
    sw    $t3, 0($t1)
    addi  $t0, $t0, 4
    addi  $t1, $t1, 4
    addi  $t2, $t2, -1
    bgtz  $t2, cs_loop
    jr    $ra

# present: turn the pixels into characters, add the HUD, print it
present:
    PUSH0
    SCREEN($s5, $s6, $t0)

    # each character is 2 pixels (top and bottom half)
    la    $s2, fbuf
    la    $a1, s_home
    jal   put_str
    la    $s0, idbuf
    sll   $s7, $s5, 1
    srl   $s1, $s6, 1
p2_row:
    li    $s3, -1                  # current background color
    li    $s4, -1                  # current text color
    move  $t0, $s0
    addu  $t1, $s0, $s7
    move  $t5, $s5
p2_col:
    lhu   $a0, 0($t0)              # top pixel
    lhu   $a1, 0($t1)              # bottom pixel
    bne   $a0, $a1, p2_two
    beq   $a1, $s3, p2_space       # both the same, just print a space
    move  $s3, $a1
    EMITID($a1, bgtab)
p2_space:
    PUTC(' ', $t3)
    j     p2_next
p2_two:
    beq   $a0, $s4, p2_bg
    move  $s4, $a0
    EMITID($a0, fgtab)
p2_bg:
    beq   $a1, $s3, p2_glyph
    move  $s3, $a1
    EMITID($a1, bgtab)
p2_glyph:
    li    $t3, 0xE2                # the half block character in utf-8
    sb    $t3, 0($s2)
    li    $t3, 0x96
    sb    $t3, 1($s2)
    li    $t3, 0x80
    sb    $t3, 2($s2)
    addi  $s2, $s2, 3
p2_next:
    addi  $t0, $t0, 2
    addi  $t1, $t1, 2
    addi  $t5, $t5, -1
    bgtz  $t5, p2_col
    la    $a1, s_rowend
    jal   put_str
    sll   $t7, $s7, 1
    addu  $s0, $s0, $t7
    addi  $s1, $s1, -1
    bgtz  $s1, p2_row

    # HUD
    la    $a1, s_hp
    jal   put_str
    la    $a1, s_barfull
    jal   put_str
    lw    $t0, health
    CLAMP0($t0)
    li    $t1, 5
    div   $t0, $t1
    mflo  $t2                      # how many bar segments to fill
    li    $t3, 0
hud_bar:
    li    $t4, 20
    bge   $t3, $t4, hud_bar_done
    bne   $t3, $t2, hud_bar_ch
    la    $a1, s_barempty
    jal   put_str
hud_bar_ch:
    PUTC(' ', $t7)
    addi  $t3, $t3, 1
    j     hud_bar
hud_bar_done:
    la    $a1, s_reset
    jal   put_str
    PUTC(' ', $t7)
    lw    $a0, health
    bgez  $a0, hud_hp_num
    li    $a0, 0
hud_hp_num:
    jal   put_uint
    la    $a1, s_hp2
    jal   put_str
    lw    $a0, cigs
    jal   put_uint
    la    $a1, s_hp3
    jal   put_str
    lw    $a0, vegs
    jal   put_uint
    la    $a1, s_eolk
    jal   put_str
    PUTC(' ', $t7)
    lw    $a1, msgp
    jal   put_str
    la    $a1, s_eolk
    jal   put_str
    la    $a1, s_ctrl
    jal   put_str
    la    $a1, s_endk
    jal   put_str

    li    $v0, 15                  # print the whole frame at once
    li    $a0, 1
    la    $a1, fbuf
    subu  $a2, $s2, $a1
    syscall

    POP0

# smoking animation
# we reuse the saved 3d view every frame and just draw the hand, cigarette and
# smoke on top so we don't have to raycast again (way faster)
# frames 0-7 lift it up, 8-21 smoking, 22-29 put it down, smoke cloud from 20 on
anim_play:
    addi  $sp, $sp, -8
    sw    $ra, 0($sp)
    sw    $zero, 4($sp)            # frame counter
    SCREEN($t1, $t2, $t0)
    sw    $t1, aW_i
    sw    $t2, aH_i
    mtc1  $t1, $f0
    cvt.s.w $f0, $f0
    s.s   $f0, aW
    mtc1  $t2, $f0
    cvt.s.w $f0, $f0
    s.s   $f0, aH
ap_loop:
    jal   restore_scene
    lw    $a0, 4($sp)
    jal   draw_anim
    jal   present
    li    $v0, 32                  # sleep
    li    $a0, ANIM_MS
    syscall
    lw    $t0, 4($sp)
    addi  $t0, $t0, 1
    sw    $t0, 4($sp)
    li    $t1, ANIM_FRAMES
    blt   $t0, $t1, ap_loop
    jal   restore_scene            # back to normal
    jal   draw_cross
    jal   present
    lw    $ra, 0($sp)
    addi  $sp, $sp, 8
    jr    $ra

# anim_p: how far up the cigarette is for this frame (0 to 1)
anim_p:
    li    $t0, 8
    blt   $a0, $t0, apr_up
    li    $t0, 22
    blt   $a0, $t0, apr_one
    li    $t0, 30
    blt   $a0, $t0, apr_down
    mtc1  $zero, $f0
    jr    $ra
apr_one:
    l.s   $f0, c_one
    jr    $ra
apr_up:
    mtc1  $a0, $f0
    cvt.s.w $f0, $f0
    l.s   $f1, c_eight
    div.s $f0, $f0, $f1
    mul.s $f1, $f0, $f0            # smoothstep so it eases in and out
    add.s $f2, $f0, $f0
    l.s   $f3, c_three
    sub.s $f2, $f3, $f2
    mul.s $f0, $f1, $f2
    jr    $ra
apr_down:
    addi  $t1, $a0, -22
    mtc1  $t1, $f0
    cvt.s.w $f0, $f0
    l.s   $f1, c_eight
    div.s $f0, $f0, $f1
    mul.s $f1, $f0, $f0
    add.s $f2, $f0, $f0
    l.s   $f3, c_three
    sub.s $f2, $f3, $f2
    mul.s $f0, $f1, $f2
    l.s   $f1, c_one
    sub.s $f0, $f1, $f0
    jr    $ra

# cig_pose: where the cigarette is for lift amount $f0
cig_pose:
    l.s   $f1, c_one
    sub.s $f1, $f1, $f0
    l.s   $f2, aW
    l.s   $f3, aH
    la    $t0, ac_cig
    POSE(0, 16, $f2, cap_x0)
    POSE(4, 20, $f3, cap_y0)
    POSE(8, 16, $f2, cap_x1)
    POSE(12, 20, $f3, cap_y1)
    jr    $ra

# draw_anim: draw everything for frame $a0
draw_anim:
    addi  $sp, $sp, -12
    sw    $ra, 0($sp)
    sw    $s0, 4($sp)
    sw    $s1, 8($sp)
    move  $s0, $a0

    # little wisps coming off the tip
    li    $s1, 0
dw_loop:
    sub   $t0, $s0, $s1            # age
    bltz  $t0, dw_next
    li    $t1, 9
    bge   $t0, $t1, dw_next
    move  $a0, $s1
    jal   anim_p
    l.s   $f1, c_small
    c.lt.s $f0, $f1
    bc1t  dw_next
    jal   cig_pose                 # where the tip was when it was made
    sub   $t0, $s0, $s1
    mtc1  $t0, $f10
    cvt.s.w $f10, $f10
    la    $t1, ac_wisp
    l.s   $f11, aW
    l.s   $f12, aH
    l.s   $f4, 0($t1)
    mul.s $f4, $f4, $f10
    mul.s $f4, $f4, $f11
    l.s   $f5, cap_x1
    add.s $f4, $f5, $f4
    s.s   $f4, cir_x
    l.s   $f4, 4($t1)
    mul.s $f4, $f4, $f10
    mul.s $f4, $f4, $f12
    l.s   $f5, cap_y1
    sub.s $f4, $f5, $f4
    s.s   $f4, cir_y
    l.s   $f4, 12($t1)
    mul.s $f4, $f4, $f10
    l.s   $f5, 8($t1)
    add.s $f4, $f4, $f5
    mul.s $f4, $f4, $f12
    s.s   $f4, cir_r
    l.s   $f5, 20($t1)
    div.s $f4, $f10, $f5
    l.s   $f5, c_one
    sub.s $f4, $f5, $f4
    l.s   $f5, 16($t1)
    mul.s $f4, $f4, $f5
    s.s   $f4, cir_dens
    jal   dither_circle
dw_next:
    addi  $s1, $s1, 3
    li    $t0, 28
    blt   $s1, $t0, dw_loop

    # hand and cigarette
    move  $a0, $s0
    jal   anim_p
    l.s   $f1, c_small
    c.lt.s $f0, $f1
    bc1t  da_puffs
    jal   cig_pose
    l.s   $f0, cap_x0
    l.s   $f1, cap_y0
    l.s   $f2, cap_x1
    l.s   $f3, cap_y1
    la    $t0, cig_save
    s.s   $f0, 0($t0)
    s.s   $f1, 4($t0)
    s.s   $f2, 8($t0)
    s.s   $f3, 12($t0)
    la    $t1, ac_hand
    l.s   $f11, aW
    l.s   $f12, aH
    l.s   $f4, 0($t1)              # where the fingers hold it
    sub.s $f5, $f2, $f0
    mul.s $f5, $f5, $f4
    add.s $f5, $f5, $f0
    sub.s $f6, $f3, $f1
    mul.s $f6, $f6, $f4
    add.s $f6, $f6, $f1
    s.s   $f5, anim_cx
    s.s   $f6, anim_cy
    # palm
    REL(4, $f11, $f5, cap_x0)
    REL(8, $f12, $f6, cap_y0)
    REL(12, $f11, $f5, cap_x1)
    REL(16, $f12, $f6, cap_y1)
    SCALED(20, $f12, cap_r0)
    SCALED(24, $f12, cap_r1)
    li    $t0, 1
    sw    $t0, cap_mode
    jal   fill_capsule
    # cigarette
    la    $t0, cig_save
    l.s   $f0, 0($t0)
    s.s   $f0, cap_x0
    l.s   $f0, 4($t0)
    s.s   $f0, cap_y0
    l.s   $f0, 8($t0)
    s.s   $f0, cap_x1
    l.s   $f0, 12($t0)
    s.s   $f0, cap_y1
    l.s   $f12, aH
    la    $t1, ac_cr
    l.s   $f0, 0($t1)
    mul.s $f0, $f0, $f12
    s.s   $f0, cap_r0
    l.s   $f0, 4($t1)
    mul.s $f0, $f0, $f12
    s.s   $f0, cap_r1
    sw    $zero, cap_mode
    li    $t0, ID_EMBER
    li    $t1, 9
    blt   $s0, $t1, da_ember
    li    $t1, 18
    bgt   $s0, $t1, da_ember
    li    $t0, ID_EMBHOT           # glows brighter while inhaling
da_ember:
    sw    $t0, cap_ember
    jal   fill_capsule
    # finger on top
    la    $t1, ac_fing
    l.s   $f5, anim_cx
    l.s   $f6, anim_cy
    l.s   $f11, aW
    l.s   $f12, aH
    REL(0, $f11, $f5, cap_x0)
    REL(4, $f12, $f6, cap_y0)
    REL(8, $f11, $f5, cap_x1)
    REL(12, $f12, $f6, cap_y1)
    SCALED(16, $f12, cap_r0)
    s.s   $f4, cap_r1
    li    $t0, 1
    sw    $t0, cap_mode
    jal   fill_capsule

    # exhale, 6 puffs
da_puffs:
    li    $s1, 0
dp_loop:
    sll   $t0, $s1, 1
    addi  $t0, $t0, 20
    sub   $t0, $s0, $t0            # age
    bltz  $t0, dp_next
    la    $t1, ac_puff
    l.s   $f4, 28($t1)
    mtc1  $t0, $f10
    cvt.s.w $f10, $f10
    c.lt.s $f10, $f4
    bc1f  dp_next
    l.s   $f11, aW
    l.s   $f12, aH
    l.s   $f4, 16($t1)             # how far it has moved, slows down over time
    div.s $f4, $f10, $f4
    l.s   $f5, c_one
    sub.s $f4, $f5, $f4
    mul.s $f13, $f4, $f10
    mtc1  $s1, $f4                 # spread them out sideways
    cvt.s.w $f4, $f4
    l.s   $f5, c_2p5
    sub.s $f4, $f4, $f5
    l.s   $f5, 8($t1)
    mul.s $f4, $f4, $f5
    mul.s $f4, $f4, $f13
    l.s   $f5, 0($t1)
    add.s $f4, $f4, $f5
    mul.s $f4, $f4, $f11
    s.s   $f4, pf_x
    l.s   $f4, 12($t1)
    mul.s $f4, $f4, $f13
    l.s   $f5, 4($t1)
    add.s $f4, $f4, $f5
    mul.s $f4, $f4, $f12
    s.s   $f4, pf_y
    l.s   $f4, 24($t1)             # gets bigger as it ages
    mul.s $f4, $f4, $f10
    l.s   $f5, 20($t1)
    add.s $f4, $f4, $f5
    mul.s $f4, $f4, $f12
    s.s   $f4, pf_r
    l.s   $f4, 28($t1)             # fades out at the end
    sub.s $f4, $f4, $f10
    l.s   $f5, 32($t1)
    div.s $f4, $f4, $f5
    l.s   $f5, c_one
    c.lt.s $f5, $f4
    bc1f  dp_dens
    mov.s $f4, $f5
dp_dens:
    s.s   $f4, pf_d
    jal   draw_puff
dp_next:
    addi  $s1, $s1, 1
    li    $t0, 6
    blt   $s1, $t0, dp_loop

    lw    $ra, 0($sp)
    lw    $s0, 4($sp)
    lw    $s1, 8($sp)
    addi  $sp, $sp, 12
    jr    $ra

# draw_puff: one puff is 4 circles
draw_puff:
    addi  $sp, $sp, -8
    sw    $ra, 0($sp)
    sw    $zero, 4($sp)
dpf_loop:
    lw    $t0, 4($sp)
    li    $t1, 12
    mul   $t1, $t0, $t1
    la    $t2, puff_shape
    addu  $t2, $t2, $t1
    l.s   $f0, pf_r
    l.s   $f1, 0($t2)
    mul.s $f1, $f1, $f0
    l.s   $f2, pf_x
    add.s $f1, $f1, $f2
    s.s   $f1, cir_x
    l.s   $f1, 4($t2)
    mul.s $f1, $f1, $f0
    l.s   $f2, pf_y
    add.s $f1, $f1, $f2
    s.s   $f1, cir_y
    l.s   $f1, 8($t2)
    mul.s $f1, $f1, $f0
    s.s   $f1, cir_r
    l.s   $f1, pf_d
    s.s   $f1, cir_dens
    jal   dither_circle
    lw    $t0, 4($sp)
    addi  $t0, $t0, 1
    sw    $t0, 4($sp)
    li    $t1, 4
    blt   $t0, $t1, dpf_loop
    lw    $ra, 0($sp)
    addi  $sp, $sp, 8
    jr    $ra

# dither_circle: draws a smoke circle, thinner smoke = fewer pixels drawn
dither_circle:
    lw    $t5, aW_i
    lw    $t6, aH_i
    l.s   $f0, cir_x
    l.s   $f1, cir_y
    l.s   $f2, cir_r
    l.s   $f3, cir_dens
    mul.s $f4, $f2, $f2
    l.s   $f25, c_one
    div.s $f5, $f25, $f4
    sub.s $f6, $f0, $f2
    FLOORI($t2, $f6)
    add.s $f6, $f0, $f2
    FLOORI($t3, $f6)
    sub.s $f6, $f1, $f2
    FLOORI($t1, $f6)
    add.s $f6, $f1, $f2
    FLOORI($t4, $f6)
    CLAMP0($t2)
    CLAMP0($t1)
    CLAMPHI($t3, $t5, $t7)
    CLAMPHI($t4, $t6, $t7)
    bgt   $t2, $t3, dc_done
    bgt   $t1, $t4, dc_done
    l.s   $f20, c_half
    l.s   $f21, c_1p2
    l.s   $f22, c_0p7
    l.s   $f24, c_0p55
    l.s   $f23, c_0p3
    mul.s $f23, $f23, $f2
    neg.s $f23, $f23
dc_row:
    mtc1  $t1, $f7
    cvt.s.w $f7, $f7
    add.s $f7, $f7, $f20
    sub.s $f7, $f7, $f1
    mul.s $f8, $f7, $f7
    mtc1  $t2, $f9
    cvt.s.w $f9, $f9
    add.s $f9, $f9, $f20
    sub.s $f9, $f9, $f0
    mul   $t7, $t1, $t5
    addu  $t7, $t7, $t2
    sll   $t7, $t7, 1
    la    $a0, idbuf
    addu  $a0, $a0, $t7
    andi  $a3, $t1, 3
    sll   $a3, $a3, 4
    move  $t0, $t2
dc_px:
    mul.s $f10, $f9, $f9
    add.s $f10, $f10, $f8
    c.lt.s $f10, $f4
    bc1f  dc_next
    mul.s $f11, $f10, $f5
    mul.s $f12, $f11, $f22
    sub.s $f12, $f21, $f12
    mul.s $f12, $f12, $f3          # how thick the smoke is here
    andi  $t7, $t0, 3
    sll   $t7, $t7, 2
    addu  $t7, $t7, $a3
    l.s   $f13, bayer($t7)
    c.lt.s $f12, $f13
    bc1t  dc_next
    mul.s $f14, $f9, $f20          # shading, light from the top left
    add.s $f14, $f14, $f7
    li    $a2, ID_SMOKE
    c.lt.s $f14, $f23
    bc1t  dc_put
    li    $a2, ID_SMOKE_M
    c.lt.s $f24, $f11
    bc1f  dc_put
    li    $a2, ID_SMOKE_D
dc_put:
    sh    $a2, 0($a0)
dc_next:
    add.s $f9, $f9, $f25
    addi  $a0, $a0, 2
    addi  $t0, $t0, 1
    ble   $t0, $t3, dc_px
    addi  $t1, $t1, 1
    ble   $t1, $t4, dc_row
dc_done:
    jr    $ra

# fill_capsule: draws a thick line (cigarette, palm or finger) with shading
fill_capsule:
    lw    $t5, aW_i
    lw    $t6, aH_i
    l.s   $f0, cap_x0
    l.s   $f1, cap_y0
    l.s   $f2, cap_x1
    l.s   $f3, cap_y1
    l.s   $f4, cap_r0
    l.s   $f5, cap_r1
    sub.s $f6, $f2, $f0
    sub.s $f7, $f3, $f1
    mul.s $f8, $f6, $f6
    mul.s $f9, $f7, $f7
    add.s $f8, $f8, $f9
    l.s   $f9, c_one
    div.s $f8, $f9, $f8
    mov.s $f9, $f5
    c.lt.s $f9, $f4
    bc1f  fc_r
    mov.s $f9, $f4
fc_r:
    sub.s $f5, $f5, $f4
    mov.s $f10, $f0
    c.lt.s $f2, $f10
    bc1f  fc_bx1
    mov.s $f10, $f2
fc_bx1:
    sub.s $f10, $f10, $f9
    FLOORI($t2, $f10)
    mov.s $f10, $f0
    c.lt.s $f10, $f2
    bc1f  fc_bx2
    mov.s $f10, $f2
fc_bx2:
    add.s $f10, $f10, $f9
    FLOORI($t3, $f10)
    mov.s $f10, $f1
    c.lt.s $f3, $f10
    bc1f  fc_by1
    mov.s $f10, $f3
fc_by1:
    sub.s $f10, $f10, $f9
    FLOORI($t1, $f10)
    mov.s $f10, $f1
    c.lt.s $f10, $f3
    bc1f  fc_by2
    mov.s $f10, $f3
fc_by2:
    add.s $f10, $f10, $f9
    FLOORI($t4, $f10)
    CLAMP0($t2)
    CLAMP0($t1)
    CLAMPHI($t3, $t5, $t7)
    CLAMPHI($t4, $t6, $t7)
    bgt   $t2, $t3, fc_done
    bgt   $t1, $t4, fc_done
    lw    $t8, cap_mode
    lw    $t9, cap_ember
    l.s   $f20, c_half
    l.s   $f21, c_0p35
    mtc1  $zero, $f22
    l.s   $f23, c_one
    l.s   $f24, c_filt
    l.s   $f25, c_paper
    l.s   $f26, c_ashend
    l.s   $f27, c_rs2
fc_row:
    mtc1  $t1, $f11
    cvt.s.w $f11, $f11
    add.s $f11, $f11, $f20
    sub.s $f11, $f11, $f1
    mtc1  $t2, $f10
    cvt.s.w $f10, $f10
    add.s $f10, $f10, $f20
    sub.s $f10, $f10, $f0
    mul   $t7, $t1, $t5
    addu  $t7, $t7, $t2
    sll   $t7, $t7, 1
    la    $a0, idbuf
    addu  $a0, $a0, $t7
    move  $t0, $t2
fc_px:
    mul.s $f12, $f10, $f6          # closest point on the line
    mul.s $f13, $f11, $f7
    add.s $f12, $f12, $f13
    mul.s $f12, $f12, $f8
    c.lt.s $f12, $f22
    bc1f  fc_t1
    mov.s $f12, $f22
fc_t1:
    c.lt.s $f23, $f12
    bc1f  fc_t2
    mov.s $f12, $f23
fc_t2:
    mul.s $f13, $f12, $f6
    sub.s $f13, $f10, $f13
    mul.s $f14, $f12, $f7
    sub.s $f14, $f11, $f14
    mul.s $f15, $f13, $f13
    mul.s $f16, $f14, $f14
    add.s $f15, $f15, $f16
    mul.s $f16, $f12, $f5
    add.s $f16, $f16, $f4          # thickness here
    mul.s $f17, $f16, $f16
    c.lt.s $f15, $f17
    bc1f  fc_next
    add.s $f18, $f13, $f14         # shading
    mul.s $f18, $f18, $f27
    neg.s $f18, $f18
    mul.s $f19, $f16, $f21
    li    $a1, 1
    c.lt.s $f19, $f18
    bc1f  fc_s1
    li    $a1, 0
    j     fc_s2
fc_s1:
    neg.s $f19, $f19
    c.lt.s $f18, $f19
    bc1f  fc_s2
    li    $a1, 2
fc_s2:
    bnez  $t8, fc_skin
    c.lt.s $f12, $f24
    bc1f  fc_np
    addi  $a2, $a1, ID_FILT        # filter with some dots on it
    sll   $a3, $t0, 2
    addu  $a3, $a3, $t0
    sll   $t7, $t1, 1
    addu  $t7, $t7, $t1
    addu  $a3, $a3, $t7
    andi  $a3, $a3, 7
    bnez  $a3, fc_put
    li    $a2, ID_FILT_D
    j     fc_put
fc_np:
    c.lt.s $f12, $f25
    bc1f  fc_na
    addi  $a2, $a1, ID_PAPER
    j     fc_put
fc_na:
    c.lt.s $f12, $f26
    bc1f  fc_ne
    li    $a2, ID_ASH
    j     fc_put
fc_ne:
    move  $a2, $t9
    j     fc_put
fc_skin:
    addi  $a2, $a1, ID_SKIN
fc_put:
    sh    $a2, 0($a0)
fc_next:
    add.s $f10, $f10, $f23
    addi  $a0, $a0, 2
    addi  $t0, $t0, 1
    ble   $t0, $t3, fc_px
    addi  $t1, $t1, 1
    ble   $t1, $t4, fc_row
fc_done:
    jr    $ra
