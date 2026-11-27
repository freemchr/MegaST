| FSAVE/FRESTORE in an interrupt that lands while an FPU instruction waits (told to come again):
| a task switch of MiNT does that. MFP Timer A about every 160 us, its handler FSAVE -(SP),
| FRESTORE (SP)+. Upstream Falcon_MiSTer 4749571: before it the waiting instruction was lost.
| Results as longs at $100000:
|   +0  bytes A1 moved by N times FSIN + FSNE (A1)+ (expect N)
|   +4  Timer A interrupts so far
|   +8  FP2 = sum of N times FSIN FP1,FP0 + FADD FP0,FP2, interrupts off (double, 2 longs)
|   +16 the same with the interrupts (must equal +8)
|   +24 Timer A interrupts at the end
| Done marker $D0E0600D at $FFFF0.
|    ./run_prg.sh /tmp/fv tests/fsave_irq.s -- --ms 3000 --done FFFF0 --dump 100000:32 --start FFFF4
| MEGA65 port done by Chris Freeman in 2026, licensed under GPL v3
	.equ	N, 300			| interrupt counter at $1000F0 (no relocations)
	.text
	move.l	#0x57A27000,0xFFFF4	| start marker (sim_main --start FFFF4)
	clr.l	-(sp)
	move.w	#0x20,-(sp)
	trap	#1			| Super(0)
	addq.l	#6,sp
	move.l	#0x100000,a5
	clr.l	0x1000F0
	fmove.l	#0,fpcr
	fmove.l	#3,fp1

	fmove.l	#0,fp2			| the sum without interrupts
	move.w	#N-1,d7
1:	fsin.x	fp1,fp0
	fadd.x	fp0,fp2
	dbra	d7,1b
	fmove.d	fp2,0x100008

	move.w	#0x2700,sr
	lea	timer_a(pc),a0
	move.l	a0,0x134.w		| MFP Timer A vector
	clr.b	0xFFFFFA19.w		| TACR: stop
	move.b	#100,0xFFFFFA1F.w	| TADR (FSAVE+FRESTORE take longer than 33 us)
	move.b	#1,0xFFFFFA19.w		| delay mode, /4: 2.4576 MHz / 4 / 100 = 6.1 kHz
	bset	#5,0xFFFFFA07.w		| IERA
	bset	#5,0xFFFFFA13.w		| IMRA
	move.w	#0x2300,sr

	lea	0x101000,a1		| FScc (A1)+ waiting behind FSIN
	move.l	a1,a3
	move.w	#N-1,d7
2:	fsin.x	fp1,fp0
	.word	0xF259,0x000E		| FSNE (A1)+
	dbra	d7,2b
	sub.l	a3,a1
	move.l	a1,(a5)+
	move.l	0x1000F0,(a5)+

	fmove.l	#0,fp2			| FADD waiting behind FSIN
	move.w	#N-1,d7
3:	fsin.x	fp1,fp0
	fadd.x	fp0,fp2
	dbra	d7,3b
	fmove.d	fp2,0x100010

	move.w	#0x2700,sr
	bclr	#5,0xFFFFFA07.w
	bclr	#5,0xFFFFFA13.w
	clr.b	0xFFFFFA19.w
	move.w	#0x2300,sr
	move.l	0x1000F0,0x100018
	move.l	#0xD0E0600D,0xFFFF0
	clr.w	-(sp)
	trap	#1

timer_a:
	fsave	-(sp)
	addq.l	#1,0x1000F0
	move.b	#0xDF,0xFFFFFA0F.w	| ISRA: end of interrupt (software EOI)
	frestore (sp)+
	rte
