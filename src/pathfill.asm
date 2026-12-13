; PathFill stage 1: board viewer for ASMRealm. Build with -I include/
default rel
bits 64
%include "term_api.inc"
extern ExitProcess
VK_LEFT  equ 0x25
VK_UP    equ 0x26
VK_RIGHT equ 0x27
VK_DOWN  equ 0x28

section .data
    %include "levels.inc"
    heading     db "PATHFILL   /   LEVEL",0
    help        db "P/N: Level   F1: Answer   ESC: Exit",0
    legend      db "S = Start     E = End     # = Wall",0
    level_idx   dd 0
    show_steps  db 0
    player_pos  dd 0
    steps       dd 0
    game_won    db 0

section .bss
    ev resb INPUT_EVENT_size
    visited     resb PF_STRIDE
    path        resb PF_STRIDE

section .text
    global main

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    call term_init

.load:
    ; r12 = address of this board. r13d = goal step number.
    mov eax, [level_idx]
    imul eax, PF_STRIDE
    lea r12, [pf_levels]
    add r12, rax
    xor r13d, r13d
    xor ebx, ebx

.scan:
    movzx eax, byte [r12 + rbx]

    ; Find starting position
    cmp eax, 1
    jne .check_max

    mov [player_pos], ebx

.check_max:
    ; Find maximum value
    cmp eax, r13d
    cmova r13d, eax

    inc ebx
    cmp ebx, PF_STRIDE
    jb .scan

.draw:
    mov ecx, ATTR(COL_WHITE,COL_BLACK)
    call term_clear
    mov ecx, 17
    mov edx, 2
    lea r8, [heading]
    mov r9d, ATTR(COL_LIGHT_CYAN,COL_BLACK)
    call term_draw_str
    mov ecx, 39
    mov edx, 2
    mov r8d, [level_idx]
    inc r8d
    mov r9d, ATTR(COL_YELLOW,COL_BLACK)
    call term_draw_int
    xor ebx, ebx

.cell:
    ; Get row and column
    mov eax, ebx
    xor edx, edx
    mov ecx, PF_SIDE
    div ecx

    ; Calculate screen position
    imul ecx, edx, 6
    add ecx, 17
    imul edx, eax, 4
    add edx, 6

    ; Get cell value
    movzx r8d, byte [r12 + rbx]
    mov r9d, ATTR(COL_WHITE, COL_BLACK)

    ; Check wall
    test r8d, r8d
    jz .wall

    ; Check player position
    cmp byte [show_steps], 0
    jne .check_start

    cmp ebx, [player_pos]
    je .player

.check_start:
    cmp r8d, 1
    jne .goal
    mov r9d, ATTR(COL_LIGHT_GREEN,COL_BLACK)
    jmp .symbol

.goal:
    cmp r8d, r13d
    jne .symbol
    mov r9d, ATTR(COL_LIGHT_RED,COL_BLACK)

.symbol:
    cmp byte [show_steps], 0
    jne .number
    cmp r8d, 1
    je .start
    cmp r8d, r13d
    je .end
    mov r8d, '.'
    jmp .char

.start:
    mov r8d, 'S'
    jmp .char

.end:
    mov r8d, 'E'
    jmp .char

.player:
    mov r8d, '@'
    mov r9d, ATTR(COL_YELLOW, COL_BLACK)
    jmp .char

.wall:
    mov r8d, '#'
    mov r9d, ATTR(COL_DARK_GRAY,COL_BLACK)

.char:
    call term_draw_char
    jmp .next_cell

.number:
    call term_draw_int

.next_cell:
    inc ebx
    cmp ebx, PF_STRIDE
    jb .cell
    mov ecx, 25
    lea rdx, [legend]
    mov r8d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_str_center
    mov ecx, 28
    lea rdx, [help]
    mov r8d, ATTR(COL_BLACK,COL_LIGHT_CYAN)
    call term_draw_str_center
    call term_present

.wait:
    lea rcx, [ev]
    call term_poll_input
    test eax, eax
    jnz .event
    mov ecx, 10
    call term_sleep
    jmp .wait

.event:
    cmp dword [ev + INPUT_EVENT.type], 1
    jne .wait
    movzx eax, word [ev + INPUT_EVENT.key_code]
    cmp eax, 0x1B
    je .quit
    cmp eax, 0x70
    je .toggle

    ; Move up
    cmp eax, VK_UP
    je .move_up
    cmp eax, 'W'
    je .move_up

    ; Move down
    cmp eax, VK_DOWN
    je .move_down
    cmp eax, 'S'
    je .move_down

    ; Move left
    cmp eax, VK_LEFT
    je .move_left
    cmp eax, 'A'
    je .move_left

    ; Move right
    cmp eax, VK_RIGHT
    je .move_right
    cmp eax, 'D'
    je .move_right

    cmp eax, 'N'
    je .next
    cmp eax, 'P'
    jne .wait

    cmp dword [level_idx], 0
    je .wait
    dec dword [level_idx]
    jmp .change

.next:
    cmp dword [level_idx], PF_COUNT - 1
    jae .wait
    inc dword [level_idx]

.change:
    mov byte [show_steps], 0
    jmp .load

.move_up:
    mov eax, [player_pos]

    ; Check top boundary
    cmp eax, PF_SIDE
    jb .wait

    sub eax, PF_SIDE
    jmp .try_move

.move_down:
    mov eax, [player_pos]

    ; Check bottom boundary
    cmp eax, PF_STRIDE - PF_SIDE
    jae .wait

    add eax, PF_SIDE
    jmp .try_move

.move_left:
    mov eax, [player_pos]

    ; Calculate column
    xor edx, edx
    mov ecx, PF_SIDE
    div ecx

    ; Check left boundary
    cmp edx, 0
    je .wait

    mov eax, [player_pos]
    dec eax
    jmp .try_move

.move_right:
    mov eax, [player_pos]

    ; Calculate column
    xor edx, edx
    mov ecx, PF_SIDE
    div ecx

    ; Check right boundary
    cmp edx, PF_SIDE - 1
    je .wait

    mov eax, [player_pos]
    inc eax
    jmp .try_move

.try_move:
    ; Check wall
    cmp byte [r12 + rax], 0
    je .wait

    ; Update player position
    mov [player_pos], eax
    jmp .draw

.toggle:
    xor byte [show_steps], 1
    jmp .draw

.quit:
    call term_shutdown
    xor ecx, ecx
    call ExitProcess
