; ****************************************************************************
; Atari ST/STe for MEGA65 (MegaST) QNICE ROM
;
; Main program that is used to build m2m-rom.rom by make-rom.sh.
; The ROM is loaded by the M2M framework (see QNICE_FIRMWARE in globals.vhd).
;
; The execution starts at the label START_FIRMWARE.
;
; MiSTer2MEGA65 done by sy2002 and MJoergen in 2022 and licensed under GPL v3
; This machine is based on AtariST_MiSTer
; MEGA65 port done by Chris Freeman in 2026 and licensed under GPL v3
; ****************************************************************************

; If the define RELEASE is defined, then the ROM will be a self-contained and
; self-starting ROM that includes the Monitor (QNICE "operating system") and
; jumps to START_FIRMWARE. In this case it is assumed, that the firmware is
; located in ROM and the variables are located in RAM.
;
; If RELEASE is not defined, then it is assumed that we are in the develop and
; debug mode so that the firmware runs in RAM and can be changed/loaded using
; the standard QNICE Monitor mechanisms such as "M/L" or QTransfer.

#define RELEASE

; ----------------------------------------------------------------------------
; Firmware: M2M system
; ----------------------------------------------------------------------------

; main.asm is the mandatory, so always include it
; It jumps to START_FIRMWARE (see below) after the QNICE "operating system"
; called "Monitor" has been included and initialized
#include "../../M2M/rom/main.asm"

; Only include the Shell, if you want to use the pre-build core automation
; and user experience. If you build your own, then remove this include and
; also remove the include "shell_vars.asm" in the variables section below.
#include "../../M2M/rom/shell.asm"

; ----------------------------------------------------------------------------
; Firmware: Main Code
; ----------------------------------------------------------------------------

                ; Run the Shell: This is where you could put your own system
                ; instead of the shell
START_FIRMWARE  RBRA    START_SHELL, 1

; ----------------------------------------------------------------------------
; Core specific callback functions: Submenus
; ----------------------------------------------------------------------------

; SUBMENU_SUMMARY callback function:
;
; Called when displaying the main menu for every %s that is found in the
; "headline" / starting point of any submenu in config.vhd: You are able to
; change the standard semantics when it comes to summarizing the status of the
; very submenu that is meant by the "headline" / starting point.
;
; Input:
;   R8: pointer to the string that includes the "%s"
;   R9: pointer to the menu item within the M2M$CFG_OPTM_GROUPS structure
;  R10: end-of-menu-marker: if R9 == R10: we reached end of the menu structure
; Output:
;   R8: 0, if no custom SUBMENU_SUMMARY, else:
;       string pointer to completely new headline (do not modify/re-use R8)
;   R9, R10: unchanged

SUBMENU_SUMMARY XOR     R8, R8                  ; R8 = 0 = no custom string
                RET

; ----------------------------------------------------------------------------
; Core specific callback functions: File browsing and disk image mounting
; ----------------------------------------------------------------------------

; FILTER_FILES callback function:
;
; Called by the file- and directory browser. Used to make sure that the 
; browser is only showing valid files and directories.
;
; Input:
;   R8: Name of the file in capital letters
;   R9: 0=file, 1=directory
;  R10: @TODO: Future release: Context (see CTX_* in sysdef.asm)
; Output:
;   R8: 0=do not filter file, i.e. show file
; Atari ST: only show directories and *.ST (floppy), *.HD, *.IMG, *.VHD (hard
; disk, e.g. from MiSTer), *.STC, *.IMG (cartridge) and *.IMG, *.ROM (TOS) files
FILTER_FILES    INCRB
                MOVE    R8, R0                  ; R0: file name
                MOVE    R9, R2                  ; R2: remember R9
                XOR     R8, R8                  ; R8 = 0 = do not filter file
                CMP     1, R9                   ; directory?
                RBRA    _FFILES_RET, Z          ; yes: always show

                MOVE    R0, R8                  ; R9 = length of file name
                SYSCALL(strlen, 1)
                MOVE    R0, R1
                ADD     R9, R1                  ; R1 points to zero terminator
                XOR     R8, R8                  ; R8 = 0 = show

                MOVE    R1, R3                  ; ".ST" or ".HD"
                SUB     3, R3
                CMP     0x002E, @R3             ; '.'
                RBRA    _FFILES_4, !Z
                ADD     1, R3
                CMP     0x0053, @R3             ; 'S'
                RBRA    _FFILES_HD, !Z
                ADD     1, R3
                CMP     0x0054, @R3             ; 'T'
                RBRA    _FFILES_RET, Z          ; .ST: show
                RBRA    _FFILES_4, 1
_FFILES_HD      CMP     0x0048, @R3             ; 'H'
                RBRA    _FFILES_4, !Z
                ADD     1, R3
                CMP     0x0044, @R3             ; 'D'
                RBRA    _FFILES_RET, Z          ; .HD: show

_FFILES_4       MOVE    R1, R3                  ; ".IMG", ".STC", ".ROM", ".VHD"
                SUB     4, R3
                CMP     0x002E, @R3             ; '.'
                RBRA    _FFILES_FILT, !Z
                ADD     1, R3
                CMP     0x0049, @R3             ; 'I'
                RBRA    _FFILES_STC, !Z
                ADD     1, R3
                CMP     0x004D, @R3             ; 'M'
                RBRA    _FFILES_FILT, !Z
                ADD     1, R3
                CMP     0x0047, @R3             ; 'G'
                RBRA    _FFILES_RET, Z          ; .IMG: show
                RBRA    _FFILES_FILT, 1
_FFILES_STC     CMP     0x0052, @R3             ; 'R'
                RBRA    _FFILES_STC1, !Z
                ADD     1, R3
                CMP     0x004F, @R3             ; 'O'
                RBRA    _FFILES_FILT, !Z
                ADD     1, R3
                CMP     0x004D, @R3             ; 'M'
                RBRA    _FFILES_RET, Z          ; .ROM: show
                RBRA    _FFILES_FILT, 1
_FFILES_STC1    CMP     0x0053, @R3             ; 'S'
                RBRA    _FFILES_VHD, !Z
                ADD     1, R3
                CMP     0x0054, @R3             ; 'T'
                RBRA    _FFILES_FILT, !Z
                ADD     1, R3
                CMP     0x0043, @R3             ; 'C'
                RBRA    _FFILES_RET, Z          ; .STC: show
                RBRA    _FFILES_FILT, 1
_FFILES_VHD     CMP     0x0056, @R3             ; 'V'
                RBRA    _FFILES_FILT, !Z
                ADD     1, R3
                CMP     0x0048, @R3             ; 'H'
                RBRA    _FFILES_FILT, !Z
                ADD     1, R3
                CMP     0x0044, @R3             ; 'D'
                RBRA    _FFILES_RET, Z          ; .VHD: show

_FFILES_FILT    MOVE    1, R8                   ; R8 = 1 = filter file

_FFILES_RET     MOVE    R2, R9                  ; restore R9
                DECRB
                RET

; PREP_LOAD_IMAGE callback function:
;
; Some images need to be parsed, for example to extract configuration data or
; to move the file read pointer to the start position of the actual data.
; Sanity checks ("is this a valid file") can also be implemented here.
; Last but not least: The mount system supports the concept of a 2-bit
; "image type". In case this is used at the core of your choice, make sure
; you return the correct image type.
;
; Input:
;   R8: File handle: You are allowed to modify the read pointer of the handle
;   R9: @TODO: Future release: Context (see CTX_* in sysdef.asm)
; Output:
;   R8: 0=OK, error code otherwise
;   R9: image type if R8=0, otherwise 0 or optional ptr to  error msg string
; Atari ST: cartridge images in the .STC format have a 4 byte header in front
; of the 128 kB ROM image: skip it (file size = 131076 = 0x00020004)
; MegaST: a TOS that the machine cannot run and a cartridge on the Falcon are
; refused (FC_TOS_CHECK)
PREP_LOAD_IMAGE INCRB
                MOVE    R8, R0                  ; R0: file handle
                XOR     R4, R4                  ; R4: error code
                XOR     R5, R5                  ; R5: error message

                MOVE    R9, R1                  ; loading a ROM/cartridge?
                AND     CTX_MASK_CTX, R1
                CMP     CTX_LOAD_ROM, R1
                RBRA    _PLI_RET, !Z            ; no

                MOVE    R0, R8                  ; MegaST: a TOS for the
                MOVE    R9, R1                  ; other machine, a cartridge
                AND     CTX_MASK_PARAM, R1      ; on the Falcon?
                MOVE    R1, R9                  ; (fcswitch.asm)
                RSUB    FC_TOS_CHECK, 1
                MOVE    R8, R4
                MOVE    R9, R5
                CMP     0, R4
                RBRA    _PLI_RET, !Z

                MOVE    R0, R1                  ; file size = 0x00020004?
                ADD     FAT32$FDH_SIZE_HI, R1
                CMP     0x0002, @R1
                RBRA    _PLI_RET, !Z
                MOVE    R0, R1
                ADD     FAT32$FDH_SIZE_LO, R1
                CMP     0x0004, @R1
                RBRA    _PLI_RET, !Z

                MOVE    R10, R2                 ; save R10
                MOVE    R0, R8                  ; seek to position 4
                MOVE    4, R9
                XOR     R10, R10
                SYSCALL(f32_fseek, 1)
                MOVE    R9, R4                  ; R4: error code of the seek
                MOVE    R2, R10

_PLI_RET        MOVE    R4, R8                  ; R8: 0 = no errors
                MOVE    R5, R9                  ; R9: image type 0 or the
                DECRB                           ; error message
                RET

; ----------------------------------------------------------------------------
; Core specific callback functions: Custom tasks
; ----------------------------------------------------------------------------

; PREP_START callback function:
;
; Called right before the core is being started. At this point, the core
; is ready to run, settings are loaded (if the core uses settings) and the
; core is still held in reset (if RESET_KEEP is on). So at this point in time,
; you can execute tasks that change the run-state of the core.
;
; Input: None
; Output:
;   R8: 0=OK, else pointer to string with error message
;   R9: 0=OK, else error code
PREP_START      INCRB
                RSUB    NV_RESTORE, 1           ; MegaST: Falcon NVRAM (nvram.asm)
                RSUB    FC_INIT, 1              ; MegaST: machine of the TOS
                XOR     R8, R8
                XOR     R9, R9
                DECRB
                RET

; OSM_SEL_POST callback function:
;
; Called each time the user selects something in the on-screen-menu (OSM),
; and while the OSM is still visible. This means, that this callback function
; is called on each press of one of the valid selection keys with the
; exception that pressing a selection key while hovering over a submenu entry
; or exit point does not call this function. All the functionality and
; semantics associated with a certain menu item is already handled by the
; framework when OSM_SELECTED is called, so you are not able to change the
; basic semantics but you are able to add core specific additional
; "intelligent" semantics and behaviors.
;
; Input:
;   R8: selected menu group (as defined in config.vhd)
;   R9: selected item within menu group
;       in case of single selected items: 0=not selected, 1=selected
;   R10: OPTM_KEY_SELECT (by default means "Return") or
;        OPTM_KEY_SELALT (by default means "Space")
; Output:
;   R8: 0=OK, else pointer to string with error message
;   R9: 0=OK, else error code
;
; MegaST: "Reset Atari ST" is an action, not a setting: pulse the reset of the core
; and remove the selection marker again (like the help menu item).
OSM_SEL_POST    INCRB
                CMP     OPTM_G_MACHINE, R8      ; MegaST: ST <-> Falcon
                RBRA    _OSP_RESET, !Z          ; (fcswitch.asm)
                RSUB    FC_CHECK, 1
                RBRA    _OSP_RET, 1

_OSP_RESET      CMP     OPTM_G_RESET, R8        ; "Reset Atari ST" (globals.asm)
                RBRA    _OSP_RET, !Z
                CMP     1, R9                   ; selected (not unselected)?
                RBRA    _OSP_RET, !Z

                ; Reset the core: atarist_m65.sv stretches the reset itself,
                ; the pulse only has to cross into the clock domain of the core
                MOVE    M2M$CSR, R0
                OR      M2M$CSR_RESET, @R0
                MOVE    0x0100, R1
_OSP_WAIT       SUB     1, R1
                RBRA    _OSP_WAIT, !Z
                MOVE    FC_HOLD, R1             ; not while the TOS of the
                CMP     0, @R1                  ; other machine is due
                RBRA    _OSP_UNSEL, !Z          ; (fcswitch.asm)
                MOVE    FC_NOTOS, R1            ; nor without a TOS
                CMP     0, @R1
                RBRA    _OSP_UNSEL, !Z
                AND     M2M$CSR_UN_RESET, @R0

                ; Find the menu index of the item and unselect it
_OSP_UNSEL      MOVE    OPTM_DATA, R0
                MOVE    @R0, R0
                ADD     OPTM_IR_GROUPS, R0
                MOVE    @R0, R0                 ; R0: menu groups
                MOVE    OPTM_ICOUNT, R2
                MOVE    @R2, R2                 ; R2: amount of menu items
                XOR     R1, R1                  ; R1: menu index
_OSP_FIND       MOVE    @R0++, R3
                AND     0x00FF, R3
                CMP     OPTM_G_RESET, R3
                RBRA    _OSP_FOUND, Z
                ADD     1, R1
                CMP     R1, R2
                RBRA    _OSP_FIND, !Z
                RBRA    _OSP_RET, 1             ; not found: leave it selected

_OSP_FOUND      MOVE    R1, R8
                XOR     R9, R9
                RSUB    M2M$FORCE_MENU, 1

_OSP_RET        XOR     R8, R8
                XOR     R9, R9
                DECRB
                RET

; OSM_SEL_PRE callback function:
;
; Identical to the OSM_SEL_POST callback function (see above) but it is being
; called before the functionality and semantics associated with a certain
; menu item has been handled by the framework.
OSM_SEL_PRE     INCRB
                CMP     OPTM_G_MACHINE, R8      ; MegaST: Machine group: the
                RBRA    _OSPR_RET, !Z           ; core waits in reset for
                MOVE    M2M$CSR, R0             ; FC_CHECK (fcswitch.asm)
                OR      M2M$CSR_RESET, @R0
_OSPR_RET       XOR     R8, R8
                XOR     R9, R9
                DECRB
                RET

; ----------------------------------------------------------------------------
; MegaST: remove the cartridge
; ----------------------------------------------------------------------------

; Called by HANDLE_MOUNTING (shell.asm) for a manually loadable CRT/ROM before
; the file browser opens: Space on the "Cartridge:" line with a cartridge
; loaded removes it. The ST restarts without it: tos_loader.vhd keeps the core
; in reset while the status of the device is "loading", like when a cartridge
; is loaded. It is also no longer remembered (mntmem.asm).
; Space on the "TOS:" line with a manually loaded TOS forgets it, keeps the
; core in reset and closes the menu; then FC_SWITCH (fcswitch.asm) loads the
; auto-load TOS of the machine, like after a switch to a machine without a
; manual TOS, and the machine starts.
;
; Input:  R8: CRT/ROM id
;         R9: OPTM_KEY_SELECT or OPTM_KEY_SELALT
; Output: Carry=1: removed, Carry=0: nothing done (load a CRT/ROM instead)
;         R8..R10 are changed
CRT_ID_CART     .EQU    1                       ; C_CRTROMS_MAN (globals.vhd)

MNT_CRT_EJECT   INCRB
                CMP     OPTM_KEY_SELALT, R9     ; Space?
                RBRA    _MCE_NO, !Z
                CMP     FC_CRT_TOS, R8          ; the TOS?
                RBRA    _MCE_TOS, Z
                CMP     CRT_ID_CART, R8         ; the cartridge?
                RBRA    _MCE_NO, !Z
                MOVE    CRTROM_MAN_LDF, R0
                ADD     R8, R0
                CMP     0, @R0                  ; loaded?
                RBRA    _MCE_NO, Z
                MOVE    0, @R0                  ; not anymore
                MOVE    R8, R1                  ; R1: CRT/ROM id

                MOVE    SCRATCH_HEX, R8
                RSUB    SAVE_DEVSEL, 1
                MOVE    CRTROM_MAN_DEV, R8
                ADD     R1, R8
                MOVE    @R8, R8                 ; R8: device id
                MOVE    CRTROM_CSR_STATUS, R9
                MOVE    CRTROM_CSR_ST_LDNG, R10 ; ST in reset
                RSUB    CRTROM_CSR_W, 1
                MOVE    0x0100, R2
_MCE_WAIT       SUB     1, R2
                RBRA    _MCE_WAIT, !Z
                MOVE    CRTROM_CSR_ST_IDLE, R10 ; no cartridge: the ST restarts
                RSUB    CRTROM_CSR_W, 1
                MOVE    SCRATCH_HEX, R8
                RSUB    RESTORE_DEVSEL, 1

                MOVE    R1, R8                  ; forget it
                MOVE    1, R9                   ; (mode 1: CRT/ROM)
                RSUB    MNT_FORGET, 1
                OR      0x0004, SR              ; Carry=1
                RBRA    _MCE_RET, 1

_MCE_TOS        MOVE    CRTROM_MAN_LDF, R0
                ADD     R8, R0
                CMP     0, @R0                  ; loaded manually?
                RBRA    _MCE_NO, Z
                MOVE    1, R9                   ; forget it (mode 1: CRT/ROM)
                RSUB    MNT_FORGET, 1
                MOVE    M2M$CSR, R0             ; reset until the auto-load
                OR      M2M$CSR_RESET, @R0      ; TOS is there (FC_SWITCH,
                MOVE    FC_HOLD, R0             ; as soon as the menu is
                MOVE    1, @R0                  ; closed)
                MOVE    FC_RELOAD, R0
                MOVE    1, @R0
                MOVE    OPTM_CLOSE_REQ, R0
                MOVE    1, @R0
                OR      0x0004, SR              ; Carry=1
                RBRA    _MCE_RET, 1

_MCE_NO         AND     0xFFFB, SR              ; Carry=0
_MCE_RET        DECRB
                RET

; ----------------------------------------------------------------------------
; Core specific callback functions: Custom messages
; ----------------------------------------------------------------------------

; CUSTOM_MSG callback function:
;
; Called in various situations where the Shell needs to output a message
; to the end user. The situations and contexts are described in sysdef.asm
;
; Input:
;   R8: Situation (CMSG_* constants in sysdef.asm)
;   R9: Context   (CTX_* constants in sysdef.asm)
; Output:
;   R8: 0=no custom message available, otherwise pointer to string

; CORE_LOOP callback function (MegaST, called by the main loop of the shell):
; MegaST saves the Falcon NVRAM when it changed (nvram.asm) and loads the TOS
; again after a switch between the ST and the Falcon (fcswitch.asm)
CORE_LOOP       RSUB    NV_POLL, 1
                RSUB    FC_SWITCH, 1            ; ST <-> Falcon (fcswitch.asm)
                RET

#include "nvram.asm"
#include "fcswitch.asm"

CUSTOM_MSG      XOR     R8, R8
                RET              

; ----------------------------------------------------------------------------
; Core specific constants and strings
; ----------------------------------------------------------------------------

; Add your core specific constants and strings here

; This needs to be the last thing before the "Variables" sections starts
END_OF_ROM      .DW 0

; ----------------------------------------------------------------------------
; Variables: Need to be located in RAM
; ----------------------------------------------------------------------------

#ifdef RELEASE
                .ORG    0x8000                  ; RAM starts at 0x8000
#endif

;
; add your own variables here
;
; MegaST: the Falcon NVRAM on the SD card (nvram.asm)
NV_FDH          .BLOCK  FAT32$FDH_STRUCT_SIZE   ; file handle
NV_ON           .BLOCK  1                       ; the file is there
NV_LAST         .BLOCK  1                       ; counter of the last save
NV_COUNT        .BLOCK  1                       ; main loop runs to the check
; MegaST: switching between the ST and the Falcon (fcswitch.asm)
FC_MACH         .BLOCK  1                       ; 1: the TOS in the SDRAM is for the Falcon
FC_HOLD         .BLOCK  1                       ; 1: the core waits for the TOS of the other machine
FC_RELOAD       .BLOCK  1                       ; 1: same machine, auto-load TOS instead of the manual one
FC_NOTOS        .BLOCK  1                       ; 1 Falcon, 2 TT: no TOS file fits it, it stays in reset

; M2M Shell variables (only include, if you included "shell.asm" above)
#include "../../M2M/rom/shell_vars.asm"

; ----------------------------------------------------------------------------
; Heap and Stack: Need to be located in RAM after the variables
; ----------------------------------------------------------------------------

; The On-Screen-Menu uses the heap for several data structures. This heap
; is located before the main system heap in memory.
; You need to deduct MENU_HEAP_SIZE from the actual heap size below.
; Example: If your HEAP_SIZE would be 29696, then you write 29696-1024=28672
; instead, but when doing the sanity check calculations, you use 29696
; Atari ST: the menu with four virtual drives, a cartridge and several submenus
; needs more than the default of 1024 words (0.4.8 needed about 2091 words:
; 2048 led to "Heap corruption: Hint: OPTM_HEAP_SIZE" when opening the menu).
; 1.7: the TT030 and keypad lines made the menu 2148 words, leaving 412 of 2560
; for the name strings, which need 30 * (4 drives + 7 submenus + 2 ROMs + 1) =
; 420 (Help stopped with error code 0008, issue #39). Now 2816 (CORE/sim/rosmfix
; checks the margin against config.vhd).
MENU_HEAP_SIZE  .EQU 2816

#ifndef RELEASE

; heap for storing the sorted structure of the current directory entries
; this needs to be the last variable before the monitor variables as it is
; only defined as "BLOCK 1" to avoid a large amount of null-values in
; the ROM file
; MegaST: 2304 words less for remembering the mounted images (mntmem.asm)
HEAP_SIZE       .EQU 2048                       ; 7168 - 2816 - 2304 = 2048
HEAP            .BLOCK 1

; in RELEASE mode: 28k of heap which leads to a better user experience when
; it comes to folders with a lot of files
#else

; MegaST: 2560 words less for the checkpoint tables of the fast seek of the
; hard disks (VD_UB_CP in shell_vars.asm, 2052 words) and 2304 words less for
; remembering the mounted images (MNT_PATHS etc. in shell_vars.asm, ~2150 words
; up to 1.6; the TT030 (three parked TOS) made it ~2660 words: HEAP at 0x9494,
; HEAP + HEAP_SIZE = 0xEC94, still ~4.6k words below 0xFEE0 for the stacks)
HEAP_SIZE       .EQU 22016                      ; 29696 - 2816 - 2560 - 2304
HEAP            .BLOCK 1

; The monitor variables use 22 words, round to 32 for being safe and subtract
; it from FF00 because this is at the moment the highest address that we
; can use as RAM: 0xFEE0
; The stack starts at 0xFEE0 (search var VAR$STACK_START in osm_rom.lis to
; calculate the address). To see, if there is enough room for the stack
; given the HEAP_SIZE do this calculation: Add 29696 words to HEAP which
; is currently 0xXXXX and subtract the result from 0xFEE0. This yields
; currently a stack size of more than 1.5k words, which is sufficient
; for this program.

                .ORG    0xFEE0                  ; TODO: automate calculation
#endif

; STACK_SIZE: Size of the global stack and should be a minimum of 768 words
; after you subtract B_STACK_SIZE.
; B_STACK_SIZE: Size of local stack of the the file- and directory browser. It
; should also have a minimum size of 768 words. If you are not using the
; Shell, then B_STACK_SIZE is not used.
STACK_SIZE      .EQU    1536
B_STACK_SIZE    .EQU    768

#include "../../M2M/rom/main_vars.asm"
