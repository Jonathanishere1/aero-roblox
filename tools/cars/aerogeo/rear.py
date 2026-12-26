"""Rear end: tailpipe, gearbox case, crash structure with rain light, rear suspension and rear wing.

Proportions come from the FIA reference volumes and from looking at published photographs of 2026 cars. Drawn from scratch."""
from .parts import *

# exhaust centre line, side view (x, z)
EXH = [(3.015, .405), (3.075, .413), (3.145, .438), (3.225, .470), (3.32, .490), (3.44, .499), (3.56, .505), (3.655, .510)]
RPIPE = .0535
CASE = A([(2.86, .125, .110, .345), (2.98, .120, .110, .385), (3.10, .112, .120, .404), (3.25, .106, .135, .408), (3.42, .098, .160, .402), (3.56, .084, .195, .392)])
CRASH = A([(3.56, .083, .222, .392), (3.66, .079, .238, .388), (3.80, .070, .250, .384), (3.98, .058, .256, .381), (4.12, .049, .258, .380)])


def _loft(tab, xs, mat, ch=.016, crown=.004, n=6, r=.6):
    """Box-like casting with broad chamfers: tab rows are (x, half width, z bottom, z top)."""
    f = [curve(tab[:, [0, k]], .035) for k in (1, 2, 3)]
    rows = []
    for x in xs:
        w, a, b = f[0](x), f[1](x), f[2](x)
        q = [(-w, a + ch * 1.3), (-w + ch, a), (w - ch, a), (w, a + ch * 1.3), (w * .985, b - ch * 1.5), (w - ch * 1.35, b), (0, b + crown), (-w + ch * 1.35, b), (-w * .985, b - ch * 1.5)]
        o = roundoutline(q, [ch * r] * 6 + [.05] + [ch * r] * 2, n, 1.0)
        rows.append(np.column_stack([np.full(len(o), x), o]))
    return A(rows), f


def _side(f, x, z, s):
    """Point on the flank of a casting, biased for its slight tumblehome."""
    w, a, b = f[0](x), f[1](x), f[2](x)
    return A([x, s * float(w * (1 - .015 * np.clip((z - a) / (b - a), 0, 1))), z])


def exhaust_pipe():
    """Main tailpipe: rolled and welded sheet with a slip joint, V-band, lip and heat colours."""
    m, hd = Mesh(), Mesh()
    P = crspline([[a, 0, b] for a, b in EXH], 90)[:]
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    L = s[-1]
    u = s / L
    r = RPIPE * (1 + .035 * smoothstep(.80, 1.0, u) - .10 * (1 - smoothstep(0, .16, u)))
    J = [.105, .30, .50, .735]  # welded joints along the pipe
    heat = .50 * np.exp(-((u - .02) / .16) ** 2) + .055 * u ** 2
    for j in J:
        heat = heat + .52 * np.exp(-((u - j) / .020) ** 2) + .22 * np.exp(-((u - j) / .055) ** 2)
    N = 48
    a = tube(P, r, N, "steel", caps=False)
    a.t = np.clip(np.repeat(heat, N + 1)[:len(a.v)] if len(a.v) == len(P) * (N + 1) else np.repeat(heat, len(a.v) // len(P)), 0, 1)
    b = tube(P[8:], r[8:] - .0012, N, "soot", caps=False).flip()
    m.add(a, b)
    t, U, W = frames(P)
    # rolled lip at the exit and the wall between the two skins
    e, d = P[-1], t[-1]
    m.add(loop_tube(ringat(e, d, r[-1] - .0004, 72), .0017, 8, "steel", 1.0, d).heat(.30))
    for i, j in enumerate(J):
        k = int(np.searchsorted(u, j))
        hd.add(weld_ring(P[k], t[k], r[k] + .0002, "steel", .0017, 96, i))
    # longitudinal weld of the rolled sections, off centre on the lower right
    for k0, k1, an in ((14, 26, -.9), (29, 44, -1.25), (47, 65, -.8), (68, 88, -1.15)):
        q = A([P[k] + (r[k] + .0002) * (np.cos(an) * U[k] + np.sin(an) * W[k]) for k in range(k0, k1)])
        q = A([[np.interp(v, np.arange(len(q)), q[:, c]) for c in range(3)] for v in np.linspace(0, len(q) - 1, (k1 - k0) * 4)])
        hd.add(seam_bead(q, .0010, "steel", k0))
    k = 6
    hd.add(vband(P[k], t[k], r[k] + .0004, "steel", .013, 1.1))
    # slip joint springs either side of the third weld
    k = int(np.searchsorted(u, .335))
    for an in (.15, np.pi - .15):
        rad = np.cos(an) * U[k] + np.sin(an) * W[k]
        p0, p1 = P[k - 5] + rad * (r[k] + .008), P[k + 5] + rad * (r[k] + .008)
        hd.add(spring(p0, p1, .0042, .0009, 8, "steel", 10))
        for q, kk in ((p0, k - 5), (p1, k + 5)):
            hd.add(tube([P[kk] + rad * r[kk], P[kk] + rad * (r[kk] + .011)], .0016, 8, "steel"))
    # lambda sensor on its boss
    k = int(np.searchsorted(u, .22))
    rad = U_(.75 * U[k] + .66 * W[k]) if (U[k] @ A([0, 1, 0])) > 0 else U_(-.75 * U[k] + .66 * W[k])
    b0 = P[k] + rad * r[k]
    hd.add(put(rev([(0, -.002), (.0098, -.002), (.0094, .006), (0, .006)], 18, "steel"), b0, rad).heat(.5), put(rev([(0, .005), (.0088, .005), (.0088, .013), (.0070, .015), (0, .015)], 6, "metal"), b0, rad), put(rev([(0, .014), (.0062, .014), (.0062, .034), (.0040, .038), (0, .038)], 14, "steel"), b0, rad))
    hd.add(wire([b0 + rad * .038, b0 + rad * .055 + [-.01, .004, .008], b0 + [-.06, .055, .055], b0 + [-.12, .045, -.01]], .0021))
    # hanger from the gearbox: pressed bracket, rubber-free pivot, strap
    k = int(np.searchsorted(u, .62))
    q = P[k]
    hd.add(rev([(r[k] + .0004, -.009), (r[k] + .0014, -.009), (r[k] + .0014, .009), (r[k] + .0004, .009), (r[k] + .0004, -.009)], 60, "titanium", "x").move(q).heat(.2))
    for sd in (1, -1):
        hd.add(plate(roundoutline([(q[0] - .010, .398), (q[0] + .010, .398), (q[0] + .007, q[2] - .022), (q[0] - .007, q[2] - .022)], .003, 3), .0022, lambda ab, tt, sd=sd: np.column_stack([ab[:, 0], sd * (.0545 - .10 * (ab[:, 1] - .40)) + tt, ab[:, 1]]), "titanium", .1, .0004))
        hd.add(screw([q[0], sd * .0525, q[2] - .032], [0, sd, .12], .0028, "hex", "metal"), box([q[0], sd * .062, .4005], [.024, .020, .003], "titanium", .0008), screw([q[0], sd * .067, .402], [0, 0, 1], .0026, "cap", "metal"))
    # two wastegate pipes that lie against the main pipe and vent beside it
    for sd in (1, -1):
        W_ = crspline([[2.955, sd * .062, .395], [3.03, sd * .088, .428], [3.13, sd * .090, .468], [3.24, sd * .0835, .500], [3.36, sd * .0775, .5180], [3.47, sd * .0745, .5240]], 46)
        uu = np.linspace(0, 1, len(W_))
        w = tube(W_, .0165, 26, "steel", caps=False)
        w.t = np.repeat(np.clip(.32 * np.exp(-(uu / .2) ** 2) + .5 * np.exp(-((uu - .42) / .03) ** 2) + .08 * uu ** 3, 0, 1), len(w.v) // len(W_))
        w.add(tube(W_[4:], .0154, 26, "soot", caps=False).flip())
        tt, _, _ = frames(W_)
        m.add(w, loop_tube(ringat(W_[-1], tt[-1], .0160, 32), .0011, 6, "steel", 1.0, tt[-1]).heat(.34))
        hd.add(weld_ring(W_[19], tt[19], .0167, "steel", .0012, 48, 3), vband(W_[5], tt[5], .0167, "steel", .010, 2.0 * sd))
        # strap that ties the small pipe to the main one
        hd.add(put(rev([(.0168, -.004), (.0178, -.004), (.0178, .004), (.0168, .004), (.0168, -.004)], 26, "titanium"), W_[36], tt[36]))
    return m, hd


def rain_light(m, hd, x, zc, hw, hh, asp=1.32, n=24):
    """Rear light: gloss housing, chrome cups and clear lenses round an oval plate."""
    o = lambda k, r: roundoutline([(-hw * k, zc - hh * k), (hw * k, zc - hh * k), (hw * k, zc + hh * k), (-hw * k, zc + hh * k)], r, 8, 1.0)
    L = lambda q, xx: np.column_stack([np.full(len(q), xx), q])
    # raised bezel, then a recess with a tinted window
    R = [L(o(1.0, .019), x - .004), L(o(1.0, .019), x + .0045), L(o(.965, .0180), x + .0062), L(o(.90, .0165), x + .0056), L(o(.885, .0160), x + .0006)]
    g = grid(A(R), "plastic", closed=True)
    m.add(outward(g), cap(R[-1], "visor"))
    a, b = hw * .70, hw * .70 * asp
    th = np.linspace(0, 2 * np.pi, 400, endpoint=False)
    E = np.column_stack([np.cos(th) * a, np.sin(th) * b])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([E, E[:1]]), axis=0), axis=1))])
    pc = A([[np.interp(k, s, np.append(E[:, i], E[0, i])) for i in (0, 1)] for k in np.arange(n) / n * s[-1]])
    rl = s[-1] / n * .47
    cup = rev([(rl * .98, .0002), (rl * 1.0, .0022), (rl * .90, .0026), (rl * .62, .0008), (0, .0006)], 12, "steel")
    th2 = np.linspace(0, np.pi / 2, 5)
    dome = rev(np.vstack([[0, .0006], [rl * .86, .0006], np.column_stack([np.cos(th2) * rl * .84, .0010 + np.sin(th2) * rl * .62])]), 12, "lens")
    core = rev([(0, .0006), (rl * .42, .0006), (rl * .36, rl * .69), (0, rl * .74)], 8, "led")
    for y, z in pc:
        for q in (cup, dome, core):
            hd.add(put(q, [x + .0008, y, zc + z], [1, 0, 0]))
        m.add(put(rev([(0, 0), (rl * .8, 0), (0, .0011)], 6, "led"), [x + .0007, y, zc + z], [1, 0, 0]))
    ip = np.column_stack([np.cos(np.linspace(0, 2 * np.pi, 40, endpoint=False)) * (a - rl * 1.35), np.sin(np.linspace(0, 2 * np.pi, 40, endpoint=False)) * (b - rl * 1.35)])
    hd.add(plate(ip, .0022, lambda ab, t: np.column_stack([x + .0020 + t, ab[:, 0], zc + ab[:, 1]]), "black", .2, .0004))
    for an in (.5 * np.pi, 1.25 * np.pi, 1.75 * np.pi):
        hd.add(screw([x + .0031, np.cos(an) * (a - rl * 2.6), zc + np.sin(an) * (b - rl * 2.6)], [1, 0, 0], .0021, "csk", "metal"))
    hd.add(put(rev([(.0016, 0), (.0030, 0), (.0030, .0008), (.0016, .0008), (.0016, 0)], 14, "label"), [x + .0008, -hw * .52, zc + hh * .80], [1, 0, 0]), label([x + .0008, hw * .10, zc + hh * .80], [1, 0, 0], .018, .0032, "black"))


def tail(p=None):
    """Crash structure behind the gearbox."""
    m, hd = Mesh(), Mesh()
    xs = np.unique(np.concatenate([np.linspace(3.562, 3.655, 8), np.linspace(3.655, 3.662, 4), np.linspace(3.662, 4.12, 26)]))
    P, f = _loft(CRASH, xs, "carbon", .015, .003)
    c = P.mean(1, keepdims=True)
    k = 1 + .030 * (1 - smoothstep(3.655, 3.660, xs)) * smoothstep(3.560, 3.566, xs)  # bolted sleeve at the joint
    P = np.concatenate([P[..., :1], c[..., 1:] + (P[..., 1:] - c[..., 1:]) * k[:, None, None]], -1)
    g = grid(P, "carbon", closed=True)
    g.add(cap(P[-1], "plastic"), cap(P[0], "carbon", flip=True))
    m.add(outward(g))
    x1, zc = 4.12, .319
    rain_light(m, hd, x1, zc, .0425, .0560)
    # bonded inserts and bolts along the flanks
    for s in (1, -1):
        for z in (.262, .300, .338, .368):
            q = _side(f, 3.612, z, s)
            hd.add(screw(q + [0, s * .0022, 0], [0, s, 0], .0040, "torx", "titanium"))
        for i, (x, z) in enumerate(((3.72, .366), (3.72, .270), (3.86, .366), (3.86, .270), (3.99, .366), (3.99, .272), (4.07, .366), (4.07, .272))):
            hd.add(screw(_side(f, x, z, s) + [0, s * .0004, 0], [0, s, .02], .0030, "csk", "metal"))
        # jack pick-up boss with a polished socket
        q = _side(f, 4.045, .290, s)
        hd.add(put(rev([(0, .0004), (.0115, .0004), (.0112, .0016), (.0082, .0018), (.0074, -.004), (0, -.004)], 26, "titanium"), q, [0, s, 0]))
        # stays down to the diffuser, with threaded ends
        a, b = _side(f, 3.75, .300, s) + [0, s * .006, 0], A([3.665, s * .300, .262])
        d = U_(b - a)
        hd.add(tube([a + d * .020, b - d * .020], .0022, 10, "steel"), rodend(a, [1, 0, .2], d, .0056, .014), rodend(b, [1, 0, 0], -d, .0056, .014), tube([a + d * .034, a + d * .060], .0036, 6, "titanium"), tube([b - d * .060, b - d * .034], .0036, 6, "titanium"))
        hd.add(box(a - [0, s * .005, 0], [.018, .006, .018], "titanium", .0014), box(b - [0, 0, .006], [.018, .010, .006], "titanium", .0014))
    # access plate, lifting point and sticker on the top face
    for x in (3.70, 3.79):
        for y in (-.034, .034):
            hd.add(screw([x, y, float(f[2](x)) + .0010], [.02, y * 1.5, 1], .0032, "csk", "metal"))
    P_ = [(3.69, -.043), (3.80, -.040), (3.80, .040), (3.69, .043)]
    S = Surf(m)
    hd.add(panel(Mesh(), S, P_, "top", close=True, w=.0012), label([4.02, .010, float(f[2](4.02)) + .0036], [0, 0, 1], .030, .013, "label"))
    # tow and jack hook under the tail
    hd.add(tube(bez([[4.040, 0, .262], [4.075, 0, .222], [4.150, 0, .222], [4.150, 0, .262]], 22), .0046, 12, "titanium"), box([4.036, 0, .258], [.030, .026, .008], "titanium", .002))
    for y in (-.009, .009):
        hd.add(screw([4.030, y, .2542], [0, 0, -1], .0026, "cap", "metal"))
    # loom to the light along the top right corner
    hd.add(bundle([[3.57, .060, .399], [3.70, .056, .396], [3.86, .050, .391], [4.02, .044, .387], [4.10, .038, .383]], .0011, 3, .0018, 26, ("black", "black", "cable"), 4, 2))
    return m, hd


def gearbox():
    """Carbon case with bonded titanium pick-ups, hydraulics on top and output flanges."""
    m, hd = Mesh(), Mesh()
    xs = np.linspace(2.862, 3.56, 34)
    P, f = _loft(CASE, xs, "carbon", .020, .004)
    g = grid(P, "carbon", closed=True)
    g.add(cap(P[0], "alloy", flip=True), cap(P[-1], "alloy"))
    m.add(outward(g))
    # machined bellhousing flange with studs, and the rear flange
    for x, w_, k, nb in ((2.872, .018, 1.075, 14), (3.548, .016, 1.075, 10)):
        i = int(np.argmin(np.abs(xs - x)))
        r0 = P[i][:, 1:]
        c = r0.mean(0)
        R = [np.column_stack([np.full(len(r0), x + a), c + (r0 - c) * b]) for a, b in ((-w_ / 2, .99), (-w_ / 2, k), (-w_ * .3, k + .012), (w_ * .3, k + .012), (w_ / 2, k), (w_ / 2, .99))]
        m.add(outward(grid(A(R), "alloy", closed=True)))
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([r0, r0[:1]]), axis=0), axis=1))])
        for q in (np.arange(nb) + .5) / nb * s[-1]:
            y, z = (np.interp(q, s, np.append(r0[:, i_], r0[0, i_])) for i_ in (0, 1))
            y, z = c + (A([y, z]) - c) * (k - .012)
            hd.add(screw([x + w_ / 2, y, z], [1, 0, 0], .0034, "hex", "titanium"))
    # stiffening ribs moulded into the flank
    for s in (1, -1):
        for x in (2.955, 3.055, 3.165, 3.285):
            zt, zb = float(f[2](x)) - .034, float(f[1](x)) + .034
            m.add(plate(roundoutline([(zb, -.007), (zt, -.007), (zt - .008, .007), (zb + .008, .007)], .003, 3), .007, lambda ab, t, x=x, s=s: np.column_stack([x + ab[:, 1] * 0 + t, s * (np.asarray(f[0](x)) + ab[:, 1] * .9 - .001), ab[:, 0]]), "carbon", .1, .0025))
        # suspension pick-ups: titanium pads bonded and bolted to the case
        for (x, z, w, h) in ((3.075, .372, .060, .038), (3.455, .366, .056, .036), (3.010, .205, .060, .040), (3.450, .212, .056, .036), (3.520, .315, .040, .034)):
            q = _side(f, x, z, s)
            hd.add(put(box([0, .0025, 0], [w, .006, h], "titanium", .0022), q, [0, s, 0]))
            for dx in (-1, 1):
                for dz in (-1, 1):
                    hd.add(screw(q + [dx * (w / 2 - .007), s * .0054, dz * (h / 2 - .007)], [0, s, 0], .0024, "cap", "metal"))
        # output flange and tripod housing
        c = A([3.40, 0, .315])
        w = float(f[0](3.40))
        fl = rev([(0, w - .006), (.060, w - .006), (.062, w + .004), (.056, w + .010), (.050, w + .012), (.046, w + .030), (.038, w + .036), (0, w + .036)], 40, "alloy")
        m.add((fl if s > 0 else fl.mirror()).move(c))
        for i in range(8):
            a = 2 * np.pi * i / 8
            hd.add(screw(c + [np.cos(a) * .0535, s * (w + .0095), np.sin(a) * .0535], [0, s, 0], .0030, "cap", "titanium"))
        # data tag and temperature strip
        hd.add(label(_side(f, 3.22, .245, s) + [0, s * .0006, 0], [0, s, 0], .034, .016, "label"))
        # oil line along the lower flank
        hd.add(hose([[2.90, s * .128, .175], [2.99, s * .131, .160], [3.12, s * .126, .170], [3.25, s * .116, .195], [3.33, s * .112, .240]], .0062, 34, "braid", "anoblue"))
    # hydraulic block with solenoid valves and hard lines
    B = A([2.985, -.052, .404])
    hd.add(box(B, [.095, .062, .030], "alloy", .003), box(B + [0, 0, .017], [.082, .050, .006], "alloy", .002))
    for i in range(4):
        q = B + [-.031 + .021 * i, -.014, .020]
        hd.add(rev([(0, 0), (.0078, 0), (.0078, .004), (.0066, .005), (.0066, .023), (.0050, .025), (0, .025)], 16, "black").rot("x", np.pi / 2).move(q), rev([(0, 0), (.0080, 0), (.0080, .0032), (0, .0032)], 6, "metal").rot("x", np.pi / 2).move(q))
        hd.add(wire([q + [0, 0, .025], q + [-.004, .012, .036], q + [-.02, .03, .030], [2.92, .015, .392]], .0011, 16, ("black", "blue", "yellow", "cable")[i]))
        hd.add(tube(bez([[q[0], q[1] + .046, .400], [q[0] + .012, .02 + .008 * i, .420 + .004 * i], [3.08 + .015 * i, .052 + .006 * i, .425], [3.20 + .02 * i, .070 + .004 * i, .413]], 26), .0021, 8, "steel"))
    hd.add(connector([3.03, -.060, .422], [.3, -.5, .8], .0062, "black", "anored"), connector([3.03, -.040, .424], [.4, -.1, .9], .0055, "black", "anoblue"))
    hd.add(bundle([[2.88, .075, .372], [2.96, .083, .398], [3.10, .096, .402], [3.26, .092, .407], [3.40, .083, .404], [3.545, .064, .398]], .0014, 6, .0036, 40, ties=5, seed=5))
    # gear actuator barrel and cooler hoses
    hd.add(tube([[3.10, -.082, .412], [3.23, -.078, .414]], .0125, 20, "alloy"), tube([[3.23, -.078, .414], [3.27, -.076, .4145]], .0050, 12, "steel"), put(rev([(.0126, 0), (.0142, 0), (.0142, .006), (.0126, .006)], 20, "anored"), [3.115, -.0815, .4122], [1, .03, .01]))
    return m, hd


# ------------------------------------------------------------------ rear suspension
def legs(m, hd, p0, p1, c0, c1, t, mat="gloss", inner="clevis", pin=(1, 0, 0), sleeve=True):
    """Aerofoil link from upright (p0) to chassis (p1) with a bonded metal end at the upright and a collar at the chassis."""
    p0, p1 = A(p0, float), A(p1, float)
    m.add(strut(p0, p1, c0, c1, t, mat, 26, 16))
    d = U_(p1 - p0)
    L = np.linalg.norm(p1 - p0)
    if sleeve:
        q0, q1 = p0 + d * .030, p0 + d * .052
        k = lambda q: c0 + (c1 - c0) * np.linalg.norm(q - p0) / L
        hd.add(strut(q0, q1, k(q0) * 1.030, k(q1) * 1.030, t * 1.09, "titanium", 3, 16))
        q0, q1 = p1 - d * .046, p1 - d * .038
        hd.add(strut(q0, q1, k(q0) * 1.022, k(q1) * 1.022, t * 1.07, "black", 3, 16))
        # flush screws of the bonded ends
        ch = U_(A([1.0, 0, 0]) - d * d[0])
        up = np.cross(d, ch)
        up = up if up[2] > 0 else -up
        for a in (.036, .046):
            q = p0 + d * a
            hd.add(screw(q + ch * k(q) * .02 + up * (k(q) * t * .545), up, .0019, "csk", "metal"))
    return m


def rear_susp(p):
    push = p.get("rod", "push") == "push"
    c = p.get("chord", .085)
    U, L = A([3.395, .600, .455]), A([3.405, .600, .165])
    m = {k: Mesh() for k in ("upper", "lower", "rod", "track", "shaft", "inboard", "hd")}
    hd = m["hd"]
    aS = p.get("antisquat", .040)
    up = ([3.075, .112, .452 + aS], [3.460, .100, .440])
    lo = ([3.010, .150, .205], [3.450, .105, .200 + aS * .3])
    legs(m["upper"], hd, U, up[0], c * .85, c * 1.10, .19)
    legs(m["upper"], hd, U, up[1], c * .95, c * 1.35, .15)
    legs(m["lower"], hd, L, lo[0], c * .85, c * 1.10, .19)
    legs(m["lower"], hd, L, lo[1], c * .85, c * 1.05, .19)
    rod = ([3.385, .575, .215], [3.155, .125, .468]) if push else ([3.385, .575, .430], [3.120, .135, .215])
    legs(m["rod"], hd, *rod, c * .55, c * .66, .27)
    trk = ([3.545, .600, .300], [3.520, .098, .315])
    legs(m["track"], hd, *trk, c * .58, c * .66, .26)
    # brackets that carry the upper arms down to the case, chassis side of every link
    for q, z in ((up[0], .386), (up[1], .384)):
        q = A(q)
        m["upper"].add(plate(roundoutline([(q[0] - .030, z - .014), (q[0] + .030, z - .014), (q[0] + .016, q[2] + .010), (q[0] - .016, q[2] + .010)], .006, 5), .010, lambda ab, t, q=q: np.column_stack([ab[:, 0], q[1] - .004 + t, ab[:, 1]]), "titanium", .1, .002))
        for dx in (-.018, .018):
            hd.add(screw([q[0] + dx, q[1] + .0012, z - .002], [0, 1, 0], .0028, "cap", "metal"))
        hd.add(screw([q[0], q[1] + .003, q[2]], [0, 1, 0], .0046, "hex", "titanium"))
    for q in (lo[0], lo[1], trk[1]):
        hd.add(clevis(A(q) + [0, .004, 0], [1, 0, 0], [0, -1, 0], .009, .026, .020, .005))
    # outboard: forged bracket, spherical joint, bolt
    for q, z in ((U, 1), (L, -1)):
        for s in (-1, 1):
            m["upper" if z > 0 else "lower"].add(plate(roundoutline([(q[0] - .024, q[1] - .008), (q[0] + .024, q[1] - .008), (q[0] + .018, q[1] + .045), (q[0] - .018, q[1] + .045)], .008, 5), .0060, lambda ab, t, q=q, s=s: np.column_stack([ab[:, 0], ab[:, 1], q[2] + s * .0135 + t]), "titanium", .1, .0014))
        hd.add(screw(q + [0, 0, .0165], [0, 0, 1], .0052, "hex", "titanium"), screw(q - [0, 0, .0165], [0, 0, -1], .0052, "cap", "titanium"), ball(q, .0125, "steel"))
    # driveshaft: hollow shaft, convoluted boots, clamps, inner tripod
    sh = m["shaft"]
    a, b = A([3.40, .108, .315]), A([3.40, .640, .310])
    sh.add(tube([a + [0, .048, -.0005], a + [0, .070, -.0006], a + [0, .085, -.0008], b - [0, .085, -.0008], b - [0, .070, -.0006], b - [0, .048, 0]], [.0150, .0165, .0215, .0215, .0165, .0150], 28, "bronze"))
    for q, s in ((a, 1), (b, -1)):
        sh.add(rev([(0, 0), (.040, 0), (.043, .004), (.043, .020), (.040, .024), (0, .024)], 36, "titanium").scale([1, s, 1]).move(q))
        sh.add(bellows([q + [0, s * .022, 0], q + [0, s * .040, 0], q + [0, s * .062, 0]], [.0395, .032, .0195], 4, .11, "rubber", 32))
        hd.add(hoseclamp(q + [0, s * .025, 0], [0, 1, 0], .0405, .006, 1.0), hoseclamp(q + [0, s * .063, 0], [0, 1, 0], .0205, .006, 2.2))
        for i in range(6):
            an = 2 * np.pi * i / 6
            hd.add(screw(q + [np.cos(an) * .033, s * -.0002, np.sin(an) * .033], [0, -s, 0], .0026, "cap", "metal"))
    # brake line, wheel speed loom and two tethers clipped under the arms
    ln = lambda P0, P1, f0, f1, dz, dx: [A(P0) + (A(P1) - A(P0)) * t + [dx, 0, dz] for t in np.linspace(f0, f1, 5)]
    hd.add(tube(crspline(ln(L, lo[0], .10, .93, .014, .012), 26), .0026, 8, "braid"), bundle(ln(U, up[0], .10, .93, -.012, .012), .0011, 3, .0018, 30, ("black", "black", "cable"), 5, 4))
    for t in (.25, .5, .75):
        q = L + (A(lo[0]) - L) * t
        hd.add(box(q + [.012, 0, .012], [.007, .006, .009], "black", .001))
    # inboard: rocker, torsion bar, damper, anti-roll linkage beside the tailpipe
    ib = m["inboard"]
    k = A(rod[1])
    pv = A([3.150, .098, .432])
    ib.add(plate(roundoutline([(k[0] - .012, k[1] + .006), (k[0] + .014, k[1] + .006), (pv[0] + .040, pv[1] - .016), (pv[0] - .034, pv[1] - .020)], .010, 5), .012, lambda ab, t: np.column_stack([ab[:, 0], ab[:, 1], k[2] - .012 - .45 * (k[1] - ab[:, 1]) + t]), "titanium", .1, .003))
    ib.add(rev([(0, -.022), (.013, -.022), (.013, .022), (0, .022)], 22, "titanium").rot("x", np.pi / 2).move(pv), tube([[2.93, .098, .418], [3.09, .098, .420]], .0145, 20, "alloy"), tube([[3.09, .098, .420], [3.125, .098, .422]], .0065, 12, "steel"))
    hd.add(spring([2.975, .098, .4185], [3.085, .098, .420], .0205, .0030, 7, "blue", 14), rodend([3.135, .098, .423], [0, 0, 1], [-1, 0, 0], .0078, .012), screw(pv + [0, 0, .022], [0, 0, 1], .0062, "hex", "titanium"))
    ib.add(rev([(0, 0), (.0195, 0), (.0195, .006), (0, .006)], 24, "alloy", "x").move([2.968, .098, .4185]), rev([(0, 0), (.0195, 0), (.0195, .005), (0, .005)], 24, "alloy", "x").move([3.083, .098, .420]))
    ib.add(tube([[3.205, 0, .4195], [3.205, .104, .4195]], .0070, 14, "steel"), plate(roundoutline([(3.198, .098), (3.212, .098), (3.176, .116), (3.164, .110)], .003, 3), .006, lambda ab, t: np.column_stack([ab[:, 0], ab[:, 1], .424 + t]), "titanium", .1, .001))
    return m, dict(upper=(3.3, 0, .46), lower=(3.3, 0, .20))


def ball(c, r, mat):
    th = np.linspace(-np.pi / 2, np.pi / 2, 11)
    return outward(revolve(np.column_stack([np.cos(th) * r, np.sin(th) * r]), 20, mat)).move(c)


# ------------------------------------------------------------------ rear wing
def rw_defaults():
    return dict(main=(.225, 4.0, .085), z0=.772, dip=.016, f1=(.145, 21.0, .085), f2=(.112, 37.0, .08), ep="ferrari", pylon_y=.080, pylon="twin", tips=.0,
                pod="round", flap=None, blades=0, blade_c=.085, blade_a=8., shelf=.0)


def rear_wing(p, morph=None):
    mo = morph or {}
    ck, cb = 1 + .16 * mo.get("chord", 0), 1 + .5 * mo.get("camber", 0)
    y = np.linspace(-.550, .550, 46)
    s = np.abs(y) / .55
    c0, a0, k0 = p["main"]
    lx = 3.578 + .012 * (1 - s**2)
    lz = p["z0"] - p["dip"] * (1 - s**2.5) + p["tips"] * s**6
    le = np.column_stack([lx, lz])
    ch = np.full_like(y, c0)
    al = RAD(a0 - 2.0 * s**4)
    out = {"main": wing(y, le, ch, al, k0 * cb, .105, 26, "carbon")}
    c1, a1 = np.full_like(y, p["f1"][0] * ck), RAD(p["f1"][1] - 4 * s**4)
    l1 = next_le(le, ch, al, .012, .020)
    out["flap1"] = wing(y * .995, l1, c1, a1, p["f1"][2] * cb, .085, 20, "carbon")
    c2, a2 = np.full_like(y, p["f2"][0] * ck), RAD(p["f2"][1] - 5 * s**4)
    l2 = next_le(l1, c1, a1, .011, .015)
    f2 = wing(y * .995, l2, c2, a2, p["f2"][2] * cb, .08, 20, "carbon")
    te = te_point(l2, c2, a2)
    Y = y * .995
    f2.add(outward(grid(A([[[a[0] - .002, b, a[1]] for a, b in zip(te, Y)], [[a[0] - .006, b, a[1] + .010] for a, b in zip(te, Y)], [[a[0] - .003, b, a[1] + .010] for a, b in zip(te, Y)], [[a[0] + .001, b, a[1]] for a, b in zip(te, Y)]]), "carbon")))
    out["flap2"] = f2
    i = 23
    out["piv1"] = (l1[i, 0] + .80 * c1[i] * np.cos(a1[i]), 0, l1[i, 1] + .80 * c1[i] * np.sin(a1[i]))
    out["piv2"] = (l2[i, 0] + .85 * c2[i] * np.cos(a2[i]), 0, l2[i, 1] + .85 * c2[i] * np.sin(a2[i]))
    # endplates
    shapes = {
        "ferrari": [(3.570, .950), (4.118, .950), (4.120, .730), (4.012, .610), (3.990, .470), (3.790, .470), (3.745, .600), (3.590, .780)],
        "mercedes": [(3.565, .930), (4.118, .930), (4.120, .745), (4.005, .600), (3.985, .420), (3.840, .415), (3.770, .570), (3.585, .760)],
        "mclaren": [(3.565, .930), (4.112, .930), (4.112, .740), (4.010, .605), (3.985, .430), (3.800, .425), (3.745, .585), (3.580, .770)],
        "redbull": [(3.562, .930), (4.120, .930), (4.120, .770), (3.990, .590), (3.980, .425), (3.850, .420), (3.755, .570), (3.580, .770)],
        "aston": [(3.565, .930), (4.112, .930), (4.112, .735), (4.005, .600), (3.985, .440), (3.830, .440), (3.755, .580), (3.585, .770)],
        "alpine": [(3.570, .930), (4.112, .930), (4.112, .750), (4.000, .620), (3.985, .425), (3.850, .420), (3.765, .580), (3.590, .765)],
        "williams": [(3.565, .930), (4.112, .930), (4.112, .770), (4.005, .610), (3.985, .425), (3.845, .420), (3.760, .580), (3.585, .765)],
        "haas": [(3.565, .930), (4.118, .930), (4.118, .770), (4.000, .620), (3.960, .425), (3.860, .420), (3.740, .580), (3.580, .775)],
        "racingbulls": [(3.565, .930), (4.112, .930), (4.112, .745), (4.005, .605), (3.985, .425), (3.840, .420), (3.760, .575), (3.580, .770)],
        "audi": [(3.562, .930), (4.120, .930), (4.120, .760), (4.010, .615), (3.990, .425), (3.840, .420), (3.760, .580), (3.580, .765)],
        "cadillac": [(3.565, .930), (4.112, .930), (4.112, .760), (4.005, .610), (3.985, .425), (3.845, .420), (3.755, .580), (3.580, .770)],
    }[p["ep"]]
    yz = curve([(.24, .400), (.42, .432), (.55, .500), (.69, .554), (.96, .556)], .035)
    ol = roundoutline(shapes, [.018, .014, .05, .07, .02, .03, .10, .06], 9, .02)
    e = plate(ol, .010, lambda ab, t: np.column_stack([ab[:, 0], yz(ab[:, 1]) + t, ab[:, 1]]), "gloss", .022, .0032)
    ehd = Mesh()
    # lower louvres: real slots with raised lips
    for k in range(4):
        z = .462 + .040 * k
        e.add(plate(roundoutline([(3.850 + .004 * k, z), (3.966 + .004 * k, z + .010), (3.966 + .004 * k, z + .016), (3.850 + .004 * k, z + .006)], .002, 3), .016, lambda ab, t: np.column_stack([ab[:, 0], yz(ab[:, 1]) + .004 + t, ab[:, 1]]), "carbon", .05))
    Se = Surf(e)
    x_te = float(np.interp(.76, [q[1] for q in shapes[2:5]][::-1], [q[0] for q in shapes[2:5]][::-1]))
    # end light strip let into the trailing edge
    z0, z1 = .790, .905
    xe = lambda z: max(q[0] for q in ol if abs(q[1] - z) < .03) - .0125
    n = 13
    ehd.add(plate(roundoutline([(xe(z0) - .0105, z0 - .006), (xe(z0) + .0105, z0 - .006), (xe(z1) + .0105, z1 + .006), (xe(z1) - .0105, z1 + .006)], .003, 4), .0136, lambda ab, t: np.column_stack([ab[:, 0], yz(ab[:, 1]) + t, ab[:, 1]]), "black", .05, .0008))
    for k in range(n):
        z = z0 + (z1 - z0) * (k + .5) / n
        for dx in (-.0045, .0045):
            for s_ in (1, -1):
                c = [xe(z) + dx, float(yz(z)) + s_ * .0066, z]
                ehd.add(put(rev([(0, 0), (.0037, 0), (.0034, .0012), (.0018, .0019), (0, .0021)], 8, "lens"), c, [0, s_, 0]), put(rev([(0, 0), (.0016, 0), (0, .0023)], 6, "led"), c, [0, s_, 0]))
    # bonded edge insert, panel line and the screws that carry the wing elements
    for s_ in (1, -1):
        def onp(x, z, s_=s_):
            return A([x, float(yz(z)) + s_ * .0051, z])
        nn = A([0, s_, 0])
        for x, z in ((3.622, .782), (3.700, .778), (3.775, .782), (3.840, .806), (3.905, .830), (3.965, .868)):
            ehd.add(screw(onp(x, z), nn, .0034, "torx" if s_ > 0 else "hex", "titanium"))
        for x, z in ((3.60, .913), (3.74, .913), (3.88, .913), (4.02, .913), (3.70, .672), (3.790, .585), (3.855, .500), (3.955, .445), (3.985, .585)):
            ehd.add(screw(onp(x, z), nn, .0026, "csk", "metal"))
    pts = [(3.61, .900), (3.98, .900), (4.025, .880), (4.025, .860), (3.61, .860)]
    q = A(pts + pts[:1])
    P_ = A([[np.interp(t, np.arange(len(q)), q[:, 0]), 0, np.interp(t, np.arange(len(q)), q[:, 1])] for t in np.linspace(0, len(q) - 1, 60)])
    P_[:, 1] = yz(P_[:, 2]) + .0051
    ehd.add(ribbon(P_, np.tile([0, 1.0, 0], (60, 1)), .0013))
    out["endplates"] = e.both()
    out["endplates_hd"] = ehd.both()
    # pylons: swept aerofoil blades from the case to the main plane
    q, hd = Mesh(), Mesh()
    py = p["pylon_y"]
    oz = float(np.interp(0, y, lz))
    if p["pylon"] == "swan":
        pts = [(3.605, .388), (3.735, .388), (3.700, .600), (3.612, oz + .040), (3.640, oz + .062), (3.715, oz + .066), (3.715, oz + .022), (3.665, oz + .020), (3.640, oz + .012), (3.590, oz + .012), (3.560, oz + .040), (3.590, .600)]
        pts = [(3.585, .388), (3.700, .388), (3.655, .620), (3.606, oz + .034), (3.640, oz + .066), (3.722, oz + .066), (3.726, oz + .016), (3.655, oz + .016), (3.640, oz + .034), (3.628, oz + .034), (3.660, .640)] if False else pts
        for s_ in (1, -1):
            q.add(plate(roundoutline(pts, [.010, .010, .06, .02, .02, .010, .006, .01, .02, .03, .03, .08], 6, .03), .0125, lambda ab, t, s_=s_: np.column_stack([ab[:, 0], s_ * (py + .012 * smoothstep(.4, .7, ab[:, 1])) + t, ab[:, 1]]), "gloss", .04, .0052))
        zt_, xt_ = oz + .055, 3.690
    else:
        S_ = np.linspace(0, 1, 30)
        for s_ in (1, -1):
            rows = []
            for t in S_:
                c_ = .112 * (1 - t) ** 1.6 + .058 + .050 * smoothstep(.80, 1.0, t)
                x_ = 3.560 + .045 * np.sin(np.pi * t * .9) + .030 * t
                f_ = foil(16, 0, .165 - .03 * smoothstep(.8, 1, t), .05)
                rows.append(np.column_stack([x_ + f_[:, 0] * c_, s_ * (py - .006 + .016 * t) + f_[:, 1] * c_ * .72, np.full(len(f_), .385 + (oz + .004 - .385) * t)]))
            g = grid(A(rows), "gloss", closed=True)
            g.add(cap(rows[0], "gloss", flip=True), cap(rows[-1], "gloss"))
            q.add(outward(g))
        zt_, xt_ = oz - .006, 3.645
    for s_ in (1, -1):
        # foot: machined saddle bolted to the case; head: plate and bolts on the main plane
        q.add(box([3.645, s_ * (py - .004), .391], [.150, .034, .012], "titanium", .004))
        for dx in (-.060, -.020, .024, .062):
            hd.add(screw([3.645 + dx, s_ * (py + .0085), .397], [0, 0, 1], .0030, "cap", "metal"))
        hd.add(plate(roundoutline([(-.034, -.013), (.040, -.013), (.040, .013), (-.034, .013)], .006, 5), .003, lambda ab, t, s_=s_: np.column_stack([xt_ + ab[:, 0], s_ * (py + .010) + ab[:, 1], zt_ + .010 + ab[:, 0] * .07 + t]), "titanium", .2, .0008))
        for dx in (-.022, .028):
            hd.add(screw([xt_ + dx, s_ * (py + .010), zt_ + .0122 + dx * .07], [0, 0, 1], .0028, "torx", "metal"))
    # flap hinges: thin machined brackets from the main plane to both flaps
    for yy in (-.47, -.30, -.155, .155, .30, .47):
        j = int(np.argmin(np.abs(y - yy)))
        a, b = l1[j], l2[j]
        T1 = lambda k: (l1[j, 0] + k * c1[j] * np.cos(a1[j]), l1[j, 1] + k * c1[j] * np.sin(a1[j]))
        T2 = lambda k: (l2[j, 0] + k * c2[j] * np.cos(a2[j]), l2[j, 1] + k * c2[j] * np.sin(a2[j]))
        hd.add(plate(roundoutline([(a[0] - .045, a[1] - .006), (a[0] - .012, a[1] - .018), (T1(.35)[0], T1(.35)[1] - .012), (T1(.95)[0], T1(.95)[1] - .010), (T2(.35)[0], T2(.35)[1] - .010), (T2(.45)[0], T2(.45)[1] - .001), (T1(.8)[0], T1(.8)[1] + .001), (T1(.2)[0], T1(.2)[1] - .002)], .004, 4), .0030, lambda ab, t, yy=yy: np.column_stack([ab[:, 0], yy + t, ab[:, 1]]), "titanium", .1, .0006))
        for sg in (1, -1):
            hd.add(screw([T1(.80)[0], yy + sg * .0016, T1(.80)[1] - .006], [0, sg, 0], .0022, "torx", "metal"), screw([a[0] - .020, yy + sg * .0016, a[1] - .0115], [0, sg, 0], .0020, "torx", "metal"))
    # actuator housing with push rod
    ax, az = l1[i, 0], l1[i, 1]
    pw = {"round": .024, "slim": .017, "wide": .031}[p["pod"]]
    rows = []
    for t in np.linspace(0, 1, 22):
        k = np.sqrt(np.clip(1 - (1 - np.clip(t / .42, 0, 1)) ** 2.2, .0008, 1)) * (1 - .52 * smoothstep(.55, 1.0, t))
        x_, z_ = ax - .082 + .185 * t, az + .046 + .030 * smoothstep(.1, .8, t)
        o = roundoutline([(-pw * k, -.020 * k), (pw * k, -.020 * k), (pw * .86 * k, .021 * k), (-pw * .86 * k, .021 * k)], .016 * k, 6, 1.0)
        rows.append(np.column_stack([np.full(len(o), x_), o[:, 0], z_ + o[:, 1]]))
    g = grid(A(rows), "gloss", closed=True)
    g.add(cap(rows[0], "gloss", flip=True))
    q.add(outward(g))
    r_ = rows[-1]
    c_ = r_.mean(0)
    q.add(grid(A([r_, c_ + (r_ - c_) * .80, c_ + (r_ - c_) * .78 - [.030, 0, 0]]), "liner", closed=True), cap(c_ + (r_ - c_) * .78 - [.030, 0, 0], "black"))
    q.add(strut([ax - .030, 0, az - .010], [ax - .020, 0, az + .034], .085, .070, .22, "gloss", 5, 14))
    a_, b_ = A([ax + .070, 0, az + .076]), A([l2[i, 0] + .035, 0, l2[i, 1] + .030])
    hd.add(tube([a_, a_ + (b_ - a_) * .62], .0058, 14, "titanium"), tube([a_ + (b_ - a_) * .60, b_], .0032, 12, "steel"), rodend(b_, [0, 1, 0], a_ - b_, .0062, .012), clevis(b_, [0, 1, 0], [-.35, 0, -1], .0066, .0125, .016, .003, base=False))
    for x_, y_ in ((-.050, .60), (-.010, .86), (.040, .80)):
        for s_ in (1, -1):
            hd.add(screw([ax + x_, s_ * pw * y_ * .985, az + .054 + (x_ + .05) * .20], [0, s_, .25], .0019, "csk", "metal"))
    hd.add(wire([[ax - .040, .004, az + .020], [ax - .075, .030, az - .006], [ax - .10, .060, oz + .012], [ax - .12, py, oz + .006]], .0016))
    # winglets between the crash structure and the endplate feet
    for k in range(p["blades"]):
        yy = np.linspace(.066 - .004 * k, .3685, 12)
        t = (yy - yy[0]) / (yy[-1] - yy[0])
        z_ = .366 - .046 * k
        lee = np.column_stack([3.735 + .05 * k + .045 * t, z_ + .012 * np.sin(np.pi * t)])
        w = wing(yy, lee, p["blade_c"] * (1 - .12 * t), RAD(p["blade_a"]), .08, .085, 14, "carbon")
        q.add(w, w.mirror())
        for s_ in (1, -1):
            hd.add(box([3.775 + .05 * k, s_ * .0735, z_ + .002], [.050, .005, .024], "titanium", .0014))
            for dx in (-.016, .016):
                hd.add(screw([3.775 + .05 * k + dx, s_ * .0762, z_ + .002], [0, s_, 0], .0024, "torx", "metal"))
    # flap or guide vanes behind the tailpipe
    fl = p["flap"]
    if fl == "plate":  # two bare metal wings either side of a carbon spine
        for s_ in (1, -1):
            o = roundoutline([(.004, .000), (.094, -.018), (.0945, .076), (.004, .084)], .002, 3)
            q.add(plate(o, .0020, lambda ab, t, s_=s_: np.column_stack([3.752 + .030 * (ab[:, 1] / .08) + t, s_ * ab[:, 0], .398 + ab[:, 1]]), "titanium", .1, .0004).heat(lambda v: .30 * np.exp(-((v[:, 1]) / .05) ** 2) * smoothstep(.42, .48, v[:, 2])))
            q.add(plate(roundoutline([(.000, -.030), (.0945, -.030), (.0945, .016), (.050, .012), (.000, .052)], .002, 3), .0024, lambda ab, t, s_=s_: np.column_stack([3.7555 + .030 * (ab[:, 1] / .08) + t, s_ * ab[:, 0], .398 + ab[:, 1]]), "carbon", .1, .0005))
            for a, b in ((.084, .006), (.062, .004), (.044, .008), (.030, .020), (.018, .034), (.008, .046)):
                hd.add(screw([3.7572 + .030 * b / .08, s_ * a, .398 + b], [1, 0, -.35], .0018, "rivet", "metal"))
        rows = []
        for t in np.linspace(0, 1, 16):
            w_, h_ = .010 + .034 * t ** .8, .084 * (1 - t) ** 1.2 + .0045
            x_, z_ = 3.758 + .200 * t, .3835
            a_ = np.linspace(-1, 1, 15)
            rows.append(np.column_stack([np.full(15, x_), a_ * (w_ + .010), z_ + h_ * (1 - np.abs(a_)) ** 1.35]))
        g = grid(A(rows), "carbon")
        q.add(g if g.v[g.f[0, 1]][1] < 0 else g)
        q.add(cap(rows[0], "carbon"))
    elif fl == "winglet":  # short aerofoil on two struts
        yy = np.linspace(-.105, .105, 15)
        k = (yy / .105) ** 2
        q.add(wing(yy, np.column_stack([3.700 + .02 * k, .585 - .012 * k]), .080 - .018 * k, RAD(15), .07, .09, 14, "carbon"))
        for s_ in (1, -1):
            q.add(plate(roundoutline([(3.705, .392), (3.755, .392), (3.765, .600), (3.718, .590)], .010, 5), .0045, lambda ab, t, s_=s_: np.column_stack([ab[:, 0], s_ * (.066 + .10 * (ab[:, 1] - .39)) + t, ab[:, 1]]), "carbon", .05, .0016))
            hd.add(box([3.728, s_ * .0635, .390], [.05, .014, .006], "titanium", .0016), screw([3.715, s_ * .0612, .393], [0, 0, 1], .0022, "cap", "metal"), screw([3.741, s_ * .0612, .393], [0, 0, 1], .0022, "cap", "metal"))
    elif fl == "twin":  # two small shelves on the crash structure
        for z_, w_, c_ in ((.418, .092, .060), (.452, .072, .048)):
            yy = np.linspace(-w_, w_, 11)
            q.add(wing(yy, np.column_stack([3.775 + .012 * (yy / w_) ** 2, np.full(11, z_)]), c_, RAD(16), .06, .08, 12, "carbon"))
        for s_ in (1, -1):
            q.add(plate(roundoutline([(3.778, .384), (3.835, .384), (3.830, .478), (3.795, .470)], .006, 4), .0036, lambda ab, t, s_=s_: np.column_stack([ab[:, 0], s_ * .046 + t, ab[:, 1]]), "carbon", .05, .0012))
    out["pylons"], out["pylons_hd"] = q, hd
    return out
