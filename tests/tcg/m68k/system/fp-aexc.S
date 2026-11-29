/*
 * The EXC-to-AEXC transfer: the accrued byte as a function of the exception
 * byte, one exception type at a time.
 *
 * M68000PRM 1.2.3.4 gives the transfer as five equations, in a FIGURE that
 * text extraction mangles - which is why this test exists rather than a
 * reading of the manual.  Transcribed from the figure:
 *
 *     new IOP  = IOP  OR (BSUN OR SNAN OR OPERR)
 *     new OVFL = OVFL OR (OVFL)
 *     new UNFL = UNFL OR (UNFL AND INEX2)
 *     new DZ   = DZ   OR (DZ)
 *     new INEX = INEX OR (INEX1 OR INEX2 OR OVFL)
 *
 * BSUN is in that first equation and reaches it by a different road than the
 * other two: it comes from a conditional instruction's predicate rather than
 * from arithmetic, so an implementation may well wire it separately, and a
 * transfer that works for SNAN and OPERR proves nothing about it.
 *
 * Two of those are worth stating aloud.  UNFL accrues only when the result was
 * also inexact, so a tiny EXACT result sets the exception byte and leaves the
 * accrued byte alone - that is the same tiny-and-inexact rule IEEE applies
 * with the trap disabled.  And OVFL feeds the accrued INEX bit, so an overflow
 * accrues inexactness whether or not INEX2 was raised.
 *
 * The test checks the TRANSFER and not the exceptions.  Each case reads the
 * FPSR once, computes the accrued byte the equations demand from the exception
 * byte actually observed, and compares.  So an implementation that raises the
 * wrong exception still passes if it accrues that exception correctly, and the
 * failure points at the transfer rather than at whatever produced the input.
 * A case whose exception never fires degenerates to "expected nothing, got
 * nothing" rather than to a false failure.
 *
 * ONE read per case, deliberately.  PRM 1.2.3.3 has the exception byte cleared
 * at the start of every arithmetic instruction AND every move, so a second
 * FMOVE.L FPSR would report the byte belonging to the first one.  Both halves
 * come out of a single register read.
 *
 * The verdict is left in D7 - zero for pass, otherwise the number of the case
 * that failed - and the test halts with STOP after writing the completion
 * sentinel to D6.  There is no MMIO here on purpose: the subject is
 * architectural, so the same binary runs unmodified on any m68k, and each side
 * observes the register file at the halt in whatever way it can.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        /* FPSR exception byte */
        .equ    EXC_BSUN,  0x8000
        .equ    EXC_SNAN,  0x4000
        .equ    EXC_OPERR, 0x2000
        .equ    EXC_OVFL,  0x1000
        .equ    EXC_UNFL,  0x0800
        .equ    EXC_DZ,    0x0400
        .equ    EXC_INEX2, 0x0200
        .equ    EXC_INEX1, 0x0100
        /* FPSR accrued byte */
        .equ    AE_IOP,    0x80
        .equ    AE_OVFL,   0x40
        .equ    AE_UNFL,   0x20
        .equ    AE_DZ,     0x10
        .equ    AE_INEX,   0x08

        .text
        .globl  _start
_start:
        lea     0x00100000,%sp
        fmove.l #0,%fpcr                /* extended precision, round nearest */

        /*
         * The destination is loaded before the FPSR is cleared, so the load
         * cannot contribute to what is measured.  The interesting operand is
         * the source, taken straight from memory by the arithmetic itself - an
         * SNaN routed through a register would be quietened on the way.
         */

        moveq   #1,%d7                  /* SNAN -> IOP */
        fmove.x one,%fp0
        fmove.l #0,%fpsr
        fadd.x  snan,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #2,%d7                  /* OPERR -> IOP, via 0/0 */
        fmove.x zero,%fp0
        fmove.l #0,%fpsr
        fdiv.x  zero,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #3,%d7                  /* DZ -> DZ, via 1/0 */
        fmove.x one,%fp0
        fmove.l #0,%fpsr
        fdiv.x  zero,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #4,%d7                  /* INEX2 -> INEX, via 1/3 */
        fmove.x one,%fp0
        fmove.l #0,%fpsr
        fdiv.x  three,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #5,%d7                  /* OVFL -> OVFL, and OVFL -> INEX */
        fmove.x big,%fp0
        fmove.l #0,%fpsr
        fmul.x  big,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #6,%d7                  /* UNFL with INEX2 -> UNFL accrues */
        fmove.x tiny_a,%fp0
        fmove.l #0,%fpsr
        fmul.x  tiny_b,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        /*
         * The discriminating case: tiny and EXACT.  2^-16382 x 0.25 is
         * 2^-16384, representable without rounding, so INEX2 stays clear and
         * the accrued UNFL bit must NOT be set however the exception byte
         * reads.  An implementation that accrues UNFL from tininess alone
         * fails here and nowhere else.
         */
        moveq   #7,%d7
        fmove.x smallest,%fp0
        fmove.l #0,%fpsr
        fmul.x  quarter,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #8,%d7                  /* SNAN again, through multiply */
        fmove.x one,%fp0
        fmove.l #0,%fpsr
        fmul.x  snan,%fp0
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        /*
         * BSUN -> IOP.  The FPSR is cleared BEFORE the compare, not after:
         * FPCC lives in the same register, so clearing it afterwards would
         * discard the unordered condition the predicate has to see.  FSGE is
         * what GCC emits for a <= b, and is not IEEE-aware, so Table 3-23 has
         * it raise BSUN on unordered.
         */
        moveq   #9,%d7
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fcmp.x  qnan,%fp0
        fsge    %d1
        fmove.l %fpsr,%d3
        bsr     verify
        bne     halt

        moveq   #0,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

/*
 * Given one FPSR image in D3, derive the accrued byte the equations require
 * from the exception byte in the same image, and compare with the accrued byte
 * that is there.  Returns with Z set when they agree.  D0-D2 are scratch.
 */
verify:
        move.l  %d3,%d0
        moveq   #0,%d1                  /* the accrued byte being built */

        move.l  %d0,%d2                 /* IOP = BSUN OR SNAN OR OPERR */
        andi.l  #EXC_BSUN+EXC_SNAN+EXC_OPERR,%d2
        beq     1f
        ori.l   #AE_IOP,%d1
1:
        move.l  %d0,%d2                 /* OVFL = OVFL */
        andi.l  #EXC_OVFL,%d2
        beq     2f
        ori.l   #AE_OVFL,%d1
2:
        move.l  %d0,%d2                 /* UNFL = UNFL AND INEX2 - both */
        andi.l  #EXC_UNFL+EXC_INEX2,%d2
        cmpi.l  #EXC_UNFL+EXC_INEX2,%d2
        bne     3f
        ori.l   #AE_UNFL,%d1
3:
        move.l  %d0,%d2                 /* DZ = DZ */
        andi.l  #EXC_DZ,%d2
        beq     4f
        ori.l   #AE_DZ,%d1
4:
        move.l  %d0,%d2                 /* INEX = INEX1 OR INEX2 OR OVFL */
        andi.l  #EXC_INEX1+EXC_INEX2+EXC_OVFL,%d2
        beq     5f
        ori.l   #AE_INEX,%d1
5:
        move.l  %d3,%d2                 /* the accrued byte as reported */
        andi.l  #0xff,%d2
        cmp.l   %d1,%d2
        rts

        .data
        .balign 4
zero:       .long   0x00000000,0x00000000,0x00000000
one:        .long   0x3fff0000,0x80000000,0x00000000
three:      .long   0x40000000,0xc0000000,0x00000000
big:        .long   0x7ffe0000,0xffffffff,0xffffffff

/* Mantissa MSB-minus-one clear makes it signalling, per PRM 1.6.5. */
snan:       .long   0x7fff0000,0xa0000000,0x00000000
qnan:       .long   0x7fff0000,0xc0000000,0x00000000

/* Product is tiny and inexact: more significant bits than the format keeps. */
tiny_a:     .long   0x00010000,0x80000000,0x00000001
tiny_b:     .long   0x3ffe0000,0x80000000,0x00000003

/* Product is tiny and exact: 2^-16382 x 0.25, no rounding anywhere. */
smallest:   .long   0x00010000,0x80000000,0x00000000
quarter:    .long   0x3ffd0000,0x80000000,0x00000000
