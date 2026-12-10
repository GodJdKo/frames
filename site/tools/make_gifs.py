# Draws the spinning logo, the mail icon and the screenshot slideshow in site/img.
# The dark-theme pictures come from make_dark.py.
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
