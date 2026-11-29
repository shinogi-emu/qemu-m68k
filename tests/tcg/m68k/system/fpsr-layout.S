/*
 * FPSR field layout: which byte holds what.
 *
 * M68000PRM Figure 1-2 divides FPSR top-down into condition code, quotient,
 * exception status and accrued exception bytes - [31:24], [23:16], [15:8] and
 * [7:0].  The condition codes are eight bits wide, not four, and the two
 * exception bytes are not interchangeable: the status byte says what the last
 * instruction raised and gates trap delivery, the accrued byte accumulates
 * and is what glibc's fenv reads.  An implementation that swaps them computes
 * every result correctly and still breaks fetestexcept.
 *
 * The verdict is in D7 - zero for pass, otherwise the number of the check that
 * failed - and the test halts with STOP.  No MMIO: the subject is
 * architectural, so the same binary runs on any m68k, and each side reads the
 * register file at the halt.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .equ    FPCC_N,    0x08000000   /* bit 27 */
        .equ    FPCC_Z,    0x04000000   /* bit 26 */
        .equ    FPCC_I,    0x02000000   /* bit 25 */
        .equ    FPCC_NAN,  0x01000000   /* bit 24 */
        .equ    ES_DZ,     0x00000400   /* bit 10 */
        .equ    AE_DZ,     0x00000010   /* bit 4 */

        .text
        .globl  _start
_start:
        lea     stack_top,%sp
        moveq   #0,%d0
        fmove.l %d0,%fpcr              /* no traps enabled: nothing must fault */

        /* ---- 1: FTST(-1.0) sets N, at bit 27 of an eight-bit field ---- */
        fmove.l #0,%fpsr
        fmove.x minus_one,%fp0
        ftst.x  %fp0
        fmove.l %fpsr,%d0
        andi.l  #0xff000000,%d0
        cmpi.l  #FPCC_N,%d0
        bne     fail_1

        /* ---- 2: FTST(+0.0) sets Z ---- */
        fmove.l #0,%fpsr
        fmove.x zero,%fp0
        ftst.x  %fp0
        fmove.l %fpsr,%d0
        andi.l  #0xff000000,%d0
        cmpi.l  #FPCC_Z,%d0
        bne     fail_2

        /* ---- 3: FTST(+inf) sets I ---- */
        fmove.l #0,%fpsr
        fmove.x inf,%fp0
        ftst.x  %fp0
        fmove.l %fpsr,%d0
        andi.l  #0xff000000,%d0
        cmpi.l  #FPCC_I,%d0
        bne     fail_3

        /* ---- 4: FTST(NaN) sets NAN, the lowest bit of the byte ---- */
        fmove.l #0,%fpsr
        fmove.x nan,%fp0
        ftst.x  %fp0
        fmove.l %fpsr,%d0
        andi.l  #0xff000000,%d0
        cmpi.l  #FPCC_NAN,%d0
        bne     fail_4

        /*
         * ---- 5: a divide by zero lands in BOTH exception bytes, in their
         * own positions.  This is the check that an inverted layout cannot
         * pass however the halves are arranged, because it pins them against
         * each other rather than in isolation.
         */
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fdiv.x  zero,%fp0
        fmove.l %fpsr,%d0
        move.l  %d0,%d1
        andi.l  #0x0000ff00,%d1        /* exception status byte */
        cmpi.l  #ES_DZ,%d1
        bne     fail_5
        move.l  %d0,%d1
        andi.l  #0x000000f8,%d1        /* accrued byte */
        cmpi.l  #AE_DZ,%d1
        bne     fail_5

        /*
         * The quotient byte's POPULATION is deliberately not tested here.
         * Only FMOD and FREM write it, and both are unimplemented on a real
         * 68040 and 68060 - they trap to the FPSP - so a binary that used them
         * would need an exception handler and would stop being the same
         * program on every machine.  Check 6 below proves the byte survives a
         * write and read back, which is where an inverted layout would still
         * show; which instruction fills it is left to a hosted test.
         */

        /*
         * ---- 6: N is the sign bit of the result, including a zero
         *
         * FPCC N is not "the result is less than zero" - it is the sign, and
         * a negative zero has one.  Suppressing it costs signbit() and
         * copysign() their only source and buys nothing, because the branch
         * predicates combine N with Z: FSLT(-0.0) is false with N set.
         *
         * The manuals do not state this for a zero result - M68000PRM
         * Figure 1-4 labels bit 27 only NEGATIVE - but Motorola's own FPSP
         * settles it by construction.  ifpsp060/src/fpsp.S tests the sign bit
         * and ORs neg_mask for a NaN result, a value with no ordering at all,
         * and defines negz_mask as neg_mask+z_mask.  N is suppressed for
         * nothing.
         */
        fmove.l #0,%fpsr
        fmove.x minus_zero,%fp0
        ftst.x  %fp0
        fmove.l %fpsr,%d0
        andi.l  #0xff000000,%d0
        cmpi.l  #FPCC_N+FPCC_Z,%d0
        bne     fail_6

        /* ---- 7: every byte survives a write and read back ---- */
        move.l  #0x0f0f0f08,%d0
        fmove.l %d0,%fpsr
        fmove.l %fpsr,%d0
        cmpi.l  #0x0f0f0f08,%d0
        bne     fail_7

        moveq   #0,%d7
        bra     halt
fail_1: moveq   #1,%d7
        bra     halt
fail_2: moveq   #2,%d7
        bra     halt
fail_3: moveq   #3,%d7
        bra     halt
fail_4: moveq   #4,%d7
        bra     halt
fail_5: moveq   #5,%d7
        bra     halt
fail_6: moveq   #6,%d7
        bra     halt
fail_7: moveq   #7,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

        .data
        .balign 4
minus_one: .long 0xbfff0000,0x80000000,0
zero:      .long 0,0,0
minus_zero: .long 0x80000000,0,0
one:       .long 0x3fff0000,0x80000000,0
inf:       .long 0x7fff0000,0x00000000,0
nan:       .long 0x7fff0000,0xffffffff,0xffffffff

        .bss
        .balign 4
        .space  4096
stack_top:
