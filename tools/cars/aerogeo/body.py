"""Bodywork: nose, survival cell, sidepods, engine cover, floor, diffuser. All shapes are original AERO geometry built
from the FIA reference volumes in docs/RESEARCH.md plus shape study; nothing here is team CAD."""
from .kernel import *

XA, XC, XR = -0.12, 1.86, 3.40
XE = 1.712  # joint between the visible cell surround and the engine cover
R55 = lambda x: -4.853 + np.sqrt(5.5**2 - (np.clip(x, -1.3, 0.86) - 0.86) ** 2)


def half_loft(xs, sec, mat, na=6, ne=4):
    """sec(x) -> (polygon [[y,z]..] from top centre to bottom centre, radii[, xshift(y,z)])"""
    P = []
    for x in xs:
        s = sec(x)
        q = rpoly(s[0], s[1], na, ne)
        xx = np.full(len(q), x) if len(s) < 3 else x + s[2](q[:, 0], q[:, 1])
        P.append(np.column_stack([xx, q]))
    return A(P)


# ------------------------------------------------------------------ nose
def nose(p, tip=0.0):
    TIP = p.get("tip_len", .085)
    x0 = p.get("tip_x", -1.285) - 0.03 * tip
    w = curve([(x0, p["tip_w"]), (-0.95, p["mid_w"]), (-0.5, 0.150), (XA, 0.166)], 0.10)
    drop = curve([(x0, p["tip_drop"]), (-0.8, p["mid_drop"]), (-0.35, 0.014), (XA, 0.012)], 0.12)
    zb = curve([(x0, p["tip_z"]), (-0.85, p["tip_z"] + 0.025), (-0.4, 0.20), (XA, 0.232)], 0.12)
    xs = np.concatenate([x0 + TIP * (1 - np.cos(np.linspace(0.02, np.pi / 2, 16))), np.linspace(x0 + TIP, XA, 34)[1:]])
    zc = p["tip_z"] + 0.030

    def sec(x):
        zt = R55(x) - drop(x)
        W, B = w(x), zb(x)
        h = zt - B
        k = np.sqrt(np.clip(1 - ((x0 + TIP - x) / TIP) ** 2, 0, 1)) if x < x0 + TIP else 1.0
        kz, ky = k**0.9, k**0.62
        j = smoothstep(-.50, XA, x)
        mix = lambda a, b: a * (1 - j) + b * j
        q = A([(0, zt), (W * mix(p["crown"], .86), zt - mix(.006, .012)), (W, zt - h * mix(p["shoulder"], .30)), (W * mix(p["keel"], .93), B + mix(.012, h * .16)), (W * mix(.55, .62), B), (0, B)])
        q = np.column_stack([q[:, 0] * ky, zc + (q[:, 1] - zc) * kz])
        r = min(0.055, h * 0.33) * max(kz, 0.05)
        return q, (mix(r * 1.3, .035), mix(r * 1.6, .10), mix(r, .10), mix(r * .8, .05))
    P = half_loft(xs, sec, "paint")
    m = grid(P, "paint")
    # tip closure
    tip_ring = P[0]
    m.add(grid(np.stack([np.column_stack([tip_ring[:, 0], tip_ring[:, 1] * 0, tip_ring[:, 2]]), tip_ring]), "paint"))
    m = face_out(m.both())
    # wing mounts: two slim pylons down to the main plane
    y = p.get("pylon_y", 0.062)
    zt = zb(-1.12) + 0.02
    for s in (1, -1):
        o = roundoutline([(x0 + 0.055, 0.10), (x0 + 0.05, zt - 0.03), (x0 + 0.09, zt + 0.02), (x0 + 0.33, zt + 0.045), (x0 + 0.26, 0.105)], 0.02)
        m.add(plate(o, 0.011, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * y + t, ab[:, 1]]), "carbon", 0.05))
    # camera pods either side of the nose (mandatory camera housings)
    for s in (1, -1):
        c = tube([[-0.60, 0, 0], [-0.585, 0, 0], [-0.55, 0, 0], [-0.47, 0, 0], [-0.42, 0, 0]], [0.004, 0.013, 0.018, 0.016, 0.004], 12, "gloss")
        c.move([0, s * (w(-0.5) + 0.030), R55(-0.5) - 0.045])
        m.add(c, strut([-0.51, s * (w(-0.5) - 0.01), R55(-0.5) - 0.05], [-0.51, s * (w(-0.5) + 0.028), R55(-0.5) - 0.045], 0.05, mat="gloss", n=3))
    # pitot
    m.add(tube([[-0.66, 0, R55(-0.66) - 0.02], [-0.67, 0, R55(-0.66) + 0.075], [-0.70, 0, R55(-0.66) + 0.088], [-0.76, 0, R55(-0.66) + 0.088]], [0.004, 0.0035, 0.003, 0.0018], 8, "metal"))
    return m


# ------------------------------------------------------------------ survival cell
CELL_W = curve([(XA, .166), (.25, .192), (.6, .225), (.9, .275), (1.2, .335), (1.5, .345), (XC, .330)], .10)
RIM_Z = curve([(XA, 0), (.55, 0), (.80, .000), (1.05, .012), (1.35, .045), (1.6, .085), (XE, .098)], .07)
CELL_B = curve([(XA, .232), (.25, .205), (.6, .150), (.95, .075), (1.25, .055), (XC, .055)], .10)


def cell_top(x):
    return R55(x) - 0.012 + RIM_Z(x)


def monocoque(p=None):
    xs = np.unique(np.concatenate([np.linspace(XA, .74, 26), np.linspace(.74, .90, 18), np.linspace(.90, 1.52, 20), np.linspace(1.52, 1.645, 14), np.linspace(1.645, XE, 5)]))
    xo0, xo1 = .775, 1.635

    def op(x):
        """half width of the cockpit opening"""
        if x <= xo0 or x >= xo1:
            return 0.0
        f = np.clip((x - xo0) / .42, 0, 1)
        a = .255 * np.sqrt(1 - (1 - f) ** 2.1)
        g = np.clip((xo1 - x) / .16, 0, 1)
        return a * (1 - (1 - g) ** 2.6) ** .5

    def sec(x):
        W, B, zt = CELL_W(x), CELL_B(x), cell_top(x)
        h = zt - B
        o = op(x)
        rim = max(W - .012 - o, .0)
        dz = np.clip(o / .10, 0, 1)
        zf = zt - .33 * dz * smoothstep(0, .06, min(x - xo0, xo1 - x) if o else 0)
        crown = 0.0
        wt = W * .86
        o1 = min(o, wt - .035)
        q = [(0, zf + crown), (o1 * .90, zf + crown * .9), (o1, zt + .000), (max(wt, o1 + .03), zt - .012), (W, zt - h * .30), (W * (.93 - .10 * smoothstep(.3, 1.0, x)), B + h * .16), (W * .62, B), (0, B)]
        q[1] = (o1 * .90 + 1e-4, zf + crown * .9)
        r = (.03 * dz + .004, .012, .035, .10, .10, .05)
        return q, r
    P = half_loft(xs, sec, "paint", 5, 4)
    m = grid(P, "paint")
    nv = P.shape[1] - 1
    col = np.tile(np.arange(nv), len(P) - 1)
    cx = m.v[m.f[:, :3]].mean(1)[:, 0]
    m.m[(col < 15) & (cx > xo0) & (cx < xo1)] = "liner"
    m = face_out(m.both())
    # bulkheads
    for x, sg in ((XA + .001, True), (XE, False)):
        i = 0 if sg else -1
        ring = P[i]
        full = np.vstack([ring, ring[-2:0:-1] * [1, -1, 1]])
        m.add(cap(full, "carbon", flip=not sg))
    # cockpit wind deflector: a low curved lip ahead of the driver
    n = 21
    a = np.linspace(-1, 1, n)
    rows = []
    for t_, h_ in ((0, 0), (.5, .016), (1, .030)):
        x = .770 + .16 * np.abs(a) ** 2.2 + .012 * t_
        y = a * .150
        rows.append(np.column_stack([x, y, cell_top(x) + h_ * (1 - .75 * np.abs(a) ** 3) - .002]))
    R = A(rows)
    from .gear import shell
    m.add(outward(shell(R, R + [.0035, 0, .0008], "gloss")))
    # telemetry aerial and dash vents
    m.add(plate(roundoutline([(.40, cell_top(.40) - .01), (.46, cell_top(.46) - .01), (.462, cell_top(.46) + .055), (.446, cell_top(.46) + .058)], .004, 4), .004, lambda ab, t: np.column_stack([ab[:, 0], t, ab[:, 1]]), "gloss", .05))
    for s in (1, -1):
        for k in range(3):
            x = .62 + .045 * k
            m.add(plate(roundoutline([(x, .455), (x + .012, .455), (x + .032, .515), (x + .020, .515)], .004, 3), .003, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (CELL_W(ab[:, 0]) * .985 + t), ab[:, 1]]), "black", .05))
    return m


# ------------------------------------------------------------------ sidepods
SP_X = [.93, 1.08, 1.30, 1.60, 1.90, 2.20, 2.50, 2.75, 2.95, 3.12]
YI = curve([(.9, .33), (1.45, .318), (1.75, .314), (1.95, .315), (2.2, .28), (2.5, .215), (2.8, .14), (3.12, .085)], .10)
ZI = curve([(.9, .600), (1.45, .628), (1.9, .625), (2.2, .60), (2.5, .565), (2.8, .52), (3.12, .485)], .10)


def sp_defaults():
    return dict(
        inlet=(.345, .672, .455, .590), lip=.10, x0=.93, hang=.0, droop=.0, sweep=.05,
        ys=[.655, .690, .705, .690, .640, .555, .420, .280, .185, .130],
        zs=[.590, .598, .592, .570, .540, .505, .475, .455, .445, .440],
        ym=[.672, .712, .727, .717, .672, .588, .450, .305, .205, .145],
        zm=[.510, .500, .470, .420, .365, .325, .325, .360, .390, .405],
        yu=[.655, .672, .668, .662, .628, .556, .425, .285, .190, .135],
        zu=[.432, .400, .315, .205, .135, .108, .160, .285, .345, .370],
        yf=[.600, .500, .415, .405, .440, .455, .370, .260, .175, .125],
        zf=[.432, .330, .165, .075, .062, .070, .135, .265, .335, .362],
        rs=.085, rm=.30, ru=.050, rf=.06, louvres=7, louvre_x=(2.05, 2.52), louvre_s=(.28, .585), louvre_l=.046, louvre_h=.010, extra=None, gulley=0.0, line=None)


def sidepod_section(p, morph=None):
    """Eight corners from the flange under the engine cover, over the deck and the flank, to the foot: flange, seam, deck, shoulder, widest point, lower edge, foot, inner foot."""
    mo = morph or {}
    und, wid, dwn, inl = (mo.get(k, 0.0) for k in ("undercut", "width", "downwash", "inlet"))
    c = {k: curve(list(zip(SP_X, p[k])), .07) for k in ("ys", "zs", "ym", "zm", "yu", "zu", "yf", "zf")}
    y0, y1, z0, z1 = p["inlet"]
    z0, y1 = z0 - .035 * inl, y1 + .018 * inl
    x0 = p["x0"]
    fade = lambda x: smoothstep(x0 + .05, x0 + .57, x) * (1 - smoothstep(2.3, 3.0, x))

    def f(x):
        fd = fade(x)
        g = 1 + .10 * wid * fd
        a = smoothstep(x0, x0 + .32, x)
        zs = c["zs"](x) - .075 * dwn * smoothstep(1.3, 2.3, x) * (1 - smoothstep(2.75, 3.1, x))
        seam = (YI(x) - .05 * smoothstep(1.2, 1.6, x) if x > x0 else y0, ZI(x) - .002)
        ys = c["ys"](x) * g
        # half way across the deck; a gulley lowers it towards the seam without opening the joint
        yd = seam[0] + (ys - seam[0]) * .46
        zd = seam[1] + (zs - seam[1]) * .46 + .006 - p["gulley"] * fd
        b = smoothstep(x0, x0 + .30, x)
        q = [(seam[0] - .004, seam[1] + .013 * b), (seam[0] + .012 + .028 * b, seam[1] - .003 * b), (yd, zd), (ys, zs), (c["ym"](x) * g, c["zm"](x)),
             (c["yu"](x) * g, c["zu"](x) + .04 * und * fd), (c["yf"](x) - .09 * und * fd, c["zf"](x)),
             (max(y0 - .06 * a, .02) * (1 - .82 * smoothstep(2.1, 3.1, x)), c["zf"](x) - .001)]
        return A(q)
    return f, (y0, y1, z0, z1)


def closed_poly(q, R, na, ne):
    """Rounded closed polygon with a fixed point count, starting mid-way along the last (hidden inboard) edge."""
    a = (q[-1] + q[0]) / 2
    return rpoly(np.vstack([a, q, a]), R, na, ne)


def under_mask(P, nd, x0, zi, line=None):
    """Where the pod is bare carbon: skin that faces down or inwards. Smoothed so the masked paint edge ignores creases. 0.5 is the edge."""
    from scipy.ndimage import gaussian_filter
    Q = gaussian_filter(P[nd - 1:], (2.0, 1.5, 0), mode="nearest")
    n = np.cross(np.gradient(Q, axis=0), np.gradient(Q, axis=1))
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-12
    c = Q.mean(1, keepdims=True)
    if ((n * (Q - c) * [0, 1, 1]).sum(2)).mean() < 0:
        n = -n
    n = gaussian_filter(n, (3.0, 2.5, 0), mode="nearest")
    k = -n[..., 2] - n[..., 1] * .8 - .05
    # the whole face under the inlet, whichever way it leans
    k = k + 1.2 * smoothstep(zi - .004, zi - .030, Q[..., 2]) * smoothstep(.80, .55, n[..., 1]) * smoothstep(x0 + .75, x0 + .45, Q[..., 0])
    t = np.zeros(P.shape[:2])
    if line is not None:  # paint that stops at a height of its own, above where the body turns under
        k = np.maximum(k, 14 * (line(Q[..., 0]) - Q[..., 2]))
    t[nd - 1:] = np.clip(.5 + .9 * k, .02, .98)
    return t


def sidepods(p, morph=None, mat="paint", duct=True):
    f, (y0, y1, z0, z1) = sidepod_section(p, morph)
    x0, lip = p["x0"], p["lip"]
    na, ne = 6, 5
    R = lambda q: (.012, .03, .35, p["rs"], p["rm"], p["ru"], p["rf"], .02)
    inl = A([(y0, z1), (y0 + .030, z1 + .0006), ((y0 + y1) / 2, z1 + .002), (y1, z1 - .008), (y1 + .004, (z0 - p["droop"] + z1) / 2), (y1 - .014, z0 - p["droop"]), (y0 + (y1 - y0) * (.46 if p["hang"] else .72), z0 - .002 - p["droop"] * .35), (y0, z0 - .002 - p["hang"])])
    Ri = (.03, .3, .6, .045, .2, .045, .10 if not p["hang"] else .05, .03)
    cy, cz = (y0 + y1) / 2, (z0 + z1) / 2
    rake = lambda q: lip * np.minimum((z1 - q[:, 1]) / (z1 - z0), 1.5) + p.get("sweep", .05) * np.clip((q[:, 0] - y0) / (y1 - y0), 0, 1) ** 2
    rows = []
    # duct interior, from deep inside to the lip
    for x, k in ((1.42, .80), (1.30, .84), (1.18, .885), (1.08, .925), (1.01, .95)):
        q = closed_poly(A([cy, cz]) + (inl - [cy, cz]) * [k + .02, k], Ri, na, ne)
        rows.append(np.column_stack([x + rake(q), q]))
    # rounded lip
    for th in np.linspace(0, np.pi * .5, 5):
        d = .011
        k = 1 - (d * (1 + np.cos(th))) / .16
        ky = 1 - (d * (1 + np.cos(th))) / .33
        q = closed_poly(A([cy, cz]) + (inl - [cy, cz]) * [ky, k], Ri, na, ne)
        rows.append(np.column_stack([x0 + .016 * (1 - np.sin(th)) + rake(q), q]))
    nd = len(rows)
    xs = np.concatenate([x0 + .32 * np.linspace(0.02, 1, 17) ** 1.5, np.linspace(x0 + .32, 3.12, 40)[1:]])
    sk = None
    for x in xs:
        q = f(x)
        t = smoothstep(x0, x0 + .26, x)
        qq = inl * (1 - t) + q * t
        rr = tuple(a * (1 - t) + b * t for a, b in zip(Ri, R(q)))
        s = closed_poly(qq, rr, na, ne)
        rows.append(np.column_stack([x + rake(s) * (1 - smoothstep(x0, x0 + .75, x)), s]))
    P = A(rows)
    m = grid(P, mat, closed=False)
    nv = P.shape[1] - 1
    row = np.repeat(np.arange(len(P) - 1), nv)
    face_out(m, row >= nd)
    m.t = under_mask(P, nd, x0, z0 - max(p["droop"], 0), curve(p["line"], .05) if p.get("line") else None).ravel()
    m.m[row < nd - 3] = "liner"
    c = m.v[m.f[:, :3]].mean(1)
    sel = row < nd - 1
    inl_ = Mesh(m.v.copy(), m.f[sel], m.uv.copy(), m=m.m[sel])
    m = Mesh(m.v, m.f[~sel], m.uv, m=m.m[~sel], t=m.t)
    # louvres on the deck
    n = p["louvres"]
    if n:
        lx = np.linspace(*p["louvre_x"], n)
        op = p["louvre_h"] + .016 * (morph or {}).get("louvres", 0.0)
        ns = P.shape[1]
        from .parts import Surf, Vector
        from scipy.ndimage import gaussian_filter1d
        S = Surf(m)
        def onskin(xx, s):
            q = _spt(f, R, xx, s, na, ne)
            h_ = [S.tree.find_nearest(Vector(a_ + A([0, .004, .012]))) for a_ in q]
            z_ = gaussian_filter1d(A([a_[0] for a_ in h_]), 1.0, axis=0, mode="nearest")
            return np.column_stack([q[:, 0], z_[:, 1:]])
        for x in lx:
            m.add(louvre(onskin, x, p["louvre_s"], op, p["louvre_l"]))
        if p["extra"]:  # a second group: first x, last x, count, from, to, height, length
            e0, e1, en, es0, es1, eh, el = p["extra"]
            for x in np.linspace(e0, e1, en):
                m.add(louvre(onskin, x, (es0, es1), eh + op - p["louvre_h"], el))
    e = P[-1]
    m.add(cap(e[:-1], "black"))
    inl_.add(cap(P[0][:-1], "core", flip=True))
    c0 = P[0][:-1]
    lo, hi = c0.min(0), c0.max(0)
    for k in range(9):
        z = lo[2] + (hi[2] - lo[2]) * (k + 1) / 10
        inl_.add(box([lo[0] + .012 + .7 * (hi[2] - z) / .16 * p["lip"], (lo[1] + hi[1]) / 2, z], [.006, (hi[1] - lo[1]) * .86, .0022], "alloy", .0004))
    # turning vane inside the inlet
    inl_.add(strut([x0 + .11, y0 + (y1 - y0) * .5, z0 + .012], [x0 + .11 + lip * .1, y0 + (y1 - y0) * .5, z1 - .012], .085, t=.09, mat="gloss", n=3))
    return m.both(), inl_.both()


def _spt(f, R, x, s, na, ne):
    """Point on the sidepod skin: s runs 0 (inner seam) to 1 (max width)."""
    q = f(x)
    L = rpoly(q[1:5], (.35, .085), 8, 8)
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(L, axis=0), axis=1))])
    y = np.interp(s * d[-1], d, L[:, 0])
    z = np.interp(s * d[-1], d, L[:, 1])
    return np.stack([np.full_like(np.atleast_1d(y), x, float), np.atleast_1d(y), np.atleast_1d(z)], -1)


def louvre(surf, x, srange, h, L, n=21, mat="paint"):
    """One cooling gill: a thin scoop whose trailing edge lifts off the skin, with a rolled lip and a dark slot under it."""
    u = np.linspace(0, 1, n)
    s = srange[0] + (srange[1] - srange[0]) * (.5 - .5 * np.cos(np.pi * u) * (1 - .25 * np.sin(np.pi * u)))
    e = np.clip(np.sin(np.pi * u) * 1.55, 0, 1)
    e = e * e * (3 - 2 * e)
    sw = -.010 * np.sin(np.pi * u)
    a, b = surf(x, s), surf(x + L, s)
    du = b - a
    nn = np.cross(du, np.gradient(a, axis=0))
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    if nn[n // 2] @ (A([0, a[n // 2][1], .6])) < 0:
        nn = -nn
    nn = A([nn[max(0, i - 4):i + 5].mean(0) for i in range(n)])
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    a, b = a + [1, 0, 0] * sw[:, None], b + [1, 0, 0] * sw[:, None]
    H = (h * e)[:, None]
    rows = [a - nn * .0015] + [a + du * t + nn * H * t ** 1.5 for t in (.2, .4, .6, .8, .95)]
    rows += [a + du * 1.0 + nn * (H + .0002), a + du * 1.016 + nn * (H - .0010), a + du * 1.010 + nn * (H - .0024 * e[:, None]), a + du * .72 + nn * (H * .62 - .0030 * e[:, None]), a + du * .35 - nn * .0025]
    g = grid(A(rows), mat)
    k = n - 1
    g.m[8 * k:] = "liner"
    f = g.v[g.f[2 * k + k // 2, :3]]
    if np.cross(f[1] - f[0], f[2] - f[0]) @ nn[n // 2] < 0:
        g.flip()
    q = e[:, None]
    g2 = grid(A([b - du * .34 * q + nn * .0030 * q, b + du * .16 * q + nn * .0022 * q]), "black")
    f = g2.v[g2.f[k // 2, :3]]
    if np.cross(f[1] - f[0], f[2] - f[0]) @ nn[n // 2] < 0:
        g2.flip()
    return g.add(g2)


def outward_grid(m):
    return m


# ------------------------------------------------------------------ engine cover and airbox
TE_Z = .57  # height at which the trailing edge of the cover is measured at its foot


def ec_defaults():
    """spine: crest of the cover in car coordinates. te: x of the trailing edge at the crest and at its foot. front: x of the top of the airbox.
    steps: x of the saw-tooth outlets cut into the crest. hoop: opening through the roll structure (x, z, half length, half height)."""
    return dict(spine=[(1.81, 1.015), (2.1, 1.0), (2.5, .965), (2.85, .94), (3.13, .91), (3.23, .895)], te=(3.23, 3.33), front=1.81,
                wtop=[(1.71, .082), (1.95, .074), (2.2, .044), (2.45, .020), (2.7, .0085), (3.05, .0050), (3.22, .0036)],
                wneck=[(1.71, .140), (1.95, .150), (2.2, .150), (2.5, .118), (2.8, .086), (3.1, .080), (3.22, .080)],
                zneck=[(1.71, .735), (1.95, .715), (2.2, .680), (2.5, .630), (2.8, .575), (3.1, .545), (3.22, .530)],
                inlet=(.084, .785, .965), inlet_top=.62, split=True, steps=(), step_h=.013, hoop=None, gills=None, gill_h=.011, gill_l=.040)


def cover_warp(p):
    """Moves the finished cover (built between fixed planes) to the real airbox face and trailing edge."""
    xt, xb = p["te"]
    zt = float(p["spine"][-1][1])

    def w(v):
        x, z = v[:, 0], v[:, 2]
        d = (p["front"] - 1.71) * smoothstep(.72, .90, z) * (1 - smoothstep(1.71, 2.08, x))
        k = np.clip((z - TE_Z) / (zt - TE_Z), 0, 1)
        d = d + smoothstep(2.68, 3.22, x) * (xb + (xt - xb) * k - 3.22)
        o = v.copy()
        o[:, 0] += d
        return o
    return w


def cover_section(p, morph=None):
    mo = morph or {}
    fin, tight = mo.get("fin", 0.0), mo.get("tight", 0.0)
    wt, wn, zn = (curve(p[k], .10) for k in ("wtop", "wneck", "zneck"))
    real = curve(p["spine"], .025)
    # the crest is given where it is on the car; here it is wanted before the cover is moved into place
    X = np.linspace(1.71, 3.22, 600)
    Xr = X + (p["front"] - 1.71) * (1 - smoothstep(1.71, 2.08, X)) + smoothstep(2.68, 3.22, X) * (p["te"][0] - 3.22)
    sp = lambda x: real(np.interp(x, X, Xr))
    st = [float(np.interp(q, Xr, X)) for q in p["steps"]]

    def saw(x):
        a_ = [st[0] - .11] + st if st else []
        for q0, q1 in zip(a_, a_[1:]):
            if q0 < x <= q1:
                return p["step_h"] * (x - q0) / (q1 - q0)
        return 0.0

    def f(x):
        body = zn(x) + .10
        z = sp(x) + saw(x)
        z = z + fin * .02 * smoothstep(2.3, 2.9, x) * (1 - smoothstep(3.1, 3.2, x)) if fin > 0 else z + fin * max(z - body - .02, 0) * smoothstep(2.25, 2.7, x)
        k = 1 - .16 * tight * smoothstep(1.9, 2.4, x)
        a = wt(x)
        yi, zi = YI(x), ZI(x)
        w2 = min(wn(x) * k, yi * .97)
        b = 1 - smoothstep(1.71, 2.30, x)
        sh = A([(w2 + yi) / 2 + .01, (zn(x) + zi) / 2 + .012]) * (1 - b) + A([CELL_W(XE) * .86 - .002, cell_top(XE) - .0125]) * b
        top, sho = A([a, z - .004 - .25 * a]), A([w2 * .86 + a * .10, zn(x) + min(.10, .55 * (z - zn(x)))])
        # the crest narrows to a thin blade that stands on the shoulders of the body
        g = smoothstep(2.12, 2.72, x)
        root = (top + sho) / 2 * (1 - g) + A([a + .010, zn(x) + min(.165, .62 * (z - zn(x)))]) * g
        return A([(0, z), top, root, sho, (w2, zn(x) + .0), sh, (yi + .003 + .009 * smoothstep(1.71, 1.90, x), zi + .0015)])
    f.steps = st
    return f


def engine_cover(p, morph=None, mat="paint"):
    f = cover_section(p, morph)
    xs = np.concatenate([np.linspace(1.71, 1.80, 6), np.linspace(1.80, 3.0, 40)[1:], np.linspace(3.0, 3.22, 22)[1:]])
    if f.steps:  # a pair of sections either side of every step makes its face upright
        xs = np.sort(np.concatenate([[x for x in xs if min(abs(x - q) for q in f.steps) > .004], [q - .0004 for q in f.steps], [q + .0008 for q in f.steps]]))

    def sec(x):
        q = f(x)
        r = min(q[1][0] * 1.2, .06)
        g = smoothstep(2.12, 2.72, x)
        return q, (max(r, .0015), .30 - .24 * g, .12, .11, .045 + .05 * smoothstep(1.75, 2.3, x))
    P = half_loft(xs, sec, mat, 7, 5)
    g_ = grid(P, mat)
    if f.steps:
        nv = P.shape[1] - 1
        row, col = np.repeat(np.arange(len(P) - 1), nv), np.tile(np.arange(nv), len(P) - 1)
        thin = np.diff(xs) < .0013
        drop = P[:-1, :, 2] - P[1:, :, 2]
        g_.m[thin[row] & (np.maximum(drop[row, col], drop[row, col + 1]) > .0022)] = "black"
    m = face_out(g_.both())
    # inlet ring and duct
    hw, zb, zt = p["inlet"]
    kt = p["inlet_top"]
    edge = P[0]
    zmid = (zb + zt) / 2

    def loop(s, x, wall=0.0):
        o = roundoutline([(-hw * kt, zt), (hw * kt, zt), (hw, zmid - .02), (hw * .80, zb), (-hw * .80, zb), (-hw, zmid - .02)], [.07 * min(1, kt * 1.5), .07 * min(1, kt * 1.5), .10, .07, .07, .10], 9, 1.0)
        c = A([0, zmid])
        q = c + (o - c) * s
        return np.column_stack([np.full(len(q), x), q])
    skin, m = m, Mesh()
    out = np.vstack([edge, (edge * [1, -1, 1])[-2:0:-1]])
    from shapely.geometry import LineString, Polygon
    nk = 96
    ths = np.linspace(0, 2 * np.pi, nk, endpoint=False) + np.pi / 2
    def radial(q):
        """distance from the inlet centre to a closed loop along each direction"""
        L = Polygon(q).exterior
        r = []
        for t in ths:
            i = L.intersection(LineString([(0, zmid), (np.cos(t) * .9, zmid + np.sin(t) * .9)]))
            g_ = [i] if i.geom_type == "Point" else list(getattr(i, "geoms", []))
            r.append(max(np.hypot(h.coords[0][0], h.coords[0][1] - zmid) for h in g_))
        return A(r)
    ri, re_ = radial(loop(1.0, 0)[:, 1:]), radial(out[:, 1:])
    ri = np.minimum(ri, re_ - .016)
    at = lambda r, x: np.column_stack([np.full(nk, x) if np.isscalar(x) else x, np.cos(ths) * r, zmid + np.sin(ths) * r])
    D = [at(ri * k_, x) for k_, x in ((.80, 2.02), (.86, 1.90), (.93, 1.79), (.962, 1.735), (.980, 1.708))]
    D += [at(ri * .990 + .008 * (1 - np.cos(t)), 1.6975 - .0060 * np.sin(t)) for t in np.linspace(.3, np.pi - .5, 6)]
    r0, x0_ = ri * .990 + .008 * (1 - np.cos(np.pi - .5)), 1.6975 - .0060 * np.sin(np.pi - .5)
    gap_ = np.maximum(re_ - r0, 1e-4)
    for t in (.06, .16, .32, .52, .72, .88, .96, 1.0):
        dip = .020 * np.clip(gap_ / .10, 0, 1)
        D.append(at(r0 + gap_ * t, x0_ + (1.710 - x0_) * t + dip * np.sin(np.pi * t ** .8) ** 1.2))
    D = A(D)
    g = grid(D, "paint", closed=True)
    k = D.shape[1]
    r = np.repeat(np.arange(len(D) - 1), k)
    g.m[r < 3] = "liner"
    if normals_probe(g, r == 15)[0] > 0:
        g.flip()
    m.add(g)
    m.add(cap(D[0], "black", flip=True))
    if p["split"]:
        m.add(strut([1.76, 0, zb - .01], [1.755, 0, zt + .01], .10, mat="carbon", n=3, t=.12))
        m.add(strut([1.765, -hw, zmid - .015], [1.765, hw, zmid - .015], .09, mat="carbon", n=5, t=.12))
    intake, m = m, skin
    # cooling gills on the flanks: (first x, last x, count, lower z, upper z)
    if p.get("gills"):
        from .parts import Surf
        S = Surf(m)
        x0, x1, n, za, zb_ = p["gills"]
        for s in (1, -1):
            def flank(xx, t, s=s):
                return A([S.side(xx, float(zb_ + (za - zb_) * k_), s)[0] for k_ in t])
            for x in np.linspace(x0, x1, n):
                g = louvre(flank, x, (0, 1), p["gill_h"], p["gill_l"], 19, mat)
                m.add(g)
    if p.get("hoop"):
        from .parts import Surf, U_
        S = Surf(m)
        cx, cz, lx, lz = p["hoop"]
        th = np.linspace(0, 2 * np.pi, 41)[:-1]
        sq = lambda c: np.sign(c) * np.abs(c) ** .72
        for s in (1, -1):
            rings = []
            for k_, up in ((1.10, .0004), (1.05, .0030), (1.0, .0012), (.985, .0010), (.6, .0010), (.25, .0010)):
                rings.append(A([q_ + n_ * up for q_, n_ in (S.side(cx + sq(np.cos(t)) * lx * k_, cz + sq(np.sin(t)) * lz * k_, s) for t in th)]))
            g = grid(A(rings), "black", closed=True)
            r = np.repeat(np.arange(len(rings) - 1), len(th))
            g.m[r < 2] = "gloss"
            g.add(cap(rings[-1], "black"))
            q_ = g.v[g.f[len(th) * 3, :3]]
            m.add(g if np.cross(q_[1] - q_[0], q_[2] - q_[0])[1] * s > 0 else g.flip())
    # cannon outlet at the back
    e = P[-1]
    loop_ = np.vstack([e, (e * [1, -1, 1])[-2:0:-1]])
    c = loop_.mean(0)
    k = lambda f, dx: c + (loop_ - c) * [1, f, f] + [dx, 0, 0]
    # rolled edge, then a dark tunnel the pipes come out of
    R = A([loop_, k(.992, .0022), k(.972, .0026), k(.955, .0008), k(.945, -.010), k(.93, -.13)])
    g = grid(R, mat, closed=True)
    r = np.repeat(np.arange(len(R) - 1), R.shape[1])
    g.m[r > 0] = "gloss"
    g.m[r > 3] = "liner"
    if normals_probe(g, r == 1)[0] < 0:
        g.flip()
    m.add(g, cap(R[-1], "black", flip=False))
    w = cover_warp(p)
    return m.map(w), intake.map(w)


def normals_probe(g, sel):
    f = g.f[sel]
    a, b, c = g.v[f[:, 0]], g.v[f[:, 1]], g.v[f[:, 2]]
    n = np.cross(b - a, c - a)
    return n.sum(0)


def annulus(inner, outer, x, mat):
    """Flat face between two closed loops in a constant-x plane."""
    from mathutils.geometry import delaunay_2d_cdt
    from mathutils import Vector
    a, b = inner[:, 1:], outer[:, 1:]
    n, k = len(a), len(b)
    pts = np.vstack([a, b])
    e = [(i, (i + 1) % n) for i in range(n)] + [(n + i, n + (i + 1) % k) for i in range(k)]
    vc, _, fc, _, _, _ = delaunay_2d_cdt([Vector(q) for q in pts], e, [], 1, 1e-7)
    V = A([[v.x, v.y] for v in vc])
    F = A([f for f in fc if len(f) == 3])
    from shapely.geometry import Polygon
    from shapely import contains_xy
    hole = Polygon(a)
    c = V[F].mean(1)
    F = F[~contains_xy(hole, c[:, 0], c[:, 1])]
    v = np.column_stack([np.full(len(V), x), V])
    m = Mesh(v, np.column_stack([F, np.full(len(F), -1)]), V, mat)
    if normals_probe(m, np.arange(len(F)))[0] > 0:
        m.flip()
    return m


# ------------------------------------------------------------------ floor and diffuser
XD = 2.86  # floor / diffuser joint
RAD_ = np.radians


def floor_defaults():
    return dict(edge=[(.62, .36), (.80, .60), (1.0, .735), (1.3, .765), (2.0, .765), (2.45, .752), (2.70, .69), (2.86, .555)],
                lift=[(.62, .0), (1.2, .012), (1.7, .020), (2.2, .012), (2.6, .004), (2.86, .0)],
                board_y=.835, edgewing=(1.42, 2.62), slots=5, fence=(2.30, 2.80), board_style="tower")


def floor(p, morph=None):
    mo = morph or {}
    ed = mo.get("edge", 0.0)
    E, Lf = curve(p["edge"], .05), curve(p["lift"], .10)
    xs = np.concatenate([np.linspace(.62, 1.05, 22), np.linspace(1.05, 2.5, 30)[1:], np.linspace(2.5, XD, 16)[1:]])
    yb = curve([(.62, .16), (.9, .24), (1.2, .285), (2.4, .285), (2.86, .22)], .08)

    def sec(x):
        ye = E(x)
        l = Lf(x) + ed * .012
        a = smoothstep(.62, .85, x)
        zs = .052 * a + .012 * (1 - a)
        y1 = yb(x)
        return A([(0, .078), (min(.30, ye * .5), .076), (ye - .10, zs + .016), (ye - .03, zs + .011 + l * .5), (ye, zs + .006 + l), (ye, zs + .001 + l), (ye - .035, zs + l * .3), (y1 + .026, zs), (y1, .0), (0, .0)]), (.02, .05, .08, .003, .003, .05, .02, .008)
    P = half_loft(xs, sec, "carbon", 4, 3)
    m = grid(P, "carbon")
    e0 = P[0]
    m.add(grid(np.stack([np.column_stack([e0[:, 0], e0[:, 1] * 0, e0[:, 2]]), e0]), "carbon"))
    m = face_out(m.both())
    # bib (tea tray) and plank
    xb = np.linspace(.40, .66, 10)
    B = half_loft(xb, lambda x: (A([(0, .046), (.13 + .10 * smoothstep(.40, .62, x), .040), (.135 + .10 * smoothstep(.40, .62, x), .006), (0, 0)]) * [np.sqrt(np.clip(1 - ((.50 - x) / .102) ** 2, 0, 1)) if x < .5 else 1, 1], (.012, .008)), "carbon", 4, 3)
    b = face_out(grid(B, "carbon").both())
    m.add(b)
    pl = roundoutline([(.43, -.10), (.55, -.15), (3.05, -.15), (3.05, .15), (.55, .15), (.43, .10)], [.04, .05, .02, .02, .05, .04], 5, .2)
    m.add(plate(pl, .010, lambda ab, t: np.column_stack([ab[:, 0], ab[:, 1], t - .005]), "plank", .3, .002))
    for x in (.60, 1.75, 2.95):
        for s in (1, -1):
            m.add(revolve([(0, 0), (.018, 0), (.018, .0025), (0, .0025)], 20, "titanium").rot("x", -np.pi / 2).move([x, s * .09, -.0115]))
    # edge wing: long slender aerofoil running along the floor edge
    x0, x1 = p["edgewing"]
    n = 26
    xx = np.linspace(x0, x1, n)
    for s in (1, -1):
        rows = []
        for i, x in enumerate(xx):
            t = i / (n - 1)
            f_ = foil(9, .06, .10, .02)
            c = .052 * (np.sin(np.pi * np.clip(t * .94 + .03, 0, 1)) ** .5)
            ye = E(x) + .012
            zz = .072 + Lf(x) + .02 * t + ed * .02
            rows.append(np.column_stack([np.full(len(f_), x), s * (ye - .035 + f_[:, 0] * c), zz + f_[:, 1] * c + f_[:, 0] * c * .42]))
        w = grid(A(rows), "carbon", closed=True)
        w.add(cap(rows[0], "carbon"), cap(rows[-1], "carbon", flip=True))
        m.add(outward(w))
        for k in range(6):
            x = x0 + (x1 - x0) * (k + .5) / 6
            m.add(box([x, s * (E(x) - .016), .070 + Lf(x)], [.05, .003, .030], "carbon", .001))
    # slots ahead of the rear tyre
    for k in range(p["slots"]):
        x = 2.50 + k * .058
        for s in (1, -1):
            ye = E(x)
            o = roundoutline([(x, ye - .14), (x + .032, ye - .155), (x + .058, ye - .01), (x + .026, ye + .004)], .006, 3, .05)
            m.add(plate(o, .004, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * ab[:, 1], .078 + t + (ab[:, 1] - ye + .15) * .10]), "gloss", .06))
    # rear fence on top of the floor
    f0, f1 = p["fence"]
    if f1 > f0:
        for s in (1, -1):
            o = roundoutline([(f0, .06), (f1, .06), (f1 + .02, .17), (f1 - .06, .185), (f0 + .10, .105)], .015)
            m.add(plate(o, .005, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (E(ab[:, 0]) - .055 + (ab[:, 1] - .06) * .25) + t, ab[:, 1]]), "carbon", .05))
    # leading edge fences under the front of the floor
    for s in (1, -1):
        for k, (y, x0_, x1_) in enumerate(((.34, .80, 1.22), (.44, .86, 1.20), (.54, .92, 1.18), (.63, .98, 1.16))):
            o = roundoutline([(x0_, .058), (x0_ + .05, .010), (x1_ - .02, .022), (x1_, .058)], .010, 5)
            m.add(plate(o, .004, lambda ab, t, s=s, y=y, x0_=x0_: np.column_stack([ab[:, 0], s * (y + .55 * (ab[:, 0] - x0_) ** 1.6) + t, ab[:, 1]]), "carbon", .05))
    # floor stays
    for s in (1, -1):
        m.add(tube([[2.30, s * .50, .36], [2.36, s * .70, .098]], .0040, 10, "gloss"))
        m.add(tube([[1.55, s * .52, .16], [1.55, s * .73, .098]], .0040, 10, "gloss"))
    return m


BOARD = dict(
    # every board stands between x .66 and 1.42, 8 cm outboard of the floor edge. lead: upright element at the front (x0, x1, top, thickness);
    # panel: outline of a flat board (x, z); slats: broad louvred blades (count, x0, x1, z0, z1); low: small blades under a panel (count, x1)
    tower=dict(lead=(.680, .860, .545, .046), slats=(3, .865, 1.405, .095, .315)),
    blades=dict(lead=(.672, .705, .300, .008), slats=(4, .705, 1.300, .068, .285)),
    panel=dict(lead=(.668, .712, .440, .007), panel=[(.715, .155), (.715, .410), (.770, .492), (.905, .470), (1.085, .330), (1.235, .165)], low=(3, 1.33)),
    carbon=dict(lead=(.672, .735, .360, .010), panel=[(.742, .125), (.745, .392), (.790, .425), (1.030, .365), (1.262, .232), (1.262, .125)], low=(2, 1.36)),
    plate=dict(lead=(.670, .706, .400, .007), panel=[(.706, .120), (.706, .395), (.745, .440), (1.300, .425), (1.372, .365), (1.372, .120)], low=(2, 1.40)),
    box=dict(lead=(.680, .815, .450, .052), slats=(4, .835, 1.300, .070, .335)),
    column=dict(lead=(.695, .850, .455, .040), slats=(3, .855, 1.260, .140, .350), low=(2, 1.33)),
    fin=dict(lead=(.690, .850, .415, .014), slats=(3, .800, 1.140, .110, .320), low=(3, 1.30)),
)


def board_line(x, Y):
    """Distance from the centre line of the outer face, front to back."""
    return Y - .010 - .118 * np.clip((A(x, float) - .68) / .68, 0, 1.1) ** 1.25


def board_blades(p):
    """[(x0, x1, z0, z1)] of every blade of the board, lowest first, and the outline of its flat panel."""
    B = BOARD[p["board_style"]]
    out = []
    if B.get("low"):
        n, x1 = B["low"]
        z1 = min(q[1] for q in B["panel"]) - .008 if B.get("panel") else B["slats"][3] - .010
        h = (z1 - .066) / n
        out += [(.735 + .012 * k, x1 - .02 * k, .066 + h * k, .066 + h * (k + 1) - .006) for k in range(n)]
    if B.get("slats"):
        n, x0, x1, z0, z1 = B["slats"]
        h = (z1 - z0) / n
        out += [(x0 + .008 * k, x1 - .028 * k, z0 + h * k, z0 + h * (k + 1) - .010) for k in range(n)]
    return B, out


def floorboard(p, morph=None):
    """The board behind the front wheel."""
    m = Mesh()
    B, blades = board_blades(p)
    Y = p["board_y"]
    xa, xb, top, thick = B["lead"]
    crown = max([top] + [q[1] for q in B.get("panel", [])])
    for s in (1, -1):
        # upright at the front: a slim fin, or a hollow tower with rounded edges
        r_ = min(.45 * (xb - xa), .030)
        o = roundoutline([(xa, .062), (xb, .062), (xb - .004, top - .03), (xb - .020, top), (xa + .020, top + .004), (xa + .004, top - .04)], [.008, .008, r_, r_, r_, r_], 6, .03)
        m.add(plate(o, thick, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (board_line(ab[:, 0], Y) - thick * .4 - .045 * np.clip((ab[:, 1] - .06) / .45, 0, 1.2) ** 2 + .022 * smoothstep(xb, xa, ab[:, 0])) + s * t, ab[:, 1]]), "gloss" if thick < .02 else "carbon", .03, min(.4 * thick, .010)))
        if B.get("panel"):
            q = B["panel"]
            o = roundoutline(q, [.010] + [.045] * (len(q) - 2) + [.010], 6, .03)
            m.add(plate(o, .0075, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (board_line(ab[:, 0], Y) - .052 * np.clip((ab[:, 1] - .07) / .4, 0, 1) ** 1.4) + s * t, ab[:, 1]]), "gloss", .03, .0026))
        for k, (x0, x1, z0, z1) in enumerate(blades):  # broad cambered blades, tops leaning in, each one under the next
            rows = []
            h = z1 - z0
            for t in np.linspace(0, 1, 16):
                x = x0 + (x1 - x0) * t
                c = h * (1.12 - .10 * t)
                f = foil(10, .075, .085, .02) * c
                lean = .62 + .10 * t
                y = float(board_line(x, Y)) - .030 * max(z0 - .07, 0) / .3 - .004 - .10 * max(z0 - .1, 0) * t
                zz = z0 - .22 * max(z0 - .07, 0) * smoothstep(.35, 1.0, t)
                rows.append(np.column_stack([x + .10 * f[:, 0], s * (y - f[:, 0] * np.sin(lean) - f[:, 1] * np.cos(lean)), zz + f[:, 0] * np.cos(lean) - f[:, 1] * np.sin(lean)]))
            w = grid(A(rows), "carbon", closed=True)
            w.add(cap(rows[0], "carbon"), cap(rows[-1], "carbon", flip=True))
            m.add(outward(w))
        # second vane inboard of the board
        ht = crown * .78
        o2 = roundoutline([(xb + .030, .062), (xb + .130, .062), (xb + .140, ht * .70), (xb + .065, ht)], .02)
        m.add(plate(o2, .006, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (board_line(ab[:, 0], Y) - .100 - .06 * np.clip(ab[:, 1] / .4, 0, 1)) + s * t, ab[:, 1]]), "carbon", .03))
        # end support
        x1 = max([q[1] for q in blades] + [q[0] for q in B.get("panel", [(0, 0)])])
        zt_ = max([q[3] for q in blades if q[1] > x1 - .12] + [.13]) * .82
        o3 = roundoutline([(x1 - .075, .062), (x1 + .012, .062), (x1 + .004, zt_ * .85), (x1 - .050, zt_ + .012)], .012)
        m.add(plate(o3, .006, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (board_line(ab[:, 0], Y) - .052 - .16 * (ab[:, 1] - .06)) + s * t, ab[:, 1]]), "carbon", .03))
        # foot
        o4 = roundoutline([(xa - .01, Y + .030), (xa + .30, Y + .040), (1.10, Y - .02), (1.42, Y - .125), (1.42, .66), (.92, .62), (xa + .03, .69)], .03, 5, .05)
        m.add(plate(o4, .006, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * ab[:, 1], .064 + t + .018 * smoothstep(Y - .05, Y + .05, ab[:, 1])]), "carbon", .05))
        # stay to the cell
        zs = min(top - .05, .40)
        m.add(strut([.815, s * .245, min(zs + .10, .44)], [(xa + min(xb, xa + .08)) / 2 + .015, s * (float(board_line(.72, Y)) - thick * .5 - .045 * (zs / .45) ** 2), zs], .034, t=.3, mat="gloss", n=5))
    return m


def diffuser_defaults():
    return dict(roof=[(XD, .078), (3.0, .098), (3.2, .140), (3.45, .195), (3.70, .250)], fences=2, kick=.0, wlets=3, fence_y=(.16, .27), mouse=.0)


def diffuser(p, morph=None):
    h = (morph or {}).get("height", 0.0)
    roof = curve(p["roof"], .06)
    wd = curve([(XD, .553), (2.98, .47), (3.10, .425), (3.3, .405), (3.70, .372)], .04)
    xs = np.linspace(XD, 3.70, 30)

    def rz(x):
        return roof(x) + h * .035 * smoothstep(XD, 3.70, x)

    def sec(x):
        z, w = rz(x), wd(x)
        r = smoothstep(XD, 3.05, x)
        th = .006
        zl = .052 + .02 * r
        # upper skin from centre to outer wall foot, then back along the lower (tunnel) skin
        return A([(0, z + th + .002), (w - .02, z + th), (w + .004, z - .02 * r), (w + .012 * r + .001, zl + .010), (w + .030 * r + .002, zl), (w + .012 * r - .004, zl + .001), (w - .008, z - .025 * r - .004), (w - .035, z - .001), (0, z - .001)]), (.02, .01, .006, .002, .003, .012, .03)
    P = half_loft(xs, sec, "carbon", 4, 3)
    m = grid(P, "carbon")
    e = P[-1]
    k = len(e)
    half = k // 2
    m.add(grid(np.stack([e[:half], e[::-1][:half]]), "carbon", flip=False))
    m = face_out(m.both())
    # fences
    y0, y1 = p["fence_y"]
    for s in (1, -1):
        for i in range(p["fences"]):
            y = y0 + (y1 - y0) * (i / max(p["fences"] - 1, 1))
            pts = [(3.04 + .05 * i, .040)] + [(x, float(rz(x)) + .001) for x in np.linspace(3.06 + .05 * i, 3.69, 8)] + [(3.70, .075), (3.45, .040)]
            m.add(plate(roundoutline(pts, .006, 3, .05), .005, lambda ab, t, s=s, y=y: np.column_stack([ab[:, 0], s * (y + .10 * (ab[:, 0] - 3.05) * (i * .5 + .3)) + t, ab[:, 1]]), "carbon", .05))
        # rear corner winglets inboard of the tyre
        for i in range(p["wlets"]):
            z = .125 + .062 * i
            n = 7
            y = np.linspace(.40 - .012 * i, .545, n)
            le = np.column_stack([3.52 + .03 * i + .05 * np.linspace(0, 1, n), z + .018 * np.linspace(0, 1, n) ** 2])
            w = wing(y, le, .085 - .008 * i, .30, .07, .10, 9, "carbon")
            m.add(w if s > 0 else w.mirror())
        o = roundoutline([(3.50, .085), (3.68, .10), (3.70, .30), (3.60, .315), (3.545, .20)], .015)
        m.add(plate(o, .005, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * (.548 - .10 * (ab[:, 1] - .10)) + t, ab[:, 1]]), "carbon", .05))
    if p["mouse"]:
        from .parts import Surf
        S = Surf(m)
        th = np.linspace(0, 2 * np.pi, 33)[:-1]
        k_ = p["mouse"] ** .5
        for s in (1, -1):
            R = [A([q_ + n_ * up for q_, n_ in (S.side(3.165 + .060 * k_ * f_ * np.cos(t), .100 + .022 * k_ * f_ * np.sin(t), s) for t in th)]) for f_, up in ((1.16, .0004), (1.10, .0034), (1.0, .0014), (.6, .0012), (.2, .0012))]
            q = grid(A(R), "black", closed=True)
            q.m[np.repeat(np.arange(4), 32) < 2] = "gloss"
            q.add(cap(R[-1], "black"))
            c_ = q.v[q.f[32 * 2, :3]]
            m.add(q if np.cross(c_[1] - c_[0], c_[2] - c_[0])[1] * s > 0 else q.flip())
    # central trailing edge gurney and crash structure cut-out
    g = np.linspace(-.365, .365, 21)
    m.add(outward(grid(A([[[3.694, y, rz(3.7) + .003 + zz] for y in g] for zz in (0, .018 + p["kick"])] + [[[3.700, y, rz(3.7) + .003 + zz] for y in g] for zz in (.018 + p["kick"], 0)]), "carbon")))
    return m
