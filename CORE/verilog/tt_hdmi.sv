// tt_hdmi.sv - TT high (1280x960 mono) of the TT030 on HDMI, 1:1
//
// TT high comes out of the Videl at one pixel a clk_32 clock, 1440 clocks a line and 1000 lines:
// about 22 Hz (falcon_videl.sv; a real TT runs 95 MHz at 71 Hz). Through the HDMI scaler that
// would be a 22 Hz picture scaled down to 720 or 576 lines. Instead this module writes it into the
// 1280x1024 1 bpp frame buffer of the Viking card (M2M digital_pipeline.vhd, 80 words a line,
// leftmost pixel in bit 15, 1 = white), 960 lines in the middle (32 black lines above and below),
// and asks for the SXGA mode (main.vhd viking_hdmi_o), which shows the buffer 1:1 at 60 Hz.
//
// TT high is recognised from the picture itself, so the Falcon RTL needs no change: while en
// (the TT030 is selected), two frames in a row with 960 lines of exactly 1280 pixels set active.
// Any other frame clears it at once, and the scaler's picture is shown again.
//
// Pixels: white when the red channel's top bit is set (the Videl outputs TT high as black and
// white, with the palette's inversion already applied). The border lines are cleared in every
// vertical blank (5120 words, the blank has 40 lines of 1440 clocks).
//
// All in clk (clk_32). The frame buffer's write port runs on clk_96, which is phase aligned to
// clk_32 (3:1): a write held for one clk_32 clock is written three times, with the same data.
//
// MEGA65 port done by Chris Freeman in 2026 and licensed under GPL v3

module tt_hdmi (
	input             clk,
	input             en,             // the TT030 runs
	input             ce,             // pixel clock enable (ce_pix)
	input             white,          // the pixel is white (r[7])
	input             hblank,
	input             vblank,

	output reg        active = 1'b0,  // TT high is shown: HDMI in the SXGA mode from the buffer
	output reg        fb_we = 1'b0,
	output reg [16:0] fb_addr = 17'd0,
	output reg [15:0] fb_data = 16'd0
);

localparam W = 1280, H = 960, TOP = 32;   // TOP lines above the picture in the 1024 line buffer
localparam WPL = 80;                      // words a line

reg        de_d = 1'b0, vb_d = 1'b0;
reg [10:0] x = 11'd0;                     // pixel in the line
reg [10:0] y = 11'd0;                     // line in the frame
reg [16:0] base = TOP * WPL;              // first word of the line
reg [14:0] sr = 15'd0;
reg        bad = 1'b0;                    // a line of this frame was not 1280 pixels wide
reg  [1:0] ok = 2'd0;                     // frames in a row that were TT high
reg        clr = 1'b0;
reg [12:0] clr_n = 13'd0;                 // border word being cleared, 0..5119

wire de = !hblank && !vblank;

always @(posedge clk) begin
	fb_we <= 1'b0;
	if (!en) begin
		active <= 1'b0;
		ok     <= 2'd0;
	end

	if (ce) begin
		de_d <= de;
		vb_d <= vblank;
		if (de) begin
			sr <= {sr[13:0], white};
			x  <= x + 11'd1;
			if (x[3:0] == 4'd15 && x < W && y < H && en) begin
				fb_we   <= 1'b1;
				fb_addr <= base + x[10:4];
				fb_data <= {sr, white};
			end
		end else if (de_d) begin         // end of a line
			if (x != W) bad <= 1'b1;
			x    <= 11'd0;
			y    <= y + 11'd1;
			base <= base + WPL;
		end
		if (vblank && !vb_d) begin       // end of a frame
			if (!bad && y == H && en) begin
				if (ok != 2'd2) ok <= ok + 2'd1;
				if (ok == 2'd2 || ok == 2'd1) active <= 1'b1;
			end else begin
				ok     <= 2'd0;
				active <= 1'b0;
			end
			bad   <= 1'b0;
			x     <= 11'd0;
			y     <= 11'd0;
			base  <= TOP * WPL;
			clr   <= 1'b1;
			clr_n <= 13'd0;
		end
	end

	// the border lines, during the vertical blank (no pixels then)
	if (clr && vblank && en && !(ce && de)) begin
		fb_we   <= 1'b1;
		fb_addr <= clr_n < TOP * WPL ? {4'd0, clr_n} : 17'(clr_n) - 17'(TOP * WPL) + 17'((TOP + H) * WPL);
		fb_data <= 16'd0;
		clr_n   <= clr_n + 13'd1;
		if (clr_n == 2 * TOP * WPL - 1) clr <= 1'b0;
	end
	if (!vblank) clr <= 1'b0;
end

endmodule
