#!/usr/bin/env python3
"""Reads the real ground around every circuit out of the elevation tiles that the original project already downloaded (Terrain Tiles,
Mapzen, AWS Open Data; see NOTICE.md) and writes one small file per circuit: heights on a grid, in the circuit's own axes and height, and
where still water lies. Nothing is fetched. Usage: python3 tools/land.py [circuit ...] [--sheet]"""
import base64, json, math, re, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from compression import zstd

ROOT = Path(__file__).resolve().parent.parent
TILES = ROOT.parent / 'aero/tools/circuits/cache/tiles'
OUT = ROOT / 'src/assets'
Z, N, MARGIN = 14, 150, 1000
R = 6371008.8
SEA = {'zandvoort': .9}  # metres above the sea level of the tiles
# water that the tiles do not show, placed by hand: latitude, longitude, half lengths in metres, turn
PONDS = {'marina-bay': [(1.2852, 103.8565, 270, 330, .3), (1.2905, 103.8655, 150, 420, -.4)], 'sepang': [], 'yas-marina': [(24.4632, 54.6010, 240, 420, .2)]}


def mosaic():
    have = {tuple(map(int, f.stem.split('_')[1:])): f for f in TILES.glob(f'{Z}_*.png')}
    mem = {}

    def at(px, py):
        out = np.full(px.shape, np.nan)
        kx, ky = px // 256, py // 256
        for k in {(int(a), int(b)) for a, b in zip(kx.ravel(), ky.ravel())}:
            if k not in have:
                continue
            if k not in mem:
                a = np.asarray(Image.open(have[k]).convert('RGB')).astype(float)
                mem[k] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
            m = (kx == k[0]) & (ky == k[1])
            out[m] = mem[k][py[m] % 256, px[m] % 256]
        return out
    return at


AT = mosaic()


def height(lon, lat):
    n = 2 ** Z
    x = (lon + 180) / 360 * n * 256 - .5
    y = (1 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2 * n * 256 - .5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    return (AT(x0, y0) * (1 - fx) + AT(x0 + 1, y0) * fx) * (1 - fy) + (AT(x0, y0 + 1) * (1 - fx) + AT(x0 + 1, y0 + 1) * fx) * fy


def bake(f, sheet):
    d = json.loads(re.search(r'\[==\[(.*)\]==\]', f.read_text(), re.S)[1])
    lat0, lon0 = d['origin']
    ky = math.radians(1) * R
    kx = ky * math.cos(math.radians(lat0))
    X, Y, H = (np.array(d[k], float) for k in 'xyz')
    on = height(X / kx + lon0, Y / ky + lat0)
    shift = np.nanmedian(on - H)
    # the grid runs east (x) and south (z = -y)
    x0, x1, z0, z1 = X.min() - MARGIN, X.max() + MARGIN, -Y.max() - MARGIN, -Y.min() + MARGIN
    step = max(x1 - x0, z1 - z0) / (N - 1)
    w, h = int((x1 - x0) / step) + 1, int((z1 - z0) / step) + 1
    fine = 3
    gx, gz = np.meshgrid(x0 + np.arange(w * fine) * step / fine, z0 + np.arange(h * fine) * step / fine)
    e = height(gx / kx + lon0, -gz / ky + lat0)
    hole = np.isnan(e)
    if hole.any():
        i = nd.distance_transform_edt(hole, return_distances=False, return_indices=True)
        e = e[tuple(i)]
    # still water: large areas that are level to a few centimetres
    dev = np.sqrt(np.maximum(nd.uniform_filter(e ** 2, 5) - nd.uniform_filter(e, 5) ** 2, 0))
    lab, k = nd.label((dev < .03) & ~hole)
    size = nd.sum_labels(np.ones_like(e), lab, np.arange(1, k + 1)) * (step / fine) ** 2 if k else []
    wet, level, lakes = np.zeros(e.shape, bool), {}, []
    for q, a in enumerate(size):
        if a > 40000:
            m = lab == q + 1
            lakes.append((round(float(np.median(e[m])), 2), int(a)))
            wet |= nd.binary_dilation(m, iterations=2) & (np.abs(e - np.median(e[m])) < 1.2)
    if d['id'] in SEA:
        # an open shore whose water is not level in the tiles
        lab, k = nd.label(nd.gaussian_filter(e, 1.5) < SEA[d['id']])
        edge = set(np.unique(lab[:, 0]))
        for q in edge - {0}:
            m = lab == q
            if m.sum() * (step / fine) ** 2 > 3e5:
                wet |= m
                e[m] = 0
    if hole.any():
        # the sea goes on where the tiles end
        wet = np.where(hole, wet[tuple(i)], wet)
    far = np.full(e.shape, 1e9)
    for a, b in zip(X[::6], -Y[::6]):
        far = np.minimum(far, np.hypot(gx - a, gz - b))
    for lat, lon, ra, rb, turn in PONDS.get(d['id'], []):
        a, b = gx - (lon - lon0) * kx, gz + (lat - lat0) * ky
        c, s = math.cos(turn), math.sin(turn)
        m = ((a * c + b * s) / ra) ** 2 + ((b * c - a * s) / rb) ** 2 < 1
        e[m & (far > 45)] = np.median(e[m])
        wet |= m & (far > 45)
    if d['id'] == 'albert-park':
        # the lake fills most of the inside of the circuit
        im = Image.new('1', (e.shape[1], e.shape[0]))
        ImageDraw.Draw(im).polygon([((a - x0) / step * fine, (b - z0) / step * fine) for a, b in zip(X, -Y)], fill=1)
        m = nd.binary_opening(np.asarray(im) & (far > 75), iterations=6)
        wet |= m
        e[m] = shift + H.min() - 2.2
    # roofs and crowns are part of what a radar sees: take the lower half of the surroundings, then smooth, more so where the land is flat
    low = nd.percentile_filter(e, 30, size=5)
    flat = np.percentile(low, 95) - np.percentile(low, 5) < 26
    soft = nd.gaussian_filter(low, 7 if flat else 2.4)
    if hole.any():
        soft = nd.gaussian_filter(np.where(hole, nd.gaussian_filter(soft, 14), soft), 1.5)
    e = np.where(wet, e, soft)
    e, wet = e[::fine, ::fine], wet[::fine, ::fine]
    v = np.clip(np.round((e - shift + 500) * 20), 0, 32767).astype(np.uint16) | (wet.astype(np.uint16) << 15)
    raw = np.concatenate([(v & 255).astype(np.uint8).ravel(), (v >> 8).astype(np.uint8).ravel()]).tobytes()
    head = dict(w=w, h=h, x0=round(x0, 1), z0=round(z0, 1), step=round(step, 3), size=len(raw))
    text = json.dumps(head, separators=(',', ':')) + '\n' + base64.b64encode(zstd.compress(raw, level=19)).decode()
    (OUT / f"land_{d['id']}.txt").write_text(text)
    far = far[::fine, ::fine]
    print(f"{d['id']:14s} {w}x{h} at {step:4.1f} m, {len(text) / 1024:4.0f} KB, off {np.nanmedian(np.abs(on - H - shift)):4.1f} m, range {e.min() - shift:6.1f} to {e.max() - shift:6.1f}, holes {hole.mean():.0%}, water {wet.mean():4.0%} {lakes[:4]}, wet road nodes {int((wet & (far < 12)).sum())}")
    if sheet:
        a = (e - e.min()) / max(1, np.ptp(e))
        im = np.stack([a, a, a], 2) * 220
        im[wet] = [40, 90, 200]
        im[far < step * .7] = [220, 40, 30]
        Image.fromarray(im.astype(np.uint8)).resize((w * 2, h * 2), 0).save(ROOT / f"build/skins/land_{d['id']}.png")


if __name__ == '__main__':
    ids = [a for a in sys.argv[1:] if not a.startswith('-')]
    for f in sorted((ROOT / 'src/shared/circuits').glob('*.luau')):
        if not ids or f.stem in ids:
            bake(f, '--sheet' in sys.argv)
