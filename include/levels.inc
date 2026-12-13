; PathFill: include once in section .data. 0 = wall, 1 = start, max = goal.
; Each byte on the path stores its 1-based step. Rows run left to right.
PF_SIDE equ 5
PF_STRIDE equ PF_SIDE * PF_SIDE
PF_PER_TIER equ 10
pf_levels:
; Level 01 Easy | pool 001 | dead ends 1
    db  0,  0, 10,  9,  8
    db  0,  0, 11,  0,  7
    db  0, 13, 12,  0,  6
    db  0,  0,  1,  0,  5
    db  0,  0,  2,  3,  4
; Level 02 Easy | pool 002 | dead ends 1
    db  0,  0,  1,  0,  0
    db 14, 13,  2,  3,  0
    db 11, 12,  0,  4,  0
    db 10,  0,  6,  5,  0
    db  9,  8,  7,  0,  0
; Level 03 Easy | pool 005 | dead ends 2
    db  0,  5,  6,  7,  8
    db  1,  4,  0,  0,  9
    db  2,  3,  0,  0, 10
    db  0,  0,  0,  0, 11
    db  0,  0, 14, 13, 12
; Level 04 Easy | pool 009 | dead ends 2
    db  0,  9,  8,  7,  0
    db 11, 10, 15,  6,  5
    db 12, 13, 14,  0,  4
    db  0,  0,  0,  0,  3
    db  0,  0,  0,  1,  2
; Level 05 Easy | pool 013 | dead ends 4
    db 13, 12, 11, 10,  9
    db  2,  3,  4,  0,  8
    db  1,  0,  5,  6,  7
    db  0,  0,  0,  0,  0
    db  0,  0,  0,  0,  0
; Level 06 Easy | pool 017 | dead ends 6
    db  0,  4,  5,  6,  0
    db  0,  3,  0,  7,  0
    db  0,  2,  1,  8,  9
    db  0,  0,  0, 11, 10
    db  0,  0,  0, 12, 13
; Level 07 Easy | pool 021 | dead ends 6
    db  0, 10, 11, 12, 15
    db  8,  9,  0, 13, 14
    db  7,  6,  5,  4,  0
    db  0,  0,  0,  3,  0
    db  0,  0,  0,  2,  1
; Level 08 Easy | pool 026 | dead ends 7
    db  0,  0,  0,  0, 14
    db  0,  8,  9, 10, 13
    db  6,  7,  0, 11, 12
    db  5,  2,  1,  0,  0
    db  4,  3,  0,  0,  0
; Level 09 Easy | pool 030 | dead ends 10
    db  7,  6,  5,  4,  3
    db  8,  9,  0,  1,  2
    db 15, 10,  0,  0,  0
    db 14, 11,  0,  0,  0
    db 13, 12,  0,  0,  0
; Level 10 Easy | pool 035 | dead ends 12
    db  0,  0, 11, 12, 13
    db  0,  0, 10,  9, 14
    db  0,  0,  0,  8,  0
    db  0,  1,  2,  7,  6
    db  0,  0,  3,  4,  5
; Level 11 Normal | pool 036 | dead ends 14
    db  0,  6,  5,  4,  3
    db  8,  7,  0,  1,  2
    db  9, 10, 11,  0,  0
    db 16, 13, 12,  0,  0
    db 15, 14,  0,  0,  0
; Level 12 Normal | pool 040 | dead ends 17
    db  9,  8,  7,  6,  5
    db 10,  1,  2,  3,  4
    db 11,  0,  0,  0,  0
    db 12, 13,  0,  0,  0
    db 15, 14,  0,  0,  0
; Level 13 Normal | pool 044 | dead ends 21
    db 13, 12, 11, 10,  0
    db  2,  3,  4,  9,  8
    db  1,  0,  5,  6,  7
    db  0,  0,  0,  0,  0
    db  0,  0,  0,  0,  0
; Level 14 Normal | pool 048 | dead ends 24
    db  0,  0,  0,  0,  0
    db  0,  0,  0, 13,  0
    db  0,  0,  0, 12, 11
    db  4,  5,  6,  7, 10
    db  3,  2,  1,  8,  9
; Level 15 Normal | pool 052 | dead ends 30
    db  1,  0,  5,  6,  7
    db  2,  3,  4,  9,  8
    db  0,  0,  0, 10, 11
    db  0,  0,  0, 13, 12
    db  0,  0,  0, 14, 15
; Level 16 Normal | pool 056 | dead ends 34
    db  0,  0,  0,  0,  0
    db 14,  0,  0,  0,  0
    db 13,  0,  0,  2,  3
    db 12,  9,  8,  1,  4
    db 11, 10,  7,  6,  5
; Level 17 Normal | pool 060 | dead ends 38
    db  0,  0,  5,  6,  0
    db 18,  0,  4,  7,  8
    db 17,  0,  3,  0,  9
    db 16,  1,  2, 11, 10
    db 15, 14, 13, 12,  0
; Level 18 Normal | pool 064 | dead ends 43
    db  0,  0,  9,  8,  7
    db  0, 11, 10,  5,  6
    db  0, 12, 13,  4,  0
    db  0,  0, 14,  3,  2
    db  0,  0, 15, 16,  1
; Level 19 Normal | pool 067 | dead ends 55
    db  1,  2,  3,  6,  7
    db  0,  0,  4,  5,  8
    db 15, 14, 13,  0,  9
    db 16,  0, 12, 11, 10
    db 17, 18, 19, 20, 21
; Level 20 Normal | pool 075 | dead ends 89
    db  0, 17, 16, 15, 14
    db  0,  0, 11, 12, 13
    db  8,  9, 10,  1,  0
    db  7,  6,  3,  2,  0
    db  0,  5,  4,  0,  0
; Level 21 Hard | pool 076 | dead ends 92
    db 18, 17, 16, 15, 14
    db  7,  8,  9, 10, 13
    db  6,  1,  0, 11, 12
    db  5,  2,  0,  0,  0
    db  4,  3,  0,  0,  0
; Level 22 Hard | pool 079 | dead ends 119
    db 17, 16, 15, 14, 13
    db 18, 19, 20, 11, 12
    db  0,  0,  0, 10,  9
    db  0,  5,  6,  7,  8
    db  0,  4,  3,  2,  1
; Level 23 Hard | pool 082 | dead ends 128
    db  2,  3,  0,  0,  0
    db  1,  4,  0, 10, 11
    db 20,  5,  0,  9, 12
    db 19,  6,  7,  8, 13
    db 18, 17, 16, 15, 14
; Level 24 Hard | pool 085 | dead ends 141
    db  7,  8,  9, 10, 11
    db  6, 17, 16, 15, 12
    db  5, 18,  1, 14, 13
    db  4,  3,  2,  0,  0
    db  0,  0,  0,  0,  0
; Level 25 Hard | pool 088 | dead ends 150
    db  0,  0,  0,  0,  0
    db  0,  7,  6,  3,  2
    db  0,  8,  5,  4,  1
    db  0,  9, 10, 13, 14
    db  0,  0, 11, 12, 15
; Level 26 Hard | pool 091 | dead ends 180
    db  0,  0,  0,  0,  0
    db  0,  0,  2,  3,  0
    db 15, 14,  1,  4,  5
    db 16, 13, 10,  9,  6
    db 17, 12, 11,  8,  7
; Level 27 Hard | pool 094 | dead ends 227
    db  0,  0,  0,  3,  2
    db  0,  0,  0,  4,  1
    db  0, 11, 10,  5,  6
    db 13, 12,  9,  8,  7
    db 14, 15, 16, 17, 18
; Level 28 Hard | pool 096 | dead ends 345
    db  0, 11, 12, 13,  0
    db  0, 10,  9, 14,  0
    db  4,  5,  8, 15,  0
    db  3,  6,  7, 16,  0
    db  2,  1,  0, 17, 18
; Level 29 Hard | pool 097 | dead ends 367
    db  0, 15, 14,  1,  2
    db  0, 16, 13, 12,  3
    db  0, 17,  0, 11,  4
    db 19, 18,  9, 10,  5
    db 20, 21,  8,  7,  6
; Level 30 Hard | pool 100 | dead ends 723
    db  0,  5,  6,  9, 10
    db  3,  4,  7,  8, 11
    db  2, 19, 18,  0, 12
    db  1, 20, 17, 16, 13
    db 22, 21,  0, 15, 14
PF_COUNT equ ($ - pf_levels) / PF_STRIDE
