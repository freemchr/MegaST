Falcon_MiSTer in MegaST
=======================

This folder is a copy (not a submodule) of the Atari Falcon030 core for MiSTer, used for the
"Falcon030" machine of MegaST:

| Part | Source | Commit | Licence |
|------|--------|--------|---------|
| `rtl/falcon`, `rtl/scc`, `rtl/scu`, `rtl/vme`, `docs`, `README-upstream.md` | https://github.com/apolkosnik/Falcon_MiSTer | `c4f2317` (2026-11-25, TT030 release) | no licence file upstream; `rtl/scc`, `rtl/scu`: GPL v2 or later (file headers) |
| `rtl/AP68030` | in-tree in Falcon_MiSTer since then (https://github.com/apolkosnik/AP68030 `31a229e`) | `c4f2317` | GPL v2 or later (`rtl/AP68030/LICENSE`) |

Updated from `09c1844` (2026-10-20) to `c4f2317` on branch `tt030` by a three-way merge (base
`09c1844` + AP68030 `4772ea4`, ours, upstream). Not used: `falcon_cpubus040.sv`,
`falcon_cpubus060.sv` (the AP68040/AP68060 builds, not copied), the TT-RAM size of upstream
(`ttram_sel`: in MegaST the TT-RAM is the Fast RAM, `fast_n`, at most 48 MB).

Not copied: the MiSTer framework (`sys/`), the Quartus project, the HPS (ARM) parts (FPU service,
Main_MiSTer patches) and the upstream test benches. MegaST has no ARM CPU: the FPU service runs on
a RISC-V in the FPGA instead (`CORE/verilog/fpu_rv.v`, `CORE/falcon_fpu`, `FALCON_FPU_LOCAL`).

Changes to these files are marked with `MEGA65` comments and listed in `doc/m2m/exceptions.md`. When updating, copy the new upstream files and re-apply the changes.
