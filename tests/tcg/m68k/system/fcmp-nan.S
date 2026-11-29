/*
 * FCMP against NaNs: which comparisons raise, and which merely report.
 *
 * On m68k an unordered comparison is not itself an exception.  FCMP reports it
 * through the FPCC NAN bit and the trap, if any, comes later from a
 * conditional instruction that asked for an IEEE-nonaware predicate -
 * M68000PRM section 3.6 says the BSUN bit is not set when the unordered
 * condition occurs under an IEEE-aware test, and Table 3-23 gives BSUN per
 * predicate rather than per compare.  So a quiet NaN must set NAN and nothing
 * else, while a signalling NaN must additionally set SNAN.
 *
 * Both halves were wrong until Berkeley TestFloat found the first: the
 * signalling compare raised INVALID for quiet NaNs across 320 cases, and FCMP
 * returned without passing through the epilogue that writes the exception
 * status byte, so a signalling NaN set the accrued byte and nothing else.
 * The second is the more dangerous shape - accrued is synthesised on read, so
 * the result looked almost right.
 *
 * The FPSR read must follow the compare immediately: the exception status byte
 * belongs to the most recent arithmetic or move operation, so an intervening
 * fmove destroys it.
 *
 * Verdict in D7: 0 pass, otherwise the failing check.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .equ    FPCC_NAN,  0x01000000
        .equ    EXC_SNAN,  0x00004000
        .equ    EXC_OPERR, 0x00002000
        .equ    AE_IOP,    0x00000080

        .text
        .globl  _start
_start:
        lea     stack_top,%sp
        moveq   #0,%d0
        fmove.l %d0,%fpcr              /* traps disabled */

        /* ---- 1: an ordered compare raises nothing ---- */
        fmove.l #0,%fpsr
        lea     two,%a2
        fmove.x one,%fp0
        .word   0xf212,0x4838          /* fcmp.x (%a2),%fp0 */
        fmove.l %fpsr,%d0
        andi.l  #0x0000ff00,%d0
        bne     fail_1

        /* ---- 2: a QUIET NaN sets NAN and raises nothing ---- */
        lea     qnan,%a2
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        .word   0xf212,0x4838          /* fcmp.x (%a2),%fp0 */
        fmove.l %fpsr,%d0
        move.l  %d0,%d1
        andi.l  #0x0000ff00,%d1
        bne     fail_2                 /* no exception may be raised */
        andi.l  #FPCC_NAN,%d0
        beq     fail_2                 /* but NAN must be reported */

        /* ---- 3: a SIGNALLING NaN additionally sets SNAN ---- */
        lea     snan,%a2
        fmove.l #0,%fpsr
        fmove.x one,%fp0
        .word   0xf212,0x4838          /* fcmp.x (%a2),%fp0 */
        fmove.l %fpsr,%d0
        move.l  %d0,%d1
        andi.l  #0x0000ff00,%d1
        cmpi.l  #EXC_SNAN,%d1
        bne     fail_3                 /* exactly SNAN, not OPERR */
        move.l  %d0,%d1
        andi.l  #AE_IOP,%d1
        beq     fail_3                 /* and accrued IOP alongside it */
        andi.l  #FPCC_NAN,%d0
        beq     fail_3

        moveq   #0,%d7
        bra     halt
fail_1: moveq   #1,%d7
        bra     halt
fail_2: moveq   #2,%d7
        bra     halt
fail_3: moveq   #3,%d7
halt:
        move.l  #0x5A5A5A5A,%d6        /* completion sentinel */
        stop    #0x2700

        .data
        .balign 4
one:    .long   0x3fff0000,0x80000000,0
two:    .long   0x40000000,0x80000000,0
qnan:   .long   0x7fff0000,0xc0000000,0
snan:   .long   0x7fff0000,0xa0000000,0

        .bss
        .balign 4
        .space  4096
stack_top:
