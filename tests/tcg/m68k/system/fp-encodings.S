/*
 * Extended-precision encodings that a generated test suite never reaches:
 * unnormals, pseudo-zeros, and the two-NaN propagation direction.
 *
 * Berkeley TestFloat cannot cover any of this.  genCases_extF80.c builds its
 * operands from normals, subnormals, infinities and NaNs, and never emits an
 * encoding with the explicit integer bit clear, so several million generated
 * cases pass over the whole class in silence.  Every check below was a real
 * defect found by hand once someone went looking.
 *
 * The verdict is left in D7 - zero for pass, otherwise the number of the check
 * that failed - and the test halts with STOP after writing the completion
 * sentinel to D6.  There is no MMIO here on purpose: the subject is
 * architectural, so the same binary runs unmodified on any m68k, and each side
 * observes the register file at the halt in whatever way it can.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .text
        .globl  _start
_start:
        lea     0x00100000,%sp
        fmove.l #0,%fpcr

        /*
         * An unnormal is a non-zero exponent with the explicit integer bit
         * clear.  Its value is 0.fraction x 2^(exp-16383), so reading the
         * significand as though the bit were set inflates the result: check 1
         * returned 3.0 rather than 1.0 when the bit was forced on.
         */
        moveq   #1,%d7                  /* 0.5 x 2^1 = 1.0 */
        fmove.x unnorm1,%fp0
        fadd.x  zero,%fp0
        lea     one,%a3
        bsr     check
        bne     halt

        moveq   #2,%d7                  /* 0.25 x 2^1 = 0.5 */
        fmove.x unnorm2,%fp0
        fadd.x  zero,%fp0
        lea     half,%a3
        bsr     check
        bne     halt

        moveq   #3,%d7                  /* deeply unnormalized: 2^-63 x 2^1 */
        fmove.x unnorm3,%fp0
        fadd.x  zero,%fp0
        lea     tiny_norm,%a3
        bsr     check
        bne     halt

        /*
         * A pseudo-zero is an unnormal whose significand is zero.  Its value
         * is zero however large the exponent field, so normalizing it must not
         * run off looking for a bit that is not there.
         */
        moveq   #4,%d7
        fmove.x pzero,%fp0
        fadd.x  zero,%fp0
        lea     zero,%a3
        bsr     check
        bne     halt

        /*
         * M68000PRM 3.6.2: "If both operands are nonsignaling NANs, then the
         * destination operand nonsignaling NAN is returned as the result."
         * FADD <ea>,FPn has the source at the effective address, so the NaN
         * that must survive is the one already in the register.
         */
        moveq   #5,%d7
        fmove.x nan_d,%fp0
        fadd.x  nan_s,%fp0
        lea     nan_d,%a3
        bsr     check
        bne     halt

        moveq   #6,%d7
        fmove.x nan_d,%fp0
        fmul.x  nan_s,%fp0
        lea     nan_d,%a3
        bsr     check
        bne     halt

        moveq   #7,%d7
        fmove.x nan_d,%fp0
        fsub.x  nan_s,%fp0
        lea     nan_d,%a3
        bsr     check
        bne     halt

        moveq   #8,%d7
        fmove.x nan_d,%fp0
        fdiv.x  nan_s,%fp0
        lea     nan_d,%a3
        bsr     check
        bne     halt

        /*
         * With only one NaN operand it is that NaN which is returned, from
         * whichever side it came - the preceding rule must not be implemented
         * by always taking the destination.
         */
        moveq   #9,%d7
        fmove.x one,%fp0
        fadd.x  nan_s,%fp0
        lea     nan_s,%a3
        bsr     check
        bne     halt

        moveq   #10,%d7
        fmove.x nan_d,%fp0
        fadd.x  one,%fp0
        lea     nan_d,%a3
        bsr     check
        bne     halt

        /*
         * A product landing just under the smallest normal, where rounding
         * carries out of the whole 64-bit significand: 1.11...1 rounds up to
         * 2.0, which is the smallest normal and not, as a dropped carry makes
         * it look, zero.
         */
        moveq   #11,%d7
        fmove.x mula,%fp0
        fmul.x  mulb,%fp0
        lea     smallest_norm,%a3
        bsr     check
        bne     halt

        moveq   #12,%d7                 /* multiplication commutes */
        fmove.x mulb,%fp0
        fmul.x  mula,%fp0
        lea     smallest_norm,%a3
        bsr     check
        bne     halt

        moveq   #0,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

/*
 * Compare FP0 against the 12-byte image at (A3), returning with Z set when
 * they match.  The bits are compared rather than the values: an unnormal and
 * its normalized form are numerically equal, so FCMP would report success for
 * exactly the defect being tested.  The 16 bits between the exponent and the
 * significand are not part of the datum and are masked away.
 */
check:
        fmove.x %fp0,result
        move.l  result,%d0
        andi.l  #0xffff0000,%d0
        move.l  (%a3),%d1
        andi.l  #0xffff0000,%d1
        cmp.l   %d1,%d0
        bne     1f
        move.l  result+4,%d0
        cmp.l   4(%a3),%d0
        bne     1f
        move.l  result+8,%d0
        cmp.l   8(%a3),%d0
1:      rts

        .data
        .balign 4
zero:           .long   0x00000000,0x00000000,0x00000000
one:            .long   0x3fff0000,0x80000000,0x00000000
half:           .long   0x3ffe0000,0x80000000,0x00000000

unnorm1:        .long   0x40000000,0x40000000,0x00000000
unnorm2:        .long   0x40000000,0x20000000,0x00000000
unnorm3:        .long   0x40000000,0x00000000,0x00000001
tiny_norm:      .long   0x3fc10000,0x80000000,0x00000000

pzero:          .long   0x40000000,0x00000000,0x00000000

nan_d:          .long   0x7fff0000,0xc0000000,0x00000001
nan_s:          .long   0x7fff0000,0xc0000000,0x00000002

mula:           .long   0x00010000,0x80000000,0x00000001
mulb:           .long   0x3ffe0000,0xffffffff,0xfffffffe
smallest_norm:  .long   0x00010000,0x80000000,0x00000000

result:         .long   0,0,0
