default rel
bits 64

%include "term_api.inc"

extern ExitProcess

; Win32 Virtual Key Codes
VK_ESCAPE equ 0x1B
VK_SPACE  equ 0x20
VK_LEFT   equ 0x25
VK_RIGHT  equ 0x27

; Arena Bounds (Row 0 = HUD, Row 1 = Help, Row 2..ROWS-1 = Boxed Arena)
BOX_X        equ 0
BOX_Y        equ 2
BOX_W        equ COLS
BOX_H        equ ROWS - BOX_Y

ARENA_LEFT   equ BOX_X + 1              ; 1
ARENA_RIGHT  equ BOX_X + BOX_W - 2      ; 58
ARENA_TOP    equ BOX_Y + 1              ; 3
ARENA_BOTTOM equ BOX_Y + BOX_H - 2      ; 28 (ball lost when it reaches this row)

; Brick Wall (14 x 6 bricks, each brick is 4 columns wide)
BRICK_W      equ 4
BRICK_COLS   equ 14
BRICK_ROWS   equ 6
BRICK_COUNT  equ BRICK_COLS * BRICK_ROWS    ; 84 bricks
BRICK_X0     equ ARENA_LEFT + 1             ; Columns 2..57
BRICK_Y0     equ ARENA_TOP + 2              ; Rows 5..10

; Paddle
PADDLE_W     equ 9
PADDLE_Y     equ ARENA_BOTTOM - 1           ; Row 27
PADDLE_STEP  equ 3
PADDLE_MIN_X equ ARENA_LEFT
PADDLE_MAX_X equ ARENA_RIGHT - PADDLE_W + 1

; Ball speed: ms per step (gets 5ms faster for every BRICK_COLS bricks broken)
BALL_DELAY   equ 60
START_LIVES  equ 3

; Life-lost warning: lives number blinks and "-1" shows for HURT_MS
HURT_MS       equ 1500
HURT_BLINK_MS equ 150

; Last-life warning: "LAST LIFE!" flashes quickly a few times, then disappears
LAST_LIFE_FLASHES  equ 5
LAST_LIFE_BLINK_MS equ 500                  ; ms per on / off half of a flash
LAST_LIFE_MS       equ LAST_LIFE_FLASHES * 2 * LAST_LIFE_BLINK_MS

; Big GAME OVER panel (centered in the arena, below the brick wall)
GO_ART_W     equ 49                         ; Pixel-font text size
GO_ART_H     equ 5
GO_BOX_W     equ GO_ART_W + 6               ; 2-col frame + 1-col margin each side
GO_BOX_H     equ GO_ART_H + 6
GO_BOX_X     equ (COLS - GO_BOX_W) / 2
GO_BOX_Y     equ 12
GO_ART_X     equ (COLS - GO_ART_W) / 2
GO_ART_Y     equ GO_BOX_Y + 2
GO_SCORE_X   equ (COLS - 17) / 2            ; "FINAL SCORE: " + 4 digits
GO_SCORE_Y   equ GO_ART_Y + GO_ART_H + 1
GO_BLINK_MS  equ 400

; Game States
STATE_SERVE equ 0                           ; Ball rests on paddle, waiting for SPACE
STATE_PLAY  equ 1
STATE_WIN   equ 2
STATE_LOSE  equ 3

; Console Color Attributes using ATTR(fg, bg)
ATTR_BG       equ ATTR(COL_LIGHT_GRAY, COL_BLACK)
ATTR_BORDER   equ ATTR(COL_CYAN, COL_BLACK)
ATTR_HUD      equ ATTR(COL_BLACK, COL_LIGHT_GRAY)
ATTR_HURT       equ ATTR(COL_RED, COL_LIGHT_GRAY)    ; "-1" next to lives
ATTR_HURT_BLINK equ ATTR(COL_WHITE, COL_RED)         ; lives number blink
ATTR_GO_FRAME   equ ATTR(COL_WHITE, COL_RED)
ATTR_GO_ART_A   equ ATTR(COL_BLACK, COL_LIGHT_RED)
ATTR_GO_ART_B   equ ATTR(COL_BLACK, COL_RED)
ATTR_GO_SCORE   equ ATTR(COL_YELLOW, COL_BLACK)
ATTR_BALL    equ ATTR(COL_WHITE, COL_BLACK)
ATTR_INFO     equ ATTR(COL_BLACK, COL_YELLOW)
ATTR_WIN      equ ATTR(COL_BLACK, COL_LIGHT_GREEN)
ATTR_GAMEOVER equ ATTR(COL_WHITE, COL_RED)

section .data
    str_hud_bg    db "                                                            ", 0
    str_hud_title db " BREAKOUT | Score: ", 0
    str_hud_lives db " | Lives: ", 0
    str_help      db "Arrows/AD: Move | SPACE: Launch | ESC: Quit", 0
    str_serve     db " Press SPACE to launch the ball ", 0
    str_win       db " YOU WIN! All bricks cleared! | SPACE: Play Again ", 0
    str_gameover  db " GAME OVER! | SPACE: Restart | ESC: Quit ", 0
    str_minus_one db "-1", 0
    str_last_life db " LAST LIFE! ", 0
    str_final_score db "FINAL SCORE: ", 0
    str_go_row    times GO_BOX_W db ' '
                  db 0
    str_go_inner  times GO_BOX_W - 4 db ' '
                  db 0

    ; Big "GAME OVER" pixel font (GO_ART_H rows x GO_ART_W cols, '#' = pixel)
    go_art  db " ####  ###  #   # #####    ###  #   # ##### #### "
            db "#     #   # ## ## #       #   # #   # #     #   #"
            db "# ### ##### # # # ####    #   # #   # ####  #### "
            db "#   # #   # #   # #       #   #  # #  #     #  # "
            db " ###  #   # #   # #####    ###    #   ##### #   #"

    ; Ball dx after hitting each paddle column: the further from the center,
    ; the more the ball flies to that side (+-2 = shallow, +-1 = 45 deg,
    ; 0 = straight up)
    paddle_dx     db -2, -2, -1, -1, 0, 1, 1, 2, 2

    ; Paddle sprite: one char + one attr per column
    paddle_chars  db '<', '=', '[', '#', '#', '#', ']', '=', '>'
    paddle_attrs  db ATTR(COL_LIGHT_RED, COL_BLACK)         ; <  thruster
                  db ATTR(COL_WHITE, COL_DARK_GRAY)         ; =
                  db ATTR(COL_WHITE, COL_DARK_GRAY)         ; [
                  db ATTR(COL_BLACK, COL_LIGHT_CYAN)        ; #  core
                  db ATTR(COL_BLACK, COL_LIGHT_CYAN)        ; #
                  db ATTR(COL_BLACK, COL_LIGHT_CYAN)        ; #
                  db ATTR(COL_WHITE, COL_DARK_GRAY)         ; ]
                  db ATTR(COL_WHITE, COL_DARK_GRAY)         ; =
                  db ATTR(COL_LIGHT_RED, COL_BLACK)         ; >  thruster
                  ; (both tables must stay exactly PADDLE_W bytes long)

    ; Per-row brick pattern (top row first), 5 bytes each incl. terminator
    brick_patterns db "[##]", 0
                   db "[%%]", 0
                   db "[==]", 0
                   db "[++]", 0
                   db "[::]", 0
                   db "[--]", 0

    ; Per-row hits needed to break a brick (top rows are tougher)
    row_hp        db 3, 3, 2, 2, 1, 1

    ; Per-row brick colors. Damage shows by fading:
    ;   full hp -> bright background
    ;   damaged -> dark background (only 3-hp bricks after their 1st hit)
    ;   1 hp left on a hard brick -> colored outline on black
    row_attrs     db ATTR(COL_BLACK, COL_LIGHT_RED)
                  db ATTR(COL_BLACK, COL_LIGHT_MAGENTA)
                  db ATTR(COL_BLACK, COL_YELLOW)
                  db ATTR(COL_BLACK, COL_LIGHT_GREEN)
                  db ATTR(COL_BLACK, COL_LIGHT_CYAN)
                  db ATTR(COL_BLACK, COL_LIGHT_BLUE)
    row_attrs_hurt db ATTR(COL_WHITE, COL_RED)
                   db ATTR(COL_WHITE, COL_MAGENTA)
                   db ATTR(COL_WHITE, COL_BROWN)
                   db ATTR(COL_WHITE, COL_GREEN)
                   db ATTR(COL_WHITE, COL_CYAN)
                   db ATTR(COL_WHITE, COL_BLUE)
    row_attrs_last db ATTR(COL_LIGHT_RED, COL_BLACK)
                   db ATTR(COL_LIGHT_MAGENTA, COL_BLACK)
                   db ATTR(COL_YELLOW, COL_BLACK)
                   db ATTR(COL_LIGHT_GREEN, COL_BLACK)
                   db ATTR(COL_LIGHT_CYAN, COL_BLACK)
                   db ATTR(COL_LIGHT_BLUE, COL_BLACK)

    ; Per-row brick points (top rows are worth more)
    row_points    dd 60, 50, 40, 30, 20, 10

section .bss
    ev          resb INPUT_EVENT_size
    bricks      resb BRICK_COUNT        ; Hits left (0 = destroyed)
    bricks_left resd 1

    paddle_x    resd 1                  ; Leftmost column of paddle
    ball_x      resd 1
    ball_y      resd 1
    ball_dx     resd 1                  ; -1 or +1
    ball_dy     resd 1                  ; -1 or +1

    score       resd 1
    lives       resd 1
    game_state  resd 1
    last_tick   resq 1
    hurt_until  resq 1                  ; Tick when life-lost warning ends
    last_life_until resq 1              ; Tick when "LAST LIFE!" flashing ends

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

    cmp dword [game_state], STATE_WIN
    jge .check_restart

    cmp eax, VK_LEFT
    je .move_left
    cmp eax, 'A'
    je .move_left

    cmp eax, VK_RIGHT
    je .move_right
    cmp eax, 'D'
    je .move_right

    cmp eax, VK_SPACE
    je .launch
    jmp .poll_loop

.move_left:
    mov ecx, -PADDLE_STEP
    call move_paddle
    jmp .poll_loop

.move_right:
    mov ecx, PADDLE_STEP
    call move_paddle
    jmp .poll_loop

.launch:
    cmp dword [game_state], STATE_SERVE
    jne .poll_loop
    call launch_ball
    jmp .poll_loop

.check_restart:
    cmp eax, VK_SPACE
    jne .poll_loop
    call reset_game
    jmp .poll_loop

    ; 2. Fixed-timestep ball movement
.update:
    call update_game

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
; reset_game: Rebuilds brick wall, resets score/lives, puts ball on paddle
; ---------------------------------------------------------------------------
reset_game:
    push rbp
    mov rbp, rsp
    push rdi
    sub rsp, 40

    mov dword [score], 0
    mov dword [lives], START_LIVES
    mov dword [bricks_left], BRICK_COUNT
    mov qword [hurt_until], 0
    mov qword [last_life_until], 0

    ; Fill each row of bricks with that row's hit points
    lea rdi, [bricks]
    xor edx, edx                        ; row = 0..BRICK_ROWS-1
.fill_row:
    lea rax, [row_hp]
    mov al, [rax + rdx]
    mov ecx, BRICK_COLS
    rep stosb
    inc edx
    cmp edx, BRICK_ROWS
    jl .fill_row

    call reset_round

    add rsp, 40
    pop rdi
    leave
    ret

; ---------------------------------------------------------------------------
; reset_round: Centers paddle and places ball on it (STATE_SERVE)
; ---------------------------------------------------------------------------
reset_round:
    mov dword [game_state], STATE_SERVE
    mov dword [paddle_x], (PADDLE_MIN_X + PADDLE_MAX_X) / 2
    mov dword [ball_x], (PADDLE_MIN_X + PADDLE_MAX_X) / 2 + PADDLE_W / 2
    mov dword [ball_y], PADDLE_Y - 1
    mov dword [ball_dx], 1
    mov dword [ball_dy], -1
    ret

; ---------------------------------------------------------------------------
; move_paddle: Moves paddle by ECX columns (clamped). Ball follows while serving.
; ---------------------------------------------------------------------------
move_paddle:
    mov eax, [paddle_x]
    add eax, ecx
    cmp eax, PADDLE_MIN_X
    jge .check_right
    mov eax, PADDLE_MIN_X
.check_right:
    cmp eax, PADDLE_MAX_X
    jle .store
    mov eax, PADDLE_MAX_X
.store:
    mov [paddle_x], eax

    cmp dword [game_state], STATE_SERVE
    jne .done
    add eax, PADDLE_W / 2
    mov [ball_x], eax
.done:
    ret

; ---------------------------------------------------------------------------
; launch_ball: Fires the ball upward in a random horizontal direction
; ---------------------------------------------------------------------------
launch_ball:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    xor ecx, ecx
    mov edx, 1
    call term_rand_range
    lea eax, [rax * 2 - 1]              ; 0 -> -1, 1 -> +1
    mov [ball_dx], eax
    mov dword [ball_dy], -1
    mov dword [game_state], STATE_PLAY

    call term_ticks
    mov [last_tick], rax

    leave
    ret

; ---------------------------------------------------------------------------
; update_game: Steps the ball when its delay has elapsed (only in STATE_PLAY)
; ---------------------------------------------------------------------------
update_game:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 40

    cmp dword [game_state], STATE_PLAY
    jne .done

    ; delay = BALL_DELAY - 5 * (bricks_broken / BRICK_COLS)
    mov eax, BRICK_COUNT
    sub eax, [bricks_left]
    xor edx, edx
    mov ecx, BRICK_COLS
    div ecx
    imul eax, eax, 5
    mov ebx, BALL_DELAY
    sub ebx, eax

    call term_ticks
    mov rcx, rax
    sub rcx, [last_tick]
    cmp rcx, rbx
    jl .done
    mov [last_tick], rax

    call step_ball

.done:
    add rsp, 40
    pop rbx
    leave
    ret

; ---------------------------------------------------------------------------
; step_ball: Advances ball one step. Every step moves 1 row vertically and
; sign(dx) columns horizontally; shallow angles (|dx| = 2) get one extra
; horizontal-only move so the ball travels 2 columns per row.
; ---------------------------------------------------------------------------
step_ball:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; 1. Main move: 1 row + sign(dx) columns
    mov ecx, [ball_dx]
    call dx_sign
    mov ecx, eax
    mov edx, [ball_dy]
    call ball_move
    call check_ball_end
    test eax, eax
    jnz .done

    ; 2. Extra horizontal move for shallow angles
    mov ecx, [ball_dx]
    cmp ecx, 2
    je .extra
    cmp ecx, -2
    jne .done
.extra:
    call dx_sign
    mov ecx, eax
    xor edx, edx                        ; No vertical movement
    call ball_move
    call check_ball_end

.done:
    leave
    ret

; ---------------------------------------------------------------------------
; ball_move: Moves ball by at most 1 cell (ECX = dx, EDX = dy, each -1/0/+1),
; bouncing off walls, bricks and paddle. Horizontal bounces flip [ball_dx]
; (keeping its speed); paddle hits set [ball_dx] from paddle_dx.
; ---------------------------------------------------------------------------
ball_move:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov r12d, [ball_x]
    mov r13d, [ball_y]
    mov r14d, ecx
    mov r15d, edx

    ; 1. Horizontal neighbor: side walls / bricks
    test r14d, r14d
    jz .check_y
    lea ecx, [r12d + r14d]
    cmp ecx, ARENA_LEFT
    jl .bounce_x
    cmp ecx, ARENA_RIGHT
    jg .bounce_x
    mov edx, r13d
    call brick_at
    cmp eax, -1
    je .check_y
    call hit_brick
.bounce_x:
    neg r14d
    neg dword [ball_dx]

    ; 2. Vertical neighbor: ceiling / bricks / paddle
.check_y:
    test r15d, r15d
    jz .try_move                        ; Horizontal-only move
    lea edx, [r13d + r15d]
    cmp edx, ARENA_TOP
    jl .bounce_y
    mov ecx, r12d
    call brick_at
    cmp eax, -1
    je .check_paddle
    call hit_brick
.bounce_y:
    neg r15d
    jmp .check_diag

.check_paddle:
    test r15d, r15d                     ; Only when falling
    js .check_diag
    lea eax, [r13d + r15d]
    cmp eax, PADDLE_Y
    jne .check_diag
    mov ecx, r12d
    call paddle_bounce
    test eax, eax
    jz .check_diag
    mov ecx, [ball_dx]                  ; New angle from hit position
    call dx_sign
    mov r14d, eax
    neg r15d

    ; 3. Diagonal neighbor: corner hits on bricks / paddle edge
.check_diag:
    test r14d, r14d
    jz .try_move
    lea ecx, [r12d + r14d]
    lea edx, [r13d + r15d]
    call brick_at
    cmp eax, -1
    je .diag_paddle
    call hit_brick
    neg r14d
    neg dword [ball_dx]
    neg r15d
    jmp .try_move

.diag_paddle:
    test r15d, r15d
    js .try_move
    lea eax, [r13d + r15d]
    cmp eax, PADDLE_Y
    jne .try_move
    lea ecx, [r12d + r14d]
    call paddle_bounce
    test eax, eax
    jz .try_move
    mov ecx, [ball_dx]
    call dx_sign
    mov r14d, eax
    neg r15d

    ; 4. Move only if destination is free (otherwise wait for next step)
.try_move:
    lea ecx, [r12d + r14d]
    cmp ecx, ARENA_LEFT
    jl .store
    cmp ecx, ARENA_RIGHT
    jg .store
    lea edx, [r13d + r15d]
    cmp edx, ARENA_TOP
    jl .store
    call brick_at
    cmp eax, -1
    jne .store

    lea edx, [r13d + r15d]
    cmp edx, PADDLE_Y
    jne .do_move
    lea ecx, [r12d + r14d]
    call on_paddle
    test eax, eax
    jnz .store

.do_move:
    add r12d, r14d
    add r13d, r15d

.store:
    mov [ball_x], r12d
    mov [ball_y], r13d
    test r15d, r15d
    jz .done                            ; Horizontal-only move keeps ball_dy
    mov [ball_dy], r15d

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret

; ---------------------------------------------------------------------------
; check_ball_end: Win / lose checks after a move -> EAX = 1 if round ended
; ---------------------------------------------------------------------------
check_ball_end:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    cmp dword [bricks_left], 0
    jne .check_fall
    mov dword [game_state], STATE_WIN
    mov eax, 1
    jmp .done

.check_fall:
    xor eax, eax
    cmp dword [ball_y], ARENA_BOTTOM
    jl .done
    call lose_life
    mov eax, 1

.done:
    leave
    ret

; ---------------------------------------------------------------------------
; dx_sign: ECX = value -> EAX = -1 / 0 / +1
; ---------------------------------------------------------------------------
dx_sign:
    xor eax, eax
    test ecx, ecx
    setg al
    sar ecx, 31                         ; -1 if negative, else 0
    add eax, ecx
    ret

; ---------------------------------------------------------------------------
; brick_at: ECX = x, EDX = y -> EAX = brick index if alive brick there, else -1
; ---------------------------------------------------------------------------
brick_at:
    sub ecx, BRICK_X0
    jl .none
    cmp ecx, BRICK_COLS * BRICK_W
    jge .none
    sub edx, BRICK_Y0
    jl .none
    cmp edx, BRICK_ROWS
    jge .none

    mov eax, ecx
    shr eax, 2                          ; col = dx / BRICK_W (BRICK_W = 4)
    imul edx, BRICK_COLS
    add eax, edx                        ; idx = row * BRICK_COLS + col

    lea rcx, [bricks]
    cmp byte [rcx + rax], 0
    je .none
    ret
.none:
    mov eax, -1
    ret

; ---------------------------------------------------------------------------
; hit_brick: EAX = brick index. Takes 1 hit point; when it reaches 0 the brick
; is destroyed and its row's points are added.
; ---------------------------------------------------------------------------
hit_brick:
    lea rcx, [bricks]
    dec byte [rcx + rax]
    jnz .done                           ; Hard brick still standing
    dec dword [bricks_left]

    xor edx, edx
    mov ecx, BRICK_COLS
    div ecx                             ; EAX = row
    lea rcx, [row_points]
    mov eax, [rcx + rax * 4]
    add [score], eax
.done:
    ret

; ---------------------------------------------------------------------------
; paddle_bounce: ECX = x. If x is on the paddle, sets [ball_dx] from the hit
; position (further from center = shallower angle) -> EAX = 1, else EAX = 0
; ---------------------------------------------------------------------------
paddle_bounce:
    sub ecx, [paddle_x]
    jl .miss
    cmp ecx, PADDLE_W
    jge .miss
    lea rax, [paddle_dx]
    movsx eax, byte [rax + rcx]
    mov [ball_dx], eax
    mov eax, 1
    ret
.miss:
    xor eax, eax
    ret

; ---------------------------------------------------------------------------
; on_paddle: ECX = x -> EAX = 1 if x is on the paddle, else 0
; ---------------------------------------------------------------------------
on_paddle:
    sub ecx, [paddle_x]
    jl .no
    cmp ecx, PADDLE_W
    jge .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ---------------------------------------------------------------------------
; lose_life: Decrements lives, starts the "-1" warning, resets round or ends game
; ---------------------------------------------------------------------------
lose_life:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    call term_ticks
    lea rcx, [rax + HURT_MS]
    mov [hurt_until], rcx

    dec dword [lives]
    jz .game_over
    cmp dword [lives], 1
    jne .next_round
    add rax, LAST_LIFE_MS               ; Start "LAST LIFE!" flashing
    mov [last_life_until], rax
.next_round:
    call reset_round
    jmp .done
.game_over:
    mov dword [game_state], STATE_LOSE
.done:
    leave
    ret

; ---------------------------------------------------------------------------
; render_game: Draws HUD, arena border, bricks, paddle, ball and banners
; ---------------------------------------------------------------------------
render_game:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, 56                         ; 32 shadow + 16 stack args + 8 align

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
    lea r8, [str_hud_title]
    mov r9d, ATTR_HUD
    call term_draw_str

    mov rcx, 19                         ; Right after " BREAKOUT | Score: "
    xor edx, edx
    movsxd r8, dword [score]
    mov r9d, ATTR_HUD
    call term_draw_int

    mov rcx, 24
    xor edx, edx
    lea r8, [str_hud_lives]
    mov r9d, ATTR_HUD
    call term_draw_str

    ; Lives number. For HURT_MS after losing a life it blinks and a red "-1"
    ; is shown next to it to warn the player.
    mov ebx, ATTR_HUD                   ; EBX = attr for lives number
    call term_ticks
    mov r12, rax                        ; R12 = now (ms)

    ; Down to last life: "LAST LIFE!" flashes LAST_LIFE_FLASHES times, then hides
    mov rax, [last_life_until]
    sub rax, r12                        ; RAX = ms of flashing left
    jle .check_hurt
    dec rax
    xor edx, edx
    mov r8d, LAST_LIFE_BLINK_MS
    div r8                              ; Phase counts down ..., 1, 0
    test eax, 1                         ; Odd phase = visible (starts visible)
    jz .check_hurt
    mov rcx, 39
    xor edx, edx
    lea r8, [str_last_life]
    mov r9d, ATTR_HURT_BLINK
    call term_draw_str

.check_hurt:
    mov rcx, [hurt_until]
    sub rcx, r12                        ; RCX = ms of warning left
    jle .draw_lives

    mov rax, rcx
    xor edx, edx
    mov r8d, HURT_BLINK_MS
    div r8
    test eax, 1                         ; Toggle every HURT_BLINK_MS
    jz .draw_minus
    mov ebx, ATTR_HURT_BLINK
.draw_minus:
    mov rcx, 36
    xor edx, edx
    lea r8, [str_minus_one]
    mov r9d, ATTR_HURT
    call term_draw_str

.draw_lives:
    mov rcx, 34                         ; Right after " | Lives: "
    xor edx, edx
    movsxd r8, dword [lives]
    mov r9d, ebx
    call term_draw_int

    ; Controls subheader
    mov rcx, 1
    lea rdx, [str_help]
    mov r8d, ATTR_BG
    call term_draw_str_center

    ; 2. Draw Arena Border Box
    mov rcx, BOX_X
    mov rdx, BOX_Y
    mov r8, BOX_W
    mov r9, BOX_H
    mov qword [rsp + 32], ATTR_BORDER
    mov qword [rsp + 40], BOX_DOUBLE
    call term_draw_box

    ; 3. Draw Bricks
    xor r12d, r12d                      ; row = 0..BRICK_ROWS-1
.row_loop:
    cmp r12d, BRICK_ROWS
    jge .draw_paddle

    xor r13d, r13d                      ; col = 0..BRICK_COLS-1
.col_loop:
    cmp r13d, BRICK_COLS
    jge .next_row

    mov ebx, r12d
    imul ebx, BRICK_COLS
    add ebx, r13d
    lea rsi, [bricks]
    movzx eax, byte [rsi + rbx]         ; EAX = hits left
    test eax, eax
    jz .next_col

    ; Pick color table by damage: full / damaged / last hit point
    lea rsi, [row_hp]
    movzx edx, byte [rsi + r12]         ; EDX = row's full hp
    lea rsi, [row_attrs]
    cmp eax, edx
    je .pick_attr
    lea rsi, [row_attrs_last]
    cmp eax, 1
    je .pick_attr
    lea rsi, [row_attrs_hurt]
.pick_attr:
    movzx r9d, byte [rsi + r12]

    ; Draw row's pattern at (BRICK_X0 + col * BRICK_W, BRICK_Y0 + row)
    lea ecx, [r13d * BRICK_W + BRICK_X0]
    lea edx, [r12d + BRICK_Y0]
    lea r8, [brick_patterns]
    lea rax, [r12 + r12 * 4]            ; row * 5 bytes
    add r8, rax
    call term_draw_str

.next_col:
    inc r13d
    jmp .col_loop
.next_row:
    inc r12d
    jmp .row_loop

    ; 4. Draw Paddle sprite column by column
.draw_paddle:
    xor ebx, ebx
.paddle_loop:
    cmp ebx, PADDLE_W
    jge .draw_ball
    mov ecx, [paddle_x]
    add ecx, ebx
    mov edx, PADDLE_Y
    lea rsi, [paddle_chars]
    movzx r8d, byte [rsi + rbx]
    lea rsi, [paddle_attrs]
    movzx r9d, byte [rsi + rbx]
    call term_draw_char
    inc ebx
    jmp .paddle_loop

    ; 5. Draw Ball
.draw_ball:
    mov ecx, [ball_x]
    mov edx, [ball_y]
    mov r8d, 'O'
    mov r9d, ATTR_BALL
    call term_draw_char

    ; 6. Draw Centered Banner for current state
    mov eax, [game_state]
    cmp eax, STATE_SERVE
    je .banner_serve
    cmp eax, STATE_WIN
    je .banner_win
    cmp eax, STATE_LOSE
    je .banner_lose
    jmp .present

.banner_serve:
    mov rcx, ROWS - 1
    lea rdx, [str_serve]
    mov r8d, ATTR_INFO
    call term_draw_str_center
    jmp .present

.banner_win:
    mov rcx, ROWS - 1
    lea rdx, [str_win]
    mov r8d, ATTR_WIN
    call term_draw_str_center
    jmp .present

.banner_lose:
    call draw_game_over_panel
    mov rcx, ROWS - 1
    lea rdx, [str_gameover]
    mov r8d, ATTR_GAMEOVER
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

; ---------------------------------------------------------------------------
; draw_game_over_panel: Big red-framed "GAME OVER" pixel text + final score
; ---------------------------------------------------------------------------
draw_game_over_panel:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 32

    ; 1. Solid red frame: fill the whole panel, then hollow out the inside
    mov r12d, GO_BOX_Y
.frame_loop:
    cmp r12d, GO_BOX_Y + GO_BOX_H
    jge .inner_init
    mov ecx, GO_BOX_X
    mov edx, r12d
    lea r8, [str_go_row]
    mov r9d, ATTR_GO_FRAME
    call term_draw_str
    inc r12d
    jmp .frame_loop

.inner_init:
    mov r12d, GO_BOX_Y + 1
.inner_loop:
    cmp r12d, GO_BOX_Y + GO_BOX_H - 1
    jge .art_init
    mov ecx, GO_BOX_X + 2
    mov edx, r12d
    lea r8, [str_go_inner]
    mov r9d, ATTR_BG
    call term_draw_str
    inc r12d
    jmp .inner_loop

    ; 2. Big pixel-font text, color pulses every GO_BLINK_MS
.art_init:
    call term_ticks
    xor edx, edx
    mov ecx, GO_BLINK_MS
    div rcx
    mov r14d, ATTR_GO_ART_A
    test eax, 1
    jz .art_rows
    mov r14d, ATTR_GO_ART_B

.art_rows:
    lea rbx, [go_art]                   ; RBX walks the art bytes
    xor r12d, r12d                      ; row = 0..GO_ART_H-1
.art_row_loop:
    cmp r12d, GO_ART_H
    jge .draw_score

    xor r13d, r13d                      ; col = 0..GO_ART_W-1
.art_col_loop:
    cmp r13d, GO_ART_W
    jge .art_next_row
    cmp byte [rbx], '#'
    jne .art_next_col

    lea ecx, [r13d + GO_ART_X]
    lea edx, [r12d + GO_ART_Y]
    mov r8d, ' '                        ; Pixel = colored background cell
    mov r9d, r14d
    call term_draw_char

.art_next_col:
    inc rbx
    inc r13d
    jmp .art_col_loop
.art_next_row:
    inc r12d
    jmp .art_row_loop

    ; 3. Final score line
.draw_score:
    mov ecx, GO_SCORE_X
    mov edx, GO_SCORE_Y
    lea r8, [str_final_score]
    mov r9d, ATTR_GO_SCORE
    call term_draw_str

    mov ecx, GO_SCORE_X + 13            ; Right after "FINAL SCORE: "
    mov edx, GO_SCORE_Y
    movsxd r8, dword [score]
    mov r9d, ATTR_GO_SCORE
    call term_draw_int

    add rsp, 32
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret
