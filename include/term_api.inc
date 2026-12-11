%ifndef TERM_API_INC
%define TERM_API_INC

; Win32 Constants
STD_INPUT_HANDLE  equ -10
STD_OUTPUT_HANDLE equ -11

ENABLE_VIRTUAL_TERMINAL_PROCESSING equ 0x0004
ENABLE_EXTENDED_FLAGS              equ 0x0080
ENABLE_WINDOW_INPUT                equ 0x0008
ENABLE_MOUSE_INPUT                 equ 0x0010

KEY_EVENT   equ 0x0001
MOUSE_EVENT equ 0x0002

; Screen dimensions
COLS equ 60
ROWS equ 30

; Standard Console Colors (0..15)
COL_BLACK        equ 0x0
COL_BLUE         equ 0x1
COL_GREEN        equ 0x2
COL_CYAN         equ 0x3
COL_RED          equ 0x4
COL_MAGENTA      equ 0x5
COL_BROWN        equ 0x6
COL_LIGHT_GRAY   equ 0x7
COL_DARK_GRAY    equ 0x8
COL_LIGHT_BLUE   equ 0x9
COL_LIGHT_GREEN  equ 0xA
COL_LIGHT_CYAN   equ 0xB
COL_LIGHT_RED    equ 0xC
COL_LIGHT_MAGENTA equ 0xD
COL_YELLOW       equ 0xE
COL_WHITE        equ 0xF

; Helper macro: ATTR(foreground, background) -> byte value
%define ATTR(fg, bg) (((bg) << 4) | (fg))

; Box border styles for term_draw_box
BOX_SINGLE equ 0    ; ┌─┐ │ └─┘ (CP437: 0xDA, 0xC4, 0xBF, 0xB3, 0xC0, 0xD9)
BOX_DOUBLE equ 1    ; ╔═╗ ║ ╚═╝ (CP437: 0xC9, 0xCD, 0xBB, 0xBA, 0xC8, 0xBC)
BOX_SOLID  equ 2    ; █ blocks  (CP437: 0xDB)

; Core lifecycle & rendering
extern term_init            ; initializes console, alt buffer, & PRNG seed
extern term_shutdown        ; restores cursor and main screen buffer
extern term_clear           ; rcx = fill attribute
extern term_draw_char       ; rcx = x, rdx = y, r8 = char, r9 = attr
extern term_draw_str        ; rcx = x, rdx = y, r8 = ptr to str, r9 = attr
extern term_draw_str_center ; rcx = y, rdx = ptr to str, r8 = attr
extern term_draw_int        ; rcx = x, rdx = y, r8 = value, r9 = attr
extern term_draw_box        ; rcx = x, rdx = y, r8 = w, r9 = h, [rsp+32] = attr, [rsp+40] = style
extern term_fill_rect       ; rcx = x, rdx = y, r8 = w, r9 = h, [rsp+32] = char, [rsp+40] = attr
extern term_present         ; flushes backbuffer to console

; Input, timing, & RNG
extern term_poll_input      ; rcx = ptr to INPUT_EVENT -> rax = 1 if event, 0 if empty
extern term_ticks           ; -> rax = milliseconds since system start (GetTickCount64)
extern term_sleep           ; rcx = milliseconds to sleep
extern term_rand_range      ; rcx = min (inclusive), rdx = max (inclusive) -> rax = random int

struc INPUT_EVENT
    .type       resd 1      ; 1 = Key, 2 = Mouse
    .key_code   resw 1      ; Virtual key code
    .mouse_x    resw 1      ; Column
    .mouse_y    resw 1      ; Row
    .mouse_btn  resd 1      ; 1 = Left, 2 = Right
endstruc

%endif