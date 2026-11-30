#!/bin/sh
# Test bench of the Falcon machine as the core uses it (CORE/verilog/falcon_m65.sv), see sim_main.cpp.
#    ./build.sh
#    ./obj_dir/Vtb_top etos512us.img --ms 6000 --frames out [--fda disk.st] [--key IDX:T]
set -e
cd "$(dirname "$0")"
R=../../Falcon_MiSTer/rtl
F=$R/falcon
V=../../verilog
# FPU=1: with the 68882 (the bridge's service on the RISC-V, fpu_rv.v; image falcon_fpu/rv/fpu_rv.mem),
# built into obj_fpu; H3=1 (with FPU=1): Hazard3 instead of PicoRV32 (fpu_rv_h3.v, image fpu_rv_h3.mem) on
# its 80.2 MHz clock as in the core (sim_main.cpp FPU80), obj_h3
if [ -n "$FPU" ] && [ -n "$H3" ]; then
	DEFS="+define+FALCON_FPU_LOCAL -CFLAGS -DFPU80"; MDIR=${MDIR:-obj_h3}
	EXTRA="-I../../hazard3/hdl $V/fpu_rv_h3.v $(sed -n 's|^file |../../hazard3/hdl/|p' ../../hazard3/hdl/hazard3.f)"
	ln -sf ../../falcon_fpu/rv/fpu_rv_h3.mem fpu_rv_h3.mem
elif [ -n "$FPU" ]; then
	DEFS="+define+FALCON_FPU_LOCAL"; EXTRA="$V/fpu_rv.v ../../picorv32/picorv32.v"; MDIR=${MDIR:-obj_fpu}
	ln -sf ../../falcon_fpu/rv/fpu_rv.mem fpu_rv.mem
else
	DEFS="+define+FALCON_NO_FPU"; EXTRA=""; MDIR=${MDIR:-obj_dir}
fi
# XDEFS: more defines, e.g. XDEFS=+define+DMA_TRACE MDIR=obj_tr (falcon_fdc.sv logs $FF8604/$FF8606)
DEFS="$DEFS $XDEFS"
# the .mem tables ($readmemb with the file name only) are read from the directory the test runs in
ln -sf $F/falcon_psg_vol.mem falcon_psg_vol.mem
ln -sf $F/falcon_optbl.mem falcon_optbl.mem
# the WD1772 of the real floppy drive (wd1772_m65.v): WF1772IP (VHDL) converted to Verilog by GHDL
mkdir -p $MDIR
ghdl --synth --std=08 -fsynopsys -frelaxed --out=verilog \
	$(for f in pkg am_detector control crc_logic digital_pll registers transceiver top_soc; do
		echo ../../vhdl/floppy/wf1772ip/wf1772ip_$f.vhd; done) -e WF1772IP_TOP_SOC > $MDIR/wf1772ip.v
verilator --cc --exe --build -j 8 -O3 --x-assign fast --x-initial fast \
	-Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-PINMISSING -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN -Wno-UNOPTFLAT \
	-Wno-INITIALDLY -Wno-BLKANDNBLK -Wno-LATCH \
	--top-module tb_top -Mdir $MDIR $DEFS \
	-I$R/AP68030/rtl -I$R/AP68030/rtl/core -I$F -I$F/dsp \
	tb_top.sv $V/tt_hdmi.sv $V/falcon_m65.sv $V/wd1772_m65.v $MDIR/wf1772ip.v $V/falcon_kbd_map.v $V/falcon_sdram.v $V/sdram_pinstage.v $EXTRA \
	../falcon_sdram/sdram_strict.v ../sim_stubs.v \
	$R/AP68030/rtl/*.v $F/*.sv $F/dsp/*.sv $R/scc/*.v $R/scu/*.v $R/vme/*.sv sim_main.cpp
echo "Done: $MDIR/Vtb_top"
