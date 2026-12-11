default rel
bits 64

%include "term_api.inc"

extern ExitProcess

; Win32 Virtual Key Codes
VK_ESCAPE equ 0x1B
VK_SPACE  equ 0x20
VK_LEFT   equ 0x25
VK_UP     equ 0x26
VK_RIGHT  equ 0x27
VK_DOWN   equ 0x28

; Directions
DIR_UP    equ 0
DIR_DOWN  equ 1
DIR_LEFT  equ 2
DIR_RIGHT equ 3

; Arena Bounds (Row 0 = HUD, Row 1..ROWS-1 = Boxed Arena)
BOX_X        equ 0
BOX_Y        equ 1
BOX_W        equ COLS
BOX_H        equ ROWS - 1

ARENA_LEFT   equ BOX_X + 1
ARENA_RIGHT  equ BOX_X + BOX_W - 2
ARENA_TOP    equ BOX_Y + 1
ARENA_BOTTOM equ BOX_Y + BOX_H - 2
MAX_LEN      equ 1024

; Console Color Attributes using ATTR(fg, bg)
ATTR_BG        equ ATTR(COL_LIGHT_GRAY, COL_BLACK)
ATTR_BORDER    equ ATTR(COL_CYAN, COL_BLACK)
ATTR_HUD       equ ATTR(COL_BLACK, COL_LIGHT_GRAY)
ATTR_HEAD      equ ATTR(COL_LIGHT_GREEN, COL_BLACK)
ATTR_BODY      equ ATTR(COL_GREEN, COL_BLACK)
ATTR_FOOD      equ ATTR(COL_LIGHT_RED, COL_BLACK)
ATTR_GAMEOVER  equ ATTR(COL_WHITE, COL_RED)

section .data
    str_hud_bg   db "                                                            ", 0
    str_hud_lbl  db " SNAKE | Score: ", 0
    str_hud_help db "| WASD/Arrows: Move | ESC: Quit", 0
    str_gameover db " GAME OVER! | SPACE: Restart | ESC: Quit ", 0

section .bss
    ev          resb INPUT_EVENT_size
    snake_x     resw MAX_LEN
    snake_y     resw MAX_LEN
    head_idx    resd 1
    tail_idx    resd 1
    snake_len   resd 1

    cur_dir     resd 1
    next_dir    resd 1
    food_x      resw 1
    food_y      resw 1

    score       resd 1
    game_over   resb 1
    last_tick   resq 1

section .text
global main

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    call term_init
    call reset_game

.game_loop:
    ; 1. Drain input queue
.poll_loop:
    lea rcx, [ev]
    call term_poll_input
    test eax, eax
    jz .update

    cmp dword [ev + INPUT_EVENT.type], 1
    jne .poll_loop

    movzx eax, word [ev + INPUT_EVENT.key_code]
    cmp eax, VK_ESCAPE
    je .quit

    cmp byte [game_over], 1
    je .check_restart

    ; Direction controls (prevent 180-degree reversal against cur_dir)
    cmp eax, VK_UP
    je .try_up
    cmp eax, 'W'
    je .try_up

    cmp eax, VK_DOWN
    je .try_down
    cmp eax, 'S'
    je .try_down

    cmp eax, VK_LEFT
    je .try_left
    cmp eax, 'A'
    je .try_left

    cmp eax, VK_RIGHT
    je .try_right
    cmp eax, 'D'
    je .try_right
    jmp .poll_loop

.try_up:
    cmp dword [cur_dir], DIR_DOWN
    je .poll_loop
    mov dword [next_dir], DIR_UP
    jmp .poll_loop

.try_down:
    cmp dword [cur_dir], DIR_UP
    je .poll_loop
    mov dword [next_dir], DIR_DOWN
    jmp .poll_loop

.try_left:
    cmp dword [cur_dir], DIR_RIGHT
    je .poll_loop
    mov dword [next_dir], DIR_LEFT
    jmp .poll_loop

.try_right:
    cmp dword [cur_dir], DIR_LEFT
    je .poll_loop
    mov dword [next_dir], DIR_RIGHT
    jmp .poll_loop

.check_restart:
    cmp eax, VK_SPACE
    jne .poll_loop
    call reset_game
    jmp .poll_loop

    ; 2. Fixed-timestep movement (~100ms per step)
.update:
    cmp byte [game_over], 1
    je .render

    call term_ticks
    mov rcx, rax
    sub rcx, [last_tick]
    cmp rcx, 100
    jl .render
    mov [last_tick], rax

    call step_snake

    ; 3. Render frame
.render:
    call render_game
    mov ecx, 16
    call term_sleep
    jmp .game_loop

.quit:
    call term_shutdown
    xor ecx, ecx
    call ExitProcess

; ---------------------------------------------------------------------------
; reset_game: Initializes snake at center, resets score, spawns first food
; ---------------------------------------------------------------------------
reset_game:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov dword [score], 0
    mov byte  [game_over], 0
    mov dword [cur_dir], DIR_RIGHT
    mov dword [next_dir], DIR_RIGHT
    mov dword [snake_len], 3
    mov dword [tail_idx], 0
    mov dword [head_idx], 2

    ; Place 3 initial segments horizontally at center
    mov ax, COLS / 2
    mov dx, ROWS / 2

    sub ax, 2
    mov [snake_x], ax
    mov [snake_y], dx

    inc ax
    mov [snake_x + 2], ax
    mov [snake_y + 2], dx

    inc ax
    mov [snake_x + 4], ax
    mov [snake_y + 4], dx

    call spawn_food
    call term_ticks
    mov [last_tick], rax

    leave
    ret

; ---------------------------------------------------------------------------
; step_snake: Advances snake by 1 tile and checks wall/self/food collisions
; ---------------------------------------------------------------------------
step_snake:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    sub rsp, 32

    ; Commit queued direction
    mov eax, [next_dir]
    mov [cur_dir], eax

    ; Load current head position
    mov esi, [head_idx]
    lea rbx, [snake_x]
    movzx ecx, word [rbx + rsi * 2]     ; new_x
    lea rbx, [snake_y]
    movzx edx, word [rbx + rsi * 2]     ; new_y

    cmp eax, DIR_UP
    je .step_up
    cmp eax, DIR_DOWN
    je .step_down
    cmp eax, DIR_LEFT
    je .step_left
    inc ecx                             ; DIR_RIGHT
    jmp .check_bounds
.step_up:
    dec edx
    jmp .check_bounds
.step_down:
    inc edx
    jmp .check_bounds
.step_left:
    dec ecx

.check_bounds:
    cmp ecx, ARENA_LEFT
    jl .die
    cmp ecx, ARENA_RIGHT
    jg .die
    cmp edx, ARENA_TOP
    jl .die
    cmp edx, ARENA_BOTTOM
    jg .die

    ; Check self-collision against all active segments
    call check_on_snake
    test eax, eax
    jnz .die

    ; Advance head ring index
    mov eax, [head_idx]
    inc eax
    and eax, MAX_LEN - 1
    mov [head_idx], eax

    lea rbx, [snake_x]
    mov [rbx + rax * 2], cx
    lea rbx, [snake_y]
    mov [rbx + rax * 2], dx

    ; Check food collision
    cmp cx, [food_x]
    jne .move_tail
    cmp dx, [food_y]
    jne .move_tail

    ; Ate food: grow snake, increment score, spawn new food
    inc dword [snake_len]
    add dword [score], 10
    call spawn_food
    jmp .done

.move_tail:
    ; Did not eat: advance tail ring index
    mov eax, [tail_idx]
    inc eax
    and eax, MAX_LEN - 1
    mov [tail_idx], eax
    jmp .done

.die:
    mov byte [game_over], 1

.done:
    add rsp, 32
    pop rsi
    pop rbx
    leave
    ret

; ---------------------------------------------------------------------------
; check_on_snake: Returns EAX = 1 if (CX, DX) overlaps any snake segment
; ---------------------------------------------------------------------------
check_on_snake:
    push rbx
    push rsi
    push rdi

    mov edi, [tail_idx]
    mov esi, [snake_len]
.loop:
    test esi, esi
    jz .not_found

    lea rbx, [snake_x]
    cmp cx, [rbx + rdi * 2]
    jne .next
    lea rbx, [snake_y]
    cmp dx, [rbx + rdi * 2]
    je .found

.next:
    inc edi
    and edi, MAX_LEN - 1
    dec esi
    jmp .loop

.found:
    mov eax, 1
    jmp .ret
.not_found:
    xor eax, eax
.ret:
    pop rdi
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; spawn_food: Picks a random empty tile inside the arena via term_rand_range
; ---------------------------------------------------------------------------
spawn_food:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    sub rsp, 32

.retry:
    mov rcx, ARENA_LEFT
    mov rdx, ARENA_RIGHT
    call term_rand_range
    mov r12, rax                        ; candidate X

    mov rcx, ARENA_TOP
    mov rdx, ARENA_BOTTOM
    call term_rand_range
    mov r13, rax                        ; candidate Y

    mov rcx, r12
    mov rdx, r13
    call check_on_snake
    test eax, eax
    jnz .retry

    mov [food_x], r12w
    mov [food_y], r13w

    add rsp, 32
    pop r13
    pop r12
    leave
    ret

; ---------------------------------------------------------------------------
; render_game: Draws HUD, arena border, food, snake segments, and Game Over
; ---------------------------------------------------------------------------
render_game:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    push rdi
    sub rsp, 48                         ; 32 shadow + 16 stack args for term_draw_box

    mov ecx, ATTR_BG
    call term_clear

    ; 1. Draw HUD bar on Row 0
    xor ecx, ecx
    xor edx, edx
    lea r8, [str_hud_bg]
    mov r9d, ATTR_HUD
    call term_draw_str

    xor ecx, ecx
    xor edx, edx
    lea r8, [str_hud_lbl]
    mov r9d, ATTR_HUD
    call term_draw_str

    mov rcx, 16                         ; Right after " SNAKE | Score: "
    xor edx, edx
    mov r8d, [score]
    mov r9d, ATTR_HUD
    call term_draw_int

    mov rcx, 23
    xor edx, edx
    lea r8, [str_hud_help]
    mov r9d, ATTR_HUD
    call term_draw_str

    ; 2. Draw Arena Border Box
    mov rcx, BOX_X
    mov rdx, BOX_Y
    mov r8, BOX_W
    mov r9, BOX_H
    mov qword [rsp + 32], ATTR_BORDER
    mov qword [rsp + 40], BOX_DOUBLE
    call term_draw_box

    ; 3. Draw Food
    movzx ecx, word [food_x]
    movzx edx, word [food_y]
    mov r8d, '*'
    mov r9d, ATTR_FOOD
    call term_draw_char

    ; 4. Draw Snake segments from tail to head
    mov edi, [tail_idx]
    mov esi, [snake_len]
.snake_loop:
    test esi, esi
    jz .check_gameover

    lea rbx, [snake_x]
    movzx ecx, word [rbx + rdi * 2]
    lea rbx, [snake_y]
    movzx edx, word [rbx + rdi * 2]

    cmp edi, [head_idx]
    je .is_head
    mov r8d, 'o'
    mov r9d, ATTR_BODY
    jmp .draw_seg
.is_head:
    mov r8d, '@'
    mov r9d, ATTR_HEAD
.draw_seg:
    call term_draw_char

    inc edi
    and edi, MAX_LEN - 1
    dec esi
    jmp .snake_loop

    ; 5. Draw Centered Game Over Banner if dead
.check_gameover:
    cmp byte [game_over], 1
    jne .present

    mov rcx, ROWS - 1
    lea rdx, [str_gameover]
    mov r8d, ATTR_GAMEOVER
    call term_draw_str_center

.present:
    call term_present

    add rsp, 48
    pop rdi
    pop rsi
    pop rbx
    leave
    ret