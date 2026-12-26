"""AERO geometry kernel: small numpy toolkit for class-A style bodywork, wings, plates, tubes and revolved parts.

Units are metres. Axes follow the FIA car system: X rearward (0 at the front axle), Y to the driver's right, Z up
(0 at the floor reference plane). Every generator returns a Mesh whose topology depends only on resolution
arguments, never on shape parameters, so the same generator evaluated twice gives valid morph targets.
"""
from __future__ import annotations
import bpy  # noqa: F401  (must load first: it provides mathutils)
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d

A = np.asarray


# ---------------------------------------------------------------- design curves
def curve(pts, fair=0.0):
    """Design curve through (x, value) points: monotone interpolation, then optional gaussian fairing (metres)."""
    p = A(pts, float)
    f = PchipInterpolator(p[:, 0], p[:, 1])
    x0, x1 = p[0, 0], p[-1, 0]
    if fair <= 0:
        return lambda x: f(np.clip(x, x0, x1))
    n = 900
    xs = np.linspace(x0, x1, n)
    ys = f(xs)
    s = fair / (x1 - x0) * (n - 1)
    k = min(n - 1, int(4 * s) + 2)
    ext = np.concatenate([2 * ys[0] - ys[k:0:-1], ys, 2 * ys[-1] - ys[-2:-k - 2:-1]])
    ys = gaussian_filter1d(ext, s)[k:k + n]
    return lambda x: np.interp(np.clip(x, x0, x1), xs, ys)


def smoothstep(a, b, x):
    t = np.clip((A(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cosspace(a, b, n):
    return a + (b - a) * 0.5 * (1 - np.cos(np.linspace(0, np.pi, n)))


# ---------------------------------------------------------------- mesh container
class Mesh:
    def __init__(self, v=None, f=None, uv=None, mat="carbon", m=None, t=None):
        self.v = np.zeros((0, 3)) if v is None else A(v, float)
        self.f = np.zeros((0, 4), int) if f is None else A(f, int)  # quads; triangles repeat -1 in the last slot
        self.uv = np.zeros((len(self.v), 2)) if uv is None else A(uv, float)
        self.m = np.full(len(self.f), mat, dtype=object) if m is None else m
        self.t = np.zeros(len(self.v)) if t is None else A(t, float)  # heat and wear, 0..1, read by the metal shaders

    def copy(self):
        return Mesh(self.v.copy(), self.f.copy(), self.uv.copy(), m=self.m.copy(), t=self.t.copy())

    def heat(self, a):
        """Set the heat channel: a constant, an array, or a function of the vertices."""
        self.t = np.clip(np.broadcast_to(A(a(self.v) if callable(a) else a, float), (len(self.v),)), 0, 1).copy()
        return self

    def add(self, *others):
        for o in others:
            if o is None or len(o.v) == 0:
                continue
            n = len(self.v)
            g = o.f + n
            g[o.f < 0] = -1
            self.v = np.vstack([self.v, o.v])
            self.f = np.vstack([self.f, g])
            self.uv = np.vstack([self.uv, o.uv])
            self.m = np.concatenate([self.m, o.m])
            self.t = np.concatenate([self.t, o.t])
        return self

    def flip(self):
        f = self.f.copy()
        q = f[:, 3] >= 0
        f[q] = f[q][:, ::-1]
        t = ~q
        f[t] = np.column_stack([f[t][:, 2], f[t][:, 1], f[t][:, 0], f[t][:, 3]])
        self.f = f
        return self

    def mirror(self):
        """Mirrored copy across Y=0."""
        o = self.copy()
        o.v[:, 1] *= -1
        return o.flip()

    def both(self):
        return self.copy().add(self.mirror())

    def move(self, d):
        self.v = self.v + A(d, float)
        return self

    def rot(self, axis, ang, origin=(0, 0, 0)):
        R = rotation(axis, ang)
        o = A(origin, float)
        self.v = (self.v - o) @ R.T + o
        return self

    def scale(self, s, origin=(0, 0, 0)):
        o = A(origin, float)
        self.v = (self.v - o) * A(s, float) + o
        return self

    def map(self, fn):
        self.v = fn(self.v)
        return self

    def mat(self, name):
        self.m = np.full(len(self.f), name, dtype=object)
        return self


def rotation(axis, ang):
    if isinstance(axis, str):
        axis = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis]
    a = A(axis, float) / np.linalg.norm(axis)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(ang) * K + (1 - np.cos(ang)) * K @ K


# ---------------------------------------------------------------- surfaces
def grid(P, mat="carbon", closed=False, flip=False, uvscale=1.0):
    """Quad grid from P[nu, nv, 3]. closed joins the last v column to the first (u stays open)."""
    P = A(P, float)
    nu, nv = P.shape[:2]
    if closed:
        P = np.concatenate([P, P[:, :1]], 1)
        nv += 1
    du = np.concatenate([np.zeros((1, nv)), np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=2), 0)])
    dv = np.concatenate([np.zeros((nu, 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), 1)], 1)
    uv = np.stack([du.mean(1, keepdims=True).repeat(nv, 1), dv], -1).reshape(-1, 2) * uvscale
    i = np.arange(nu * nv).reshape(nu, nv)
    f = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    m = Mesh(P.reshape(-1, 3), f, uv, mat)
    return m.flip() if flip else m


def offset_grid(P, d, closed=False):
    """Offset a grid along its normals by distance d (scalar or array nu x nv)."""
    P = A(P, float)
    gu = np.gradient(P, axis=0)
    if closed:
        gv = (np.roll(P, -1, 1) - np.roll(P, 1, 1)) / 2
    else:
        gv = np.gradient(P, axis=1)
    n = np.cross(gu, gv)
    l = np.linalg.norm(n, axis=2, keepdims=True)
    n = n / np.maximum(l, 1e-12)
    d = A(d, float)
    if d.ndim == 2:
        d = d[..., None]
    return P + n * d


def rpoly(P, R, na=7, ne=5, k=0.62):
    """Open polyline with soft (curvature-friendly) corner blends. Returns a fixed number of points."""
    P = A(P, float)
    n = len(P)
    seg = np.diff(P, axis=0)
    L = np.maximum(np.linalg.norm(seg, axis=1), 1e-9)
    D = seg / L[:, None]
    T = np.zeros(n)
    for i in range(1, n - 1):
        c = np.clip(D[i - 1] @ D[i], -0.99999, 0.99999)
        T[i] = min(R[i - 1] * np.tan(np.arccos(c) / 2), 0.49 * L[i - 1], 0.49 * L[i])
    out = []
    t = np.linspace(0, 1, na)[:, None]
    for i in range(n - 1):
        a = P[i] + D[i] * T[i]
        b = P[i + 1] - D[i] * T[i + 1]
        s = np.linspace(0, 1, ne + 1, endpoint=False)[:, None]
        out.append(a + (b - a) * s)
        if i + 1 < n - 1:
            q0, q3 = b, P[i + 1] + D[i + 1] * T[i + 1]
            V = P[i + 1]
            q1, q2 = q0 + (V - q0) * k * 1.0, q3 + (V - q3) * k * 1.0
            B = (1 - t) ** 3 * q0 + 3 * (1 - t) ** 2 * t * q1 + 3 * (1 - t) * t ** 2 * q2 + t ** 3 * q3
            out.append(B[:-1])
    out.append(P[-1:])
    return np.vstack(out)


def cap(loop, mat="carbon", flip=False, dome=0.0):
    """Close a planar-ish loop with a fan (optionally domed along its normal)."""
    loop = A(loop, float)
    c = loop.mean(0)
    n = np.zeros(3)
    for a, b in zip(loop, np.roll(loop, -1, 0)):
        n += np.cross(a - c, b - c)
    n /= max(np.linalg.norm(n), 1e-12)
    v = np.vstack([loop, (loop + c) / 2 + n * dome * 0.75, c + n * dome])
    k = len(loop)
    i = np.arange(k)
    j = (i + 1) % k
    q = np.stack([i, j, j + k, i + k], -1)
    t = np.stack([i + k, j + k, np.full(k, 2 * k), np.full(k, -1)], -1)
    m = Mesh(v, np.vstack([q, t]), None, mat)
    return m.flip() if flip else m


def revolve(profile, n=72, mat="rubber", axis="y", flip=False, arc=2 * np.pi, start=0.0):
    """Revolve (radius, axial) points about the Y axis (or X)."""
    p = A(profile, float)
    full = abs(arc - 2 * np.pi) < 1e-9
    th = np.linspace(start, start + arc, n + 1)
    c, s = np.cos(th), np.sin(th)
    r, a = p[:, 0], p[:, 1]
    P = np.stack([np.outer(c, r), np.outer(np.ones_like(c), a), np.outer(s, r)], -1)
    if axis == "x":
        P = P[..., [1, 0, 2]]
    g = grid(P, mat)
    al = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    g.uv = np.stack([np.repeat(np.linspace(0, 1, n + 1), len(p)), np.tile(al / max(al[-1], 1e-9), n + 1)], -1)
    if axis == "x":
        g.flip()
    return g.flip() if flip else g


def frames(path):
    """Parallel-transport frames along a 3D path."""
    p = A(path, float)
    t = np.gradient(p, axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-12)
    ref = np.array([0, 0, 1.0]) if abs(t[0][2]) < 0.9 else np.array([0, 1.0, 0])
    u = np.cross(ref, t[0])
    u /= np.linalg.norm(u)
    U = [u]
    for i in range(1, len(p)):
        u = U[-1] - t[i] * (U[-1] @ t[i])
        U.append(u / max(np.linalg.norm(u), 1e-12))
    U = A(U)
    return t, U, np.cross(t, U)


def tube(path, r, n=14, mat="metal", caps=True, ell=1.0, twist=0.0):
    p = A(path, float)
    r = np.broadcast_to(A(r, float), (len(p),))
    _, U, W = frames(p)
    th = np.linspace(0, 2 * np.pi, n, endpoint=False) + twist
    P = p[:, None] + r[:, None, None] * (np.cos(th)[None, :, None] * U[:, None] + ell * np.sin(th)[None, :, None] * W[:, None])
    m = grid(P, mat, closed=True)
    if caps:
        m.add(cap(P[0], mat, flip=True), cap(P[-1], mat, flip=False))
    return m


def bez(p, n=24):
    """Bezier curve of any degree through control points p."""
    p = A(p, float)
    t = np.linspace(0, 1, n)[:, None]
    q = [np.broadcast_to(a, (n, p.shape[1])) for a in p]
    while len(q) > 1:
        q = [(1 - t) * a + t * b for a, b in zip(q, q[1:])]
    return q[0]


def crspline(p, n=40):
    """Centripetal-ish smooth spline through points."""
    p = A(p, float)
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1) ** 0.5)])
    from scipy.interpolate import CubicSpline
    return CubicSpline(d, p, bc_type="natural")(np.linspace(0, d[-1], n))


# ---------------------------------------------------------------- wings
def foil(nc, camber, thick, te=0.004, pos=0.42):
    """Closed airfoil loop, unit chord. Upper surface first (LE to TE), then lower back to LE. 2*nc-2 points.
    'camber' bends the mean line downwards (z negative at mid chord): the race-car, inverted sense."""
    x = cosspace(0, 1, nc)
    yt = 5 * thick * (0.2969 * np.sqrt(x) - 0.1260 * x - 0.3516 * x**2 + 0.2843 * x**3 - 0.1036 * x**4) + te / 2 * x
    p = pos
    yc = np.where(x < p, camber / p**2 * (2 * p * x - x**2), camber / (1 - p) ** 2 * ((1 - 2 * p) + 2 * p * x - x**2))
    dy = np.where(x < p, 2 * camber / p**2 * (p - x), 2 * camber / (1 - p) ** 2 * (p - x))
    th = np.arctan(dy)
    up = np.stack([x + yt * np.sin(th), -yc + yt * np.cos(th)], -1)
    lo = np.stack([x - yt * np.sin(th), -yc - yt * np.cos(th)], -1)
    return np.vstack([up, lo[-1:0:-1]])


def wing(y, le, chord, alpha, camber, thick, nc=18, mat="carbon", caps=True, te=0.004, pos=0.42, dihedral=None):
    """Loft an inverted aerofoil along span stations y. le is [n,2] of (x, z). alpha>0 lifts the trailing edge."""
    y = A(y, float)
    n = len(y)
    le = A(le, float)
    chord, alpha, camber, thick = (np.broadcast_to(A(q, float), (n,)) for q in (chord, alpha, camber, thick))
    secs = []
    for i in range(n):
        q = foil(nc, camber[i], thick[i], te, pos) * chord[i]
        c, s = np.cos(alpha[i]), np.sin(alpha[i])
        x = le[i, 0] + q[:, 0] * c - q[:, 1] * s
        z = le[i, 1] + q[:, 0] * s + q[:, 1] * c
        secs.append(np.stack([x, np.full_like(x, y[i]), z], -1))
    P = A(secs)
    if dihedral is not None:
        P = dihedral(P)
    m = grid(P, mat, closed=True)
    # chordwise u, spanwise v in metres for the weave
    if caps:
        m.add(_foilcap(P[0], nc, mat, False), _foilcap(P[-1], nc, mat, True))
    return m


def _foilcap(loop, nc, mat, flip):
    up = loop[:nc]
    lo = np.vstack([loop[:1], loop[:nc - 2:-1]])
    lo = lo[:nc]
    n = len(lo)
    P = np.stack([up[:n], lo], 1)
    return grid(P, mat, flip=flip)


def te_point(le, chord, alpha):
    le = A(le, float)
    return le + np.stack([chord * np.cos(alpha), chord * np.sin(alpha)], -1)


def next_le(le, chord, alpha, gap, overlap):
    """Leading edge of the following element: sits above and slightly ahead of the previous trailing edge."""
    d = np.stack([np.cos(alpha), np.sin(alpha)], -1)
    nrm = np.stack([-np.sin(alpha), np.cos(alpha)], -1)
    return A(le) + d * (A(chord) - overlap)[..., None] + nrm * A(gap)[..., None] if np.ndim(gap) else A(le) + d * (A(chord) - overlap)[..., None] + nrm * gap


def strut(p0, p1, c0, c1=None, t=0.22, mat="carbon", n=14, nc=12, flare=0.0, incidence=0.0):
    """Streamlined link between two points: symmetric aerofoil section with the chord along X."""
    p0, p1 = A(p0, float), A(p1, float)
    c1 = c0 if c1 is None else c1
    s = np.linspace(0, 1, n)
    ax = p1 - p0
    ax /= np.linalg.norm(ax)
    ch = np.array([1.0, 0, 0])
    ch = ch - ax * (ch @ ax)
    ch /= np.linalg.norm(ch)
    up = np.cross(ax, ch)
    if incidence:
        R = rotation(ax, incidence)
        ch, up = R @ ch, R @ up
    prof = foil(nc, 0.0, t, 0.02)
    prof = prof - [0.4, 0]
    P = []
    for a in s:
        c = c0 + (c1 - c0) * a
        if flare:
            c = c * (1 + flare * (np.exp(-a / 0.05) + np.exp(-(1 - a) / 0.05)))
        P.append(p0 + (p1 - p0) * a + c * (prof[:, :1] * ch + prof[:, 1:] * up))
    P = A(P)
    m = grid(P, mat, closed=True)
    want = np.cross(P[0, nc // 2] - P[0, 0], P[1, 0] - P[0, 0]) @ up
    m.add(_foilcap(P[0], nc, mat, False), _foilcap(P[-1], nc, mat, True))
    return m if want > 0 else m.flip()


# ---------------------------------------------------------------- plates (endplates, fences, vanes)
def roundoutline(pts, r, na=6, spacing=0.03):
    """Closed polygon with rounded corners, resampled roughly evenly."""
    P = A(pts, float)
    n = len(P)
    r = np.broadcast_to(A(r, float), (n,))
    out = []
    for i in range(n):
        a, v, b = P[i - 1], P[i], P[(i + 1) % n]
        d0, d1 = v - a, b - v
        l0, l1 = np.linalg.norm(d0), np.linalg.norm(d1)
        d0, d1 = d0 / l0, d1 / l1
        c = np.clip(d0 @ d1, -0.9999, 0.9999)
        t = min(r[i] * np.tan(np.arccos(c) / 2), 0.48 * l0, 0.48 * l1)
        q0, q3 = v - d0 * t, v + d1 * t
        k = 0.6
        q1, q2 = q0 + (v - q0) * k, q3 + (v - q3) * k
        s = np.linspace(0, 1, na)[:, None]
        out.append((1 - s) ** 3 * q0 + 3 * (1 - s) ** 2 * s * q1 + 3 * (1 - s) * s**2 * q2 + s**3 * q3)
    ring = np.vstack(out)
    # fill long straight edges
    res = []
    for a, b in zip(ring, np.roll(ring, -1, 0)):
        L = np.linalg.norm(b - a)
        k = max(1, int(np.ceil(L / spacing)))
        if L < 1e-7:
            continue
        res += [a + (b - a) * j / k for j in range(k)]
    return A(res)


def plate(outline, thick, place, mat="carbon", res=0.045, bevel=None):
    """Thin plate. outline: closed 2D loop (a, b). place(ab, t) maps plane coordinates plus signed thickness to 3D."""
    from mathutils.geometry import delaunay_2d_cdt
    from mathutils import Vector
    o = A(outline, float)
    area = 0.5 * np.sum(o[:, 0] * np.roll(o[:, 1], -1) - np.roll(o[:, 0], -1) * o[:, 1])
    if area < 0:
        o = o[::-1]
    n = len(o)
    bev = min(thick * 0.5, 0.004) if bevel is None else bevel
    e0 = o - np.roll(o, 1, 0)
    e1 = np.roll(o, -1, 0) - o
    e0 /= np.maximum(np.linalg.norm(e0, axis=1, keepdims=True), 1e-9)
    e1 /= np.maximum(np.linalg.norm(e1, axis=1, keepdims=True), 1e-9)
    nn = np.stack([-(e0 + e1)[:, 1], (e0 + e1)[:, 0]], -1)
    nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
    inset = o + nn * bev
    # interior lattice for bending
    lo, hi = inset.min(0), inset.max(0)
    gx, gy = np.meshgrid(np.arange(lo[0] + res / 2, hi[0], res), np.arange(lo[1] + res / 2, hi[1], res))
    pts = np.stack([gx.ravel(), gy.ravel()], -1)
    pts = pts[_inside(pts, inset, res * 0.35)]
    allp = np.vstack([inset, pts])
    vc, _, fc, _, _, _ = delaunay_2d_cdt([Vector(p) for p in allp], [(i, (i + 1) % n) for i in range(n)], [], 1, 1e-7)
    V = A([[p.x, p.y] for p in vc])
    F = A([f for f in fc if len(f) == 3], int)
    # inset ring keeps its order as the first n vertices
    k = len(V)
    h = thick / 2
    top, bot, mid = place(V, np.full(k, h)), place(V, np.full(k, -h)), place(o, np.zeros(n))
    v = np.vstack([top, bot, mid])
    tri = lambda f: np.column_stack([f, np.full(len(f), -1)])
    i = np.arange(n)
    j = (i + 1) % n
    f = np.vstack([tri(F), tri(F[:, ::-1] + k),
                   np.stack([j, i, 2 * k + i, 2 * k + j], -1),
                   np.stack([k + i, k + j, 2 * k + j, 2 * k + i], -1)])
    return outward(Mesh(v, f, np.vstack([V, V, o]), mat))


def _inside(p, poly, margin):
    from shapely.geometry import Polygon
    from shapely import contains_xy
    g = Polygon(poly).buffer(-margin)
    return contains_xy(g, p[:, 0], p[:, 1]) if not g.is_empty else np.zeros(len(p), bool)


def box(c, s, mat="metal", r=0.0):
    """Axis-aligned block with chamfered edges, centred at c with full size s."""
    c, s = A(c, float), A(s, float) / 2
    r = min(r, *(s * 0.9))
    m = Mesh()
    v = []
    # 24-vertex chamfer box: three offset copies per corner
    idx = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                for a in range(3):
                    p = np.array([sx * s[0], sy * s[1], sz * s[2]])
                    for b in range(3):
                        if b != a:
                            p[b] -= np.sign(p[b]) * r
                    idx[(sx, sy, sz, a)] = len(v)
                    v.append(c + p)
    f = []
    q = lambda *k: f.append([idx[a] for a in k])
    for a in range(3):
        b, d = (a + 1) % 3, (a + 2) % 3
        for sg in (-1, 1):
            cs = []
            for (i, j) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                k = [0, 0, 0]
                k[a], k[b], k[d] = sg, i, j
                cs.append((*k, a))
            q(*(cs if sg > 0 else cs[::-1]))
    if r > 0:
        for a in range(3):
            b, d = (a + 1) % 3, (a + 2) % 3
            for i in (-1, 1):
                for j in (-1, 1):
                    k0, k1 = [0, 0, 0], [0, 0, 0]
                    k0[a], k0[b], k0[d] = -1, i, j
                    k1[a], k1[b], k1[d] = 1, i, j
                    r4 = [(*k0, b), (*k1, b), (*k1, d), (*k0, d)]
                    q(*(r4 if i * j > 0 else r4[::-1])) if False else q(*(r4[::-1] if i * j > 0 else r4))
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    t = [idx[(sx, sy, sz, a)] for a in range(3)]
                    f.append((t if sx * sy * sz > 0 else t[::-1]) + [-1])
    m = Mesh(A(v), A(f), None, mat)
    return m


def normals_check(m):
    """Signed volume; negative means the shell is inside out."""
    q = m.f
    t = [q[:, [0, 1, 2]], q[q[:, 3] >= 0][:, [0, 2, 3]]]
    t = np.vstack(t)
    a, b, c = m.v[t[:, 0]], m.v[t[:, 1]], m.v[t[:, 2]]
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum() / 6)


def outward(m):
    """Flip a closed shell whose faces point inwards."""
    return m.flip() if signed(m) < 0 else m


def signed(m, sel=None):
    """Signed volume about the centroid of the chosen faces; works for shells that are not quite closed."""
    f = m.f if sel is None else m.f[sel]
    t = np.vstack([f[:, [0, 1, 2]], f[f[:, 3] >= 0][:, [0, 2, 3]]])
    v = m.v - m.v[t.ravel()].mean(0)
    a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum() / 6)


def face_out(m, sel=None):
    return m.flip() if signed(m, sel) < 0 else m
