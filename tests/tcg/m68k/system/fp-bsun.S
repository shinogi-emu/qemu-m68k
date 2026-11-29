/*
 * Branch/Set on Unordered.
 *
 * An unordered comparison is not itself an exception - FCMP only reports it in
 * FPCC's NAN bit.  The exception belongs to the conditional instruction that
 * then asks a question the unordered result cannot answer, and only for the
 * predicates that are not IEEE-aware.  M68000PRM Table 3-23 gives the BSUN
 * column per predicate: the aware tests and the always-true/false pair occupy
 * 0x00-0x0F and never set it, the nonaware and signalling tests occupy
 * 0x10-0x1F and always do.
 *
 * The classification is the risky part, and it is two-sided.  Too broad and
 * the nonaware predicates are fixed while EQ and NE break - which reads as
 * progress on a headline count while undoing a separate fix.  So this tests
 * both directions, and both over-firing cases:
 *
 *   ordered operands must not raise, whatever the predicate
 *   an IEEE-AWARE predicate must not raise even when unordered
 *
 * That second one is invisible to Berkeley TestFloat, because GCC emits only
 * nonaware predicates - fsge, fsgt, fslt for C's <=, < and >.  Hand-written
 * assembly and the FPSP do use the aware forms, so it needs its own case.
 *
 * Verdict in D7: 0 pass, otherwise the failing check.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .equ    EXC_BSUN, 0x00008000
        .equ    AE_IOP,   0x00000080

        .text
        .globl  _start
_start:
        lea     stack_top,%sp
        moveq   #0,%d0
        fmove.l %d0,%fpcr              /* BSUN trap disabled: flag only */

        /* ---- 1: ORDERED operands, nonaware predicate -> no BSUN ---- */
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fcmp.x  two,%fp0
        fsge    %d1
        fmove.l %fpsr,%d0
        andi.l  #EXC_BSUN,%d0
        bne     fail_1

        /* ---- 2: UNORDERED, but EQ is exempt -> no BSUN ---- */
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fcmp.x  qnan,%fp0
        fseq    %d1
        fmove.l %fpsr,%d0
        andi.l  #EXC_BSUN,%d0
        bne     fail_2

        /* ---- 3: UNORDERED with a nonaware predicate -> BSUN required ---- */
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fcmp.x  qnan,%fp0
        fsge    %d1                     /* what GCC emits for a <= b */
        fmove.l %fpsr,%d0
        move.l  %d0,%d2
        andi.l  #EXC_BSUN,%d2
        beq     fail_3
        andi.l  #AE_IOP,%d0             /* and accrued IOP beside it */
        beq     fail_3

        /* ---- 4: UNORDERED with an IEEE-AWARE predicate -> no BSUN ---- */
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        fcmp.x  qnan,%fp0
        fsogt   %d1
        fmove.l %fpsr,%d0
        andi.l  #EXC_BSUN,%d0
        bne     fail_4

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
one:    .long   0x3fff0000,0x80000000,0
two:    .long   0x40000000,0x80000000,0
qnan:   .long   0x7fff0000,0xc0000000,0

        .bss
        .balign 4
        .space  4096
stack_top:
