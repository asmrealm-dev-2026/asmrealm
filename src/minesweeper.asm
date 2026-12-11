default rel
bits 64

%include "term_api.inc"

extern ExitProcess

; Win32 Virtual Key Codes
VK_ESCAPE equ 0x1B
VK_SPACE  equ 0x20

; Full-Size Board Geometry (fills entire screen below row 0 HUD)
BOX_X       equ 0
BOX_Y       equ 2
BOX_W       equ COLS
BOX_H       equ ROWS - BOX_Y

GRID_X0     equ BOX_X + 1
GRID_Y0     equ BOX_Y + 1
GRID_W      equ (BOX_W - 2) / 2     ; 29 cells wide on a 60-col screen
GRID_H      equ BOX_H - 2           ; 27 cells tall on a 30-row screen
GRID_CELLS  equ GRID_W * GRID_H     ; 783 cells
MINE_COUNT  equ GRID_CELLS / 6      ; ~130 mines (~16.6% density)

; Game States
STATE_READY equ 0
STATE_PLAY  equ 1
STATE_WIN   equ 2
STATE_LOSE  equ 3

; Console Color Attributes
ATTR_BG       equ ATTR(COL_LIGHT_GRAY, COL_BLACK)
ATTR_HUD      equ ATTR(COL_BLACK, COL_LIGHT_GRAY)
ATTR_BOX      equ ATTR(COL_CYAN, COL_BLACK)
ATTR_HIDDEN   equ ATTR(COL_DARK_GRAY, COL_BLACK)
ATTR_FLAG     equ ATTR(COL_YELLOW, COL_BLACK)
ATTR_MINE     equ ATTR(COL_LIGHT_RED, COL_BLACK)
ATTR_BOOM     equ ATTR(COL_WHITE, COL_RED)
ATTR_WIN      equ ATTR(COL_BLACK, COL_LIGHT_GREEN)
ATTR_LOSE     equ ATTR(COL_WHITE, COL_RED)

section .data
    str_hud_bg    db "                                                            ", 0
    str_hud_title db " MINESWEEPER | Mines: ", 0
    str_hud_time  db " | Time: ", 0
    str_help      db "Click: Reveal | Right-Click: Flag | SPACE: New | ESC: Quit", 0
    str_win       db " YOU WIN! All mines cleared! | SPACE: Play Again ", 0
    str_lose      db " BOOM! You hit a mine! | SPACE: Try Again ", 0

    ; Classic Minesweeper colors for neighbor counts 0..8
    num_attrs     db ATTR(COL_DARK_GRAY, COL_BLACK)     ; 0
                  db ATTR(COL_LIGHT_BLUE, COL_BLACK)    ; 1
                  db ATTR(COL_LIGHT_GREEN, COL_BLACK)   ; 2
                  db ATTR(COL_LIGHT_RED, COL_BLACK)     ; 3
                  db ATTR(COL_BLUE, COL_BLACK)          ; 4
                  db ATTR(COL_RED, COL_BLACK)           ; 5
                  db ATTR(COL_CYAN, COL_BLACK)          ; 6
                  db ATTR(COL_MAGENTA, COL_BLACK)       ; 7
                  db ATTR(COL_WHITE, COL_BLACK)         ; 8

section .bss
    ev            resb INPUT_EVENT_size

    ; Board arrays (1 byte per cell)
    mines         resb GRID_CELLS   ; 0 = empty, 1 = mine
    adj           resb GRID_CELLS   ; 0..8 adjacent mines
    state         resb GRID_CELLS   ; 0 = hidden, 1 = revealed, 2 = flagged

    ; BFS flood-fill queue
    bfs_x         resb GRID_CELLS
    bfs_y         resb GRID_CELLS

    game_state    resd 1
    mines_left    resd 1
    revealed_cnt  resd 1
    boom_idx      resd 1
    start_tick    resq 1
    elapsed_sec   resd 1

section .text
global main

main:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    call term_init
    call reset_game

.game_loop:
    ; 1. Poll input events
.poll_loop:
    lea rcx, [ev]
    call term_poll_input
    test eax, eax
    jz .update

    mov eax, [ev + INPUT_EVENT.type]
    cmp eax, 1
    je .on_key
    cmp eax, 2
    je .on_mouse
    jmp .poll_loop

.on_key:
    movzx eax, word [ev + INPUT_EVENT.key_code]
    cmp eax, VK_ESCAPE
    je .quit
    cmp eax, VK_SPACE
    jne .poll_loop
    call reset_game
    jmp .poll_loop

.on_mouse:
    ; Ignore board clicks once game is won or lost
    cmp dword [game_state], STATE_WIN
    jge .poll_loop

    ; Convert screen (mouse_x, mouse_y) -> grid (gx, gy)
    movsx eax, word [ev + INPUT_EVENT.mouse_x]
    sub eax, GRID_X0
    jl .poll_loop
    sar eax, 1                      ; Each cell is 2 columns wide
    cmp eax, GRID_W
    jge .poll_loop
    mov ecx, eax                    ; ECX = gx

    movsx eax, word [ev + INPUT_EVENT.mouse_y]
    sub eax, GRID_Y0
    jl .poll_loop
    cmp eax, GRID_H
    jge .poll_loop
    mov edx, eax                    ; EDX = gy

    mov eax, [ev + INPUT_EVENT.mouse_btn]
    test eax, 1                     ; Left click
    jnz .left_click
    test eax, 2                     ; Right click
    jnz .right_click
    jmp .poll_loop

.left_click:
    call handle_reveal
    jmp .poll_loop

.right_click:
    call handle_flag
    jmp .poll_loop

    ; 2. Update elapsed timer while playing
.update:
    cmp dword [game_state], STATE_PLAY
    jne .render

    call term_ticks
    sub rax, [start_tick]
    xor edx, edx
    mov rcx, 1000
    div rcx
    cmp eax, 999
    jle .store_sec
    mov eax, 999
.store_sec:
    mov [elapsed_sec], eax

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
; reset_game: Clears board arrays and sets state to STATE_READY
; ---------------------------------------------------------------------------
reset_game:
    mov dword [game_state], STATE_READY
    mov dword [mines_left], MINE_COUNT
    mov dword [revealed_cnt], 0
    mov dword [boom_idx], -1
    mov dword [elapsed_sec], 0

    lea rdi, [mines]
    xor eax, eax
    mov ecx, GRID_CELLS
    rep stosb

    lea rdi, [adj]
    mov ecx, GRID_CELLS
    rep stosb

    lea rdi, [state]
    mov ecx, GRID_CELLS
    rep stosb
    ret

; ---------------------------------------------------------------------------
; place_mines: Places MINE_COUNT mines avoiding (safe_x, safe_y) and neighbors
; Inputs: ECX = safe_x, EDX = safe_y
; ---------------------------------------------------------------------------
place_mines:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 40

    mov r12d, ecx                   ; safe_x
    mov r13d, edx                   ; safe_y
    mov ebx, MINE_COUNT

.place_loop:
    test ebx, ebx
    jz .compute_adj

    xor ecx, ecx
    mov edx, GRID_CELLS - 1
    call term_rand_range
    mov esi, eax                    ; candidate flat index

    lea rdi, [mines]
    cmp byte [rdi + rsi], 1
    je .place_loop                  ; Already a mine

    ; Check distance from (safe_x, safe_y): skip if |dx| <= 1 && |dy| <= 1
    mov eax, esi
    xor edx, edx
    mov ecx, GRID_W
    div ecx                         ; EAX = cy, EDX = cx

    sub edx, r12d
    jns .abs_dx
    neg edx
.abs_dx:
    cmp edx, 1
    jg .accept_mine

    sub eax, r13d
    jns .abs_dy
    neg eax
.abs_dy:
    cmp eax, 1
    jle .place_loop                 ; Inside 3x3 safe zone -> retry

.accept_mine:
    mov byte [rdi + rsi], 1
    dec ebx
    jmp .place_loop

    ; Compute neighbor mine counts for all cells
.compute_adj:
    xor r12d, r12d                  ; y = 0..GRID_H-1
.y_loop:
    cmp r12d, GRID_H
    jge .done

    xor r13d, r13d                  ; x = 0..GRID_W-1
.x_loop:
    cmp r13d, GRID_W
    jge .next_y

    xor ebx, ebx                    ; neighbor mine count = 0
    mov esi, -1                     ; dy = -1..1
.dy_loop:
    cmp esi, 1
    jg .store_adj

    mov edi, -1                     ; dx = -1..1
.dx_loop:
    cmp edi, 1
    jg .next_dy

    mov eax, r13d
    add eax, edi                    ; nx = x + dx
    cmp eax, 0
    jl .next_dx
    cmp eax, GRID_W
    jge .next_dx

    mov ecx, r12d
    add ecx, esi                    ; ny = y + dy
    cmp ecx, 0
    jl .next_dx
    cmp ecx, GRID_H
    jge .next_dx

    imul ecx, GRID_W
    add ecx, eax
    lea rax, [mines]
    cmp byte [rax + rcx], 1
    jne .next_dx
    inc ebx

.next_dx:
    inc edi
    jmp .dx_loop
.next_dy:
    inc esi
    jmp .dy_loop

.store_adj:
    mov eax, r12d
    imul eax, GRID_W
    add eax, r13d
    lea rcx, [adj]
    mov [rcx + rax], bl

    inc r13d
    jmp .x_loop
.next_y:
    inc r12d
    jmp .y_loop

.done:
    add rsp, 40
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    leave
    ret

; ---------------------------------------------------------------------------
; handle_flag: Toggles flag on hidden cell (ECX = gx, EDX = gy)
; ---------------------------------------------------------------------------
handle_flag:
    mov eax, edx
    imul eax, GRID_W
    add eax, ecx                    ; flat index

    lea r8, [state]
    movzx r9d, byte [r8 + rax]
    cmp r9d, 1                      ; Already revealed?
    je .done

    cmp r9d, 2                      ; Currently flagged?
    je .unflag

    mov byte [r8 + rax], 2
    dec dword [mines_left]
    ret

.unflag:
    mov byte [r8 + rax], 0
    inc dword [mines_left]
.done:
    ret

; ---------------------------------------------------------------------------
; handle_reveal: Reveals cell (ECX = gx, EDX = gy) and flood-fills zeros
; ---------------------------------------------------------------------------
handle_reveal:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov r12d, ecx                   ; gx
    mov r13d, edx                   ; gy

    ; Generate board on first click
    cmp dword [game_state], STATE_READY
    jne .check_cell

    mov ecx, r12d
    mov edx, r13d
    call place_mines

    mov dword [game_state], STATE_PLAY
    call term_ticks
    mov [start_tick], rax

.check_cell:
    mov eax, r13d
    imul eax, GRID_W
    add eax, r12d                   ; flat idx

    lea r8, [state]
    cmp byte [r8 + rax], 0          ; Only reveal hidden (unflagged) cells
    jne .done

    ; Check if mine
    lea r9, [mines]
    cmp byte [r9 + rax], 1
    je .hit_mine

    ; Push initial cell onto BFS queue
    xor r14d, r14d                  ; q_head = 0
    mov r15d, 1                     ; q_tail = 1
    lea r10, [bfs_x]
    mov [r10], r12b
    lea r10, [bfs_y]
    mov [r10], r13b
    mov byte [r8 + rax], 1          ; Mark revealed
    inc dword [revealed_cnt]

.bfs_loop:
    cmp r14d, r15d
    jge .check_win

    lea r10, [bfs_x]
    movzx ebx, byte [r10 + r14]     ; cx
    lea r10, [bfs_y]
    movzx esi, byte [r10 + r14]     ; cy
    inc r14d

    mov eax, esi
    imul eax, GRID_W
    add eax, ebx
    lea r9, [adj]
    cmp byte [r9 + rax], 0          ; Expand neighbors only if adj == 0
    jne .bfs_loop

    mov edi, -1                     ; dy = -1..1
.bfs_dy:
    cmp edi, 1
    jg .bfs_loop

    mov ecx, -1                     ; dx = -1..1
.bfs_dx:
    cmp ecx, 1
    jg .bfs_next_dy

    mov eax, ebx
    add eax, ecx                    ; nx
    cmp eax, 0
    jl .bfs_next_dx
    cmp eax, GRID_W
    jge .bfs_next_dx

    mov edx, esi
    add edx, edi                    ; ny
    cmp edx, 0
    jl .bfs_next_dx
    cmp edx, GRID_H
    jge .bfs_next_dx

    ; Check if hidden & not a mine
    push rax
    push rdx
    imul edx, GRID_W
    add edx, eax                    ; n_idx
    lea r8, [state]
    cmp byte [r8 + rdx], 0
    jne .bfs_skip_pop

    mov byte [r8 + rdx], 1
    inc dword [revealed_cnt]

    pop rdx
    pop rax
    lea r10, [bfs_x]
    mov [r10 + r15], al
    lea r10, [bfs_y]
    mov [r10 + r15], dl
    inc r15d
    jmp .bfs_next_dx

.bfs_skip_pop:
    pop rdx
    pop rax
.bfs_next_dx:
    inc ecx
    jmp .bfs_dx
.bfs_next_dy:
    inc edi
    jmp .bfs_dy

.check_win:
    cmp dword [revealed_cnt], GRID_CELLS - MINE_COUNT
    jl .done
    mov dword [game_state], STATE_WIN
    jmp .done

.hit_mine:
    mov [boom_idx], eax
    mov dword [game_state], STATE_LOSE

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    leave
    ret

; ---------------------------------------------------------------------------
; render_game: Draws HUD, boxed 16x16 board, cells, and Win/Lose banner
; ---------------------------------------------------------------------------
render_game:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 56                     ; 32 shadow + 16 stack args + 8 align

    mov ecx, ATTR_BG
    call term_clear

    ; 1. Draw Top HUD Bar
    xor ecx, ecx
    xor edx, edx
    lea r8, [str_hud_bg]
    mov r9d, ATTR_HUD
    call term_draw_str

    xor ecx, ecx
    xor edx, edx
    lea r8, [str_hud_title]
    mov r9d, ATTR_HUD
    call term_draw_str

    mov rcx, 22
    xor edx, edx
    movsxd r8, dword [mines_left]
    mov r9d, ATTR_HUD
    call term_draw_int

    mov rcx, 27
    xor edx, edx
    lea r8, [str_hud_time]
    mov r9d, ATTR_HUD
    call term_draw_str

    mov rcx, 36
    xor edx, edx
    movsxd r8, dword [elapsed_sec]
    mov r9d, ATTR_HUD
    call term_draw_int

    ; Controls subheader
    mov rcx, 1
    lea rdx, [str_help]
    mov r8d, ATTR_BG
    call term_draw_str_center

    ; 2. Draw Double-Line Board Frame
    mov rcx, BOX_X
    mov rdx, BOX_Y
    mov r8, BOX_W
    mov r9, BOX_H
    mov qword [rsp + 32], ATTR_BOX
    mov qword [rsp + 40], BOX_DOUBLE
    call term_draw_box

    ; 3. Draw 16x16 Cells
    xor r12d, r12d                  ; gy = 0..GRID_H-1
.row_loop:
    cmp r12d, GRID_H
    jge .draw_banner

    xor r13d, r13d                  ; gx = 0..GRID_W-1
.col_loop:
    cmp r13d, GRID_W
    jge .next_row

    mov ebx, r12d
    imul ebx, GRID_W
    add ebx, r13d                   ; flat index

    ; Determine character & attribute for cell [ebx]
    lea rsi, [state]
    movzx eax, byte [rsi + rbx]     ; 0=hidden, 1=revealed, 2=flagged

    ; If game lost, reveal all mines
    cmp dword [game_state], STATE_LOSE
    jne .normal_cell
    lea rdi, [mines]
    cmp byte [rdi + rbx], 1
    jne .normal_cell

    mov r8d, '*'
    mov r9d, ATTR_MINE
    cmp ebx, [boom_idx]
    jne .draw_cell
    mov r9d, ATTR_BOOM
    jmp .draw_cell

.normal_cell:
    cmp eax, 2
    je .cell_flag
    cmp eax, 1
    je .cell_revealed

    ; Hidden tile
    mov r8d, '.'
    mov r9d, ATTR_HIDDEN
    jmp .draw_cell

.cell_flag:
    mov r8d, 'F'
    mov r9d, ATTR_FLAG
    jmp .draw_cell

.cell_revealed:
    lea rdi, [adj]
    movzx eax, byte [rdi + rbx]
    test eax, eax
    jnz .cell_number
    mov r8d, ' '
    mov r9d, ATTR_BG
    jmp .draw_cell

.cell_number:
    lea r8d, [eax + '0']
    lea rdi, [num_attrs]
    movzx r9d, byte [rdi + rax]

.draw_cell:
    ; Draw at screen (GRID_X0 + gx*2 + 1, GRID_Y0 + gy)
    lea ecx, [r13d * 2 + GRID_X0 + 1]
    lea edx, [r12d + GRID_Y0]
    call term_draw_char

    inc r13d
    jmp .col_loop
.next_row:
    inc r12d
    jmp .row_loop

    ; 4. Win / Lose Banner
.draw_banner:
    cmp dword [game_state], STATE_WIN
    je .banner_win
    cmp dword [game_state], STATE_LOSE
    je .banner_lose
    jmp .present

.banner_win:
    mov rcx, ROWS - 1
    lea rdx, [str_win]
    mov r8d, ATTR_WIN
    call term_draw_str_center
    jmp .present

.banner_lose:
    mov rcx, ROWS - 1
    lea rdx, [str_lose]
    mov r8d, ATTR_LOSE
    call term_draw_str_center

.present:
    call term_present

    add rsp, 56
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    leave
    ret