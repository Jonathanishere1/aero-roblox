"""Halo, driver, steering wheel, seat, headrest, mirrors and roll hoop camera."""
from .parts import *
from .body import CELL_W, R55, cell_top, XE
from .rear import ball

# steering wheel plane: centre, sideways axis is Y, `UPW` is up the wheel face, `NW` points at the driver
SW_C, SW_T = A([1.045, 0, .585]), RAD(112)
UPW, NW = A([np.cos(SW_T), 0, np.sin(SW_T)]), A([np.sin(SW_T), 0, -np.cos(SW_T)])


def on_wheel(ab, t):
    ab = np.atleast_2d(A(ab, float))
    return SW_C + ab[:, :1] * A([0, 1.0, 0]) + ab[:, 1:2] * UPW + np.broadcast_to(np.atleast_1d(A(t, float)), (len(ab),))[:, None] * NW


# ------------------------------------------------------------------ halo
def halo(p=None):
    m, hd = Mesh(), Mesh()
    ctl = A([[.955, 0, .862], [.985, .060, .866], [1.075, .165, .874], [1.215, .242, .876], [1.385, .282, .866], [1.545, .297, .835], [1.655, .300, .782], [1.700, .300, .728]])
    path = crspline(np.vstack([ctl[1:][::-1] * [1, -1, 1], ctl]), 120)
    t, _, _ = frames(path)
    up = A([0, 0, 1.0])
    th = np.linspace(0, 2 * np.pi, 32, endpoint=False)
    P, Ns = [], []
    for i in range(len(path)):
        n = U_(up - t[i] * (up @ t[i]))
        b = np.cross(t[i], n)
        s = 1 + .26 * np.exp(-((path[i, 1] / .10) ** 2))
        # tube with a thin fairing: flatter underneath, a soft edge along the outside
        rx = .0285 * s * (1 + .10 * np.maximum(np.cos(th) * np.sign(b @ (path[i] - [1.35, 0, .85])), 0) ** 3)
        rz = np.where(np.sin(th) > 0, .0245, .0225)
        P.append(path[i] + np.outer(np.cos(th) * rx, b) + np.outer(np.sin(th) * rz, n))
        Ns.append((n, b, s))
    P = A(P)
    m.add(outward(grid(P, "gloss", closed=True)))
    # fairing joints and their screws
    for i in (16, 40, 79, 103):
        c = P[i].mean(0)
        q = np.vstack([P[i], P[i][:1]])
        nn = q - c
        hd.add(ribbon(q, nn / np.linalg.norm(nn, axis=1, keepdims=True), .0016))
        for d in (-2, 2):
            for k in (6, 10, 22, 26):
                e = P[i + d][k]
                hd.add(screw(e, e - P[i + d].mean(0), .0026, "csk", "metal"))
    # centre pillar
    base, top = A([.800, 0, .628]), A([.968, 0, .858])
    rows = []
    for s in np.linspace(0, 1, 24):
        c = .135 * (1 - s) ** 2 + .085
        w_ = .024 + .012 * smoothstep(.75, 1, s) + .018 * (1 - s) ** 5
        f = foil(18, 0, .40, .1)
        ctr = base + (top - base) * s
        rows.append(np.column_stack([ctr[0] + (f[:, 0] - .45) * c, f[:, 1] * w_ / .2 * .55, np.full(len(f), ctr[2])]))
    m.add(outward(grid(A(rows), "gloss", closed=True)))
    S = Surf(m)
    for z in (.662, .690):
        for s in (1, -1):
            q, n = S.side(.818 + (z - .66) * .5, z, s)
            hd.add(screw(q, n, .0034, "csk", "metal"))
    # rear mounts: forged feet with two bolts each
    for s in (1, -1):
        m.add(box([1.700, s * .300, .722], [.074, .052, .035], "titanium", .009))
        for dx in (-.026, .026):
            hd.add(screw([1.700 + dx, s * .3262, .722], [0, s, 0], .0050, "cap", "titanium"))
        hd.add(rev([(.0296, -.006), (.0318, -.006), (.0318, .006), (.0296, .006), (.0296, -.006)], 36, "black").rot("x", np.pi / 2).move([1.700, s * .300, .742]))
        a = path[78] * [1, s, 1]
        m.add(plate(roundoutline([(a[0] - .032, a[2] + .019), (a[0] + .030, a[2] + .018), (a[0] + .025, a[2] + .035), (a[0] - .014, a[2] + .036)], .004, 4), .0022, lambda ab, tt, y=a[1]: np.column_stack([ab[:, 0], y + tt, ab[:, 1]]), "carbon", .05, .0007))
    yy = np.linspace(-.105, .105, 15)
    q = (yy / .105) ** 2
    m.add(wing(yy, np.column_stack([.868 + .030 * q, .752 + .010 * q]), .060 - .018 * q, RAD(-6), .05, .10, 12, "carbon"))
    return m, hd


# ------------------------------------------------------------------ steering wheel
def steering():
    w, hd = Mesh(), Mesh()
    P = lambda ab, t: on_wheel(ab, t)
    # body: one moulding with cut-outs between the centre and the grips
    out = [(-.142, .046), (-.128, .070), (-.082, .083), (.082, .083), (.128, .070), (.142, .046), (.146, .010), (.138, -.036), (.118, -.066), (.096, -.066), (.098, -.040), (.108, -.018), (.100, -.004), (.078, -.012), (.064, -.050), (.052, -.080), (-.052, -.080), (-.064, -.050), (-.078, -.012), (-.100, -.004), (-.108, -.018), (-.098, -.040), (-.096, -.066), (-.118, -.066), (-.138, -.036), (-.146, .010)]
    ol = roundoutline(out, [.020, .02, .02, .02, .02, .02, .05, .03, .010, .008, .02, .012, .012, .02, .03, .012, .012, .03, .02, .012, .012, .02, .008, .010, .03, .05], 5, .02)
    w.add(plate(ol, .024, P, "carbon", .025, .004))
    face = roundoutline([(-.112, .072), (.112, .072), (.112, .012), (.070, -.006), (.050, -.075), (-.050, -.075), (-.070, -.006), (-.112, .012)], [.012, .012, .01, .02, .010, .010, .02, .01], 5, .02)
    w.add(plate(face, .0022, lambda ab, t: P(ab, t + .0130), "wheelface", .03, .0007))
    # moulded grips with thumb rests
    for s in (1, -1):
        q = [P([[s * a, b]], t)[0] for a, b, t in ((.108, -.070, .002), (.122, -.052, .0), (.137, -.022, .0), (.1425, .012, .0), (.137, .044, .002), (.124, .066, .003))]
        w.add(tube(crspline(q, 24), np.interp(np.linspace(0, 1, 24), [0, .12, .5, .8, 1], [.010, .0150, .0165, .0155, .010]), 18, "pad"))
        w.add(tube([P([[s * .124, .052]], .010)[0], P([[s * .112, .058]], .018)[0]], [.010, .006], 14, "pad"))
    # display, frame, shift lights
    w.add(plate(roundoutline([(-.052, .006), (.052, .006), (.052, .064), (-.052, .064)], .004, 5), .0050, lambda ab, t: P(ab, t + .0155), "plastic", .06, .0012))
    w.add(plate(roundoutline([(-.0465, .0105), (.0465, .0105), (.0465, .0595), (-.0465, .0595)], .0015, 3), .0006, lambda ab, t: P(ab, t + .0184), "display", .06, .0002))
    for i in range(15):
        hd.add(put(rev([(0, 0), (.0023, 0), (.0021, .0012), (0, .0019)], 10, "green" if i < 5 else "led" if i < 10 else "blue"), P([[-.042 + .006 * i, .0685]], .0142)[0], NW))
    # push buttons with bezels
    B = [(-.098, .061, "green"), (-.080, .055, "label"), (-.066, .040, "led"), (.098, .061, "anored"), (.080, .055, "label"), (.066, .040, "orange"), (-.094, .032, "led"), (.094, .032, "led"), (-.082, .018, "blue"), (.082, .018, "blue"), (-.062, .010, "yellow"), (.062, .010, "yellow")]
    for a, b, c in B:
        r = .0062
        o = P([[a, b]], .0142)[0]
        hd.add(put(rev([(r * 1.02, 0), (r * 1.42, 0), (r * 1.42, .0026), (r * 1.18, .0034), (r * 1.02, .0026), (r * 1.02, 0)], 20, "plastic"), o, NW), put(rev([(0, 0), (r, 0), (r, .0042), (r * .8, .0054), (0, .0050)], 18, c), o, NW))
    # rotary switches: knurled skirts, pointer bar, coloured ring
    for i, (a, b, r, c) in enumerate(((-.038, -.018, .0135, "blue"), (.004, -.024, .0118, "anored"), (.040, -.016, .0112, "yellow"), (-.034, -.054, .0100, "label"), (.030, -.054, .0128, "rimtint"), (-.004, -.058, .0088, "yellow"))):
        o = P([[a, b]], .0142)[0]
        k = 48
        th = np.arange(k) / k * 2 * np.pi
        hd.add(put(rev([(r * .82, 0), (r * 1.28, 0), (r * 1.28, .0008), (r * .82, .0010), (r * .82, 0)], 30, c), o, NW))
        R = []
        for y, rr in ((0, .82), (.0088, .74), (.0104, .66)):
            q = r * rr * (1 + .045 * np.where(np.arange(k) % 4 < 2, 1, -1))
            R.append(np.column_stack([np.cos(th) * q, np.full(k, y), np.sin(th) * q]))
        g = grid(A(R), "plastic", closed=True).add(cap(R[-1], "plastic"))
        hd.add(put(outward(g), o, NW, .5 * i), put(box([0, .0112, r * .28], [.0018, .0012, r * .62], "label"), o, NW, .5 * i))
    # thumb wheels in their windows
    for a, b in ((-.108, .020), (.108, .020), (-.058, -.036), (.058, -.036)):
        o = P([[a, b]], .0126)[0]
        hd.add(put(box([0, .0006, 0], [.0085, .0022, .0145], "plastic", .0008), o, NW), put(revolve([(0, -.0028), (.0062, -.0028), (.0066, 0), (.0062, .0028), (0, .0028)], 20, "label").rot("z", np.pi / 2), o, NW))
    # back: shift paddles, clutch levers, quick release and column
    for s in (1, -1):
        w.add(plate(roundoutline([(s * .040, .012), (s * .118, .018), (s * .124, .046), (s * .048, .044)], .008, 5), .0026, lambda ab, t: P(ab, t - .0300 - .10 * np.abs(ab[:, 0]) * .2), "carbon", .05, .0008))
        w.add(plate(roundoutline([(s * .036, -.040), (s * .108, -.062), (s * .112, -.030), (s * .044, -.012)], .008, 5), .0030, lambda ab, t: P(ab, t - .0350), "carbon", .05, .0008))
        hd.add(put(box([0, 0, 0], [.016, .016, .014], "alloy", .002), P([[s * .044, .028]], -.021)[0], NW), put(box([0, 0, 0], [.014, .018, .014], "alloy", .002), P([[s * .042, -.026]], -.023)[0], NW))
        hd.add(screw(P([[s * .052, .030]], -.0320)[0], -NW, .0024, "cap", "metal"), screw(P([[s * .050, -.028]], -.0372)[0], -NW, .0024, "cap", "metal"))
        for a, b in ((.086, -.0), (.124, .060), (.106, -.060)):
            hd.add(screw(P([[s * a, b]], .0122)[0], NW, .0021, "torx", "metal"))
    c = P([[0, -.006]], -.012)[0]
    w.add(put(rev([(0, 0), (.0310, 0), (.0310, .006), (.0270, .008), (.0270, .020), (.0300, .021), (.0300, .030), (.0265, .033), (0, .033)], 40, "plastic"), c, -NW), put(rev([(.0300, .0225), (.0318, .0225), (.0318, .0285), (.0300, .0285)], 40, "anored"), c, -NW))
    w.add(tube([c - NW * .030, c - NW * .085, [.90, 0, .520]], [.0150, .0150, .0170], 24, "alloy"))
    hd.add(wire([P([[.020, -.020]], -.014)[0], P([[.040, -.050]], -.040)[0], P([[.030, -.060]], -.080)[0], [.92, .035, .500]], .0030, 20))
    return w, hd


# ------------------------------------------------------------------ driver
def _strip(P, N, w, t, mat):
    """Flat webbing along a path with surface normals."""
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    B = np.cross(N, T)
    B /= np.linalg.norm(B, axis=1, keepdims=True)
    q = [(-w / 2, 0), (-w / 2, t), (0, t * 1.15), (w / 2, t), (w / 2, 0)]
    return outward(grid(np.stack([P + B * a + N * b for a, b in q], 1), mat, closed=True))


def driver():
    d, hd = Mesh(), Mesh()
    c = A([1.415, 0, .742])
    n1, n2 = 48, 80
    th = np.linspace(-np.pi / 2, np.pi / 2, n1)
    ph = np.linspace(0, 2 * np.pi, n2 + 1)
    TT, PP = np.meshgrid(th, ph, indexing="ij")

    def shell_(D, el):
        """Radius scale of the helmet in a direction: long at the back, chin bar forward, narrower neck."""
        jaw = 1 + .115 * np.exp(-((el + .55) / .33) ** 2) * np.maximum(-D[..., 0], 0) ** 2
        rx = np.where(D[..., 0] > 0, .138, .128) * jaw
        sq = 1 - .14 * smoothstep(-.50, -1.25, el)
        brow = 1 + .018 * np.exp(-((el - .36) / .10) ** 2) * np.maximum(-D[..., 0], 0)
        return np.stack([rx * sq * brow, .118 * sq * np.ones_like(rx), np.where(D[..., 2] > 0, .128, .1216)], -1)
    D = np.stack([np.cos(TT) * np.cos(PP), np.cos(TT) * np.sin(PP), np.sin(TT)], -1)
    H = c + D * shell_(D, TT)
    d.add(outward(grid(H, "helmet")))

    def on(ab, t):
        az, el = ab[:, 0], ab[:, 1]
        v = np.column_stack([-np.cos(el) * np.cos(az), np.cos(el) * np.sin(az), np.sin(el)])
        return c + v * shell_(v, el) + v * (np.asarray(t) + .0010)[:, None]
    vis = roundoutline([(-1.22, -.10), (0, -.17), (1.22, -.10), (1.32, .14), (1.16, .34), (0, .37), (-1.16, .34), (-1.32, .14)], [.12, .8, .12, .15, .15, .9, .15, .15], 9, .06)
    k = lambda q, f: q.mean(0) + (q - q.mean(0)) * f
    d.add(plate(k(vis, A([1.035, 1.09])), .0022, on, "black", .06, .0008), plate(vis, .0040, on, "visor", .06, .0012))
    d.add(plate(roundoutline([(-1.24, .285), (1.24, .285), (1.12, .43), (0, .47), (-1.12, .43)], [.05, .05, .1, .9, .1], 8, .06), .0056, on, "gloss", .06, .0014))
    for s in (1, -1):
        a = on(A([[s * 1.36, .03]]), [.002])[0]
        nn = U_(a - c)
        d.add(put(rev([(0, 0), (.0165, 0), (.0160, .0050), (.0120, .0072), (0, .0074)], 26, "gloss"), a, nn))
        hd.add(screw(a + nn * .0072, nn, .0042, "torx", "metal"), put(box([0, 0, 0], [.004, .0022, .010], "led", .0006), on(A([[s * .30, .255]]), [.0045])[0], on(A([[s * .30, .255]]), [1.])[0] - c))
        # tear-off tabs, chin intakes with mesh, brow and crown vents
        hd.add(plate(roundoutline([(s * 1.10, .02), (s * 1.22, .03), (s * 1.22, .10), (s * 1.10, .11)], .02, 4, .03), .0016, lambda ab, t: on(ab, t + .0036), "lens", .08, .0004))
        d.add(plate(roundoutline([(s * .10, -.60), (s * .44, -.57), (s * .42, -.46), (s * .13, -.48)], .03, 5, .05), .0030, on, "black", .06, .0010))
        for j in range(4):
            hd.add(plate(roundoutline([(s * (.14 + .075 * j), -.59), (s * (.155 + .075 * j), -.59), (s * (.155 + .075 * j), -.475), (s * (.14 + .075 * j), -.475)], .004, 2, .05), .0012, lambda ab, t: on(ab, t + .0020), "metal", .1, .0003))
        for e, w_ in ((.62, .16), (.86, .22)):
            d.add(plate(roundoutline([(s * .20, e), (s * (.20 + w_), e), (s * (.18 + w_), e + .055), (s * .22, e + .055)], .02, 4, .04), .0042, on, "gloss", .08, .0012))
            hd.add(plate(roundoutline([(s * .215, e - .010), (s * (.185 + w_), e - .010), (s * (.185 + w_), e + .012), (s * .215, e + .012)], .006, 3, .04), .0034, on, "black", .1, .0006))
        # restraint posts, clips and tethers down to the collar
        a = on(A([[s * 2.05, -.42]]), [.001])[0]
        nn = U_(a - c)
        hd.add(put(rev([(0, 0), (.0085, 0), (.0085, .0030), (.0050, .0040), (.0050, .0085), (.0078, .0095), (.0078, .0125), (0, .0130)], 18, "metal"), a, nn))
        hd.add(_strip(crspline([a + nn * .008, a + nn * .014 + [.010, 0, -.022], [1.470, s * .118, .668], [1.452, s * .112, .652]], 12), np.tile(U_(nn), (12, 1)), .015, .0014, "black"))
    # rear spoiler, seam bead at the base, microphone and drink leads
    yy = np.linspace(-.080, .080, 13)
    q = (yy / .080) ** 2
    d.add(wing(yy, np.column_stack([1.472 - .012 * q, .866 - .034 * q]), .066 - .012 * q, RAD(5), .02, .13, 12, "helmet"))
    i = int(np.argmin(np.abs(th + .98)))
    hd.add(loop_tube(H[i, :-1] + [0, 0, 0], .0034, 6, "black", 1.0, [0, 0, 1]))
    hd.add(wire([on(A([[1.7, -.62]]), [.0])[0], [1.40, .150, .650], [1.47, .175, .625], [1.54, .150, .640]], .0022), wire([on(A([[-.55, -.62]]), [.0])[0], [1.295, -.085, .640], [1.31, -.150, .560], [1.36, -.200, .480]], .0032, 20, "lens"))
    # torso lying back in the seat
    s = np.linspace(0, 1, 26)
    a = crspline([[1.06, 0, .300], [1.18, 0, .372], [1.32, 0, .478], [1.42, 0, .575], [1.440, 0, .640]], 26)
    tg = np.gradient(a, axis=0)
    tg /= np.linalg.norm(tg, axis=1, keepdims=True)
    hw = np.interp(s, [0, .3, .6, .80, .90, 1], [.170, .165, .190, .190, .105, .066])
    dp = np.interp(s, [0, .3, .6, .80, .90, 1], [.100, .105, .112, .098, .075, .062])
    f = np.linspace(0, 2 * np.pi, 44, endpoint=False)
    R = []
    for i in range(26):
        n = np.cross(tg[i], [0, 1.0, 0])
        n = n if n[2] > 0 else -n
        e = .78
        R.append(a[i] + np.outer(np.sign(np.cos(f)) * np.abs(np.cos(f)) ** e * hw[i], [0, 1, 0]) + np.outer(np.sign(np.sin(f)) * np.abs(np.sin(f)) ** e * dp[i], n))
    torso = outward(grid(A(R), "suit", closed=True))
    d.add(torso, rev([(.0600, -.010), (.0665, -.008), (.0685, .010), (.0650, .026), (.0600, .026), (.0600, -.010)], 36, "suit").rot("x", np.pi / 2).rot("y", .22).move([1.436, 0, .632]))
    T = Surf(torso)
    for s_ in (1, -1):
        # upper arm, elbow, forearm, cuff, glove
        g0 = on_wheel([[s_ * .1405, -.004]], 0)[0]
        wr = on_wheel([[s_ * .172, -.030]], .052)[0]
        sh, el = A([1.400, s_ * .172, .560]), A([1.262, s_ * .238, .455])
        arm = crspline([sh + [.03, -s_ * .05, .01], sh, sh * .5 + el * .5 + [0, s_ * .012, .008], el, el * .45 + wr * .55 + [0, s_ * .010, -.004], wr + U_(el - wr) * .020], 34)
        rr = np.interp(np.linspace(0, 1, 34), [0, .15, .40, .56, .75, 1], [.066, .068, .056, .051, .047, .035])
        rr = rr * (1 + .020 * np.sin(np.arange(34) * 1.9) + .016 * np.sin(np.arange(34) * 3.1))
        d.add(tube(arm, rr, 24, "suit"))
        v = U_(wr - el)
        cf = wr + U_(el - wr) * .030
        d.add(tube([cf - v * .012, cf - v * .010, cf + v * .022, cf + v * .026], [.034, .0385, .0365, .032], 22, "glove"))
        hd.add(loop_tube(ringat(cf + v * .002, v, .0385, 26), .0012, 5, "label", 1, v))
        # palm and back of hand, then fingers wrapped round the grip and a thumb on the face
        kn = on_wheel([[s_ * .168, .002]], .004)[0]
        d.add(tube(crspline([cf, wr, wr * .5 + kn * .5 + A([0, s_ * .006, 0]), kn], 12), np.interp(np.linspace(0, 1, 12), [0, .4, .75, 1], [.029, .031, .027, .016]), 18, "glove"))
        for j, b in enumerate((-.036, -.017, .002, .021)):
            an = np.linspace(-.35, 3.75, 13)
            rad = .0252 - .0012 * j
            ctr = A([[s_ * (.1405 + (rad + (.006 if j < 1 else 0)) * np.cos(q)), b + .002 * q] for q in an])
            d.add(tube(on_wheel(ctr, -np.sin(an) * rad), np.interp(np.linspace(0, 1, 13), [0, .3, .5, .75, 1], [.0098, .0092, .0096, .0086, .0066]), 12, "glove"))
        d.add(tube(crspline([wr * .35 + kn * .65 + UPW * .010, *on_wheel([[s_ * .152, .034], [s_ * .134, .046], [s_ * .118, .049]], [.028, .030, .025])], 10), np.interp(np.linspace(0, 1, 10), [0, .5, 1], [.0135, .0110, .0078]), 12, "glove"))
        # shoulder belts over the chest with adjusters
        q = [(1.425, .078), (1.36, .074), (1.29, .068), (1.22, .058), (1.165, .040), (1.13, .022)]
        PP_, NN = [], []
        for x, y in q:
            pt, nn = T.ray((x, s_ * y, 1.0), (0, 0, -1))
            PP_.append(pt)
            NN.append(nn)
        PP_, NN = crspline(PP_, 26), crspline(NN, 26)
        NN /= np.linalg.norm(NN, axis=1, keepdims=True)
        d.add(_strip(PP_ + NN * .002, NN, .046, .0026, "strap"))
        for o in (-.020, .020):
            B_ = np.cross(NN, np.gradient(PP_, axis=0))
            B_ /= np.linalg.norm(B_, axis=1, keepdims=True)
            hd.add(ribbon(PP_ + B_ * o + NN * .0048, NN, .0010, .0002, "label"))
        j = 14
        hd.add(put(box([0, .004, 0], [.052, .005, .024], "metal", .0016), PP_[j] + NN[j] * .003, NN[j], up=PP_[j + 1] - PP_[j]), put(box([0, .0070, 0], [.040, .003, .006], "black", .001), PP_[j] + NN[j] * .003, NN[j], up=PP_[j + 1] - PP_[j]))
        # chest stripe and shoulder loops of the suit
        q0, nq = T.ray((1.345, s_ * .140, 1.0), (0, 0, -1))
        hd.add(put(box([0, .0008, 0], [.046, .0012, .020], "label", .0002), q0, nq, up=[-1, 0, .7]))
    pt, nn = T.ray((1.118, 0, 1.0), (0, 0, -1))
    d.add(put(rev([(0, 0), (.0300, 0), (.0310, .006), (.0280, .013), (.0150, .015), (0, .015)], 30, "metal"), pt, nn))
    hd.add(put(box([0, .0170, 0], [.040, .004, .010], "anored", .0016), pt, nn, .5))
    # head restraint collar over the shoulders
    col = crspline([[1.255, .070, .560], [1.330, .086, .625], [1.420, .098, .668], [1.490, .070, .692], [1.512, 0, .698], [1.490, -.070, .692], [1.420, -.098, .668], [1.330, -.086, .625], [1.255, -.070, .560]], 46)
    nn = np.column_stack([np.interp(np.linspace(0, 1, 46), [0, .25, .5, .75, 1], v) for v in ([-.55, -.45, .55, -.45, -.55], [0, .42, 0, -.42, 0], [.83, .80, .80, .80, .83])])
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    d.add(_strip(col, nn, .040, .009, "carbon"))
    return d, hd


# ------------------------------------------------------------------ seat and headrest
def seat_headrest():
    seat, head, hh = Mesh(), Mesh(), Mesh()
    path = np.array([[1.245, -.225], [1.40, -.226], [1.52, -.205], [1.585, -.120], [1.60, 0], [1.585, .120], [1.52, .205], [1.40, .226], [1.245, .225]])
    n = 64
    q = crspline(path, n)
    tt = np.gradient(q, axis=0)
    tt /= np.linalg.norm(tt, axis=1, keepdims=True)
    nn = np.column_stack([-tt[:, 1], tt[:, 0]])
    rows = []
    for i in range(n):
        zz = float(cell_top(q[i, 0])) + .006
        k = min(1, .35 + 3.0 * min(i, n - 1 - i) / n)
        g = .0045 * max(np.exp(-((i - j) / .8) ** 2) for j in (17.5, 45.5))  # joints of the three-piece pad
        prof = rpoly(A([(.034, zz - .16), (.040 - g, zz - .02), (.022, zz + .010 * k - g), (-.028, zz + .010 * k - g), (-.040 + g, zz - .03), (-.036, zz - .16)]), (.03, .02, .02, .03), 5, 3)
        rows.append(np.column_stack([q[i, 0] + nn[i, 0] * prof[:, 0], q[i, 1] + nn[i, 1] * prof[:, 0], prof[:, 1]]))
    head.add(outward(grid(A(rows), "pad", closed=True)))
    for i in (4, 22, 41, 59):
        z = float(cell_top(q[i, 0])) + .0165
        hh.add(screw([q[i, 0], q[i, 1], z], [0, 0, 1], .0062, "dzus", "metal"))
    for s in (1, -1):
        hh.add(box([1.262, s * .225, float(cell_top(1.262)) + .0145], [.034, .016, .005], "anored", .0014), label([1.44, s * .2205, float(cell_top(1.44)) + .0168], [0, 0, 1], .040, .012, "label"))
    # seat shell with a raised edge and belts passing through
    S = crspline([[.98, .245], [1.12, .215], [1.30, .235], [1.42, .33], [1.51, .47], [1.56, .60]], 26)
    v = np.linspace(-1, 1, 25)
    R = np.stack([np.column_stack([np.full(25, s[0]) - .05 * np.abs(v) ** 3 * smoothstep(8, 14, k), v * (.185 + .02 * k / 25), s[1] + .10 * np.abs(v) ** 3.0]) for k, s in enumerate(S)])
    from .gear import shell
    seat.add(outward(shell(R, offset_grid(R, .006), "carbon")))
    return seat, head, hh


# ------------------------------------------------------------------ mirrors and roll hoop camera
def mirrors():
    m, hd = Mesh(), Mesh()
    for s in (1, -1):
        rows = []
        for t in np.linspace(0, 1, 18):
            k = np.sqrt(np.clip(1 - (1 - t) ** 2.4, .0004, 1))
            o = roundoutline([(-.092, -.031), (.088, -.026), (.093, .024), (-.088, .031)], .020, 8, 1.0) * [k * .42 + .58, k]
            rows.append(np.column_stack([1.045 + .088 * t + .026 * (o[:, 0] / .09), s * (.590 + o[:, 0]), .690 + o[:, 1]]))
        g = grid(A(rows), "paint", closed=True)
        g.add(cap(rows[0], "paint"))
        m.add(outward(g))
        r = rows[-1]
        c = r.mean(0)
        k = lambda f, dx: c + (r - c) * f + [dx, 0, 0]
        for a, b in ((r, k(.985, .0016)), (k(.985, .0016), k(.945, .0014)), (k(.945, .0014), k(.925, -.0060))):
            m.add(grid(np.stack([a, b]), "plastic", closed=True))
        m.add(cap(k(.925, -.0060), "mirror"))
        # stay to the chassis, lower stay to the inlet, small guide fin
        m.add(strut([1.090, s * .345, .610], [1.090, s * .560, .666], .052, .044, .16, "gloss", 12, 16), strut([1.10, s * .630, .580], [1.10, s * .628, .664], .044, .038, .14, "gloss", 8, 16))
        m.add(plate(roundoutline([(1.052, .716), (1.120, .716), (1.128, .738), (1.082, .738)], .006, 4), .0024, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * .640 + t, ab[:, 1]]), "carbon", .05, .0008))
        hd.add(strut([1.090, s * .345, .610], [1.090, s * .362, .6144], .078, .058, .24, "gloss", 5, 16))
        for x in (1.075, 1.112):
            hd.add(screw([x, s * .3560, .6165 + .0008], [0, -s * .25, 1], .0024, "csk", "metal"))
        for y in (.530, .650):
            hd.add(screw([1.128 + .026 * ((y - .59) / .09), s * y, .690 + .0235], [0, 0, 1], .0018, "torx", "metal"))
    return m, hd


def tcam():
    m, hd = Mesh(), Mesh()
    z0 = .960
    P = A([[1.765, 0, z0 + .062], [1.772, 0, z0 + .062], [1.785, 0, z0 + .063], [1.81, 0, z0 + .064], [1.87, 0, z0 + .064], [1.915, 0, z0 + .061], [1.945, 0, z0 + .058], [1.955, 0, z0 + .058]])
    m.add(tube(crspline(P, 30), np.interp(np.linspace(0, 1, 30), [0, .05, .2, .45, .7, .9, 1], [.012, .0195, .0250, .0265, .0235, .0140, .0060]), 30, "gloss"), strut([1.86, 0, z0 - .012], [1.86, 0, z0 + .055], .10, .085, .24, "gloss", 8, 18))
    # forward camera window and side cameras
    m.add(put(rev([(0, 0), (.0118, 0), (.0118, .0036), (.0100, .0048), (0, .0050)], 26, "visor"), [1.766, 0, z0 + .062], [-1, 0, 0]))
    hd.add(put(rev([(.0112, .0010), (.0132, .0010), (.0132, .0042), (.0112, .0046), (.0112, .0010)], 26, "alloy"), [1.766, 0, z0 + .062], [-1, 0, 0]))
    for s in (1, -1):
        m.add(strut([1.835, s * .012, z0 + .064], [1.845, s * .112, z0 + .070], .062, .048, .15, "gloss", 9, 16))
        m.add(plate(roundoutline([(1.815, z0 + .055), (1.875, z0 + .058), (1.875, z0 + .088), (1.825, z0 + .084)], .006, 5), .004, lambda ab, t, s=s: np.column_stack([ab[:, 0], s * .113 + t, ab[:, 1]]), "gloss", .05, .0013))
        hd.add(put(rev([(0, 0), (.0068, 0), (.0066, .0022), (0, .0034)], 18, "lens"), [1.818, s * .0245, z0 + .066], [-.35, s, .05]), put(rev([(.0068, 0), (.0084, 0), (.0084, .0018), (.0068, .0024), (.0068, 0)], 18, "plastic"), [1.818, s * .0245, z0 + .066], [-.35, s, .05]))
        hd.add(screw([1.895, s * .0205, z0 + .064], [0, s, .1], .0020, "csk", "metal"))
    # aerials, positioning puck and status lamps
    hd.add(tube([[1.900, 0, z0 + .082], [1.905, 0, z0 + .165]], [.0020, .0009], 8, "black"), rev([(0, 0), (.0042, 0), (.0040, .006), (.0022, .010), (0, .010)], 12, "black").rot("x", np.pi / 2).move([1.900, 0, z0 + .080]))
    hd.add(box([1.985, 0, .9720], [.034, .024, .007], "plastic", .0026), put(rev([(0, 0), (.0046, 0), (.0042, .0022), (0, .0034)], 14, "blue"), [1.979, -.0055, .9752], [0, 0, 1]), put(rev([(0, 0), (.0046, 0), (.0042, .0022), (0, .0034)], 14, "green"), [1.979, .0055, .9752], [0, 0, 1]))
    return m, hd


def cockpit():
    s, sh = steering()
    d, dh = driver()
    seat, head, hh = seat_headrest()
    m, mh = mirrors()
    return dict(headrest=head, headrest_hd=hh, seat=seat, steering=s, steering_hd=sh, driver=d, driver_hd=dh, mirrors=m, mirrors_hd=mh)
