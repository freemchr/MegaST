#!/usr/bin/env bash
# Test of the switch between the ST and the Falcon (CORE/m2m-rom/fcswitch.asm) in the QNICE emulator:
# which TOS is loaded again after a switch (stubs for the menu bit and the loaders); then FC_TOS_VER with
# the FAT32 library on an SD card image (tosver_test.asm, ../mntmem/make_sd.py tosver), and FC_AUT_NAME:
# which file the auto-load TOS is, per machine, on SD card images with different TOS files (autoname_test.asm).
# Needs gcc and the QNICE assembler (M2M/QNICE/tools/make-toolchain.sh). Usage: ./run.sh
set -e
cd "$(dirname "$0")"
Q=../../../M2M/QNICE
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
gcc -fcommon -O2 -DUSE_UART -UUSE_SD -UUSE_TIMER -UUSE_VGA -UUSE_IDE -UDEBUG \
    $Q/emulator/qnice.c $Q/emulator/uart.c -lpthread -o "$W/qnice" 2>/dev/null
gcc -xc -E fcswitch_test.asm | sed '/^#.*/d' > "$W/t.asm"
$Q/assembler/qasm "$W/t.asm" "$W/t.out" > "$W/t.log" || { cat "$W/t.log"; exit 1; }
out=$("$W/qnice" "$W/t.out" < /dev/null 2>&1 | tr -d '\r')
[ -n "$VERBOSE" ] && echo "$out"
echo "$out" | grep -E "^(OK|FAIL)|FAIL:" || echo "FAIL: no result"
echo "$out" | grep -q "^OK"

# FC_TOS_VER (stubbed above) on its own with the FAT32 library on an SD card image (tosver_test.asm)
gcc -fcommon -O2 -DUSE_SD -DUSE_UART -DUSE_TIMER -UUSE_VGA -UUSE_IDE -UDEBUG \
    $Q/emulator/qnice.c $Q/emulator/uart.c $Q/emulator/sd.c $Q/emulator/timer.c -lpthread -o "$W/qnice_sd" 2>/dev/null
sed -n '/^FC_TOS_VER /,/^#endif/p' ../../m2m-rom/fcswitch.asm | sed '$d' > "$W/fc_tos_ver.asm"
grep -q '^FC_TOS_VER ' "$W/fc_tos_ver.asm" || { echo "FAIL: FC_TOS_VER not found"; exit 1; }
gcc -xc -E -I"$W" tosver_test.asm | sed '/^#.*/d' > "$W/v.asm"
$Q/assembler/qasm "$W/v.asm" "$W/v.out" > "$W/v.log" || { cat "$W/v.log"; exit 1; }
python3 ../mntmem/make_sd.py "$W/sd.img" tosver
out=$("$W/qnice_sd" -a "$W/sd.img" "$W/v.out" < /dev/null 2>&1 | tr -d '\r')
[ -n "$VERBOSE" ] && echo "$out"
echo "$out" | grep -E "^(OK|FAIL)|FAIL:" | sed 's/^/tosver: /' || echo "FAIL: tosver: no result"
echo "$out" | grep -q "^OK"

# FC_AUT_NAME with the FAT32 library: the auto-load TOS per machine (0 ST, 1 Falcon, 2 TT) on SD card
# images with different files; DEF_NAME = none fits (tos.img loaded, the machine stays in reset)
F=../../m2m-rom/fcswitch.asm
{ sed -n '/^LOG_FC_SWITCH /,/^; ---/p' $F | sed '$d'
  sed -n '/^FC_TOS_VFIT /,/^_FCVF_RET /p' $F; echo "                RET"
  cat "$W/fc_tos_ver.asm"
  sed -n '/^FC_AUT_NAME /,/^; ---/p' $F | sed '$d'; } > "$W/fc_aut.asm"
grep -q '^_FCAN_WIN ' "$W/fc_aut.asm" || { echo "FAIL: FC_AUT_NAME not found"; exit 1; }
an() {   # an <files> <case lines (machine, name, FC_NOTOS)>
    printf 'AN_TABLE        .DW     %s, 0xFFFF\n' "$2" > "$W/auto_cases.asm"
    gcc -xc -E -I"$W" autoname_test.asm | sed '/^#.*/d' > "$W/a.asm"
    $Q/assembler/qasm "$W/a.asm" "$W/a.out" > "$W/a.log" || { cat "$W/a.log"; exit 1; }
    python3 ../mntmem/make_sd.py "$W/sda.img" "auto:$1"
    out=$("$W/qnice_sd" -a "$W/sda.img" "$W/a.out" < /dev/null 2>&1 | tr -d '\r')
    [ -n "$VERBOSE" ] && echo "$out"
    if echo "$out" | grep -q "^OK"; then echo "autoname $1: OK"; else
        echo "$out" | grep FAIL; echo "FAIL: autoname $1"; exit 1; fi
}
T=FC_TTOS_NAME; FA=FC_FTOS_NAME; D=DEF_NAME
an "TOSTT.IMG=0306/512,TOSFALC.IMG=0404/512,TOS.IMG=0104/192" "0, $D, 0, 1, $FA, 0, 2, $T, 0"
an "TOSFALC.IMG=0404/512,TOS.IMG=0104/192" "2, $D, 2, 1, $FA, 0"
an "TOSFALC.IMG=0206/512" "2, $FA, 0, 1, $FA, 0"
an "TOSTT.IMG=0404/512,TOSFALC.IMG=0206/512" "2, $FA, 0"
an "TOSTT.IMG=0306/256,TOSFALC.IMG=0306/512" "2, $FA, 0, 1, $D, 1"
an "TOSTT.IMG=0306/512" "2, $T, 0, 1, $D, 1"
an "TOS.IMG=0206/256" "2, $D, 2, 1, $D, 1, 0, $D, 0"
