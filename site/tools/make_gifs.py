# Draws the spinning app icon and the glitchy screenshot slideshow in site/img.
# The other pictures come from make_gore.py and site/img/found.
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

# --- tour slideshow of the screenshots ---
shots = [('browse', 'BROWSE'), ('moodboard', 'MOODBOARD'), ('storyboard', 'STORYBOARD'), ('palette', 'PALETTE'), ('typography', 'TYPE')]
import random
random.seed(3)
def glitch(im, amount=8, slices=10, split=6):
    w, h = im.size; out = im.copy()
    for _ in range(slices):
        y = random.randrange(h); hh = random.randint(3, h // 6); dx = random.randint(-amount * 4, amount * 4)
        out.paste(im.crop((0, y, w, min(h, y + hh))), (dx, y))
    r, g, b = out.split()
    r = r.transform(out.size, Image.AFFINE, (1, 0, -split, 0, 1, 0)); b = b.transform(out.size, Image.AFFINE, (1, 0, split, 0, 1, 0))
    return Image.merge('RGB', (r, g, b))
fr = []; ms = []
for key, label in shots:
    s = Image.open(R + '/docs/images/%s.png' % key).convert('RGB').resize((480, 308), Image.LANCZOS)
    fr.append(glitch(s)); ms.append(90)
    fr.append(glitch(s, 3, 4, 3)); ms.append(90)
    for blink in range(2):
        im = s.copy(); d = D(im)
        d.rectangle((8, 8, 8 + 12 + len(label) * 9, 28), fill=BLACK)
        d.text((14, 10), label, font=F(13, MONO), fill=LIME if blink == 0 else WHITE)
        fr.append(im); ms.append(1100)
save(fr, 'tour.gif', ms)
print('ok')
