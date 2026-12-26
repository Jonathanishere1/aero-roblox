"""Shut lines, fasteners, brackets and small hardware that sit on the bodywork, wings, floor and diffuser.
Everything here goes in nodes ending in _hd. Point counts never depend on shape, so the same morphs work."""
from .parts import *
from .body import CELL_W, XA, XC, XD, XE, YI, ZI, R55, cell_top, floor_defaults
from .rear import ball


def ring(S, x, c, a0, a1, n=40, lean=0.0):
    """Section line around a body: rays from outside towards the axis point c=(y,z), angles in degrees from +Y, up positive."""
    P, N = [], []
    for t in np.linspace(0, 1, n):
        a = RAD(a0 + (a1 - a0) * t)
        d = A([0, np.cos(a), np.sin(a)])
        o = A([x + lean * (t - .5), c[0], c[1]])
        p, q = S.ray(o + d * 1.1, -d)
        P.append(p)
        N.append(q)
    # sections with a crease make single rays jump, so smooth the line and drop it back on the skin
    P = [A(S.tree.find_nearest(Vector(q))[0]) for q in gaussian_filter1d(A(P), 2.0, axis=0, mode="nearest")]
    N = gaussian_filter1d(A(N), .8, axis=0, mode="nearest")
    return A(P), N / np.linalg.norm(N, axis=1, keepdims=True)


def cut(m, x, c, a0, a1, n=100, lean=0.0):
    """True cross-section of the right half of a skin, cropped to the run between two angles seen from c=(y,z). For undercut shapes, where rays jump."""
    V = A(m.v)
    r = V[(V[:, 1] > .02) & (abs(V[:, 0] - x) < .12)]
    lo, hi = r[:, 2].min(), r[:, 2].max()
    g = V[:, 0] - x - lean * (.5 - np.clip((V[:, 2] - lo) / (hi - lo), 0, 1))
    link, pt = {}, {}
    for f in m.f:
        f = [int(i) for i in f if i >= 0]
        if min(V[i, 1] for i in f) < .02 or max(g[i] for i in f) < 0 or min(g[i] for i in f) > 0:
            continue
        e = []
        for a, b in zip(f, f[1:] + f[:1]):
            if (g[a] > 0) != (g[b] > 0):
                k = (min(a, b), max(a, b))
                pt[k] = V[a] + (V[b] - V[a]) * g[a] / (g[a] - g[b])
                e.append(k)
        if len(e) == 2:
            link.setdefault(e[0], []).append(e[1])
            link.setdefault(e[1], []).append(e[0])
    best, seen = [], set()
    for s in sorted(link, key=lambda k: len(link[k])):  # open ends first
        if s in seen:
            continue
        run, k = [], s
        while k is not None:
            seen.add(k)
            run.append(k)
            k = next((q for q in link[k] if q not in seen), None)
        if len(run) > len(best):
            best = run
    P = A([pt[k] for k in best])
    a = np.degrees(np.unwrap(np.arctan2(P[:, 2] - c[1], P[:, 1] - c[0])))
    a -= 360 * np.round((a[np.argmax(P[:, 2])] - 90) / 360)
    i, j = int(np.argmin(abs(a - a0))), int(np.argmin(abs(a - a1)))
    P = P[i:j + 1] if i < j else P[j:i + 1][::-1]
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    t = np.linspace(0, L[-1], n)
    P = np.column_stack([np.interp(t, L, P[:, i]) for i in range(3)])
    S = Surf(m)
    h = [S.tree.find_nearest(Vector(q)) for q in gaussian_filter1d(P, 1.2, axis=0, mode="nearest")]
    P, N = A([q[0] for q in h]), A([q[1] for q in h])
    N *= np.where((N * (P - [x, c[0], c[1]]) * [0, 1, 1]).sum(1) < 0, -1, 1)[:, None] if (N * (P - [x, c[0], c[1]]) * [0, 1, 1]).sum() < 0 else 1
    N = gaussian_filter1d(N, 1.5, axis=0, mode="nearest")
    return P, N / np.linalg.norm(N, axis=1, keepdims=True)


def shut(m, S, P, N, count=0, inset=.012, r=.0050, kind="dzus", w=.0016, mat="metal", both=False):
    """Panel gap along a ready path, with fasteners beside it."""
    m.add(ribbon(P, N, w))
    if not count:
        return
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    t = np.gradient(P, axis=0)
    for k in np.linspace(.05, .95, count) * L[-1]:
        q, nn, tt = (A([np.interp(k, L, v[:, i]) for i in range(3)]) for v in (P, N, t))
        nn, tt = U_(nn), U_(tt)
        for sg in ((1, -1) if both else (1,)):
            e = S.tree.find_nearest(Vector(q + np.cross(nn, tt) * inset * sg))
            n2 = A(e[1])
            m.add(screw(A(e[0]), n2 if n2 @ nn > 0 else -n2, r, kind, mat, k * 31))


def studs(m, S, pts, kind="side", s=1, r=.0040, fk="torx", mat="metal"):
    for i, (a, b) in enumerate(pts):
        p, n = S.side(a, b, s) if kind == "side" else S.top(a, b) if kind == "top" else S.under(a, b)
        m.add(screw(p, n, r, fk, mat, i * .7))


line = lambda a, b, n: np.linspace(A(a, float), A(b, float), n)


def lug(m, p, n, up, L=.034, w=.013, t=.0016, mat="titanium", bolts=2):
    """Folded metal tab with screws."""
    m.add(put(box([0, t / 2, 0], [w, t, L], mat, min(t, w) * .3), p, n, up=up))
    v = U_(A(up) - A(n) * (A(up) @ A(n)))
    for k in np.linspace(-.32, .32, bolts):
        m.add(screw(A(p) + v * L * k + U_(n) * t, n, min(.0030, w * .26), "torx", "metal"))


# ------------------------------------------------------------------ nose and cell
def nose_hd(m, p):
    S, h = Surf(m), Mesh()
    # nose to chassis joint, tip vanity panel and a small inspection hatch
    P, N = ring(S, XA - .006, (0, .40), 218, -38, 110)
    shut(h, S, P, N, 9, -.013, .0048, "csk")
    P, N = ring(S, -1.02, (0, .20), 215, -35, 80)
    shut(h, S, P, N, 5, .012, .0036, "csk")
    y = p["mid_w"] * .48
    panel(h, S, [(-.42, -y), (-.23, -y), (-.23, y), (-.42, y)], "top", 1, 8, .0044, .010, "dzus", .0014, False, close=True)
    for s in (1, -1):
        # locking pins either side, jack point, camera window and its bezel
        studs(h, S, [(-.150, .330), (-.150, .420)], "side", s, .0070, "hex", "titanium")
        c, n = S.side(-.62, float(R55(-.62)) - .090, s)
        h.add(put(rev([(0, 0), (.0105, 0), (.0100, .0010), (0, .0012)], 22, "black"), c, n), put(rev([(.0105, 0), (.0135, 0), (.0130, .0016), (.0105, .0016)], 22, "alloy"), c, n))
        w = np.interp(-.5, [-.95, -.5], [p["mid_w"], .150])
        e = A([-.6015, s * (w + .030), R55(-.5) - .045])
        h.add(put(rev([(0, 0), (.0068, 0), (.0062, .0022), (0, .0034)], 18, "lens"), e, [-1, 0, 0]), put(rev([(.0068, -.001), (.0090, -.001), (.0084, .0018), (.0068, .0018)], 18, "alloy"), e, [-1, 0, 0]))
    # pitot base plate
    c, n = S.top(-.672, .0085)
    c = A([-.662, 0, c[2]])
    h.add(put(rev([(0, 0), (.0135, 0), (.0125, .0022), (.0070, .0030), (.0060, .0090), (0, .0090)], 22, "alloy"), c, n))
    for k in range(3):
        a = 2 * np.pi * k / 3
        h.add(screw(c + [np.cos(a) * .0098, np.sin(a) * .0098, .0024], n, .0016, "torx", "metal"))
    return h


def monocoque_hd(m):
    S, h = Surf(m), Mesh()
    # suspension access hatch with captive fasteners, second small hatch, dash seam
    panel(h, S, [(-.055, -.105), (.36, -.120), (.40, -.060), (.40, .060), (.36, .120), (-.055, .105)], "top", 1, 16, .0052, .012, close=True, ends=False)
    panel(h, S, [(.47, -.105), (.66, -.120), (.66, .120), (.47, .105)], "top", 1, 9, .0046, .011, close=True, ends=False)
    P, N = ring(S, XA + .010, (0, .40), 218, -38, 110)
    for s in (1, -1):
        panel(h, S, [(.10, .28), (.36, .26), (.38, .40), (.12, .42)], "side", s, 10, .0044, .011, close=True, ends=False)
        panel(h, S, [(.80, .33), (.80, .47), (.99, .50)], "side", s, 6, .0044, .011)
        # tether and pickup bolts beside each suspension leg
        studs(h, S, [(-.085, .470), (-.060, .470), (.300, .470), (.325, .470), (-.080, .235), (.350, .300), (.330, .222), (.395, .222)], "side", s, .0052, "hex", "titanium")
        studs(h, S, [(x, .355) for x in np.linspace(.50, .74, 5)], "side", s, .0042, "csk")
        for z in (.435, .455):
            q, n = S.side(.545, z, s)
            h.add(label(q + n * .0004, n, .050, .010, "label", [0, 0, 1]))
        # external switch panel: pull ring, extinguisher push and neutral
        q, n = S.side(.640, .452, s)
        h.add(put(rev([(0, 0), (.0100, 0), (.0100, .0030), (.0080, .0042), (0, .0042)], 20, "led" if s > 0 else "blue"), q, n), put(rev([(.0100, 0), (.0128, 0), (.0124, .0018), (.0100, .0018)], 22, "alloy"), q, n))
    # aerial foot and cable clips over the dash
    c, n = S.top(.43, .008)
    h.add(put(box([0, .0015, 0], [.022, .003, .072], "alloy", .001), [.432, 0, c[2]], [0, 0, 1], up=[1, 0, 0]))
    for x in (.405, .459):
        h.add(screw([x, 0, c[2] + .003], [0, 0, 1], .0026, "torx", "metal"))
    return h


# ------------------------------------------------------------------ sidepods and engine cover
def sidepods_hd(m, p):
    """Right side only; the caller mirrors."""
    S, h = Surf(m), Mesh()
    P, N = cut(m, 1.36, (.44, .37), 100, -62, 120, -.05)
    shut(h, S, P, N, 9, .013)
    P, N = cut(m, 2.02, (.42, .34), 100, -66, 120, .03)
    shut(h, S, P, N, 9, .013)
    P, N = cut(m, 2.66, (.24, .40), 92, -58, 80, .05)
    shut(h, S, P, N, 5, .012)
    # screws round the inlet lip and along the foot
    P, N = ring(S, p["x0"] + .115 + max(p["lip"], 0) * .55, (.50, (p["inlet"][2] + p["inlet"][3]) / 2), 96, -80, 26)
    for i in range(2, 25, 4):
        h.add(screw(P[i], N[i], .0032, "csk", "metal", i))
    # louvre insert: shut line and screws
    a, b = p["louvre_x"]
    if p["louvres"]:
        from .body import _spt, sidepod_section
        f = sidepod_section(p)[0]
        s0, s1 = p["louvre_s"]
        q = lambda x, s: (x, float(_spt(f, None, x, s, 6, 5)[0, 1]))
        panel(h, S, [q(a - .030, s0 - .05), q((a + b) / 2, s0 - .05), q(b + .075, s0 - .05), q(b + .075, s1 + .07), q((a + b) / 2, s1 + .07), q(a - .030, s1 + .07)], "top", 1, 14, .0040, .009, "dzus", .0014, False, close=True, n=170)
    # impact structure tips and a cable grommet low on the flank
    for x, z in ((1.62, .245), (1.62, .275)):
        q, n = S.side(x, z)
        h.add(screw(q, n, .0044, "csk", "metal"))
    return h


def engine_cover_hd(m, p):
    S, h = Surf(m), Mesh()
    for x, c, a, k, l in ((2.045, .72, -10, 13, -.02), (2.56, .64, -9, 13, .035), (2.86, .59, -8, 9, .05)):
        P, N = ring(S, x, (0, c), 180 - a, a, 150, 0)
        P2 = P
        shut(h, S, P2, N, k, .012)
    for s in (1, -1):
        panel(h, S, [(1.74, .640), (1.98, .642), (2.36, .616), (2.80, .558), (3.12, .515)], "side", s, 16, .0048, .012)
        # refuelling and electrical connector hatch
        panel(h, S, [(2.10, .815), (2.21, .812), (2.215, .866), (2.105, .870)], "side", s, 6, .0036, .008, "dzus", .0014, False, close=True)
        # rolled heat edge screws at the tail
        for z in (.545, .590):
            q, n = S.side(3.195, z, s)
            h.add(screw(q, n, .0030, "csk", "metal"))
        # roll hoop lifting points
        q, n = S.side(float(p["front"]) + .045, .905, s)
        h.add(put(rev([(0, 0), (.0080, 0), (.0076, .0010), (0, .0011)], 20, "black"), q, n), put(rev([(.0080, 0), (.0108, 0), (.0104, .0016), (.0080, .0016)], 22, "titanium"), q, n))
    return h


# ------------------------------------------------------------------ floor
def floor_hd(m, p, E, Lf):
    """Right side only; the caller mirrors."""
    S, h = Surf(m), Mesh()
    # screws along the foot of the pods and near the edge, metal edge clips
    studs(h, S, [(x, float(E(x)) - .118) for x in np.linspace(1.06, 2.40, 12)], "top", 1, .0040, "csk")
    studs(h, S, [(x, .47) for x in np.linspace(2.46, 2.80, 4)] + [(2.60, .34), (2.72, .30), (2.82, .26)], "top", 1, .0044, "torx", "titanium")
    P, N = S.path([(1.40, float(E(1.40)) - .085), (1.90, float(E(1.90)) - .088), (2.40, float(E(2.40)) - .092)], "top", 1, n=48)
    h.add(ribbon(P, N, .0018))
    P, N = S.path([(1.02, .47), (1.02, float(E(1.02)) - .012)], "top", 1, n=12)
    h.add(ribbon(P, N, .0016))
    P, N = S.path([(2.44, .40), (2.44, float(E(2.44)) - .012)], "top", 1, n=12)
    shut(h, S, P, N, 6, .012, .0036, "csk")
    # edge wing brackets with two bolts each
    x0, x1 = p["edgewing"]
    for k in range(9):
        x = x0 + (x1 - x0) * (k + .5) / 9
        q, n = S.top(x, float(E(x)) - .040)
        lug(h, q, n, [0, 1, 0], .046, .013, .0018)
    # slots ahead of the rear tyre: folded metal bridges, then an upswept slatted deck
    for k in range(p["slots"]):
        x = 2.50 + k * .058
        ye = float(E(x))
        for d in (.030, .105):
            q, n = S.top(x + .020, ye - d)
            lug(h, q + [0, 0, .0045], n, [1, .1, 0], .052, .011, .0020)
    for k in range(5):
        x = 2.700 + .030 * k
        ye = float(E(x))
        y = np.linspace(ye - .115, ye - .008, 9)
        t = (y - y[0]) / (y[-1] - y[0])
        h.add(wing(y, np.column_stack([np.full(9, x), .098 + .004 * k + .034 * t ** 2]), np.full(9, .034), RAD(20 + 5 * k), .08, .10, 9, "gloss"))
    for d in (.112, .058):
        o = roundoutline([(2.690, .072), (2.862, .070), (2.868, .124), (2.700, .108)], .006, 4)
        h.add(plate(o, .0022, lambda ab, t, d=d: np.column_stack([ab[:, 0], E(ab[:, 0]) - d + t, ab[:, 1]]), "titanium", .05, .0006))
    # stays: threaded ends, lock nuts and floor brackets
    for a, b in (((2.30, .50, .36), (2.36, .70, .085)), ((1.55, .52, .16), (1.55, .73, .085))):
        a, b = A(a), A(b)
        d = U_(b - a)
        q, n = S.top(b[0], b[1])
        h.add(clevis(q + [0, 0, .017], [1, 0, 0], [0, 0, -1], .0066, .013, .015, .0026), tube([a + d * .02, b - d * .030], .0052, 12, "steel"), tube([b - d * .032, q + [0, 0, .017]], .0032, 10, "titanium"), put(rev([(0, 0), (.0066, 0), (.0066, .006), (0, .006)], 6, "metal"), b - d * .034, d), ball(q + [0, 0, .017], .0050, "steel"))
    # tyre temperature sensor and its loom, floor load sensor, pressure port block
    q, n = S.top(2.62, .455)
    h.add(box(q + [0, 0, .011], [.034, .026, .022], "plastic", .004), put(rev([(0, 0), (.0062, 0), (.0058, .0024), (0, .0030)], 16, "lens"), q + [.017, .004, .013], [1, .35, 0]), wire([q + [-.017, 0, .010], q + [-.06, -.02, .006], q + [-.14, -.05, .004], q + [-.22, -.075, .004]], .0020), label(q + [0, 0, .0222], [0, 0, 1], .022, .012, "label", [1, 0, 0]))
    q, n = S.top(1.24, .60)
    h.add(box(q + [0, 0, .006], [.030, .020, .012], "alloy", .002))
    for k in range(4):
        h.add(tube([q + [.015, -.0066 + .0044 * k, .006], q + [.022, -.0066 + .0044 * k, .006]], .0011, 6, "steel"))
    # skid and plank fixings from below, ride height sensor windows
    for x in np.linspace(.70, 2.90, 9):
        h.add(screw([x, .128, -.0056], [0, 0, -1], .0058, "csk", "titanium"))
    for x in (.56, 2.90):
        h.add(put(rev([(0, 0), (.0120, 0), (.0110, .0020), (0, .0022)], 20, "visor"), [x, .045, -.0056], [0, 0, -1]))
    return h


def floorboard_hd(m, p):
    from .body import board_blades, board_line
    S, h = Surf(m), Mesh()
    B, blades = board_blades(p)
    Y = p["board_y"]
    xa, xb, top, thick = B["lead"]
    # thin metal ties behind the blades, bolted at each one
    for t in (.30, .66) if len(blades) > 1 else ():
        P = []
        for x0, x1, z0, z1 in blades:
            x = x0 + (x1 - x0) * t
            zz = z0 - .22 * max(z0 - .07, 0) * smoothstep(.35, 1.0, t)
            y = float(board_line(x, Y)) - .030 * max(z0 - .07, 0) / .3 - .10 * max(z0 - .1, 0) * t
            P.append([x, y - .56 * (z1 - z0) - .006, zz + .55 * (z1 - z0)])
        P = A(P)
        g = np.stack([np.column_stack([P[:, 0] + e, P[:, 1] + o, P[:, 2]]) for e, o in ((-.008, -.001), (.008, -.001), (.008, .001), (-.008, .001))], 1)
        q = grid(g, "titanium", closed=True)
        h.add(outward(q.add(cap(g[0], "titanium"), cap(g[-1], "titanium", flip=True))))
        for a in P:
            h.add(screw(a + [0, -.0012, 0], [0, -1, 0], .0030, "hex", "metal"))
            c, n = S.side(a[0], a[2])
            h.add(screw(c, n, .0026, "csk", "metal"))
    if thick > .02:  # seam round the access panel of the tower
        zc = np.linspace(.12, top - .06, 5)
        studs(h, S, [(xa + .022, z) for z in zc] + [(xb - .022, z) for z in zc], "side", 1, .0030, "csk")
    if B.get("panel"):
        c = A(B["panel"]).mean(0)
        studs(h, S, [tuple(c + (A(q) - c) * .86) for q in B["panel"]], "side", 1, .0030, "csk")
    studs(h, S, [(x, Y + .012 - .05 * smoothstep(.95, 1.1, x)) for x in np.linspace(xa + .06, 1.04, 6)] + [(1.18, .70), (1.30, .69)], "top", 1, .0036, "csk")
    q, nn = S.side((xa + min(xb, xa + .08)) / 2 + .015, min(top - .05, .40))
    lug(h, q, nn, [0, 0, 1], .036, .016, .0020)
    return h


# ------------------------------------------------------------------ diffuser
def diffuser_hd(m, p, rz, wd):
    """Right side only; the caller mirrors."""
    S, h = Surf(m), Mesh()
    studs(h, S, [(x, float(wd(x)) - .030) for x in np.linspace(2.92, 3.62, 8)], "top", 1, .0040, "csk")
    studs(h, S, [(2.885, y) for y in np.linspace(.18, .52, 7)], "top", 1, .0042, "torx", "titanium")
    P, N = S.path([(2.905, .16), (2.905, .52)], "top", 1, .02)
    h.add(ribbon(P, N, .0018))
    P, N = S.path([(3.26, .13), (3.26, float(wd(3.26)) - .015)], "top", 1, .02)
    shut(h, S, P, N, 5, .012, .0036, "csk")
    # saw-tooth trailing edge strip
    y = np.linspace(.115, float(wd(3.70)) - .012, 15)
    z = float(rz(3.70)) + .021 + p["kick"]
    for a, b in zip(y[:-1], y[1:]):
        h.add(plate(A([(a + .0006, 0), (b - .0006, 0), ((a + b) / 2, .012)]), .0016, lambda ab, t, z=z: np.column_stack([3.6955 + t, ab[:, 0], z - .004 + ab[:, 1]]), "carbon", .05))
    # ladder of short turning vanes between the side wall and the outer plate
    for k in range(6):
        zz = .110 + .034 * k
        yy = np.linspace(.405, .530 - .012 * k, 7)
        t = (yy - yy[0]) / (yy[-1] - yy[0])
        h.add(wing(yy, np.column_stack([3.618 + .010 * t, zz + .010 * t ** 2]), np.full(7, .040), RAD(24), .09, .10, 9, "carbon"))
    o = roundoutline([(3.600, .092), (3.672, .096), (3.672, .315), (3.615, .305)], .006, 4)
    h.add(plate(o, .0024, lambda ab, t: np.column_stack([ab[:, 0], np.full(len(ab), .404) + t, ab[:, 1]]), "carbon", .05, .0007))
    for zz in (.120, .200, .285):
        h.add(screw([3.655, .5505 - .10 * (zz - .10), zz], [0, 1, .1], .0032, "torx", "metal"), screw([3.655, .4028, zz], [0, -1, 0], .0030, "hex", "metal"))
    # fence feet
    for i in range(p["fences"]):
        y_ = p["fence_y"][0] + (p["fence_y"][1] - p["fence_y"][0]) * (i / max(p["fences"] - 1, 1))
        for x in (3.18, 3.38, 3.58):
            yy = y_ + .10 * (x - 3.05) * (i * .5 + .3)
            q, n = S.top(x, yy)
            h.add(screw(q, n, .0034, "torx", "titanium"))
    return h


# ------------------------------------------------------------------ front wing
def front_wing_hd(o, p, geo):
    """o holds the finished wing meshes; geo the section data (yf, l1, c1, a1, l2, c2, a2). Right side only."""
    main, f1, f2, end, det = Mesh(), Mesh(), Mesh(), Mesh(), Mesh()
    yf, l1, c1, a1, l2, c2, a2 = geo
    at = lambda y, l, c, a, u, lift: (lambda i: A([i(l[:, 0]) + u * i(c) * np.cos(i(a)), y, i(l[:, 1]) + u * i(c) * np.sin(i(a)) + lift]))(lambda q: float(np.interp(y, yf, q)))
    # hinge brackets: thin forked lugs with a pin, between each pair of elements
    for y in (.150, .315, .480, .635):
        for (l, c, a), T, h in (((l1, c1, a1), f1, .010), ((l2, c2, a2), f2, .009)):
            q = at(y, l, c, a, .055, .013)
            ang = float(np.interp(y, yf, a))
            d = A([np.cos(ang), 0, np.sin(ang)])
            up = A([-np.sin(ang), 0, np.cos(ang)])
            k = roundoutline([(-.024, -.012), (.022, -.012), (.030, -.002), (.004, .008), (-.018, .006)], .004, 4)
            for e in (-.0032, .0032):
                T.add(plate(k, .0014, lambda ab, t, q=q, d=d, up=up, e=e: q + ab[:, :1] * d + ab[:, 1:] * up + (e + t)[:, None] * A([0, 1.0, 0]), "titanium", .1, .0004))
            T.add(tube([q + [0, -.0058, 0], q + [0, .0058, 0]], .0024, 10, "steel"))
            for u in (-.013, .015):
                T.add(screw(q + d * u + [0, .0040, 0] - up * .005, [0, 1, 0], .0016, "torx", "metal"))
    # trim tab fixings near the tail of the upper flap
    for y in np.linspace(.18, .62, 9):
        q = at(y, l2, c2, a2, .93, .006)
        f2.add(screw(q, [-np.sin(float(np.interp(y, yf, a2))), 0, np.cos(float(np.interp(y, yf, a2)))], .0020, "torx", "metal"))
    S = Surf(o["main"])
    # main plane: ballast plugs, joint line near the nose, tapping points
    for y in (.20, .26, .52, .58):
        q, n = S.top(float(curve(p["le"], .07)(y)) + .055, y)
        main.add(screw(q, n, .0046, "csk", "metal"))
    P, N = S.path([(-1.235, .118), (-1.02, .118)], "top", 1, .02)
    main.add(ribbon(P, N, .0014))
    # inboard actuator: faired cylinder, rod and crank to the first flap
    q = at(p["y0"] + .004, l1, c1, a1, .30, .026)
    det.add(tube(crspline([q + [-.115, -.020, -.002], q + [-.105, -.020, 0], q + [-.05, -.020, .006], q + [.02, -.020, .010], q + [.05, -.020, .012]], 20), np.interp(np.linspace(0, 1, 20), [0, .06, .3, .8, 1], [.003, .0100, .0138, .0125, .0085]), 18, "gloss"), tube([q + [.045, -.020, .012], q + [.082, -.020, .020]], .0036, 10, "steel"), clevis(q + [.086, -.020, .021], [0, 1, 0], [.3, 0, -1], .0052, .009, .014, .0022, base=False))
    # endplate: split line, screws, tyre camera and skid
    E = Surf(o["endplates"])
    panel(end, E, [(-.900, .115), (-.800, .290), (-.565, .318)], "side", 1, 7, .0032, .010, "csk", .0014)
    studs(end, E, [(-.94, .110), (-.80, .100), (-.66, .100), (-.55, .100), (-.525, .180), (-.530, .260)], "side", 1, .0034, "torx")
    c, n = E.side(-.548, .215)
    end.add(put(box([0, .005, 0], [.026, .012, .044], "plastic", .004), c, n, up=[1, 0, .1]), put(rev([(0, 0), (.0060, 0), (.0054, .0022), (0, .0030)], 16, "visor"), c + n * .010 + [.012, 0, 0], [.7, 1, 0]))
    for x0, z0, c0 in p["dive"] or ():
        for u in (.28, .70):
            c, n = E.side(x0 + c0 * u, z0 + .024 + .29 * c0 * u)
            lug(end, c, n, [1, 0, .25], .034 * min(1, c0 / .15), .012, .0016)
    # footplate: small upright vane, row of screws, titanium skid blocks underneath
    F = p["foot"]
    o_ = roundoutline([(-.745, .108), (-.560, .100), (-.545, .175), (-.600, .190), (-.690, .150)], .012, 5)
    end.add(plate(o_, .0032, lambda ab, t: np.column_stack([ab[:, 0], F - .085 + .10 * (ab[:, 0] + .65) + .18 * (ab[:, 1] - .10) + t, ab[:, 1]]), "carbon", .04, .001))
    studs(end, E, [(x, .705) for x in np.linspace(-.86, -.54, 5)], "top", 1, .0030, "csk")
    for x in (-.84, -.62):
        end.add(box([x, .678, .0535], [.070, .014, .0055], "titanium", .002), screw([x, .678, .0505], [0, 0, -1], .0030, "csk", "metal"))
    return dict(main_hd=main, flap1_hd=f1, flap2_hd=f2, endplates_hd=end, detail_hd=det)
