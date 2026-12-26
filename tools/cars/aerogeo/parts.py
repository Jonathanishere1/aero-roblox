"""Small hardware drawn at real size: fasteners, welds, clamps, fittings, hoses, joints and panel gaps.

Shapes follow ordinary motorsport hardware (quarter-turn fasteners, AN fittings, V-band clamps, spherical bearings).
Local +Y of every item is the outward direction; `put` places it on a surface."""
from .kernel import *
from mathutils import Vector
from mathutils.bvhtree import BVHTree

RAD = np.radians
U_ = lambda v: A(v, float) / max(np.linalg.norm(v), 1e-12)


def basis(n, up=None):
    n = U_(n)
    a = A([0, 0, 1.0]) if up is None else A(up, float)
    if abs(U_(a) @ n) > .96:
        a = A([1.0, 0, 0])
    u = U_(np.cross(a, n))
    return u, np.cross(n, u), n


def put(m, p, n, spin=0.0, up=None):
    """Place a mesh built around the origin with +Y outward at point p facing n. Local +Z points along `up`."""
    u, v, w = basis(n, up)
    c, s = np.cos(spin), np.sin(spin)
    U = c * u + s * v
    V = np.cross(w, U)
    o = m.copy()
    o.v = A(p, float) + m.v[:, :1] * -U + m.v[:, 1:2] * w + m.v[:, 2:3] * V
    return o


def rev(profile, n=24, mat="metal", axis="y"):
    return outward(revolve(profile, n, mat, axis=axis))


# ------------------------------------------------------------------ fasteners
_T = {}


def _screw(kind, r, mat):
    k = (kind, round(r, 5), mat)
    if k in _T:
        return _T[k]
    if kind == "csk":  # countersunk, hexagon socket, flush
        m = rev([(0, -.0002), (r * 1.12, -.0002), (r * 1.10, .00025), (r * .94, .0005), (r * .50, .0005), (r * .46, -.0001)], 14, mat)
        m.add(rev([(r * .50, .00052), (r * .44, .00056), (0, .00056)], 6, "black"))
    elif kind == "cap":  # socket cap screw
        m = rev([(0, 0), (r * 1.35, 0), (r * 1.35, r * .22), (r * 1.02, r * .24), (r * 1.0, r * 1.05), (r * .86, r * 1.22), (r * .52, r * 1.22), (r * .50, r * .75)], 14, mat)
        m.add(rev([(r * .54, r * 1.20), (r * .50, r * .80), (0, r * .78)], 6, "black"))
    elif kind == "hex":  # flanged hexagon with a thread end
        m = rev([(0, 0), (r * 1.75, 0), (r * 1.72, r * .18), (r * 1.2, r * .34), (0, r * .34)], 18, mat)
        m.add(rev([(0, r * .3), (r * 1.18, r * .3), (r * 1.18, r * .98), (r * 1.0, r * 1.15), (0, r * 1.15)], 6, mat), rev([(0, r), (r * .58, r), (r * .58, r * 1.55), (r * .48, r * 1.65), (0, r * 1.65)], 10, mat))
    elif kind == "dzus":  # quarter-turn panel fastener
        m = rev([(0, -.0002), (r * 1.22, -.0002), (r * 1.2, .0003), (r * 1.02, .0006), (r * .96, .0001), (r * .30, -.00005), (0, -.00005)], 18, mat)
        m.add(box([0, .0002, 0], [r * 1.5, .0005, r * .24], "black"))
    elif kind == "rivet":
        m = rev([(0, 0), (r, 0), (r * .92, r * .30), (r * .55, r * .48), (0, r * .52)], 10, mat)
    elif kind == "torx":  # low button head
        m = rev([(0, 0), (r, 0), (r * .98, r * .22), (r * .74, r * .50), (r * .44, r * .56), (r * .42, r * .2)], 16, mat)
        m.add(rev([(r * .46, r * .54), (r * .42, r * .22), (0, r * .2)], 6, "black"))
    _T[k] = m
    return m


def screw(p, n, r=.004, kind="csk", mat="metal", spin=0.0):
    return put(_screw(kind, r, mat), p, n, spin)


def screws(m, pts, n, r=.004, kind="csk", mat="metal"):
    for i, p in enumerate(pts):
        m.add(screw(p, n[i] if np.ndim(n) == 2 else n, r, kind, mat, .7 * i))
    return m


# ------------------------------------------------------------------ rings, welds, clamps
def ringat(p, axis, R, n=48):
    u, v, _ = basis(axis)
    th = np.linspace(0, 2 * np.pi, n, endpoint=False)
    return A(p, float) + R * (np.cos(th)[:, None] * u + np.sin(th)[:, None] * v)


def loop_tube(P, r, n=6, mat="metal", flat=1.0, axis=None):
    """Closed tube along a loop of points. r may vary round the loop."""
    P = A(P, float)
    k = len(P)
    r = np.broadcast_to(A(r, float), (k,))
    t = np.roll(P, -1, 0) - np.roll(P, 1, 0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    c = P.mean(0)
    ax = U_(np.cross(P[0] - c, P[k // 4] - c)) if axis is None else U_(axis)
    o = np.cross(t, ax)
    th = np.linspace(0, 2 * np.pi, n, endpoint=False)
    G = P[:, None] + r[:, None, None] * (np.cos(th)[None, :, None] * o[:, None] * flat + np.sin(th)[None, :, None] * ax)
    return outward(grid(np.concatenate([G, G[:1]]), mat, closed=True))


def weld_ring(p, axis, R, mat="steel", w=.0016, n=84, seed=0):
    """TIG bead: overlapping puddles round a tube joint."""
    th = np.arange(n) / n * 2 * np.pi
    ph = (th * n / (2 * np.pi)) % 3 / 3
    rng = np.random.default_rng(seed)
    r = w * (.80 + .34 * ph ** .7) * (1 + .06 * rng.standard_normal(n))
    return loop_tube(ringat(p, axis, R, n), r, 5, mat, .62, axis).heat(.62)


def seam_bead(path, w=.0011, mat="steel", seed=0):
    n = len(path)
    ph = np.arange(n) % 3 / 3
    return tube(path, w * (.8 + .35 * ph), 5, mat).heat(.55)


def vband(p, axis, R, mat="steel", w=.012, spin=0.0):
    """V-band clamp with its T-bolt and nut."""
    m = rev([(R + .0006, -w / 2), (R + .0022, -w / 2), (R + .0060, -w * .22), (R + .0060, w * .22), (R + .0022, w / 2), (R + .0006, w / 2), (R + .0046, w * .16), (R + .0046, -w * .16), (R + .0006, -w / 2)], 60, mat)
    a = R + .0095
    for s in (-1, 1):
        m.add(tube([[a, -w * .42, s * .008], [a, w * .42, s * .008]], .0034, 12, "metal"))
    m.add(tube([[a, 0, -.017], [a, 0, .021]], .0021, 10, "titanium"))
    m.add(rev([(0, 0), (.0046, 0), (.0046, .0052), (.0036, .006), (0, .006)], 6, "metal").rot("x", np.pi / 2).move([a, 0, .0125]))
    m.add(box([a, 0, -.0165], [.007, .006, .004], "metal", .001))
    return put(m, p, axis, spin)


def hoseclamp(p, axis, R, w=.008, spin=0.0):
    m = rev([(R, -w / 2), (R + .0009, -w / 2), (R + .0009, w / 2), (R, w / 2), (R, -w / 2)], 40, "metal")
    m.add(box([R + .0042, 0, 0], [.0068, w * .95, .013], "metal", .0014), rev([(0, 0), (.0030, 0), (.0030, .004), (0, .004)], 6, "metal").rot("x", np.pi / 2).move([R + .0046, 0, .0065]))
    return put(m, p, axis, spin)


def ziptie(p, axis, R, spin=0.0, mat="label"):
    m = rev([(R, -.0013), (R + .0007, -.0013), (R + .0007, .0013), (R, .0013), (R, -.0013)], 20, mat)
    m.add(box([R + .0018, 0, 0], [.0036, .0042, .0050], mat, .0006), box([R + .0062, 0, .0008], [.0060, .0022, .0009], mat))
    return put(m, p, axis, spin)


# ------------------------------------------------------------------ hoses, wires, connectors
def fitting(p, d, r, col="anoblue"):
    """AN hose end: socket, hexagon and nose. d points out of the hose."""
    m = rev([(0, 0), (r * 1.22, 0), (r * 1.28, r * .15), (r * 1.28, r * 1.05), (r * 1.12, r * 1.2), (0, r * 1.2)], 18, col)
    m.add(rev([(0, r * 1.15), (r * 1.55, r * 1.15), (r * 1.62, r * 1.28), (r * 1.62, r * 1.85), (r * 1.5, r * 2.0), (0, r * 2.0)], 6, col), rev([(0, r * 1.95), (r * .95, r * 1.95), (r * .95, r * 2.6), (0, r * 2.6)], 14, "metal"))
    return put(m, p, d)


def hose(ctrl, r=.006, n=28, mat="braid", col="anoblue", ends=True, sides=12):
    P = crspline(ctrl, n) if len(ctrl) > 3 else bez(ctrl, n)
    m = tube(P, r, sides, mat)
    if ends:
        m.add(fitting(P[0], P[0] - P[1], r, col), fitting(P[-1], P[-1] - P[-2], r, col))
    return m


def wire(ctrl, r=.0014, n=18, mat="black", sides=6):
    return tube(crspline(ctrl, n) if len(ctrl) > 3 else bez(ctrl, n), r, sides, mat)


def bundle(ctrl, r=.0014, k=5, spread=.0032, n=24, mats=("black", "black", "cable", "black", "blue", "yellow"), ties=0, seed=0):
    """A loom: k wires wandering round one path, with optional ties."""
    P = crspline(ctrl, n) if len(ctrl) > 3 else bez(ctrl, n)
    _, U, W = frames(P)
    rng = np.random.default_rng(seed)
    s = np.linspace(0, 1, n)
    m = Mesh()
    for i in range(k):
        a = 2 * np.pi * i / k + 1.6 * np.sin(2 * np.pi * (s * rng.uniform(.6, 1.6) + rng.random()))
        q = spread * (0 if k == 1 else 1) * (.75 + .35 * np.sin(2 * np.pi * (s * 1.7 + rng.random())))
        m.add(tube(P + (np.cos(a) * q)[:, None] * U + (np.sin(a) * q)[:, None] * W, r, 6, mats[i % len(mats)]))
    for j in range(ties):
        i = int((j + 1) * n / (ties + 1))
        m.add(ziptie(P[i], P[min(i + 1, n - 1)] - P[i - 1], spread + r * 1.1, j))
    return m


def connector(p, d, r=.007, boot="black", col="anoblue", L=.026):
    """Circular bayonet connector with a coloured ring and a shrink boot."""
    m = rev([(0, 0), (r * 1.25, 0), (r * 1.25, L * .10), (r, L * .12), (r, L * .34), (r * 1.2, L * .36), (r * 1.2, L * .58), (r * .95, L * .60), (r * .95, L * .68), (0, L * .68)], 18, "titanium")
    m.add(rev([(r * 1.22, L * .40), (r * 1.24, L * .42), (r * 1.24, L * .52), (r * 1.22, L * .54)], 18, col), rev([(0, L * .66), (r * .98, L * .66), (r * .86, L * .80), (r * .45, L * 1.15), (r * .36, L * 1.35), (0, L * 1.35)], 14, boot))
    return put(m, p, d)


def bellows(path, r, n=16, amp=.12, mat="rubber", sides=22):
    """Convoluted hose or boot. path is a control polygon."""
    P = crspline(path, n * 4 + 1) if len(path) > 3 else bez(path, n * 4 + 1)
    k = np.arange(len(P))
    rr = np.broadcast_to(np.interp(np.linspace(0, 1, len(P)), np.linspace(0, 1, np.size(r)), np.atleast_1d(r)), (len(P),)) * (1 + amp * np.array([0, 1, 1, 0])[k % 4])
    return tube(P, rr, sides, mat)


def spring(p0, p1, R, r, turns=7, mat="steel", n=16):
    p0, p1 = A(p0, float), A(p1, float)
    u, v, w = basis(p1 - p0)
    t = np.linspace(0, 1, int(turns * n) + 1)
    a = t * turns * 2 * np.pi
    return tube(p0 + (p1 - p0) * t[:, None] + R * (np.cos(a)[:, None] * u + np.sin(a)[:, None] * v), r, 7, mat)


# ------------------------------------------------------------------ joints
def rodend(p, pin, shank, r=.011, L=.03, mat="titanium"):
    """Spherical bearing in an eye with a threaded shank and jam nut."""
    m = Mesh()
    w = r * .82
    u = U_(pin)
    m.add(put(rev([(r * .74, -w / 2), (r * 1.30, -w / 2), (r * 1.42, -w * .34), (r * 1.42, w * .34), (r * 1.30, w / 2), (r * .74, w / 2), (r * .74, -w / 2)], 26, mat), p, u))
    th = np.linspace(-1.05, 1.05, 9)
    m.add(put(rev(np.vstack([[0, -r * .72], np.column_stack([np.cos(th) * r * .82, np.sin(th) * r * .82]), [0, r * .72]]), 18, "steel"), p, u))
    d = U_(shank)
    m.add(tube([p + d * r * 1.3, p + d * (r * 1.3 + L)], [r * .60, r * .56], 14, mat), put(rev([(0, 0), (r * .98, 0), (r * .98, r * .55), (r * .9, r * .66), (0, r * .66)], 6, mat), p + d * (r * 1.3 + L * .55), d))
    return m


def clevis(p, pin, d, r=.012, w=.022, L=.036, t=.0055, mat="titanium", base=True):
    """Two lugs and a through bolt. d points from the pin back to the mounting face."""
    pin, d = U_(pin), U_(d)
    d = U_(d - pin * (d @ pin))
    v = np.cross(pin, d)
    m = Mesh()
    a = np.linspace(-np.pi / 2, np.pi / 2, 9)
    o = np.vstack([np.column_stack([-np.cos(a) * r, np.sin(a) * r]), [[L, r * 1.35], [L, -r * 1.35]]])
    for s in (1, -1):
        m.add(plate(o, t, lambda ab, tt, s=s: A(p) + ab[:, :1] * d + ab[:, 1:] * v + (s * w / 2 + tt)[:, None] * pin, mat, .2, .0008))
        m.add(screw(A(p) + pin * s * (w / 2 + t / 2), pin * s, r * .42, "hex" if s > 0 else "cap", "metal"))
    if base:
        b = [A(p) + d * L + v * (sv * r * 1.55) + pin * (sp * (w / 2 + t * 2.0)) for sv, sp in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        q = A([[x, x + d * .006] for x in b])
        g = grid(np.concatenate([q, q[:1]]), mat)
        g.add(cap(q[:, 0], mat), cap(q[:, 1], mat))
        m.add(outward(g))
        for sv in (-1, 1):
            for sp in (-1, 1):
                m.add(screw(A(p) + d * L + v * sv * r * 1.05 + pin * sp * (w / 2 + t * 1.45), -d, .0024, "cap", "metal"))
    return m


def label(p, n, w, h, mat="label", up=None, spin=0.0):
    m = box([0, .00025, 0], [w, .0005, h], mat)
    return put(m, p, n, spin, up)


# ------------------------------------------------------------------ surfaces, seams
class Surf:
    """Ray and nearest-point queries on a finished skin so hardware sits on it exactly."""

    def __init__(self, m):
        self.tree = BVHTree.FromPolygons(m.v.tolist(), [[int(i) for i in f if i >= 0] for f in m.f])

    def ray(self, o, d):
        d = U_(d)
        h = self.tree.ray_cast(Vector(o), Vector(d))
        if h[0] is None:
            h = self.tree.find_nearest(Vector(o))
        p, n = A(h[0]), A(h[1])
        return p, (n if n @ d < 0 else -n)

    def side(self, x, z, s=1):
        return self.ray((x, s * 1.3, z), (0, -s, 0))

    def top(self, x, y):
        return self.ray((x, y, 1.6), (0, 0, -1))

    def under(self, x, y):
        return self.ray((x, y, -.4), (0, 0, 1))

    def path(self, pts, kind="side", s=1, step=.008, n=None):
        """Project a 2D design line on the skin. Returns points and smoothed normals."""
        q = A(pts, float)
        L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
        n = n or max(3, int(np.ceil(L[-1] / step)) + 1)
        t = np.linspace(0, L[-1], n)
        a, b = np.interp(t, L, q[:, 0]), np.interp(t, L, q[:, 1])
        f = {"side": lambda i, j: self.side(i, j, s), "top": self.top, "under": self.under}[kind]
        R = [f(i, j) for i, j in zip(a, b)]
        P, N = A([r[0] for r in R]), A([r[1] for r in R])
        if n > 4:
            N = gaussian_filter1d(N, .8, axis=0, mode="nearest")
        return P, N / np.linalg.norm(N, axis=1, keepdims=True)


def ribbon(P, N, w=.0016, lift=.00050, mat="gap"):
    """Dark panel gap lying on the skin."""
    t = np.gradient(P, axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    b = np.cross(N, t)
    b /= np.maximum(np.linalg.norm(b, axis=1, keepdims=True), 1e-9)
    g = grid(np.stack([P - b * w / 2 + N * lift, P + b * w / 2 + N * lift], 1), mat)
    return g.flip()  # always this way round: b x t points into the skin


def panel(m, S, pts, kind="side", s=1, count=0, r=.0052, inset=.012, fk="dzus", w=.0016, ends=True, mat="metal", close=False, n=None):
    """One shut line with evenly spaced fasteners to its left. Give n when the line belongs to a part that morphs: the count must not depend on its length."""
    if close:
        pts = list(pts) + [pts[0]]
    P, N = S.path(pts, kind, s, n=n)
    m.add(ribbon(P, N, w))
    if count:
        L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
        u = np.linspace(.06 if ends else 0, .94 if ends else 1, count) * L[-1]
        t = np.gradient(P, axis=0)
        for k in u:
            q = A([np.interp(k, L, P[:, i]) for i in range(3)])
            nn = U_([np.interp(k, L, N[:, i]) for i in range(3)])
            tt = U_([np.interp(k, L, t[:, i]) for i in range(3)])
            b = np.cross(nn, tt)
            e = S.tree.find_nearest(Vector(q + b * inset))
            if e[0] is None:
                continue
            n2 = A(e[1])
            m.add(screw(A(e[0]), n2 if n2 @ nn > 0 else -n2, r, fk, mat, k * 9))
    return m
