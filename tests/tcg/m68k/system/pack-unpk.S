/*
 * PACK and UNPK (MC68020 and later), both forms.
 *
 * M68000PRM PACK: the 16-bit source (Dx, or two bytes read through
 * -(Ax), -(Ax)) plus the adjustment word; bits 11-8 and 3-0 of the sum
 * become the destination byte (Dy[7:0], or one byte written through
 * -(Ay)).  UNPK: the source byte's two nibbles become bits 11-8 and 3-0 of
 * a word, plus the adjustment, written to Dy[15:0] or through -(Ay) as two
 * bytes.  Neither changes the CCR or the rest of Dy.
 *
 * Verdict in D7: 0 pass, otherwise the failing case; 9 a stray exception.
 * D6 holds the completion sentinel.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

        .text
        .globl  _start
_start:
        move.w  #0x2700,%sr
        lea     stack_top,%sp
        moveq   #9,%d7
        lea     vectors,%a0
        move.l  #halt,%d0
        move.w  #255,%d1
1:      move.l  %d0,(%a0)+
        dbra    %d1,1b
        lea     vectors,%a0
        movec   %a0,%vbr

/* 1: PACK D0,D1,#$49D8 with D0 = $10: $0010 + $49D8 = $49E8 -> $98.  The
 * rest of D1 and the CCR are unchanged. */
        moveq   #1,%d7
        move.l  #0x00000010,%d0
        move.l  #0xaabbcc00,%d1
        move.w  #0x1f,%ccr
        pack    %d0,%d1,#0x49d8
        move.w  %sr,%d2
        and.w   #0x1f,%d2
        cmp.w   #0x1f,%d2
        bne     halt
        cmp.l   #0xaabbcc98,%d1
        bne     halt

/* 2: PACK D0,D0,#$49D8, the corpus's own case: D0 = $00000098. */
        moveq   #2,%d7
        move.l  #0x00000010,%d0
        pack    %d0,%d0,#0x49d8
        cmp.l   #0x00000098,%d0
        bne     halt

/* 3: PACK -(A0),-(A1),#$CFD0 on "34" ($33 $34): $3334 + $CFD0 = $0304
 * -> $34, written below A1; A0 and A1 step down by 2 and 1. */
        moveq   #3,%d7
        lea     src+2,%a0
        lea     dst+1,%a1
        move.b  #0x33,src
        move.b  #0x34,src+1
        clr.b   dst
        move.w  #0,%ccr
        pack    -(%a0),-(%a1),#0xcfd0
        move.w  %sr,%d2
        and.w   #0x1f,%d2
        bne     halt
        cmpa.l  #src,%a0
        bne     halt
        cmpa.l  #dst,%a1
        bne     halt
        cmp.b   #0x34,dst
        bne     halt

/* 4: UNPK D0,D1,#$3030 with D0 = $34: $0304 + $3030 = $3334 in D1[15:0];
 * the rest of D1 and the CCR are unchanged. */
        moveq   #4,%d7
        move.l  #0xffffff34,%d0
        move.l  #0x12340000,%d1
        move.w  #0x1f,%ccr
        unpk    %d0,%d1,#0x3030
        move.w  %sr,%d2
        and.w   #0x1f,%d2
        cmp.w   #0x1f,%d2
        bne     halt
        cmp.l   #0x12343334,%d1
        bne     halt

/* 5: UNPK D0,D0,#$5E09, the corpus's own case: D0 = $10 -> $00005F09. */
        moveq   #5,%d7
        move.l  #0x00000010,%d0
        unpk    %d0,%d0,#0x5e09
        cmp.l   #0x00005f09,%d0
        bne     halt

/* 6: UNPK -(A0),-(A1),#0 on $97: $0907, written as two bytes below A1;
 * A0 and A1 step down by 1 and 2. */
        moveq   #6,%d7
        lea     src+1,%a0
        lea     dst+2,%a1
        move.b  #0x97,src
        clr.w   dst
        unpk    -(%a0),-(%a1),#0
        cmpa.l  #src,%a0
        bne     halt
        cmpa.l  #dst,%a1
        bne     halt
        cmp.w   #0x0907,dst
        bne     halt

        moveq   #0,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

        .data
        .balign 2
src:    .word   0
dst:    .word   0

        .bss
        .balign 4
vectors:
        .space  256*4
        .space  1024
stack_top:
