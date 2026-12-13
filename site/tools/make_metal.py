"""Draws img/bg-metal.gif: a plain brushed-metal tile in a few greys, old-GIF style.

Run from the repository root: python3 site/tools/make_metal.py
"""
import random
from PIL import Image

W, H = 96, 96
random.seed(7)
greys = [(46, 48, 50), (56, 58, 61), (66, 68, 71), (76, 78, 82), (88, 90, 94), (100, 102, 106)]
row_base = [random.uniform(1.6, 3.2) for _ in range(H)]
im = Image.new('P', (W, H))
im.putpalette([c for g in greys for c in g])
for y in range(H):
    # A long streak per row that wraps around, so the tile repeats without a seam.
    phase = random.uniform(0, 6.28)
    for x in range(W):
        import math
        v = row_base[y] + 0.7 * math.sin(phase + x * 6.283 / W) + random.uniform(-0.5, 0.5)
        # Ordered dither between the two nearest greys, like 1999 GIFs.
        v += ((x + 2 * y) % 4) / 4 - 0.375
        im.putpixel((x, y), max(0, min(len(greys) - 1, int(round(v)))))
im.save('site/img/bg-metal.gif')
print('ok')
