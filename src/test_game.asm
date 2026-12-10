default rel
bits 64

%include "term_api.inc"

extern Sleep
extern ExitProcess

; Win32 Virtual Key Codes
VK_ESCAPE equ 0x1B
VK_LEFT   equ 0x25
VK_UP     equ 0x26
VK_RIGHT  equ 0x27
VK_DOWN   equ 0x28

; Win32 Console Color Attributes (bg << 4 | fg)
ATTR_BG      equ 0x1F   ; White text on Blue background
ATTR_HEADER  equ 0x70   ; Black text on Light Gray background
ATTR_PLAYER  equ 0x1E   ; Bright Yellow on Blue
ATTR_MARKER  equ 0x1C   ; Bright Red on Blue
ATTR_INFO    equ 0x1B   ; Bright Cyan on Blue

section .data
    str_title  db " TERM_API TEST SANDBOX ", 0
    str_help   db "Arrows/WASD: Move '@' | Left-Click: Paint '#' | Right-Click: Erase | ESC: Quit", 0
    str_mouse  db "Last Mouse Click: -- , -- (Btn: -)", 0

section .bss
    ev          resb INPUT_EVENT_size
    player_x    resq 1
    player_y    resq 1
    marker_x    resq 1
    marker_y    resq 1
    marker_char resb 1

section .text
global main

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32                 ; Shadow space for Win32 API calls

    ; Initialize terminal
    call term_init

    ; Initial state
    mov qword [player_x], COLS / 2
    mov qword [player_y], ROWS / 2
    mov qword [marker_x], -1
    mov qword [marker_y], -1
    mov byte  [marker_char], '#'

.game_loop:
    ; 1. Poll all pending input events
.poll_more:
    lea rcx, [ev]
    call term_poll_input
    test eax, eax
    jz .render                  ; Queue empty -> draw frame

    mov eax, [ev + INPUT_EVENT.type]
    cmp eax, 1
    je .on_key
    cmp eax, 2
    je .on_mouse
    jmp .poll_more

.on_key:
    movzx eax, word [ev + INPUT_EVENT.key_code]
    cmp eax, VK_ESCAPE
    je .quit

    cmp eax, VK_UP
    je .move_up
    cmp eax, 'W'
    je .move_up

    cmp eax, VK_DOWN
    je .move_down
    cmp eax, 'S'
    je .move_down

    cmp eax, VK_LEFT
    je .move_left
    cmp eax, 'A'
    je .move_left

    cmp eax, VK_RIGHT
    je .move_right
    cmp eax, 'D'
    je .move_right

    jmp .poll_more

.move_up:
    cmp qword [player_y], 2
    jle .poll_more
    dec qword [player_y]
    jmp .poll_more

.move_down:
    cmp qword [player_y], ROWS - 2
    jge .poll_more
    inc qword [player_y]
    jmp .poll_more

.move_left:
    cmp qword [player_x], 1
    jle .poll_more
    dec qword [player_x]
    jmp .poll_more

.move_right:
    cmp qword [player_x], COLS - 2
    jge .poll_more
    inc qword [player_x]
    jmp .poll_more

.on_mouse:
    ; Save clicked coordinates
    movzx eax, word [ev + INPUT_EVENT.mouse_x]
    mov [marker_x], rax
    movzx ecx, word [ev + INPUT_EVENT.mouse_y]
    mov [marker_y], rcx

    ; Format coordinates into str_mouse ("Last Mouse Click: XX , YY (Btn: B)")
    lea rdi, [str_mouse + 18]
    call write_2digits          ; EAX = mouse_x

    mov eax, ecx
    lea rdi, [str_mouse + 23]
    call write_2digits          ; EAX = mouse_y

    ; Check button (1 = Left, 2 = Right)
    mov eax, [ev + INPUT_EVENT.mouse_btn]
    test eax, 1
    jnz .left_click
    test eax, 2
    jnz .right_click
    jmp .poll_more

.left_click:
    mov byte [marker_char], '#'
    mov byte [str_mouse + 32], 'L'
    jmp .poll_more

.right_click:
    mov byte [marker_char], ' '
    mov byte [str_mouse + 32], 'R'
    jmp .poll_more

.render:
    ; Clear screen with Blue background
    mov ecx, ATTR_BG
    call term_clear

    ; Draw Header & Footer UI
    mov rcx, 2
    mov rdx, 0
    lea r8, [str_title]
    mov r9d, ATTR_HEADER
    call term_draw_str

    mov rcx, 1
    mov rdx, ROWS - 1
    lea r8, [str_mouse]
    mov r9d, ATTR_INFO
    call term_draw_str

    mov rcx, 1
    mov rdx, 1
    lea r8, [str_help]
    mov r9d, ATTR_BG
    call term_draw_str

    ; Draw Mouse Marker (if placed)
    cmp qword [marker_x], 0
    jl .draw_player
    mov rcx, [marker_x]
    mov rdx, [marker_y]
    movzx r8d, byte [marker_char]
    mov r9d, ATTR_MARKER
    call term_draw_char

.draw_player:
    ; Draw Player '@'
    mov rcx, [player_x]
    mov rdx, [player_y]
    mov r8d, '@'
    mov r9d, ATTR_PLAYER
    call term_draw_char

    ; Flush backbuffer to terminal
    call term_present

    ; ~60 FPS frame cap
    mov ecx, 16
    call Sleep
    jmp .game_loop

.quit:
    call term_shutdown
    xor ecx, ecx
    call ExitProcess

; Helper: writes 0..99 in EAX as 2 ASCII digits at [RDI]
write_2digits:
    xor edx, edx
    mov ebx, 10
    div ebx                     ; EAX = tens, EDX = ones
    add al, '0'
    add dl, '0'
    mov [rdi], al
    mov [rdi + 1], dl
    ret