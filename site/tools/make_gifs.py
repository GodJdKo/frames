# Rebuilds every GIF and the background tile in site/img.
# Usage, from the repository root: python3 site/tools/make_gifs.py .
# Needs Pillow and the DejaVu fonts (on a Mac: brew install font-dejavu, then fix the paths below).
import math, sys, random
from PIL import Image, ImageDraw, ImageFont
R = sys.argv[1]
OUT = R + '/site/img/'
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
SERIF = '/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf'
MONO = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf'
LIME = (196, 255, 0); BLACK = (0, 0, 0); WHITE = (255, 255, 255)
KEY = (255, 0, 255)  # transparent colour
def F(s, p=BOLD): return ImageFont.truetype(p, s)
def D(im):
    d = ImageDraw.Draw(im); d.fontmode = '1'; return d
def save(frames, name, ms, transparent=False):
    pal = []
    for f in frames:
        f = f.convert('RGB')
        p = f.quantize(256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG if f.width > 200 and f.height > 100 else Image.Dither.NONE)
        pal.append(p)
    kw = dict(save_all=True, append_images=pal[1:], duration=ms, loop=0, disposal=2)
    if transparent:
        # find KEY index per frame
        out = []
        for f in frames:
            f = f.convert('RGB')
            p = f.quantize(255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
            out.append(p)
        # rebuild with a shared rule: key colour becomes transparent
        imgs = []
        for f in frames:
            rgba = f.convert('RGBA')
            px = rgba.load()
            for y in range(rgba.height):
                for x in range(rgba.width):
                    if px[x, y][:3] == KEY: px[x, y] = (0, 0, 0, 0)
            imgs.append(rgba)
        imgs[0].save(OUT + name, save_all=True, append_images=imgs[1:], duration=ms, loop=0, disposal=2)
    else:
        pal[0].save(OUT + name, **kw)
def ctext(d, box, txt, font, fill):
    x0, y0, x1, y1 = box
    l, t, r, b = d.textbbox((0, 0), txt, font=font)
    d.text((x0 + (x1 - x0 - (r - l)) / 2 - l, y0 + (y1 - y0 - (b - t)) / 2 - t), txt, font=font, fill=fill)

# --- spinning logo (coin flip) ---
logo = Image.open(R + '/mac/Resources/logo.png').convert('RGBA')
logo = logo.crop((90, 90, 934, 934)).resize((120, 120), Image.LANCZOS)
frames = []
N = 24
for i in range(N):
    a = 2 * math.pi * i / N
    w = max(2, int(abs(math.cos(a)) * 120))
    fr = Image.new('RGBA', (128, 128), KEY + (255,))
    face = logo if math.cos(a) >= 0 else logo.transpose(Image.FLIP_LEFT_RIGHT)
    s = face.resize((w, 120), Image.NEAREST)
    # hard alpha for GIF
    mask = s.getchannel('A').point(lambda v: 255 if v > 110 else 0)
    fr.paste(s, ((128 - w) // 2, 4), mask)
    frames.append(fr)
frames = [frames[0]] * 10 + frames  # pause facing front
save(frames, 'logo-spin.gif', 70, transparent=True)

# --- NEW! blinking ---
fr = []
for c1, c2 in [((255, 0, 0), (255, 255, 0)), ((255, 255, 0), (255, 0, 0))]:
    im = Image.new('RGB', (44, 18), KEY); d = D(im)
    d.rectangle((0, 0, 43, 17), fill=c1)
    ctext(d, (0, 0, 44, 18), 'NEW!', F(11), c2)
    fr.append(im)
save(fr, 'new.gif', 400, transparent=True)

# --- sparkle bullet ---
fr = []
for i in range(8):
    im = Image.new('RGB', (16, 16), KEY); d = D(im)
    s = [1, 3, 5, 7, 5, 3, 1, 0][i]
    col = [LIME, (255, 255, 120), WHITE, (255, 255, 120)][i % 4]
    if s:
        d.line((8 - s, 8, 8 + s, 8), fill=BLACK, width=3); d.line((8, 8 - s, 8, 8 + s), fill=BLACK, width=3)
        d.line((8 - s, 8, 8 + s, 8), fill=col); d.line((8, 8 - s, 8, 8 + s), fill=col)
        if s > 3: d.point([(6, 6), (10, 10), (6, 10), (10, 6)], fill=col)
    fr.append(im)
save(fr, 'sparkle.gif', 90, transparent=True)

# --- rainbow divider ---
fr = []
W = 560
for i in range(12):
    im = Image.new('RGB', (W, 6)); px = im.load()
    for x in range(W):
        h = ((x / W) * 2 + i / 12) % 1
        r, g, b = [int(255 * (0.5 + 0.5 * math.cos(2 * math.pi * (h + o)))) for o in (0, 1 / 3, 2 / 3)]
        for y in range(6): px[x, y] = (r, g, b) if y not in (0, 5) else (0, 0, 0)
    fr.append(im)
save(fr, 'divider.gif', 90)

# --- mail envelope bouncing ---
fr = []
for i in range(8):
    im = Image.new('RGB', (48, 40), KEY); d = D(im)
    dy = int(3 * abs(math.sin(math.pi * i / 8)))
    y = 8 - dy
    d.rectangle((4, y, 43, y + 26), fill=WHITE, outline=BLACK, width=2)
    d.line((4, y, 24, y + 15, 43, y), fill=BLACK, width=2)
    if i in (2, 3, 4, 5):
        d.ellipse((34, y - 6, 46, y + 6), fill=(255, 40, 40), outline=BLACK)
        ctext(d, (34, y - 6, 46, y + 6), '1', F(8), WHITE)
    fr.append(im)
save(fr, 'mail.gif', 120, transparent=True)

# --- download arrow ---
fr = []
for i in range(6):
    im = Image.new('RGB', (36, 40), KEY); d = D(im)
    y = [0, 2, 4, 6, 4, 2][i]
    d.polygon([(12, 2 + y), (24, 2 + y), (24, 16 + y), (32, 16 + y), (18, 30 + y), (4, 16 + y), (12, 16 + y)], fill=LIME, outline=BLACK)
    d.rectangle((4, 35, 32, 38), fill=BLACK)
    fr.append(im)
save(fr, 'download.gif', 100, transparent=True)

# --- work in progress (always) ---
fr = []
for i in range(8):
    im = Image.new('RGB', (200, 34)); d = D(im)
    for k in range(-2, 14):
        x = k * 16 + i * 2
        d.polygon([(x, 0), (x + 8, 0), (x - 8 + 8, 34), (x - 8, 34)], fill=(255, 210, 0))
        d.polygon([(x + 8, 0), (x + 16, 0), (x + 8, 34), (x, 34)], fill=BLACK)
    d.rectangle((26, 6, 173, 27), fill=(255, 210, 0), outline=BLACK, width=2)
    ctext(d, (26, 6, 174, 28), 'ALWAYS IN PROGRESS', F(11), BLACK)
    fr.append(im)
save(fr, 'in-progress.gif', 90)

# --- 88x31 buttons ---
def button(name, left, right, lc, rc, lt=BLACK, rt=WHITE, blink=False):
    fr = []
    for i in range(2 if blink else 1):
        im = Image.new('RGB', (88, 31), (192, 192, 192)); d = D(im)
        d.rectangle((0, 0, 87, 30), outline=BLACK)
        d.line((1, 1, 86, 1), fill=WHITE); d.line((1, 1, 1, 29), fill=WHITE)
        d.rectangle((3, 3, 30, 27), fill=lc)
        d.rectangle((32, 3, 84, 27), fill=rc if not (blink and i) else lc)
        ctext(d, (3, 3, 31, 28), left, F(10), lt)
        lines = right.split('\n')
        fh = 9 if len(lines) > 1 else 10
        for j, ln in enumerate(lines):
            top = 3 + (25 - len(lines) * (fh + 1)) // 2 + j * (fh + 1)
            ctext(d, (32, top, 85, top + fh), ln, F(fh), rt if not (blink and i) else lt)
        fr.append(im)
    save(fr, name, 700)
button('btn-frames.gif', 'fff', 'FRAMES\napp', LIME, BLACK, BLACK, LIME, blink=True)
button('btn-no-cookies.gif', ':)', 'NO\nCOOKIES', (255, 210, 0), (40, 40, 160))
button('btn-no-trackers.gif', '0', 'NO\nTRACKERS', WHITE, (160, 0, 0))
button('btn-html.gif', '<>', 'PLAIN\nHTML', (255, 140, 0), (0, 100, 0))
button('btn-mac-win.gif', '2x', 'MAC +\nWINDOWS', (0, 200, 255), (60, 60, 60))
button('btn-any-browser.gif', '@', 'ANY\nBROWSER', (220, 220, 220), (0, 0, 120))

# --- background tile: cream with tiny lime stars ---
t = Image.new('RGB', (64, 64), (250, 247, 236)); d = ImageDraw.Draw(t)
for (x, y) in [(10, 12), (44, 40)]:
    d.line((x - 3, y, x + 3, y), fill=(214, 236, 140)); d.line((x, y - 3, x, y + 3), fill=(214, 236, 140))
d.point([(30, 52), (54, 8)], fill=(210, 200, 170))
t.save(OUT + 'bg-tile.png')

# --- tour slideshow of the screenshots ---
shots = [('browse', 'BROWSE'), ('moodboard', 'MOODBOARD'), ('storyboard', 'STORYBOARD'), ('palette', 'PALETTE'), ('typography', 'TYPE')]
fr = []
for key, label in shots:
    s = Image.open(R + '/docs/images/%s.png' % key).convert('RGB').resize((480, 308), Image.LANCZOS)
    for blink in range(2):
        im = s.copy(); d = D(im)
        d.rectangle((8, 8, 8 + 12 + len(label) * 9, 28), fill=BLACK)
        d.text((14, 10), label, font=F(13, MONO), fill=LIME if blink == 0 else WHITE)
        fr.append(im)
# hold each screenshot ~2.4 s: blink caption at 1.2 s intervals
save(fr, 'tour.gif', 1200)
print('ok')
