#!/usr/bin/env python3
# TT high on HDMI (CORE/verilog/tt_hdmi.sv): compares the frame buffer the bench writes at the end of
# a run (ttfb.hex, 80 words a line, 1024 lines, leftmost pixel in bit 15, 1 = white) with a frame of
# the bench (frame_NNNN.ppm, 1280x960): lines 32..991 must be the frame (white = red >= 128), the 32
# lines above and below black.
#    ttfb_check.py ttfb.hex frame.ppm [--png out.png]
import sys, subprocess

hexf, ppm = sys.argv[1], sys.argv[2]
words = [int(l, 16) for l in open(hexf) if l.strip() and not l.startswith('//')]
assert len(words) >= 81920, f'{hexf}: {len(words)} words'
b = open(ppm, 'rb').read()
parts = b.split(b'\n', 3)
w, h = map(int, parts[1].split())
px = parts[3]
assert (w, h) == (1280, 960), f'{ppm} is {w}x{h}, not TT high'

bad = border = 0
first = None
for y in range(1024):
    for wx in range(80):
        v = words[y * 80 + wx]
        if y < 32 or y >= 992:
            if v:
                border += 1
            continue
        for bit in range(16):
            x = wx * 16 + bit
            want = px[((y - 32) * w + x) * 3] >= 128
            got = bool(v >> (15 - bit) & 1)
            if want != got:
                bad += 1
                if first is None:
                    first = (x, y - 32)
print(f'ttfb: {bad} pixels differ from {ppm}' + (f' (first at x {first[0]}, line {first[1]})' if first else '')
      + f', {border} border words not black')
if '--png' in sys.argv:
    out = sys.argv[sys.argv.index('--png') + 1]
    pbm = b'P4\n1280 1024\n' + b''.join((0xFFFF ^ v).to_bytes(2, 'big') for v in words[:81920])
    subprocess.run(['convert', 'pbm:-', out], input=pbm, check=True)
sys.exit(1 if bad or border else 0)
