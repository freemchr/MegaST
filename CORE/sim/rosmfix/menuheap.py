#!/usr/bin/env python3
# Does the menu of config.vhd fit into MENU_HEAP_SIZE (CORE/m2m-rom/m2m-rom.asm)? Recomputes what
# HELP_MENU (M2M/rom/options.asm) checks when the Help key opens the menu:
#   menu data: OPTM_STRUCTSIZE (19) + item string + zero + groups, selectors and lines (one word
#              each per item) + 1                       > MENU_HEAP_SIZE: "Hint: MENU_HEAP_SIZE"
#   the rest (OPTM_HEAP) holds the %s strings: (OPTM_DX + 2) * (C_VDNUM + submenus +
#              C_CRTROMS_MAN_NUM + 1)                   > rest:           "Hint: OPTM_HEAP_SIZE"
# Either one stops the core with the overrun as the error code (1.7-test1..3: 0008, issue #39).
# VHDL strings have no escapes: "\n" is two characters, as str2data sends them.
#    menuheap.py [config.vhd globals.vhd m2m-rom.asm]
import re, sys

d = '../../'
cfg, glb, rom = sys.argv[1:4] if len(sys.argv) > 3 else (d + 'vhdl/config.vhd', d + 'vhdl/globals.vhd',
                                                          d + 'm2m-rom/m2m-rom.asm')
nocomment = lambda t: re.sub(r'--[^\n]*', '', t)
c = open(cfg).read()
items = re.search(r'constant OPTM_ITEMS\s*:\s*string\s*:=(.*?);', c, re.S).group(1)
text = ''.join(re.findall(r'"([^"]*)"', nocomment(items)))
n = text.count('\\n')
groups = re.search(r'constant OPTM_GROUPS\s*:.*?:=\s*\((.*?)\);', c, re.S).group(1)
sub = len(re.findall(r'OPTM_G_SUBMENU', nocomment(groups))) // 2
dx = int(re.search(r'constant OPTM_DX\s*:\s*natural\s*:=\s*(\d+)', c).group(1)) + 2   # getDXDY
g = open(glb).read()
vd = int(re.search(r'constant C_VDNUM\s*:\s*natural\s*:=\s*(\d+)', g).group(1))
crt = int(re.search(r'constant C_CRTROMS_MAN_NUM\s*:\s*natural\s*:=\s*(\d+)', g).group(1))
size = int(re.search(r'^MENU_HEAP_SIZE\s+\.EQU\s+(\d+)', open(rom).read(), re.M).group(1))

used = 19 + len(text) + 1 + 3 * n + 1
need = dx * (vd + sub + crt + 1)
free = size - used - need
print(f'menu heap: {n} items, {sub} submenus, menu data {used} + strings {need} of {size} words: '
      + (f'{free} words free' if free >= 0 else f'OVERRUN by {-free} (Help would stop the core)'))
sys.exit(0 if free >= 0 else 1)
