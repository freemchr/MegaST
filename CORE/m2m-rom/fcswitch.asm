; ****************************************************************************
; MegaST: switching between the ST, the Falcon030 and the TT030 in the menu
;
; The machines keep their TOS in the SDRAM, the ST in its own layout (the
; memory arbiter of the Falcon has 64-bit words with other rows, banks and byte
; order than the ST). TOS goes in only through the TOS loader of the machine
; that runs (tos_loader.vhd, main.vhd), so after a switch the new machine
; would start with the RAM contents of the old one instead of a TOS (the
; Falcon hung at its reset vector).
;
; OSM_SEL_PRE puts the core into reset before the framework changes a menu
; bit of the Machine group (the callbacks only come for a new selection).
; FC_CHECK (OSM_SEL_POST) lets it go again unless the machine in the menu
; (FC_MACHID: 0 = ST/STe, 1 = Falcon030, 2 = TT030) now differs from the
; machine whose TOS is in the SDRAM (FC_MACH): then the core
; stays in reset and the menu closes at once (OPTM_CLOSE_REQ, menu.asm), so
; nothing else can be chosen while the machines are half switched (loading a
; TOS for it, switching back, a reset). FC_SWITCH (main loop, CORE_LOOP) then
; loads the TOS of the new machine and a loaded cartridge, then the new
; machine starts.
;
; The Falcon and the TT both run on falcon_m65.sv (the same SDRAM layout),
; but each needs its own TOS (TOS 4.x runs only on the Falcon, TOS 3.x only
; on the TT; EmuTOS on both), so a switch between them loads a TOS, too.
;
; Each machine has its own TOS:
; * the auto-load TOS: /atarist/tos.img for the ST, /atarist/tosfalc.img for
;   the Falcon, /atarist/tostt.img for the TT (FC_AUT_NAME, called by
;   CRTROM_AUTOLOAD, also at power on). Each file must fit the machine (512
;   KB, the version as in FC_TOS_CHECK). Without a fitting tostt.img the TT
;   gets tosfalc.img if that fits the TT (EmuTOS runs on both, TOS 4.x does
;   not). If no file fits, tos.img is loaded only so that the loader is
;   satisfied, and the machine stays in reset (FC_NOTOS) with a message
;   until a TOS is chosen with "TOS:" or another machine (FC_SWITCH,
;   FC_MAY_RUN): it never starts a TOS of the other machine.
; * a TOS loaded with the menu item "TOS:", remembered per machine: the
;   remembered images (mntmem.asm) have three entries more than the vdrives
;   and CRTs/ROMs, one per machine (CRT/ROM id CRTROM_MAN_MAX + machine), which hold the manual
;   TOS of the machines that do not run. FC_SWITCH parks the entry of the TOS
;   in the entry of the old machine and takes the one of the new machine, so
;   at power on MNT_RESTORE loads the manual TOS of the machine in the
;   settings.
; * FC_TOS_CHECK refuses a TOS that the machine cannot run: by size (ST 192
;   or 256 KB, Falcon/TT 512 KB) and, for 512 KB, by the version in the TOS
;   header (offset 2: $04xx only on the Falcon, $03xx only on the TT; EmuTOS
;   says $0206 and runs on both)
;
; This machine is based on AtariST_MiSTer
; Powered by MiSTer2MEGA65
; MEGA65 port done by Chris Freeman in 2026 and licensed under GPL v3
; ****************************************************************************

FC_CRT_TOS      .EQU    0                       ; C_CRTROMS_MAN (globals.vhd)

LOG_FC_SWITCH   .ASCII_W "Machine changed, loading its TOS\n"
LOG_FC_RELOAD   .ASCII_W "Machine: manual TOS removed, loading the auto-load TOS\n"
LOG_FC_AUTO     .ASCII_W "Machine: no manual TOS for it, auto-load TOS\n"
LOG_FC_NOTOS    .ASCII_W "Machine: no fitting TOS file, the machine stays in reset\n"
LOG_FC_NOTTOS   .ASCII_W "Machine: no fitting /atarist/tostt.img, trying tosfalc.img\n"
LOG_FC_TOSOK    .ASCII_W "Machine: a TOS was chosen, the machine starts\n"
FC_FTOS_NAME    .ASCII_W "/atarist/tosfalc.img"
FC_TTOS_NAME    .ASCII_W "/atarist/tostt.img"
STR_FC_FTOS     .ASCII_P "This is a 512 KB Falcon/TT TOS.\n"
                .ASCII_W "Choose Falcon030 or TT030 first.\n"
STR_FC_STTOS    .ASCII_P "This is an ST TOS (192/256 KB).\n"
                .ASCII_W "Falcon and TT need a 512 KB TOS.\n"
STR_FC_CART     .ASCII_P "Cartridges work only on the ST/STe.\n"
                .ASCII_W "Choose Machine: ST/STe first.\n"
STR_FC_TOS4     .ASCII_P "This is a Falcon TOS (4.x).\n"
                .ASCII_W "Choose Machine: Falcon030 first.\n"
STR_FC_TOS3     .ASCII_P "This is a TT TOS (3.x).\n"
                .ASCII_W "Choose Machine: TT030 first.\n"
STR_FC_NOTT     .ASCII_P "TT030: no TOS for the TT\n\n"
                .ASCII_P "/atarist/tostt.img is missing or is\n"
                .ASCII_P "not a TT TOS, and tosfalc.img does\n"
                .ASCII_P "not run on the TT either (TOS 4.x is\n"
                .ASCII_P "the Falcon's TOS).\n\n"
                .ASCII_P "Copy TOS 3.06 to /atarist/tostt.img,\n"
                .ASCII_P "or press Help and choose a TOS with\n"
                .ASCII_W "TOS: or another machine.\n"
STR_FC_NOFAL    .ASCII_P "Falcon030: no TOS for the Falcon\n\n"
                .ASCII_P "/atarist/tosfalc.img is missing or\n"
                .ASCII_P "does not run on the Falcon (it must\n"
                .ASCII_P "be 512 KB: EmuTOS or TOS 4.0x).\n\n"
                .ASCII_P "Copy one to /atarist/tosfalc.img, or\n"
                .ASCII_P "press Help and choose a TOS with\n"
                .ASCII_W "TOS: or another machine.\n"

; ----------------------------------------------------------------------------
; The machine in the menu: R8 = 0 for the ST/STe, 1 for the Falcon030, 2 for
; the TT030 (FC_MACHID); FC_FAMILY: R8 = 1 for the Falcon or the TT (512 KB
; TOS, no cartridge), 0 for the ST/STe
; ----------------------------------------------------------------------------

FC_MACHID       INCRB
                MOVE    MENU_FALCON, R8
                RSUB    _MNT_CFM_GET, 1
                CMP     0, R8
                RBRA    _FCMI_RET, !Z           ; Falcon: 1
                MOVE    MENU_TT, R8
                RSUB    _MNT_CFM_GET, 1
                CMP     0, R8
                RBRA    _FCMI_RET, Z            ; ST: 0
                MOVE    2, R8                   ; TT: 2
_FCMI_RET       DECRB
                RET

FC_FAMILY       RSUB    FC_MACHID, 1
                CMP     0, R8
                RBRA    _FCF_RET, Z
                MOVE    1, R8
_FCF_RET        RET

; ----------------------------------------------------------------------------
; Remember the machine of the TOS in the SDRAM
; Called by PREP_START (the TOS has just been loaded, the core is in reset)
; ----------------------------------------------------------------------------

FC_INIT         INCRB
                RSUB    FC_MACHID, 1
                MOVE    FC_MACH, R0
                MOVE    R8, @R0
                MOVE    CRTROM_MAN_LDF, R0      ; a remembered TOS (it was
                ADD     FC_CRT_TOS, R0          ; checked when it was chosen)
                CMP     0, @R0                  ; was loaded after the
                RBRA    _FCI_1, Z               ; auto-load one
                MOVE    FC_NOTOS, R0
                MOVE    0, @R0
_FCI_1
                MOVE    FC_HOLD, R0
                MOVE    0, @R0
                MOVE    FC_RELOAD, R0
                MOVE    0, @R0
                DECRB
                RET

; ----------------------------------------------------------------------------
; A menu item of the Machine group was selected (OSM_SEL_POST, the core is in
; reset since OSM_SEL_PRE): keep it in reset and close the menu if another
; machine was chosen (also Falcon <-> TT: each has its own TOS)
; ----------------------------------------------------------------------------

FC_CHECK        INCRB
                RSUB    FC_MACHID, 1
                MOVE    M2M$CSR, R0
                MOVE    FC_HOLD, R1
                MOVE    FC_MACH, R2
                CMP     R8, @R2
                RBRA    _FCC_SAME, Z
                OR      M2M$CSR_RESET, @R0      ; other machine: reset until
                MOVE    1, @R1                  ; its TOS is loaded, which
                MOVE    OPTM_CLOSE_REQ, R0      ; FC_SWITCH does as soon as
                MOVE    1, @R0                  ; the menu is closed
                RBRA    _FCC_RET, 1
_FCC_SAME       MOVE    0, @R1                  ; the machine of the TOS: it
                MOVE    FC_NOTOS, R1            ; may start (again), unless
                CMP     0, @R1                  ; it has no TOS
                RBRA    _FCC_RET, !Z
                AND     M2M$CSR_UN_RESET, @R0
_FCC_RET        DECRB
                RET

; ----------------------------------------------------------------------------
; Can the machine in the menu run this TOS? (PREP_LOAD_IMAGE, for the files
; chosen with "TOS:" and the remembered ones; a refused one is shown in the
; file browser, a remembered one is forgotten and the auto-load TOS is used)
; The ST maps 256 KB at $E00000, so no 512 KB TOS. The Falcon needs 512 KB
; (Falcon TOS 4.x, EmuTOS), not an ST TOS of 192 or 256 KB. A cartridge
; (any size, e.g. 16, 64 or 128 KB) only works on the ST (issue #27, the core
; gives the Falcon no cartridge): chosen on the "Cartridge:" line while the
; Falcon is selected it is refused, a remembered one is loaded (for the ST).
; The line is known from FB_LASTCALLER (shell.asm: CRT/ROM id in the high
; byte, mode 1 = CRT/ROM in the low byte), not from the size: 1.3-test2 only
; refused 128 KB cartridges.
; Input:  R8: file handle
;         R9: low byte of the context: MNT_CTX_RESTORE = loaded again
; Output: R8: 0 = OK, else error code; R9: 0 or the error message
; ----------------------------------------------------------------------------

FC_CART_CALLER  .EQU    0x0101                  ; CRT_ID_CART, CRT/ROM mode

FC_TOS_CHECK    INCRB
                MOVE    R8, R0
                MOVE    R9, R2                  ; R2: context
                XOR     R8, R8
                XOR     R9, R9
                CMP     MNT_CTX_RESTORE, R2     ; remembered?
                RBRA    _FCTC_MENU, !Z
                MOVE    R0, R1                  ; R1: size, high word
                ADD     FAT32$FDH_SIZE_HI, R1
                CMP     0x0002, @R1             ; 128 KB: a cartridge, load it
                RBRA    _FCTC_RET, Z
                RBRA    _FCTC_TOS, 1
_FCTC_MENU      MOVE    FB_LASTCALLER, R1       ; chosen on "Cartridge:"?
                CMP     FC_CART_CALLER, @R1
                RBRA    _FCTC_TOS, !Z
                RSUB    FC_FAMILY, 1            ; R8: 1 = Falcon/TT
                CMP     0, R8
                RBRA    _FCTC_RET, Z            ; ST: OK (R8 = 0)
                MOVE    3, R8                   ; Falcon: no
                MOVE    STR_FC_CART, R9
                RBRA    _FCTC_RET, 1
_FCTC_TOS       MOVE    R0, R1                  ; R1: size, low word
                ADD     FAT32$FDH_SIZE_LO, R1
                CMP     0, @R1                  ; a TOS size?
                RBRA    _FCTC_RET, !Z
                MOVE    R0, R1                  ; R1: size, high word
                ADD     FAT32$FDH_SIZE_HI, R1
                MOVE    @R1, R1
                RSUB    FC_FAMILY, 1            ; R8: 1 = Falcon/TT
                CMP     0x0008, R1              ; 512 KB?
                RBRA    _FCTC_ST, !Z
                CMP     0, R8
                RBRA    _FCTC_512, !Z           ; Falcon/TT: the version
                MOVE    1, R8                   ; ST: no
                MOVE    STR_FC_FTOS, R9
                RBRA    _FCTC_RET, 1
_FCTC_512       RSUB    FC_MACHID, 1            ; Falcon/TT: the version
                MOVE    R8, R9
                MOVE    R0, R8
                RSUB    FC_TOS_VFIT, 1
                RBRA    _FCTC_RET, 1
_FCTC_ST        CMP     0, R8
                RBRA    _FCTC_RET, Z            ; ST: OK (R8 = 0)
                CMP     0x0003, R1              ; 192 KB?
                RBRA    _FCTC_STERR, Z
                CMP     0x0004, R1              ; 256 KB?
                RBRA    _FCTC_OK, !Z
_FCTC_STERR     MOVE    2, R8                   ; Falcon: no
                MOVE    STR_FC_STTOS, R9
                RBRA    _FCTC_RET, 1
_FCTC_OK        XOR     R8, R8
_FCTC_RET       DECRB
                RET

; ----------------------------------------------------------------------------
; Does the 512 KB TOS in file R8 run on machine R9 (1 = Falcon, 2 = TT)? Not
; TOS 4.x on the TT, not TOS 3.x on the Falcon (the version in the header,
; FC_TOS_VER; EmuTOS $02 runs on both)
; Output: R8: 0 = yes, 4 = TOS 4.x on the TT, 5 = TOS 3.x on the Falcon;
;         R9: 0 or the message
; ----------------------------------------------------------------------------

FC_TOS_VFIT     INCRB
                MOVE    R9, R2
                RSUB    FC_TOS_VER, 1
                MOVE    R8, R3                  ; R3: version
                XOR     R8, R8
                XOR     R9, R9
                CMP     2, R2                   ; TT?
                RBRA    _FCVF_F, !Z
                CMP     0x0004, R3              ; TT: no TOS 4.x
                RBRA    _FCVF_RET, !Z
                MOVE    4, R8
                MOVE    STR_FC_TOS4, R9
                RBRA    _FCVF_RET, 1
_FCVF_F         CMP     0x0003, R3              ; Falcon: no TOS 3.x
                RBRA    _FCVF_RET, !Z
                MOVE    5, R8
                MOVE    STR_FC_TOS3, R9
_FCVF_RET       DECRB
                RET

; ----------------------------------------------------------------------------
; The major version of a TOS file: the high byte of the word at offset 2 of
; the TOS header (TOS 4.04: $0404, TOS 3.06: $0306, EmuTOS: $0206), and the
; file is at its start again (PREP_LOAD_IMAGE, the loader read from there)
; Input:  R8: file handle
; Output: R8: the version byte, 0xFFFF if it cannot be read; R9, R10 kept
; ----------------------------------------------------------------------------

#ifndef FC_TOS_VER_STUB
FC_TOS_VER      INCRB
                MOVE    R9, R6
                MOVE    R10, R7
                MOVE    R8, R0                  ; R0: file handle
                MOVE    0xFFFF, R1              ; R1: version, not known
                MOVE    2, R9                   ; offset 2
                XOR     R10, R10
                SYSCALL(f32_fseek, 1)
                CMP     0, R9
                RBRA    _FCTV_BACK, !Z
                MOVE    R0, R8
                SYSCALL(f32_fread, 1)
                CMP     0, R10
                RBRA    _FCTV_BACK, !Z
                MOVE    R9, R1
_FCTV_BACK      MOVE    R0, R8                  ; back to the start
                XOR     R9, R9
                XOR     R10, R10
                SYSCALL(f32_fseek, 1)
                MOVE    R1, R8
                MOVE    R6, R9
                MOVE    R7, R10
                DECRB
                RET
#endif

; ----------------------------------------------------------------------------
; File name of an auto-load ROM (called by CRTROM_AUTOLOAD, crts-and-roms.asm)
; For the TOS of the Falcon and the TT only a file that fits the machine
; (_FCAN_TRY); without one FC_NOTOS is set (the machine stays in reset) and
; the default name (tos.img) is loaded, only so that the loader finds a file.
; Input:  R8: number of the auto-load ROM
;         R9: its file name from globals.vhd (in the M2M$SYS_CRTSANDROMS
;             window, which is selected)
; Output: R9: the file name to load; the window is selected again
; ----------------------------------------------------------------------------

FC_AUT_NAME     SYSCALL(enter, 1)
                CMP     0, R8                   ; the TOS?
                RBRA    _FCAN_RET, !Z
                MOVE    FC_NOTOS, R0            ; R5: FC_NOTOS
                MOVE    R0, R5
                MOVE    0, @R5
                MOVE    R9, R2                  ; R2: default name
                RSUB    FC_MACHID, 1
                CMP     0, R8                   ; ST: tos.img
                RBRA    _FCAN_RET, Z
                MOVE    R8, R4                  ; R4: machine (1, 2)
                CMP     2, R8                   ; TT: tostt.img?
                RBRA    _FCAN_F, !Z
                MOVE    FC_TTOS_NAME, R10
                RSUB    _FCAN_TRY, 1
                MOVE    FC_TTOS_NAME, R9
                CMP     0, R10
                RBRA    _FCAN_RET, Z            ; it fits
                MOVE    LOG_FC_NOTTOS, R8
                SYSCALL(puts, 1)
_FCAN_F         MOVE    FC_FTOS_NAME, R10       ; tosfalc.img?
                RSUB    _FCAN_TRY, 1
                MOVE    FC_FTOS_NAME, R9
                CMP     0, R10
                RBRA    _FCAN_RET, Z            ; it fits
                MOVE    LOG_FC_NOTOS, R8        ; none: stay in reset
                SYSCALL(puts, 1)
                MOVE    R4, @R5                 ; FC_NOTOS: the machine
                MOVE    R2, R9
_FCAN_RET       MOVE    R9, @--SP               ; lift R9 over the leave hump
                SYSCALL(leave, 1)
                MOVE    @SP++, R9
                RET

; Is the file R10 there (opened as CRTROM_AUT_FILE) and a TOS for machine R4
; (1 = Falcon, 2 = TT): 512 KB and FC_TOS_VFIT? R10 = 0: yes. The window of
; the CRTs/ROMs is selected again (R0, R1, R8, R9, R11 changed)
_FCAN_TRY       RSUB    _FCAN_OPEN, 1
                CMP     0, R10
                RBRA    _FCANT_RET, !Z          ; not there
                MOVE    1, R10                  ; R10: 1 = does not fit
                MOVE    CRTROM_AUT_FILE, R1
                ADD     FAT32$FDH_SIZE_LO, R1
                CMP     0, @R1                  ; 512 KB?
                RBRA    _FCANT_RET, !Z
                MOVE    CRTROM_AUT_FILE, R1
                ADD     FAT32$FDH_SIZE_HI, R1
                CMP     0x0008, @R1
                RBRA    _FCANT_RET, !Z
                MOVE    CRTROM_AUT_FILE, R8     ; the version
                MOVE    R4, R9
                RSUB    FC_TOS_VFIT, 1
                MOVE    R8, R10
                RSUB    _FCAN_WIN, 1
_FCANT_RET      RET

; Open the file R10 (CRTROM_AUT_FILE, the caller opens it again): R10 = 0 if
; it is there; selects the window of the CRTs/ROMs again (R0 changed)
_FCAN_OPEN      MOVE    CONFIG_DEVH, R8
                MOVE    CRTROM_AUT_FILE, R9
                XOR     R11, R11
                SYSCALL(f32_fopen, 1)
_FCAN_WIN       MOVE    M2M$RAMROM_DEV, R0      ; the FAT32 routines changed
                MOVE    M2M$SYS_INFO, @R0       ; the device: select the
                MOVE    M2M$RAMROM_4KWIN, R0    ; window again
                MOVE    M2M$SYS_CRTSANDROMS, @R0
                RET

; ----------------------------------------------------------------------------
; May the core leave reset (START_CONNECT in shell.asm, at power on)? Not if
; the machine has no TOS (FC_NOTOS); then the message is shown (FC_SWITCH).
; Output: C = 1: yes; all registers kept
; ----------------------------------------------------------------------------

FC_MAY_RUN      INCRB
                MOVE    FC_NOTOS, R0
                CMP     0, @R0
                RBRA    _FCMR_NO, !Z
                OR      0x0004, SR              ; C = 1
                RBRA    _FCMR_RET, 1
_FCMR_NO        AND     0xFFFB, SR              ; C = 0
_FCMR_RET       DECRB
                RET

; ----------------------------------------------------------------------------
; The machine has no TOS (FC_NOTOS, main loop): start it as soon as a TOS was
; chosen with "TOS:" (it was checked, FC_TOS_CHECK); else show the message
; whenever no other window is on the screen (the menu closed)
; ----------------------------------------------------------------------------

FC_NOTOS_POLL   SYSCALL(enter, 1)
                MOVE    FC_NOTOS, R0
                MOVE    @R0, R1                 ; R1: machine without TOS
                CMP     0, R1
                RBRA    _FCNP_RET, Z
                MOVE    CRTROM_MAN_LDF, R2      ; a TOS chosen?
                ADD     FC_CRT_TOS, R2
                CMP     0, @R2
                RBRA    _FCNP_MSG, Z
                MOVE    0, @R0                  ; yes: start
                MOVE    LOG_FC_TOSOK, R8
                SYSCALL(puts, 1)
                MOVE    M2M$CSR, R0
                AND     M2M$CSR_UN_RESET, @R0
                RBRA    _FCNP_RET, 1
_FCNP_MSG       MOVE    M2M$CSR, R0             ; anything on the screen?
                MOVE    @R0, R2
                AND     M2M$CSR_OSM, R2
                RBRA    _FCNP_RET, !Z
                RSUB    FRAME_FULLSCR, 1
                RSUB    SCR$OSM_M_ON, 1
                MOVE    1, R8
                MOVE    1, R9
                RSUB    SCR$GOTOXY, 1
                MOVE    STR_FC_NOFAL, R8
                CMP     2, R1
                RBRA    _FCNP_PR, !Z
                MOVE    STR_FC_NOTT, R8
_FCNP_PR        RSUB    SCR$PRINTSTR, 1
_FCNP_RET       SYSCALL(leave, 1)
                RET

; ----------------------------------------------------------------------------
; Main loop (CORE_LOOP), i.e. the menu is closed: load the TOS for the new
; machine, then let it start (or, with FC_RELOAD, the auto-load TOS of the
; same machine after its manual TOS was removed)
; ----------------------------------------------------------------------------

FC_SWITCH       SYSCALL(enter, 1)
                RSUB    FC_NOTOS_POLL, 1
                MOVE    FC_HOLD, R0
                CMP     0, @R0
                RBRA    _FCS_RET, Z
                MOVE    FC_NOTOS, R1            ; decided again below
                MOVE    0, @R1                  ; (FC_AUT_NAME)
                MOVE    0, @R0
                RSUB    FC_MACHID, 1
                MOVE    FC_MACH, R0
                MOVE    @R0, R5                 ; R5: old machine
                MOVE    R8, R6                  ; R6: new machine
                MOVE    R8, @R0
                MOVE    MNT_SHOWN, R0           ; _MNT_LOAD opens its window
                MOVE    0, @R0

                ; the manual TOS was removed (MNT_CRT_EJECT): same machine,
                ; nothing to swap
                MOVE    FC_RELOAD, R0
                MOVE    @R0, R1
                MOVE    0, @R0
                CMP     0, R1
                RBRA    _FCS_LOG, Z
                MOVE    LOG_FC_RELOAD, R8
                SYSCALL(puts, 1)
                RBRA    _FCS_UNLD, 1
_FCS_LOG        MOVE    LOG_FC_SWITCH, R8
                SYSCALL(puts, 1)

                ; park the remembered manual TOS of the old machine in its
                ; entry (empty while it ran), take the one of the new machine
                ; (its entry is empty then)
                MOVE    MNT_ON, R0
                CMP     0, @R0
                RBRA    _FCS_UNLD, Z
                MOVE    R5, R8
                RSUB    _FCS_XCHG, 1
                MOVE    R6, R8
                RSUB    _FCS_XCHG, 1
                MOVE    MNT_DIRTY, R0
                MOVE    1, @R0

                ; the manual TOS of the old machine is no longer loaded
_FCS_UNLD       MOVE    CRTROM_MAN_LDF, R0
                ADD     FC_CRT_TOS, R0
                CMP     0, @R0
                RBRA    _FCS_MAN, Z
                RSUB    FC_TOS_UNLOAD, 1

                ; the manual TOS of the new machine, if one is remembered
_FCS_MAN        MOVE    FC_CRT_TOS, R8
                MOVE    1, R9
                RSUB    _MNT_ENTRY, 1
                CMP     0, @R8
                RBRA    _FCS_AUTO, Z
                MOVE    FC_CRT_TOS, R8
                MOVE    1, R9
                RSUB    _MNT_LOAD, 1
                MOVE    CRTROM_MAN_LDF, R0      ; loaded?
                ADD     FC_CRT_TOS, R0
                CMP     0, @R0
                RBRA    _FCS_CART, !Z

                ; else the auto-load TOS of the new machine
_FCS_AUTO       MOVE    LOG_FC_AUTO, R8
                SYSCALL(puts, 1)
                RSUB    CRTROM_AUTOLOAD, 1

                ; the cartridge, if one is loaded
_FCS_CART       MOVE    CRTROM_MAN_LDF, R0
                ADD     CRT_ID_CART, R0
                CMP     0, @R0
                RBRA    _FCS_DONE, Z
                MOVE    CRT_ID_CART, R8
                MOVE    1, R9
                RSUB    _MNT_LOAD, 1

_FCS_DONE       MOVE    MNT_SHOWN, R0           ; hide the window, if shown
                CMP     0, @R0
                RBRA    _FCS_SAVE, Z
                MOVE    0, @R0
                RSUB    SCR$OSM_OFF, 1
_FCS_SAVE       RSUB    MNT_SAVE, 1             ; the swapped entries
_FCS_START      MOVE    FC_NOTOS, R0            ; no TOS for it: stays in
                CMP     0, @R0                  ; reset, the message comes
                RBRA    _FCS_RET, !Z            ; (FC_NOTOS_POLL)
                MOVE    M2M$CSR, R0
                AND     M2M$CSR_UN_RESET, @R0

_FCS_RET        SYSCALL(leave, 1)
                RET

; Swap the entry of the TOS with the parked TOS of machine R8 (0..2)
_FCS_XCHG       INCRB
                ADD     CRTROM_MAN_MAX, R8      ; CRT/ROM id of the parked TOS
                MOVE    1, R9
                RSUB    _MNT_ENTRY, 1
                MOVE    R8, R2                  ; R2: parked TOS
                MOVE    FC_CRT_TOS, R8
                MOVE    1, R9
                RSUB    _MNT_ENTRY, 1
                MOVE    R8, R1                  ; R1: entry of the TOS
                MOVE    MNT_ENTRY_SZ, R3
_FCSX_1         MOVE    @R1, R4
                MOVE    @R2, @R1++
                MOVE    R4, @R2++
                SUB     1, R3
                RBRA    _FCSX_1, !Z
                DECRB
                RET

; ----------------------------------------------------------------------------
; The manual TOS is no longer loaded (it was for the other machine): status
; of its device idle (the TOS loader ignores that), not marked in the menu,
; the menu shows its default text again
; ----------------------------------------------------------------------------

FC_TOS_UNLOAD   SYSCALL(enter, 1)
                MOVE    CRTROM_MAN_LDF, R0
                ADD     FC_CRT_TOS, R0
                MOVE    0, @R0
                MOVE    SCRATCH_HEX, R8
                RSUB    SAVE_DEVSEL, 1
                MOVE    CRTROM_MAN_DEV, R8
                ADD     FC_CRT_TOS, R8
                MOVE    @R8, R8                 ; R8: device id
                MOVE    CRTROM_CSR_STATUS, R9
                MOVE    CRTROM_CSR_ST_IDLE, R10
                RSUB    CRTROM_CSR_W, 1
                MOVE    SCRATCH_HEX, R8
                RSUB    RESTORE_DEVSEL, 1
                MOVE    FC_CRT_TOS, R8          ; menu index of the item
                RSUB    CRTROM_M_GI, 1
                RBRA    _FCTU_RET, !C
                MOVE    R9, R8                  ; R8: menu index
                XOR     R9, R9                  ; unmark it: the menu takes
                RSUB    M2M$SET_SETTING, 1      ; its marks from these bits
                                                ; when it opens (not
                                                ; M2M$FORCE_MENU: the menu is
                                                ; closed, OPTM_SET goes fatal)
_FCTU_RET       SYSCALL(leave, 1)
                RET
