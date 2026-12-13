default rel
bits 64

%include "term_api.inc"

extern ExitProcess
extern GetModuleFileNameW, CreateProcessW, WaitForSingleObject, CloseHandle

VK_RETURN   equ 0x0D
PATH_CAP    equ 1024
SI_SIZE     equ 104             ; sizeof(STARTUPINFOW) on Win64

VK_ESCAPE   equ 0x1B
VK_UP       equ 0x26
VK_DOWN     equ 0x28

MENU_X      equ 20
MENU_Y      equ 10
MENU_GAP    equ 3


section .data
    title       db "    ASMRealm    ", 0
    subtitle    db "SELECT A GAME", 0

    game1       db "  Snake             ", 0
    game2       db "  Minesweeper       ", 0
    game3       db "  Breakout          ", 0
    game4       db "  2048              ", 0
    game5       db "  PathFill          ", 0

    games       dq game1, game2, game3, game4, game5
    GAME_COUNT  equ ($ - games) / 8

    ; Keep this list in the same order as the first playable entries.
    snake_exe       db "snake.exe", 0
    mines_exe       db "minesweeper.exe", 0
    breakout_exe    db "breakout.exe", 0
    puzzle_exe      db "2048.exe", 0
    pathfill_exe    db "pathfill.exe", 0

    executables     dq snake_exe, mines_exe, breakout_exe, puzzle_exe, pathfill_exe

    AVAILABLE_COUNT equ ($ - executables) / 8

    unavailable     db "This game is not available yet.", 0
    failed          db "Cannot launch game. Check the build folder.", 0
    wait_failed     db "Could not wait for game to finish.", 0
    message         dq 0
    selected        dd 0
    hint_bg         db 60 dup(' '), 0
    hint            db "UP/DOWN: Select | ENTER: Play | ESC: Exit", 0


section .bss
    startup resb SI_SIZE
    process_info resb 24    ; hProcess, hThread, process ID, thread ID
    exe_path resw PATH_CAP
    ev resb INPUT_EVENT_size


section .text
global main

main:
    push rbp
    mov rbp, rsp
    sub rsp, 80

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

    ; Draw status message
    mov rdx, [message]
    test rdx, rdx
    jz .draw_hint

    mov ecx, 25
    mov r8d, ATTR(COL_YELLOW, COL_BLACK)
    call term_draw_str_center

.draw_hint:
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

    cmp eax, VK_RETURN
    je .launch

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
    mov qword [message], 0
    cmp dword [selected], 0
    je .redraw

    dec dword [selected]
    jmp .redraw


.move_down:
    mov qword [message], 0
    cmp dword [selected], GAME_COUNT - 1
    je .redraw

    inc dword [selected]
    jmp .redraw


.launch:
    mov eax, [selected]
    cmp eax, AVAILABLE_COUNT
    jae .unavailable

    ; Locate the directory containing menu.exe, regardless of current directory.
    xor ecx, ecx
    lea rdx, [exe_path]
    mov r8d, PATH_CAP
    call GetModuleFileNameW
    cmp eax, PATH_CAP
    jae .path_error
    lea rdx, [exe_path]

.find_separator:
    test eax, eax
    jz .path_error
    cmp word [rdx + rax*2 - 2], 92    ; backslash
    je .append_name
    dec eax
    jmp .find_separator

.append_name:
    mov ecx, [selected]
    lea r8, [executables]
    mov r8, [r8 + rcx*8]

.copy_ascii:
    cmp eax, PATH_CAP
    jae .path_error
    movzx r9d, byte [r8]
    mov [rdx + rax*2], r9w
    inc r8
    inc eax
    test r9d, r9d
    jnz .copy_ascii


    ; Release the console before the game initializes its own terminal API.
    call term_shutdown
    mov qword [message], 0
    mov dword [startup], SI_SIZE     ; remaining fields zero-initialized in .bss
    lea rcx, [exe_path]              ; 1 application path
    xor edx, edx                     ; 2 command line
    xor r8d, r8d                     ; 3 process security
    xor r9d, r9d                     ; 4 thread security
    mov qword [rsp + 32], 0          ; 5 inherit handles
    mov qword [rsp + 40], 0          ; 6 default flags, same console
    mov qword [rsp + 48], 0          ; 7 inherit environment
    mov qword [rsp + 56], 0          ; 8 inherit working directory
    lea rax, [startup]
    mov [rsp + 64], rax              ; 9 STARTUPINFOW
    lea rax, [process_info]
    mov [rsp + 72], rax              ; 10 PROCESS_INFORMATION
    call CreateProcessW
    test eax, eax
    jz .launch_error

    mov rcx, [process_info + 8]
    call CloseHandle
    mov rcx, [process_info]
    mov edx, -1                      ; INFINITE
    call WaitForSingleObject
    test eax, eax
    jz .close_process
    lea rax, [wait_failed]
    mov [message], rax

.close_process:
    mov rcx, [process_info]
    call CloseHandle
    jmp .resume

.launch_error:
    lea rax, [failed]
    mov [message], rax

.resume:
    call term_init
    jmp .redraw                      ; selected is preserved

.unavailable:
    lea rax, [unavailable]
    mov [message], rax
    jmp .redraw

.path_error:
    lea rax, [failed]
    mov [message], rax
    jmp .redraw


.sleep:
    mov ecx, 10
    call term_sleep
    jmp .wait_input


.quit:
    call term_shutdown

    xor ecx, ecx
    call ExitProcess