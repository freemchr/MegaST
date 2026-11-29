#!/usr/bin/env bash
# Test of the switch between the ST and the Falcon (CORE/m2m-rom/fcswitch.asm) in the QNICE emulator:
# which TOS is loaded again after a switch (stubs for the menu bit and the loaders); then FC_TOS_VER with
# the FAT32 library on an SD card image (tosver_test.asm, ../mntmem/make_sd.py tosver).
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
