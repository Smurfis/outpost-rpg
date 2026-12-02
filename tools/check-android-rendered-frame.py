"""Reject a flat clear-colour screen, without external Python dependencies."""
import struct
import sys
import zlib
from pathlib import Path

data = Path(sys.argv[1]).read_bytes()
assert data.startswith(b"\x89PNG\r\n\x1a\n"), "Not a PNG screenshot"
pos, blocks = 8, []
while pos + 12 <= len(data):
    length = struct.unpack_from(">I", data, pos)[0]
    kind = data[pos+4:pos+8]
    payload = data[pos+8:pos+8+length]
    if kind == b"IHDR":
        width, height, depth, color, _, _, interlace = struct.unpack(">IIBBBBB", payload)
    if kind == b"IDAT":
        blocks.append(payload)
    if kind == b"IEND":
        break
    pos += length + 12
assert depth == 8 and color in (2, 6) and interlace == 0, "Unsupported screenshot format"
assert 64 <= width <= 4096 and 64 <= height <= 4096, "Invalid screenshot size"
bpp = 3 if color == 2 else 4
stride = width * bpp
raw = zlib.decompress(b"".join(blocks))
assert len(raw) == height * (stride + 1), "Truncated PNG"
previous = bytearray(stride)
colors = set()
for y in range(height):
    start = y * (stride + 1)
    filter_type = raw[start]
    row = bytearray(raw[start+1:start+1+stride])
    assert filter_type <= 4
    for i in range(stride):
        a = row[i-bpp] if i >= bpp else 0
        b = previous[i]
        c = previous[i-bpp] if i >= bpp else 0
        if filter_type == 1:
            offset = a
        elif filter_type == 2:
            offset = b
        elif filter_type == 3:
            offset = (a+b)//2
        elif filter_type == 4:
            p = a+b-c
            pa, pb, pc = abs(p-a), abs(p-b), abs(p-c)
            offset = a if pa <= pb and pa <= pc else b if pb <= pc else c
        else:
            offset = 0
        row[i] = (row[i]+offset) & 255
    if y % 4 == 0:
        for x in range(0, width, 4):
            colors.add(tuple(row[x*bpp:x*bpp+3]))
    previous = row
assert len(colors) >= 32, f"Screen is flat or nearly flat: {len(colors)} sampled colors"
print(f"GRAPHICAL FRAME NONFLAT PASS: {width}x{height}, {len(colors)} sampled colors")
