//============================================================================
//  Falcon 68030 bus bridge
//
//  Terminates the AP68030's pin-level bus cycles (MC68030UM section 7):
//
//    RAM / ROM / cartridge   served by the DDR3 arbiter: in turbo a 32-bit
//                            port (DSACK1+DSACK0), in the Falcon mode a
//                            16-bit port (DSACK1) like the Falcon's ST-RAM
//                            and ROM bus.
//    I/O and IDE             16-bit port (DSACK1), on the common device bus
//                            of docs/ARCHITECTURE.md.  D31..D24 is the even
//                            byte, D23..D16 the odd byte.
//    interrupt acknowledge   vectored (vector on every byte lane) or AVEC
//    coprocessor (CPU space  passed to the FPU bridge (cp_* port): the
//      type 2, A19-16=0010)  word CIRs answer as a 16-bit port (DSACK1,
//                            data on D31..D16) like the MC68881/882, the
//                            operand, instruction address and operand
//                            address CIRs ($10/$18/$1C) as a 32-bit port;
//                            the bridge may ask for BERR instead (no FPU)
//    other CPU space         bus error (breakpoint, MMU access level)
//
//  Decoding follows the Falcon's 24-bit address bus (A31..A24 ignored):
//    000000-000007  reads: ROM (reset vectors), writes: bus error.  A RAM TOS
//                   (TOS 4.92: a 34-byte loader, then an image linked for
//                   ST-RAM, Hatari tos.c) has loader code where the vectors
//                   would be; for it the vectors read SSP $8000 and PC
//                   $E00000, so the real loader copies the image to its RAM
//                   address and jumps to it, as when booted from disk.
//    000008-ram_top ST-RAM, above: bus error
//    E00000-E7FFFF  ROM, read only
//    FA0000-FBFFFF  cartridge, read only
//    F00000-F0FFFF, FF8000-FFFFFF  device bus (the system decides which
//                   addresses exist; it answers dev_berr for the others)
//    everything else: bus error
//  Supervisor only: 000000-0007FF and FF8000-FFFFFF.
//  MEGA65: with Fast RAM (fast_n > 0) A31..A24 count: 00 and FF are the space
//  above, 01..fast_n (at most 03) Fast RAM (TT-RAM for TOS) at 01000000, a
//  32-bit port without the ST-RAM slot (memory word address {A25,A24,A23..}),
//  everything else a bus error.  EmuTOS then sees a 32-bit address bus and
//  finds the Fast RAM by itself (detect_32bit_address_bus, ttram_detect).
//  The TT (tt_mode) decodes the same way, also without Fast RAM, and its
//  TT-RAM is this Fast RAM (upstream's TT-RAM of 64-256 MB does not fit the
//  MEGA65's memory); on top it has the VME bus (upstream c4f2317, below).
//
//  Timing: every decision is taken on the rising edge.  The CPU samples
//  DSACKx/BERR/AVEC on falling edges and latches read data with them, so
//  the outputs here are registered and held until AS negates.
//
//  Two modes (fmode, taken from fmode_in between cycles):
//
//  turbo (fmode 0): a cycle ends as soon as memory or the device answers;
//  writes start once DS shows the data.
//
//  Falcon (fmode 1, docs/CPU_TIMING.md): every cycle takes exactly the
//  processor clocks of Hatari's Falcon model (its "cycle exact" 68030,
//  cpu/custom.c, cpu/newcpu.c mem_access_delay_*_ce020):
//    ST-RAM, IDE, unmapped (CHIP16)   3 clocks, plus 2 when the cycle starts
//                                     at clock position 2 or 3 mod 4 (the
//                                     4-clock slot, custom.c:329-359)
//    ROM, cartridge, I/O (FAST16)     3 clocks, plus the device's wait states
//                                     (M68000_WaitState): MFP registers +4
//                                     (mfp.c), YM2149 +4 on the first access
//                                     of an instruction and on every 4th
//                                     further one (psg.c:477-503), FDC/DMA
//                                     $FF8604 +4 (reads: not with the sector
//                                     count selected), $FF8606 writes +4,
//                                     $FF860E +4 (fdc.c), ACIA 6 plus the
//                                     E clock (to a multiple of 10) on the
//                                     first ACIA access of an instruction
//                                     (acia.c:546-561), DSP host port +4 per
//                                     byte after the first (falcon/dsp.c)
//    interrupt acknowledge            MFP 12 clocks, autovector (VBL/HBL) the
//                                     E clock then 10, others 3 (iack_cycle,
//                                     newcpu.c:2901-3029)
//    coprocessor, bus errors          3 (bus errors: plus the slot rule in
//                                     CHIP16 space)
//  A long is two 16-bit cycles as in Hatari; a word at an odd address is
//  two byte cycles on the 68030's 16-bit port, one access in Hatari, and
//  the chip's behaviour is kept.  The cycle length is set by when DSACK
//  (BERR, AVEC) becomes visible: for w wait states at the falling edge after
//  the (w+1)th processor rising edge of the cycle.  When the answer is not
//  there by then, `hold` stops the processor's clock (falcon_cpuclk) instead
//  of letting it add wait states; Falcon time keeps running as debt.  Wait
//  states that could not be avoided are reported as `credit` (none are
//  expected: the edge after S0 is held on the clock the cycle is first seen).
//  RAM writes are posted (one entry, written to memory in order before any
//  later RAM read or device access); RAM/ROM reads go through a read-ahead
//  buffer that keeps the last 64-bit DDR3 word (invalidated by a CPU write
//  to it, by other masters' writes and by the loader),
//  so sequential fetches need one DDR3 read per four words.  The data of a
//  write is taken at the start of the cycle: the AP68030 drives its write
//  lanes from S0 (ap030_bus wlanes).
//============================================================================

module falcon_cpubus
(
	input             clk,
	input             reset,

	input       [3:0] ram_mb,      // ST-RAM size in MB (4 or 14)
	input       [1:0] fast_n,      // MEGA65: Fast RAM in 16 MB blocks at 01000000 (0: none, 24-bit bus)
	input             ram_tos,     // the TOS image is a RAM TOS behind its loader (TOS 4.92)
	input             tt_mode,     // TT030: 32-bit decode (with turbo timing), TT-RAM = the Fast RAM

	// 68030 pins
	input      [31:0] a,
	input       [2:0] fc,
	input       [1:0] siz,
	input             rw,
	input             as_n,
	input             ds_n,
	input             bus_oe,
	input      [31:0] d_o,
	output reg [31:0] d_i,
	output reg        dsack0_n,
	output reg        dsack1_n,
	output reg        berr_n,
	output reg        avec_n,
	output reg        ciin_n,

	// memory arbiter, CPU port
	output            ram_req,
	output            ram_we,
	output     [28:2] ram_addr,    // [28:24] non-zero: Fast RAM / TT-RAM (MEGA65: blocks 1..3)
	output      [3:0] ram_be,
	output reg [31:0] ram_wdata,
	input      [31:0] ram_rdata,
	input             ram_ack,

	// device bus (decoded further by the system)
	output reg        dev_cs,
	output reg        dev_stb,
	output reg        dev_we,
	output reg [23:1] dev_addr,
	output reg        dev_uds,
	output reg        dev_lds,
	output reg [15:0] dev_din,
	input      [15:0] dev_dout,
	input             dev_ack,
	input             dev_berr,
	output            dev_super,   // the access is in supervisor mode
	input             vme_card,    // TT: an ATW800/2 on the VME bus (rtl/vme/vme_atw800.sv)
	input             vme_base,    //   a 2 MB card's ADDR jumper: 0 $FEA00000, 1 $FEC00000
	input             vme_4mb,     //   a 4 MB card, at $FEA00000
	input             vme_lay4,    //   which has its 4 MB layout on (register 15 = 3)
	input             vme_et4k,    // TT: the VME card is a Nova ET4000 instead (rtl/vme/vme_et4000.sv)
	output reg        dev_vme,     //   the device cycle is for its registers, not the I/O of $FFxxxx

	// interrupt acknowledge
	output reg        iack_req,    // one clock
	output reg  [2:0] iack_level,
	input             iack_done,   // one clock, with one of:
	input             iack_avec,
	input             iack_spur,   //   no source: bus error (spurious)
	input       [7:0] iack_vector,

	// coprocessor interface registers (falcon_fpu_bridge)
	output reg        cp_req,      // one clock, with the fields below
	output reg        cp_we,
	output reg  [2:0] cp_id,       // A15..A13
	output reg  [4:0] cp_off,      // CIR select, A4..A0
	output reg  [1:0] cp_siz,
	output reg [31:0] cp_wdata,
	input             cp_ack,      // one clock, with:
	input             cp_berr,     //   end the cycle with BERR
	input      [31:0] cp_rdata,    //   word CIRs on [31:16]

	output reg        cycle_done,  // one clock per completed CPU bus cycle

	// Falcon bus timing (see above)
	input             fmode_in,    // 1: Falcon timing, 0: turbo
	output reg        fmode,       // the mode in use (changes between cycles)
	input             cpu_ce,      // the processor's clock enable (falcon_cpuclk)
	input       [4:0] tpos,        // processor clocks before this clock, mod 20
	input             inst,        // an instruction was dispatched (with cpu_ce)
	output            hold,        // no processor clock now
	output reg  [3:0] credit,      // processor clocks of wait states that could not be avoided
	output            wbuf_busy,   // a posted RAM write is not in memory yet
	input      [63:0] ram_rdata64, // the whole DDR3 word of a read, with ram_ack
	input             snoop_we,    // another master wrote RAM
	input      [28:0] snoop_addr,   // MEGA65: [25:24] Fast RAM block (the blitter)
	input             buf_flush,   // the loader writes memory
	input             iack_mfp,    // with iack_done: the vector came from the MFP

	// Hatari's internal timing (milestone 3, the governor below): from the
	// AP68030, each for one processor clock (ap030_top dbg_inst, tm_pop, tm_md)
	input             dispatch,    // an instruction was dispatched
	input       [1:0] tm_pop,      // instruction words consumed
	input       [1:0] tm_md,       // MUL.W / DIVU.W / DIVS.W started
	output            idle,        // ask falcon_cpuclk for idle clocks
	input             idle_tick,   // ... one passed
	output      [7:0] back,        // give back processor clocks (falcon_cpuclk)
	input             bus_lost,    // another master owns the bus (blitter)
	input             blit_acc,    // ... and made an access (one clock)
	output            blit_pace,   // the blit is ahead of Falcon time: no new access
	output reg [31:0] gov_idle,    // idle clocks inserted (Hatari slower than the AP68030)
	output reg [31:0] gov_back     // processor clocks given back (Hatari faster)
);

localparam S_IDLE = 3'd0, S_RAM = 3'd1, S_DEV = 3'd2, S_IACK = 3'd3, S_HOLD = 3'd4, S_CP = 3'd5;
reg  [2:0] st;
reg  [9:0] tmo;

wire as_act = ~as_n & bus_oe;
wire [23:0] la = a[23:0];
wire is_super = fc[2];
assign dev_super = is_super;

// bytes of the operand in this cycle on a 32-bit port (UM table 7-4)
reg  [3:0] be32;
reg  [2:0] nbytes;
always @* begin
	nbytes = (siz == 2'b01) ? 3'd1 : (siz == 2'b10) ? 3'd2 : (siz == 2'b11) ? 3'd3 : 3'd4;
	case (la[1:0])
		2'd0: be32 = (nbytes >= 3'd4) ? 4'b1111 : (nbytes == 3'd3) ? 4'b1110 : (nbytes == 3'd2) ? 4'b1100 : 4'b1000;
		2'd1: be32 = (nbytes >= 3'd3) ? 4'b0111 : (nbytes == 3'd2) ? 4'b0110 : 4'b0100;
		2'd2: be32 = (nbytes >= 3'd2) ? 4'b0011 : 4'b0010;
		default: be32 = 4'b0001;
	endcase
end

wire [23:0] ram_top   = {ram_mb, 20'd0};
// MEGA65: Fast RAM (see above); lo: the 24-bit space
wire [7:0] ah      = a[31:24];
wire lo        = (fast_n == 2'd0 && !tt_mode) || (ah == 8'h00) || (ah == 8'hFF);
wire is_fast   = (fast_n != 2'd0) && (ah[7:2] == 6'd0) && (ah[1:0] != 2'd0) && (ah[1:0] <= fast_n);
wire [4:0] xa  = is_fast ? {3'd0, ah[1:0]} : 5'd0;
wire is_vec    = lo && (la[23:3] == 21'd0);
wire is_ram    = lo && (la < ram_top);
wire is_rom    = lo && (la[23:19] == 5'b11100);     // E00000-E7FFFF
wire is_cart   = lo && (la[23:17] == 7'b1111101);   // FA0000-FBFFFF
wire is_ide    = lo && (la[23:16] == 8'hF0);
wire is_io     = lo && (la[23:15] == 9'b111111111); // FF8000-FFFFFF
wire is_prot   = lo && ((la[23:11] == 13'd0) || is_io);
wire cpu_space = (fc == 3'd7);

// TT: the VME bus, A24 at $FE000000 and A16 at $FEFF0000 (upstream c4f2317).  The card is an
// ATW800/2: 2 or 4 MB of video memory at its jumpers' address, kept in memory at that address of
// the 24-bit map (free there: a TT's ST-RAM ends at 10 MB), but for the FPGA's registers at the
// top of it; and its bus CPLD's block at $FEFFFA80.  The rest of the bus stays a bus error,
// which is how xVDI sizes the card.  D16, and never cached.  Or it is a Nova ET4000 (below).
// A 4 MB card starts in a 2 MB layout, its upper half a mirror of the lower, registers
// and all, until register 15 = 3: then the registers are at the top of the 4 MB alone.
wire is_vme  = tt_mode && vme_card && ah == 8'hFE && !cpu_space;
wire vme_lo  = la[23:21] == 3'b101;                            // $FEA00000
wire vme_hi  = la[23:21] == 3'b110;                            // $FEC00000
wire vme_mir = vme_4mb && !vme_lay4;
// A Nova ET4000: its 1 MB memory window at $FEC00000 and its I/O ports at $FEDC0000 are
// both the card's (its memory goes through the VGA's data path), D16 and never cached.
wire vme_win = is_vme && !vme_et4k && (vme_4mb ? vme_lo || vme_hi : vme_base ? vme_hi : vme_lo);
wire vme_reg = (is_vme && vme_et4k && (la[23:20] == 4'hC || la[23:16] == 8'hDC)) ||
               (vme_win && la[20:12] == 9'h1FF && (vme_hi || !vme_4mb || vme_mir) &&
                (la[11:9] == 3'd0  ||                          // +$1FF000 LUT
                 la[11:5] == 7'h10 ||                          // +$1FF200 id
                 la[11:5] == 7'h40 ||                          // +$1FF800 VTG
                 la[11:6] == 6'h24 ||                          // +$1FF900 blitter
                 la[11:5] == 7'h56)) ||                        // +$1FFAC0 link
               (is_vme && !vme_et4k && la[23:7] == 17'h1FFF5); // $FEFFFA80-$FEFFFAFF
wire vme_ram = vme_win && !vme_reg;

// RAM/ROM address actually used: the reset vectors come from ROM
function [28:2] mem_addr;
	input [4:0] xb; input [23:0] x; input rd;
	mem_addr = (rd && xb == 5'd0 && x[23:3] == 21'd0) ? (27'h380000 | {26'd0, x[2]}) : {xb, x[23:2]};
endfunction

// MegaST: a turbo read of RAM/ROM goes to the memory port in the clock in which the bridge
// sees AS (the registered request follows one clock later and holds it): with falcon_l2's
// combinational hit answer an uncached turbo fetch takes 8 instead of 10 clocks (issue #28).
// The same decisions as the RAM branch of S_IDLE (turbo) below, for reads only.
reg         ram_req_q, ram_we_q;
reg  [28:2] ram_addr_q;
reg   [3:0] ram_be_q;
wire ram_early = !fmode && st == S_IDLE && as_act && rw && !cpu_space && !(is_prot && !is_super) &&
                 !(is_vec && ram_tos) && (is_vec || is_ram || is_fast || is_rom || is_cart);
assign ram_req  = ram_req_q | ram_early;
assign ram_we   = ram_early ? 1'b0 : ram_we_q;
assign ram_addr = ram_early ? mem_addr(xa, la, 1'b1) : ram_addr_q;
assign ram_be   = ram_early ? be32 : ram_be_q;

//----------------------------------------------------------------------------
// Falcon mode
//----------------------------------------------------------------------------
localparam F_IDLE = 2'd0, F_RUN = 2'd1, F_HOLD = 2'd2, F_GOV = 2'd3;
localparam J_NONE = 3'd0, J_RD = 3'd1, J_WR = 3'd2, J_DEV = 3'd3, J_DEVW = 3'd4, J_IACK = 3'd5, J_CP = 3'd6;
localparam K_D16 = 2'd0, K_D32 = 2'd1, K_BERR = 2'd2, K_AVEC = 2'd3;
reg  [1:0] fst;
reg  [2:0] fjob;
reg  [1:0] fkind;          // how the cycle ends
reg        fready;         // the answer (data, vector, error) is there
reg        fplan;          // fw is known (an acknowledge's length depends on its source)
reg  [4:0] fk;             // processor rising edges of this cycle seen so far
reg  [4:0] fw;             // Hatari's wait states for this cycle
reg  [4:0] ft0;            // processor clock position of S0, mod 20
// posted RAM write
reg        wb_valid, wb_inflight;
reg [28:2] wb_addr;
reg  [3:0] wb_be;
reg [31:0] wb_data;
reg        rd_inflight;
// read-ahead buffer: the last 64-bit DDR3 word read (guest order)
reg        rb_valid;
reg [28:3] rb_tag;
reg [63:0] rb_data;
// device wait state memory
reg        ym_seen, acia_seen;
reg  [1:0] ym_cnt;
reg        fdc_mode4;   // $FF8606 bit 4: $FF8604 is the DMA sector count
// for the governor: the cycle's kind and its operand
reg        f_data, f_iack, f_cont;
reg        w_data, w_rw, w_pops;     // the last cycle (continuations of a long operand)
reg  [7:0] w_la;
reg  [1:0] w_siz;
reg        w_par;                    // its operand's first S0, parity
reg  [5:0] w_len;                    // its operand's cycles so far, clocks

assign wbuf_busy = wb_valid;
// hold the processor's next rising edge while it would be the cycle's
// DSACK edge (or later) and the answer is not there; and on the clock a
// cycle is first seen, whose next edge could be the DSACK edge before this
// bridge has decided anything (while the processor catches up, S0 and the
// following edge are on consecutive clocks).  A hold costs Falcon time
// (debt), never a processor clock.
// MEGA65: never during the reset: the reset holds fst at F_IDLE, so a cycle the
// processor had started (as_act) held its clock for good and it never took the
// reset (it only counts the reset on clocks with cpu_ce), while the devices did
assign hold = fmode && !reset && (((fst == F_RUN) && !fready && (fk >= (fplan ? fw : 5'd0))) ||
                        ((fst == F_IDLE) && as_act) || (fst == F_GOV) || bus_lost);

//----------------------------------------------------------------------------
// Governor (milestone 3): the time between bus cycles is Hatari's internal
// time, whatever the AP68030 needs.  Hatari charges 2 clocks for every
// instruction word consumed, taken first from the "window" of the last bus
// access (its visible duration: Hatari's time advances in steps of 2, an
// access's odd clock is owed to the next charge; a long access is one
// window) and only the rest as time (do_cycles_ce020_internal,
// cpu_prefetch.h:54-80, newcpu.c:10627); MULU.W/MULS.W 20, DIVU.W 34,
// DIVS.W 48 in full (gencpu.c:8286-8399); 4 idle clocks after an interrupt
// acknowledge (newcpu.c:3025).  gR sums these since the last check, gC the
// AP68030's processor clocks outside bus cycles.  At every dispatch and at
// every new bus cycle the difference goes into gA: Hatari ahead (gA > 0):
// idle clocks (the processor waits frozen while the clocks pass); the
// AP68030 slower (gA < 0): the clocks are given back (falcon_cpuclk takes
// them out of Falcon time and the processor makes them up at 32 MHz), at
// most 32 per check, so a STOP or a wait for the bus is not given back.
// Adjustments happen only between bus cycles; a new cycle is planned after
// them, so it starts where Hatari's would.  While the blitter owns the bus
// the processor is held (Hatari stops the 68030 for a blit) and the blit
// takes Hatari's time in idle clocks: 4 per access, 4 when it takes the bus
// and 4 when it gives it back (Blitter_BusArbitration, BLITTER_CYCLES_PER_
// BUS_READ/WRITE, blitter.c:254-452).  The blitter starts no access while
// more than one access's clocks are pending (blit_pace), so it keeps to
// Hatari's time in real time too; when it falls behind (DDR3 latency), the
// time is debt that falcon_cpuclk catches up at 32 MHz.  (A cycle the bus
// master starts meanwhile, which a 68030 does not, stops the idle clocks;
// the blitter then runs unpaced.)  Events of a processor clock are taken on the
// system clock after it (pe), when it is known whether that clock was
// outside a bus cycle (no AS yet, not the S0 of the cycle just seen).
//----------------------------------------------------------------------------
reg         pe;                // the previous system clock had a processor clock
reg   [7:0] gR, gC;
reg  [10:0] gA;                // pending adjustment, signed
reg   [4:0] gW;
reg         lost_d;            // bus_lost of the previous clock
always @(posedge clk) begin pe <= cpu_ce; lost_d <= bus_lost; end
wire  [3:0] g_blit = (blit_acc ? 4'd4 : 4'd0) + ((bus_lost != lost_d) ? 4'd4 : 4'd0);
wire  [2:0] g_w2   = pe ? {tm_pop, 1'b0} : 3'd0;              // 2 per word
wire  [2:0] g_abs  = ({2'b00, gW} >= {4'd0, g_w2}) ? g_w2 : gW[2:0];
wire  [5:0] g_md   = !pe ? 6'd0 : (tm_md == 2'd1) ? 6'd20 : (tm_md == 2'd2) ? 6'd34 : (tm_md == 2'd3) ? 6'd48 : 6'd0;
wire        g_end  = (fst == F_HOLD) && !as_act;               // a cycle ends
wire  [8:0] g_R1   = {1'b0, gR} + {6'd0, g_w2 - g_abs} + {3'd0, g_md} + ((g_end && f_iack) ? 9'd4 : 9'd0);
wire  [8:0] g_C1   = {1'b0, gC} + ((pe && fst == F_IDLE && !as_act && !bus_lost) ? 9'd1 : 9'd0);
wire        g_sync = fmode && (((fst == F_IDLE) && as_act) || (pe && dispatch));
wire  [8:0] g_ex   = (g_C1 > g_R1) ? g_C1 - g_R1 : 9'd0;           // the AP68030 slower
wire  [8:0] g_ahd  = (g_R1 > g_C1) ? g_R1 - g_C1 : 9'd0;           // Hatari slower
wire [10:0] g_dlt  = !g_sync ? 11'd0 : {2'b00, g_ahd} - ((g_ex > 9'd32) ? 11'd32 : {2'b00, g_ex});
// adjustments only between bus cycles: idle clocks one by one, clocks given back at once
wire        g_ok   = fmode && ((fst == F_GOV) || ((fst == F_IDLE) && !as_act));
assign idle = g_ok && !gA[10] && (gA != 11'd0);
// the blitter waits while more than one access's clocks are pending (with
// this clock's charge), unless they cannot pass now
wire [10:0] g_pace = gA + {7'd0, g_blit};
assign blit_pace = g_ok && !g_pace[10] && (g_pace > 11'd4);
wire [10:0] g_neg  = -gA;
assign back = (g_ok && gA[10]) ? ((g_neg > 11'd31) ? 8'd31 : g_neg[7:0]) : 8'd0;
// the window of the cycle that ends: its operand's visible span
wire  [5:0] g_span = (f_cont ? w_len : 6'd0) + 6'd3 + {1'b0, fw};
wire  [5:0] g_win  = ({5'd0, f_cont ? w_par : ft0[0]} + g_span) & 6'h3E;

always @(posedge clk) begin
	if (reset || !fmode) begin
		gR <= 0; gC <= 0; gA <= 0; gW <= 0; w_data <= 0; w_pops <= 0;
		if (reset) begin gov_idle <= 0; gov_back <= 0; end
	end else begin
		gW <= gW - {2'b00, g_abs};
		if (pe && tm_pop != 2'd0) w_pops <= 1'b1;
		gR <= g_sync ? 8'd0 : (g_R1 > 9'd255) ? 8'd255 : g_R1[7:0];
		gC <= g_sync ? 8'd0 : (g_C1 > 9'd255) ? 8'd255 : g_C1[7:0];
		gA <= gA + {3'd0, back} - (idle_tick ? 11'd1 : 11'd0) + g_dlt + {7'd0, g_blit};
		if (idle_tick) gov_idle <= gov_idle + 32'd1;
		gov_back <= gov_back + {24'd0, back};
		if (g_end && f_data) begin
			gW     <= (g_win > 6'd31) ? 5'd31 : g_win[4:0];
			w_data <= 1'b1;
			w_pops <= 1'b0;
			w_la   <= la[7:0];
			w_siz  <= siz;
			w_rw   <= rw;
			w_par  <= f_cont ? w_par : ft0[0];
			w_len  <= g_span;
		end
		else if (g_end) w_data <= 1'b0;
	end
end

// position of S0: the rising edge before the one this AS was first seen at
wire [4:0] t0 = (tpos == 5'd0) ? 5'd19 : tpos - 5'd1;
function [3:0] esync;          // M68000_WaitEClock: clocks to the next multiple of 10
	input [4:0] pos;
	reg [4:0] m;
	begin
		m = (pos >= 5'd10) ? pos - 5'd10 : pos;
		esync = (m == 5'd0) ? 4'd0 : 4'd10 - m[3:0];
	end
endfunction
wire       fast16  = (la[23:20] == 4'hE) || is_cart || (la[23:16] == 8'hFF);
wire [4:0] bank_w  = (!fast16 && t0[1]) ? 5'd2 : 5'd0;    // the CHIP16 slot

// the device wait states of this cycle (16-bit port: the bytes it moves)
wire       cov_even = !la[0];
wire       cov_odd  = la[0] || (nbytes != 3'd1);
wire       is_mfpr  = (la[23:6] == 18'h3FFE8) && cov_odd && ({la[5:1], 1'b1} <= 6'h25);
wire       is_ym    = (la[23:2] == 22'h3FE200);
wire       is_fdcr  = (la[23:4] == 20'hFF860);
wire       is_aciar = (la[23:3] == 21'h1FFF80) && cov_even;
wire       is_dsph  = (la[23:3] == 21'h1FF440);
reg  [4:0] dev_w;
always @* begin
	dev_w = 5'd0;
	if (is_mfpr) dev_w = 5'd4;
	else if (is_ym) dev_w = (!ym_seen || ym_cnt == 2'd3) ? 5'd4 : 5'd0;
	else if (is_fdcr) begin
		case (la[3:1])
			3'd2:    dev_w = (!rw || !fdc_mode4) ? 5'd4 : 5'd0;   // $FF8604
			3'd3:    dev_w = !rw ? 5'd4 : 5'd0;                    // $FF8606
			3'd7:    dev_w = 5'd4;                                 // $FF860E
			default: dev_w = 5'd0;
		endcase
	end
	else if (is_aciar) dev_w = 5'd6 + (acia_seen ? 5'd0 : {1'b0, esync(t0)});
	else if (is_dsph) dev_w = (siz == 2'b00) ? 5'd8 : (nbytes != 3'd1) ? 5'd4 : 5'd0;
end

// 16-bit port writes: the cycle's bytes are on D31..D16
wire        p16_ub = !la[0];
wire        p16_lb = la[0] || (nbytes != 3'd1);
wire  [3:0] p16_be = la[1] ? {2'b00, p16_ub, p16_lb} : {p16_ub, p16_lb, 2'b00};
wire [31:0] p16_wd = la[1] ? {16'h0000, d_o[31:16]} : {d_o[31:16], 16'h0000};
function [15:0] word64;        // the 16-bit word i of a 64-bit word (guest order)
	input [63:0] q; input [1:0] i;
	word64 = q[63 - 16 * i -: 16];
endfunction
wire [28:2] maddr_rd = mem_addr(xa, la, 1'b1);
wire        rb_hit   = rb_valid && (rb_tag == maddr_rd[28:3]);
function [31:0] long64;        // the long i of a 64-bit word (guest order)
	input [63:0] q; input i;
	long64 = q[63 - 32 * i -: 32];
endfunction

task f_start;                  // plan the cycle seen on the bus (S0 at position t0)
	begin
		f_data <= !cpu_space;
		f_iack <= cpu_space && (la[19:16] == 4'hF);
		// the second half of a long operand: one window with the first
		f_cont <= !cpu_space && w_data && !w_pops && (rw == w_rw) && (la[7:0] == w_la + 8'd2) &&
		          (w_siz == 2'b00) && (siz == 2'b10);
		// seen at the first rising edge after AS: S0 was the
		// processor's previous rising edge (position t0)
		fk     <= {4'd0, cpu_ce};
		ft0    <= t0;
		fplan  <= 1;
		fready <= 0;
		fjob   <= J_NONE;
		fkind  <= K_D16;
		tmo    <= 0;
		if (cpu_space) begin
			if (la[19:16] == 4'hF) begin
				iack_req   <= 1;
				iack_level <= la[3:1];
				fjob  <= J_IACK;
				fplan <= 0;            // the length depends on the source
				fw    <= 5'd0;
				fst   <= F_RUN;
			end
			else if (la[19:16] == 4'h2) begin
				cp_req   <= 1;
				cp_we    <= !rw;
				cp_id    <= la[15:13];
				cp_off   <= la[4:0];
				cp_siz   <= siz;
				cp_wdata <= d_o;
				fjob <= J_CP;
				fw   <= 5'd0;
				fst  <= F_RUN;
			end
			else begin                 // breakpoint, MMU access level
				fkind <= K_BERR; fw <= 5'd0;
				f_assert(K_BERR);
			end
		end
		else if ((is_prot && !is_super) || (is_vec && !rw)) begin
			// supervisor space from user mode; the reset vectors are ROM
			fkind <= K_BERR; fready <= 1; fw <= bank_w;
			if (bank_w == 5'd0) f_assert(K_BERR); else fst <= F_RUN;
		end
		else if (is_vec && rw && ram_tos) begin
			d_i    <= {2{la[2] ? (la[1] ? 16'h0000 : 16'h00E0) : (la[1] ? 16'h8000 : 16'h0000)}};
			fready <= 1; fw <= bank_w;
			if (bank_w == 5'd0) f_assert(K_D16); else fst <= F_RUN;
		end
		else if (is_fast && rw) begin
			// MEGA65: Fast RAM read, a 32-bit port without wait states
			fw    <= 5'd0;
			fkind <= K_D32;
			if (rb_hit) begin
				d_i    <= long64(rb_data, maddr_rd[2]);
				fready <= 1;
				f_assert(K_D32);
			end
			else begin
				fjob <= J_RD;
				fst  <= F_RUN;
			end
		end
		else if (is_fast) begin
			// MEGA65: Fast RAM write (posted like ST-RAM writes)
			fw    <= 5'd0;
			fkind <= K_D32;
			if (!wb_valid) begin
				wb_valid <= 1; wb_addr <= {xa, la[23:2]}; wb_be <= be32; wb_data <= d_o;
				if (rb_tag == {xa, la[23:3]}) rb_valid <= 0;
				fready <= 1;
				f_assert(K_D32);
			end
			else begin
				fjob <= J_WR;
				fst  <= F_RUN;
			end
		end
		else if ((is_vec && rw) || (is_ram && rw) || ((is_rom || is_cart) && rw)) begin
			fw    <= bank_w;
			if (rb_hit) begin
				d_i    <= {2{word64(rb_data, {maddr_rd[2], la[1]})}};
				fready <= 1;
				if (bank_w == 5'd0) f_assert(K_D16); else fst <= F_RUN;
			end
			else begin
				fjob <= J_RD;
				fst  <= F_RUN;
			end
		end
		else if (is_ram && !rw) begin
			fw <= bank_w;
			if (!wb_valid) begin
				wb_valid <= 1; wb_addr <= {5'd0, la[23:2]}; wb_be <= p16_be; wb_data <= p16_wd;
				if (rb_tag == {5'd0, la[23:3]}) rb_valid <= 0;     // a write to the buffered word
				fready <= 1;
				if (bank_w == 5'd0) f_assert(K_D16); else fst <= F_RUN;
			end
			else begin
				fjob <= J_WR;              // (the processor holds the write until DSACK)
				fst  <= F_RUN;
			end
		end
		else if (is_ide || is_io) begin
			dev_we   <= !rw;
			dev_addr <= la[23:1];
			dev_uds  <= !la[0];
			dev_lds  <= la[0] || (nbytes != 3'd1);
			dev_din  <= d_o[31:16];
			ciin_n   <= 0;                 // I/O is never cached
			fw       <= is_ide ? bank_w : dev_w;
			if (is_ym)    begin ym_seen <= 1; ym_cnt <= ym_seen ? ym_cnt + 2'd1 : 2'd0; end
			if (is_aciar) acia_seen <= 1;
			if (!wb_valid) begin           // RAM writes reach memory before any I/O
				dev_cs  <= 1;
				dev_stb <= 1;
				fjob    <= J_DEV;
			end
			else fjob <= J_DEVW;
			fst <= F_RUN;
		end
		else begin
			fkind <= K_BERR; fready <= 1; fw <= bank_w;
			if (bank_w == 5'd0) f_assert(K_BERR); else fst <= F_RUN;
		end
	end
endtask

task f_assert;                 // end the cycle (visible at the next falling edge)
	input [1:0] k;
	begin
		case (k)
			K_D16:   dsack1_n <= 0;
			K_D32:   begin dsack1_n <= 0; dsack0_n <= 0; end
			K_BERR:  berr_n <= 0;
			default: avec_n <= 0;
		endcase
		fst <= F_HOLD;
	end
endtask


task finish_berr;
	begin berr_n <= 0; st <= S_HOLD; end
endtask

always @(posedge clk) begin
	dev_stb    <= 0;
	iack_req   <= 0;
	cp_req     <= 0;
	cycle_done <= 0;
	credit     <= 4'd0;

	if (reset) begin
		st <= S_IDLE;
		dsack0_n <= 1; dsack1_n <= 1; berr_n <= 1; avec_n <= 1; ciin_n <= 1;
		ram_req_q <= 0; dev_cs <= 0; dev_vme <= 0;
		fmode <= fmode_in;
		fst <= F_IDLE; wb_valid <= 0; wb_inflight <= 0; rd_inflight <= 0; rb_valid <= 0;
		ym_seen <= 0; acia_seen <= 0;
	end
	else begin
	// the mode changes only between cycles, with no write in flight
	if (st == S_IDLE && fst == F_IDLE && !as_act && !wb_valid && !ram_req_q && fmode != fmode_in) begin
		fmode    <= fmode_in;
		rb_valid <= 0;
	end

	if (!fmode) case (st)
	S_IDLE:
		// writes start once DS shows the data is on the bus
		if (as_act && (rw || !ds_n)) begin
			tmo <= 0;
			if (cpu_space) begin
				if (la[19:16] == 4'hF) begin
					iack_req   <= 1;
					iack_level <= la[3:1];
					st         <= S_IACK;
				end
				else if (la[19:16] == 4'h2) begin
					cp_req   <= 1;
					cp_we    <= !rw;
					cp_id    <= la[15:13];
					cp_off   <= la[4:0];
					cp_siz   <= siz;
					cp_wdata <= d_o;
					st       <= S_CP;
				end
				else finish_berr;          // breakpoint, MMU access level
			end
			else if (is_prot && !is_super) finish_berr;
			else if (is_vec && !rw) finish_berr;   // SysMem_*put: the reset vectors are ROM
			else if (is_vec && rw && ram_tos) begin
				d_i      <= la[2] ? 32'h00E00000 : 32'h00008000;
				dsack0_n <= 0;
				dsack1_n <= 0;
				st       <= S_HOLD;
			end
			else if ((is_vec && rw) || is_ram || is_fast || ((is_rom || is_cart) && rw)) begin
				ram_req_q   <= 1;
				ram_we_q    <= !rw;
				ram_addr_q  <= mem_addr(xa, la, rw);
				ram_be_q    <= be32;
				ram_wdata <= d_o;
				st        <= S_RAM;
			end
			else if (vme_ram) begin
				ram_req_q   <= 1;
				ram_we_q    <= !rw;
				ram_addr_q  <= {5'd0, vme_mir ? 3'b101 : la[23:21], la[20:2]};
				ram_be_q    <= be32;
				ram_wdata <= d_o;
				ciin_n    <= 0;
				st        <= S_RAM;
			end
			else if (is_ide || is_io || vme_reg) begin
				dev_cs   <= 1;
				dev_stb  <= 1;
				dev_vme  <= vme_reg;
				dev_we   <= !rw;
				dev_addr <= la[23:1];
				dev_uds  <= !la[0];
				dev_lds  <= la[0] || (nbytes != 3'd1);
				dev_din  <= d_o[31:16];
				ciin_n   <= 0;                    // I/O is never cached
				st       <= S_DEV;
			end
			else finish_berr;
		end

	S_RAM:
		if (ram_ack) begin
			ram_req_q  <= 0;
			d_i      <= ram_rdata;
			dsack0_n <= 0;
			dsack1_n <= 0;
			st       <= S_HOLD;
		end

	S_DEV: begin
		tmo <= tmo + 1'd1;
		if (dev_berr || tmo == 10'h3FF) begin
			dev_cs <= 0;
			finish_berr;
		end
		else if (dev_ack) begin
			dev_cs   <= 0;
			d_i      <= {dev_dout, dev_dout};
			dsack1_n <= 0;
			st       <= S_HOLD;
		end
	end

	S_IACK:
		if (iack_done) begin
			if (iack_spur) berr_n <= 0;
			else if (iack_avec) avec_n <= 0;
			else begin
				d_i <= {4{iack_vector}};
				dsack0_n <= 0;
				dsack1_n <= 0;
			end
			st <= S_HOLD;
		end

	S_CP:
		if (cp_ack) begin
			if (cp_berr) finish_berr;
			else begin
				d_i      <= cp_rdata;
				dsack1_n <= 0;
				// operand, instruction address, operand address: 32-bit port
				if (la[4:0] == 5'h10 || la[4:0] == 5'h18 || la[4:0] == 5'h1C) dsack0_n <= 0;
				st <= S_HOLD;
			end
		end

	S_HOLD:
		if (!as_act) begin
			dsack0_n <= 1; dsack1_n <= 1; berr_n <= 1; avec_n <= 1; ciin_n <= 1;
			cycle_done <= 1;
			st <= S_IDLE;
		end

	default: st <= S_IDLE;
	endcase

	else begin
		//------------------------------------------------ Falcon mode
		if (fst == F_RUN && fk != 5'd31) fk <= fk + {4'd0, cpu_ce};

		// the posted write goes to memory as soon as the port is free
		if (wb_valid && !wb_inflight && !rd_inflight && !ram_req_q) begin
			ram_req_q   <= 1;
			ram_we_q    <= 1;
			ram_addr_q  <= wb_addr;
			ram_be_q    <= wb_be;
			ram_wdata <= wb_data;
			wb_inflight <= 1;
		end
		if (ram_ack && wb_inflight) begin
			ram_req_q <= 0; wb_inflight <= 0; wb_valid <= 0;
		end

		case (fst)
		F_IDLE:
			if (as_act) begin
				// a new cycle: Hatari's internal time first (idle clocks), then
				// its length from S0's position after them
				if (g_dlt != 11'd0 || gA != 11'd0) fst <= F_GOV;
				else f_start;
			end

		F_GOV:
			if (gA == 11'd0) f_start;

		F_RUN: begin
			case (fjob)
				J_RD:
					if (!rd_inflight && !ram_req_q && !wb_valid) begin
						ram_req_q   <= 1;
						ram_we_q    <= 0;
						ram_addr_q  <= maddr_rd;
						ram_be_q    <= 4'b1111;
						rd_inflight <= 1;
					end
					else if (ram_ack && rd_inflight) begin
						ram_req_q     <= 0;
						rd_inflight <= 0;
						rb_valid    <= 1;
						rb_tag      <= maddr_rd[28:3];
						rb_data     <= ram_rdata64;
						d_i         <= (fkind == K_D32) ? long64(ram_rdata64, maddr_rd[2]) :
						               {2{word64(ram_rdata64, {maddr_rd[2], la[1]})}};
						fready      <= 1;
						fjob        <= J_NONE;
					end
				J_WR:
					if (!wb_valid) begin
						wb_valid <= 1; wb_addr <= {xa, la[23:2]};
						wb_be    <= (fkind == K_D32) ? be32 : p16_be;    // MEGA65: Fast RAM: 32-bit port
						wb_data  <= (fkind == K_D32) ? d_o : p16_wd;
						if (rb_tag == {xa, la[23:3]}) rb_valid <= 0;
						fready <= 1;
						fjob   <= J_NONE;
					end
				J_DEVW:
					if (!wb_valid) begin
						dev_cs  <= 1;
						dev_stb <= 1;
						tmo     <= 0;
						fjob    <= J_DEV;
					end
				J_DEV: begin
					tmo <= tmo + 1'd1;
					if (dev_berr || tmo == 10'h3FF) begin
						dev_cs <= 0;
						fkind  <= K_BERR;
						fready <= 1;
						fjob   <= J_NONE;
					end
					else if (dev_ack) begin
						dev_cs <= 0;
						d_i    <= {dev_dout, dev_dout};
						fready <= 1;
						fjob   <= J_NONE;
					end
				end
				J_IACK:
					if (iack_done) begin
						if (iack_spur) begin fkind <= K_BERR; fw <= 5'd0; end
						else if (iack_avec) begin fkind <= K_AVEC; fw <= 5'd7 + {1'b0, esync(ft0)}; end
						else begin
							d_i   <= {4{iack_vector}};
							fkind <= K_D32;
							fw    <= iack_mfp ? 5'd9 : 5'd0;
						end
						fplan  <= 1;
						fready <= 1;
						fjob   <= J_NONE;
					end
				J_CP:
					if (cp_ack) begin
						if (cp_berr) fkind <= K_BERR;
						else begin
							d_i <= cp_rdata;
							// operand, instruction address, operand address: 32-bit port
							fkind <= (la[4:0] == 5'h10 || la[4:0] == 5'h18 || la[4:0] == 5'h1C) ? K_D32 : K_D16;
						end
						fready <= 1;
						fjob   <= J_NONE;
					end
				default: ;
			endcase
			// DSACK (BERR, AVEC) for the falling edge after rising edge fw+1;
			// fk > fw: wait states that could not be avoided
			if (fready && fplan && fk >= fw) begin
				f_assert(fkind);
				credit <= (fk - fw > 5'd15) ? 4'd15 : fk[3:0] - fw[3:0];
			end
		end

		F_HOLD:
			if (!as_act) begin
				dsack0_n <= 1; dsack1_n <= 1; berr_n <= 1; avec_n <= 1; ciin_n <= 1;
				cycle_done <= 1;
				fst <= F_IDLE;
			end

		endcase

		// a DMA write to the buffered word, or to the word being loaded into
		// the buffer this clock (its data was read before the write; upstream 56fd12c)
		if (buf_flush || (snoop_we && (snoop_addr[28:3] == rb_tag ||
		                               (rd_inflight && ram_ack && snoop_addr[28:3] == maddr_rd[28:3]))))
			rb_valid <= 0;
		// a new instruction: its first YM/ACIA access waits again (an access
		// seen on the same clock belongs to the previous instruction)
		if (inst) begin ym_seen <= 0; acia_seen <= 0; end
	end
	end
end

// $FF8606 bit 4 selects the DMA sector count at $FF8604 (FDC_DMA.Mode,
// fdc.c): the CPU is the only writer of the mode register
always @(posedge clk)
	if (reset) fdc_mode4 <= 0;
	else if (as_act && !rw && lo && la[23:1] == 23'h7FC303 && cov_odd) fdc_mode4 <= d_o[20];

`ifdef BUS_STATS
// MegaST simulation only: clocks of turbo RAM cycles (reads/writes): AS seen -> memory ack,
// AS seen -> AS released, start -> start of the next RAM cycle; printed and cleared every 65536 RAM cycles
reg [31:0] bs_n, bs_rd, bs_wr, bs_req, bs_hold, bs_gap, bs_c, bs_g;
reg        bs_in, bs_we;
initial begin bs_n = 0; bs_rd = 0; bs_wr = 0; bs_req = 0; bs_hold = 0; bs_gap = 0; bs_c = 0; bs_g = 0; bs_in = 0; end
reg [31:0] bs_tot = 0, bs_clk = 0;
always @(posedge clk) begin
	bs_clk <= bs_clk + 1;
	if (!fmode && bs_tot >= 32'd1100000 && bs_tot < 32'd1100008)
		$display("BUSCLK %0d as_n %b ds_n %b rw %b a %06x st %0d ram_req_q %b ram_ack %b dsack %b%b",
			bs_clk, as_n, ds_n, rw, la, st, ram_req_q, ram_ack, dsack1_n, dsack0_n);
end
always @(posedge clk) if (!fmode) begin
	bs_g <= bs_g + 1;
	if (st == S_IDLE && as_act && (rw || !ds_n) && st != S_RAM) bs_c <= 1;
	else bs_c <= bs_c + 1;
	if (st == S_IDLE && as_act && (rw || !ds_n) &&
	    ((is_vec && rw) || is_ram || is_fast || ((is_rom || is_cart) && rw))) begin
		bs_in <= 1; bs_we <= !rw; bs_gap <= bs_gap + bs_g; bs_g <= 0; bs_tot <= bs_tot + 1;
		if (rw) bs_rd <= bs_rd + 1; else bs_wr <= bs_wr + 1;
	end
	if (st == S_RAM && ram_ack) bs_req <= bs_req + bs_c;
	if (bs_in && st == S_HOLD && !as_act) begin
		bs_in <= 0; bs_n <= bs_n + 1; bs_hold <= bs_hold + bs_c;
		if (bs_n[15:0] == 16'hFFFF)
			$display("BUS turbo RAM: %0d reads %0d writes, per cycle: AS->ack %0d.%02d, AS->AS off %0d.%02d, start->next start %0d.%02d clocks",
				bs_rd, bs_wr, bs_req / bs_n, (bs_req % bs_n) * 100 / bs_n, bs_hold / bs_n, (bs_hold % bs_n) * 100 / bs_n,
				bs_gap / bs_n, (bs_gap % bs_n) * 100 / bs_n);
		if (bs_n[15:0] == 16'hFFFF) begin
			bs_n <= 0; bs_rd <= 0; bs_wr <= 0; bs_req <= 0; bs_hold <= 0; bs_gap <= 0;
		end
	end
end
`endif

endmodule
