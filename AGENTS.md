# MegaST: guide for AI coding agents

MegaST is the **Atari ST/STe core for the MEGA65**: a port of the MiSTer core
[AtariST_MiSTer](https://github.com/MiSTer-devel/AtariST_MiSTer) to the MEGA65, made with the
[MiSTer2MEGA65](https://github.com/sy2002/MiSTer2MEGA65) (M2M) framework V2.0.1.
Maintainer: Chris Freeman (https://github.com/freemchr/MegaST). License: GPL v3.

This file is about **this core**. It is not the M2M framework's own `AGENTS.md`. That file describes
the framework internals, and so does the
[Ultimate MiSTer2MEGA65 Porting Guide](https://github.com/sy2002/MiSTer2MEGA65/wiki/The-Ultimate-MiSTer2MEGA65-Porting-Guide).
Both are the reference for anything inside `M2M/`.

## Read first

| Document | Content |
|----------|---------|
| `README.md` | User manual: installation, keys, menu, what has been tested |
| `doc/DEVELOPMENT.md` | How the port works (file table), memory map, tests, building |
| `doc/m2m/exceptions.md` | Every change to the MiSTer core and to `M2M/` (re-apply when updating) |
| `tools/JTAG.md` | JTAG probes for debugging on the real hardware (no ILA) |
| `VERSIONS.md` | User-facing changelog |

## Layout in one paragraph

`CORE/AtariST_MiSTer/` is a copy of the MiSTer core (not a submodule). `CORE/verilog/atarist_m65.sv`
is the ST machine of the MiSTer `AtariST.sv` without the MiSTer framework. `CORE/vhdl/` is the M2M core
side: `main.vhd` (core clock domain), `mega65.vhd` (framework contract, menu bits, devices), `config.vhd`
(menu and help texts), `globals.vhd`, `keyboard.vhd`, `clk.vhd`. `M2M/` is the framework, with a few
documented changes. `CORE/sim/` holds the simulations.

## Boards

| Board | Memory | Status |
|-------|--------|--------|
| R6 | SDRAM | Main target, tested on hardware by the maintainer (`CORE/CORE-R6.xpr`) |
| R4, R5 | SDRAM | Same design (`CORE-R4.xpr`, `CORE-R5.xpr`); not tested on hardware |
| R3, R3A | no SDRAM | Block RAM build (`CORE-R3.xpr`): 512 KB ST RAM, no Viking, no STEroids; R3A and R3 confirmed by testers (issues #2, #22) |

The maintainer only has an R6. Never call a build for another board "working" before a tester has
reported it.

## Rules

* **Never commit TOS images.** Real Atari TOS ROMs are copyrighted. Local copies live in `TOS/`
  (ignored). The release zip ships EmuTOS only.
* **`M2M/` is the framework.** Change it only when unavoidable. Give new ports a default that keeps the
  old behaviour, mark the change with a `MegaST` comment and add it to `doc/m2m/exceptions.md`.
  Generic fixes are candidates for upstream.
* **Menu changes ripple.** The menu line index is the OSM bit, so after inserting or removing a line in
  `OPTM_ITEMS` / `OPTM_GROUPS` (`config.vhd`), every `C_MENU_*` in `mega65.vhd` below it shifts.
  `top_mega65-r*.vhd` also hard-code `main_osm_control_m(70)` (`C_MENU_MOUSE1351`). `OPTM_SIZE` is the
  size of the settings file `/atarist/fccfg` (up to 1.1.5 `stcfg`). If it changes, ship a new `fccfg` (all `0xFF`) and say so
  in `VERSIONS.md` and the README. Likewise `/atarist/fcmount` (remembered images) has
  `(C_VDNUM + C_CRTROMS_MAN_NUM + 3) * 256` bytes (`globals.vhd`; the three extra entries hold the manual TOS
  of the machines that do not run, ST, Falcon and TT, `fcswitch.asm`; currently 2304): ship a new one if that changes.
* **ST memory must stay fast.** The ST bus needs RAM read data within about 175 ns. In the simulator,
  TOS 1.04 survives 10 extra 96 MHz cycles and crashes at 11. Video, DMA and the blitter cannot wait.
  That rules out HyperRAM (about 90 ns average, much more while ascal bursts) for ST RAM.
  ST RAM, TOS and the cartridge are in SDRAM (`sdram_m65.v`), or in block RAM on the R3 (`bram_m65.v`,
  the same 12-state bus cycle). The floppy images are buffered in HyperRAM (not timing critical).
* **Vivado synthesis bugs are real.** Vivado 2026.1 turned the first call of a VHDL procedure that
  writes a process variable implicitly into a constant (`keyboard.vhd`, the A key, issue #1). GHDL and
  Verilator simulated it correctly. So pass variables to procedures as explicit `inout` parameters,
  and don't write through `alias`es (see the porting guide, 3.D.3).
* **Vivado rewrites `.xpr` files** when it opens them (format and absolute paths). Commit only
  intended file-list changes, never a format rewrite. Keep the file lists of `CORE-R3..R6.xpr` in
  sync (R3 differs: `MEGA65-R3.xdc`, `top_mega65-r3.vhd`, `max10.vhdl` and `pcm_to_pdm.vhdl` instead of
  `audio.vhd`, no `CORE-SDRAM.xdc`).
* **File headers** follow the M2M template (`-- This machine is based on AtariST_MiSTer`,
  `-- Powered by MiSTer2MEGA65`, `-- MEGA65 port done by Chris Freeman in 2026 ...`).
  Changes inside MiSTer files are marked with `MEGA65` comments.

## Verify before hardware

Simulate first. Every hardware round trip costs the maintainer time.

* `CORE/sim/build.sh`: Verilator simulation of the whole ST (`cd obj_dir && ./simst <tos.img>
  <frames> [prefix] [ste] [hd.img]`). It writes every 10th frame as PPM. `VFLAGS=-DBRAM_MEM` builds
  the R3 memory variant. `KEY=<col*8+row> KEY_AT=<frame>` presses a key, `MEM=0..5` sets
  the ST RAM (512 KB to 14 MB, default 1 MB), `MSTE=1` the Mega STe (with `ste`: STEroids). `RFLOPPY=<.st>` puts the image into a flux level model
  of the internal drive (menu "Real floppy drive as A:"; `VFLAGS=-DFDC_TRACE` logs the FDC accesses).
  `FLOPPY=<.st>` mounts an image (`FLOPPY_DRIVE=B` as drive B:, `FLOPPY_OUT=<file>` saves it with the writes).
  Needs Verilator and GHDL from the OSS CAD Suite (`~/opt/oss-cad-suite/bin` on this machine).
* `CORE/sim/{keyboard,tos_loader,floppy_swap,fdc_bridge,rmb_guard,real_floppy}/run.sh`: GHDL unit tests.
* `CORE/sim/ascal_reset/run.sh [trials] [seed]`: HDMI scaler and HyperRAM path across random resets (#26; `BUG=1` = old ascal line).
* `CORE/sim/ascal_ilace/run.sh`: HDMI scaler weaving the Falcon's interlaced fields (#38).
* `CORE/sim/real_floppy/run_wf1772.sh`: WF1772 floppy controller, original vs. clock enable version (4 min).
* `CORE/sim/fastseek/run.sh`: firmware fast seek in the QNICE emulator.
* `CORE/sim/ubcopy/run.sh`: sector-wise hard disk transfer of the firmware (`M2M/rom/vd_ubcopy.asm`) in the QNICE emulator.
* `CORE/sim/mntmem/run.sh`: remembering the mounted images (`/atarist/fcmount`) in the QNICE emulator.
* `CORE/sim/rosmfix/run.sh [fccfg]`: the check of a loaded settings file (`/atarist/fccfg`) against the menu, QNICE emulator; first `menuheap.py`: the menu fits into `MENU_HEAP_SIZE` (`m2m-rom.asm`), run it after every menu change.
* `CORE/sim/falcon_m65/build.sh` (`FPU=1 MDIR=obj_fpu`): Verilator bench of the Falcon as the core uses it
  (`falcon_m65.sv`). `run_prg.sh OUT PROG [DIR] -- [options]` runs a program from `C:\AUTO` (tests in
  `tests/*.s`: joypad, ikbdjoy, ttram, membench, dsp, fscc_irq, fsave_irq, ilace + `ilace_check.py`; with `--tt` in TT high the bench writes the TT HDMI frame buffer to `ttfb.hex`, `ttfb_check.py ttfb.hex <frame.ppm>` compares it; or an NF4 demo with its directory, `FASTLOAD=1`);
  `simrom.py` makes a faster booting EmuTOS copy for `TOS=`. Options: `--monitor`, `--turbo`, `--fastram`,
  `--rfloppy`, `--pad`, `--joy`, `--wav`, `--nvram`, `--cart`, `--start`/`--done`/`--dump`, `--reset T:US`;
  `XDEFS=+define+BUS_STATS MDIR=obj_bs` logs the clocks of turbo RAM cycles (`falcon_cpubus.sv`),
  `XDEFS=+define+DMA_TRACE MDIR=obj_tr` every `$FF8604`/`$FF8606` access (`falcon_fdc.sv`),
  `XDEFS=+define+VIDEL_TRACE` every Videl register write that changes a value, palettes excluded (`falcon_videl.sv`); a switch from the ST
  in the menu: `--reload` (TOS loaded again, fcswitch.asm), `--switch` (all resets at once), `--junk` (no TOS).
  `HD_RD_US=2000 HD_WR_US=20000` makes the hard disk as slow as the SD card path of the firmware
  (`HD_SPIKE_EVERY`/`HD_SPIKE_US`: occasional stalls); the bench is otherwise far faster than the hardware.
  Only models built since 2026-11-02 (`obj_v13`) read these variables; older ones ignore them silently.
* `CORE/sim/nvram/run.sh`: the Falcon NVRAM file (`/atarist/fcnvram`, `CORE/m2m-rom/nvram.asm`), QNICE emulator.
* Falcon FPU (`CORE/falcon_fpu`, the 68882 on the RISC-V): after any change in `engine/` or `rv/`,
  `engine/fpe_shortcheck` (short path against Hatari's path, bit for bit, many seeds), the engine
  self-test on the host and on the RISC-V (`CORE/sim/fpu_rv`, `H3=1`: Hazard3, the core's CPU, `selftest_h3.mem`),
  FPUTEST and `tests/fscc_irq.s` in the Falcon bench (`FPU=1 H3=1`); speed with `rv/bench.c`. Details in `doc/DEVELOPMENT.md` ("Falcon FPU").
* `CORE/sim/fcswitch/run.sh`: which TOS the firmware loads again after a switch between ST, Falcon and TT,
  and which TOS each machine refuses (size, version in the TOS header), also which file the auto-load TOS is
  per machine on SD card images and the hold without a fitting TOS (`CORE/m2m-rom/fcswitch.asm`), QNICE emulator.
* `CORE/sim/acsi_write/run.sh <emutos tos.img> [delay]`: hard disk writes (64 KB, every sector checked).
* After a Vivado build check: timing met (WNS/WHS >= 0), no new critical warnings, no block RAM
  demoted to LUTRAM (Synth 8-5835).

## Releases

**Version numbers:** after 1.1.6 every release goes up by one step of the second number: 1.2, 1.3,
1.4, ... No third number (no 1.2.1). Test builds are `<next version>-testN` (e.g. `1.2-test1`).
This matches MEGA65 Filehost, which only takes `nnnn.n`.

The version is in `config.vhd` (welcome and help texts), `VERSIONS.md` and the README. The `.cor`
comes from `bit2core mega65r6 <bit> "MegaST" <version> <file>` (`mega65r3`/`r4`/`r5` for the other
boards). The release zip holds the `.cor`, `README.txt` and `atarist/` (EmuTOS `tos.img` plus its
license files, `fccfg`, `fcmount`, `fcnvram`, `tosfalc.img`). `tosfalc.img` is EmuTOS patched with
`tools/emutos_scsi_timeout.py` (SCSI timeout for the slow SD path, `doc/DEVELOPMENT.md`). Posting releases or issue comments needs the maintainer's OK.
