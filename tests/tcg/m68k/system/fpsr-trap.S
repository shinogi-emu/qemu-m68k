/*
 * FPSR exception status byte and IEEE trap delivery.
 *
 * A trap fires when a bit the instruction set in the FPSR exception status
 * byte coincides with an enable bit in the FPCR.  Before this worked the
 * status byte was never written at all, so no enabled IEEE trap could fire on
 * any m68k model, and the M68060SP's IEEE entry points were unreachable.
 *
 * Each handler records its vector and resumes at a continuation the test set
 * beforehand, rather than returning: the frame semantics of a post-instruction
 * FP exception are not what this test is about, and an rte into the faulting
 * instruction would simply loop.
 *
 * A failing check prints its own tag; success prints P.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .equ    GF,        0xff008000
        .equ    FPCR_OPERR, 0x2000
        .equ    FPCR_DZ,    0x0400
        .equ    FPCR_INEX2, 0x0200
        .equ    FPCR_OVFL,  0x1000

        .text
        .globl  _start
_start:
        lea     stack_top,%sp

        /* Point every vector at the recorder, then set VBR. */
        lea     vectors,%a0
        move.l  %a0,%a1
        move.w  #255,%d0
1:      move.l  #trap_entry,(%a1)+
        dbra    %d0,1b
        movec   %a0,%vbr

        /* ---- 1: an enabled OPERR traps, with vector 52 ---- */
        move.l  #t1,cont
        clr.l   vecnum
        move.l  #FPCR_OPERR,%d0
        fmove.l %d0,%fpcr
        fmove.x zero,%fp0
        fdiv.x  zero,%fp0              /* 0/0 -> OPERR */
        bra     fail_1                 /* reached only if no trap fired */
t1:     cmpi.l  #52,vecnum
        bne     fail_1

        /* The status byte must name the exception, not merely accrue it. */
        fmove.l %fpsr,%d0
        move.l  %d0,%d1
        andi.l  #0xff00,%d1
        cmpi.l  #FPCR_OPERR,%d1
        bne     fail_2
        /* and the accrued IOP bit must be set alongside it */
        andi.l  #0x80,%d0
        beq     fail_2

        /* ---- 2: an enabled DZ traps, with vector 50 ---- */
        move.l  #t2,cont
        clr.l   vecnum
        move.l  #FPCR_DZ,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fdiv.x  zero,%fp0              /* 1/0 -> DZ */
        bra     fail_3
t2:     cmpi.l  #50,vecnum
        bne     fail_3

        /* ---- 3: the enable gate blocks it - no trap, status still set ---- */
        move.l  #fail_4,cont           /* any trap here is a failure */
        clr.l   vecnum
        moveq   #0,%d0
        fmove.l %d0,%fpcr              /* nothing enabled */
        fmove.l #0,%fpsr
        fmove.x zero,%fp0
        fdiv.x  zero,%fp0              /* 0/0 again, must NOT trap */
        tst.l   vecnum
        bne     fail_4
        fmove.l %fpsr,%d0
        andi.l  #0xff00,%d0
        cmpi.l  #FPCR_OPERR,%d0        /* status byte still reports it */
        bne     fail_5

        /* ---- 4: an unrelated enable does not fire on this exception ---- */
        move.l  #fail_6,cont
        clr.l   vecnum
        move.l  #FPCR_INEX2,%d0        /* inexact enabled, operand error not */
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x zero,%fp0
        fdiv.x  zero,%fp0              /* raises OPERR only */
        tst.l   vecnum
        bne     fail_6

        /*
         * ---- 6: the status byte is per-instruction, the accrued byte sticky
         * A clean operation must clear what the faulting one reported, while
         * leaving the accrued record of it standing.  This is the whole
         * difference between the two bytes, and nothing above tests it.
         */
        moveq   #0,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x zero,%fp0
        fdiv.x  zero,%fp0              /* sets OPERR + accrued IOP */
        fmove.x one,%fp0
        fadd.x  one,%fp0               /* clean: 1+1 raises nothing */
        fmove.l %fpsr,%d0
        move.l  %d0,%d1
        andi.l  #0xff00,%d1
        bne     fail_8                 /* status byte must be clear now */
        andi.l  #0x80,%d0
        beq     fail_8                 /* accrued IOP must still stand */

        /* ---- 5: with two exceptions enabled, the severer one wins ---- */
        move.l  #t5,cont
        clr.l   vecnum
        move.l  #FPCR_OVFL+FPCR_INEX2,%d0
        fmove.l %d0,%fpcr
        fmove.l #0,%fpsr
        fmove.x big,%fp0
        fmul.x  big,%fp0               /* overflow, and inexact with it */
        bra     fail_7
t5:     cmpi.l  #53,vecnum             /* OVFL, not INEX at 49 */
        bne     fail_7

        move.l  #'P',GF
        bra     exit
fail_1: move.l  #'1',GF
        bra     exit
fail_2: move.l  #'2',GF
        bra     exit
fail_3: move.l  #'3',GF
        bra     exit
fail_4: move.l  #'4',GF
        bra     exit
fail_5: move.l  #'5',GF
        bra     exit
fail_6: move.l  #'6',GF
        bra     exit
fail_7: move.l  #'7',GF
        bra     exit
fail_8: move.l  #'8',GF
exit:
        move.l  #2,0xff009004
        stop    #0x2700

/*
 * The vector number is recoverable from the format word of the frame the
 * processor pushed: bits 11-2 of the word at offset 6 hold vector * 4.
 */
trap_entry:
        move.w  6(%sp),%d0
        andi.l  #0x0fff,%d0
        lsr.l   #2,%d0
        move.l  %d0,vecnum
        lea     stack_top,%sp
        move.l  cont,%a0
        jmp     (%a0)

        .data
        .balign 4
zero:   .long   0,0,0
one:    .long   0x3fff0000,0x80000000,0
big:    .long   0x7ffe0000,0xf0000000,0

        .bss
        .balign 4
vecnum: .long   0
cont:   .long   0
vectors:.space  1024
        .space  4096
stack_top:
