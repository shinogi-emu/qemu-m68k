/*
 * Memory shifts: ASL, ASR, LSL and LSR on a word in memory, over EA modes
 * whose mode field has bit 0 (opcode bit 3) clear and set.
 *
 * In "1110 0tt d 11 <ea>" the shift type is tt (bits 10-9: 00 arithmetic,
 * 01 logical); opcode bit 3 is the low bit of the EA mode.  M68000PRM
 * ASL/ASR: V is set if the most significant bit is changed at any time
 * during the shift (ASL), and cleared by ASR, LSL and LSR; X and C get the
 * bit shifted out; ASR keeps the sign bit, LSR shifts in zero.
 *
 * Each case shifts the word at buf through one EA mode and checks the word
 * and X/N/Z/V/C.  Verdict in D7: 0 pass, otherwise the failing case; D6
 * holds the completion sentinel.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

/* Run \op on the word at buf (set to \in first), check \out and CCR \ccr. */
        .macro  CASE n, op, in, out, ccr
        moveq   #\n,%d7
        lea     buf,%a0
        move.w  #\in,buf
        moveq   #0,%d1
        move.w  %d1,%ccr
        \op
        move.w  %sr,%d0
        and.w   #0x1f,%d0
        cmp.w   #\ccr,%d0
        bne     halt
        cmp.w   #\out,buf
        bne     halt
        .endm

        .text
        .globl  _start
_start:
        lea     stack_top,%sp
        /* ASR.W keeps the sign bit: $8002 -> $C001, N, V clear */
        CASE    1, "asr.w (%a0)", 0x8002, 0xc001, 0x08          /* mode 2 */
        CASE    2, "asr.w (%a0)+", 0x8002, 0xc001, 0x08         /* mode 3 */
        CASE    3, "asr.w 0(%a0)", 0x8002, 0xc001, 0x08         /* mode 5 */
        CASE    4, "asr.w buf", 0x8002, 0xc001, 0x08            /* mode 7 */
        /* LSR.W shifts in zero: $8002 -> $4001 */
        CASE    5, "lsr.w (%a0)", 0x8002, 0x4001, 0x00
        CASE    6, "lsr.w (%a0)+", 0x8002, 0x4001, 0x00
        CASE    7, "lsr.w 0(%a0,%d1.w)", 0x8002, 0x4001, 0x00   /* mode 6 */
        CASE    8, "lsr.w buf", 0x8002, 0x4001, 0x00
        /* ASL.W sets V when the top bit changes: $4000 -> $8000, N V */
        CASE    9, "asl.w (%a0)", 0x4000, 0x8000, 0x0a
        CASE    10, "asl.w (%a0)+", 0x4000, 0x8000, 0x0a
        CASE    11, "asl.w 0(%a0)", 0x4000, 0x8000, 0x0a
        CASE    12, "asl.w 0(%a0,%d1.w)", 0x4000, 0x8000, 0x0a
        /* ...and not when it does not: $C000 -> $8000, X N C */
        CASE    13, "asl.w (%a0)", 0xc000, 0x8000, 0x19
        CASE    14, "asl.w (%a0)+", 0xc000, 0x8000, 0x19
        /* LSL.W never sets V: $4000 -> $8000, N */
        CASE    15, "lsl.w (%a0)", 0x4000, 0x8000, 0x08
        CASE    16, "lsl.w (%a0)+", 0x4000, 0x8000, 0x08
        CASE    17, "lsl.w 0(%a0)", 0x4000, 0x8000, 0x08
        moveq   #0,%d7
halt:
        move.l  #0x5A5A5A5A,%d6         /* completion sentinel */
        stop    #0x2700

        .data
        .balign 2
buf:    .word   0

        .bss
        .balign 4
        .space  1024
stack_top:
