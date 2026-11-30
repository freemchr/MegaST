; ****************************************************************************
; MegaST: test of FC_AUT_NAME (CORE/m2m-rom/fcswitch.asm, taken out of it by
; run.sh with FC_TOS_VFIT, FC_TOS_VER and the strings) in the QNICE emulator
; with the real FAT32 library on an SD card image (../mntmem/make_sd.py
; auto:...): which file the auto-load TOS is for the machine, and FC_NOTOS
; when no file fits it (never a TOS of the other machine). The cases of one
; SD card image are in auto_cases.asm (written by run.sh): machine, expected
; name (DEF_NAME = the default name, i.e. none fits), expected FC_NOTOS.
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
                MOVE    CONFIG_DEVH, R8         ; mount the SD card
                MOVE    1, R9
                SYSCALL(f32_mnt_sd, 1)

                MOVE    AN_TABLE, R4
_AN_1           CMP     0xFFFF, @R4             ; end of the table?
                RBRA    _AN_END, Z
                MOVE    MACH, R0
                MOVE    @R4++, @R0
                MOVE    FC_NOTOS, R0            ; must be set again
                MOVE    0x5555, @R0
                XOR     R8, R8                  ; ROM 0: the TOS
                MOVE    DEF_NAME, R9
                RSUB    FC_AUT_NAME, 1
                MOVE    R9, R8                  ; the name
                MOVE    @R4++, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_NOTOS, R8
                MOVE    @R8, R8
                MOVE    @R4++, R9
                RSUB    CHECK_EQ, 1
                MOVE    1, R8                   ; another ROM: name kept
                MOVE    DEF_NAME, R9
                RSUB    FC_AUT_NAME, 1
                MOVE    R9, R8
                MOVE    DEF_NAME, R9
                RSUB    CHECK_EQ, 1
                RBRA    _AN_1, 1

_AN_END         MOVE    FAILS, R0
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

FC_MACHID       MOVE    MACH, R8                ; stub: the machine in the menu
                MOVE    @R8, R8
                RET

#include "fc_aut.asm"
#include "auto_cases.asm"

DEF_NAME        .ASCII_W "/atarist/tos.img"
STR_START       .ASCII_W "autoname test\n"
STR_OK          .ASCII_W "OK\n"
STR_FAIL        .ASCII_W "FAIL: failed checks: "
STR_FAILT       .ASCII_W "  FAIL: got "
STR_EXP         .ASCII_W " expected "

                .ORG    0x8000
CONFIG_DEVH     .BLOCK  FAT32$DEV_STRUCT_SIZE
CRTROM_AUT_FILE .BLOCK  FAT32$FDH_STRUCT_SIZE
FC_NOTOS        .BLOCK  1
MACH            .BLOCK  1
FAILS           .BLOCK  1

                .ORG    0xFEE0
#include "../../../M2M/rom/main_vars.asm"
