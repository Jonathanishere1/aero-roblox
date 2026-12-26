"""Paints the surfaces of the circuits and packs them for Roblox. Everything is made here from numbers and open fonts; no photograph is used.

    python3 tools/skins.py [name ...] [--sheet]      --sheet also writes PNG files to build/skins

Every picture joins up at its edges where it has to repeat. Output: src/assets/skin_<name>.txt = one line of JSON, then Base64 of Zstandard
data: up to 256 colours (3 bytes each, 4 with a see-through part), then one byte for every pixel. Read by Assets.pixels.
Needs Python 3.14 with numpy, scipy and Pillow.
"""
import base64, json, sys, time
from compression import zstd
from pathlib import Path
import numpy as np
from PIL import Image, ImageColor, ImageDraw, ImageFont
from scipy import ndimage as nd
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parent.parent
OUT, SHEET = ROOT / 'src/assets', ROOT / 'build/skins'
FONTS = Path('/Applications/RobloxStudio.app/Contents/Resources/content/fonts')
R = lambda seed: np.random.default_rng(seed)


# ---- tools ------------------------------------------------------------------------------------------------------------------
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t)
    if t.ndim == 2 and np.ndim(a) != 2:
        t = t[..., None]
    if np.ndim(t) == 3 and np.ndim(a) == 2:
        a = np.asarray(a)[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def band(h, w, lo, hi, seed, stretch=1.0):
    """Noise that joins up at the edges, with waves between lo and hi per picture height. stretch > 1: longer along u. Mean 0, spread 1."""
    f = np.fft.rfft2(R(seed).standard_normal((h, w)))
    fy, fx = np.fft.fftfreq(h) * h, np.fft.rfftfreq(w) * w * (h / w) * stretch
    q = np.hypot(fy[:, None], fx[None, :])
    g = np.fft.irfft2(f * (smooth(lo * .7, lo, q) * (1 - smooth(hi, hi * 1.4, q))), s=(h, w))
    return g / (g.std() + 1e-9)


def cloud(h, w, seed, fall=1.5, lo=1, hi=1e9):
    """Natural noise that joins up at the edges: every size of blot, the large ones strongest. Mean 0, spread 1."""
    f = np.fft.rfft2(R(seed).standard_normal((h, w)))
    q = np.hypot(np.fft.fftfreq(h)[:, None] * h, np.fft.rfftfreq(w)[None, :] * h)
    g = np.fft.irfft2(f * np.where((q >= lo * .99) & (q <= hi), np.maximum(q, 1e-6) ** -fall, 0), s=(h, w))
    return g / (g.std() + 1e-9)


def wave(w, lo, hi, seed, fall=1.0):
    """One line of such noise, lo to hi waves in the whole width."""
    f = np.fft.rfft(R(seed).standard_normal(w))
    q = np.arange(len(f))
    g = np.fft.irfft(f * np.where((q >= lo) & (q <= hi), np.maximum(q, 1.0) ** -fall, 0), n=w)
    return g / (g.std() + 1e-9)


def grid(h, w):
    y, x = np.mgrid[0:h, 0:w]
    return y + .5, x + .5


def cells(h, w, count, seed, k=2):
    """The nearest points of an even scatter: distances and numbers. Joins up at the edges."""
    r = R(seed)
    # an even scatter: a jittered lattice
    a = np.sqrt(h * w / count)
    ny, nx = max(1, round(h / a)), max(1, round(w / a))
    gy, gx = np.mgrid[0:ny, 0:nx]
    p = np.stack([((gy + .5 + (r.random((ny, nx)) - .5) * .95) * h / ny).ravel(), ((gx + .5 + (r.random((ny, nx)) - .5) * .95) * w / nx).ravel()], 1)
    y, x = grid(h, w)
    d, i = cKDTree(np.mod(p, [h, w]), boxsize=[h, w]).query(np.stack([y.ravel(), x.ravel()], 1), k=k, workers=2)
    return d.reshape(h, w, k), i.reshape(h, w, k), np.mod(p, [h, w])


def rgb(*c):
    return np.array(c, float)


def shade(height, strength, sun=(-.5, -.62, .6)):
    """Light and shadow of a small relief that joins up at the edges."""
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    l = 1 / np.sqrt(gx * gx + gy * gy + 1)
    s = np.array(sun) / np.linalg.norm(sun)
    return np.clip((-gx * s[0] - gy * s[1] + s[2]) * l, 0, 1) / s[2]


def strokes(h, w, items, scale=2):
    """Draws many short lines in order, over the edges too. items: (x, y, dx, dy, colour, width)."""
    im = Image.new('RGBA', (w * scale, h * scale), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x, y, dx, dy, c, t in items:
        for ox in ((0,) if 30 < x < w - 30 else (0, w, -w)):
            for oy in ((0,) if 30 < y < h - 30 else (0, h, -h)):
                d.line([((x + ox) * scale, (y + oy) * scale), ((x + ox + dx) * scale, (y + oy + dy) * scale)], fill=c, width=t)
    return im


def pack(name, px, colours=256, meta=None):
    """px: height x width x 3 or 4, values 0 to 255."""
    px = np.clip(np.round(px), 0, 255).astype(np.uint8)
    h, w, ch = px.shape
    if ch == 4:
        px = px.copy()
        px[px[..., 3] < 3] = 0
        # colours under see-through parts must match their surroundings, or the smaller sizes of the picture get dark rims
        solid = px[..., 3] > 0
        if solid.any() and not solid.all():
            at = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
            fill = px[..., :3][tuple(at)]
            px[..., :3] = np.where(solid[..., None], px[..., :3], fill)
        flat = px.reshape(-1, 4).astype(np.float32) * np.array([1, 1, 1, 1.0], np.float32)
    else:
        flat = px.reshape(-1, 3).astype(np.float32)
    pal, idx = quantise(flat, colours)
    raw = np.clip(np.round(pal), 0, 255).astype(np.uint8)
    raw = np.concatenate([raw, np.zeros((256 - len(raw), ch), np.uint8)]).tobytes() + idx.astype(np.uint8).tobytes()
    z = zstd.compress(raw, level=19)
    head = dict(w=w, h=h, size=len(raw))
    if ch == 4:
        head['a'] = 1
    head.update(meta or {})
    text = json.dumps(head, separators=(',', ':')) + '\n' + base64.b64encode(z).decode()
    for old in OUT.glob(f'skin_{name}~*.txt'):
        old.unlink()
    parts = [text[i:i + 190000] for i in range(0, len(text), 190000)]
    for i, p in enumerate(parts):
        (OUT / (f'skin_{name}.txt' if i == 0 else f'skin_{name}~{i + 1}.txt')).write_text(p)
    if '--sheet' in sys.argv:
        SHEET.mkdir(parents=True, exist_ok=True)
        Image.fromarray(pal_image(pal, idx, h, w, ch), 'RGBA' if ch == 4 else 'RGB').save(SHEET / f'{name}.png')
    return len(text)


def pal_image(pal, idx, h, w, ch):
    return np.clip(np.round(pal), 0, 255).astype(np.uint8)[idx].reshape(h, w, ch)


def quantise(flat, colours):
    """At most this many colours: boxes split at their widest side, then a few rounds of moving each colour to its own middle."""
    r = R(1)
    pick = flat[r.choice(len(flat), min(len(flat), 60000), replace=False)]
    uniq = np.unique(flat.astype(np.uint8), axis=0) if len(flat) < 3000000 else None
    if uniq is not None and len(uniq) <= colours:
        pal = uniq.astype(np.float32)
    else:
        boxes = [pick]
        while len(boxes) < colours:
            score = [np.ptp(b, axis=0).max() * np.log(2 + len(b)) if len(b) > 1 else 0 for b in boxes]
            k = int(np.argmax(score))
            if score[k] <= 0:
                break
            b = boxes.pop(k)
            ax = int(np.argmax(np.ptp(b, axis=0)))
            b = b[np.argsort(b[:, ax], kind='stable')]
            m = len(b) // 2
            boxes += [b[:m], b[m:]]
        pal = np.array([b.mean(0) for b in boxes], np.float32)
        for _ in range(4):
            near = cKDTree(pal).query(pick, workers=2)[1]
            n = np.bincount(near, minlength=len(pal))
            for c in range(pal.shape[1]):
                s = np.bincount(near, pick[:, c], minlength=len(pal))
                pal[:, c] = np.where(n > 0, s / np.maximum(n, 1), pal[:, c])
    idx = cKDTree(pal).query(flat, workers=2)[1]
    return pal, idx


SKINS = {}


def skin(f):
    SKINS[f.__name__] = f
    return f


# ---- ground -----------------------------------------------------------------------------------------------------------------
@skin
def asphalt():
    """1.5 m of road: broken stone of 5 to 11 mm in a dark binder, polished on top. Grey, to be tinted by the points of the road."""
    n = 512
    r = R(2)
    y, x = grid(n, n)
    g, warm = np.full((n, n), 78.0) + 9 * band(n, n, 60, 210, 6), np.zeros((n, n))
    # fine stone first, then the larger ones on top; each lies at its own height in the binder
    for k, (count, big, share) in enumerate([(37500, 1.25, .8), (13000, 1.95, .62), (3750, 2.75, .5)]):
        p = r.random((count, 2)) * n
        d, i = cKDTree(p, boxsize=[n, n]).query(np.stack([y.ravel(), x.ravel()], 1), workers=2)
        d, i = d.reshape(n, n), i.reshape(n, n)
        rad = big * (.6 + .6 * r.random(count))
        kind = r.random(count)
        tone = 116 + 15 * r.normal(0, 1, count)
        tone = np.where(kind > .955, 172 + 22 * r.random(count), tone)
        tone = np.where(kind < .12, 86 + 14 * r.random(count), tone)
        on = smooth(1.12, .72, d / rad[i]) * (r.random(count) < share)[i] * (.55 + .45 * r.random(count))[i]
        g = g * (1 - .22 * smooth(1.5, 1.05, d / rad[i]) * (on > 0)) * (1 - on) + tone[i] * on
        warm = warm * (1 - on) + (r.normal(0, 1, count) * 3.4)[i] * on
    g = g * (1 + .03 * cloud(n, n, 3, 1.0, 3, 40))
    # a few open pores
    g *= 1 - .4 * smooth(2.2, 3.0, band(n, n, 45, 110, 5))
    return np.stack([g + warm, g + warm * .3, g - warm * .6], 2) * 1.62, 48, 1.5, 1.5


@skin
def grass():
    """2 m of mown grass, blades of 3 to 6 cm lying every way, with dry ones and a little earth between them."""
    n = 512
    r = R(11)
    big, mid = cloud(n, n, 12, 1.2, 2, 8), cloud(n, n, 13, 1.0, 4, 40)
    dry = cloud(n, n, 14, 1.1, 3, 40)
    items = []
    N = 34000
    x, y = r.random(N) * n, r.random(N) * n
    a = r.random(N) * 2 * np.pi
    l = 5 + 9 * r.random(N) ** 1.4
    lift = r.random(N)
    tone = r.normal(0, 1, N)
    yellow = r.random(N)
    ix, iy = x.astype(int) % n, y.astype(int) % n
    order = np.argsort(np.arange(N) / N * .9 + lift * .25)
    for k in order:
        depth = .50 + .50 * min(1, (k / N) * .75 + lift[k] * .4)
        s = 1 + .09 * tone[k] + .05 * mid[iy[k], ix[k]]
        q = yellow[k] - .035 * dry[iy[k], ix[k]]
        c = (124, 124, 70) if q < .07 else (104, 118, 58) if q < .22 else (112, 134, 66) if q > .9 else (84, 106, 48)
        c = np.clip(np.array(c) * depth * s * 1.16, 0, 255).astype(int)
        items.append((x[k], y[k], np.cos(a[k]) * l[k], np.sin(a[k]) * l[k], (int(c[0]), int(c[1]), int(c[2]), 255), 2 if lift[k] > .22 else 3))
    im = strokes(n, n, items)
    soil = Image.new('RGBA', im.size, (44, 54, 26, 255))
    soil.alpha_composite(im)
    px = np.asarray(soil.convert('RGB').resize((n, n), Image.LANCZOS), float)
    return px * (1.40 + .042 * big + .042 * mid)[..., None], 160, 2, 2


@skin
def gravel():
    """1.6 m of round stones of 8 to 20 mm, raked along the road in ridges 16 cm apart."""
    n = 512
    r = R(21)
    tones = np.array([[176, 161, 136], [152, 140, 121], [198, 186, 163], [130, 120, 106], [208, 200, 184], [146, 117, 90], [168, 158, 146], [120, 112, 104]], float)
    out = np.zeros((n, n, 3)) + rgb(96, 84, 68)
    y, x = grid(n, n)
    for layer, (count, big) in enumerate([(26000, 2.0), (11000, 2.7), (3400, 3.5)]):
        d, i, p = cells(n, n, count, 22 + layer, 1)
        d, i = d[..., 0] if d.ndim == 3 else d, i[..., 0] if i.ndim == 3 else i
        m = len(p)
        rad = big * (.62 + .5 * r.random(m))
        keep = r.random(m) < (1, .72, .5)[layer]
        turn, flat = r.random(m) * np.pi, .72 + .28 * r.random(m)
        c = tones[r.integers(0, len(tones), m)] * (.88 + .24 * r.random((m, 1)))
        dx, dy = (x - p[i, 1] + n / 2) % n - n / 2, (y - p[i, 0] + n / 2) % n - n / 2
        cs, sn = np.cos(turn[i]), np.sin(turn[i])
        u, v = (dx * cs + dy * sn) / rad[i], (dy * cs - dx * sn) / (rad[i] * flat[i])
        q = u * u + v * v
        inside = (q < 1) & keep[i]
        z = np.sqrt(np.clip(1 - q, 0, 1))
        # light on a round stone, and the shadow it throws on what lies below
        nx, ny = (u * cs - v * sn), (u * sn + v * cs)
        lit = np.clip(-.45 * nx - .58 * ny + .68 * z, 0, 1) * .85 + .34
        sh = nd.gaussian_filter(np.roll(inside.astype(float), (1, 1), (0, 1)), .8, mode='wrap')
        out *= (1 - .5 * sh)[..., None]
        soft = smooth(1, .8, q)[..., None] * inside[..., None]
        out = out * (1 - soft) + c[i] * lit[..., None] * soft
    ridge = np.sin(y / n * 2 * np.pi * 10 + .8 * cloud(n, n, 28, 1.4, 1, 20))
    return out * (1 + .12 * ridge + .04 * cloud(n, n, 29, 1.0, 3, 60))[..., None] * 1.06, 200, 1.6, 1.6


@skin
def turf():
    """50 cm of artificial grass, as laid behind kerbs: short stiff fibres in rows."""
    n = 256
    r = R(31)
    items = []
    N = 6500
    x, y = r.random(N) * n, (np.floor(r.random(N) * 32) + r.normal(0, .16, N) + .5) * 8
    for k in range(N):
        t = r.random()
        c = mix(rgb(30, 74, 38), rgb(78, 142, 66), min(1, k / N * .6 + t * .55))
        items.append((x[k], y[k], r.normal(0, 2.6), -3 - 5 * r.random(), (int(c[0]), int(c[1]), int(c[2]), 255), 2))
    base = Image.new('RGBA', (n * 2, n * 2), (22, 48, 28, 255))
    base.alpha_composite(strokes(n, n, items))
    px = np.asarray(base.convert('RGB').resize((n, n), Image.LANCZOS), float)
    return px * (1.35 + .06 * band(n, n, 3, 14, 32))[..., None], 96, .5, .5


@skin
def earth():
    """3 m of dry sand and earth with small stones. Grey-brown, to be tinted."""
    n = 512
    d, i, p = cells(n, n, 5200, 41)
    r = R(42)
    on = r.random(len(p)) < .3
    rad = 1.2 + 2.6 * r.random(len(p)) ** 2
    h = np.where(on[i[..., 0]], np.sqrt(np.clip(1 - (d[..., 0] / rad[i[..., 0]]) ** 2, 0, 1)) * rad[i[..., 0]] * .7, 0)
    h = h + 3.4 * cloud(n, n, 43, 1.7, 3) + .35 * band(n, n, 90, 230, 44)
    v = 178 * (.42 + .58 * shade(h, .3)) * (1 + .04 * band(n, n, 60, 220, 45) + .05 * cloud(n, n, 46, 1.2, 2))
    return np.stack([v * 1.03, v * .97, v * .88], 2), 96, 3, 3


@skin
def slab():
    """4 m of plain poured concrete: pit lane, paddock, walls of buildings. Light grey, to be tinted."""
    n = 512
    v = 196 + 7 * band(n, n, 2, 7, 51) + 6 * band(n, n, 9, 40, 52) + 5 * band(n, n, 80, 240, 53)
    d, i, p = cells(n, n, 2600, 54)
    hole = R(55).random(len(p)) < .16
    v = v - 46 * (hole[i[..., 0]] & (d[..., 0] < 1.25))
    v = v - 14 * smooth(1.7, 3.2, band(n, n, 3, 11, 56))
    return np.stack([v, v * .985, v * .955], 2), 48, 4, 4


# ---- paint and wear ---------------------------------------------------------------------------------------------------------
@skin
def kerb():
    """2 m along by 1.4 m across of painted concrete: roller marks, tyre scuffs along the road, chips. White, to be tinted. Track side on top."""
    h, w = 384, 512
    y, x = grid(h, w)
    v = y / h
    k = 232 + 4 * band(h, w, 60, 150, 61) + 5 * band(h, w, 4, 16, 62)
    # rubber dragged along, most of it on the first half
    smear = np.zeros((h, w))
    r = R(63)
    for _ in range(26):
        at, wide, dark = r.random() ** 1.5 * h * .9, 4 + 26 * r.random(), .10 + .34 * r.random() ** 2
        wob = 5 * np.sin(x / w * 2 * np.pi * r.integers(1, 3) + r.random() * 6)
        smear = np.maximum(smear, dark * np.exp(-(((y - at - wob) / wide) ** 2)) * smooth(-1.1, 1.0, band(h, w, 1.5, 5, r.integers(1e6), 1.0)))
    streak = np.clip(.62 + .38 * band(h, w, 30, 130, 64, 14), 0, 1.4)
    k = k * (1 - np.clip(smear * streak, 0, .7))
    px = np.stack([k, k * .99, k * .965], 2)
    chip = smooth(2.15, 2.5, band(h, w, 18, 60, 65) + .45 * band(h, w, 3, 8, 66)) * (1 - .4 * v)
    px = mix(px, rgb(138, 133, 124) * (1 + .06 * band(h, w, 40, 120, 67))[..., None], np.clip(chip, 0, 1)[..., None])
    dirt = smooth(.86, 1, v) * .28 + smooth(.05, 0, v) * .12
    return px * (1 - dirt[..., None] * np.array([.8, .9, 1.1])), 96, 2, 1.4


# strips of the marks picture: name → first row, rows, metres across. All of them repeat every 8 m along the road.
MARKS = {}


@skin
def marks():
    """What lies on the road, see-through, in strips that run along it: tyre marks, rubber, crumbs, dust, joints, sealed cracks, worn lines."""
    W, H = 1024, 1024
    out = np.zeros((H, W, 4))
    MARKS.clear()
    top = 4

    def strip(name, rows, metres, color, alpha):
        nonlocal top
        out[top:top + rows, :, :3] = color if np.ndim(color) == 3 else rgb(*color)
        out[top:top + rows, :, 3] = np.clip(alpha, 0, 1) * 255
        MARKS[name] = [top, rows, metres]
        top += rows + 10

    def tyre(rows, metres, wide, seed, strength, broken, tracks=(0,)):
        y, x = grid(rows, W)
        o = (y / rows - .5) * metres
        a = np.zeros((rows, W))
        fibre = band(rows, W, 6, 40, seed, 40)
        gaps = smooth(-1.7 + broken, -.3 + broken, wave(W, 2, 14, seed + 1, .7)[None, :] + .28 * fibre + .12 * band(rows, W, 12, 40, seed + 2))
        for t in tracks:
            e = np.abs(o - t) / (wide / 2)
            # a tyre presses hardest at its shoulders
            a = np.maximum(a, smooth(1.05, .82, e + .05 * fibre) * (.66 + .34 * smooth(.35, .85, e)))
        return a * np.clip(.78 + .2 * fibre, .25, 1.2) * gaps * strength

    dark = (17, 17, 18)
    strip('skid', 72, .52, dark, tyre(72, .52, .38, 71, .74, 0))
    strip('scuff', 72, .52, dark, tyre(72, .52, .36, 74, .42, .55))
    strip('pair', 112, 2.3, dark, tyre(112, 2.3, .36, 77, .5, .1, (-.8, .8)))
    y, x = grid(84, W)
    e = np.abs(y / 84 - .5) * 2
    strip('band', 84, 3.4, (20, 20, 21), smooth(1, .25, e) * np.clip(.24 + .07 * band(84, W, 5, 30, 80, 60) + .04 * band(84, W, 1, 4, 81), 0, .8))

    def crumbs(rows, count, spread, lo, hi, small, big, seed, one_side=False):
        """Many small bits lying loose, more of them in the middle (or near the top edge). Returns colour and cover."""
        r = R(seed)
        im = Image.new('RGBA', (W * 2, rows * 2), (*[int((a + b) / 2) for a, b in zip(lo, hi)], 0))
        d = ImageDraw.Draw(im)
        for _ in range(count):
            cx = r.random() * W
            cy = abs(r.normal(0, 1)) * spread + 2 if one_side else rows / 2 + r.normal(0, 1) * spread
            l, t, f = small + (big - small) * r.random() ** 3, r.random() * np.pi, r.random()
            c = tuple(int(a + (b - a) * f) for a, b in zip(lo, hi)) + (255,)
            for ox in (0, W, -W):
                if -8 < cx + ox < W + 8:
                    d.line([((cx + ox - l * np.cos(t)) * 2, (cy - l * .6 * np.sin(t)) * 2), ((cx + ox + l * np.cos(t)) * 2, (cy + l * .6 * np.sin(t)) * 2)], fill=c, width=2 + int(2 * r.random() ** 3))
        q = np.asarray(im.resize((W, rows), Image.BOX), float)
        c = np.asarray(im.convert('RGB').resize((W, rows), Image.BOX), float)
        al = q[..., 3] / 255
        base = np.array([(a + b) / 2 for a, b in zip(lo, hi)])
        return np.where(al[..., None] > .02, np.clip((c - base * (1 - al[..., None])) / np.maximum(al, .02)[..., None], 0, 255), base), al

    c, a = crumbs(100, 4200, 18, (16, 16, 16), (40, 38, 37), .5, 2.9, 82)
    strip('crumbs', 100, 2.4, c, a * .72)
    c, a = crumbs(96, 1500, 26, (104, 92, 76), (206, 194, 172), .5, 1.6, 95, True)
    strip('stones', 96, 1.4, c, a)
    y, x = grid(64, W)
    e = np.abs(y / 64 - .5) * 2
    strip('dust', 64, 2.6, (168, 148, 116), smooth(1, .2, e) * np.clip(.32 + .13 * cloud(64, W, 84, 1.1), 0, .7))
    y, x = grid(26, W)
    wob = .9 * wave(W, 2, 24, 86)[None, :]
    e = np.abs(y - 13 - wob)
    strip('joint', 26, .16, (26, 26, 27), np.maximum(smooth(2.6, .8, e) * .85, smooth(9, 3, e) * .16) * smooth(-2.2, -.8, wave(W, 4, 60, 87, .5))[None, :])
    y, x = grid(44, W)
    wob = 4.5 * wave(W, 1, 7, 88)[None, :] + .7 * wave(W, 10, 60, 89, .5)[None, :]
    wide = 7.5 + 1.1 * wave(W, 3, 40, 90, .6)[None, :]
    strip('seal', 44, .22, (15, 15, 16), smooth(wide + 1, wide - 1, np.abs(y - 22 - wob)) * .9)
    r = R(91)
    im = Image.new('L', (W * 2, 160), 0)
    d = ImageDraw.Draw(im)
    for _ in range(30):
        px, py, t = r.random() * W, 10 + 60 * r.random(), r.normal(0, .9)
        for _ in range(26):
            qx, t = px + 5 * np.cos(t), t * .82 + r.normal(0, .5)
            qy = np.clip(py + 5 * np.sin(t), 5, 75)
            for ox in (0, W, -W):
                d.line([((px + ox) * 2, py * 2), ((qx + ox) * 2, qy * 2)], fill=230, width=2)
            px, py = qx, qy
    strip('cracks', 80, 1.2, (30, 30, 31), np.asarray(im.resize((W, 80), Image.LANCZOS), float) / 255 * .8)
    y, x = grid(56, W)
    e = np.abs(y / 56 - .5) * 2
    strip('oil', 56, .9, (24, 23, 22), smooth(1, .1, e) * np.clip(.18 + .30 * smooth(.6, 2.2, band(56, W, 1.5, 7, 94)), 0, .6))
    # the ragged edge where grass grows over the tarmac: solid at the top, single blades towards the bottom
    rows = 88
    r = R(96)
    im = Image.new('RGBA', (W * 2, rows * 2), (62, 76, 34, 0))
    d = ImageDraw.Draw(im)
    edge = 30 + 7 * wave(W * 2, 3, 60, 97, .8)
    for q in range(W * 2):
        d.line([(q, 0), (q, max(4, edge[q]))], fill=(58, 70, 32, 255))
    for q in range(9000):
        cx, u = r.random() * W * 2, r.random()
        cy = max(0, edge[int(cx)] * (.1 + u * 1.0))
        t, l = r.normal(np.pi / 2, .75), 9 + 26 * r.random() ** 2
        c = np.array([84, 106, 48]) if r.random() > .25 else np.array([124, 122, 70])
        c = (c * (.6 + .5 * r.random())).astype(int)
        for ox in (0, W * 2, -W * 2):
            if -30 < cx + ox < W * 2 + 30:
                d.line([(cx + ox, cy), (cx + ox + l * np.cos(t), cy + l * np.sin(t))], fill=(*map(int, c), 255), width=2)
    q = np.asarray(im.resize((W, rows), Image.LANCZOS), float)
    strip('fringe', rows, .7, q[..., :3], q[..., 3] / 255)
    assert top <= H, top
    return out, 256, 8, H / 128, dict(strips={k: [round(v[0] / H, 5), round((v[0] + v[1]) / H, 5), v[2]] for k, v in MARKS.items()})


# ---- barriers ---------------------------------------------------------------------------------------------------------------
@skin
def armco():
    """4 m by 1 m of steel barrier: three beams one above the other, a lap joint with bolts at every post, zinc, dirt and scrapes. Top on top."""
    W, H = 1024, 256
    y, x = grid(H, W)
    v = y / H
    k = 176 + 5 * band(H, W, 14, 60, 101) + 4 * band(H, W, 2, 9, 102) + 3 * band(H, W, 40, 100, 103, 20)
    px = np.stack([k * .985, k, k * 1.02], 2)
    beam, inb = np.floor(v * 3), v * 3 % 1
    gap = smooth(.05, .012, np.minimum(inb, 1 - inb))
    # shade in the folds of the beam and under its lips
    px *= (1 - .20 * np.exp(-(((inb - .5) / .10) ** 2)) - .13 * smooth(.62, 1, inb))[..., None]
    for post in (0, .5):
        d = np.abs((x / W - post + .5) % 1 - .5) * 4
        if post == 0:
            # one beam laps over the next: a thin edge with its shadow
            e = ((x / W + .5) % 1 - .5) * 4
            px *= (1 - .42 * np.exp(-(((e - .16) / .012) ** 2)) + .16 * np.exp(-(((e - .145) / .008) ** 2)))[..., None]
        for b in range(3):
            for ox, oy in (((-.1, .27), (-.1, .73), (.1, .27), (.1, .73), (0, .5)) if post == 0 else ((0, .5),)):
                q = np.hypot((((x / W - post + .5) % 1 - .5) * 4 - ox) / .017, ((v * 3 - b - oy) / 3) / .017)
                px = mix(px, rgb(206, 208, 210), (smooth(1, .8, q))[..., None])
                px *= (1 - .5 * np.exp(-(((q - 1.12) / .16) ** 2)))[..., None]
    # rust and grime that ran down, scrapes along the beams with the colours of what hit them
    run = band(H, W, 3, 40, 104, 1)[0][None, :] * .6 + band(H, W, 10, 60, 105)[0][None, :] * .4
    px *= (1 - .10 * smooth(.4, 2, run) * (.4 + .6 * inb) - .16 * smooth(.72, 1, v))[..., None]
    r = R(106)
    for _ in range(46):
        at, wide, x0, l = r.random() * H, 1 + 3.5 * r.random() ** 2, r.random(), .04 + .3 * r.random() ** 2
        u = (x / W - x0) % 1 / l
        m = np.exp(-(((y - at) / wide) ** 2)) * (u < 1) * smooth(0, .12, u) * smooth(1, .5, u) * np.clip(.7 + .4 * band(H, W, 20, 90, int(r.integers(1e6)), 30), 0, 1)
        c = [rgb(58, 58, 60), rgb(214, 216, 218), rgb(46, 46, 48), rgb(150, 60, 52), rgb(70, 86, 120)][int(r.choice(5, p=[.42, .34, .12, .06, .06]))]
        px = mix(px, c, (m * (.25 + .5 * r.random()))[..., None])
    return mix(px, rgb(30, 31, 33), (gap * .9)[..., None]), 128, 4, 1


@skin
def wall():
    """6 m by 1.1 m of precast concrete barrier: joints between blocks, lifting holes, rain streaks, tyre scrapes. Light grey. Top on top."""
    W, H = 1024, 192
    y, x = grid(H, W)
    v = y / H
    k = 188 + 6 * band(H, W, 2, 8, 111) + 5 * band(H, W, 10, 60, 112) + 4 * band(H, W, 60, 100, 113)
    d, i, p = cells(H, W, 1500, 114)
    k = k - 50 * ((R(115).random(len(p)) < .2)[i[..., 0]] & (d[..., 0] < 1.2))
    run = band(H, W, 6, 60, 116)[0][None, :]
    k = k - 15 * smooth(.2, 2, run) * smooth(1, .1, v) - 26 * smooth(.8, 1, v) - 9 * smooth(.1, 0, v)
    px = np.stack([k, k * .985, k * .95], 2)
    r = R(117)
    for _ in range(40):
        at, wide, x0, l = (.38 + .5 * r.random()) * H, 1.5 + 9 * r.random() ** 2, r.random(), .05 + .4 * r.random() ** 2
        u = (x / W - x0) % 1 / l
        m = np.exp(-(((y - at) / wide) ** 2)) * (u < 1) * smooth(0, .1, u) * smooth(1, .4, u) * np.clip(.66 + .45 * band(H, W, 14, 80, int(r.integers(1e6)), 30), 0, 1)
        px = mix(px, rgb(48, 47, 47), (m * (.18 + .5 * r.random()))[..., None])
    for hole in (.2, .8):
        q = np.hypot(((x / W - hole) * 6) / .05, ((v - .3) * 1.1) / .05)
        px = mix(px, rgb(56, 54, 52), smooth(1, .75, q)[..., None])
        px *= (1 - .22 * smooth(.02, .0, np.abs((x / W - hole) * 6)) * smooth(.34, .5, v) * smooth(1, .5, v))[..., None]
    e = np.abs((x / W + .5) % 1 - .5) * 6
    px *= (1 - .75 * smooth(.022, .008, e) - .14 * smooth(.10, .02, e))[..., None]
    return px, 96, 6, 1.1


@skin
def wire():
    """60 cm of woven wire, see-through: diamonds of 5 by 6 cm, wire of 3.5 mm. Repeats every way."""
    n, s = 512, 3
    N = n * s
    y, x = np.mgrid[0:N, 0:N] / N
    a = np.zeros((N, N))
    lit = np.zeros((N, N))
    for sg in (1, -1):
        q = (x * 12 + sg * y * 10) % 1
        d = np.abs(q - .5) / np.hypot(12, 10) * .6
        on = d < .00185
        # wires pass over and under each other
        over = (np.floor(x * 12) + np.floor(y * 10)) % 2 == (0 if sg > 0 else 1)
        lit = np.where(on & (over | (a == 0)), .55 + .45 * np.clip(1 - d / .00185, 0, 1) - (.12 if sg < 0 else 0), lit)
        a = np.where(on, 1, a)
    f = lambda q: q.reshape(n, s, n, s).mean((1, 3))
    al, li = f(a), f(lit * a)
    c = np.where(al > 0, li / np.maximum(al, 1e-6), .6) * 178
    return np.stack([c * .97, c, c * 1.02, np.clip(al * 1.15, 0, 1) * 255], 2), 48, .6, .6


@skin
def belt():
    """4 m by 1.1 m of the rubber belt in front of a tyre barrier: bolts with washers, sheet joints, scrapes. Light, to be tinted. Top on top."""
    W, H = 1024, 256
    y, x = grid(H, W)
    v = y / H
    k = 214 + 6 * band(H, W, 2, 8, 121) + 5 * band(H, W, 40, 120, 122, 6)
    # tyres behind press the sheet out a little
    k = k * (1 + .035 * np.cos(x / W * 2 * np.pi * 6.0) + .03 * np.cos(v * 2 * np.pi * 5))
    px = np.stack([k, k, k], 2)
    for bx in np.arange(12) / 12 + 1 / 24:
        for by in (.12, .5, .88):
            q = np.hypot((x / W - bx) * 4 / .03, (v - by) * 1.1 / .03)
            px = mix(px, rgb(120, 122, 125), smooth(1, .85, q)[..., None])
            px = mix(px, rgb(66, 67, 70), smooth(.5, .35, q)[..., None])
            px *= (1 - .4 * np.exp(-(((q - 1.15) / .2) ** 2)))[..., None]
    r = R(123)
    for _ in range(30):
        at, wide, x0, l = r.random() * H, 1.5 + 8 * r.random() ** 2, r.random(), .06 + .4 * r.random() ** 2
        u = (x / W - x0) % 1 / l
        m = np.exp(-(((y - at) / wide) ** 2)) * (u < 1) * smooth(0, .1, u) * smooth(1, .4, u) * np.clip(.66 + .45 * band(H, W, 14, 80, int(r.integers(1e6)), 30), 0, 1)
        px = mix(px, rgb(40, 40, 41), (m * (.25 + .5 * r.random()))[..., None])
    e = np.abs((x / W + .5) % 1 - .5) * 4
    return px * (1 - .7 * smooth(.014, .004, e) - .14 * smooth(.8, 1, v))[..., None], 64, 4, 1.1


@skin
def tyres():
    """1.3 m of a tyre barrier from above, two by two stacks: black rings with tread and dark holes."""
    n = 256
    y, x = grid(n, n)
    u, v = (x / n * 2) % 1 - .5, (y / n * 2) % 1 - .5
    d = np.hypot(u, v) * .65 / .325
    a = np.arctan2(v, u)
    k = np.full((n, n), 9.0)
    side = (d < 1) & (d > .56)
    z = (d - .78) / .22
    k = np.where(side, 40 + 18 * np.clip(1 - z * z, 0, 1) * (.8 + .4 * np.clip(-.5 * u - .6 * v, -.5, .5) * 2) + 4 * np.sin(d * 130), k)
    k = np.where(side & (d > .93), k * (.78 + .22 * (np.sin(a * 46) > 0)), k)
    k = np.where(d <= .56, 10 + 12 * smooth(.3, .56, d), k)
    k = k * (1 + .06 * band(n, n, 20, 80, 131)) + 5 * smooth(.5, 2, band(n, n, 2, 8, 132))
    return np.stack([k, k, k * 1.02], 2), 48, 1.3, 1.3


# ---- lettering --------------------------------------------------------------------------------------------------------------
def font(name, size):
    return ImageFont.truetype(str(FONTS / name), size)


def word(d, box, text, f, fill, track=0):
    """Text in the middle of a box, with extra space between the letters."""
    x0, y0, x1, y1 = box
    w = sum(d.textlength(c, font=f) + track for c in text) - track
    a, b = f.getbbox('H')[1], f.getbbox('H')[3]
    x, y = (x0 + x1 - w) / 2, (y0 + y1) / 2 - (a + b) / 2
    for c in text:
        d.text((x, y), c, font=f, fill=fill)
        x += d.textlength(c, font=f) + track
    return w


def weather(px, seed, amount=1.0):
    h, w = px.shape[:2]
    k = 1 + amount * (.03 * cloud(h, w, seed, 1.2, 2) + .02 * band(h, w, 60, 200, seed + 1))
    return px * k[..., None]


@skin
def boards():
    """Eight printed boards of 8 m by 1 m, one below the other. AERO's own words; no outside brand."""
    W, H = 1024, 1024
    im = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(im)
    rows = [('#b8121a', '#f2f1ee', ['AERO', 'ENGINEERING'], 'TitilliumWeb-Bold.ttf', 84, 6),
            ('#101214', '#f2f1ee', ['AERO LAB', 'WIND TUNNEL'], 'Oswald-Bold.ttf', 74, 5),
            ('#e9e8e4', '#101214', ['AERO', 'TELEMETRY'], 'Montserrat-Black.ttf', 72, 0),
            ('#0f3d78', '#f2f1ee', ['POWER UNIT', 'LAB'], 'TitilliumWeb-Bold.ttf', 80, 3),
            ('#e3b21b', '#17181a', ['DYNAMICS', 'LAB'], 'Oswald-Bold.ttf', 76, 6),
            ('#14633a', '#f2f1ee', ['PIT WALL', 'STRATEGY'], 'Montserrat-Black.ttf', 64, 0),
            ('#e9e8e4', '#b8121a', ['AERO', 'AERO', 'AERO'], 'TitilliumWeb-Bold.ttf', 92, 12),
            ('#17181a', '#e3b21b', ['LAP TIME', 'LIBRARY'], 'Oswald-Bold.ttf', 74, 5)]
    for i, (bg, fg, words, f, size, track) in enumerate(rows):
        y = i * 128
        d.rectangle([0, y, W, y + 128], fill=bg)
        text = '  '.join(words) if words[0] != words[-1] else words[0]
        n = 2
        while sum(d.textlength(c, font=font(f, size)) + track for c in text) > W / n * .86:
            size -= 2
        for k in range(n):
            word(d, (W / n * k, y, W / n * (k + 1), y + 126), text, font(f, size), fg, track)
        # hems and eyelets of the printed cloth, seams between the panels
        d.line([(0, y + 3), (W, y + 3)], fill=tuple(int(c * .8) for c in ImageColor.getrgb(bg)), width=2)
        for x in range(32, W, 64):
            for yy in (y + 8, y + 119):
                d.ellipse([x - 2, yy - 2, x + 2, yy + 2], fill='#8d8f91')
        for x in (0, W // 2):
            d.line([(x, y), (x, y + 128)], fill='#3a3b3d', width=2)
    px = weather(np.asarray(im, float), 141)
    y, x = grid(H, W)
    v = (y % 128) / 128
    return px * (1 - .12 * smooth(.78, 1, v) - .1 * smooth(.06, 0, v))[..., None], 128, 8, 8


NAMES = {'albert-park': 'ALBERT PARK', 'baku': 'BAKU CITY CIRCUIT', 'barcelona': 'BARCELONA-CATALUNYA', 'cota': 'CIRCUIT OF THE AMERICAS', 'hungaroring': 'HUNGARORING',
         'interlagos': 'INTERLAGOS', 'jeddah': 'JEDDAH CORNICHE', 'las-vegas': 'LAS VEGAS STRIP', 'lusail': 'LUSAIL', 'madring': 'MADRING', 'marina-bay': 'MARINA BAY',
         'mexico-city': 'HERMANOS RODRIGUEZ', 'miami': 'MIAMI', 'monaco': 'MONACO', 'montreal': 'GILLES VILLENEUVE', 'monza': 'MONZA', 'red-bull-ring': 'SPIELBERG',
         'sakhir': 'SAKHIR', 'sepang': 'SEPANG', 'shanghai': 'SHANGHAI', 'silverstone': 'SILVERSTONE', 'spa': 'SPA-FRANCORCHAMPS', 'suzuka': 'SUZUKA',
         'yas-marina': 'YAS MARINA', 'zandvoort': 'ZANDVOORT'}


@skin
def names():
    """The name of every circuit, white on black, one line of 8 m by 1/3 m each."""
    W, H = 1024, 1024
    im = Image.new('RGB', (W, H), '#121315')
    d = ImageDraw.Draw(im)
    rows = {}
    for i, (k, v) in enumerate(sorted(NAMES.items())):
        f = font('Montserrat-Black.ttf', 30)
        w = d.textlength(v, font=f)
        n = 1 if w > 480 else 2
        for q in range(n):
            word(d, (W / n * q, i * 40, W / n * (q + 1), i * 40 + 40), v, f, '#f0efec', 2)
        rows['["' + k + '"]'] = [round((i * 40 + 1) / H, 5), round((i * 40 + 39) / H, 5)]
    return np.asarray(im, float), 32, 8, 8, dict(rows=rows)


@skin
def signs():
    """Sixty-four signs, 8 by 8: numbers 1 to 30 white on black, the same black on white from 33 on, then distance boards and symbols."""
    N, C = 1024, 128
    im = Image.new('RGB', (N, N), '#121315')
    d = ImageDraw.Draw(im)
    f = font('Oswald-Bold.ttf', 92)

    def cell(i, bg, text='', fg='#f2f1ee', ff=None, rim=None):
        x, y = i % 8 * C, i // 8 * C
        d.rectangle([x, y, x + C - 1, y + C - 1], fill=bg)
        if rim:
            d.rectangle([x + 5, y + 5, x + C - 6, y + C - 6], outline=rim, width=4)
        word(d, (x, y, x + C, y + C), text, ff or f, fg)
        return x, y
    for i in range(32):
        cell(i, '#121315', str(i + 1), rim='#f2f1ee')
    for i in range(22):
        cell(32 + i, '#e9e8e4', str(i + 1), '#121315', rim='#121315')
    for i, t in enumerate(['50', '100', '150', '200', '300']):
        x, y = cell(54 + i, '#f2f1ee', t, '#121315', font('Oswald-Bold.ttf', 74 if len(t) < 3 else 62))
        d.rectangle([x, y, x + C - 1, y + 13], fill='#c2141c')
        d.rectangle([x, y + C - 14, x + C - 1, y + C - 1], fill='#c2141c')
    cell(59, '#1e7a3c', 'PIT', '#f2f1ee', font('Oswald-Bold.ttf', 66))
    x, y = cell(60, '#1d5fb0')
    d.polygon([(x + 64, y + 18), (x + 106, y + 66), (x + 78, y + 66), (x + 78, y + 108), (x + 50, y + 108), (x + 50, y + 66), (x + 22, y + 66)], fill='#f2f1ee')
    x, y = cell(61, '#1e8a45')
    d.rectangle([x + 54, y + 24, x + 74, y + 104], fill='#f2f1ee')
    d.rectangle([x + 24, y + 54, x + 104, y + 74], fill='#f2f1ee')
    x, y = cell(62, '#c2141c')
    d.rectangle([x + 46, y + 30, x + 82, y + 108], fill='#f2f1ee')
    d.rectangle([x + 54, y + 18, x + 74, y + 30], fill='#f2f1ee')
    # hazard stripes
    x, y = 7 * C, 7 * C
    for yy in range(C):
        for xx in range(0, C):
            im.putpixel((x + xx, y + yy), (227, 178, 27) if ((xx + yy) // 16) % 2 else (20, 21, 23))
    return np.asarray(im, float), 64, 8, 8


# ---- people and buildings --------------------------------------------------------------------------------------------------
SKIN = ['#e8b996', '#d69f78', '#b97f57', '#8d5a3a', '#5f3b26', '#f0c8a8']
HAIR = ['#1c1714', '#3a2618', '#6b4526', '#a87c45', '#77706a', '#120f0e']
SHIRT = ['#c8141c', '#c8141c', '#e9e8e4', '#15171a', '#15171a', '#2a2d33', '#1d3f86', '#0b6e63', '#e9761c', '#f0c22a', '#7fb7d8', '#8c9096', '#d8d2c4', '#3a5a38', '#6d1f2c', '#b7c7d2', '#5b4a86']


def tone(c, k):
    r = ImageColor.getrgb(c) if isinstance(c, str) else c
    return tuple(int(min(255, max(0, v * k))) for v in r[:3]) + (255,)


def spectator(d, x, y, u, r, standing=False):
    """One person seen from the front. x: middle, y: where they sit, u: pixels in a metre."""
    skin, hair, shirt = [c[int(r.integers(len(c)))] for c in (SKIN, HAIR, SHIRT)]
    legs = ['#23262c', '#3a4a66', '#b8a888', '#4a4d52', '#15171a'][int(r.integers(5))]
    w, tall = u * (.205 + .03 * r.random()), u * (.54 + .07 * r.random())
    lean = u * r.normal(0, .02)
    up = u * .34 if standing else 0
    # legs, then arms, body, head: far things first
    for sx in (-1, 1):
        kx = x + sx * w * .55
        d.rounded_rectangle([kx - u * .075, y - up - u * .02, kx + u * .075, y + u * .4], u * .05, fill=tone(legs, .8 if sx < 0 else .95))
        d.ellipse([kx - u * .07, y + u * .36, kx + u * .07, y + u * .44], fill=tone('#1b1b1d', 1))
    y -= up
    top = y - tall
    pose = r.random()
    d.polygon([(x - w * .82, y + u * .04), (x + w * .82, y + u * .04), (x + w + lean, top + u * .10), (x + w * .6 + lean, top + u * .02), (x - w * .6 + lean, top + u * .02), (x - w + lean, top + u * .10)], fill=tone(shirt, .92))
    d.polygon([(x + w * .25, y + u * .04), (x + w * .82, y + u * .04), (x + w + lean, top + u * .10), (x + w * .55 + lean, top + u * .03)], fill=tone(shirt, .7))
    if r.random() < .35:
        c = tone(SHIRT[int(r.integers(len(SHIRT)))], 1)
        d.rectangle([x - w * .5, top + u * .2, x + w * .4, top + u * .27], fill=c)
    hx, hy = x + lean * 1.4, top - u * .10
    for sx in (-1, 1):
        sh = (x + sx * w + lean, top + u * .11)
        if pose < .10 or (pose < .2 and sx > 0):
            el, ha = (sh[0] + sx * u * .13, sh[1] - u * .10), (sh[0] + sx * u * .08, sh[1] - u * .36)
        elif pose < .34:
            el, ha = (sh[0] + sx * u * .05, sh[1] + u * .22), (hx + sx * u * .07, hy + u * .02)
        else:
            el, ha = (sh[0] + sx * u * .05, sh[1] + u * .24), (x + sx * w * .35, y - u * .02)
        d.line([sh, el], fill=tone(shirt, .85 if sx < 0 else .66), width=max(2, int(u * .095)))
        d.line([el, ha], fill=tone(skin, .9 if sx < 0 else .75), width=max(2, int(u * .07)))
        d.ellipse([ha[0] - u * .04, ha[1] - u * .04, ha[0] + u * .04, ha[1] + u * .04], fill=tone(skin, .95))
    d.rectangle([hx - u * .045, hy + u * .05, hx + u * .045, top + u * .06], fill=tone(skin, .72))
    d.ellipse([hx - u * .088, hy - u * .115, hx + u * .088, hy + u * .115], fill=tone(skin, 1))
    d.chord([hx - u * .088, hy - u * .115, hx + u * .088, hy + u * .115], -80, 80, fill=tone(skin, .84))
    q = r.random()
    if q < .5:
        cap = tone(SHIRT[int(r.integers(len(SHIRT)))], .95)
        d.pieslice([hx - u * .098, hy - u * .135, hx + u * .098, hy + u * .06], 180, 360, fill=cap)
        d.ellipse([hx - u * .10, hy - u * .055, hx + u * .10, hy - u * .015], fill=tone(cap, .6))
    elif q < .57:
        d.ellipse([hx - u * .17, hy - u * .075, hx + u * .17, hy - u * .02], fill=tone('#d9c49a', 1))
        d.pieslice([hx - u * .095, hy - u * .16, hx + u * .095, hy + u * .05], 180, 360, fill=tone('#d9c49a', .92))
    else:
        d.pieslice([hx - u * .096, hy - u * .13, hx + u * .096, hy + u * .08], 175, 365, fill=tone(hair, 1))
        if r.random() < .4:
            for sx in (-1, 1):
                d.rounded_rectangle([hx + sx * u * .085 - u * .025, hy - u * .05, hx + sx * u * .085 + u * .025, hy + u * .14], u * .02, fill=tone(hair, .9))
    if r.random() < .5:
        d.rectangle([hx - u * .07, hy - u * .012, hx + u * .07, hy + u * .022], fill=tone('#121316', 1))
    else:
        for sx in (-1, 1):
            d.ellipse([hx + sx * u * .034 - u * .01, hy - u * .005, hx + sx * u * .034 + u * .01, hy + u * .015], fill=tone('#2a1c16', 1))
    d.line([(hx - u * .022, hy + u * .06), (hx + u * .022, hy + u * .06)], fill=tone('#7a3a30', 1), width=max(1, int(u * .014)))


@skin
def crowd():
    """Seven rows of people, 12 m by 1.15 m each, see-through between them: six rows sit, the last one stands. Drawn, not photographed."""
    W, H, K = 1024, 1024, 4
    u, rows, h = W / 12 * K, {}, 144
    out = np.zeros((H, W, 4))
    for i in range(7):
        r = R(200 + i)
        im = Image.new('RGBA', (W * K, h * K), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        stand = i == 6
        base = h * K - (u * .46 if not stand else u * .10)
        n = 23
        for k in range(n):
            if r.random() < .09:
                continue
            x = (k + .5 + r.normal(0, .07)) * 12 / n * u
            if stand:
                spectator(d, x, base - u * .02, u * .74, r, True)
            else:
                spectator(d, x, base, u, r, r.random() < .07)
        a = np.asarray(im, float).reshape(h, K, W, K, 4)
        al = a[..., 3:4].sum((1, 3))
        c = (a[..., :3] * a[..., 3:4]).sum((1, 3)) / np.maximum(al, 1)
        out[i * 146 + 1:i * 146 + 1 + h] = np.concatenate([c, al / (K * K)], 2)
        rows[f'r{i + 1}'] = [round((i * 146 + 1) / H, 5), round((i * 146 + 1 + h) / H, 5)]
    y = np.arange(H)[:, None] % 146 / 146
    grey = out[..., :3].mean(2, keepdims=True)
    out[..., :3] = (out[..., :3] * .70 + grey * .30) * (1 + .10 * band(H, W, 90, 300, 209) + .07 * band(H, W, 20, 70, 210))[..., None]
    out[..., :3] *= (1.10 - .40 * smooth(.45, 1, y))[..., None]
    return out, 256, 12, 12, dict(rows=rows, high=round(144 / (W / 12), 3), seat=.46)


@skin
def teams():
    """A banner for every garage, 6 m by 0.75 m: the name of the team in plain letters on its own colour. No logos."""
    T = [('FERRARI', '#c8102e', '#ffffff'), ('MERCEDES', '#101418', '#8fe0d2'), ('McLAREN', '#ef7a12', '#15171a'), ('RED BULL RACING', '#14234f', '#ffffff'),
         ('ASTON MARTIN', '#0c5a4c', '#ffffff'), ('ALPINE', '#1c6fc4', '#ffffff'), ('WILLIAMS', '#12357e', '#ffffff'), ('HAAS', '#e6e6e4', '#c8102e'),
         ('RACING BULLS', '#e9ebf0', '#1c3fae'), ('AUDI', '#c9cbcc', '#15171a'), ('CADILLAC', '#17181a', '#e8e8e6'), ('RACE CONTROL', '#0f3d78', '#ffffff')]
    im = Image.new('RGB', (512, 768))
    d = ImageDraw.Draw(im)
    for i, (t, bg, fg) in enumerate(T):
        d.rectangle([0, i * 64, 512, i * 64 + 64], fill=bg)
        word(d, (0, i * 64, 512, i * 64 + 62), t, font('Montserrat-Black.ttf', 38), fg, 3)
    return weather(np.asarray(im, float), 211, .6), 48, 6, 9


@skin
def garage():
    """The inside of a pit garage seen through its door, 6 m by 3.6 m: lamps, tool walls, screens, tyres in blankets."""
    W, H, K = 512, 304, 2
    im = Image.new('RGB', (W * K, H * K), '#34373b')
    d = ImageDraw.Draw(im)
    r = R(221)
    u = W * K / 6
    d.rectangle([0, 0, W * K, .5 * u], fill='#22252a')
    for x in (.5, 1.75, 3, 4.25, 5.5):
        d.rectangle([(x - .45) * u, .16 * u, (x + .45) * u, .24 * u], fill='#fbfdff')
    d.rectangle([0, 3.05 * u, W * K, H * K], fill='#6d7074')
    # panels with tools and screens
    for i in range(6):
        x = i * u
        d.rectangle([x + .02 * u, .55 * u, x + .98 * u, 3.0 * u], fill=('#e4e5e6', '#dcdddf')[i % 2])
        d.rectangle([x + .02 * u, 2.1 * u, x + .98 * u, 3.0 * u], fill=('#2b2e33', '#383c42')[i % 2])
        for q in range(4):
            d.line([(x + .06 * u, (2.3 + q * .18) * u), (x + .94 * u, (2.3 + q * .18) * u)], fill='#5b6067', width=2)
            d.rectangle([x + .42 * u, (2.21 + q * .18) * u, x + .58 * u, (2.23 + q * .18) * u], fill='#9aa0a6')
    for x, w in ((1.1, .8), (2.05, .8), (3.15, .8), (4.1, .8)):
        d.rectangle([x * u, 1.0 * u, (x + w) * u, 1.5 * u], fill='#0b0d10')
        for q in range(5):
            y = (1.42 - .07 * q) * u
            pts = [((x + .05 + k * (w - .1) / 24) * u, y - (.05 * np.sin(k * .7 + q) + .04 * r.random()) * u) for k in range(25)]
            d.line(pts, fill=['#e0392f', '#3fb6d8', '#e8c53a', '#58c46a', '#d8dadc'][q], width=2)
    for x in (.35, 5.45):
        for q in range(4):
            y = (2.95 - q * .33) * u
            d.rounded_rectangle([(x - .33) * u, y - .3 * u, (x + .33) * u, y], .06 * u, fill=('#1a1b1d', '#232528')[q % 2])
            d.rectangle([(x - .33) * u, y - .2 * u, (x + .33) * u, y - .12 * u], fill=['#c8141c', '#e8c53a', '#e8e8e6', '#c8141c'][q])
    px = np.asarray(im.resize((W, H), Image.LANCZOS), float)
    y, x = grid(H, W)
    return px * (.72 + .36 * np.exp(-((y / H - .1) / .55) ** 2))[..., None], 96, 6, 3.6


@skin
def leaf():
    """Leaves in the upper three quarters (repeats sideways), bark in the lowest quarter. Light and dark leaves lie over each other."""
    N, K = 512, 2
    im = Image.new('RGB', (N * K, 384 * K), '#1d2a12')
    d = ImageDraw.Draw(im)
    r = R(261)
    n = 5200
    for i in range(n):
        t = i / n
        x, y, a, l = r.random() * N * K, r.random() * 384 * K, r.random() * 6.283, (9 + 8 * r.random()) * K
        k = .34 + .75 * t + .22 * r.normal(0, .5)
        c = tone(['#6d8f35', '#5d8230', '#7f9c40', '#4f7229', '#8aa04c'][int(r.integers(5))], max(.2, k))
        cs, sn = np.cos(a), np.sin(a)
        w = l * .30
        for ox in (-N * K, 0, N * K):
            if not -40 < x + ox < N * K + 40:
                continue
            pts = [(x + ox + cs * u * l - sn * v * w, y + sn * u * l + cs * v * w) for u, v in ((-.5, 0), (-.2, .8), (.15, .75), (.5, 0), (.15, -.75), (-.2, -.8))]
            d.polygon(pts, fill=c)
            if t > .6:
                d.line([pts[0], pts[3]], fill=tone(c, 1.25), width=2)
    top = np.asarray(im.resize((N, 384), Image.LANCZOS), float)
    H = 128
    y, x = grid(H, N)
    ridge = np.abs(np.sin((x + 9 * cloud(H, N, 262, .7, 1)) * np.pi * 2 * 22 / N))
    b = .52 + .5 * ridge * (1 + .3 * band(H, N, 30, 120, 263)) + .10 * cloud(H, N, 264, 1.2, 1)
    bark = np.array([126, 106, 86.])[None, None] * np.clip(b, .2, 1.3)[..., None]
    return np.concatenate([top, bark], 0), 200, 2, 2


def windows(name, wall, glass, frame, floors, bays, ww, wh, sill, seed, balcony=False, shutter=None, joints=True):
    """A piece of a building's front that repeats: bays of 3 m, floors of 3.2 m."""
    W = H = 1024
    im = Image.new('RGB', (W * 2, H * 2), wall)
    d = ImageDraw.Draw(im)
    r = R(seed)
    bw, fh = W * 2 / bays, H * 2 / floors
    um, vm = bw / 3, fh / 3.2
    for f in range(floors):
        for b in range(bays):
            x, y = b * bw, f * fh
            cx = x + bw / 2
            x0, x1, y0, y1 = cx - ww / 2 * um, cx + ww / 2 * um, y + (3.2 - sill - wh) * vm, y + (3.2 - sill) * vm
            d.rectangle([x0 - .08 * um, y0 - .08 * vm, x1 + .08 * um, y1 + .08 * vm], fill=tone(wall, .72))
            g = ImageColor.getrgb(glass)
            for q in range(int(y1 - y0) + 1):
                k = .75 + .55 * (1 - q / (y1 - y0)) + .10 * np.sin(b * 2 + f * 3)
                d.line([(x0, y0 + q), (x1, y0 + q)], fill=tone(g, k))
            z = r.random()
            if z < .45:
                c = ['#d9d4c8', '#b8b4aa', '#8f8a80'][int(r.integers(3))]
                low = y0 + (y1 - y0) * (.2 + .6 * r.random())
                d.rectangle([x0, y0, x1, low], fill=tone(c, .62))
            elif z < .6:
                for sx in (x0, x1 - (x1 - x0) * .26):
                    d.rectangle([sx, y0, sx + (x1 - x0) * .26, y1], fill=tone('#cfc8b8', .6))
            t = max(2, int(.05 * um))
            d.rectangle([x0, y0, x1, y1], outline=frame, width=t)
            for q in range(1, max(2, round(ww / 1.0))):
                xx = x0 + (x1 - x0) * q / max(2, round(ww / 1.0))
                d.line([(xx, y0), (xx, y1)], fill=frame, width=t)
            d.line([(x0 - .1 * um, y1 + .06 * vm), (x1 + .1 * um, y1 + .06 * vm)], fill=tone(wall, 1.12), width=int(.1 * vm))
            if shutter and r.random() < .12:
                # closed shutters
                d.rectangle([x0, y0, x1, y1], fill=shutter)
                for q in np.arange(y0 + 4, y1, 7):
                    d.line([(x0 + 3, q), (x1 - 3, q)], fill=tone(shutter, .7), width=2)
                d.line([(cx, y0), (cx, y1)], fill=tone(shutter, .5), width=3)
            elif shutter:
                for sx in (x0 - .42 * um, x1 + .04 * um):
                    d.rectangle([sx, y0, sx + .38 * um, y1], fill=shutter)
                    for q in np.arange(y0 + 4, y1, 7):
                        d.line([(sx + 3, q), (sx + .38 * um - 3, q)], fill=tone(shutter, .7), width=2)
            # rain has run down from the ends of the sill; an air conditioner here and there
            for sx in (x0 - .1 * um, x1 + .1 * um):
                if r.random() < .45:
                    l = (.3 + .7 * r.random()) * vm
                    for q in range(int(l)):
                        d.line([(sx - 2, y1 + .1 * vm + q), (sx + 2, y1 + .1 * vm + q)], fill=tone(wall, .84 + .16 * q / l))
            if sill > .6 and r.random() < .10:
                ax = x1 - .1 * um if r.random() < .5 else x0 - .55 * um
                d.rectangle([ax, y1 + .14 * vm, ax + .62 * um, y1 + .52 * vm], fill='#b9bab6', outline='#6e706d', width=2)
                d.ellipse([ax + .12 * um, y1 + .17 * vm, ax + .42 * um, y1 + .49 * vm], fill='#4c4f50')
            if balcony and r.random() < .42:
                by = y1 + .02 * vm
                d.rectangle([x + .15 * um, by, x + bw - .15 * um, by + .16 * vm], fill=tone(wall, .84))
                d.rectangle([x + .15 * um, by + .16 * vm, x + bw - .15 * um, by + .30 * vm], fill=tone(wall, .5))
                for q in np.arange(x + .2 * um, x + bw - .15 * um, .12 * um):
                    d.line([(q, by - .95 * vm), (q, by)], fill='#4a4d51', width=2)
                d.line([(x + .15 * um, by - .95 * vm), (x + bw - .15 * um, by - .95 * vm)], fill='#3a3d41', width=4)
        if joints:
            d.line([(0, f * fh + 2), (W * 2, f * fh + 2)], fill=tone(wall, .78), width=5)
            d.line([(0, f * fh + 8), (W * 2, f * fh + 8)], fill=tone(wall, 1.1), width=3)
    px = np.asarray(im.resize((W, H), Image.LANCZOS), float)
    return px * (1 + .04 * cloud(H, W, seed + 1, 1.4, 1) + .02 * band(H, W, 40, 160, seed + 2))[..., None], 96, bays * 3, floors * 3.2


@skin
def glassfront():
    """24 m by 25.6 m of an office front: bands of tinted glass between slim posts."""
    return windows('glassfront', '#9aa0a5', '#4f6a80', '#5a6066', 8, 8, 2.86, 2.35, .45, 231)


@skin
def oldfront():
    """The front of an old town house: plaster, shutters, balconies."""
    return windows('oldfront', '#d8c6a4', '#38434c', '#e9e4d8', 8, 8, 1.05, 1.9, .62, 235, True, '#5d7a6b')


@skin
def flatfront():
    """The front of a block of flats: render, wide windows, balconies."""
    return windows('flatfront', '#cfccc4', '#43525e', '#3c4044', 8, 8, 1.9, 1.6, .85, 239, True)


@skin
def whitefront():
    """The front of a modern tower: white render, glass from wall to wall behind the balconies that are built in front of it."""
    return windows('whitefront', '#e4e2dc', '#4a5d6b', '#70777c', 8, 8, 2.62, 2.3, .12, 247, joints=False)


@skin
def brickfront():
    """Brickwork with white windows."""
    px, c, a, b = windows('brickfront', '#8d5642', '#3b4750', '#e6e4de', 8, 8, 1.25, 1.65, .8, 243)
    H, W = px.shape[:2]
    y, x = grid(H, W)
    row = np.floor(y / 4)
    seam = ((y % 4) < 1) | (((x + (row % 2) * 5) % 10) < 1)
    red = (px[..., 0] > px[..., 2] * 1.25)
    return px * np.where(seam & red, 1.22, .97)[..., None], c, a, b


@skin
def wear():
    """What years do to a road, see-through, in strips along it: relaid patches, trenches, lines ground away, scrapes, fretting, dried water; and the
    iron in a street: drains and covers."""
    W, H = 1024, 1024
    out, strips, top = np.zeros((H, W, 4)), {}, 3

    def strip(name, rows, metres, color, alpha):
        nonlocal top
        out[top:top + rows, :, :3] = color
        out[top:top + rows, :, 3] = np.clip(alpha, 0, 1) * 255
        strips[name] = [round(top / H, 5), round((top + rows) / H, 5), metres]
        top += rows + 8

    def tar(rows, seed, tone):
        """Fresh fine-grained asphalt."""
        d, i, _ = cells(rows, W, rows * W // 14, seed)
        stone = R(seed + 1).random(i.max() + 1)[i[..., 0]]
        k = tone * (.72 + .5 * stone * smooth(3.2, .6, d[..., 0])) + 5 * cloud(rows, W, seed + 2, 1.2)[:rows]
        return np.stack([k * 1.0, k * .995, k * .99], -1)

    for name, rows, metres, tone, seed in (('patch', 282, 2.2, 52, 401), ('trench', 110, .86, 40, 411)):
        y, x = grid(rows, W)
        px = tar(rows, seed, tone)
        e = np.minimum(y, rows - y) + 1.2 * wave(W, 3, 60, seed + 5, .5)[None, :]
        seal = smooth(11, 7, e) * smooth(0, 3, e)
        px = px * (1 - seal[..., None]) + np.array([17, 17, 18]) * seal[..., None]
        # the roller left faint lanes; tar bled out in places
        bleed = smooth(1.1, 2.2, cloud(rows, W, seed + 7, 1.4))
        px *= (1 + .05 * np.sin(y / rows * 9))[..., None] * (1 - .35 * bleed)[..., None]
        strip(name, rows, metres, np.clip(px, 0, 255), smooth(0, 3, e) * (.80 + .16 * seal))
    y, x = grid(30, W)
    e = np.abs(y / 30 - .5) * 2
    rest = smooth(.9, 2.1, band(30, W, 8, 60, 421, 3))
    c = rgb(92, 90, 86) * (1 - rest[..., None]) + rgb(205, 202, 192) * rest[..., None]
    strip('ghost', 30, .24, c, smooth(1, .7, e) * (.42 + .4 * rest) * smooth(-1.9, -.6, wave(W, 3, 20, 422, .6))[None, :])
    # the plank and its skids: long fine scratches, bright where they are deep
    rows = 150
    r = R(431)
    im = Image.new('L', (W * 2, rows * 2), 0)
    d = ImageDraw.Draw(im)
    for _ in range(260):
        cx, cy, l = r.random() * W * 2, rows + r.normal(0, .36) * rows, 60 + 700 * r.random() ** 2.4
        t = r.normal(0, .006)
        v = int(60 + 190 * r.random() ** 2)
        for ox in (0, W * 2, -W * 2):
            d.line([(cx + ox, cy), (cx + ox + l, cy + l * t)], fill=v, width=1 + int(2.2 * r.random() ** 5))
    a = np.asarray(im.resize((W, rows), Image.LANCZOS), float) / 255
    y, x = grid(rows, W)
    a *= smooth(1, .7, np.abs(y / rows - .5) * 2) * (.55 + .45 * smooth(-1, 1, wave(W, 3, 30, 432, .5))[None, :])
    strip('scrape', rows, 1.2, rgb(176, 174, 170), a * .85)
    # fretting: stones have come out and left dark holes, the rest stands pale
    rows = 120
    d, i, _ = cells(rows, W, 17000, 441)
    f = R(442).random(i.max() + 1)[i[..., 0]]
    y, x = grid(rows, W)
    e = np.abs(y / rows - .5) * 2
    dense = smooth(1, .1, e) * smooth(-1.2, .9, cloud(rows, W, 443, 1.3))
    hole = (f < .34 * dense) * smooth(3.4, 1.6, d[..., 0])
    pale = (f > 1 - .3 * dense) * smooth(3, 1.4, d[..., 0])
    c = np.where((pale > hole)[..., None], rgb(150, 146, 138), rgb(14, 14, 14))
    strip('fret', rows, 1.5, c, np.maximum(hole * .58, pale * .36))
    rows = 70
    y, x = grid(rows, W)
    mid = rows / 2 + 9 * wave(W, 1, 5, 451)[None, :]
    wide = 9 + 6 * np.abs(wave(W, 2, 20, 452, .7))[None, :]
    e = np.abs(y - mid) / wide
    rim = smooth(.35, 0, np.abs(e - 1))
    strip('trail', rows, .55, rgb(24, 24, 25) * (1 - .6 * rim[..., None]) + rgb(158, 154, 146) * .6 * rim[..., None], np.maximum(smooth(1.1, .8, e) * .32, rim * .3))
    # iron, one metre high: a grate, a round cover, a square cover, a long slot drain, a small round cap
    rows = 128
    c, a = np.zeros((rows, W, 3)), np.zeros((rows, W))
    cell = {}
    y, x = grid(rows, W)
    rust = np.clip(cloud(rows, W, 461, 1.2), -2, 2)
    iron = 74 + 9 * rust
    ic = np.stack([iron * 1.03, iron * .97, iron * .92], -1)
    stone = np.stack([150 + 10 * rust, 147 + 10 * rust, 139 + 10 * rust], -1)

    def put(mask, colour):
        nonlocal c, a
        c = np.where(mask[..., None], colour, c)
        a = np.where(mask, 1., a)

    def box(x0, x1, y0, y1):
        return (x > x0) & (x < x1) & (y > y0) & (y < y1)
    put(box(3, 125, 28, 100), stone)
    put(box(11, 117, 36, 92), ic * .8)
    bars = box(16, 112, 41, 87)
    put(bars, ic)
    put(bars & (x % 10 < 5.4) & ~box(16, 112, 61.5, 66.5), rgb(5, 5, 6) * np.ones_like(ic))
    cell['grate'] = [3 / W, 125 / W, .95, .98]
    q = np.hypot(x - 198, y - 64)
    put(q < 58, stone * .86)
    put(q < 50, ic)
    stud = ((x // 7 + y // 7) % 2 < 1) & (q < 42)
    put(stud, ic * 1.32)
    put((q > 45) & (q < 48), rgb(12, 12, 12) * np.ones_like(ic))
    for ax in (170, 226):
        put(np.hypot(x - ax, y - 64) < 4, rgb(8, 8, 8) * np.ones_like(ic))
    cell['cover'] = [138 / W, 258 / W, .94, 1]
    put(box(276, 390, 8, 120), stone * .92)
    put(box(284, 382, 16, 112), ic)
    put(box(290, 376, 22, 106) & (((x + y) // 6 % 3 < 1) | ((x - y) // 6 % 3 < 1)), ic * 1.28)
    put(box(284, 382, 16, 18.5) | box(284, 382, 109.5, 112) | box(284, 286.5, 16, 112) | box(379.5, 382, 16, 112) | box(332, 334, 16, 112), rgb(12, 12, 12) * np.ones_like(ic))
    cell['hatch'] = [276 / W, 390 / W, .89, 1]
    put(box(410, 922, 42, 86), stone * .95)
    put(box(410, 922, 50, 78), ic * .9)
    put(box(410, 922, 54, 74) & (x % 8 < 4), rgb(6, 6, 7) * np.ones_like(ic))
    cell['slot'] = [410 / W, 922 / W, 4, .98]
    q = np.hypot(x - 972, y - 64)
    put(q < 22, stone * .8)
    put(q < 17, ic)
    put((q > 14) & (q < 16), rgb(12, 12, 12) * np.ones_like(ic))
    put(box(966, 978, 61, 67), rgb(10, 10, 10) * np.ones_like(ic))
    cell['cap'] = [946 / W, 998 / W, .41, .98]
    a = nd.gaussian_filter(a, .6)
    strip('iron', rows, 1, c, a * .97)
    assert top <= H, top
    return out, 256, 8, 8, dict(strips=strips, cells={k: [round(q, 5) for q in v] for k, v in cell.items()})


@skin
def water():
    """Standing water seen from above, 44 m along the road by 15 m across: pools in the hollows, thin film between them. See-through; joins up."""
    N = 512
    h = cloud(N, N, 471, 1.15, 2, 60) + .1 * cloud(N, N, 472, .8, 20, 140)
    pool = smooth(.75, 1.4, h)
    film = smooth(-.7, .5, h)
    px = np.zeros((N, N, 4))
    px[..., :3] = rgb(70, 75, 79) * (1 - .12 * pool[..., None])
    px[..., 3] = 255 * np.clip(.10 * film + .56 * pool, 0, 1)
    return px, 128, 44, 15


@skin
def cirrus():
    """High thin cloud: three wisps and the trail of an aeroplane, one above the other, white and see-through."""
    W, H = 1024, 512
    r = R(301)
    rows, h = {}, 128
    a = np.zeros((H, W))
    x = np.linspace(0, 1, W)[None]
    v = np.linspace(-1, 1, h)[:, None]
    for i in range(4):
        if i < 3:
            band = np.zeros((h, W))
            for _ in range(90):
                # combed fibres that curl at one end
                y0, x0, l, w = r.normal(0, .38), r.uniform(.02, .6), r.uniform(.18, .5), r.uniform(.012, .05)
                t = (x - x0) / l
                y = y0 + (r.uniform(-.25, .1)) * np.clip(t, 0, 1) ** 2 + .05 * np.sin(6 * t + r.uniform(0, 6))
                f = np.clip(t * 4, 0, 1) * np.clip((1 - t) * 1.6, 0, 1)
                band += r.uniform(.12, .4) * f * np.exp(-((v - y) / (w * (1 + 2.5 * np.clip(t, 0, 1)))) ** 2)
            g = nd.gaussian_filter(r.random((h, W)), (3, 18), mode='wrap')
            g = (g - g.min()) / (g.max() - g.min())
            band = 1 - np.exp(-band * (.5 + 1.1 * g))
        else:
            # two lines that widen and break up with age
            g = nd.gaussian_filter1d(r.random(W), 7, mode='wrap')
            g = (g - g.min()) / (g.max() - g.min())
            w = .05 + .32 * x
            band = sum(np.exp(-((v - o * (.07 + .1 * x) - .06 * (g - .5) * x) / w) ** 2) for o in (-1, 1)) * (.85 - .6 * x) * (.5 + .7 * g)
        edge = np.clip((1 - np.abs(v)) * 4, 0, 1) * np.clip(x * 14, 0, 1) * np.clip((1 - x) * 5, 0, 1)
        a[i * h:(i + 1) * h] = np.clip(band * edge, 0, 1)
        rows[['w1', 'w2', 'w3', 'trail'][i]] = [round((i * h + 2) / H, 5), round(((i + 1) * h - 2) / H, 5)]
    px = np.full((H, W, 4), 255.)
    px[..., 3] = a * 235
    return px, 48, 1024, 512, dict(rows=rows)


def linear(px):
    """Average colour in linear light, by cover where the picture is see-through."""
    c = (np.clip(px[..., :3], 0, 255) / 255) ** 2.2
    w = px[..., 3:4] / 255 if px.shape[2] == 4 else np.ones(px.shape[:2] + (1,))
    return (c * w).sum((0, 1)) / max(1e-6, w.sum())


TABLE = ROOT / 'src/client/track/Skins.luau'


def main():
    names = [a for a in sys.argv[1:] if not a.startswith('--')] or list(SKINS)
    known = json.loads((ROOT / 'build/skins.json').read_text()) if (ROOT / 'build/skins.json').exists() else {}
    total = 0
    for name in names:
        t = time.time()
        px, colours, along, up, *meta = SKINS[name]()
        n = pack(name, px, colours)
        m = linear(px)
        known[name] = dict(along=along, up=up, mean=[round(float(v), 4) for v in m], **(meta[0] if meta else {}))
        total += n
        print(f'{name:10s} {px.shape[1]}x{px.shape[0]}  tone {m.mean():.3f}  {n / 1024:.0f} KB  {time.time() - t:.1f} s', flush=True)
    print(f'{len(names)} pictures, {total / 1024:.0f} KB')
    known = {k: known[k] for k in SKINS if k in known}
    (ROOT / 'build/skins.json').write_text(json.dumps(known))

    def lua(v):
        if isinstance(v, dict):
            return '{ ' + ', '.join(f'{k} = {lua(q)}' for k, q in v.items()) + ' }'
        if isinstance(v, (list, tuple)):
            return '{ ' + ', '.join(lua(q) for q in v) + ' }'
        return json.dumps(v)
    TABLE.parent.mkdir(exist_ok=True)
    TABLE.write_text('-- Made by tools/skins.py; do not edit. For every picture: the metres it covers along and across, and its average colour in linear light.\nreturn {\n'
                     + ''.join(f'\t{k} = {lua(v)},\n' for k, v in known.items()) + '}\n')


if __name__ == '__main__':
    main()
