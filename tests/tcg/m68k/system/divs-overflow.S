/*
 * DIVS quotient overflow: the most negative dividend divided by -1.
 *
 * The quotient does not fit, so it is an overflow: V=1, C=0 and the
 * destination unchanged (M68000PRM DIVS).  A host that computes it with a
 * native signed divide traps instead (SIGFPE on x86).
 *
 * 1  DIVS.W #-1 of $80000000
 * 2  DIVS.L #-1 of $80000000 (32/32)
 * 3  DIVS.L #-1 of $80000000_00000000 (64/32; not on the 68060)
 *
 * Verdict in D7: 0 pass, otherwise the case that failed; any exception
 * stops the test at the case that raised it.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .text
        .globl  _start
_start:
        move.w  #0x2700,%sr
        lea     stack_top,%sp
        lea     vectors,%a0
        move.l  #halt,%d0
        move.w  #255,%d1
1:      move.l  %d0,(%a0)+
        dbra    %d1,1b
        lea     vectors,%a0
        movec   %a0,%vbr

        moveq   #1,%d7
        move.l  #0x80000000,%d0
        move.w  #0,%ccr
        divs.w  #-1,%d0
        move.w  %sr,%d5
        and.w   #0x03,%d5               /* V and C */
        cmp.w   #0x02,%d5
        bne     halt
        cmp.l   #0x80000000,%d0
        bne     halt

        moveq   #2,%d7
        move.l  #0x80000000,%d0
        move.w  #0,%ccr
        divs.l  #-1,%d0
        move.w  %sr,%d5
        and.w   #0x03,%d5
        cmp.w   #0x02,%d5
        bne     halt
        cmp.l   #0x80000000,%d0
        bne     halt

        moveq   #3,%d7
        moveq   #0,%d0                  /* Dq: low longword of the dividend */
        move.l  #0x80000000,%d1         /* Dr: high longword */
        move.w  #0,%ccr
        divs.l  #-1,%d1:%d0
        move.w  %sr,%d5
        and.w   #0x03,%d5
        cmp.w   #0x02,%d5
        bne     halt
        tst.l   %d0
        bne     halt
        cmp.l   #0x80000000,%d1
        bne     halt

        moveq   #0,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

        .bss
        .balign 4
vectors:
        .space  256*4
        .space  1024
stack_top:
