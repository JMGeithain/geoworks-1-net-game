#!/usr/bin/env python3
"""Draws icon/icon_net.pcx (64 x 40, 8-bit PCX): a small solved Net board.
Index 0 is transparent for build_icon.py; the other indices use GEOS colours."""
from pathlib import Path
import struct

W, H = 64, 40
T, BLACK, BLUE, CYAN, LGREY, DGREY, WHITE = 0, 1, 2, 3, 4, 5, 6
PAL = {BLACK: (0, 0, 0), BLUE: (0, 0, 170), CYAN: (0, 170, 170),
       LGREY: (170, 170, 170), DGREY: (85, 85, 85), WHITE: (255, 255, 255)}
img = [[T] * W for _ in range(H)]


def rect(x0, y0, x1, y1, c):           # x1/y1 exclusive
    for y in range(max(0, y0), min(H, y1)):
        for x in range(max(0, x0), min(W, x1)):
            img[y][x] = c


COLS, ROWS, C = 5, 3, 12
OX, OY = 2, 2
# 1 right, 2 up, 4 left, 8 down; a spanning tree around the server (2,1)
tiles = {
    (0, 0): 1, (1, 0): 4 | 8, (2, 0): 8, (3, 0): 1, (4, 0): 4 | 8,
    (0, 1): 1 | 8, (1, 1): 1 | 2 | 4, (2, 1): 1 | 2 | 4, (3, 1): 1 | 4 | 8, (4, 1): 2 | 4,
    (0, 2): 2 | 1, (1, 2): 4 | 1, (2, 2): 4, (3, 2): 2 | 1, (4, 2): 4,
}
rect(OX - 1, OY - 1, OX + COLS * C + 1, OY + ROWS * C + 1, DGREY)
for (c, r), v in tiles.items():
    x0, y0 = OX + c * C, OY + r * C
    rect(x0 + 1, y0 + 1, x0 + C, y0 + C, WHITE)
for (c, r), v in tiles.items():
    x0, y0 = OX + c * C, OY + r * C
    p0, p1 = 5, 8                       # 3-pixel pipe through the middle
    if v & 1: rect(x0 + p0, y0 + p0, x0 + C + 1, y0 + p1, CYAN)
    if v & 4: rect(x0, y0 + p0, x0 + p1, y0 + p1, CYAN)
    if v & 2: rect(x0 + p0, y0, x0 + p1, y0 + p1, CYAN)
    if v & 8: rect(x0 + p0, y0 + p0, x0 + p1, y0 + C + 1, CYAN)
    if (c, r) == (2, 1):
        rect(x0 + 3, y0 + 3, x0 + 10, y0 + 10, BLACK)
        rect(x0 + 4, y0 + 4, x0 + 9, y0 + 9, BLUE)
    elif bin(v).count('1') == 1:
        rect(x0 + 3, y0 + 3, x0 + 10, y0 + 10, BLACK)
        rect(x0 + 4, y0 + 4, x0 + 9, y0 + 9, CYAN)


def rle(row):
    out, i = bytearray(), 0
    while i < len(row):
        n = 1
        while i + n < len(row) and row[i + n] == row[i] and n < 63:
            n += 1
        if n > 1 or row[i] >= 0xC0:
            out += bytes((0xC0 | n, row[i]))
        else:
            out.append(row[i])
        i += n
    return out


hdr = struct.pack('<BBBBHHHHHH', 10, 5, 1, 8, 0, 0, W - 1, H - 1, 72, 72)
hdr += b'\0' * 48 + bytes((0, 1)) + struct.pack('<HH', W, 1) + b'\0' * 58
assert len(hdr) == 128
data = b''.join(rle(r) for r in img)
pal = bytearray(768)
for i, rgb in PAL.items():
    pal[3 * i:3 * i + 3] = bytes(rgb)
out = Path(__file__).resolve().parent.parent / 'icon' / 'icon_net.pcx'
out.write_bytes(hdr + data + b'\x0c' + pal)
print(out)
