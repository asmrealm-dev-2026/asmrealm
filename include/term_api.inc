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

; Shared library functions
extern term_init        ; rcx = cols, rdx = rows
extern term_shutdown    ; restores cursor and main screen buffer
extern term_clear       ; rcx = fill attribute (bg/fg color byte)
extern term_draw_char   ; rcx = x, rdx = y, r8 = char, r9 = attr
extern term_draw_str    ; rcx = x, rdx = y, r8 = ptr to null-term str, r9 = attr
extern term_present     ; flushes backbuffer to console via WriteConsoleOutputA
extern term_poll_input  ; rcx = ptr to INPUT_EVENT struct -> rax = 1 if event, 0 if empty

; Unified input event returned by term_poll_input
struc INPUT_EVENT
    .type       resd 1  ; 1 = Key, 2 = Mouse
    .key_code   resw 1  ; Virtual key code (VK_UP, 'W', etc.)
    .mouse_x    resw 1  ; Column
    .mouse_y    resw 1  ; Row
    .mouse_btn  resd 1  ; 1 = Left, 2 = Right
endstruc

%endif