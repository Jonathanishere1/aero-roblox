"""Paints the outer face of every team's wheels: the black dish, the coloured rings and the closed discs, as seen on the 2026 cars.

    python3 tools/rings.py [team ...] [--sheet]

One picture per team, front wheel on the left half and rear wheel on the right, 480 mm across each. The layouts follow published photographs;
partner names are set in type, without logos. Output: src/assets/skin_ring_<team>.txt, read by Assets.image.
"""
import sys
import numpy as np
from PIL import Image, ImageDraw
from skins import R, cloud, font, pack, smooth

N, M = 512, .48                                              # pixels and metres across one wheel
y, x = np.mgrid[0:N, 0:N]
X, Z = ((x + .5) / N - .5) * M, (.5 - (y + .5) / N) * M
RAD, ANG = np.hypot(X, Z), np.arctan2(X, Z) % (2 * np.pi)    # metres from the axle; clockwise from the top
PX = M / N
hexa = lambda h: np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)
BLACK, CARBON = np.array([25., 25.5, 27.]), np.array([39., 40., 43.])
edge = lambda d: np.clip(d / PX + .5, 0, 1)                  # one pixel of softness


def over(im, colour, m):
    return im * (1 - m[..., None]) + hexa(colour) * m[..., None]


def ring(im, r0, r1, colour, start=None, end=None):
    """A painted ring, or a piece of one between two angles in degrees."""
    m = edge(RAD - r0) * edge(r1 - RAD)
    if start is not None:
        a = np.radians((start + end) / 2)
        off = np.abs((ANG - a + np.pi) % (2 * np.pi) - np.pi)
        m = m * edge((np.radians((end - start) / 2) - off) * RAD)
    return over(im, colour, m)


def chequer(im, r0, r1, rows, count, one, two):
    k = (np.floor((RAD - r0) / (r1 - r0) * rows) + np.floor(ANG / (2 * np.pi) * count)) % 2
    m = edge(RAD - r0) * edge(r1 - RAD)
    return over(over(im, one, m), two, m * k)


def carbon(im, r0, r1):
    """A closed disc of bare carbon: a twill of 6 mm so that it still reads at this size, with a light that turns round the axle."""
    k = (np.floor(X / .003) + np.floor(Z / .003)) % 4 < 2
    c = CARBON * (np.where(k, 1.14, .86) * (1 + .12 * np.cos(2 * ANG - .7)))[..., None]
    m = (edge(RAD - r0) * edge(r1 - RAD))[..., None]
    return im * (1 - m) + c * m


def letters(im, text, r, size, colour, middle, name='Montserrat-Bold.ttf', track=.0):
    """Letters round the axle, their feet towards it, centred on an angle in degrees. size: height of a capital in metres."""
    s = 4
    f = font(name, int(size / PX * s / .7))
    lay = Image.new('L', (N * s, N * s), 0)
    d = ImageDraw.Draw(lay)
    w = [d.textlength(c, font=f) / s * PX + track for c in text]
    at = -sum(w) / 2
    top, foot = f.getbbox('H')[1], f.getbbox('H')[3]
    for c, q in zip(text, w):
        a = np.radians(middle) + (at + q / 2) / r
        at += q
        tw = int(d.textlength(c, font=f)) + 8
        g = Image.new('L', (tw, foot + 8), 0)
        ImageDraw.Draw(g).text((4, 0), c, font=f, fill=255)
        g = g.crop((0, top, tw, foot + 1)).rotate(-np.degrees(a), expand=True, resample=Image.BICUBIC)
        cx, cy = (N / 2 + np.sin(a) * r / PX) * s, (N / 2 - np.cos(a) * r / PX) * s
        lay.paste(255, (int(cx - g.width / 2), int(cy - g.height / 2)), g)
    m = np.asarray(lay.resize((N, N), Image.LANCZOS), float) / 255
    return over(im, colour, m)


def plain():
    return np.ones((N, N, 3)) * BLACK


def woven(im, r0=.1655, r1=.236):
    """The dish of several cars is bare carbon under a clear coat."""
    k = (np.floor((X * .8 + Z * .6) / .0024) + np.floor((Z * .8 - X * .6) / .0024)) % 4 < 2
    m = (edge(RAD - r0) * edge(r1 - RAD))[..., None]
    return im * (1 - m) + im * np.where(k, 1.20, .92)[..., None] * m


def hub(im, colour, r0=.0545, r1=.0650):
    """The painted collar round the wheel nut."""
    return ring(im, r0, r1, colour)


def turned(im, r0, r1, stops):
    """A ring whose colour changes round the wheel: (angle in degrees, colour) from the top, clockwise."""
    a = np.array([q[0] for q in stops], float)
    c = np.array([hexa(q[1]) for q in stops])
    d = np.degrees(ANG)
    col = np.stack([np.interp(d, a, c[:, i]) for i in range(3)], -1)
    m = (edge(RAD - r0) * edge(r1 - RAD))[..., None]
    return im * (1 - m) + col * m


def ferrari(rear):
    im = hub(plain(), '#e6cf1f')
    for a in np.arange(0, 360, 15):                          # small screws in the yellow collar
        im = ring(im, .0580, .0612, '#2a2620', a - 1.6, a + 1.6)
    return im


def mercedes(rear):
    return woven(plain())


def mclaren(rear):
    # one wash of colour right round the ring: blue for more than half of it, then green, yellow, orange, red and violet
    s = [(0, '#2f86d8'), (18, '#2aa3b8'), (38, '#2fae5b'), (62, '#6fc22e'), (88, '#c6d022'), (108, '#f0b51f'), (128, '#ef6a22'), (142, '#e23a3a'), (156, '#a23f9c'), (172, '#3f63cf'), (200, '#2f7fd6'), (360, '#2f86d8')]
    return hub(turned(plain(), .1665, .2060, s), '#dfe620', .0535, .0665)


def redbull(rear):
    return hub(ring(plain(), .2265, .2325, '#2430b8'), '#dfe620')


def aston(rear):
    im = plain()
    for a in (0, 120, 240):
        im = letters(im, 'ARAMCO', .1895, .0265, '#e6e9ea', a, track=.0045)
    if rear:
        return hub(im, '#dfe620')
    for a in range(30, 390, 60):
        im = ring(im, .0700, .0960, '#dfe620', a - 2.2, a + 2.2)
    return im


def alpine(rear):
    im = plain() if rear else carbon(plain(), .0668, .1655) * np.array([1.12, 1.02, .90])
    if not rear:
        for a in range(0, 360, 60):                          # the holes round the hub
            m = edge(.0068 - np.hypot(X - .083 * np.sin(np.radians(a)), Z - .083 * np.cos(np.radians(a))))
            im = over(im, '#08080a', m)
    im = ring(im, .1690, .1985, '#f283bd')
    at = 180 if not rear else 28                             # the ring stops at the valve
    return ring(im, .1680, .1995, '#141417', at - 4.5, at + 4.5)


def williams(rear):
    im = woven(plain()) if rear else carbon(woven(plain()), .0668, .1655)
    return hub(chequer(im, .1675, .1955, 2, 44, '#eceaf0', '#8a43c4'), '#f0603a')


def haas(rear):
    return plain()


def racingbulls(rear):
    im = ring(ring(plain(), .0668, .1560, '#dfe5ec'), .2240, .2345, '#e3e7ec')
    for a in range(0, 360, 45):                              # eight narrow slots, swept back a little
        for r in np.arange(.082, .146, .002):
            im = ring(im, r, r + .0021, '#7f8894', a + (r - .082) * 160 - .75, a + (r - .082) * 160 + .75)
    return hub(im, '#cf1f2e', .0600, .0650)


def audi(rear):
    im = woven(plain())
    for a in (0, 180):
        im = ring(im, .1900, .2020, '#2e8fd8', a - 5, a + 5)
    return im


def cadillac(rear):
    if rear:
        return ring(plain(), .1665, .2120, '#e8ebee')
    im = ring(carbon(plain(), .0668, .1655), .1665, .2190, '#e8ebee')
    for a in range(0, 360, 60):
        m = edge(.0052 - np.hypot(X - .090 * np.sin(np.radians(a)), Z - .090 * np.cos(np.radians(a))))
        im = over(im, '#17181a', m)
    return hub(im, '#dfe620')


TEAMS = dict(ferrari=ferrari, mercedes=mercedes, mclaren=mclaren, redbull=redbull, aston=aston, alpine=alpine, williams=williams, haas=haas, racingbulls=racingbulls, audi=audi, cadillac=cadillac)


def used(im, seed):
    """A set that has run: brake dust, a dull film near the tyre, fine marks from the wheel gun and from stacking."""
    q = cloud(N, N, seed, 1.4, 2)
    dust = np.clip(.020 + .010 * q + .03 * smooth(.10, .07, RAD) * (RAD > .067) + .05 * smooth(.212, .236, RAD), 0, .2)
    im = im * (1 - dust[..., None]) + np.array([74., 68., 63.]) * dust[..., None]
    r = R(seed)
    for _ in range(26):
        a, rr, l = r.uniform(0, 360), r.uniform(.205, .232), r.uniform(1.5, 9)
        m = edge(.0005 - np.abs(RAD - rr)) * edge((np.radians(l) - np.abs((ANG - np.radians(a) + np.pi) % (2 * np.pi) - np.pi)) * RAD) * r.uniform(.1, .35)
        im = im * (1 - m[..., None]) + 150 * m[..., None]
    return im


if __name__ == '__main__':
    total = 0
    for i, t in enumerate(TEAMS):
        if (names := [a for a in sys.argv[1:] if a[0] != '-']) and t not in names:
            continue
        pic = np.concatenate([used(TEAMS[t](k), 700 + i * 2 + k) for k in (False, True)], axis=1)
        n = pack(f'ring_{t}', pic, 200)
        total += n
        print(f'{t:12s} {n / 1024:.0f} KB', flush=True)
    print(f'{total / 1024:.0f} KB')
