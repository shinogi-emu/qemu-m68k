/*
 * STOP and the interrupt mask, on the virt machine's goldfish RTC (IRQ 1
 * of PIC #6, level 6).
 *
 * M68000PRM STOP: the processor stops until a trace, an interrupt or a
 * reset exception; MC68060UM: an interrupt "of higher priority than the
 * interrupt mask".  A pending interrupt at or below the mask must not
 * end the STOP.  Stock QEMU woke the CPU for any pending interrupt and
 * ran on past a masked STOP.
 *
 * 1  STOP #$2000 with level 6 pending: the interrupt ends it and its
 *    handler runs.  Each case first waits until PIC #6 reports the
 *    interrupt pending.
 * 2  STOP #$2700 with level 6 pending is the final halt.  If the masked
 *    interrupt ends it, the code after it loads 2 into D7.
 *
 * Verdict in D7: 0 pass, otherwise the case that failed; 3 a stray
 * exception.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .equ    PIC6, 0xff005000        /* goldfish PIC #6 */
        .equ    PIC_PENDING, 0x04
        .equ    PIC_ENABLE, 0x10
        .equ    RTC, 0xff006000         /* goldfish RTC: PIC #6, IRQ 1 */
        .equ    RTC_ALARM_LOW, 0x08
        .equ    RTC_ALARM_HIGH, 0x0c
        .equ    RTC_IRQ_ENABLED, 0x10
        .equ    RTC_CLEAR_IRQ, 0x1c

/*
 * Arm an alarm in the past, then wait until PIC #6 shows IRQ 1 pending:
 * the RTC raises it from a timer, so it is not pending at once.  Fail the
 * current case if it never is.
 */
        .macro  ARM_RTC
        move.l  #1,PIC6+PIC_ENABLE
        clr.l   RTC+RTC_ALARM_HIGH
        clr.l   RTC+RTC_ALARM_LOW
        move.l  #1,RTC+RTC_IRQ_ENABLED
        move.l  #0x01000000,%d2
.Lw\@:  move.l  PIC6+PIC_PENDING,%d0
        btst    #0,%d0
        bne.s   .Lp\@
        subq.l  #1,%d2
        bne.s   .Lw\@
        bra     halt
.Lp\@:
        .endm

        .text
        .globl  _start
_start:
        move.w  #0x2700,%sr
        lea     stack_top,%sp
        moveq   #3,%d7
        lea     vectors,%a0
        move.l  #stray,%d0
        move.w  #255,%d1
1:      move.l  %d0,(%a0)+
        dbra    %d1,1b
        move.l  #level6,vectors+30*4    /* level-6 autovector */
        lea     vectors,%a0
        movec   %a0,%vbr

/* 1: an unmasked pending interrupt ends STOP. */
        moveq   #1,%d7
        moveq   #0,%d5
        ARM_RTC
        tst.l   %d5                     /* masked so far: not taken */
        bne     halt
        stop    #0x2000
        tst.l   %d5
        beq     halt

/* 2: a masked pending interrupt does not.  (Case 1 returned with the
 * mask at 0, from STOP's SR.) */
        moveq   #2,%d7
        move.w  #0x2700,%sr
        ARM_RTC
        moveq   #0,%d7
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700
        moveq   #2,%d7                  /* reached only if STOP woke */
1:      bra.s   1b

level6:
        clr.l   RTC+RTC_IRQ_ENABLED
        move.l  #1,RTC+RTC_CLEAR_IRQ
        moveq   #1,%d5
        rte

stray:
        moveq   #3,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

        .bss
        .balign 4
vectors:
        .space  256*4
        .space  1024
stack_top:
