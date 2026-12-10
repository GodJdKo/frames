# Draws the dark-theme GIFs and textures in site/img (skulls, flames, drips, critters...).
# Usage, from the repository root: python3 site/tools/make_dark.py .
# Needs Pillow and the DejaVu fonts.
import math, random, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = sys.argv[1]
OUT = R + '/site/img/'
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
SERIF = '/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf'
LIME = (196, 255, 0); BLACK = (0, 0, 0); WHITE = (255, 255, 255)
BLOOD = (170, 0, 0); BLOOD2 = (230, 20, 20)
KEY = (255, 0, 255)
random.seed(7)

def F(s, p=BOLD): return ImageFont.truetype(p, s)
def D(im):
    d = ImageDraw.Draw(im); d.fontmode = '1'; return d
def save(frames, name, ms, transparent=True):
    imgs = []
    for f in frames:
        f = f.convert('RGBA')
        if transparent:
            px = f.load()
            for y in range(f.height):
                for x in range(f.width):
                    if px[x, y][:3] == KEY or px[x, y][3] < 128: px[x, y] = (0, 0, 0, 0)
                    else: px[x, y] = px[x, y][:3] + (255,)
        imgs.append(f if transparent else f.convert('RGB'))
    imgs[0].save(OUT + name, save_all=True, append_images=imgs[1:], duration=ms, loop=0, disposal=2)
def bitmap(rows, pal, scale):
    h = len(rows); w = len(rows[0])
    im = Image.new('RGB', (w, h), KEY); px = im.load()
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c in pal: px[x, y] = pal[c]
    return im.resize((w * scale, h * scale), Image.NEAREST)

# ---------- skull: chattering jaw, glowing eyes ----------
SK = ["....######....",
      "..##wwwwwww#..",
      ".#wwwwwwwwwww#",
      "#wwwwwwwwwwwww#"[:14],
      "#wwwwwwwwwwww#",
      "#ww###ww###ww#",
      "#ww#e#ww#e#ww#",
      "#ww###ww###ww#",
      "#wwwwww#wwwww#",
      ".#wwwww#wwww#.",
      "..#wwwwwwww#..",
      "..#w#w#w#w#...",]
JAW_C = ["..#w#w#w#w#...", "...#######....", ".............."]
JAW_O = ["..............", "..#w#w#w#w#...", "...#######...."]
fr = []
for i in range(8):
    eye = [(255, 0, 0), (255, 80, 0), (255, 200, 0), (255, 80, 0)][i % 4]
    rows = SK + (JAW_O if i in (2, 3, 6) else JAW_C)
    fr.append(bitmap(rows, {'#': (40, 30, 30), 'w': (235, 228, 205), 'e': eye}, 5))
save(fr, 'skull.gif', 140)

# ---------- dripping slime logo ----------
W, H = 560, 150
base = Image.new('L', (W, H), 0); d = ImageDraw.Draw(base)
font = F(96, SERIF)
d.text((W // 2, 62), 'FRAMES', font=font, fill=255, anchor='mm')
txt = base.point(lambda v: 255 if v > 120 else 0)
bottoms = {}
tp = txt.load()
for x in range(W):
    ys = [y for y in range(H) if tp[x, y]]
    if ys: bottoms[x] = max(ys)
drips = [(x, bottoms[x], random.uniform(0.6, 1.6), random.randint(18, 60)) for x in sorted(random.sample(list(bottoms), 22))]
fr = []
N = 14
for i in range(N):
    m = txt.copy(); dm = ImageDraw.Draw(m)
    for (x, y0, spd, maxl) in drips:
        l = (i * spd * 6) % (maxl + 20)
        l = min(l, maxl)
        dm.rectangle((x - 2, y0 - 2, x + 2, y0 + l), fill=255)
        dm.ellipse((x - 4, y0 + l - 4, x + 4, y0 + l + 5), fill=255)
    im = Image.new('RGB', (W, H), KEY)
    glow = m.filter(ImageFilter.MaxFilter(11))
    im.paste((120, 0, 0), mask=glow)
    edge = m.filter(ImageFilter.MaxFilter(5))
    im.paste((0, 0, 0), mask=edge)
    # slime body with a moving shine band
    body = Image.new('RGB', (W, H), LIME)
    bd = ImageDraw.Draw(body)
    for y in range(H):
        t = y / H
        bd.line((0, y, W, y), fill=(int(150 + 60 * (1 - t)), 255, int(40 * (1 - t))))
    sx = int((i / N) * (W + 200)) - 100
    bd.polygon([(sx, 0), (sx + 30, 0), (sx - 40, H), (sx - 70, H)], fill=(240, 255, 200))
    im.paste(body, mask=m)
    fr.append(im)
save(fr, 'logo-drip.gif', 90)

# ---------- flames (animated tile, 96x48) ----------
def fire_frames(w, h, n):
    out = []
    pal = [(0, 0, 0), (60, 0, 0), (140, 10, 0), (210, 50, 0), (255, 120, 0), (255, 200, 40), (255, 255, 180)]
    grid = [[0] * w for _ in range(h)]
    frames = []
    for step in range(n + 30):
        for x in range(w):
            grid[h - 1][x] = random.choice([6, 6, 5, 4]) if random.random() < 0.85 else 0
        new = [[0] * w for _ in range(h)]
        for y in range(h - 1):
            for x in range(w):
                s = grid[y + 1][x] + grid[y + 1][(x - 1) % w] + grid[y + 1][(x + 1) % w] + grid[min(h - 1, y + 2)][x]
                v = s / 4 - random.choice([0, 0.4, 0.8])
                new[y][x] = max(0, v)
        new[h - 1] = grid[h - 1]
        grid = new
        if step >= 30:
            im = Image.new('RGB', (w, h)); px = im.load()
            for y in range(h):
                for x in range(w):
                    px[x, y] = pal[min(6, int(grid[y][x]))]
            frames.append(im.resize((w * 2, h * 2), Image.NEAREST))
    return frames
save(fire_frames(64, 24, 10), 'flames.gif', 80, transparent=False)

# ---------- blood drip divider ----------
W = 600
cols = sorted(random.sample(range(6, W - 6), 26))
fr = []
for i in range(12):
    im = Image.new('RGB', (W, 46), KEY); d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W, 6), fill=BLOOD)
    for k, x in enumerate(cols):
        ln = int((math.sin(i / 12 * 2 * math.pi + k * 1.7) * 0.5 + 0.5) * (14 + (k * 7) % 22)) + 4
        d.rectangle((x - 1, 4, x + 2, 4 + ln), fill=BLOOD)
        d.ellipse((x - 3, 2 + ln, x + 4, 9 + ln), fill=BLOOD)
        d.point((x, 5 + ln), fill=BLOOD2)
        if (i + k) % 6 == 0:
            d.ellipse((x - 1, 14 + ln + (i % 3) * 6, x + 2, 18 + ln + (i % 3) * 6), fill=BLOOD)
    d.line((0, 1, W, 1), fill=BLOOD2)
    fr.append(im)
save(fr, 'drip-divider.gif', 110)

# ---------- eyeball looking around ----------
fr = []
looks = [(0, 0), (-5, 0), (-5, 0), (0, 0), (5, -2), (5, -2), (0, 3), (0, 0), (0, 0)]
for i, (dx, dy) in enumerate(looks + [('b', 'l')]):
    im = Image.new('RGB', (48, 48), KEY); d = ImageDraw.Draw(im)
    d.ellipse((2, 2, 45, 45), fill=(245, 240, 230), outline=BLACK, width=2)
    for a in range(6):
        ang = a * 1.05
        d.line((24 + 20 * math.cos(ang), 24 + 20 * math.sin(ang), 24 + 13 * math.cos(ang + .3), 24 + 13 * math.sin(ang + .3)), fill=(200, 0, 0))
    if isinstance(dx, str):
        d.rectangle((2, 2, 45, 45), fill=KEY); d.ellipse((2, 2, 45, 45), fill=(110, 140, 60), outline=BLACK, width=2)
        d.line((6, 24, 42, 24), fill=BLACK, width=2)
    else:
        d.ellipse((14 + dx, 14 + dy, 34 + dx, 34 + dy), fill=(0, 150, 60), outline=BLACK)
        d.ellipse((19 + dx, 19 + dy, 29 + dx, 29 + dy), fill=BLACK)
        d.point((21 + dx, 20 + dy), fill=WHITE); d.point((22 + dx, 20 + dy), fill=WHITE)
    fr.append(im)
save(fr, 'eyeball.gif', 220)

# ---------- bat ----------
BAT_UP = ["#.............#",
          "##....#.#....##",
          "###...###...###",
          "####.#####.####",
          ".#############.",
          "..###.###.###..",
          "......#.#......"]
BAT_DN = ["...............",
          "......#.#......",
          ".....#####.....",
          "...#########...",
          ".#####.#.#####.",
          "####.......####",
          "##...........##"]
fr = []
for rows in [BAT_UP, BAT_DN]:
    im = bitmap(rows, {'#': (90, 40, 120)}, 4)
    d = ImageDraw.Draw(im)
    d.rectangle((26, 10, 27, 11), fill=(255, 0, 0)); d.rectangle((32, 10, 33, 11), fill=(255, 0, 0))
    fr.append(im)
save(fr, 'bat.gif', 130)

# ---------- spider on its thread ----------
fr = []
for i in range(16):
    im = Image.new('RGB', (34, 110), KEY); d = ImageDraw.Draw(im)
    y = int(50 + 40 * math.sin(i / 16 * 2 * math.pi))
    d.line((17, 0, 17, y), fill=(220, 220, 220))
    for s in (-1, 1):
        for k in range(4):
            leg = (i + k) % 2
            d.line((17, y + 6 + k * 2, 17 + s * 9, y + 2 + k * 4 - leg), fill=BLACK, width=1)
            d.line((17 + s * 9, y + 2 + k * 4 - leg, 17 + s * 14, y + 8 + k * 4), fill=BLACK, width=1)
    d.ellipse((11, y + 2, 23, y + 18), fill=(25, 15, 15)); d.ellipse((13, y + 14, 21, y + 22), fill=(25, 15, 15))
    d.point([(14, y + 17), (19, y + 17)], fill=(255, 0, 0))
    d.rectangle((15, y + 6, 18, y + 9), fill=(200, 0, 0))
    fr.append(im)
save(fr, 'spider.gif', 90)

# ---------- blinking light string (top border tile) ----------
fr = []
cols = [(255, 40, 40), (40, 255, 80), (60, 120, 255), (255, 220, 0), (255, 80, 220)]
for i in range(4):
    im = Image.new('RGB', (100, 22), KEY); d = ImageDraw.Draw(im)
    d.line((0, 4, 25, 6, 50, 4, 75, 6, 100, 4), fill=(20, 60, 20), width=2)
    for k in range(5):
        x = 10 + k * 20; on = (k + i) % 2 == 0
        c = cols[k] if on else tuple(v // 4 for v in cols[k])
        d.rectangle((x - 2, 5, x + 2, 8), fill=(90, 90, 90))
        d.ellipse((x - 4, 8, x + 4, 20), fill=c)
        if on: d.point((x - 1, 11), fill=WHITE)
    fr.append(im)
save(fr, 'lights.gif', 450)

# ---------- flashy words ----------
def flash(name, text, w, h, size, c1, c2, bg1=None, bg2=None, ms=300):
    fr = []
    for i, (fg, bg) in enumerate([(c1, bg1), (c2, bg2)]):
        im = Image.new('RGB', (w, h), bg if bg else KEY); d = D(im)
        f = F(size, BOLD)
        for ox, oy in [(-2, 0), (2, 0), (0, -2), (0, 2), (2, 2)]:
            d.text((w // 2 + ox, h // 2 + oy), text, font=f, fill=BLACK, anchor='mm')
        d.text((w // 2, h // 2), text, font=f, fill=fg, anchor='mm')
        fr.append(im)
    save(fr, name, ms)
flash('free.gif', 'FREE!!!', 130, 40, 26, (255, 230, 0), (255, 30, 30))
flash('hot.gif', 'HOT', 70, 34, 22, (255, 120, 0), (255, 255, 120))
flash('enter.gif', 'ENTER IF U DARE', 300, 40, 22, (196, 255, 0), (255, 30, 30))
flash('gratuit.gif', 'GRATUIT!!!', 170, 40, 26, (255, 230, 0), (255, 30, 30))
flash('new.gif', 'NEW!', 64, 28, 18, (255, 30, 30), (255, 230, 0))

# ---------- fly buzzing around ----------
fr = []
for i in range(10):
    im = Image.new('RGB', (40, 40), KEY); d = ImageDraw.Draw(im)
    a = i / 10 * 2 * math.pi
    x = 20 + 11 * math.cos(a); y = 20 + 8 * math.sin(2 * a)
    wing = (i % 2) * 2
    d.ellipse((x - 5, y - 6 - wing, x, y - 1), fill=(200, 230, 255), outline=(80, 80, 80))
    d.ellipse((x, y - 6 - wing, x + 5, y - 1), fill=(200, 230, 255), outline=(80, 80, 80))
    d.ellipse((x - 4, y - 2, x + 4, y + 4), fill=(10, 40, 20))
    d.point([(x - 2, y - 1), (x + 2, y - 1)], fill=(255, 0, 0))
    fr.append(im)
save(fr, 'fly.gif', 60)

# ---------- textures (tiles) ----------
def noise_tile(name, w, h, cfun):
    im = Image.new('RGB', (w, h)); px = im.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = cfun(x, y)
    im.save(OUT + name)
def tile_noise(w, h, scale, seed):
    rnd = random.Random(seed)
    g = [[rnd.random() for _ in range(w // scale + 1)] for _ in range(h // scale + 1)]
    def v(x, y):
        gx, gy = x / scale, y / scale; x0, y0 = int(gx), int(gy); fx, fy = gx - x0, gy - y0
        x1 = (x0 + 1) % (w // scale); y1 = (y0 + 1) % (h // scale)
        a = g[y0][x0] * (1 - fx) + g[y0][x1] * fx; b = g[y1][x0] * (1 - fx) + g[y1][x1] * fx
        return a * (1 - fy) + b * fy
    return v
n1 = tile_noise(128, 128, 16, 1); n2 = tile_noise(128, 128, 8, 2)
def lava(x, y):
    t = 0.6 * n1(x, y) + 0.4 * n2(x, y)
    t = abs(math.sin(t * 9))
    return (int(40 + 200 * t ** 3), int(20 * t ** 2 + 60 * t ** 8), 0)
noise_tile('tex-lava.png', 128, 128, lava)
def knit(x, y):
    t = n2(x, y); stripe = ((x // 4 + y // 3) % 2)
    return (int(10 + 20 * t), int(20 + 30 * t), int(90 + 80 * t + 30 * stripe))
noise_tile('tex-knit.png', 128, 128, knit)
def slime(x, y):
    t = 0.5 * n1(x, y) + 0.5 * n2(x, y); b = abs(math.sin(t * 14))
    return (int(10 + 40 * b ** 4), int(40 + 120 * b ** 6), int(10 + 10 * b))
noise_tile('tex-slime.png', 128, 128, slime)
def grunge(x, y):
    t = n2(x, y); r = random.random()
    v = int(14 + 18 * t + (14 if r > 0.97 else 0))
    return (v + 6, v, v)
noise_tile('tex-grunge.png', 128, 128, grunge)
def purple(x, y):
    t = 0.5 * n1(x, y) + 0.5 * n2(x, y)
    return (int(30 + 60 * t), int(5 + 10 * t), int(45 + 70 * t))
noise_tile('tex-purple.png', 128, 128, purple)
# spider web overlay on the purple tile
im = Image.open(OUT + 'tex-purple.png'); d = ImageDraw.Draw(im)
cx, cy = 0, 0
for a in range(0, 91, 18):
    d.line((cx, cy, cx + 120 * math.cos(math.radians(a)), cy + 120 * math.sin(math.radians(a))), fill=(140, 120, 150))
for r in range(20, 121, 22):
    pts = [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in range(0, 91, 18)]
    d.line(pts, fill=(140, 120, 150))
im.save(OUT + 'tex-purple.png')
# animated starfield tile
fr = []
stars = [(random.randrange(96), random.randrange(96), random.random()) for _ in range(40)]
for i in range(6):
    im = Image.new('RGB', (96, 96), (4, 4, 8)); px = im.load()
    for (x, y, p) in stars:
        v = int(90 + 165 * (0.5 + 0.5 * math.sin(p * 6.28 + i)))
        px[x, y] = (v, v, v)
    fr.append(im)
save(fr, 'tex-stars.gif', 250, transparent=False)

# ---------- dark 88x31 badges ----------
def button(name, left, right, lc, rc, lt=BLACK, rt=WHITE):
    im = Image.new('RGB', (88, 31), (40, 40, 40)); d = D(im)
    d.rectangle((0, 0, 87, 30), outline=(120, 120, 120))
    d.rectangle((3, 3, 30, 27), fill=lc); d.rectangle((32, 3, 84, 27), fill=rc)
    d.text((17, 15), left, font=F(10), fill=lt, anchor='mm')
    lines = right.split('\n')
    for j, ln in enumerate(lines):
        d.text((58, 15 + (j - (len(lines) - 1) / 2) * 10), ln, font=F(9), fill=rt, anchor='mm')
    im.save(OUT + name)
button('btn-frames.gif', 'fff', 'FRAMES\napp', LIME, BLACK, BLACK, LIME)
button('btn-no-cookies.gif', 'X', 'NO\nCOOKIES', (255, 210, 0), (60, 0, 0))
button('btn-no-trackers.gif', '0', 'NO\nTRACKERS', WHITE, BLOOD)
button('btn-html.gif', '<>', 'PLAIN\nHTML', (255, 120, 0), (0, 60, 0), BLACK, LIME)
button('btn-mac-win.gif', '2x', 'MAC +\nWINDOWS', (0, 200, 255), (20, 20, 60))
button('btn-any-browser.gif', '@', 'ANY\nBROWSER', (200, 200, 200), (40, 0, 60))
button('btn-dark.gif', '*', 'DARK\nMODE', (120, 120, 120), BLACK)
print('ok')
