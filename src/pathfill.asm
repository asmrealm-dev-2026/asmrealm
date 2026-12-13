; PathFill for ASMRealm (Win64 NASM)
default rel
bits 64
%include "term_api.inc"
extern ExitProcess
VK_RETURN   equ 0x0D
VK_LEFT     equ 0x25
VK_UP       equ 0x26
VK_RIGHT    equ 0x27
VK_DOWN     equ 0x28

; CP437 box drawing characters
LINE_H      equ 0xC4      ; ─
LINE_V      equ 0xB3      ; │
LINE_TL     equ 0xDA      ; ┌
LINE_TR     equ 0xBF      ; ┐
LINE_BL     equ 0xC0      ; └
LINE_BR     equ 0xD9      ; ┘

section .data
    %include "levels.inc"
    heading     db "PATHFILL",0
    level_text  db "LEVEL",0
    step_text   db "STEPS",0
    easy        db "EASY",0
    normal      db "NORMAL",0
    hard        db "HARD",0
    blocked_msg db "DEAD END!  Z: Undo   R: Reset",0
    early_msg   db "Fill all other cells before entering E.",0
    answer_msg  db "ANSWER   /   Press F1 to resume",0
    help1       db "WASD / Arrows: Move   Z: Undo   R: Reset", 0
    help2       db "P/N: Level   F1: Answer   ESC: Exit", 0

    win_msg     db "LEVEL COMPLETE! Press ENTER to continue.", 0
    final_msg   db "FINAL LEVEL COMPLETE!", 0

    legend      db "S = Start     E = End     # = Wall",0
    level_idx   dd 0
    show_steps  db 0
    player_pos  dd 0
    steps       dd 0
    game_won    db 0
    early_goal  db 0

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

    ; Reset game state
    mov dword [steps], 1
    mov byte [game_won], 0
    mov byte [early_goal], 0

    ; Clear visited array
    lea rdi, [visited]
    mov ecx, PF_STRIDE
    xor eax, eax
    cld
    rep stosb

    ; Mark starting position as visited
    mov eax, [player_pos]
    lea rdx, [visited]
    mov byte [rdx + rax], 1

    ; Push starting position into path
    mov [path], al

.draw:
    mov ecx, ATTR(COL_WHITE,COL_BLACK)
    call term_clear
    mov ecx, 1
    lea rdx, [heading]
    mov r8d, ATTR(COL_LIGHT_CYAN,COL_BLACK)
    call term_draw_str_center

    ; Row 3: level on the left, difficulty in the middle, progress on the right.
    mov ecx, 6
    mov edx, 3
    lea r8, [level_text]
    mov r9d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_str

    mov ecx, 12
    mov edx, 3
    mov r8d, [level_idx]
    inc r8d
    mov r9d, ATTR(COL_YELLOW,COL_BLACK)
    call term_draw_int

    mov ecx, 14
    mov edx, 3
    mov r8d, '/'
    mov r9d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_char

    mov ecx, 15
    mov edx, 3
    mov r8d, PF_COUNT
    mov r9d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_int

    mov ecx, 37
    mov edx, 3
    lea r8, [step_text]
    mov r9d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_str

    mov ecx, 43
    mov edx, 3
    mov r8d, [steps]
    mov r9d, ATTR(COL_YELLOW,COL_BLACK)
    call term_draw_int

    mov ecx, 45
    mov edx, 3
    mov r8d, '/'
    mov r9d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_char

    mov ecx, 46
    mov edx, 3
    mov r8d, r13d
    mov r9d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_int

    ; level_idx starts at 0. Keep the original groups of ten.
    mov eax, [level_idx]
    lea rdx, [easy]
    mov r8d, ATTR(COL_LIGHT_GREEN,COL_BLACK)
    cmp eax, PF_PER_TIER
    jb .tier
    lea rdx, [normal]
    mov r8d, ATTR(COL_YELLOW,COL_BLACK)
    cmp eax, 2 * PF_PER_TIER
    jb .tier
    lea rdx, [hard]
    mov r8d, ATTR(COL_LIGHT_RED,COL_BLACK)
.tier:
    mov ecx, 3
    call term_draw_str_center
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

    ; Keep starting position visible
    cmp r8d, 1
    je .check_start

    ; Check visited cell
    lea rax, [visited]
    cmp byte [rax + rbx], 1
    je .visited_cell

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

.visited_cell:
    mov r8d, '*'
    mov r9d, ATTR(COL_LIGHT_CYAN, COL_BLACK)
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

    ; Skip path drawing in answer mode
    cmp byte [show_steps], 1
    je .draw_status

    ; Start from path[1]
    mov ebx, 1

.draw_path:
    cmp ebx, [steps]
    jae .draw_corners

    ; Get two consecutive positions
    lea rax, [path]
    movzx ecx, byte [rax + rbx - 1]
    movzx edx, byte [rax + rbx]

    ; Ensure ECX is the smaller position
    cmp ecx, edx
    jbe .ordered
    xchg ecx, edx

.ordered:
    ; Calculate position difference
    sub edx, ecx
    mov edi, edx

    ; Calculate row and column
    mov eax, ecx
    xor edx, edx
    mov ecx, PF_SIDE
    div ecx

    ; Calculate screen coordinates
    imul r14d, edx, 6
    add r14d, 17

    imul r15d, eax, 4
    add r15d, 6

    ; Determine line direction
    cmp edi, 1
    je .horizontal

    cmp edi, PF_SIDE
    je .vertical

    jmp .next_path

.horizontal:
    mov edi, 5

.draw_horizontal:
    inc r14d

    mov ecx, r14d
    mov edx, r15d
    mov r8d, LINE_H
    mov r9d, ATTR(COL_LIGHT_CYAN, COL_BLACK)
    call term_draw_char

    dec edi
    jnz .draw_horizontal

    jmp .next_path

.vertical:
    mov edi, 3

.draw_vertical:
    inc r15d

    mov ecx, r14d
    mov edx, r15d
    mov r8d, LINE_V
    mov r9d, ATTR(COL_LIGHT_CYAN, COL_BLACK)
    call term_draw_char

    dec edi
    jnz .draw_vertical

.next_path:
    inc ebx
    jmp .draw_path

.draw_corners:
    mov ebx, 1

.corner_loop:
    ; Skip the last position (player)
    mov eax, [steps]
    dec eax
    cmp ebx, eax
    jae .draw_status

    ; Get previous, current and next positions
    lea rax, [path]
    movzx ecx, byte [rax + rbx - 1]
    movzx edx, byte [rax + rbx]
    movzx r8d, byte [rax + rbx + 1]

    ; Calculate relative directions
    sub ecx, edx
    sub r8d, edx

    ; Sum of directions
    add r8d, ecx

    ; Determine corner type
    cmp r8d, PF_SIDE + 1
    je .corner_tl

    cmp r8d, PF_SIDE - 1
    je .corner_tr

    cmp r8d, -PF_SIDE + 1
    je .corner_bl

    cmp r8d, -PF_SIDE - 1
    je .corner_br

    ; Straight line
    cmp ecx, 1
    je .straight_h

    cmp ecx, -1
    je .straight_h

    mov edi, LINE_V
    jmp .draw_corner

.straight_h:
    mov edi, LINE_H
    jmp .draw_corner

.corner_tl:
    mov edi, LINE_TL
    jmp .draw_corner

.corner_tr:
    mov edi, LINE_TR
    jmp .draw_corner

.corner_bl:
    mov edi, LINE_BL
    jmp .draw_corner

.corner_br:
    mov edi, LINE_BR

.draw_corner:
    ; Convert position to row and column
    mov eax, edx
    xor edx, edx
    mov ecx, PF_SIDE
    div ecx

    ; Calculate screen position
    imul ecx, edx, 6
    add ecx, 17

    imul edx, eax, 4
    add edx, 6

    ; Draw corner
    mov r8d, edi
    mov r9d, ATTR(COL_LIGHT_CYAN, COL_BLACK)
    call term_draw_char

    inc ebx
    jmp .corner_loop

.draw_status:
    cmp byte [show_steps], 1
    jne .check_win
    lea rdx, [answer_msg]
    mov r8d, ATTR(COL_LIGHT_CYAN,COL_BLACK)
    jmp .status_text

.check_win:
    ; Check victory state
    cmp byte [game_won], 1
    je .draw_win

    ; Check only immediate legal moves. No search for a complete solution.
    mov eax, [player_pos]
    xor edx, edx
    mov ecx, PF_SIDE
    div ecx
    mov ebx, edx                  ; column
    mov edi, [player_pos]
    lea eax, [rdi - PF_SIDE]
    call .can_move
    test ecx, ecx
    jnz .has_move
    lea eax, [rdi + PF_SIDE]
    call .can_move
    test ecx, ecx
    jnz .has_move
    test ebx, ebx
    jz .probe_right
    lea eax, [rdi - 1]
    call .can_move
    test ecx, ecx
    jnz .has_move
.probe_right:
    cmp ebx, PF_SIDE - 1
    je .blocked
    lea eax, [rdi + 1]
    call .can_move
    test ecx, ecx
    jnz .has_move
.blocked:
    lea rdx, [blocked_msg]
    mov r8d, ATTR(COL_LIGHT_RED,COL_BLACK)
    jmp .status_text
.has_move:
    lea rdx, [legend]
    mov r8d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    cmp byte [early_goal], 0
    je .status_text
    lea rdx, [early_msg]
    mov r8d, ATTR(COL_YELLOW,COL_BLACK)
.status_text:
    mov ecx, 25
    call term_draw_str_center
    jmp .draw_help

.draw_win:
    mov ecx, 25
    lea rdx, [win_msg]
    mov r8d, ATTR(COL_BLACK, COL_LIGHT_GREEN)

    ; Check final level
    cmp dword [level_idx], PF_COUNT - 1
    jne .show_win

    lea rdx, [final_msg]

.show_win:
    call term_draw_str_center

.draw_help:
    mov ecx, 27
    lea rdx, [help1]
    mov r8d, ATTR(COL_LIGHT_GRAY,COL_BLACK)
    call term_draw_str_center
    mov ecx, 29
    lea rdx, [help2]
    mov r8d, ATTR(COL_BLACK, COL_LIGHT_CYAN)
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

    ; Restart level
    cmp eax, 'R'
    je .change

    ; Disable movement and undo in answer mode
    cmp byte [show_steps], 1
    je .check_level_keys

    ; Undo
    cmp eax, 'Z'
    je .undo

    ; Backspace
    cmp eax, 0x08
    je .undo

    ; Disable movement after winning
    cmp byte [game_won], 1
    je .check_level_keys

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

.check_level_keys:
    ; Enter: advance after winning
    cmp eax, VK_RETURN
    je .advance

    ; N: next level
    cmp eax, 'N'
    je .next

    ; P: previous level
    cmp eax, 'P'
    jne .wait

    cmp dword [level_idx], 0
    je .wait

    dec dword [level_idx]
    jmp .change

.advance:
    cmp byte [game_won], 1
    jne .wait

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
    call .can_move
    test ecx, ecx
    jnz .accept_move
    ; Direction handlers already checked the boundaries.
    movzx ecx, byte [r12 + rax]
    cmp ecx, r13d
    jne .wait
    mov byte [early_goal], 1
    jmp .draw

; EAX = candidate index, preserved. Caller prevents horizontal wrapping.
; ECX = 1 if legal, otherwise 0. Clobbers RDX. No state changes.
.can_move:
    cmp eax, PF_STRIDE           ; unsigned comparison rejects negatives too
    jae .illegal
    lea rdx, [visited]
    cmp byte [rdx + rax], 0
    jne .illegal
    movzx ecx, byte [r12 + rax]
    test ecx, ecx
    jz .illegal
    cmp ecx, r13d
    jne .legal
    mov ecx, [steps]
    inc ecx
    cmp ecx, r13d
    jne .illegal
.legal:
    mov ecx, 1
    ret
.illegal:
    xor ecx, ecx
    ret

.accept_move:
    mov byte [early_goal], 0
    lea rdx, [visited]
    ; Mark as visited
    mov byte [rdx + rax], 1

    ; Push position into path
    mov ecx, [steps]
    lea rdx, [path]
    mov [rdx + rcx], al

    ; Update game state
    inc dword [steps]
    mov [player_pos], eax

    ; Check victory
    cmp dword [steps], r13d
    je .win

    jmp .draw

.win:
    mov byte [game_won], 1
    jmp .draw

.undo:
    mov byte [early_goal], 0
    ; Cannot undo the starting position
    cmp dword [steps], 1
    jbe .wait

    ; Remove current position from visited
    mov eax, [player_pos]
    lea rdx, [visited]
    mov byte [rdx + rax], 0

    ; Pop stack
    dec dword [steps]

    ; Get previous position
    mov ecx, [steps]
    dec ecx
    lea rdx, [path]
    movzx eax, byte [rdx + rcx]

    ; Restore player position
    mov [player_pos], eax
    mov byte [game_won], 0

    jmp .draw

.toggle:
    xor byte [show_steps], 1
    jmp .draw

.quit:
    call term_shutdown
    xor ecx, ecx
    call ExitProcess