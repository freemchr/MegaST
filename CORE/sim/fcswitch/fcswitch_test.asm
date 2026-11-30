; ****************************************************************************
; MegaST: test of the switch between the ST and the Falcon
; (CORE/m2m-rom/fcswitch.asm) in the QNICE emulator, see run.sh. The menu bit,
; the loaders and the window are stubs that count their calls.
;
; 1. FC_INIT with the ST: FC_MACH = 0
; 2. FC_CHECK, still the ST: no hold, the menu stays open; FC_SWITCH: nothing
;    loaded
; 3. Falcon chosen: hold and the menu closes; back to the ST (only possible
;    if the menu stayed open): no hold
; 4. Falcon, FC_SWITCH without any manual TOS: auto-load TOS, FC_MACH = 1,
;    the remembered images are saved
; 5. A manual TOS for the Falcon is loaded and remembered ("/F"), the ST has
;    one remembered ("/S", parked in the entry of the ST), a cartridge is
;    loaded. ST: the Falcon TOS is unloaded, "/S" and the cartridge are
;    loaded, no auto-load, "/F" is parked in the entry of the Falcon,
;    FC_MACH = 0
; 6. Falcon again: "/F" is loaded, "/S" is parked again
; 7. The ST has no manual TOS any more: ST: the Falcon TOS is unloaded and the
;    ST gets its auto-load TOS
; 8. Without the file of the remembered images (MNT_ON = 0) nothing is
;    swapped: Falcon: auto-load TOS
;    The menu is closed: the TOS line is unmarked with M2M$SET_SETTING, not
;    with M2M$FORCE_MENU (OPTM_SET goes fatal)
; 9. FC_AUT_NAME keeps the name of other auto-load ROMs and the TOS of the ST
; 10. FC_TOS_CHECK: the ST refuses a 512 KB TOS, the Falcon one of 192 or
;    256 KB; a cartridge (chosen on the "Cartridge:" line, FB_LASTCALLER,
;    any size: 16, 64, 128 KB, .stc) passes on the ST, on the Falcon only
;    when it is a remembered one (MNT_CTX_RESTORE), other sizes pass
; 11. The manual TOS was removed with Space (MNT_CRT_EJECT: forgotten,
;    FC_HOLD, FC_RELOAD): FC_SWITCH unloads it and loads the auto-load TOS of
;    the same machine, the entry of the other machine is not swapped
; 12. The TT030 has its own TOS: Falcon -> TT holds and closes the menu,
;    FC_SWITCH parks the manual TOS of the Falcon ("/F") and takes the one of
;    the TT ("/T"); TT -> Falcon back; TT -> ST takes "/S", parks "/T";
;    FC_TOS_CHECK by machine and TOS version (FC_TOS_VER stubbed: TC_VER):
;    TOS 4.x not on the TT, TOS 3.x not on the Falcon, EmuTOS ($02) on both,
;    no cartridge on the TT; FC_INIT with the TT: FC_MACH = 2
;
; This machine is based on AtariST_MiSTer
; Powered by MiSTer2MEGA65
; MEGA65 port done by Chris Freeman in 2026 and licensed under GPL v3
; ****************************************************************************

#define RELEASE
#include "../../../M2M/rom/main.asm"
// the emulator keeps no I/O registers: the control register of the core in RAM
#define M2M$CSR TEST_CSR

START_FIRMWARE  MOVE    STR_START, R8
                SYSCALL(puts, 1)
                MOVE    FAILS, R0
                MOVE    0, @R0
                RSUB    CLR_CALLS, 1
                MOVE    CRTROM_MAN_LDF, R0
                MOVE    0, @R0++
                MOVE    0, @R0
                MOVE    MNT_PATHS, R8           ; all entries empty
                MOVE    2304, R9
                XOR     R10, R10
                SYSCALL(memset, 1)
                MOVE    MNT_ON, R0
                MOVE    0, @R0

                MOVE    TT_BIT, R0
                MOVE    0, @R0
                MOVE    FC_NOTOS, R0
                MOVE    0, @R0
                MOVE    AUTO_NOTOS, R0
                MOVE    0, @R0
                MOVE    N_MSG, R0
                MOVE    0, @R0

                ; 1.
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                RSUB    FC_INIT, 1
                MOVE    FC_MACH, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1

                ; 2.
                MOVE    OPTM_CLOSE_REQ, R0
                MOVE    0, @R0
                RSUB    FC_CHECK, 1
                MOVE    FC_HOLD, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    OPTM_CLOSE_REQ, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1

                ; 3.
                MOVE    MENU_BIT, R0
                MOVE    1, @R0
                RSUB    FC_CHECK, 1
                MOVE    FC_HOLD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    OPTM_CLOSE_REQ, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                RSUB    FC_CHECK, 1
                MOVE    FC_HOLD, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1

                ; 4.
                MOVE    MNT_ON, R0
                MOVE    1, @R0
                MOVE    MENU_BIT, R0
                MOVE    1, @R0
                RSUB    FC_CHECK, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD0, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_UNLOAD, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_SAVE, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_MACH, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_HOLD, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1

                ; 5.
                RSUB    CLR_CALLS, 1
                MOVE    CRTROM_MAN_LDF, R0
                MOVE    1, @R0++
                MOVE    1, @R0
                MOVE    ENTRY_TOS, R0
                MOVE    0x0046, @R0             ; "F"
                MOVE    ENTRY_PARK0, R0
                MOVE    0x0053, @R0             ; "S"
                MOVE    ENTRY_CART, R0
                MOVE    0x0043, @R0             ; "C"
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                RSUB    FC_CHECK, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_UNLOAD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD0, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD1, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_OSMOFF, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_TOS, R8
                MOVE    0x0053, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK1, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1
                MOVE    MNT_DIRTY, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_MACH, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_SETOFF, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1

                ; 6.
                RSUB    CLR_CALLS, 1
                MOVE    MENU_BIT, R0
                MOVE    1, @R0
                RSUB    FC_CHECK, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_UNLOAD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD0, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_TOS, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK0, R8
                MOVE    0x0053, R9
                RSUB    CHECK_EQ, 1

                ; 7.
                RSUB    CLR_CALLS, 1
                MOVE    ENTRY_PARK0, R0
                MOVE    0, @R0
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                RSUB    FC_CHECK, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_UNLOAD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD0, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_AUTO, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    CRTROM_MAN_LDF, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK1, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1

                ; 8.
                RSUB    CLR_CALLS, 1
                MOVE    MNT_ON, R0
                MOVE    0, @R0
                MOVE    MENU_BIT, R0
                MOVE    1, @R0
                RSUB    FC_CHECK, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD0, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK1, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_MACH, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1

                ; 9.
                MOVE    MENU_BIT, R0
                MOVE    1, @R0
                MOVE    1, R8                   ; another auto-load ROM
                MOVE    0x1234, R9
                RSUB    FC_AUT_NAME, 1
                MOVE    SCRATCH, R8
                MOVE    R9, @R8
                MOVE    0x1234, R9
                RSUB    CHECK_EQ, 1
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                XOR     R8, R8                  ; the TOS of the ST
                MOVE    0x1234, R9
                RSUB    FC_AUT_NAME, 1
                MOVE    SCRATCH, R8
                MOVE    R9, @R8
                MOVE    0x1234, R9
                RSUB    CHECK_EQ, 1

                ; 10. (machine, size high, size low, context, menu line,
                ; expected error); EmuTOS
                MOVE    TC_VER, R0
                MOVE    2, @R0
                MOVE    TC_TABLE, R0
_T10            CMP     0xFFFF, @R0
                RBRA    _T10_END, Z
                MOVE    MENU_BIT, R1
                MOVE    @R0++, @R1
                MOVE    TC_FDH, R1
                ADD     FAT32$FDH_SIZE_HI, R1
                MOVE    @R0++, @R1
                MOVE    TC_FDH, R1
                ADD     FAT32$FDH_SIZE_LO, R1
                MOVE    @R0++, @R1
                MOVE    TC_FDH, R8
                MOVE    @R0++, R9               ; context (low byte)
                MOVE    FB_LASTCALLER, R1
                MOVE    @R0++, @R1
                RSUB    FC_TOS_CHECK, 1
                MOVE    SCRATCH, R1
                MOVE    R8, @R1
                MOVE    R1, R8
                MOVE    @R0++, R9
                RSUB    CHECK_EQ, 1
                RBRA    _T10, 1
_T10_END
                ; 11.
                MOVE    MNT_ON, R0
                MOVE    1, @R0
                MOVE    FC_MACH, R0             ; the same machine
                MOVE    MENU_BIT, R1
                MOVE    @R0, @R1
                MOVE    ENTRY_TOS, R0           ; forgotten
                MOVE    0, @R0
                MOVE    ENTRY_PARK0, R0         ; TOS of the other machine
                MOVE    0x0053, @R0
                MOVE    CRTROM_MAN_LDF, R0      ; the manual TOS is loaded
                MOVE    1, @R0
                RSUB    CLR_CALLS, 1
                MOVE    FC_HOLD, R0
                MOVE    1, @R0
                MOVE    FC_RELOAD, R0
                MOVE    1, @R0
                RSUB    FC_SWITCH, 1
                MOVE    N_AUTO, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_UNLOAD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_SETOFF, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK0, R8
                MOVE    0x0053, R9
                RSUB    CHECK_EQ, 1
                MOVE    CRTROM_MAN_LDF, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_RELOAD, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_HOLD, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1

                ; 12.
                MOVE    MNT_ON, R0
                MOVE    1, @R0
                MOVE    FC_MACH, R0
                MOVE    1, @R0
                MOVE    ENTRY_TOS, R0
                MOVE    0x0046, @R0
                MOVE    ENTRY_PARK0, R0
                MOVE    0x0053, @R0
                MOVE    ENTRY_PARK1, R0
                MOVE    0, @R0
                MOVE    ENTRY_PARK2, R0
                MOVE    0x0054, @R0
                MOVE    CRTROM_MAN_LDF, R0      ; "/F" is loaded, no cartridge
                MOVE    1, @R0++
                MOVE    0, @R0
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                MOVE    TT_BIT, R0
                MOVE    1, @R0
                MOVE    OPTM_CLOSE_REQ, R0
                MOVE    0, @R0
                RSUB    CLR_CALLS, 1
                RSUB    FC_CHECK, 1
                MOVE    FC_HOLD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    OPTM_CLOSE_REQ, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_UNLOAD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_LOAD0, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    N_AUTO, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_MACH, R8
                MOVE    2, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_TOS, R8
                MOVE    0x0054, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK0, R8
                MOVE    0x0053, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK1, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK2, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                ; TT -> Falcon
                MOVE    MENU_BIT, R0
                MOVE    1, @R0
                MOVE    TT_BIT, R0
                MOVE    0, @R0
                RSUB    CLR_CALLS, 1
                RSUB    FC_CHECK, 1
                MOVE    FC_HOLD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                RSUB    FC_SWITCH, 1
                MOVE    N_LOAD0, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    FC_MACH, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_TOS, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK1, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK2, R8
                MOVE    0x0054, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK0, R8
                MOVE    0x0053, R9
                RSUB    CHECK_EQ, 1
                ; Falcon -> TT -> ST
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                MOVE    TT_BIT, R0
                MOVE    1, @R0
                RSUB    FC_CHECK, 1
                RSUB    FC_SWITCH, 1
                MOVE    ENTRY_TOS, R8
                MOVE    0x0054, R9
                RSUB    CHECK_EQ, 1
                MOVE    TT_BIT, R0
                MOVE    0, @R0
                RSUB    CLR_CALLS, 1
                RSUB    FC_CHECK, 1
                MOVE    FC_HOLD, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                RSUB    FC_SWITCH, 1
                MOVE    FC_MACH, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_TOS, R8
                MOVE    0x0053, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK0, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK1, R8
                MOVE    0x0046, R9
                RSUB    CHECK_EQ, 1
                MOVE    ENTRY_PARK2, R8
                MOVE    0x0054, R9
                RSUB    CHECK_EQ, 1
                ; FC_TOS_CHECK (machine, size high, size low, menu line,
                ; TOS version, expected error)
                MOVE    TT_TABLE, R0
_T12            CMP     0xFFFF, @R0
                RBRA    _T12_END, Z
                MOVE    MENU_BIT, R1            ; machine 0..2
                MOVE    0, @R1
                MOVE    TT_BIT, R1
                MOVE    0, @R1
                CMP     1, @R0
                RBRA    _T12_1, !Z
                MOVE    MENU_BIT, R1
                MOVE    1, @R1
_T12_1          CMP     2, @R0++
                RBRA    _T12_2, !Z
                MOVE    TT_BIT, R1
                MOVE    1, @R1
_T12_2          MOVE    TC_FDH, R1
                ADD     FAT32$FDH_SIZE_HI, R1
                MOVE    @R0++, @R1
                MOVE    TC_FDH, R1
                ADD     FAT32$FDH_SIZE_LO, R1
                MOVE    @R0++, @R1
                MOVE    FB_LASTCALLER, R1
                MOVE    @R0++, @R1
                MOVE    TC_VER, R1
                MOVE    @R0++, @R1
                MOVE    TC_FDH, R8
                XOR     R9, R9
                RSUB    FC_TOS_CHECK, 1
                MOVE    SCRATCH, R1
                MOVE    R8, @R1
                MOVE    R1, R8
                MOVE    @R0++, R9
                RSUB    CHECK_EQ, 1
                RBRA    _T12, 1
_T12_END
                MOVE    MENU_BIT, R0
                MOVE    0, @R0
                MOVE    TT_BIT, R0
                MOVE    1, @R0
                RSUB    FC_INIT, 1
                MOVE    FC_MACH, R8
                MOVE    2, R9
                RSUB    CHECK_EQ, 1

                ; 13. no TOS fits the machine (FC_NOTOS): a TOS restored at
                ; power on clears it (FC_INIT)
                MOVE    FC_NOTOS, R0
                MOVE    2, @R0
                MOVE    CRTROM_MAN_LDF, R0
                MOVE    1, @R0
                RSUB    FC_INIT, 1
                MOVE    FC_NOTOS, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                MOVE    CRTROM_MAN_LDF, R0
                MOVE    0, @R0

                ; 14. the main loop shows the message while nothing else is
                ; on the screen and keeps the core in reset; a TOS chosen
                ; with "TOS:" starts it
                MOVE    FC_HOLD, R0
                MOVE    0, @R0
                MOVE    FC_NOTOS, R0
                MOVE    2, @R0
                MOVE    M2M$CSR, R0
                MOVE    M2M$CSR_RESET, @R0
                RSUB    FC_SWITCH, 1
                MOVE    N_MSG, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                MOVE    LAST_MSG, R8
                MOVE    STR_FC_NOTT, R9
                RSUB    CHECK_EQ, 1
                RSUB    CHECK_RESET1, 1
                RSUB    FC_SWITCH, 1            ; shown: not again
                MOVE    N_MSG, R8
                MOVE    1, R9
                RSUB    CHECK_EQ, 1
                RSUB    SCR$OSM_OFF, 1          ; the menu closed: again
                MOVE    FC_NOTOS, R0
                MOVE    1, @R0
                RSUB    FC_SWITCH, 1
                MOVE    N_MSG, R8
                MOVE    2, R9
                RSUB    CHECK_EQ, 1
                MOVE    LAST_MSG, R8
                MOVE    STR_FC_NOFAL, R9
                RSUB    CHECK_EQ, 1
                RSUB    CHECK_RESET1, 1
                RSUB    FC_MAY_RUN, 1           ; power on: stays in reset
                RSUB    CHECK_NC, 1
                MOVE    CRTROM_MAN_LDF, R0      ; "TOS:"
                MOVE    1, @R0
                RSUB    FC_SWITCH, 1
                MOVE    FC_NOTOS, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                RSUB    CHECK_RESET0, 1
                RSUB    FC_MAY_RUN, 1
                RSUB    CHECK_C, 1
                MOVE    CRTROM_MAN_LDF, R0
                MOVE    0, @R0

                ; 15. the same machine chosen again: no start without a TOS
                MOVE    FC_MACH, R0             ; FC_MACH = TT (case 12)
                MOVE    2, @R0
                MOVE    FC_NOTOS, R0
                MOVE    2, @R0
                MOVE    M2M$CSR, R0
                MOVE    M2M$CSR_RESET, @R0
                RSUB    FC_CHECK, 1
                RSUB    CHECK_RESET1, 1
                MOVE    FC_NOTOS, R0            ; with a TOS it starts
                MOVE    0, @R0
                RSUB    FC_CHECK, 1
                RSUB    CHECK_RESET0, 1

                ; 16. switch to a machine without a fitting TOS: it stays in
                ; reset; back to the ST: it starts
                MOVE    MNT_ON, R0
                MOVE    0, @R0
                MOVE    FC_MACH, R0
                MOVE    0, @R0
                MOVE    FC_HOLD, R0
                MOVE    1, @R0
                MOVE    AUTO_NOTOS, R0          ; FC_AUT_NAME finds none
                MOVE    2, @R0
                MOVE    ENTRY_TOS, R0           ; no remembered TOS for it
                MOVE    0, @R0
                MOVE    CRTROM_MAN_LDF, R0
                MOVE    0, @R0
                MOVE    M2M$CSR, R0
                MOVE    M2M$CSR_RESET, @R0
                RSUB    FC_SWITCH, 1
                MOVE    FC_NOTOS, R8
                MOVE    2, R9
                RSUB    CHECK_EQ, 1
                RSUB    CHECK_RESET1, 1
                MOVE    TT_BIT, R0
                MOVE    0, @R0
                MOVE    FC_HOLD, R0
                MOVE    1, @R0
                MOVE    AUTO_NOTOS, R0
                MOVE    0, @R0
                RSUB    FC_SWITCH, 1
                MOVE    FC_NOTOS, R8
                MOVE    0, R9
                RSUB    CHECK_EQ, 1
                RSUB    CHECK_RESET0, 1

                MOVE    FAILS, R0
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

; the reset bit of the core: 1 (CHECK_RESET1) or 0 (CHECK_RESET0)
CHECK_RESET1    MOVE    1, R9
                RBRA    _CR_1, 1
CHECK_RESET0    XOR     R9, R9
_CR_1           MOVE    M2M$CSR, R8
                MOVE    @R8, R8
                AND     M2M$CSR_RESET, R8
                MOVE    SCRATCH, R10
                MOVE    R8, @R10
                MOVE    R10, R8
                RBRA    CHECK_EQ, 1
; carry set (CHECK_C) or clear (CHECK_NC)
CHECK_C         MOVE    1, R9
                RBRA    _CC_0, 1
CHECK_NC        MOVE    0, R9
_CC_0           MOVE    SCRATCH, R8             ; SCRATCH: the carry
                MOVE    1, @R8
                RBRA    _CC_1, C
                MOVE    0, @R8
_CC_1           RBRA    CHECK_EQ, 1

CLR_CALLS       MOVE    N_AUTO, R8
                MOVE    0, @R8++
                MOVE    0, @R8++
                MOVE    0, @R8++
                MOVE    0, @R8++
                MOVE    0, @R8++
                MOVE    0, @R8
                MOVE    N_SETOFF, R8
                MOVE    0, @R8
                MOVE    MNT_DIRTY, R8
                MOVE    0, @R8
                RET

; R8 = address of the value, R9 = expected: count and log a mismatch
CHECK_EQ        SYSCALL(enter, 1)
                MOVE    R8, R1                  ; R1: address (logged)
                MOVE    @R8, R8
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
                MOVE    STR_AT, R8
                SYSCALL(puts, 1)
                MOVE    R1, R8
                SYSCALL(puthex, 1)
                SYSCALL(crlf, 1)
_CE_RET         SYSCALL(leave, 1)
                RET

; stubs for the parts of the shell and of mntmem.asm that fcswitch.asm uses
MENU_FALCON     .EQU    16
MENU_TT         .EQU    17
FC_TOS_VER      MOVE    TC_VER, R8              ; stub: TOS version byte
                MOVE    @R8, R8
                RET
CRT_ID_CART     .EQU    1
CRTROM_MAN_MAX  .EQU    2
MNT_ENTRY_SZ    .EQU    256
MNT_CTX_RESTORE .EQU    1
ENTRY_TOS       .EQU    0x8C00                  ; MNT_PATHS + 4 * 256
ENTRY_CART      .EQU    0x8D00                  ; MNT_PATHS + 5 * 256
ENTRY_PARK0     .EQU    0x8E00                  ; MNT_PATHS + 6 * 256: ST
ENTRY_PARK1     .EQU    0x8F00                  ; Falcon
ENTRY_PARK2     .EQU    0x9000                  ; TT
_MNT_CFM_GET    CMP     MENU_TT, R8             ; the TT030 menu bit
                RBRA    _MCG_TT, Z
                MOVE    MENU_BIT, R8            ; the Falcon menu bit
                MOVE    @R8, R8
                RET
_MCG_TT         MOVE    TT_BIT, R8
                MOVE    @R8, R8
                RET
_MNT_ENTRY      CMP     0, R9                   ; R8: entry (vdrives first)
                RBRA    _ME_1, Z
                ADD     4, R8
_ME_1           AND     0xFFFD, SR
                SHL     8, R8
                ADD     MNT_PATHS, R8
                RET
_MNT_LOAD       INCRB                           ; loads a remembered entry
                MOVE    R8, R1
                RSUB    _MNT_ENTRY, 1
                CMP     0, @R8
                RBRA    _ML_RET, Z
                MOVE    N_LOAD0, R0
                ADD     R1, R0
                ADD     1, @R0
                MOVE    CRTROM_MAN_LDF, R0
                ADD     R1, R0
                MOVE    1, @R0
                MOVE    MNT_SHOWN, R0           ; it opened its window
                MOVE    1, @R0
_ML_RET         DECRB
                RET
MNT_SAVE        INCRB
                MOVE    N_SAVE, R0
                ADD     1, @R0
                DECRB
                RET
CRTROM_AUTOLOAD INCRB
                MOVE    N_AUTO, R0
                ADD     1, @R0
                MOVE    AUTO_NOTOS, R0          ; as FC_AUT_NAME: no TOS fits
                CMP     0, @R0
                RBRA    _CA_RET, Z
                MOVE    FC_NOTOS, R1
                MOVE    @R0, @R1
_CA_RET                DECRB
                RET
SCR$OSM_OFF     INCRB
                MOVE    N_OSMOFF, R0
                ADD     1, @R0
                MOVE    M2M$CSR, R0
                AND     M2M$CSR_UN_OSM, @R0
                DECRB
                RET
SAVE_DEVSEL     RET
FRAME_FULLSCR   RET
SCR$GOTOXY      RET
SCR$OSM_M_ON    INCRB
                MOVE    M2M$CSR, R0
                OR      M2M$CSR_OSM, @R0
                DECRB
                RET
SCR$PRINTSTR    INCRB                           ; counts, remembers the text
                MOVE    N_MSG, R0
                ADD     1, @R0
                MOVE    LAST_MSG, R0
                MOVE    R8, @R0
                DECRB
                RET
RESTORE_DEVSEL  RET
CRTROM_CSR_W    INCRB
                MOVE    N_UNLOAD, R0
                ADD     1, @R0
                DECRB
                RET
CRTROM_M_GI     MOVE    5, R9                   ; menu index of the TOS line
                OR      0x0004, SR
                RET
M2M$SET_SETTING INCRB                           ; counts "item 5 off"
                CMP     5, R8
                RBRA    _SS_RET, !Z
                CMP     0, R9
                RBRA    _SS_RET, !Z
                MOVE    N_SETOFF, R0
                ADD     1, @R0
_SS_RET         DECRB
                RET
M2M$FORCE_MENU  INCRB                           ; must not be called
                MOVE    FAILS, R0
                ADD     1, @R0
                DECRB
                RET

#define FC_TOS_VER_STUB
#include "../../m2m-rom/fcswitch.asm"

; menu line: 0x0001 = "TOS:", 0x0101 = "Cartridge:" (FB_LASTCALLER)
TC_TABLE        .DW     0, 0x0003, 0, 0, 0x0001, 0      ; ST: 192 KB
                .DW     0, 0x0004, 0, 0, 0x0001, 0      ; ST: 256 KB
                .DW     0, 0x0008, 0, 0, 0x0001, 1      ; ST: 512 KB no
                .DW     0, 0x0002, 0x0004, 0, 0x0101, 0 ; ST: .STC cartridge
                .DW     0, 0x0002, 0, 0, 0x0101, 0      ; ST: 128 KB cartridge
                .DW     0, 0x0001, 0, 0, 0x0101, 0      ; ST: 64 KB cartridge
                .DW     0, 0, 0x4000, 0, 0x0101, 0      ; ST: 16 KB cartridge
                .DW     1, 0x0008, 0, 0, 0x0001, 0      ; Falcon: 512 KB
                .DW     1, 0x0003, 0, 0, 0x0001, 2      ; Falcon: 192 KB no
                .DW     1, 0x0004, 0, 0, 0x0001, 2      ; Falcon: 256 KB no
                .DW     1, 0x0002, 0, 0, 0x0101, 3      ; Falcon: 128 KB cart no
                .DW     1, 0x0002, 0x0004, 0, 0x0101, 3 ; Falcon: .STC cart no
                .DW     1, 0x0001, 0, 0, 0x0101, 3      ; Falcon: 64 KB cart no
                .DW     1, 0, 0x4000, 0, 0x0101, 3      ; Falcon: 16 KB cart no
                .DW     1, 0x0002, 0x0004, 1, 0xFFFF, 0 ; Falcon: remembered .STC
                .DW     1, 0x0002, 0, 1, 0xFFFF, 0      ; Falcon: remembered 128 KB
                .DW     1, 0x0001, 0, 1, 0xFFFF, 0      ; Falcon: remembered 64 KB
                .DW     1, 0x0008, 0, 1, 0xFFFF, 0      ; Falcon: remembered TOS
                .DW     0, 0x0008, 0, 1, 0xFFFF, 1      ; ST: remembered 512 KB no
                .DW     1, 0x0004, 0x0001, 0, 0x0001, 0 ; Falcon: odd size passes
                .DW     0xFFFF

; test 12: machine (0 ST, 1 Falcon, 2 TT), size high, size low, menu line,
; TOS version byte, expected error
TT_TABLE        .DW     2, 0x0008, 0, 0x0001, 0x02, 0   ; TT: EmuTOS
                .DW     2, 0x0008, 0, 0x0001, 0x03, 0   ; TT: TOS 3.06
                .DW     2, 0x0008, 0, 0x0001, 0x04, 4   ; TT: TOS 4.04 no
                .DW     2, 0x0008, 0, 0x0001, 0xFFFF, 0 ; TT: not readable
                .DW     2, 0x0004, 0, 0x0001, 0x02, 2   ; TT: 256 KB no
                .DW     2, 0x0002, 0, 0x0101, 0x02, 3   ; TT: 128 KB cart no
                .DW     1, 0x0008, 0, 0x0001, 0x02, 0   ; Falcon: EmuTOS
                .DW     1, 0x0008, 0, 0x0001, 0x04, 0   ; Falcon: TOS 4.04
                .DW     1, 0x0008, 0, 0x0001, 0x03, 5   ; Falcon: TOS 3.06 no
                .DW     0, 0x0008, 0, 0x0001, 0x03, 1   ; ST: TOS 3.06 no
                .DW     0, 0x0008, 0, 0x0001, 0x04, 1   ; ST: TOS 4.04 no
                .DW     0xFFFF

STR_START       .ASCII_W "fcswitch test\n"
STR_OK          .ASCII_W "OK\n"
STR_FAIL        .ASCII_W "FAIL: failed checks: "
STR_FAILT       .ASCII_W "  FAIL: got "
STR_EXP         .ASCII_W " expected "
STR_AT          .ASCII_W " at "

                .ORG    0x8000
MENU_BIT        .BLOCK  1
TT_BIT          .BLOCK  1
TC_VER          .BLOCK  1
FB_LASTCALLER   .BLOCK  1
N_AUTO          .BLOCK  1
N_LOAD0         .BLOCK  1
N_LOAD1         .BLOCK  1
N_OSMOFF        .BLOCK  1
N_UNLOAD        .BLOCK  1
N_SAVE          .BLOCK  1
FC_MACH         .BLOCK  1
FC_HOLD         .BLOCK  1
FC_RELOAD       .BLOCK  1
FC_NOTOS        .BLOCK  1
TEST_CSR        .BLOCK  1
AUTO_NOTOS      .BLOCK  1
N_MSG           .BLOCK  1
LAST_MSG        .BLOCK  1
MNT_SHOWN       .BLOCK  1
CRTROM_MAN_LDF  .BLOCK  2
MNT_ON          .BLOCK  1
MNT_DIRTY       .BLOCK  1
SCRATCH_HEX     .BLOCK  5
CRTROM_MAN_DEV  .BLOCK  2
CONFIG_DEVH     .BLOCK  1
CRTROM_AUT_FILE .BLOCK  1
SCRATCH         .BLOCK  1
FAILS           .BLOCK  1
OPTM_CLOSE_REQ  .BLOCK  1
TC_FDH          .BLOCK  16
N_SETOFF        .BLOCK  1
                .ORG    0x8800
MNT_PATHS       .BLOCK  2304

                .ORG    0xFEE0
#include "../../../M2M/rom/main_vars.asm"
