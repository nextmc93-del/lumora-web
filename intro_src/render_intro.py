import numpy as np, subprocess, sys, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H, FPS, DUR = 1920, 1080, 60, 20.0
N = int(FPS * DUR)
U = '/mnt/user-data/uploads/%s-image.png'
ids = ['08ccbf70', 'e1592162', '2372f514', 'f0070c53', 'ff5243c2']
TOP, BOT = 184, 895          # inner band common to all five
scenes = [Image.open(U % i).convert('RGB').crop((0, TOP, 1920, BOT + 1)) for i in ids]
BH = BOT - TOP + 1            # 712
rng = np.random.default_rng(7)

def ease(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)

def lerp(a, b, t):
    return a + (b - a) * t

# camera keyframes per scene: (cx, cy, h) at start and end, band coords
cams = [
    ((960, 356, 712), (930, 300, 600)),     # stars: slow push toward the bright star
    ((660, 356, 712), (1260, 340, 680)),    # kingdom: pan left->right
    ((960, 356, 712), (900, 250, 600)),     # darkness: push toward moon/dragon
    ((900, 380, 712), (1030, 330, 600)),    # hero: push toward the hand
    ((1000, 356, 712), (1000, 350, 690)),    # title: gentle push, logo always whole
]
# scene spans (start, end) incl. crossfade overlap
spans = [(0.0, 4.35), (3.65, 8.35), (7.65, 12.35), (11.65, 16.25), (15.95, 20.0)]
XF = 0.7

def cam_rect(i, t):
    s, e = spans[i]
    k = ease((t - s) / (e - s))
    (x0, y0, h0), (x1, y1, h1) = cams[i]
    cx, cy, h = lerp(x0, x1, k), lerp(y0, y1, k), lerp(h0, h1, k)
    w = h * 16 / 9
    cx = min(max(cx, w / 2), 1920 - w / 2)
    cy = min(max(cy, h / 2), BH - h / 2)
    return cx - w / 2, cy - h / 2, w, h

def render_scene(i, t, shake=(0, 0)):
    x, y, w, h = cam_rect(i, t)
    x += shake[0]; y += shake[1]
    x = min(max(x, 0), 1920 - w); y = min(max(y, 0), BH - h)
    im = scenes[i].transform((W, H), Image.EXTENT, (x, y, x + w, y + h), Image.BICUBIC)
    return np.asarray(im).astype(np.float32) / 255.0, (x, y, w, h)

def to_frame(rect, px, py):
    x, y, w, h = rect
    return (px - x) * W / w, (py - y) * H / h

# precomputed helpers
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
vign = 1 - 0.38 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2) ** 1.4
vign = np.clip(vign, 0.45, 1)[..., None]

def glow(cx, cy, r, color, amp, img):
    x0, x1 = int(max(cx - 3 * r, 0)), int(min(cx + 3 * r, W))
    y0, y1 = int(max(cy - 3 * r, 0)), int(min(cy + 3 * r, H))
    if x0 >= x1 or y0 >= y1:
        return
    d2 = ((xx[y0:y1, x0:x1] - cx) ** 2 + (yy[y0:y1, x0:x1] - cy) ** 2) / (r * r)
    g = np.exp(-d2)[..., None] * amp
    img[y0:y1, x0:x1] += g * np.array(color, np.float32)

# particles: floating motes (normalized coords), sparkles
NM = 70
motes = np.column_stack([rng.random(NM), rng.random(NM), rng.uniform(0.3, 1, NM), rng.uniform(0, 6.28, NM), rng.uniform(2.5, 6, NM)])
NS = 40
sparks = np.column_stack([rng.random(NS), rng.random(NS) * 0.75, rng.uniform(0, 6.28, NS), rng.uniform(1.5, 3.5, NS)])

def particles(img, t, strength, color):
    if strength <= 0:
        return
    for mx, my, sp, ph, sz in motes:
        px = (mx + 0.012 * math.sin(t * 0.7 + ph)) * W
        py = ((my - t * 0.018 * sp) % 1.0) * H
        a = strength * (0.5 + 0.5 * math.sin(t * 2.1 + ph)) * sp
        glow(px, py, sz, color, 0.55 * a, img)

def sparkles(img, t, strength):
    if strength <= 0:
        return
    for sx, sy, ph, sp in sparks:
        a = max(0.0, math.sin(t * sp + ph)) ** 6 * strength
        if a < 0.02:
            continue
        cx, cy = sx * W, sy * H
        glow(cx, cy, 3.5, (0.85, 0.92, 1.0), 0.9 * a, img)
        # cross flare
        L = int(18 * a + 4)
        y0, x0 = int(cy), int(cx)
        if 2 < y0 < H - 2 and L < x0 < W - L:
            fall = np.linspace(-1, 1, 2 * L)
            prof = (1 - np.abs(fall)) ** 2 * a * 0.6
            img[y0, x0 - L:x0 + L] += prof[:, None] * np.array([0.8, 0.9, 1.0], np.float32)
        if L < y0 < H - L and 2 < x0 < W - 2:
            fall = np.linspace(-1, 1, 2 * L)
            prof = (1 - np.abs(fall)) ** 2 * a * 0.6
            img[y0 - L:y0 + L, x0] += prof[:, None] * np.array([0.8, 0.9, 1.0], np.float32)

# subtitles
FONT = ImageFont.truetype('/usr/share/fonts/truetype/liberation/LiberationSerif-Italic.ttf', 52)
subs = [(0.7, 3.9, 'Ogni mondo custodisce una luce...'),
        (8.5, 11.9, '...ma anche la luce più forte può svanire.'),
        (16.6, 19.6, 'La tua storia comincia ora.')]
sub_cache = {}

def sub_layer(text):
    if text in sub_cache:
        return sub_cache[text]
    im = Image.new('RGBA', (W, 140), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    tw = d.textlength(text, font=FONT)
    x = (W - tw) / 2; y = 40
    sh = Image.new('RGBA', (W, 140), (0, 0, 0, 0))
    ds = ImageDraw.Draw(sh)
    ds.text((x, y + 3), text, font=FONT, fill=(0, 0, 0, 220))
    sh = sh.filter(ImageFilter.GaussianBlur(6))
    im = Image.alpha_composite(sh, im)
    d = ImageDraw.Draw(im)
    d.text((x, y), text, font=FONT, fill=(255, 246, 226, 255))
    # thin golden rules either side
    cy = y + 30
    for sgn in (-1, 1):
        x0 = (W / 2) + sgn * (tw / 2 + 24); x1 = x0 + sgn * 120
        d.line([(x0, cy), (x1, cy)], fill=(232, 196, 120, 200), width=2)
        d.ellipse([x0 - 4, cy - 4, x0 + 4, cy + 4], fill=(255, 220, 150, 230))
    arr = np.asarray(im).astype(np.float32) / 255.0
    sub_cache[text] = arr
    return arr

def apply_sub(img, t):
    for s, e, text in subs:
        if s <= t <= e:
            a = min(1, (t - s) / 0.45, (e - t) / 0.45)
            L = sub_layer(text)
            y0 = H - 170
            al = L[..., 3:4] * a
            img[y0:y0 + 140] = img[y0:y0 + 140] * (1 - al) + L[..., :3] * al

def frame(n):
    t = n / FPS
    acc = np.zeros((H, W, 3), np.float32); wsum = 0.0
    for i, (s, e) in enumerate(spans):
        if not (s <= t <= e):
            continue
        wgt = 1.0
        if i > 0 and t < s + XF: wgt = ease((t - s) / XF)
        if i < 4 and t > e - XF: wgt = min(wgt, ease((e - t) / XF))
        shake = (0, 0)
        if i == 2 and 9.2 < t < 10.4:
            k = math.sin((t - 9.2) / 1.2 * math.pi)
            shake = (3.0 * k * math.sin(t * 61), 2.0 * k * math.sin(t * 47))
        img, rect = render_scene(i, t, shake)
        if i == 0:
            sparkles(img, t, 1.0)
            # bright star breathing
            fx, fy = to_frame(rect, 960, 440 - TOP)
            glow(fx, fy, 30, (0.7, 0.85, 1.0), 0.25 + 0.15 * math.sin(t * 3), img)
        elif i == 1:
            particles(img, t, 0.9, (1.0, 0.9, 0.6))
            sparkles(img, t + 3, 0.5)
        elif i == 2:
            k = ease((t - 8.0) / 3.5)
            lum = img.mean(2, keepdims=True)
            img = img * (1 - 0.45 * k) + lum * np.array([0.55, 0.25, 0.45], np.float32) * 0.45 * k
            img *= (1 - 0.35 * k)
            # red pulse near the moon
            mx, my = to_frame(rect, 960, 330 - TOP)
            glow(mx, my, 260, (0.6, 0.08, 0.12), 0.18 * k * (0.7 + 0.3 * math.sin(t * 4)), img)
        elif i == 3:
            particles(img, t, 0.7, (1.0, 0.85, 0.5))
            hx, hy = to_frame(rect, 1040, 500 - TOP)
            k = ease((t - 12.3) / 3.2)
            pulse = 0.75 + 0.25 * math.sin(t * 7)
            glow(hx, hy, 40 + 90 * k, (1.0, 0.82, 0.45), (0.15 + 0.55 * k) * pulse, img)
            glow(hx, hy, 14 + 10 * k, (1.0, 0.97, 0.85), (0.3 + 0.6 * k) * pulse, img)
            # orbiting sparks around the hand
            for j in range(10):
                ang = t * (2.2 + 0.15 * j) + j * 0.628
                rr = (50 + 18 * math.sin(t * 3 + j)) * (0.6 + 0.6 * k)
                glow(hx + rr * math.cos(ang), hy + rr * 0.6 * math.sin(ang), 4, (1.0, 0.9, 0.6), 0.9 * k, img)
        elif i == 4:
            particles(img, t, 1.0, (1.0, 0.9, 0.6))
            sparkles(img, t + 7, 0.8)
            # logo star glow pulse (centre of the O)
            lx, ly = to_frame(rect, 1090, 450 - TOP)
            glow(lx, ly, 60, (1.0, 0.85, 0.5), 0.25 + 0.15 * math.sin(t * 2.5), img)
        acc += img * wgt; wsum += wgt
    img = acc / max(wsum, 1e-6)
    # flash from the hand into the title
    if 15.7 < t < 17.2:
        if t < 16.1:
            f = ease((t - 15.7) / 0.4)
        else:
            f = 1 - ease((t - 16.1) / 1.1)
        img = img * (1 - f) + np.array([1.0, 0.97, 0.9], np.float32) * f
    img *= vign
    apply_sub(img, t)
    # fades
    if t < 0.8: img *= ease(t / 0.8)
    if t > DUR - 0.7: img *= ease((DUR - t) / 0.7)
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == 'test':
        for tt in [float(x) for x in sys.argv[2:]]:
            Image.fromarray(frame(int(tt * FPS))).save('/tmp/iv/test_%05.2f.png' % tt)
        sys.exit()
    out = sys.argv[1]
    p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', '%dx%d' % (W, H), '-r', str(FPS), '-i', '-',
                          '-c:v', 'ffv1', '-level', '3', out], stdin=subprocess.PIPE)
    for n in range(N):
        p.stdin.write(frame(n).tobytes())
        if n % 120 == 0: print(n, flush=True)
    p.stdin.close(); p.wait()
