----------------------------------------------------------------------------------
-- Atari ST/STe for MEGA65 (MegaST)
--
-- Wrapper for the MiSTer core that runs exclusively in the core's clock domanin
--
-- MiSTer2MEGA65 done by sy2002 and MJoergen in 2022 and licensed under GPL v3
-- This machine is based on AtariST_MiSTer
-- MEGA65 port done by Chris Freeman in 2026 and licensed under GPL v3
----------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.video_modes_pkg.all;
use work.globals.all;

entity main is
   generic (
      G_VDNUM                 : natural;                    -- amount of virtual drives
      G_BRAM_MEM              : natural := 0                -- 1: ST RAM/TOS in block RAM (MEGA65 R3/R3A, 512 KB)
   );
   port (
      clk_main_i              : in  std_logic;              -- 32.083 MHz
      clk_sdram_i             : in  std_logic;              -- 96.25 MHz, phase aligned to clk_main_i
      clk_ikbd_i              : in  std_logic;              --  2.005 MHz, phase aligned to clk_main_i
      clk_fpu_i               : in  std_logic;              -- 80.208 MHz, phase aligned: Falcon FPU's RISC-V
      reset_soft_i            : in  std_logic;
      reset_hard_i            : in  std_logic;
      eject_i                 : in  std_logic;              -- the firmware restarts and forgets the mounted images
      pause_i                 : in  std_logic;
      init_i                  : in  std_logic;              -- clocks not stable, yet (power on reset)

      -- MiSTer core main clock speed:
      -- Make sure you pass very exact numbers here, because they are used for avoiding clock drift at derived clocks
      clk_main_speed_i        : in  natural;

      -- Atari ST configuration
      st_mem_i                : in  std_logic_vector(2 downto 0);  -- 0=512K, 1=1M, 2=2M, 3=4M, 4=8M, 5=14M
      st_ste_i                : in  std_logic;
      st_mste_i               : in  std_logic;
      st_blitter_i            : in  std_logic;
      st_mono_i               : in  std_logic;
      st_mono60_i             : in  std_logic;              -- monochrome monitor: 60 Hz instead of 71 Hz
      st_full_border_i        : in  std_logic;              -- show the full borders (overscan)
      st_psg_stereo_i         : in  std_logic;
      st_fdc_wp_i             : in  std_logic_vector(1 downto 0);
      st_fd_swap_i            : in  std_logic;              -- swap floppy drives A: and B:
      st_crop_i               : in  std_logic;              -- only the graphics area is visible (no border)
      st_real_floppy_i        : in  std_logic;              -- drive A: is the internal floppy drive
      st_fdc_retry_i          : in  std_logic;              -- internal drive: repeat failed sector reads
      st_joy_swap_i           : in  std_logic;              -- mouse in MEGA65 port 2, joystick in port 1
      st_viking_i             : in  std_logic;
      st_ste_pads_i           : in  std_logic;
      st_mouse1351_i          : in  std_logic;              -- mouse type: Commodore 1351
      st_amigamouse_i         : in  std_logic;              -- mouse type: Amiga
      st_pmod_i               : in  std_logic;              -- serial port, MIDI and printer port on the PMODs
      st_cubase_i             : in  std_logic;              -- Cubase 2/3 dongle in the cartridge port
      st_kbd_print_i          : in  std_logic;              -- keyboard: symbols as printed on the MEGA65 keys
      st_kbd_uk_i             : in  std_logic;              -- ... for a UK TOS (else US)
      st_kbd_kpb_i            : in  std_logic;              -- keyboard: 7 8 9 U I O J K L M are a keypad block (issue #39)
      falcon_i                : in  std_logic;              -- the Falcon030 runs instead of the ST (R4-R6 only)
      falcon_monitor_i        : in  std_logic_vector(1 downto 0);  -- Falcon monitor: 00 mono, 01 RGB, 10 VGA, 11 TV
      falcon_tt_i             : in  std_logic;              -- the TT030 instead of the Falcon030 (with falcon_i)
      falcon_turbo_i          : in  std_logic;              -- Falcon CPU at 32 MHz
      falcon_4mb_i            : in  std_logic;              -- Falcon ST-RAM 4 MB instead of 14 MB
      falcon_fast_i           : in  std_logic;              -- Falcon Fast RAM (TT-RAM) 48 MB at $01000000
      falcon_scsi_i           : in  std_logic;              -- Falcon hard disks 0/1 on SCSI ID 0/1, not IDE
      -- Falcon NVRAM buffer (mega65.vhd, port B; see falcon_m65.sv)
      falcon_nvb_addr_o       : out std_logic_vector(5 downto 0);
      falcon_nvb_din_o        : out std_logic_vector(7 downto 0);
      falcon_nvb_we_o         : out std_logic;
      falcon_nvb_dout_i       : in  std_logic_vector(7 downto 0);

      -- MEGA65 real time clock (M2M format), used by the Mega ST RTC (rp5c15_m65.sv)
      rtc_i                   : in  std_logic_vector(64 downto 0);

      -- TOS loader
      dio_addr_i              : in  std_logic_vector(23 downto 1);
      dio_data_i              : in  std_logic_vector(15 downto 0);
      dio_strobe_i            : in  std_logic;
      dio_strobe_ack_o        : out std_logic;
      tos192k_i               : in  std_logic;
      cart_loaded_i           : in  std_logic;
      cart_loading_i          : in  std_logic;              -- keep the ST in reset while a cartridge is loaded
      tos_loading_i           : in  std_logic;              -- keep the ST in reset while a TOS (menu) is loaded

      -- Floppy drives (MiSTer "SD" interface of fdc1772.sv)
      -- Floppy drives (0, 1) and hard disks (2, 3): MiSTer "SD" interface of fdc1772.sv and acsi_ctrl.sv
      img_mounted_i           : in  std_logic_vector(3 downto 0);
      img_readonly_i          : in  std_logic;
      img_size_i              : in  std_logic_vector(31 downto 0);
      sd_lba_o                : out std_logic_vector(4 * 32 - 1 downto 0);   -- drive i: bits 32*i+31 .. 32*i
      sd_rd_o                 : out std_logic_vector(3 downto 0);
      sd_wr_o                 : out std_logic_vector(3 downto 0);
      sd_ack_i                : in  std_logic_vector(3 downto 0);
      sd_buff_addr_i          : in  std_logic_vector(7 downto 0);
      sd_buff_dout_i          : in  std_logic_vector(15 downto 0);
      sd_buff_din_o           : out std_logic_vector(4 * 16 - 1 downto 0);   -- drive i: bits 16*i+15 .. 16*i
      sd_buff_wr_i            : in  std_logic;
      floppy_led_o            : out std_logic;
      hd_led_o                : out std_logic;

      -- internal floppy drive (st_real_floppy_i), all active high, see floppy/m65_floppy_port.vhd
      rfd_sel_a_o             : out std_logic;
      rfd_motor_o             : out std_logic;
      rfd_side_o              : out std_logic;
      rfd_dir_in_o            : out std_logic;
      rfd_step_o              : out std_logic;
      rfd_wgate_o             : out std_logic;
      rfd_wdata_o             : out std_logic;
      rfd_rdata_i             : in  std_logic;
      rfd_index_i             : in  std_logic;
      rfd_track0_i            : in  std_logic;
      rfd_wprot_i             : in  std_logic;

      -- Video output
      video_ce_o              : out std_logic;
      video_ce_ovl_o          : out std_logic;
      video_red_o             : out std_logic_vector(7 downto 0);
      video_green_o           : out std_logic_vector(7 downto 0);
      video_blue_o            : out std_logic_vector(7 downto 0);
      video_vs_o              : out std_logic;
      video_hs_o              : out std_logic;
      video_hblank_o          : out std_logic;
      video_vblank_o          : out std_logic;
      video_fl_o              : out std_logic;              -- field of an interlaced picture (HDMI scaler weaves the fields)
      video_31khz_o           : out std_logic;              -- 71 Hz monochrome mode or Viking: no scandoubler
      viking_hdmi_o           : out std_logic;              -- Viking picture shown: HDMI 1280x1024 from the frame buffer
      viking_fb_we_o          : out std_logic;              -- clk_sdram_i: Viking pixels into the HDMI frame buffer
      viking_fb_addr_o        : out std_logic_vector(16 downto 0);
      viking_fb_data_o        : out std_logic_vector(15 downto 0);

      -- Audio output (Signed PCM)
      audio_left_o            : out signed(15 downto 0);
      audio_right_o           : out signed(15 downto 0);

      -- M2M Keyboard interface
      kb_key_num_i            : in  integer range 0 to 79;    -- cycles through all MEGA65 keys
      kb_key_pressed_n_i      : in  std_logic;                -- low active: debounced feedback: is kb_key_num_i pressed right now?

      -- MEGA65 joysticks and paddles/mouse/potentiometers
      joy_1_up_n_i            : in  std_logic;
      joy_1_down_n_i          : in  std_logic;
      joy_1_left_n_i          : in  std_logic;
      joy_1_right_n_i         : in  std_logic;
      joy_1_fire_n_i          : in  std_logic;

      joy_2_up_n_i            : in  std_logic;
      joy_2_down_n_i          : in  std_logic;
      joy_2_left_n_i          : in  std_logic;
      joy_2_right_n_i         : in  std_logic;
      joy_2_fire_n_i          : in  std_logic;

      pot1_x_i                : in  std_logic_vector(7 downto 0);
      pot1_y_i                : in  std_logic_vector(7 downto 0);
      pot2_x_i                : in  std_logic_vector(7 downto 0);
      pot2_y_i                : in  std_logic_vector(7 downto 0);

      -- PMOD pins (synchronized inputs, outputs, output enables): 0..3 = PMOD1 lo, 4..7 = PMOD1 hi,
      -- 8..11 = PMOD2 lo, 12..15 = PMOD2 hi. See README.md for the pin assignment.
      pmod_in_i               : in  std_logic_vector(15 downto 0);
      pmod_out_o              : out std_logic_vector(15 downto 0);
      pmod_oe_o               : out std_logic_vector(15 downto 0);

      -- SDRAM (MEGA65 R4/R5/R6)
      sdram_clk_o             : out   std_logic;
      sdram_cke_o             : out   std_logic;
      sdram_ras_n_o           : out   std_logic;
      sdram_cas_n_o           : out   std_logic;
      sdram_we_n_o            : out   std_logic;
      sdram_cs_n_o            : out   std_logic;
      sdram_ba_o              : out   std_logic_vector(1 downto 0);
      sdram_a_o               : out   std_logic_vector(12 downto 0);
      sdram_dqml_o            : out   std_logic;
      sdram_dqmh_o            : out   std_logic;
      sdram_dq_io             : inout std_logic_vector(15 downto 0);

      -- debugging (JTAG probe in mega65.vhd)
      dbg_st_matrix_o         : out std_logic_vector(119 downto 0);  -- ST keyboard matrix (low active)
      dbg_kbd_bytes_o         : out std_logic_vector(31 downto 0);   -- last 4 bytes the CPU read from the keyboard ACIA
      dbg_fdc_idx_i           : in  std_logic_vector(7 downto 0);    -- real floppy controller: command log entry
      dbg_fdc_entry_o         : out std_logic_vector(55 downto 0);   -- (see wd1772_m65.v)
      dbg_fdc_count_o         : out std_logic_vector(15 downto 0);   -- commands logged so far
      dbg_falcon_o            : out std_logic_vector(159 downto 0)   -- Falcon CPU/DSP state (falcon_system.sv)
   );
end entity main;

architecture synthesis of main is

component atarist_m65 is
   generic (
      BRAM_MEM        : natural := 0
   );
   port (
      clk_32          : in    std_logic;
      clk_96          : in    std_logic;
      clk_2           : in    std_logic;
      init            : in    std_logic;
      reset_in        : in    std_logic;

      cfg_mem         : in    std_logic_vector(2 downto 0);
      cfg_ste         : in    std_logic;
      cfg_mste        : in    std_logic;
      cfg_blitter     : in    std_logic;
      cfg_mono        : in    std_logic;
      cfg_psg_stereo  : in    std_logic;
      cfg_narrow_brd  : in    std_logic;
      cfg_mde60       : in    std_logic;
      cfg_fdc_wp      : in    std_logic_vector(1 downto 0);
      cfg_viking      : in    std_logic;
      cfg_ste_pads    : in    std_logic;
      cfg_cubase      : in    std_logic;
      cfg_crop        : in    std_logic;
      cfg_real_floppy : in    std_logic;
      cfg_fdc_retry   : in    std_logic;
      rtc             : in    std_logic_vector(64 downto 0);

      dio_download    : in    std_logic;
      dio_addr        : in    std_logic_vector(23 downto 1);
      dio_data        : in    std_logic_vector(15 downto 0);
      dio_strobe      : in    std_logic;
      dio_strobe_ack  : out   std_logic;
      tos192k_in      : in    std_logic;
      cart_loaded     : in    std_logic;

      img_mounted     : in    std_logic_vector(1 downto 0);
      img_readonly    : in    std_logic;
      img_size        : in    std_logic_vector(31 downto 0);
      sd_lba          : out   std_logic_vector(31 downto 0);
      sd_rd           : out   std_logic_vector(1 downto 0);
      sd_wr           : out   std_logic_vector(1 downto 0);
      sd_ack          : in    std_logic;
      sd_buff_addr    : in    std_logic_vector(7 downto 0);
      sd_buff_dout    : in    std_logic_vector(15 downto 0);
      sd_buff_din     : out   std_logic_vector(15 downto 0);
      sd_buff_wr      : in    std_logic;

      hd_img_mounted  : in    std_logic_vector(1 downto 0);
      hd_sd_lba       : out   std_logic_vector(31 downto 0);
      hd_sd_rd        : out   std_logic_vector(1 downto 0);
      hd_sd_wr        : out   std_logic_vector(1 downto 0);
      hd_sd_ack       : in    std_logic_vector(1 downto 0);
      hd_sd_buff_din  : out   std_logic_vector(15 downto 0);

      kbd_matrix      : in    std_logic_vector(119 downto 0);
      joy_mouse       : in    std_logic_vector(5 downto 0);
      joy_stick       : in    std_logic_vector(4 downto 0);
      ste_pad0        : in    std_logic_vector(20 downto 0);
      ste_pad1        : in    std_logic_vector(20 downto 0);
      ps2_mouse       : in    std_logic_vector(24 downto 0);

      uart_rxd        : in    std_logic;
      uart_txd        : out   std_logic;
      uart_cts        : in    std_logic;
      uart_rts        : out   std_logic;
      uart_dtr        : out   std_logic;
      midi_rxd        : in    std_logic;
      midi_txd        : out   std_logic;
      par_din         : in    std_logic_vector(7 downto 0);
      par_dout        : out   std_logic_vector(7 downto 0);
      par_dout_en     : out   std_logic;
      par_strobe      : out   std_logic;
      par_busy        : in    std_logic;

      video_r         : out   std_logic_vector(7 downto 0);
      video_g         : out   std_logic_vector(7 downto 0);
      video_b         : out   std_logic_vector(7 downto 0);
      video_hs        : out   std_logic;
      video_vs        : out   std_logic;
      video_hblank    : out   std_logic;
      video_vblank    : out   std_logic;
      video_ce        : out   std_logic;
      video_31khz     : out   std_logic;
      viking_hdmi     : out   std_logic;
      viking_fb_we    : out   std_logic;
      viking_fb_addr  : out   std_logic_vector(16 downto 0);
      viking_fb_data  : out   std_logic_vector(15 downto 0);

      audio_l         : out   std_logic_vector(15 downto 0);
      audio_r         : out   std_logic_vector(15 downto 0);

      floppy_led      : out   std_logic;
      hd_led          : out   std_logic;
      rfd_sel_a       : out   std_logic;
      rfd_motor       : out   std_logic;
      rfd_side        : out   std_logic;
      rfd_dir_in      : out   std_logic;
      rfd_step        : out   std_logic;
      rfd_wgate       : out   std_logic;
      rfd_wdata       : out   std_logic;
      rfd_rdata       : in    std_logic;
      rfd_index       : in    std_logic;
      rfd_track0      : in    std_logic;
      rfd_wprot       : in    std_logic;

      sdram_clk       : out   std_logic;
      sdram_cke       : out   std_logic;
      sdram_ras_n     : out   std_logic;
      sdram_cas_n     : out   std_logic;
      sdram_we_n      : out   std_logic;
      sdram_cs_n      : out   std_logic;
      sdram_ba        : out   std_logic_vector(1 downto 0);
      sdram_a         : out   std_logic_vector(12 downto 0);
      sdram_dqml      : out   std_logic;
      sdram_dqmh      : out   std_logic;
      sdram_dq        : inout std_logic_vector(15 downto 0);
      sdram_ext_en    : in    std_logic;
      sdram_ext_cmd   : in    std_logic_vector(3 downto 0);
      sdram_ext_a     : in    std_logic_vector(12 downto 0);
      sdram_ext_ba    : in    std_logic_vector(1 downto 0);
      sdram_ext_dqm   : in    std_logic_vector(1 downto 0);
      sdram_ext_dout  : in    std_logic_vector(15 downto 0);
      sdram_ext_doe   : in    std_logic;
      sdram_ext_din   : out   std_logic_vector(15 downto 0);
      sdram_ext_ready : out   std_logic;
      dbg_kbd_bytes   : out   std_logic_vector(31 downto 0);
      dbg_fdc_idx     : in    std_logic_vector(7 downto 0);
      dbg_fdc_entry   : out   std_logic_vector(55 downto 0);
      dbg_fdc_count   : out   std_logic_vector(15 downto 0)
   );
end component atarist_m65;

component falcon_m65 is
   generic (
      CLK_HZ          : natural := 32083333
   );
   port (
      clk_32          : in    std_logic;
      clk_96          : in    std_logic;
      clk_fpu         : in    std_logic;
      reset           : in    std_logic;
      cold_reset      : in    std_logic;
      por             : in    std_logic;
      ram_mb          : in    std_logic_vector(3 downto 0);
      fast_n          : in    std_logic_vector(1 downto 0);
      monitor         : in    std_logic_vector(1 downto 0);
      cpu_turbo       : in    std_logic;
      tos_lang        : in    std_logic_vector(7 downto 0);
      hd_scsi         : in    std_logic;
      tt_mode         : in    std_logic;
      dio_addr        : in    std_logic_vector(23 downto 1);
      dio_data        : in    std_logic_vector(15 downto 0);
      dio_strobe      : in    std_logic;
      dio_strobe_ack  : out   std_logic;
      cart_loaded     : in    std_logic;
      nvb_addr        : out   std_logic_vector(5 downto 0);
      nvb_din         : out   std_logic_vector(7 downto 0);
      nvb_we          : out   std_logic;
      nvb_dout        : in    std_logic_vector(7 downto 0);
      kbd_matrix_n    : in    std_logic_vector(119 downto 0);
      ps2_mouse       : in    std_logic_vector(24 downto 0);
      joy0            : in    std_logic_vector(31 downto 0);
      joy1            : in    std_logic_vector(31 downto 0);
      pad0            : in    std_logic_vector(31 downto 0);
      pad1            : in    std_logic_vector(31 downto 0);
      ana0            : in    std_logic_vector(15 downto 0);
      ana1            : in    std_logic_vector(15 downto 0);
      rtc             : in    std_logic_vector(64 downto 0);
      img_mounted     : in    std_logic_vector(3 downto 0);
      img_readonly    : in    std_logic;
      img_size        : in    std_logic_vector(31 downto 0);
      sd_lba          : out   std_logic_vector(127 downto 0);
      sd_rd           : out   std_logic_vector(3 downto 0);
      sd_wr           : out   std_logic_vector(3 downto 0);
      sd_ack          : in    std_logic_vector(3 downto 0);
      sd_buff_addr    : in    std_logic_vector(7 downto 0);
      sd_buff_dout    : in    std_logic_vector(15 downto 0);
      sd_buff_din     : out   std_logic_vector(63 downto 0);
      sd_buff_wr      : in    std_logic;
      r               : out   std_logic_vector(7 downto 0);
      g               : out   std_logic_vector(7 downto 0);
      b               : out   std_logic_vector(7 downto 0);
      hsync           : out   std_logic;
      vsync           : out   std_logic;
      hblank          : out   std_logic;
      vblank          : out   std_logic;
      ce_pix          : out   std_logic;
      ilace_fl        : out   std_logic;
      audio_l         : out   std_logic_vector(15 downto 0);
      audio_r         : out   std_logic_vector(15 downto 0);
      fdd_led         : out   std_logic;
      real_fd         : in    std_logic;
      fd_retry        : in    std_logic;
      rfd_sel_a       : out   std_logic;
      rfd_motor       : out   std_logic;
      rfd_side        : out   std_logic;
      rfd_dir_in      : out   std_logic;
      rfd_step        : out   std_logic;
      rfd_wgate       : out   std_logic;
      rfd_wdata       : out   std_logic;
      rfd_rdata       : in    std_logic;
      rfd_index       : in    std_logic;
      rfd_track0      : in    std_logic;
      rfd_wprot       : in    std_logic;
      midi_rx         : in    std_logic;
      midi_tx         : out   std_logic;
      ser_rx          : in    std_logic;
      ser_tx          : out   std_logic;
      hdd_led         : out   std_logic;
      dbg             : out   std_logic_vector(159 downto 0);
      sdram_start     : in    std_logic;
      sd_cmd_o        : out   std_logic_vector(3 downto 0);
      sd_addr_o       : out   std_logic_vector(12 downto 0);
      sd_ba_o         : out   std_logic_vector(1 downto 0);
      sd_dqm_o        : out   std_logic_vector(1 downto 0);
      sd_dout_o       : out   std_logic_vector(15 downto 0);
      sd_doe_o        : out   std_logic;
      sd_din_i        : in    std_logic_vector(15 downto 0)
   );
end component falcon_m65;

-- TT high (1280x960 mono) 1:1 on HDMI through the Viking card's frame buffer (tt_hdmi.sv)
component tt_hdmi is
   port (
      clk             : in    std_logic;
      en              : in    std_logic;
      ce              : in    std_logic;
      white           : in    std_logic;
      hblank          : in    std_logic;
      vblank          : in    std_logic;
      active          : out   std_logic;
      fb_we           : out   std_logic;
      fb_addr         : out   std_logic_vector(16 downto 0);
      fb_data         : out   std_logic_vector(15 downto 0)
   );
end component tt_hdmi;

signal reset_core     : std_logic;
signal reset_st       : std_logic;

-- ST side of the shared outputs (main.vhd selects the ST's or the Falcon's)
signal st_dio_ack     : std_logic;
signal st_dio_strobe  : std_logic := '0';
signal st_sd_lba      : std_logic_vector(127 downto 0);
signal st_sd_rd       : std_logic_vector(3 downto 0);
signal st_sd_wr       : std_logic_vector(3 downto 0);
signal st_sd_buff_din : std_logic_vector(63 downto 0);
signal st_floppy_led  : std_logic;
signal st_hd_led      : std_logic;
signal st_r, st_g, st_b : std_logic_vector(7 downto 0);
signal st_hs, st_vs, st_hblank, st_vblank, st_ce, st_31khz : std_logic;
signal st_viking_hdmi : std_logic;
signal st_vfb_we      : std_logic;                       -- the ST's Viking card into the HDMI frame buffer
signal st_vfb_addr    : std_logic_vector(16 downto 0);
signal st_vfb_data    : std_logic_vector(15 downto 0);
signal tt_hi_hdmi     : std_logic;                       -- TT high shown 1:1 (tt_hdmi.sv)
signal tt_fb_we       : std_logic;
signal tt_fb_addr     : std_logic_vector(16 downto 0);
signal tt_fb_data     : std_logic_vector(15 downto 0);

-- Falcon030 (falcon_m65.sv): runs while falcon_i is 1, the ST is held in reset then and the
-- Falcon's SDRAM controller drives the pin registers of sdram_m65.v
signal falcon         : std_logic := '0';                -- falcon_i, registered
signal f_dio_ack      : std_logic;
signal f_dio_strobe   : std_logic := '0';
signal f_sd_lba       : std_logic_vector(127 downto 0);
signal f_sd_rd        : std_logic_vector(3 downto 0);
signal f_sd_wr        : std_logic_vector(3 downto 0);
signal f_sd_buff_din  : std_logic_vector(63 downto 0);
signal f_fdd_led      : std_logic;
signal f_hdd_led      : std_logic;
signal f_r, f_g, f_b  : std_logic_vector(7 downto 0);
signal f_hs, f_vs, f_hblank, f_vblank, f_ce : std_logic;
signal f_ilace_fl     : std_logic;
signal f_audio_l      : std_logic_vector(15 downto 0);
signal f_audio_r      : std_logic_vector(15 downto 0);
signal f_reset        : std_logic;
signal f_cold_reset   : std_logic;
signal f_por          : std_logic;
signal f_sdram_start  : std_logic;
signal f_joy0         : std_logic_vector(31 downto 0);
signal f_joy1         : std_logic_vector(31 downto 0);
signal f_pad0         : std_logic_vector(31 downto 0);
signal f_ram_mb       : std_logic_vector(3 downto 0);
-- the internal floppy drive: the ST's or the Falcon's WD1772 (wd1772_m65.v)
signal st_rfd_sel_a, st_rfd_motor, st_rfd_side, st_rfd_dir_in, st_rfd_step, st_rfd_wgate, st_rfd_wdata : std_logic;
signal f_rfd_sel_a, f_rfd_motor, f_rfd_side, f_rfd_dir_in, f_rfd_step, f_rfd_wgate, f_rfd_wdata : std_logic := '0';
signal f_ana0         : std_logic_vector(15 downto 0);
signal f_ana1         : std_logic_vector(15 downto 0);
signal f_fast_n       : std_logic_vector(1 downto 0);
signal f_tos_lang     : std_logic_vector(7 downto 0);
signal f_midi_txd     : std_logic := '1';
signal f_uart_txd     : std_logic := '1';
signal pm_midi_txd    : std_logic;
signal pm_uart_txd    : std_logic;
signal f_pad1         : std_logic_vector(31 downto 0);
signal sdram_ext_cmd  : std_logic_vector(3 downto 0);
signal sdram_ext_a    : std_logic_vector(12 downto 0);
signal sdram_ext_ba   : std_logic_vector(1 downto 0);
signal sdram_ext_dqm  : std_logic_vector(1 downto 0);
signal sdram_ext_dout : std_logic_vector(15 downto 0);
signal sdram_ext_doe  : std_logic;
signal sdram_ext_din  : std_logic_vector(15 downto 0);
signal sdram_ext_ready : std_logic;

signal fdc_mounted    : std_logic_vector(1 downto 0);
signal fdc_img_size   : std_logic_vector(31 downto 0);
signal fdc_ro         : std_logic_vector(1 downto 0);            -- per FDC drive
signal fdc_sd_rd      : std_logic_vector(1 downto 0);
signal fdc_sd_wr      : std_logic_vector(1 downto 0);
signal st_matrix_n    : std_logic_vector(119 downto 0);

-- joysticks: MEGA65 port 1 is the ST's port 0 (mouse port) and MEGA65 port 2 is the
-- ST's port 1 (joystick port) unless swapped; the ST's pins 1-4 and 6 are identical to
-- the MEGA65's (Commodore/Atari standard), so an Atari ST mouse works in port 1.
signal port1          : std_logic_vector(4 downto 0);   -- high active: fire, right, left, down, up
signal port2          : std_logic_vector(4 downto 0);
signal joy_mouse      : std_logic_vector(5 downto 0);
signal joy_stick      : std_logic_vector(4 downto 0);

signal ste_pad0       : std_logic_vector(20 downto 0);
signal ste_pad1       : std_logic_vector(20 downto 0);
signal ps2_mouse      : std_logic_vector(24 downto 0);
signal ps2_1351       : std_logic_vector(24 downto 0);
signal ps2_quad       : std_logic_vector(24 downto 0);
signal quad_on        : std_logic;
signal quad_pins      : std_logic_vector(5 downto 0);
signal mouse_port     : std_logic_vector(4 downto 0);
signal port1_db       : std_logic_vector(4 downto 0);
signal port2_db       : std_logic_vector(4 downto 0);
signal mouse_port_db  : std_logic_vector(4 downto 0);
signal mouse_rmb      : std_logic;
signal rmb_swap       : std_logic := '0';
signal mouse_pot_x    : std_logic_vector(7 downto 0);
signal mouse_pot_y    : std_logic_vector(7 downto 0);

signal uart_rxd       : std_logic;
signal uart_txd       : std_logic;
signal uart_cts       : std_logic;
signal uart_rts       : std_logic;
signal uart_dtr       : std_logic;
signal midi_rxd       : std_logic;
signal midi_txd       : std_logic;
signal par_din        : std_logic_vector(7 downto 0);
signal par_dout       : std_logic_vector(7 downto 0);
signal par_dout_en    : std_logic;
signal par_strobe     : std_logic;
signal par_busy       : std_logic;

signal audio_l        : std_logic_vector(15 downto 0);
signal hd_lba         : std_logic_vector(31 downto 0);
signal hd_buff_din    : std_logic_vector(15 downto 0);

-- Amiga mouse in the ST's mouse port: the Amiga has V, H, VQ, HQ on pins 1-4, the ST XB, XA, YA, YB,
-- i.e. pins 1 (up) and 4 (right) are swapped
function amiga(p : std_logic_vector(4 downto 0)) return std_logic_vector is
begin
   return p(4) & p(0) & p(2) & p(1) & p(3);
end function amiga;

-- MEGA65 joystick port (fire, right, left, down, up) to STe joypad bits (fire, up, down, left, right)
function ste_bits(p : std_logic_vector(4 downto 0)) return std_logic_vector is
begin
   return p(4) & p(0) & p(1) & p(2) & p(3);
end function ste_bits;
signal audio_r        : std_logic_vector(15 downto 0);

begin

   -- long and short press of the reset button mean the same: reset the ST.
   -- The M2M firmware keeps the core in reset while the TOS image is being loaded.
   reset_core <= reset_soft_i or reset_hard_i or cart_loading_i or tos_loading_i;

   -- The Falcon030 needs the SDRAM: not on the R3 (block RAM build)
   p_falcon : process (clk_main_i)
   begin
      if rising_edge(clk_main_i) then
         if G_BRAM_MEM = 0 then
            falcon <= falcon_i;
         end if;
         -- The TOS loader's toggle goes to the machine that runs, the other one keeps its last value
         if falcon = '1' then
            f_dio_strobe  <= dio_strobe_i;
         else
            st_dio_strobe <= dio_strobe_i;
         end if;
      end if;
   end process p_falcon;
   reset_st <= reset_core or falcon;

   port1 <= not (joy_1_fire_n_i & joy_1_right_n_i & joy_1_left_n_i & joy_1_down_n_i & joy_1_up_n_i);
   port2 <= not (joy_2_fire_n_i & joy_2_right_n_i & joy_2_left_n_i & joy_2_down_n_i & joy_2_up_n_i);

   -- The MEGA65 port that acts as the ST's mouse port (menu "Mouse port"); the other one is the joystick
   mouse_port <= port2 when st_joy_swap_i = '1' else port1;

   -- Right mouse button (Atari and Amiga mouse): pin 9 (pot x). The framework delivers inverted pot values:
   -- 255 = released (pulled up), 0 = pressed (pulled to ground)
   mouse_pot_x <= pot2_x_i when st_joy_swap_i = '1' else pot1_x_i;
   mouse_pot_y <= pot2_y_i when st_joy_swap_i = '1' else pot1_y_i;

   -- An open pin 9 reads as pressed, too (no pull-up): see rmb_guard.vhd. The Atari mouse does not pull
   -- pin 9 up after a release, so with mouse type Atari a right click only lasts 200 ms (click mode)
   i_rmb_guard : entity work.rmb_guard
      generic map (G_CLK_SPEED => CORE_CLK_SPEED)
      port map (
         clk_i    => clk_main_i,
         disarm_i => st_joy_swap_i xor rmb_swap,
         click_i  => not st_amigamouse_i and not st_mouse1351_i,
         pin_i    => not mouse_pot_x(7),
         rmb_o    => mouse_rmb
      ); -- i_rmb_guard

   rmb_swap <= st_joy_swap_i when rising_edge(clk_main_i);

   -- A 1351 mouse (mouse1351.vhd) and an Amiga mouse (quadmouse.vhd) go through the IKBD's PS/2 mouse
   -- emulation, so the ST's mouse port does not see their raw signals.
   quad_on   <= (st_amigamouse_i or falcon) and not st_mouse1351_i;
   joy_mouse <= (others => '0') when st_mouse1351_i = '1' or quad_on = '1' else
                mouse_rmb & mouse_port_db;   -- {right button, fire = left button, right, left, down, up}
   joy_stick <= port1_db when st_joy_swap_i = '1' else port2_db;

   -- Joystick switches bounce (see joy_lockout.vhd): 5 ms lock-out for a port used as joystick,
   -- and a release only counts after 15 ms (worn switches chatter while held),
   -- 0.5 ms for the raw mouse port (Atari mouse or a second joystick): short enough for the
   -- quadrature steps of a mouse, which the IKBD can not follow faster anyway
   i_port1_db : entity work.joy_lockout
      generic map (G_CLK_SPEED => CORE_CLK_SPEED, G_LOCK_US => 5000, G_RELEASE_US => 15000)
      port map (clk_i => clk_main_i, joy_i => port1, joy_o => port1_db);

   i_port2_db : entity work.joy_lockout
      generic map (G_CLK_SPEED => CORE_CLK_SPEED, G_LOCK_US => 5000, G_RELEASE_US => 15000)
      port map (clk_i => clk_main_i, joy_i => port2, joy_o => port2_db);

   i_mouse_port_db : entity work.joy_lockout
      generic map (G_CLK_SPEED => CORE_CLK_SPEED, G_LOCK_US => 500)
      port map (clk_i => clk_main_i, joy_i => mouse_port, joy_o => mouse_port_db);

   -- STe joypads (see ste_joypad.v): bit 0 = right, 1 = left, 2 = down, 3 = up, 4 = A (fire).
   -- Joypad A (the first one) is MEGA65 port 2, just like the ST's joystick port.
   ste_pad0 <= (20 downto 5 => '0') & ste_bits(port1_db) when st_joy_swap_i = '1' else (20 downto 5 => '0') & ste_bits(port2_db);
   ste_pad1 <= (20 downto 5 => '0') & ste_bits(port2_db) when st_joy_swap_i = '1' else (20 downto 5 => '0') & ste_bits(port1_db);

   i_mouse1351 : entity work.mouse1351
      generic map (
         G_CLK_SPEED    => CORE_CLK_SPEED
      )
      port map (
         clk_i          => clk_main_i,
         enable_i       => st_mouse1351_i,
         pot_x_n_i      => mouse_pot_x,
         pot_y_n_i      => mouse_pot_y,
         fire_n_i       => not mouse_port(4),
         up_n_i         => not mouse_port(0),
         ps2_mouse_o    => ps2_1351
      ); -- i_mouse1351

   i_quadmouse : entity work.quadmouse
      generic map (
         G_CLK_SPEED    => CORE_CLK_SPEED
      )
      port map (
         clk_i          => clk_main_i,
         enable_i       => quad_on,
         st_pins_i      => quad_pins,
         ps2_mouse_o    => ps2_quad
      ); -- i_quadmouse

   ps2_mouse <= ps2_quad when quad_on = '1' else ps2_1351;
   quad_pins <= mouse_rmb & amiga(mouse_port) when st_amigamouse_i = '1' else mouse_rmb & mouse_port;

   ---------------------------------------------------------------------------------------------
   -- PMOD: serial port, MIDI and parallel port
   --
   --    PMOD1 lo: 0 = RS232 CTS (in), 1 = RS232 TXD (out), 2 = RS232 RXD (in), 3 = RS232 RTS (out)
   --    PMOD1 hi: 4 = MIDI OUT (out), 5 = MIDI IN (in), 6 = printer STROBE (out), 7 = printer BUSY (in)
   --    PMOD2:    8..15 = printer data D0..D7 (bidirectional)
   --
   -- All signals are 3.3V TTL levels: The serial port needs a MAX3232 (or a USB serial adapter),
   -- MIDI needs the usual opto-coupler/driver circuit.
   ---------------------------------------------------------------------------------------------

   uart_cts  <= pmod_in_i(0) when st_pmod_i = '1' else '1';
   uart_rxd  <= pmod_in_i(2) when st_pmod_i = '1' else '1';
   midi_rxd  <= pmod_in_i(5) when st_pmod_i = '1' else '1';
   par_busy  <= pmod_in_i(7) when st_pmod_i = '1' else '1';
   par_din   <= pmod_in_i(15 downto 8) when st_pmod_i = '1' else x"FF";

   -- the Falcon's MIDI and serial port (MFP USART: RXD/TXD only) on the same pins
   pm_midi_txd <= f_midi_txd when falcon = '1' else midi_txd;
   pm_uart_txd <= f_uart_txd when falcon = '1' else uart_txd;
   pmod_out_o <= par_dout & par_busy & par_strobe & midi_rxd & pm_midi_txd & uart_rts & uart_rxd & pm_uart_txd & uart_cts;
   pmod_oe_o  <= (15 downto 8 => par_dout_en and st_pmod_i) &
                 '0' & st_pmod_i & '0' & st_pmod_i &
                 st_pmod_i & '0' & st_pmod_i & '0';

   i_atarist : atarist_m65
      generic map (
         BRAM_MEM        => G_BRAM_MEM
      )
      port map (
         clk_32          => clk_main_i,
         clk_96          => clk_sdram_i,
         clk_2           => clk_ikbd_i,
         init            => init_i,
         reset_in        => reset_st,

         cfg_mem         => st_mem_i,
         cfg_ste         => st_ste_i,
         cfg_mste        => st_mste_i,
         cfg_blitter     => st_blitter_i,
         cfg_mono        => st_mono_i,
         cfg_psg_stereo  => st_psg_stereo_i,
         cfg_narrow_brd  => not st_full_border_i,
         cfg_mde60       => st_mono60_i,
         cfg_fdc_wp      => st_fdc_wp_i or fdc_ro,
         cfg_viking      => st_viking_i,
         cfg_ste_pads    => st_ste_pads_i,
         cfg_cubase      => st_cubase_i,
         cfg_crop        => st_crop_i,
         cfg_real_floppy => st_real_floppy_i,
         cfg_fdc_retry   => st_fdc_retry_i,
         rtc             => rtc_i,

         -- the TOS image is only written while the core is held in reset
         dio_download    => reset_st,
         dio_addr        => dio_addr_i,
         dio_data        => dio_data_i,
         dio_strobe      => st_dio_strobe,
         dio_strobe_ack  => st_dio_ack,
         tos192k_in      => tos192k_i,
         cart_loaded     => cart_loaded_i,

         img_mounted     => fdc_mounted,
         img_readonly    => img_readonly_i,
         img_size        => fdc_img_size,
         sd_lba          => st_sd_lba(31 downto 0),
         sd_rd           => fdc_sd_rd,
         sd_wr           => fdc_sd_wr,
         sd_ack          => sd_ack_i(0) or sd_ack_i(1),
         sd_buff_addr    => sd_buff_addr_i,
         sd_buff_dout    => sd_buff_dout_i,
         sd_buff_din     => st_sd_buff_din(15 downto 0),
         sd_buff_wr      => sd_buff_wr_i,

         hd_img_mounted  => img_mounted_i(3 downto 2) or (eject_i & eject_i),
         hd_sd_lba       => hd_lba,
         hd_sd_rd        => st_sd_rd(3 downto 2),
         hd_sd_wr        => st_sd_wr(3 downto 2),
         hd_sd_ack       => sd_ack_i(3 downto 2),
         hd_sd_buff_din  => hd_buff_din,

         kbd_matrix      => st_matrix_n,
         joy_mouse       => joy_mouse,
         joy_stick       => joy_stick,
         ste_pad0        => ste_pad0,
         ste_pad1        => ste_pad1,
         ps2_mouse       => ps2_mouse,

         uart_rxd        => uart_rxd,
         uart_txd        => uart_txd,
         uart_cts        => uart_cts,
         uart_rts        => uart_rts,
         uart_dtr        => uart_dtr,
         midi_rxd        => midi_rxd,
         midi_txd        => midi_txd,
         par_din         => par_din,
         par_dout        => par_dout,
         par_dout_en     => par_dout_en,
         par_strobe      => par_strobe,
         par_busy        => par_busy,

         video_r         => st_r,
         video_g         => st_g,
         video_b         => st_b,
         video_hs        => st_hs,
         video_vs        => st_vs,
         video_hblank    => st_hblank,
         video_vblank    => st_vblank,
         video_ce        => st_ce,
         video_31khz     => st_31khz,
         viking_hdmi     => st_viking_hdmi,
         viking_fb_we    => st_vfb_we,
         viking_fb_addr  => st_vfb_addr,
         viking_fb_data  => st_vfb_data,

         audio_l         => audio_l,
         audio_r         => audio_r,

         floppy_led      => st_floppy_led,
         hd_led          => st_hd_led,
         rfd_sel_a       => st_rfd_sel_a,
         rfd_motor       => st_rfd_motor,
         rfd_side        => st_rfd_side,
         rfd_dir_in      => st_rfd_dir_in,
         rfd_step        => st_rfd_step,
         rfd_wgate       => st_rfd_wgate,
         rfd_wdata       => st_rfd_wdata,
         rfd_rdata       => rfd_rdata_i,
         rfd_index       => rfd_index_i,
         rfd_track0      => rfd_track0_i,
         rfd_wprot       => rfd_wprot_i,

         sdram_clk       => sdram_clk_o,
         sdram_cke       => sdram_cke_o,
         sdram_ras_n     => sdram_ras_n_o,
         sdram_cas_n     => sdram_cas_n_o,
         sdram_we_n      => sdram_we_n_o,
         sdram_cs_n      => sdram_cs_n_o,
         sdram_ba        => sdram_ba_o,
         sdram_a         => sdram_a_o,
         sdram_dqml      => sdram_dqml_o,
         sdram_dqmh      => sdram_dqmh_o,
         sdram_dq        => sdram_dq_io,
         sdram_ext_en    => falcon,
         sdram_ext_cmd   => sdram_ext_cmd,
         sdram_ext_a     => sdram_ext_a,
         sdram_ext_ba    => sdram_ext_ba,
         sdram_ext_dqm   => sdram_ext_dqm,
         sdram_ext_dout  => sdram_ext_dout,
         sdram_ext_doe   => sdram_ext_doe,
         sdram_ext_din   => sdram_ext_din,
         sdram_ext_ready => sdram_ext_ready,
         dbg_kbd_bytes   => dbg_kbd_bytes_o,
         dbg_fdc_idx     => dbg_fdc_idx_i,
         dbg_fdc_entry   => dbg_fdc_entry_o,
         dbg_fdc_count   => dbg_fdc_count_o
      ); -- i_atarist

   -- Floppy drives A: and B: can be swapped in the menu (e.g. to boot from B:)
   i_floppy_swap : entity work.floppy_swap
      port map (
         clk_i            => clk_main_i,
         eject_i          => eject_i,
         swap_i           => st_fd_swap_i,
         vd_mounted_i     => img_mounted_i(1 downto 0),
         vd_readonly_i    => img_readonly_i,
         vd_size_i        => img_size_i,
         vd_sd_rd_o       => st_sd_rd(1 downto 0),
         vd_sd_wr_o       => st_sd_wr(1 downto 0),
         fdc_mounted_o    => fdc_mounted,
         fdc_size_o       => fdc_img_size,
         fdc_readonly_o   => fdc_ro,
         fdc_sd_rd_i      => fdc_sd_rd,
         fdc_sd_wr_i      => fdc_sd_wr
      ); -- i_floppy_swap

   -- both hard disks share one LBA (only one request is active at a time)
   st_sd_lba(95 downto 64)    <= hd_lba;
   st_sd_lba(127 downto 96)   <= hd_lba;
   st_sd_lba(63 downto 32)    <= st_sd_lba(31 downto 0);   -- floppy B: (fdc1772 has one LBA for both drives)
   st_sd_buff_din(31 downto 16) <= st_sd_buff_din(15 downto 0);
   st_sd_buff_din(47 downto 32) <= hd_buff_din;
   st_sd_buff_din(63 downto 48) <= hd_buff_din;

   ---------------------------------------------------------------------------------------------
   -- Falcon030 (R4-R6): selected in the menu instead of an ST. Its TOS (a 512 KB Falcon TOS or
   -- EmuTOS) is loaded with the menu item TOS; drives 0/1 are its floppy drives A:/B:, drives 2/3
   -- its IDE hard disks (master/slave).
   ---------------------------------------------------------------------------------------------

   dio_strobe_ack_o <= f_dio_ack when falcon = '1' else st_dio_ack;

   g_falcon : if G_BRAM_MEM = 0 generate
      f_reset      <= reset_core or not falcon;
      f_cold_reset <= tos_loading_i or init_i or not falcon;
      f_por        <= init_i or not falcon;
      f_sdram_start <= falcon and sdram_ext_ready;
      -- The mouse port is the mouse (quadmouse or mouse1351 -> ps2_mouse), as on the ST with those
      -- mice (joy_mouse): its raw pins as joystick 0 made the IKBD send joystick packets for every
      -- mouse step (in its "both" mode), which kept the link busy and lost short clicks.
      f_joy0       <= (others => '0');
      f_joy1       <= (31 downto 5 => '0') & ste_bits(joy_stick);
      f_ram_mb     <= "0100" when falcon_4mb_i = '1' else "1110";   -- ST-RAM 4 or 14 MB
      -- Fast RAM: SDRAM 16..64 MB at $01000000 (the Falcon's 24-bit space is the first 16 MB)
      f_fast_n     <= "11" when falcon_fast_i = '1' else "00";
      -- NVRAM language and keyboard (EmuTOS and TOS 4 take them from there): UK with the menu item
      -- "As printed, UK TOS", else US
      f_tos_lang   <= x"03" when st_kbd_print_i = '1' and st_kbd_uk_i = '1' else x"00";
      -- menu "STe joypads": the MEGA65 joysticks on the enhanced joystick ports, as on the STe
      f_pad0       <= (31 downto 21 => '0') & ste_pad0 when st_ste_pads_i = '1' else (others => '0');
      f_pad1       <= (31 downto 21 => '0') & ste_pad1 when st_ste_pads_i = '1' else (others => '0');
      -- ... and their paddles (MEGA65 pots, delivered inverted) as signed axes ($FF9210-$FF9216)
      f_ana0       <= (pot1_y_i & pot1_x_i) xor x"7F7F" when st_ste_pads_i = '1' and st_joy_swap_i = '1' else
                      (pot2_y_i & pot2_x_i) xor x"7F7F" when st_ste_pads_i = '1' else x"0000";
      f_ana1       <= (pot2_y_i & pot2_x_i) xor x"7F7F" when st_ste_pads_i = '1' and st_joy_swap_i = '1' else
                      (pot1_y_i & pot1_x_i) xor x"7F7F" when st_ste_pads_i = '1' else x"0000";

      i_falcon : falcon_m65
         generic map (
            CLK_HZ          => CORE_CLK_SPEED
         )
         port map (
            clk_32          => clk_main_i,
            clk_96          => clk_sdram_i,
            clk_fpu         => clk_fpu_i,
            reset           => f_reset,
            cold_reset      => f_cold_reset,
            por             => f_por,
            ram_mb          => f_ram_mb,
            fast_n          => f_fast_n,
            monitor         => falcon_monitor_i,
            cpu_turbo       => falcon_turbo_i,
            tos_lang        => f_tos_lang,
            hd_scsi         => falcon_scsi_i,
            tt_mode         => falcon_tt_i,
            dio_addr        => dio_addr_i,
            dio_data        => dio_data_i,
            dio_strobe      => f_dio_strobe,
            dio_strobe_ack  => f_dio_ack,
            cart_loaded     => '0',                 -- no cartridge on the Falcon (issue #27): ST
                                                    -- cartridges crash it; the menu refuses them
            nvb_addr        => falcon_nvb_addr_o,
            nvb_din         => falcon_nvb_din_o,
            nvb_we          => falcon_nvb_we_o,
            nvb_dout        => falcon_nvb_dout_i,
            kbd_matrix_n    => st_matrix_n,
            ps2_mouse       => ps2_mouse,
            joy0            => f_joy0,
            joy1            => f_joy1,
            pad0            => f_pad0,
            pad1            => f_pad1,
            ana0            => f_ana0,
            ana1            => f_ana1,
            rtc             => rtc_i,
            img_mounted     => img_mounted_i,
            img_readonly    => img_readonly_i,
            img_size        => img_size_i,
            sd_lba          => f_sd_lba,
            sd_rd           => f_sd_rd,
            sd_wr           => f_sd_wr,
            sd_ack          => sd_ack_i,
            sd_buff_addr    => sd_buff_addr_i,
            sd_buff_dout    => sd_buff_dout_i,
            sd_buff_din     => f_sd_buff_din,
            sd_buff_wr      => sd_buff_wr_i,
            r               => f_r,
            g               => f_g,
            b               => f_b,
            hsync           => f_hs,
            vsync           => f_vs,
            hblank          => f_hblank,
            vblank          => f_vblank,
            ce_pix          => f_ce,
            ilace_fl        => f_ilace_fl,
            audio_l         => f_audio_l,
            audio_r         => f_audio_r,
            fdd_led         => f_fdd_led,
            real_fd         => st_real_floppy_i,      -- menu "Real floppy drive as A:"
            fd_retry        => st_fdc_retry_i,
            rfd_sel_a       => f_rfd_sel_a,
            rfd_motor       => f_rfd_motor,
            rfd_side        => f_rfd_side,
            rfd_dir_in      => f_rfd_dir_in,
            rfd_step        => f_rfd_step,
            rfd_wgate       => f_rfd_wgate,
            rfd_wdata       => f_rfd_wdata,
            rfd_rdata       => rfd_rdata_i,
            rfd_index       => rfd_index_i,
            rfd_track0      => rfd_track0_i,
            rfd_wprot       => rfd_wprot_i,
            midi_rx         => midi_rxd,
            midi_tx         => f_midi_txd,
            ser_rx          => uart_rxd,
            ser_tx          => f_uart_txd,
            hdd_led         => f_hdd_led,
            dbg             => dbg_falcon_o,
            sdram_start     => f_sdram_start,
            sd_cmd_o        => sdram_ext_cmd,
            sd_addr_o       => sdram_ext_a,
            sd_ba_o         => sdram_ext_ba,
            sd_dqm_o        => sdram_ext_dqm,
            sd_dout_o       => sdram_ext_dout,
            sd_doe_o        => sdram_ext_doe,
            sd_din_i        => sdram_ext_din
         ); -- i_falcon

   -- TT high of the TT030: 1:1 on HDMI through the Viking card's frame buffer (the ST does not
   -- run then). tt_hdmi.sv writes in clk_main_i, the buffer's port runs on clk_sdram_i (phase
   -- aligned, 3:1): a write is held for one clk_main_i clock and written three times.
   i_tt_hdmi : tt_hdmi
      port map (
         clk             => clk_main_i,
         en              => falcon and falcon_tt_i,
         ce              => f_ce,
         white           => f_r(7),
         hblank          => f_hblank,
         vblank          => f_vblank,
         active          => tt_hi_hdmi,
         fb_we           => tt_fb_we,
         fb_addr         => tt_fb_addr,
         fb_data         => tt_fb_data
      ); -- i_tt_hdmi
   end generate g_falcon;

   g_no_falcon : if G_BRAM_MEM /= 0 generate
      tt_hi_hdmi     <= '0';
      tt_fb_we       <= '0';
      tt_fb_addr     <= (others => '0');
      tt_fb_data     <= (others => '0');
      f_dio_ack      <= '0';
      f_sd_lba       <= (others => '0');
      f_sd_rd        <= (others => '0');
      f_sd_wr        <= (others => '0');
      f_sd_buff_din  <= (others => '0');
      f_r            <= (others => '0');
      f_g            <= (others => '0');
      f_b            <= (others => '0');
      f_hs           <= '0';
      f_vs           <= '0';
      f_hblank       <= '1';
      f_vblank       <= '1';
      f_ce           <= '0';
      f_ilace_fl     <= '0';
      f_audio_l      <= (others => '0');
      f_audio_r      <= (others => '0');
      f_fdd_led      <= '0';
      f_hdd_led      <= '0';
      dbg_falcon_o   <= (others => '0');
      falcon_nvb_addr_o <= (others => '0');
      falcon_nvb_din_o  <= (others => '0');
      falcon_nvb_we_o   <= '0';
      sdram_ext_cmd  <= (others => '1');
      sdram_ext_a    <= (others => '0');
      sdram_ext_ba   <= (others => '0');
      sdram_ext_dqm  <= (others => '1');
      sdram_ext_dout <= (others => '0');
      sdram_ext_doe  <= '0';
   end generate g_no_falcon;

   sd_lba_o       <= f_sd_lba       when falcon = '1' else st_sd_lba;
   rfd_sel_a_o    <= f_rfd_sel_a    when falcon = '1' else st_rfd_sel_a;
   rfd_motor_o    <= f_rfd_motor    when falcon = '1' else st_rfd_motor;
   rfd_side_o     <= f_rfd_side     when falcon = '1' else st_rfd_side;
   rfd_dir_in_o   <= f_rfd_dir_in   when falcon = '1' else st_rfd_dir_in;
   rfd_step_o     <= f_rfd_step     when falcon = '1' else st_rfd_step;
   rfd_wgate_o    <= f_rfd_wgate    when falcon = '1' else st_rfd_wgate;
   rfd_wdata_o    <= f_rfd_wdata    when falcon = '1' else st_rfd_wdata;
   sd_rd_o        <= f_sd_rd        when falcon = '1' else st_sd_rd;
   sd_wr_o        <= f_sd_wr        when falcon = '1' else st_sd_wr;
   sd_buff_din_o  <= f_sd_buff_din  when falcon = '1' else st_sd_buff_din;
   floppy_led_o   <= f_fdd_led      when falcon = '1' else st_floppy_led;
   hd_led_o       <= f_hdd_led      when falcon = '1' else st_hd_led;

   video_red_o    <= f_r            when falcon = '1' else st_r;
   video_green_o  <= f_g            when falcon = '1' else st_g;
   video_blue_o   <= f_b            when falcon = '1' else st_b;
   video_hs_o     <= f_hs           when falcon = '1' else st_hs;
   viking_hdmi_o  <= (st_viking_hdmi and not falcon) or (tt_hi_hdmi and falcon);
   viking_fb_we_o   <= tt_fb_we   when falcon = '1' else st_vfb_we;
   viking_fb_addr_o <= tt_fb_addr when falcon = '1' else st_vfb_addr;
   viking_fb_data_o <= tt_fb_data when falcon = '1' else st_vfb_data;
   video_vs_o     <= f_vs           when falcon = '1' else st_vs;
   video_hblank_o <= f_hblank       when falcon = '1' else st_hblank;
   video_vblank_o <= f_vblank       when falcon = '1' else st_vblank;
   video_ce_o     <= f_ce           when falcon = '1' else st_ce;
   -- Falcon interlace (RGB/TV monitor, 400/480 line modes, issue #38): the Videl shows the even lines
   -- in one field and the odd lines in the next. With the field bit, ascal weaves both into one
   -- picture on HDMI instead of showing each field on its own (flicker). The ST has no interlace.
   video_fl_o     <= f_ilace_fl     when falcon = '1' else '0';
   -- the Falcon on an RGB or TV monitor sends 15 kHz (scandoubler on), VGA and mono 31/35 kHz
   video_31khz_o  <= not falcon_monitor_i(0) when falcon = '1' else st_31khz;

   -- The OSM overlay (analog pipeline) always runs at 32 MHz: In the color modes the M2M
   -- scandoubler doubles the 16 MHz pixel rate, in the monochrome mode the pixel rate is 32 MHz.
   video_ce_ovl_o <= '1';

   audio_left_o  <= signed(f_audio_l) when falcon = '1' else signed(audio_l);
   audio_right_o <= signed(f_audio_r) when falcon = '1' else signed(audio_r);

   i_keyboard : entity work.keyboard
      generic map (
         G_CLK_SPEED          => CORE_CLK_SPEED
      )
      port map (
         clk_main_i           => clk_main_i,

         -- Interface to the MEGA65 keyboard
         key_num_i            => kb_key_num_i,
         key_pressed_n_i      => kb_key_pressed_n_i,
         as_printed_i         => st_kbd_print_i,
         uk_i                 => st_kbd_uk_i,
         kp_block_i           => st_kbd_kpb_i,

         -- Atari ST keyboard matrix
         st_matrix_n_o        => st_matrix_n
      ); -- i_keyboard

   dbg_st_matrix_o <= st_matrix_n;

end architecture synthesis;

