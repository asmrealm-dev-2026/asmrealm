default rel
bits 64

%include "term_api.inc"

extern GetStdHandle
extern GetConsoleMode
extern SetConsoleMode
extern GetConsoleOutputCP
extern SetConsoleOutputCP
extern SetConsoleScreenBufferSize
extern SetConsoleWindowInfo
extern WriteConsoleA
extern WriteConsoleOutputA
extern GetNumberOfConsoleInputEvents
extern ReadConsoleInputA
extern GetTickCount64
extern Sleep

section .data
    ; ANSI sequence: Switch to Alt Buffer, Enable VT, Hide Cursor
    ansi_init db 27, "[?1049h", 27, "[?25l", 0
    ansi_init_len equ $ - ansi_init

    ; ANSI sequence: Show Cursor, Restore Main Buffer
    ansi_exit db 27, "[?25h", 27, "[?1049l", 0
    ansi_exit_len equ $ - ansi_exit

    ; COORD { COLS, ROWS } packed into 32 bits (X in low word, Y in high word)
    buf_size dd (ROWS << 16) | COLS
    buf_coord dd 0

section .bss
    hOut        resq 1
    hIn         resq 1
    origOutMode resd 1
    origInMode  resd 1
    origOutCP   resd 1
    bytesWritten resd 1
    numEvents   resd 1

    ; Backbuffer: COLS * ROWS * 4 bytes (CHAR_INFO is 2 bytes char + 2 bytes attr)
    backbuffer  resd COLS * ROWS
    writeRegion resw 4  ; SMALL_RECT { Left, Top, Right, Bottom }
    inputRecord resb 20 ; Win32 INPUT_RECORD struct
    rng_state resq 1

section .text
global term_init
global term_shutdown
global term_clear
global term_draw_char
global term_draw_str
global term_present
global term_poll_input

; void term_init()
term_init:
    push rbp
    mov rbp, rsp
    sub rsp, 48                 ; 32 shadow + 16 local/alignment

    ; Save original output code page
    call GetConsoleOutputCP
    mov [origOutCP], eax

    ; Use CP437 for box-drawing characters
    test eax, eax
    jz .skip_cp

    mov ecx, 437
    call SetConsoleOutputCP

.skip_cp:
    ; 1. Get Handles
    mov ecx, STD_OUTPUT_HANDLE
    call GetStdHandle
    mov [hOut], rax

    mov ecx, STD_INPUT_HANDLE
    call GetStdHandle
    mov [hIn], rax

    ; 2. Enable ANSI VT processing on stdout
    mov rcx, [hOut]
    lea rdx, [origOutMode]
    call GetConsoleMode

    mov rcx, [hOut]
    mov edx, [origOutMode]
    or edx, ENABLE_VIRTUAL_TERMINAL_PROCESSING
    call SetConsoleMode

    ; 3. Configure stdin for raw key + mouse events (disable QuickEdit)
    mov rcx, [hIn]
    lea rdx, [origInMode]
    call GetConsoleMode

    mov rcx, [hIn]
    mov edx, ENABLE_EXTENDED_FLAGS | ENABLE_WINDOW_INPUT | ENABLE_MOUSE_INPUT
    call SetConsoleMode

    ; 4. Enter Alternate Screen Buffer & Hide Cursor via ANSI
    mov rcx, [hOut]
    lea rdx, [ansi_init]
    mov r8d, ansi_init_len
    lea r9, [bytesWritten]
    mov qword [rsp + 32], 0
    call WriteConsoleA

    ; 5. Resize Window & Buffer (Shrink window first, set buffer, expand window)
    mov word [writeRegion], 0
    mov word [writeRegion + 2], 0
    mov word [writeRegion + 4], 1
    mov word [writeRegion + 6], 1
    mov rcx, [hOut]
    mov edx, 1
    lea r8, [writeRegion]
    call SetConsoleWindowInfo

    mov rcx, [hOut]
    mov edx, [buf_size]
    call SetConsoleScreenBufferSize

    mov word [writeRegion + 4], COLS - 1
    mov word [writeRegion + 6], ROWS - 1
    mov rcx, [hOut]
    mov edx, 1
    lea r8, [writeRegion]
    call SetConsoleWindowInfo

    ; Seed PRNG inside term_init
    call GetTickCount64
    or rax, 1                   ; Guarantee non-zero state for xorshift64
    mov [rng_state], rax

    leave
    ret

; void term_shutdown()
term_shutdown:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov rcx, [hOut]
    lea rdx, [ansi_exit]
    mov r8d, ansi_exit_len
    lea r9, [bytesWritten]
    mov qword [rsp + 32], 0
    call WriteConsoleA

    mov rcx, [hOut]
    mov edx, [origOutMode]
    call SetConsoleMode

    ; Restore original output code page
    mov ecx, [origOutCP]
    test ecx, ecx
    jz .done

    call SetConsoleOutputCP

.done:
    leave
    ret

; void term_clear(uint16_t attr) -> rcx = attr
term_clear:
    lea rdi, [backbuffer]
    mov eax, ecx
    shl eax, 16
    mov ax, ' '                 ; Space character + attribute
    mov ecx, COLS * ROWS
    rep stosd
    ret

; void term_draw_char(int x, int y, char ch, uint16_t attr)
term_draw_char:
    cmp rcx, 0
    jl .done
    cmp rcx, COLS
    jge .done
    cmp rdx, 0
    jl .done
    cmp rdx, ROWS
    jge .done

    imul rdx, COLS
    add rdx, rcx
    lea rax, [backbuffer]
    mov word [rax + rdx * 4], r8w       ; ASCII char
    mov word [rax + rdx * 4 + 2], r9w   ; Color attribute
.done:
    ret

; void term_draw_str(int x, int y, const char* str, uint16_t attr)
term_draw_str:
    push rbx
    push rsi
    push r12
    push r13

    mov rbx, rcx                ; rbx = x
    mov r12, rdx                ; r12 = y (preserved across calls)
    mov rsi, r8                 ; rsi = str pointer
    mov r13, r9                 ; r13 = attr (preserved across calls)
.loop:
    movzx r8d, byte [rsi]
    test r8b, r8b
    jz .done

    mov rcx, rbx
    mov rdx, r12
    mov r9, r13
    call term_draw_char

    inc rbx
    inc rsi
    jmp .loop
.done:
    pop r13
    pop r12
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; void term_draw_str_center(int y, const char* str, uint16_t attr)
; ---------------------------------------------------------------------------
term_draw_str_center:
    push rbx
    push rsi
    push r12

    mov rbx, rcx                ; y
    mov rsi, rdx                ; str
    mov r12, r8                 ; attr

    ; Measure string length
    xor ecx, ecx
.len_loop:
    cmp byte [rsi + rcx], 0
    je .len_done
    inc rcx
    jmp .len_loop

.len_done:
    mov rax, COLS
    sub rax, rcx
    sar rax, 1                  ; x = (COLS - len) / 2
    mov rcx, rax
    mov rdx, rbx
    mov r8, rsi
    mov r9, r12
    call term_draw_str

    pop r12
    pop rsi
    pop rbx
    ret

; ---------------------------------------------------------------------------
; void term_draw_int(int x, int y, int64_t val, uint16_t attr)
; ---------------------------------------------------------------------------
term_draw_int:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 40                 ; 32 shadow + 8 local buffer (aligned)

    mov r10, rdx                ; Save y
    mov rax, r8                 ; Value to convert
    lea r8, [rbp - 9]           ; End of local string buffer (below saved RBX)
    mov byte [r8], 0            ; Null terminator
    mov ebx, 10                 ; Divisor

    xor r11d, r11d              ; Negative flag
    test rax, rax
    jns .digit_loop
    neg rax
    mov r11d, 1

.digit_loop:
    xor edx, edx
    div rbx                     ; RAX = quotient, RDX = remainder
    add dl, '0'
    dec r8
    mov [r8], dl
    test rax, rax
    jnz .digit_loop

    test r11d, r11d
    jz .draw
    dec r8
    mov byte [r8], '-'

.draw:
    ; RCX (x) and R9 (attr) were never modified
    mov rdx, r10                ; Restore y
    call term_draw_str

    add rsp, 40
    pop rbx
    leave
    ret

; ---------------------------------------------------------------------------
; void term_draw_box(int x, int y, int w, int h, uint16_t attr, int style)
; ---------------------------------------------------------------------------
term_draw_box:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8                  ; Align stack to 16 bytes (7 pushes = 56B + 8B = 64B)

    mov r12, rcx                ; x
    mov r13, rdx                ; y
    mov r14, r8                 ; w
    mov r15, r9                 ; h
    movzx esi, word [rbp + 48]  ; attr (5th arg)
    mov eax, [rbp + 56]         ; style (6th arg)

    ; Load 6 box characters into RBX packed bytes: [TL, TR, BL, BR, H, V]
    cmp eax, BOX_DOUBLE
    je .style_double
    cmp eax, BOX_SOLID
    je .style_solid
    mov rbx, 0xB3C4D9C0BFDA     ; Single line CP437
    jmp .draw_corners
.style_double:
    mov rbx, 0xBACDBCC8BBC9     ; Double line CP437
    jmp .draw_corners
.style_solid:
    mov rbx, 0xDBDBDBDBDBDB     ; Solid block CP437

.draw_corners:
    ; Top-Left (x, y)
    mov rcx, r12
    mov rdx, r13
    movzx r8d, bl
    mov r9d, esi
    call term_draw_char

    ; Top-Right (x + w - 1, y)
    lea rcx, [r12 + r14 - 1]
    mov rdx, r13
    mov rax, rbx
    shr rax, 8
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    ; Bottom-Left (x, y + h - 1)
    mov rcx, r12
    lea rdx, [r13 + r15 - 1]
    mov rax, rbx
    shr rax, 16
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    ; Bottom-Right (x + w - 1, y + h - 1)
    lea rcx, [r12 + r14 - 1]
    lea rdx, [r13 + r15 - 1]
    mov rax, rbx
    shr rax, 24
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    ; Horizontal edges (x + 1 .. x + w - 2)
    mov rdi, 1
.h_loop:
    lea rax, [r14 - 1]
    cmp rdi, rax
    jge .v_init

    lea rcx, [r12 + rdi]
    mov rdx, r13
    mov rax, rbx
    shr rax, 32
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    lea rcx, [r12 + rdi]
    lea rdx, [r13 + r15 - 1]
    mov rax, rbx
    shr rax, 32
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    inc rdi
    jmp .h_loop

    ; Vertical edges (y + 1 .. y + h - 2)
.v_init:
    mov rdi, 1
.v_loop:
    lea rax, [r15 - 1]
    cmp rdi, rax
    jge .done

    mov rcx, r12
    lea rdx, [r13 + rdi]
    mov rax, rbx
    shr rax, 40
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    lea rcx, [r12 + r14 - 1]
    lea rdx, [r13 + rdi]
    mov rax, rbx
    shr rax, 40
    movzx r8d, al
    mov r9d, esi
    call term_draw_char

    inc rdi
    jmp .v_loop

.done:
    add rsp, 8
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
; int64_t term_rand_range(int64_t min, int64_t max)
; ---------------------------------------------------------------------------
term_rand_range:
    mov rax, [rng_state]
    mov r8, rax
    shl r8, 13
    xor rax, r8
    mov r8, rax
    shr r8, 7
    xor rax, r8
    mov r8, rax
    shl r8, 17
    xor rax, r8
    mov [rng_state], rax

    ; range = max - min + 1
    mov r8, rdx
    sub r8, rcx
    inc r8
    xor edx, edx
    div r8                      ; RDX = rax % range
    lea rax, [rdx + rcx]        ; result = min + remainder
    ret

; ---------------------------------------------------------------------------
; uint64_t term_ticks() / void term_sleep(uint32_t ms)
; ---------------------------------------------------------------------------
term_ticks:
    sub rsp, 40
    call GetTickCount64
    add rsp, 40
    ret

term_sleep:
    sub rsp, 40
    call Sleep
    add rsp, 40
    ret

; void term_present()
term_present:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov word [writeRegion], 0
    mov word [writeRegion + 2], 0
    mov word [writeRegion + 4], COLS - 1
    mov word [writeRegion + 6], ROWS - 1

    mov rcx, [hOut]
    lea rdx, [backbuffer]
    mov r8d, [buf_size]
    mov r9d, [buf_coord]
    lea rax, [writeRegion]
    mov [rsp + 32], rax
    call WriteConsoleOutputA

    leave
    ret

; int term_poll_input(INPUT_EVENT* out_event)
term_poll_input:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 40                 ; 32 shadow + 8 align (with push rbx)

    mov rbx, rcx                ; Save pointer to INPUT_EVENT

.check_queue:
    mov rcx, [hIn]
    lea rdx, [numEvents]
    call GetNumberOfConsoleInputEvents
    cmp dword [numEvents], 0
    je .empty

    mov rcx, [hIn]
    lea rdx, [inputRecord]
    mov r8d, 1
    lea r9, [numEvents]
    call ReadConsoleInputA

    movzx eax, word [inputRecord]
    cmp ax, KEY_EVENT
    je .handle_key
    cmp ax, MOUSE_EVENT
    je .handle_mouse
    jmp .check_queue

.handle_key:
    ; Only trigger on key down (bKeyDown != 0 at offset 4)
    cmp dword [inputRecord + 4], 0
    je .check_queue
    mov dword [rbx + INPUT_EVENT.type], 1
    mov ax, [inputRecord + 10]  ; wVirtualKeyCode
    mov [rbx + INPUT_EVENT.key_code], ax
    mov eax, 1
    jmp .done

.handle_mouse:
    ; Only trigger on button press (dwEventFlags == 0 at offset 16)
    cmp dword [inputRecord + 16], 0
    jne .check_queue
    mov eax, [inputRecord + 8]  ; dwButtonState
    test eax, eax
    jz .check_queue
    mov dword [rbx + INPUT_EVENT.type], 2
    mov [rbx + INPUT_EVENT.mouse_btn], eax
    mov eax, [inputRecord + 4]  ; dwMousePosition (COORD)
    mov [rbx + INPUT_EVENT.mouse_x], ax
    shr eax, 16
    mov [rbx + INPUT_EVENT.mouse_y], ax
    mov eax, 1
    jmp .done

.empty:
    xor eax, eax
.done:
    add rsp, 40
    pop rbx
    leave
    ret