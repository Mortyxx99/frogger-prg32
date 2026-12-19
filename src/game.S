/*
 * Frogger
 * Made by PRG32-Construction-Kit from Blocks:
 * this is your own RISC-V assembly now. Change it freely; the explanations below
 * stay true until you do.
 *
 * HOW TO READ THIS FILE
 * The firmware calls three functions: frogger_init once, then frogger_update and
 * frogger_draw once per frame. Above the instructions of every block a comment says
 * what the block does and shows the C line it implements (C: ...); beside every
 * instruction a comment says what it does here. Parts: 1 constants, 2 read-only data,
 * 3 variables, 4 kit helper functions, 5 the three lifecycle functions.
 *
 * MACHINE AND CONVENTIONS
 * - RV32IM: 32-bit RISC-V with the M extension (mul, div, rem). Every register holds
 *   32 bits; an int is one 32-bit word (4 bytes) in memory, stored little-endian.
 * - RISC-V is a load/store machine: arithmetic works only on registers, so a variable
 *   is read with la (its address) + lw (load word), and written with la + sw.
 * - Calling convention (the RISC-V ABI ilp32): inputs in a0..a7, result in a0; ra holds
 *   the return address; t0..t6 and a0..a7 may be changed by any call; s0..s11 and sp
 *   must be given back unchanged; sp stays a multiple of 16.
 * - Expressions: the value of every expression ends up in a0. A simple operand goes
 *   into t0; the left side of a longer operation waits in a stack slot.
 * - Every address is computed from the pc (la, call), so the cartridge runs at
 *   whatever address the firmware loads it.
 * - This is a .S file: the build runs the C preprocessor first, so full-line comments
 *   are C block comments, and '#' starts a comment only after an instruction.
 *
 * DIRECTIVES (lines starting with a dot give orders to the assembler)
 *   .option norelax  keep every address pc-relative; the linker must not shorten it
 *   .equ NAME, value  give a name to a number (like #define in C)
 *   .section NAME     where the following bytes go: .text code, .rodata read-only data,
 *                     .data variables with a starting value, .bss variables that start at 0
 *   .balign n         skip bytes until the address is a multiple of n
 *   .word / .half / .byte  store 32-, 16- or 8-bit numbers
 *   .zero n           reserve n bytes that start at 0
 *   .asciz "..."      store text followed by a 0 byte (a C string)
 *   .globl NAME       make NAME visible outside this file (the firmware calls it)
 *   .type / .size     tell the linker and debuggers that NAME is a function and how long it is
 *
 * INSTRUCTIONS USED IN THIS FILE (pseudo = the assembler writes a real instruction for it)
 *   add rd, rs1, rs2: rd = rs1 + rs2 (32-bit, wraps around on overflow)
 *   addi rd, rs, imm: rd = rs + imm, imm is a constant from -2048 to 2047
 *   and rd, rs1, rs2: bitwise AND, a bit is 1 only where both bits are 1
 *   beqz rs, label: jump to label when rs == 0 (pseudo: beq rs, zero, label)
 *   bge rs1, rs2, label: jump when rs1 >= rs2 (signed comparison)
 *   ble rs1, rs2, label: jump when rs1 <= rs2 (pseudo: bge rs2, rs1, label)
 *   call f: jump to function f and put the return address in ra (pseudo: auipc + jalr)
 *   la rd, symbol: rd = address of symbol, computed from the pc (pseudo: auipc + addi)
 *   li rd, imm: rd = a constant of any size (pseudo: addi, or lui + addi)
 *   lw rd, off(rs): load the 32-bit word stored at address rs + off
 *   neg rd, rs: rd = -rs (pseudo: sub rd, zero, rs)
 *   ret: return to the caller (pseudo: jalr zero, 0(ra))
 *   sw rs, off(rb): store the 32-bit word rs at address rb + off
 */
    .option norelax                         # keep every address pc-relative (no global pointer here)

/* ==========================================================================
 * 1. CONSTANTS
 * .equ gives a name to a number, like #define in C.
 * ========================================================================== */
    .equ  PRG32_BTN_LEFT, 1                 # bit 0 of the input value
    .equ  PRG32_BTN_RIGHT, 2                # bit 1 of the input value
    .equ  PRG32_COLOR_BLACK, 0x0000         # red 0/31, green 0/63, blue 0/31
    .equ  PRG32_COLOR_GREEN, 0x07E0         # red 0/31, green 63/63, blue 0/31
    .equ  PRG32_COLOR_YELLOW, 0xFFE0        # red 31/31, green 63/63, blue 0/31

/* ==========================================================================
 * 2. READ-ONLY DATA
 * Texts, pictures and tables. They never change.
 * ========================================================================== */
    .section .rodata
prg32_kit_text_0:
    .asciz "PRG32 BLOCKS"                   # 13 bytes with the final 0

/* ==========================================================================
 * 3. VARIABLES
 * .data holds variables with a starting value; .bss holds lists and counters
 * that start at 0 (the firmware clears that memory, so the file stores no zeros).
 * ========================================================================== */
    .section .data
    .balign 4                               # a word must start at a multiple of 4
player_x:                                   # variable player_x
    .word 150                               # starts at 150
player_y:                                   # variable player_y
    .word 180                               # starts at 180
score:                                      # variable score
    .word 0                                 # starts at 0

    .section .text                          # code
    .balign 4                               # instructions start at multiples of 4

/* ==========================================================================
 * 5. LIFECYCLE FUNCTIONS
 * Every function starts with a prologue (make a stack frame, save ra) and ends
 * with an epilogue (restore ra, free the frame, ret).
 * Stack slot n is the word at 4*n(sp); slot 0 holds the buttons when a function
 * reads them.
 * ========================================================================== */
/*
 * void frogger_init(void): runs once when the cartridge starts.
 * Same work as the C function: starting values first, then the 'when game starts' blocks.
 */
    .globl frogger_init
    .type frogger_init, @function
frogger_init:
    /* Prologue. Stack frame of 16 bytes: return address at 12(sp). */
    addi  sp, sp, -16                       # make room for this function's stack frame
    sw    ra, 12(sp)                        # save the return address: calls below overwrite ra

    /* Every variable and list gets its starting value again (also on a restart). */
    li    t0, 150                           # t0 = 150
    la    t1, player_x                      # t1 = address of variable player_x
    sw    t0, 0(t1)                         # player_x = 150
    li    t0, 180                           # t0 = 180
    la    t1, player_y                      # t1 = address of variable player_y
    sw    t0, 0(t1)                         # player_y = 180
    li    t0, 0                             # t0 = 0
    la    t1, score                         # t1 = address of variable score
    sw    t0, 0(t1)                         # score = 0

    /* The 'when game starts' blocks. */

    /* Block "set player_x to 150": store 150 in the variable player_x.
     * C:  player_x = 150; */
    li    a0, 150                           # a0 = 150
    la    t1, player_x                      # t1 = address of variable player_x
    sw    a0, 0(t1)                         # player_x = a0

    /* Block "set player_y to 180": store 180 in the variable player_y.
     * C:  player_y = 180; */
    li    a0, 180                           # a0 = 180
    la    t1, player_y                      # t1 = address of variable player_y
    sw    a0, 0(t1)                         # player_y = a0

    /* Block "set score to 0": store 0 in the variable score.
     * C:  score = 0; */
    li    a0, 0                             # a0 = 0
    la    t1, score                         # t1 = address of variable score
    sw    a0, 0(t1)                         # score = a0

    /* Epilogue: undo the prologue and return to the firmware. */
    lw    ra, 12(sp)                        # the firmware's return address
    addi  sp, sp, 16                        # free the stack frame
    ret                                     # back to the firmware
    .size frogger_init, .-frogger_init

/*
 * void frogger_update(void): runs once per frame, before drawing (the game rules).
 */
    .globl frogger_update
    .type frogger_update, @function
frogger_update:
    /* Prologue. Stack frame of 16 bytes: slots 0..0 at 0(sp)..0(sp), return address at 12(sp). */
    addi  sp, sp, -16                       # make room for this function's stack frame
    sw    ra, 12(sp)                        # save the return address: calls below overwrite ra

    /* Read every button once; the button blocks test bits of this value. */
    call  prg32_input_read                  # a0 = one bit per button, 1 = held
    sw    a0, 0(sp)                         # keep it in stack slot 0 (C: uint32_t input)

    /* Block "if button LEFT is held": true on every frame while the button is down.
     * C:  if (input & PRG32_BTN_LEFT) { */
    lw    a0, 0(sp)                         # a0 = buttons held this frame (stack slot 0)
    li    t0, PRG32_BTN_LEFT                # t0 = the bit of PRG32_BTN_LEFT
    and   a0, a0, t0                        # keep only that bit
    beqz  a0, .Lend_button_1                # bit is 0: the button is up, skip

    /* Block "change player_x by -3": add -3 to player_x; adding a negative number subtracts.
     * C:  player_x += -3; */
    li    a0, 3                             # a0 = 3
    neg   a0, a0                            # a0 = -3
    la    t1, player_x                      # t1 = address of variable player_x
    lw    t2, 0(t1)                         # t2 = player_x
    add   t2, t2, a0                        # t2 = player_x + -3
    sw    t2, 0(t1)                         # store the new player_x
.Lend_button_1:                             # end of if button

    /* Block "if button RIGHT is held": true on every frame while the button is down.
     * C:  if (input & PRG32_BTN_RIGHT) { */
    lw    a0, 0(sp)                         # a0 = buttons held this frame (stack slot 0)
    li    t0, PRG32_BTN_RIGHT               # t0 = the bit of PRG32_BTN_RIGHT
    and   a0, a0, t0                        # keep only that bit
    beqz  a0, .Lend_button_2                # bit is 0: the button is up, skip

    /* Block "change player_x by 3": add 3 to player_x.
     * C:  player_x += 3; */
    li    a0, 3                             # a0 = 3
    la    t1, player_x                      # t1 = address of variable player_x
    lw    t2, 0(t1)                         # t2 = player_x
    add   t2, t2, a0                        # t2 = player_x + 3
    sw    t2, 0(t1)                         # store the new player_x
.Lend_button_2:                             # end of if button

    /* Block "keep player_x between 0 and 304": raise player_x to 0 when it is smaller, lower it to
     * 304 when it is larger.
     * C:  if (player_x < 0) { player_x = 0; }
     * C:  if (player_x > 304) { player_x = 304; } */
    li    a0, 0                             # a0 = 0
    la    t1, player_x                      # t1 = address of variable player_x
    lw    t2, 0(t1)                         # t2 = player_x
    bge   t2, a0, .Lclamp_low_3             # player_x >= low: not too small
    li    a0, 0                             # a0 = 0
    la    t1, player_x                      # t1 = address of variable player_x
    sw    a0, 0(t1)                         # player_x = a0
.Lclamp_low_3:
    li    a0, 304                           # a0 = 304
    la    t1, player_x                      # t1 = address of variable player_x
    lw    t2, 0(t1)                         # t2 = player_x
    ble   t2, a0, .Lclamp_high_4            # player_x <= high: not too large
    li    a0, 304                           # a0 = 304
    la    t1, player_x                      # t1 = address of variable player_x
    sw    a0, 0(t1)                         # player_x = a0
.Lclamp_high_4:

    /* Epilogue: undo the prologue and return to the firmware. */
    lw    ra, 12(sp)                        # the firmware's return address
    addi  sp, sp, 16                        # free the stack frame
    ret                                     # back to the firmware
    .size frogger_update, .-frogger_update

/*
 * void frogger_draw(void): runs once per frame, after update (painting only).
 */
    .globl frogger_draw
    .type frogger_draw, @function
frogger_draw:
    /* Prologue. Stack frame of 16 bytes: return address at 12(sp). */
    addi  sp, sp, -16                       # make room for this function's stack frame
    sw    ra, 12(sp)                        # save the return address: calls below overwrite ra

    /* Block "clear screen": paint the whole 320 x 200 game area black.
     * C:  prg32_gfx_clear(PRG32_COLOR_BLACK); */
    li    a0, PRG32_COLOR_BLACK             # a0 = PRG32_COLOR_BLACK
    call  prg32_gfx_clear                   # paint the whole screen

    /* Block "draw rectangle": a filled 16 x 16 rectangle, top-left corner at (player_x, player_y),
     * yellow.
     * C:  prg32_gfx_rect(player_x, player_y, 16, 16, PRG32_COLOR_YELLOW); */
    la    a0, player_x                      # a0 = address of variable player_x
    lw    a0, 0(a0)                         # a0 = player_x
    la    a1, player_y                      # a1 = address of variable player_y
    lw    a1, 0(a1)                         # a1 = player_y
    li    a2, 16                            # a2 = 16
    li    a3, 16                            # a3 = 16
    li    a4, PRG32_COLOR_YELLOW            # a4 = PRG32_COLOR_YELLOW
    call  prg32_gfx_rect                    # draw it

    /* Block "draw text": write "PRG32 BLOCKS" with the 8x8 font at (8, 8), green on black.
     * C:  prg32_gfx_text8(8, 8, "PRG32 BLOCKS", PRG32_COLOR_GREEN, PRG32_COLOR_BLACK); */
    li    a0, 8                             # a0 = 8
    li    a1, 8                             # a1 = 8
    la    a2, prg32_kit_text_0              # a2 = address of prg32_kit_text_0
    li    a3, PRG32_COLOR_GREEN             # a3 = PRG32_COLOR_GREEN
    li    a4, PRG32_COLOR_BLACK             # a4 = PRG32_COLOR_BLACK
    call  prg32_gfx_text8                   # draw the text

    /* Epilogue: undo the prologue and return to the firmware. */
    lw    ra, 12(sp)                        # the firmware's return address
    addi  sp, sp, 16                        # free the stack frame
    ret                                     # back to the firmware
    .size frogger_draw, .-frogger_draw
