default rel
bits 64

%include "term_api.inc"

extern ExitProcess

VK_ESCAPE   equ 0x1B
VK_UP       equ 0x26
VK_DOWN     equ 0x28

MENU_X      equ 20
MENU_Y      equ 10
MENU_GAP    equ 3

AVAILABLE_COUNT equ 2


section .data
    title       db "    ASMRealm    ", 0
    subtitle    db "SELECT A GAME", 0

    game1 db "  Snake             ", 0
    game2 db "  Minesweeper       ", 0
    game3 db "  2048              ", 0
    game4 db "  ???               ", 0
    game5 db "  ???               ", 0

    games       dq game1, game2, game3, game4, game5
    GAME_COUNT  equ ($ - games) / 8

    selected    dd 0
    
    hint_bg     db 60 dup(' '), 0
    hint        db "UP/DOWN: Select | ENTER: Play | ESC: Exit", 0


section .bss
    ev resb INPUT_EVENT_size


section .text
global main

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Initialize console
    call term_init

.redraw:

    ; Clear screen
    mov ecx, ATTR(COL_WHITE, COL_BLACK)
    call term_clear

    ; Draw title
    mov ecx, 4
    lea rdx, [title]
    mov r8d, ATTR(COL_BLACK, COL_YELLOW)
    call term_draw_str_center

    ; Draw subtitle
    mov ecx, 7
    lea rdx, [subtitle]
    mov r8d, ATTR(COL_LIGHT_CYAN, COL_BLACK)
    call term_draw_str_center


    ; Draw game list
    xor ebx, ebx

.draw_games:

    ; X position
    mov ecx, MENU_X

    ; Y position = MENU_Y + i * MENU_GAP
    imul edx, ebx, MENU_GAP
    add edx, MENU_Y

    ; Get game name
    lea rax, [games]
    mov r8, [rax + rbx*8]

    ; Default color
    mov r9d, ATTR(COL_WHITE, COL_BLACK)

    ; Check selected item
    cmp ebx, [selected]
    je .highlight

    ; Unavailable games
    cmp ebx, AVAILABLE_COUNT
    jl .draw_item

    mov r9d, ATTR(COL_DARK_GRAY, COL_BLACK)
    jmp .draw_item

.highlight:
    mov r9d, ATTR(COL_BLACK, COL_LIGHT_CYAN)

.draw_item:
    call term_draw_str

    inc ebx
    cmp ebx, GAME_COUNT
    jl .draw_games


    ; Draw hint background
    mov ecx, 29
    lea rdx, [hint_bg]
    mov r8d, ATTR(COL_BLACK, COL_LIGHT_GRAY)
    call term_draw_str_center

    ; Draw hint
    mov ecx, 29
    lea rdx, [hint]
    mov r8d, ATTR(COL_BLACK, COL_LIGHT_GRAY)
    call term_draw_str_center

    ; Display screen
    call term_present


.wait_input:
    lea rcx, [ev]
    call term_poll_input

    test eax, eax
    jz .sleep

    ; Check keyboard event
    cmp dword [ev + INPUT_EVENT.type], 1
    jne .wait_input

    ; Get key code
    movzx eax, word [ev + INPUT_EVENT.key_code]

    ; ESC to quit
    cmp eax, VK_ESCAPE
    je .quit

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

    jmp .wait_input


.move_up:
    cmp dword [selected], 0
    je .wait_input

    dec dword [selected]
    jmp .redraw


.move_down:
    cmp dword [selected], GAME_COUNT - 1
    je .wait_input

    inc dword [selected]
    jmp .redraw


.sleep:
    mov ecx, 10
    call term_sleep
    jmp .wait_input


.quit:
    call term_shutdown

    xor ecx, ecx
    call ExitProcess