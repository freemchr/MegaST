; ****************************************************************************
; MegaST: test of FC_TOS_VER (CORE/m2m-rom/fcswitch.asm, taken out of it by
; run.sh) in the QNICE emulator with the real FAT32 library on an SD card
; image (../mntmem/make_sd.py tosver): the major version from the TOS header
; (offset 2), the file is at its start again afterwards (the next byte read is
; the first one, $60), R9 and R10 are kept; a file of 1 byte gives 0xFFFF.
;
; This machine is based on AtariST_MiSTer
; Powered by MiSTer2MEGA65
; MEGA65 port done by Chris Freeman in 2026 and licensed under GPL v3
; ****************************************************************************

#define RELEASE
#include "../../../M2M/rom/main.asm"

START_FIRMWARE  MOVE    STR_START, R8
                SYSCALL(puts, 1)
                MOVE    FAILS, R0
                MOVE    0, @R0
                MOVE    HANDLE_DEV, R8          ; mount the SD card
                MOVE    1, R9
                SYSCALL(f32_mnt_sd, 1)

                MOVE    TV_TABLE, R4
_TV_1           CMP     0, @R4                  ; end of the table?
                RBRA    _TV_END, Z
                MOVE    HANDLE_DEV, R8
                MOVE    FDH, R9
                MOVE    @R4++, R10              ; file name
                XOR     R11, R11
                SYSCALL(f32_fopen, 1)
                MOVE    R10, R8                 ; opened?
                XOR     R9, R9
                RSUB    CHECK_EQ, 1
                MOVE    FDH, R8
                MOVE    0x1234, R9
                MOVE    0x5678, R10
                RSUB    FC_TOS_VER, 1
                MOVE    R9, R5
                MOVE    R10, R6
                MOVE    @R4++, R9               ; the version
                RSUB    CHECK_EQ, 1
                MOVE    R5, R8                  ; R9, R10 kept
                MOVE    0x1234, R9
                RSUB    CHECK_EQ, 1
                MOVE    R6, R8
                MOVE    0x5678, R9
                RSUB    CHECK_EQ, 1
                MOVE    FDH, R8                 ; at the start again
                SYSCALL(f32_fread, 1)
                MOVE    R9, R8
                MOVE    0x0060, R9
                RSUB    CHECK_EQ, 1
                RBRA    _TV_1, 1

_TV_END         MOVE    FAILS, R0
                CMP     0, @R0
                RBRA    _T_FAIL, !Z
                MOVE    STR_OK, R8
                SYSCALL(puts, 1)
                HALT
_T_FAIL         MOVE    STR_FAIL, R8
                SYSCALL(puts, 1)
                MOVE    @R0, R8
                SYSCALL(puthex, 1)
                SYSCALL(crlf, 1)
                HALT

; R8 = got, R9 = expected: count and log a mismatch
CHECK_EQ        SYSCALL(enter, 1)
                CMP     R8, R9
                RBRA    _CE_RET, Z
                MOVE    FAILS, R0
                ADD     1, @R0
                MOVE    R8, R0
                MOVE    STR_FAILT, R8
                SYSCALL(puts, 1)
                MOVE    R0, R8
                SYSCALL(puthex, 1)
                MOVE    STR_EXP, R8
                SYSCALL(puts, 1)
                MOVE    R9, R8
                SYSCALL(puthex, 1)
                SYSCALL(crlf, 1)
_CE_RET         SYSCALL(leave, 1)
                RET

#include "fc_tos_ver.asm"

TV_TABLE        .DW     N_404, 0x0004, N_306, 0x0003, N_EMU, 0x0002
                .DW     N_ONE, 0xFFFF, 0
N_404           .ASCII_W "/atarist/t404.img"
N_306           .ASCII_W "/atarist/t306.img"
N_EMU           .ASCII_W "/atarist/emu.img"
N_ONE           .ASCII_W "/atarist/one.img"
STR_START       .ASCII_W "tosver test\n"
STR_OK          .ASCII_W "OK\n"
STR_FAIL        .ASCII_W "FAIL: failed checks: "
STR_FAILT       .ASCII_W "  FAIL: got "
STR_EXP         .ASCII_W " expected "

                .ORG    0x8000
HANDLE_DEV      .BLOCK  FAT32$DEV_STRUCT_SIZE
FDH             .BLOCK  FAT32$FDH_STRUCT_SIZE
FAILS           .BLOCK  1

                .ORG    0xFEE0
#include "../../../M2M/rom/main_vars.asm"
