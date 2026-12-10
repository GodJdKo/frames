# Draws the "software gore" pictures in site/img: glitched logo, fake error windows,
# blue screen, static, glitch bars, flashing words and the 88x31 badges.
# The old-web GIFs in site/img/found come from GifCities (gifcities.org), not from here.
# Usage, from the repository root: python3 site/tools/make_gore.py .
# Needs Pillow and the DejaVu fonts.
import math, random, sys
from PIL import Image, ImageDraw, ImageFont
R = sys.argv[1]
OUT = R + '/site/img/'
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
SANS = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
MONO = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf'
LIME = (196, 255, 0); BLACK = (0, 0, 0); WHITE = (255, 255, 255)
MAGENTA = (255, 0, 200); CYAN = (0, 240, 255)
GREY = (192, 192, 192); DARK = (128, 128, 128); NAVY = (0, 0, 128)
KEY = (255, 0, 255)
random.seed(11)

def F(s, p=BOLD): return ImageFont.truetype(p, s)
def D(im):
    d = ImageDraw.Draw(im); d.fontmode = '1'; return d
def save(frames, name, ms, transparent=False):
    imgs = []
    for f in frames:
        f = f.convert('RGBA')
        if transparent:
            px = f.load()
            for y in range(f.height):
                for x in range(f.width):
                    if px[x, y][:3] == KEY: px[x, y] = (0, 0, 0, 0)
        imgs.append(f if transparent else f.convert('RGB'))
    if not isinstance(ms, list): ms = [ms] * len(imgs)
    imgs[0].save(OUT + name, save_all=True, append_images=imgs[1:], duration=ms, loop=0, disposal=2)

def glitch(im, amount=6, slices=6, split=3):
    """Shift random horizontal slices and split the colour channels."""
    im = im.convert('RGB'); w, h = im.size
    out = im.copy()
    for _ in range(slices):
        y = random.randrange(h); hh = random.randint(2, max(3, h // 8)); dx = random.randint(-amount * 4, amount * 4)
        band = im.crop((0, y, w, min(h, y + hh)))
        out.paste(band, (dx, y))
    if split:
        r, g, b = out.split()
        r = r.transform(out.size, Image.AFFINE, (1, 0, -split, 0, 1, 0))
        b = b.transform(out.size, Image.AFFINE, (1, 0, split, 0, 1, 0))
        out = Image.merge('RGB', (r, g, b))
    return out

# ---------- glitched logo ----------
W, H = 600, 130
def logo_frame():
    im = Image.new('RGB', (W, H), BLACK); d = D(im)
    d.text((W // 2, H // 2), 'FRAMES', font=F(110, MONO), fill=LIME, anchor='mm')
    for y in range(0, H, 3): d.line((0, y, W, y), fill=(0, 0, 0))  # scanlines
    return im
clean = logo_frame()
fr, ms = [], []
for i in range(16):
    if i in (5, 6, 11, 12, 13):
        fr.append(glitch(clean, amount=random.randint(3, 9), slices=random.randint(4, 10), split=random.randint(3, 8))); ms.append(70)
    else:
        fr.append(glitch(clean, amount=0, slices=0, split=2)); ms.append(160)
save(fr, 'logo-glitch.gif', ms)

# ---------- static noise background tile ----------
fr = []
for i in range(4):
    im = Image.new('RGB', (128, 128)); px = im.load()
    for y in range(128):
        row = random.random() < 0.04
        for x in range(128):
            v = random.randint(6, 26) + (18 if row else 0)
            px[x, y] = (v, v, v + 4)
    fr.append(im)
save(fr, 'tex-static.gif', 90)

# ---------- glitch divider ----------
W = 640
fr = []
for i in range(10):
    im = Image.new('RGB', (W, 12), BLACK); d = ImageDraw.Draw(im)
    x = 0
    while x < W:
        w = random.choice([2, 4, 8, 16, 32, 64])
        c = random.choice([LIME, MAGENTA, CYAN, BLACK, BLACK, (40, 40, 40), WHITE])
        y0 = random.choice([0, 2, 4]); d.rectangle((x, y0, x + w, y0 + random.choice([3, 6, 8])), fill=c)
        x += w
    fr.append(im)
save(fr, 'glitch-bar.gif', 110)

# ---------- Win9x-style error windows (dark) ----------
def window(w, h, title, title_col=(128, 0, 0)):
    im = Image.new('RGB', (w, h), (40, 40, 40)); d = D(im)
    d.rectangle((0, 0, w - 1, h - 1), outline=(110, 110, 110))
    d.line((1, 1, w - 2, 1), fill=(90, 90, 90)); d.line((1, 1, 1, h - 2), fill=(90, 90, 90))
    for x in range(3, w - 3):
        t = x / w
        d.line((x, 3, x, 20), fill=(int(title_col[0] * (1 - t) + 20 * t), int(title_col[1] * (1 - t)), int(title_col[2] * (1 - t) + 30 * t)))
    d.text((8, 12), title, font=F(11), fill=WHITE, anchor='lm')
    bx = w - 21
    d.rectangle((bx, 5, bx + 15, 18), fill=(60, 60, 60), outline=(140, 140, 140))
    d.text((bx + 8, 11), 'x', font=F(11), fill=WHITE, anchor='mm')
    return im, d
def button(d, x, y, w, label, pressed=False):
    d.rectangle((x, y, x + w, y + 22), fill=(55, 55, 55), outline=BLACK)
    d.line((x + 1, y + 1, x + w - 1, y + 1), fill=(20, 20, 20) if pressed else (120, 120, 120))
    d.line((x + 1, y + 1, x + 1, y + 21), fill=(20, 20, 20) if pressed else (120, 120, 120))
    d.text((x + w // 2, y + 11), label, font=F(11, SANS), fill=WHITE, anchor='mm')
def icon_error(d, x, y, on=True):
    d.ellipse((x, y, x + 30, y + 30), fill=(210, 0, 0) if on else (90, 0, 0), outline=BLACK)
    d.line((x + 9, y + 9, x + 21, y + 21), fill=WHITE, width=3); d.line((x + 21, y + 9, x + 9, y + 21), fill=WHITE, width=3)

def error_gif(name, title, lines, buttons, w=360, h=128):
    fr = []
    for i in range(6):
        im, d = window(w, h, title)
        icon_error(d, 14, 36, on=i % 2 == 0)
        for j, ln in enumerate(lines):
            d.text((58, 40 + j * 16), ln, font=F(12, SANS), fill=WHITE)
        bw = 74; total = len(buttons) * (bw + 8) - 8; x0 = (w - total) // 2
        for k, b in enumerate(buttons):
            button(d, x0 + k * (bw + 8), h - 32, bw, b, pressed=(i == 4 and k == 0))
        fr.append(im if i != 3 else glitch(im, 3, 4, 2))
    save(fr, name, [500, 500, 500, 90, 500, 500])
error_gif('err-inspiration.gif', 'FRAMES.EXE', ['This program has performed an illegal', 'operation: too much inspiration.'], ['Close', 'Details >>'])
error_gif('err-moodboard.gif', 'Moodboard', ['Not enough memory to hold', 'all these references.'], ['Retry', 'Ignore', 'Panic'])
error_gif('err-fr-inspiration.gif', 'FRAMES.EXE', ['Ce programme va être arrêté car il a', 'effectué une opération : trop d’idées.'], ['Fermer', 'Détails >>'])
error_gif('err-fr-moodboard.gif', 'Moodboard', ['Mémoire insuffisante pour garder', 'toutes ces références.'], ['Réessayer', 'Ignorer', 'Paniquer'])

# ---------- stuck progress window ----------
def progress_gif(name, title, label):
    fr, ms = [], []
    steps = [5, 18, 40, 63, 81, 94, 99, 99, 99, 99, 99, 12]
    for i, p in enumerate(steps):
        im, d = window(320, 92, title, (0, 0, 128))
        d.text((12, 32), label, font=F(12, SANS), fill=WHITE)
        d.rectangle((12, 54, 250, 72), fill=BLACK, outline=(120, 120, 120))
        n = int(p / 100 * 23)
        for k in range(n): d.rectangle((15 + k * 10, 57, 22 + k * 10, 69), fill=LIME)
        d.text((262, 63), '%d%%' % p, font=F(12, MONO), fill=LIME, anchor='lm')
        fr.append(glitch(im, 4, 6, 3) if p == 12 else im); ms.append(900 if p == 99 else 250)
    save(fr, name, ms)
progress_gif('progress.gif', 'Copying ideas...', 'Downloading creativity...')
progress_gif('progress-fr.gif', 'Copie des idées...', 'Téléchargement de la créativité...')

# ---------- blinking terminal prompt ----------
for name, text in [('press-key.gif', 'PRESS ANY KEY TO CREATE'), ('press-key-fr.gif', 'APPUYEZ SUR UNE TOUCHE')]:
    fr = []
    for i in range(2):
        im = Image.new('RGB', (340, 30), BLACK); d = D(im)
        d.text((4, 15), 'C:\\> ' + text + ('_' if i == 0 else ''), font=F(14, MONO), fill=LIME, anchor='lm')
        fr.append(im)
    save(fr, name, 500)

# ---------- flashing words ----------
def flash(name, text, w, h, size, c1, c2, ms=300):
    fr = []
    for fg in (c1, c2):
        im = Image.new('RGB', (w, h), KEY); d = D(im)
        f = F(size, BOLD)
        for ox, oy in [(-2, 0), (2, 0), (0, -2), (0, 2), (2, 2)]:
            d.text((w // 2 + ox, h // 2 + oy), text, font=f, fill=BLACK, anchor='mm')
        d.text((w // 2, h // 2), text, font=f, fill=fg, anchor='mm')
        fr.append(im)
    save(fr, name, ms, transparent=True)
flash('free.gif', 'FREE!!!', 130, 40, 26, (255, 230, 0), MAGENTA)
flash('gratuit.gif', 'GRATUIT!!!', 170, 40, 26, (255, 230, 0), MAGENTA)
flash('hot.gif', 'HOT', 70, 34, 22, CYAN, (255, 255, 120))
flash('new.gif', 'NEW!', 64, 28, 18, MAGENTA, (255, 230, 0))

# ---------- dark 88x31 badges ----------
def badge(name, left, right, lc, rc, lt=BLACK, rt=WHITE):
    im = Image.new('RGB', (88, 31), (40, 40, 40)); d = D(im)
    d.rectangle((0, 0, 87, 30), outline=(120, 120, 120))
    d.rectangle((3, 3, 30, 27), fill=lc); d.rectangle((32, 3, 84, 27), fill=rc)
    d.text((17, 15), left, font=F(10), fill=lt, anchor='mm')
    lines = right.split('\n')
    for j, ln in enumerate(lines):
        d.text((58, 15 + (j - (len(lines) - 1) / 2) * 10), ln, font=F(9), fill=rt, anchor='mm')
    im.save(OUT + name)
badge('btn-frames.gif', 'fff', 'FRAMES\napp', LIME, BLACK, BLACK, LIME)
badge('btn-no-cookies.gif', 'X', 'NO\nCOOKIES', (255, 210, 0), (60, 0, 60))
badge('btn-no-trackers.gif', '0', 'NO\nTRACKERS', WHITE, (0, 0, 128))
badge('btn-html.gif', '<>', 'PLAIN\nHTML', (255, 120, 0), (0, 60, 0), BLACK, LIME)
badge('btn-mac-win.gif', '2x', 'MAC +\nWINDOWS', CYAN, (20, 20, 60))
badge('btn-any-browser.gif', '@', 'ANY\nBROWSER', (200, 200, 200), (40, 0, 60))
badge('btn-dark.gif', '*', 'DARK\nMODE', (120, 120, 120), BLACK)
print('ok')
