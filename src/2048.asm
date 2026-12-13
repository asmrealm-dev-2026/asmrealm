; ===========================================================================
; 2048 - written against term_api (NASM, Windows x64)
;
; Controls : Arrow keys / WASD = slide tiles
;            R or SPACE        = new game
;            ESC               = quit
;
; Uses only plain ASCII + colour attributes (no CP437 box characters), so it
; renders correctly on any console code page.
;
; Board storage: 16 bytes, each byte is the EXPONENT of the tile
;                (0 = empty, 1 = "2", 2 = "4", ... 11 = "2048").
; ===========================================================================
default rel
bits 64

%include "term_api.inc"

extern ExitProcess

; --- Layout (screen is COLS x ROWS = 60 x 30) ------------------------------
BOARD_X   equ 9                 ; left edge of board panel
BOARD_Y   equ 5                 ; top edge of board panel
TILE_W    equ 9
TILE_H    equ 3
PITCH_X   equ TILE_W + 1        ; tile width + 1 gap column
PITCH_Y   equ TILE_H + 1        ; tile height + 1 gap row
PANEL_W   equ 4 * PITCH_X + 1   ; 41
PANEL_H   equ 4 * PITCH_Y + 1   ; 17

; --- Virtual key codes -----------------------------------------------------
VK_ESCAPE equ 0x1B
VK_SPACE  equ 0x20
VK_LEFT   equ 0x25
VK_UP     equ 0x26
VK_RIGHT  equ 0x27
VK_DOWN   equ 0x28

; Move directions (index into the dir_* tables)
DIR_LEFT  equ 0
DIR_RIGHT equ 1
DIR_UP    equ 2
DIR_DOWN  equ 3

section .data
    str_title db "2 0 4 8", 0
    str_score db "SCORE", 0
    str_best  db "BEST", 0
    str_over  db " GAME OVER - press R to restart ", 0
    str_won   db "You made 2048!  Keep going for a higher score.", 0
    str_help  db "Arrows / WASD: move    R or SPACE: new game    ESC: quit", 0

    ; For each direction: first cell of line 0, distance between lines,
    ; and step along a line (towards the wall the tiles slide to).
    dir_base    db 0,  3,  0, 12
    dir_lstride db 4,  4,  1,  1
    dir_step    db 1, -1,  4, -4

    ; Console attribute (bg<<4 | fg) for each tile exponent 0..17
    tile_attr   db 0x00                         ; empty
                db 0x70, 0xF0, 0x6F, 0xE0       ; 2, 4, 8, 16
                db 0xCF, 0x4F, 0xB0, 0x3F       ; 32, 64, 128, 256
                db 0xA0, 0x2F, 0xDF             ; 512, 1024, 2048
                db 0x5F, 0x5F, 0x5F, 0x5F, 0x5F, 0x5F ; 4096 .. 131072

section .bss
    ev        resb 16           ; INPUT_EVENT
    board     resb 16
    tmpline   resb 8
    score     resd 1
    best      resd 1
    moved     resb 1            ; set to 1 if a move changed the board
    gameover  resb 1
    won       resb 1

section .text
global main

; ---------------------------------------------------------------------------
main:
    sub rsp, 40                 ; 32-byte shadow space + 8-byte alignment

    call term_init
    mov dword [best], 0
    call new_game

.loop:
    call render

.poll:
    lea rcx, [ev]
    call term_poll_input
    test eax, eax
    jnz .got_event
    mov ecx, 10                 ; nothing pending: don't spin the CPU
    call term_sleep
    jmp .poll

.got_event:
    cmp dword [ev + INPUT_EVENT.type], KEY_EVENT
    jne .poll                   ; ignore mouse clicks
    movzx eax, word [ev + INPUT_EVENT.key_code]

    cmp eax, VK_ESCAPE
    je .quit
    cmp eax, 'R'
    je .restart
    cmp eax, VK_SPACE
    je .restart

    cmp byte [gameover], 0
    jne .poll                   ; no moves once the game is over

    mov ecx, DIR_LEFT
    cmp eax, VK_LEFT
    je .domove
    cmp eax, 'A'
    je .domove
    mov ecx, DIR_RIGHT
    cmp eax, VK_RIGHT
    je .domove
    cmp eax, 'D'
    je .domove
    mov ecx, DIR_UP
    cmp eax, VK_UP
    je .domove
    cmp eax, 'W'
    je .domove
    mov ecx, DIR_DOWN
    cmp eax, VK_DOWN
    je .domove
    cmp eax, 'S'
    je .domove
    jmp .poll

.domove:
    mov byte [moved], 0
    call do_move                ; ecx = direction
    cmp byte [moved], 0
    je .poll                    ; illegal move: nothing changed
    call spawn_tile
    call update_state
    jmp .loop

.restart:
    call new_game
    jmp .loop

.quit:
    call term_shutdown
    xor ecx, ecx
    call ExitProcess

; ---------------------------------------------------------------------------
; new_game: clear board, reset score/flags, add two starting tiles
; ---------------------------------------------------------------------------
new_game:
    sub rsp, 40
    lea r8, [board]
    xor eax, eax
    mov [r8], rax
    mov [r8 + 8], rax
    mov dword [score], 0
    mov byte [gameover], 0
    mov byte [won], 0
    call spawn_tile
    call spawn_tile
    add rsp, 40
    ret

; ---------------------------------------------------------------------------
; spawn_tile: put a "2" (90%) or "4" (10%) on a random empty cell
; ---------------------------------------------------------------------------
spawn_tile:
    push rbx
    push rsi
    sub rsp, 40                 ; 2 pushes + 40 keeps rsp 16-byte aligned

    lea rsi, [board]
    xor ebx, ebx                ; ebx = number of empty cells
    xor ecx, ecx
.count:
    cmp byte [rsi + rcx], 0
    jne .count_next
    inc ebx
.count_next:
    inc ecx
    cmp ecx, 16
    jb .count

    test ebx, ebx
    jz .done                    ; board full

    xor ecx, ecx                ; min = 0
    lea edx, [rbx - 1]          ; max = empty - 1
    call term_rand_range
    mov rbx, rax                ; rbx = which empty cell to use

    xor ecx, ecx
.find:
    cmp byte [rsi + rcx], 0
    jne .find_next
    test rbx, rbx
    jz .found
    dec rbx
.find_next:
    inc ecx
    cmp ecx, 16
    jb .find
    jmp .done

.found:
    mov ebx, ecx                ; ebx = cell index
    xor ecx, ecx
    mov edx, 9
    call term_rand_range        ; 0..9
    mov ecx, 1                  ; exponent 1 = "2"
    test rax, rax
    jnz .place
    mov ecx, 2                  ; 1 in 10 -> exponent 2 = "4"
.place:
    mov [rsi + rbx], cl
.done:
    add rsp, 40
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; do_move: slide + merge all four lines in direction ecx.
; Sets [moved] = 1 if anything changed and adds merge values to [score].
; ---------------------------------------------------------------------------
do_move:
    push rbx
    push rsi
    push rdi
    push r12

    lea r8, [dir_base]
    movzx esi, byte [r8 + rcx]      ; rsi = start cell of current line
    lea r8, [dir_lstride]
    movzx edi, byte [r8 + rcx]      ; rdi = distance to next line's start
    lea r8, [dir_step]
    movsx r12, byte [r8 + rcx]      ; r12 = step along a line (signed)

    xor ebx, ebx
.line:
    mov rcx, rsi
    mov rdx, r12
    call slide_line
    add rsi, rdi
    inc ebx
    cmp ebx, 4
    jb .line

    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; slide_line: rcx = index of first cell, rdx = signed step between cells.
; Leaf routine; preserves rbx/rsi/rdi, clobbers rax,rcx,rdx,r8-r11.
; ---------------------------------------------------------------------------
slide_line:
    push rbx
    push rsi
    push rdi

    lea r8, [board]
    lea r9, [tmpline]
    mov dword [r9], 0               ; tmp[0..3] = 0
    xor r10d, r10d                  ; r10 = k (tiles placed so far)
    xor r11d, r11d                  ; r11 = last placed tile was a merge result
    mov rsi, rcx                    ; rsi = current cell index
    mov rdi, rdx                    ; rdi = step
    mov ebx, 4

.gather:
    movzx eax, byte [r8 + rsi]
    test eax, eax
    jz .next                        ; skip empty cells
    test r10d, r10d
    jz .place                       ; nothing to merge with yet
    test r11d, r11d
    jnz .place                      ; previous tile already merged this move
    movzx ecx, byte [r9 + r10 - 1]
    cmp ecx, eax
    jne .place

    inc byte [r9 + r10 - 1]         ; merge: exponent + 1
    lea ecx, [rax + 1]
    mov edx, 1
    shl edx, cl                     ; value of the new tile = 1 << (exp+1)
    add [score], edx
    mov r11d, 1
    jmp .next

.place:
    mov [r9 + r10], al
    inc r10d
    xor r11d, r11d

.next:
    add rsi, rdi
    dec ebx
    jnz .gather

    ; rsi == start + 4*step -> recover start, then write tmp back
    mov rax, rdi
    shl rax, 2
    sub rsi, rax
    xor ebx, ebx
.store:
    movzx eax, byte [r9 + rbx]
    movzx ecx, byte [r8 + rsi]
    cmp eax, ecx
    je .same
    mov byte [moved], 1
    mov [r8 + rsi], al
.same:
    add rsi, rdi
    inc ebx
    cmp ebx, 4
    jb .store

    pop rdi
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; can_move: eax = 1 if any empty cell or equal neighbours exist, else 0
; ---------------------------------------------------------------------------
can_move:
    lea r8, [board]
    xor ecx, ecx
.cell:
    movzx eax, byte [r8 + rcx]
    test eax, eax
    jz .yes                         ; an empty cell

    mov edx, ecx
    and edx, 3
    cmp edx, 3
    je .no_right                    ; last column has no right neighbour
    cmp al, [r8 + rcx + 1]
    je .yes
.no_right:
    cmp ecx, 12
    jae .no_down                    ; last row has no cell below
    cmp al, [r8 + rcx + 4]
    je .yes
.no_down:
    inc ecx
    cmp ecx, 16
    jb .cell
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; ---------------------------------------------------------------------------
; update_state: refresh best score, "reached 2048" flag and game-over flag
; ---------------------------------------------------------------------------
update_state:
    sub rsp, 8
    mov eax, [score]
    cmp eax, [best]
    jbe .best_ok
    mov [best], eax
.best_ok:
    lea r8, [board]
    xor ecx, ecx
.scan:
    cmp byte [r8 + rcx], 11         ; exponent 11 = 2048
    jne .scan_next
    mov byte [won], 1
.scan_next:
    inc ecx
    cmp ecx, 16
    jb .scan

    call can_move
    test eax, eax
    jnz .alive
    mov byte [gameover], 1
.alive:
    add rsp, 8
    ret

; ---------------------------------------------------------------------------
; fill_rect: internal helper.  rcx=x, rdx=y, r8=w, r9=h, r10d=attr
; Fills the rectangle with spaces using the given attribute.
; ---------------------------------------------------------------------------
fill_rect:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    sub rsp, 40

    mov rsi, rcx                    ; x start
    lea rdi, [rcx + r8]             ; x end (exclusive)
    mov r12, rdx                    ; current y
    lea r13, [rdx + r9]             ; y end (exclusive)
    mov r14d, r10d                  ; attribute
.row:
    cmp r12, r13
    jge .done
    mov rbx, rsi
.col:
    cmp rbx, rdi
    jge .next_row
    mov rcx, rbx
    mov rdx, r12
    mov r8d, ' '
    mov r9, r14
    call term_draw_char
    inc rbx
    jmp .col
.next_row:
    inc r12
    jmp .row
.done:
    add rsp, 40
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; render: draw one full frame and present it
; (state lives in memory because term_clear clobbers RDI)
; ---------------------------------------------------------------------------
render:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 32

    mov ecx, 0x07
    call term_clear

    ; Title
    mov ecx, 1
    lea rdx, [str_title]
    mov r8d, 0x0E
    call term_draw_str_center

    ; Score / best
    mov ecx, BOARD_X
    mov edx, 3
    lea r8, [str_score]
    mov r9d, 0x0F
    call term_draw_str

    mov ecx, BOARD_X + 6
    mov edx, 3
    mov r8d, [score]
    mov r9d, 0x0E
    call term_draw_int

    mov ecx, BOARD_X + 26
    mov edx, 3
    lea r8, [str_best]
    mov r9d, 0x0F
    call term_draw_str

    mov ecx, BOARD_X + 31
    mov edx, 3
    mov r8d, [best]
    mov r9d, 0x0E
    call term_draw_int

    ; Board panel
    mov ecx, BOARD_X
    mov edx, BOARD_Y
    mov r8d, PANEL_W
    mov r9d, PANEL_H
    mov r10d, 0x80                  ; dark grey background
    call fill_rect

    ; Tiles
    xor ebx, ebx
.tile:
    mov eax, ebx
    and eax, 3                      ; column
    imul eax, eax, PITCH_X
    lea esi, [rax + BOARD_X + 1]    ; esi = tile x
    mov eax, ebx
    shr eax, 2                      ; row
    imul eax, eax, PITCH_Y
    lea edi, [rax + BOARD_Y + 1]    ; edi = tile y

    lea r8, [board]
    movzx r12d, byte [r8 + rbx]     ; r12 = exponent
    lea r8, [tile_attr]
    movzx r13d, byte [r8 + r12]     ; r13 = attribute

    mov ecx, esi
    mov edx, edi
    mov r8d, TILE_W
    mov r9d, TILE_H
    mov r10d, r13d
    call fill_rect

    test r12d, r12d
    jz .next_tile

    mov ecx, r12d
    mov eax, 1
    shl eax, cl                     ; eax = tile value

    mov edx, 1                      ; edx = number of digits
    cmp eax, 10
    jb .digits_done
    inc edx
    cmp eax, 100
    jb .digits_done
    inc edx
    cmp eax, 1000
    jb .digits_done
    inc edx
    cmp eax, 10000
    jb .digits_done
    inc edx
    cmp eax, 100000
    jb .digits_done
    inc edx
.digits_done:
    mov ecx, TILE_W
    sub ecx, edx
    shr ecx, 1
    add ecx, esi                    ; x = tile x + (width - digits) / 2
    mov r8d, eax                    ; value
    mov edx, edi
    inc edx                         ; y = middle row of the tile
    mov r9d, r13d
    call term_draw_int

.next_tile:
    inc ebx
    cmp ebx, 16
    jb .tile

    ; Status line
    cmp byte [gameover], 0
    je .not_over
    mov ecx, 23
    lea rdx, [str_over]
    mov r8d, 0x4F                   ; white on red
    call term_draw_str_center
    jmp .help
.not_over:
    cmp byte [won], 0
    je .help
    mov ecx, 23
    lea rdx, [str_won]
    mov r8d, 0x0E
    call term_draw_str_center

.help:
    mov ecx, 26
    lea rdx, [str_help]
    mov r8d, 0x08
    call term_draw_str_center

    call term_present

    add rsp, 32
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret