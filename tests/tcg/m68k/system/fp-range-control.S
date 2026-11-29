/*
 * FPCR rounding precision is an exponent range, not just a mantissa width.
 *
 * MC68060UM section 6.3.2: "Range control is the process of rounding the
 * mantissa of the intermediate result to the specified precision AND CHECKING
 * THE 16-BIT INTERMEDIATE EXPONENT to ensure that it is within the
 * representable range of the selected rounding-precision format.  Range
 * control ensures correct emulation of a device that only supports single- or
 * double-precision arithmetic."
 *
 * Without range control QEMU narrows the significand and keeps the extended
 * exponent range - fpu/softfloat.c gives all three floatx80_params entries
 * FLOAT_PARAMS_(15) - so at PREC=single or double a result outside that
 * format's exponent range is an ordinary normal number, and neither UNFL nor
 * OVFL can ever be raised.  This test failed at check 2 before range control
 * was implemented.
 *
 * The shared floatx80 code implements x87 semantics, where precision control
 * is mantissa-only, so range control is a target-selectable floatx80
 * behaviour (floatx80_range_control) rather than a change to the shared
 * parameters.
 *
 * Check 1 is a control and must pass even on an unfixed build: it provokes
 * underflow at extended precision, where the flag path works.  Without it a
 * failure could not be told from a test that never reached the flag path -
 * and when range control is absent the flag is not merely wrong, it is
 * unreachable.
 *
 * Verdict in D7: 0 pass, otherwise the failing check.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .equ    PREC_X,   0x00
        .equ    PREC_S,   0x40
        .equ    PREC_D,   0x80
        .equ    EXC_OVFL, 0x1000
        .equ    EXC_UNFL, 0x0800

        .text
        .globl  _start
_start:
        lea     stack_top,%sp

        /* ---- 1: CONTROL - the flag path works at extended precision ---- */
        move.l  #PREC_X,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x tiny,%fp0
        fmul.x  half,%fp0              /* genuinely subnormal in extended */
        fmove.l %fpsr,%d0
        andi.l  #EXC_UNFL,%d0
        beq     fail_1                 /* if this fails the test is broken */

        /* ---- 2: PREC=double, result below double's range -> UNFL ---- */
        move.l  #PREC_D,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x dsub,%fp0
        fmul.x  one,%fp0
        fmove.l %fpsr,%d0
        andi.l  #EXC_UNFL,%d0
        beq     fail_2

        /* ---- 3: PREC=double, result above double's range -> OVFL ---- */
        move.l  #PREC_D,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x dover,%fp0
        fmul.x  one,%fp0
        fmove.l %fpsr,%d0
        andi.l  #EXC_OVFL,%d0
        beq     fail_3

        /* ---- 4: PREC=single, both boundaries ---- */
        move.l  #PREC_S,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x sover,%fp0
        fmul.x  one,%fp0
        fmove.l %fpsr,%d0
        andi.l  #EXC_OVFL,%d0
        beq     fail_4

        moveq   #0,%d7
        bra     halt
fail_1: moveq   #1,%d7
        bra     halt
fail_2: moveq   #2,%d7
        bra     halt
fail_3: moveq   #3,%d7
        bra     halt
fail_4: moveq   #4,%d7
halt:
        move.l  #0x5A5A5A5A,%d6        /* completion sentinel */
        stop    #0x2700

        .data
        .balign 4
one:    .long   0x3fff0000,0x80000000,0x00000000   /* 1.0 */
half:   .long   0x3ffe0000,0x80000000,0x00000000   /* 0.5 */
tiny:   .long   0x00000000,0x00000000,0x00000003   /* extended subnormal */
dsub:   .long   0x3BF90000,0x80000000,0x00000001   /* 2^-1030, subnormal in f64 */
dover:  .long   0x44050000,0x80000000,0x00000000   /* 2^+1030, overflows f64 */
sover:  .long   0x40C70000,0x80000000,0x00000000   /* 2^+200,  overflows f32 */

        .bss
        .balign 4
        .space  4096
stack_top:
