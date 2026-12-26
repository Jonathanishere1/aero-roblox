"""Power unit, energy store and coolers. A generic 2026 layout: 1.6 litre 90 degree V6, single turbo in the vee, 350 kW motor
on the crank, battery under the fuel cell. Sizes follow the published rules; the arrangement is an AERO illustration."""
from .parts import *

CX_ = [2.395, 2.540, 2.685]  # cylinder centres


def _finned(x0, x1, y, z, w, h, n, axis="x", mat="alloy", t=.0020):
    m = Mesh()
    for k in np.linspace(0, 1, n):
        c = [x0 + (x1 - x0) * k, y, z] if axis == "x" else [(x0 + x1) / 2, y, z]
        m.add(box(c, [t, w, h] if axis == "x" else [x1 - x0, t, h], mat, t * .3))
    return m


def engine():
    m, hd = Mesh(), Mesh()
    # crankcase: ribbed casting with a split line at the crank and a shallow sump
    out = lambda x: roundoutline([(-.128, .075), (.128, .075), (.142, .165), (.150, .255), (.105, .320), (-.105, .320), (-.150, .255), (-.142, .165)], [.03, .03, .03, .03, .02, .02, .03, .03], 5, 1.0)
    rows = []
    for x in np.linspace(2.315, 2.768, 46):
        k = min((x - 2.315), (2.768 - x)) / .012
        rib = .0045 * np.clip(np.cos((x - 2.3225) / .0725 * 2 * np.pi) * 3 - 1.6, 0, 1)
        o = out(x)
        c = A([0, .20])
        rows.append(np.column_stack([np.full(len(o), x), c + (o - c) * (1 + rib / .13 - .03 * (1 - np.clip(k, 0, 1)))]))
    g = grid(A(rows), "alloy", closed=True)
    m.add(outward(g.add(cap(rows[0], "alloy"), cap(rows[-1], "alloy", flip=True))))
    m.add(box([2.54, 0, .0665], [.440, .205, .034], "magnesium", .008), box([2.54, 0, .1660], [.452, .2935, .0050], "alloy", .001))
    S = Surf(m)
    for s in (1, -1):
        for x in np.linspace(2.34, 2.745, 12):
            hd.add(screw([x, s * .1440, .1690], [0, 0, 1], .0036, "hex", "metal"), screw([x, s * .0985, .0560], [0, 0, -1], .0032, "cap", "metal"))
        # core plugs, cast part number pad, knock sensor, engine mounts
        for x in (2.43, 2.576, 2.72):
            q, n = S.side(x - .035, .225, s)
            hd.add(put(rev([(0, 0), (.0150, 0), (.0150, .0022), (.0132, .0030), (.0120, .0010), (0, .0010)], 24, "metal"), q, n))
        q, n = S.side(2.36, .130, s)
        hd.add(label(q, n, .052, .016, "alloy", [0, 0, 1]), connector([2.61, s * .1465, .205], [.1, s, -.2], .0062, "black", "gold"))
        for x in (2.325, 2.758):
            for z in (.110, .285):
                b = [x, s * (.150 if z < .2 else .118), z]
                m.add(tube([[x - .014, b[1], z], [x + .014, b[1], z]], .0170, 20, "titanium"))
                hd.add(screw([x + (.014 if x > 2.5 else -.014), b[1], z], [1 if x > 2.5 else -1, 0, 0], .0068, "cap", "titanium"))
    # cylinder heads and cam covers, one bank built flat then rotated
    for s in (1, -1):
        h, k = Mesh(), Mesh()
        h.add(box([2.54, 0, .002], [.448, .138, .126], "alloy", .010), box([2.54, 0, -.0625], [.452, .144, .006], "metal", .001))
        cov = []
        for x in np.linspace(2.318, 2.762, 30):
            e = np.clip(min(x - 2.318, 2.762 - x) / .014, .02, 1) ** .5
            v = np.linspace(-1, 1, 25)
            hump = np.maximum(np.exp(-((v - .56) / .30) ** 4), np.exp(-((v + .56) / .30) ** 4))
            zz = .066 + (.018 + .030 * hump) * e
            zz[0] = zz[-1] = .066
            cov.append(np.column_stack([np.full(25, x), v * .066, zz]))
        cov = [cov[0] * [1, 1, 0] + [0, 0, .066]] + cov + [cov[-1] * [1, 1, 0] + [0, 0, .066]]
        g = grid(A(cov), "carbon")
        h.add(g if g.v[g.f[300, :3]].mean() is not None and np.cross(g.v[g.f[300, 1]] - g.v[g.f[300, 0]], g.v[g.f[300, 2]] - g.v[g.f[300, 0]])[2] > 0 else g.flip())
        h.add(box([2.54, 0, .0655], [.447, .1360, .0040], "magnesium", .0008))
        for i, x in enumerate(np.linspace(2.332, 2.748, 9)):
            for y in (-.0655, .0655):
                k.add(screw([x, y, .0692], [0, 0, 1], .0030, "cap", "metal"))
        for x in CX_:  # coil packs in the valley between the cam boxes, each with a connector
            h.add(box([x, 0, .0900], [.036, .030, .026], "plastic", .005))
            k.add(box([x + .024, 0, .0985], [.018, .016, .012], "black", .002), screw([x - .011, .0195, .0790], [0, 0, 1], .0026, "torx", "metal"), screw([x - .011, -.0195, .0790], [0, 0, 1], .0026, "torx", "metal"), label([x - .002, 0, .1032], [0, 0, 1], .018, .010, "label", [1, 0, 0]))
            k.add(wire([[x + .032, 0, .0985], [x + .046, .004, .1010], [x + .055, .010, .1000], [x + .066, .012, .0985]], .0026))
        k.add(bundle([[2.33, .012, .0985], [2.45, .013, .1000], [2.62, .012, .1000], [2.75, .013, .0985]], .0016, 5, .0034, 30, ties=6))
        for x in CX_:  # exhaust port flanges with studs
            f = roundoutline([(x - .036, -.034), (x + .036, -.034), (x + .036, .014), (x - .036, .014)], .012, 5)
            h.add(plate(f, .0070, lambda ab, t: np.column_stack([ab[:, 0], s * (.0715 + t), ab[:, 1]]), "steel", .2, .001).heat(.50))
            for dx, dz in ((-.029, -.026), (.029, -.026), (-.029, .006), (.029, .006)):
                k.add(screw([x + dx, s * .0755, dz], [0, s, 0], .0030, "hex", "metal"))
        for x in np.linspace(2.345, 2.735, 7):  # casting ribs on the exhaust face
            h.add(box([x, s * .0700, .036], [.0040, .0050, .040], "alloy", .001))
        a = -s * RAD(45)
        for q, o in ((h, m), (k, hd)):
            q.rot("x", a).move([0, s * .148, .342])
            o.add(q)
        # fuel rail, injectors and lines in the vee
        m.add(tube([[2.33, s * .066, .4300], [2.755, s * .066, .4300]], .0078, 14, "titanium"))
        hd.add(fitting([2.33, s * .066, .430], [-1, 0, 0], .0060, "anoblue"), fitting([2.755, s * .066, .430], [1, 0, 0], .0060, "anored"))
        for x in CX_:
            hd.add(tube([[x, s * .066, .430], [x, s * .082, .408]], [.0086, .0062], 12, "metal"), box([x + .012, s * .078, .415], [.014, .012, .012], "green", .002), screw([x - .012, s * .066, .4378], [0, 0, 1], .0024, "cap", "metal"))
            hd.add(box([x, s * .066, .4300], [.010, .021, .021], "alloy", .003))
        # scavenge pumps and oil galleries low on the flanks
        m.add(tube([[2.37, s * .146, .112], [2.63, s * .146, .112]], .0235, 26, "magnesium"))
        for x in (2.40, 2.455, 2.51, 2.565, 2.61):
            m.add(rev([(.0235, -.003), (.0268, -.003), (.0268, .003), (.0235, .003), (.0235, -.003)], 30, "alloy", "x").move([x, s * .146, .112]))
            for j in range(3):
                t = 2 * np.pi * j / 3 + .5
                hd.add(screw([x + .003, s * .146 + np.cos(t) * .0252, .112 + np.sin(t) * .0252], [1, 0, 0], .0014, "cap", "metal"))
        hd.add(hose([[2.42, s * .170, .118], [2.40, s * .205, .150], [2.34, s * .215, .215], [2.27, s * .190, .260], [2.235, s * .150, .270]], .0088, 32, "braid", "anoblue"), hose([[2.53, s * .170, .110], [2.55, s * .200, .120], [2.68, s * .205, .150], [2.79, s * .175, .200], [2.86, s * .120, .235]], .0080, 32, "braid", "anored"))
        # water rail with outlets
        m.add(tube(crspline([[2.33, s * .232, .418], [2.45, s * .236, .424], [2.62, s * .236, .424], [2.75, s * .232, .418]], 20), .0105, 14, "alloy"))
        for x in CX_:
            hd.add(hoseclamp([x - .03, s * .2355, .4235], [1, 0, 0], .0106, .007, 1.2))
        # main looms leaving forward
        hd.add(bundle([[2.70, s * .118, .452], [2.50, s * .120, .458], [2.32, s * .118, .450], [2.24, s * .105, .400], [2.19, s * .090, .300]], .0019, 8, .0056, 44, ties=8, seed=3 + s), connector([2.705, s * .118, .452], [1, 0, .15], .0095, "black", "gold"))
        hd.add(connector([2.21, s * .098, .352], [-.4, 0, -1], .0100, "orange", "anored"))
    # plenum: carbon box on six short trumpets, clamp band and pressure sensors
    pl = []
    for x in np.linspace(2.312, 2.768, 40):
        t = (x - 2.54) / .228
        k = max(1 - abs(t) ** 7, .02) ** .5
        rib = 1 + .010 * np.clip(np.cos((x - 2.4675) / .0725 * np.pi) * 6 - 5, 0, 1)
        o = roundoutline([(-.086, .000), (.086, .000), (.080, .052), (.048, .086), (-.048, .086), (-.080, .052)], .020, 6, 1.0) * [k * rib, k * rib]
        pl.append(np.column_stack([np.full(len(o), x), o[:, 0], .444 + o[:, 1]]))
    g = grid(A(pl), "gloss", closed=True)
    m.add(outward(g.add(cap(pl[0], "gloss"), cap(pl[-1], "gloss", flip=True))), box([2.54, 0, .4560], [.444, .178, .0060], "titanium", .001))
    for s in (1, -1):
        for x in np.linspace(2.335, 2.745, 10):
            hd.add(screw([x, s * .0855, .4592], [0, 0, 1], .0026, "cap", "metal"))
        for x in CX_:
            m.add(tube([[x, s * .047, .446], [x, s * .060, .418]], [.0260, .0225], 22, "carbon"))
            hd.add(rev([(.0265, -.003), (.0285, -.003), (.0285, .003), (.0265, .003), (.0265, -.003)], 26, "metal").rot("x", s * .44).move([x, s * .052, .436]))
    for x in (2.40, 2.66):
        hd.add(connector([x, .0, .5300], [0, .1, 1], .0070, "black", "anoblue"))
    hd.add(label([2.53, 0, .5304], [0, 0, 1], .085, .030, "label", [1, 0, 0]))
    # front cover: gear train case with pumps, filter and belts of screws
    f = roundoutline([(-.120, .085), (.120, .085), (.138, .220), (.085, .345), (-.085, .345), (-.138, .220)], .035, 7, .03)
    m.add(plate(f, .026, lambda ab, t: np.column_stack([2.300 - t, ab]), "magnesium", .05, .004))
    for q in f[::3]:
        c = q * .94 + A([0, .215]) * .06
        hd.add(screw([2.2868, c[0], c[1]], [-1, 0, 0], .0034, "cap", "metal"))
    m.add(rev([(0, 0), (.036, 0), (.040, .004), (.040, .078), (.034, .086), (0, .086)], 34, "alloy", "x").move([2.200, -.066, .285]), rev([(0, 0), (.030, 0), (.034, .010), (.034, .050), (0, .050)], 30, "anored", "x").move([2.238, .062, .295]))
    for k in range(7):
        m.add(rev([(.040, 0), (.0428, .001), (.0428, .003), (.040, .004)], 34, "alloy", "x").move([2.212 + .009 * k, -.066, .285]))
    hd.add(hose([[2.200, -.066, .300], [2.165, -.080, .330], [2.16, -.150, .360], [2.22, -.215, .385], [2.31, -.232, .412]], .0100, 34, "braid", "anoblue"), hoseclamp([2.262, .062, .295], [1, 0, 0], .0342, .010, .4))
    return m, hd


def turbo():
    m, hd = Mesh(), Mesh()
    z0 = .405
    def volute(x, r, a0, sg, mt, heat):
        n = 84
        th = np.linspace(0, 1.92 * np.pi, n)
        rr = .0165 + .0270 * (th / th[-1]) ** .9
        a = a0 + sg * th
        P = np.column_stack([np.full(n, x), (r - .012 + rr * .55) * np.cos(a), z0 + (r - .012 + rr * .55) * np.sin(a)])
        t = P[-1] - P[-2]
        t = U_(t)
        P = np.vstack([P, P[-1] + t * .020, P[-1] + t * .052])
        rr = np.append(rr, [rr[-1], rr[-1] * 1.02])
        g = tube(P, rr, 26, mt, ell=1.0)
        if heat:
            g.heat(heat)
        m.add(g)
        return P[-1], t, rr[-1]
    # compressor in cast alloy: volute, inlet horn, backplate and visible wheel
    e, t, r = volute(2.838, .078, RAD(200), 1, "alloy", 0)
    m.add(rev([(.030, -.030), (.066, -.028), (.080, -.012), (.080, .014), (.066, .026), (.030, .026), (.030, -.030)], 56, "alloy", "x").move([2.838, 0, z0]))
    m.add(rev([(.046, -.028), (.0475, -.060), (.052, -.070), (.0550, -.071), (.0550, -.067), (.0510, -.058), (.0510, -.026)], 56, "alloy", "x").move([2.838, 0, z0]))
    for i in range(9):  # blades
        a = 2 * np.pi * i / 9
        P = [[2.838 - .056 + .034 * u, np.cos(a + .9 * u) * q, z0 + np.sin(a + .9 * u) * q] for u in np.linspace(0, 1, 7) for q in (.011, .043)]
        m.add(grid(A(P).reshape(7, 2, 3), "metal"), grid(A(P).reshape(7, 2, 3)[:, ::-1], "metal"))
    m.add(rev([(0, -.062), (.006, -.061), (.0105, -.054), (.016, -.030), (.020, -.020), (0, -.020)], 24, "metal", "x").move([2.838, 0, z0]))
    hd.add(vband(e, t, r, "steel", .011, 1.0))
    # centre housing with oil and water connections
    m.add(rev([(0, 0), (.040, 0), (.040, .010), (.030, .016), (.030, .046), (.044, .052), (.044, .062), (0, .062)], 44, "alloy", "x").move([2.864, 0, z0]))
    for i in range(8):
        a = 2 * np.pi * i / 8 + .2
        hd.add(screw([2.8745, np.cos(a) * .0360, z0 + np.sin(a) * .0360], [1, 0, 0], .0026, "cap", "metal"), screw([2.9155, np.cos(a) * .0398, z0 + np.sin(a) * .0398], [-1, 0, 0], .0028, "hex", "titanium"))
    hd.add(hose([[2.888, 0, z0 + .030], [2.886, .008, z0 + .070], [2.84, .060, z0 + .105], [2.76, .085, z0 + .080]], .0052, 26, "braid", "anoblue"), hose([[2.890, 0, z0 - .030], [2.888, .010, z0 - .080], [2.84, .050, z0 - .130], [2.78, .070, z0 - .165]], .0078, 26, "braid", "anored"), hose([[2.898, .028, z0 + .010], [2.90, .072, z0 + .024], [2.86, .118, z0 + .030], [2.78, .165, z0 + .030], [2.74, .230, .420]], .0062, 30, "steel", "anoblue"))
    # turbine: heat-stained casting inside a quilted foil jacket
    e, t, r = volute(2.968, .074, RAD(-70), -1, "titanium", .55)
    m.add(rev([(.030, -.026), (.060, -.026), (.074, -.012), (.074, .012), (.062, .026), (.050, .030), (.050, .046), (.030, .046)], 56, "steel", "x").heat(.62).move([2.968, 0, z0]))
    hd.add(vband([3.008, 0, z0], [1, 0, 0], .0505, "steel", .012, 2.2), vband([2.934, 0, z0], [1, 0, 0], .0440, "steel", .011, .7), weld_ring(e - t * .030, t, r, seed=4))
    n = 40
    a = np.linspace(RAD(35), RAD(215), n)
    rows = []
    for u in np.linspace(-1, 1, 13):
        q = .1165 - .020 * u ** 4 + .0018 * np.abs(np.sin(a * 14)) * np.abs(np.sin(u * 7))
        rows.append(np.column_stack([np.full(n, 2.968 + u * .036), np.cos(a) * q, z0 + np.sin(a) * q]))
    R = A(rows)
    from .gear import shell
    m.add(outward(shell(R, R * [1, .985, 1] + [0, 0, z0 * .0 - .0015], "foil")))
    for i in (2, 20, 37):
        for u in (1, 11):
            hd.add(screw(R[u, i], R[u, i] - [R[u, i][0], 0, z0], .0028, "rivet", "steel"))
    # intake duct from the airbox with a moulded flange, seam and band clamps
    D = bez([[2.10, 0, .84], [2.30, 0, .82], [2.62, 0, .72], [2.745, 0, .52], [2.752, 0, .405]], 34)
    m.add(tube(D[:-4], np.linspace(.070, .050, 30), 32, "carbon", caps=False), bellows([D[-6], D[-4], D[-2] + [.004, 0, 0], [2.772, 0, .405]], .0535, 4, .05, "rubber", 30))
    for i in (28, 33):
        hd.add(hoseclamp(D[i] if i < 33 else [2.768, 0, .405], D[i] - D[i - 1] if i < 33 else [1, 0, 0], .0560, .010, .6))
    for i in (6, 16):
        d = U_(D[i + 1] - D[i])
        hd.add(rev([(.0, 0)], 3) if False else put(rev([(np.interp(i, [0, 30], [.070, .050]) + .0005, -.004), (np.interp(i, [0, 30], [.070, .050]) + .0060, -.0034), (np.interp(i, [0, 30], [.070, .050]) + .0060, .0034), (np.interp(i, [0, 30], [.070, .050]) + .0005, .004)], 44, "carbon"), D[i], d))
    # wastegate actuator and boost sensor
    m.add(rev([(0, 0), (.021, 0), (.024, .004), (.024, .040), (.018, .048), (0, .048)], 30, "anoblue", "x").move([2.800, .118, .470]))
    hd.add(tube([[2.848, .118, .470], [2.960, .112, .470]], .0030, 10, "steel"), rodend([2.968, .1115, .470], [0, 1, 0], [-1, 0, 0], .0060, .016), wire([[2.80, .118, .470], [2.77, .12, .478], [2.70, .118, .470], [2.66, .117, .456]], .0024))
    return m, hd


def headers():
    """Three tubes a side of equal length into a merge collector, then a crossover to the turbine."""
    m, hd = Mesh(), Mesh()
    hp = lambda n, a, b: np.linspace(a, b, n)
    for s in (1, -1):
        out = []
        for k, x in enumerate(CX_):
            p0 = A([x, s * .2130, .2915])
            d = A([0, s * .707, -.707])
            q = crspline([p0, p0 + d * .040, [x + .030, s * (.290 - .004 * k), .222 + .010 * k], [x + .105, s * (.300 - .014 * k), .205 + .022 * k], [2.795 - .004 * k, s * (.262 - .012 * k), .232 + .020 * (k - 1)], [2.852, s * (.212 + .012 * (k - 1)), .268 + .020 * (k - 1)]], 46)
            g = tube(q, .0208, 24, "steel", caps=False)
            L = np.repeat(np.linspace(0, 1, 46), 24)
            g.heat(np.resize(.66 - .36 * L + .09 * np.sin(L * 19 + 2 * k), len(g.v)))
            m.add(g)
            t = frames(q)[0]
            hd.add(weld_ring(p0 + d * .004, d, .0218, seed=k), weld_ring(q[16], t[16], .0212, seed=k + 5), weld_ring(q[30], t[30], .0212, seed=k + 9))
            out.append(q[-1])
        c = A(out).mean(0)
        e = A([2.905, s * .140, .318])
        d = U_(e - c)
        # merge collector: three-lobed inlet blending to round
        rows = []
        u, v, _ = basis(d)
        th = np.linspace(0, 2 * np.pi, 54, endpoint=False)
        for t in np.linspace(0, 1, 16):
            lob = .0385 + .0065 * np.cos(3 * (th - np.pi / 2)) * (1 - smoothstep(0, .8, t))
            r = lob * (1 - .22 * smoothstep(0, 1, t))
            rows.append(c + (e - c) * t + np.outer(np.cos(th) * r, u) + np.outer(np.sin(th) * r, v))
        g = grid(A(rows), "steel", closed=True)
        g.add(cap(rows[0], "steel"))
        m.add(outward(g).heat(.40))
        pth = crspline([e, e + d * .020, [2.945, s * .098, .345], [2.962, s * .072, .372], [2.966, s * .060, .392]], 24)
        m.add(tube(pth, hp(24, .0305, .0270), 26, "steel", caps=False).heat(.34))
        hd.add(weld_ring(e, d, .0312, seed=11), vband(pth[8], pth[9] - pth[7], .0300, "steel", .012, .8), weld_ring(c, d, .0400, n=120, seed=12))
        # ribbed heat shield over the primaries, on stand-offs
        n = 16
        R = []
        for x in np.linspace(2.350, 2.672, 45):
            y = np.linspace(0, 1, n)
            bow = .0016 * np.cos((x - 2.35) * 2 * np.pi / .024)
            P = np.column_stack([np.full(n, x), s * (.268 + .068 * np.sin(y * np.pi * .62)), .300 - .115 * y])
            P[:, 1] += s * bow
            R.append(P)
        R = A(R)
        from .gear import shell
        m.add(outward(shell(R, R - [0, s * .0009, 0], "silver")))
        for i in (2, 22, 42):
            for j in (1, 14):
                hd.add(screw(R[i, j] + [0, s * .001, 0], [0, s, .2], .0036, "hex", "steel"), tube([R[i, j], R[i, j] - [0, s * .018, 0]], .0030, 8, "steel"))
        # probe bosses
        q = pth[15]
        hd.add(put(rev([(0, 0), (.0090, 0), (.0090, .008), (.0066, .010), (.0066, .030), (.0050, .034), (0, .034)], 6, "metal"), q + [0, s * .026, .008], [.2, s, .4]), wire([q + [.004, s * .058, .022], q + [-.02, s * .080, .050], q + [-.10, s * .085, .085], q + [-.20, s * .060, .115]], .0022, 20, "orange"))
    return m, hd


def motor():
    m, hd = Mesh(), Mesh()
    c = A([2.085, .115, .150])
    m.add(rev([(0, 0), (.040, 0), (.056, .004), (.066, .012), (.0675, .024), (.0675, .138), (.066, .150), (.056, .158), (0, .160)], 60, "alloy", "x").move(c))
    for x in (.026, .134):
        m.add(rev([(.0675, -.006), (.0745, -.005), (.0745, .005), (.0675, .006)], 60, "alloy", "x").move(c + [x, 0, 0]))
    for k in range(40):  # cooling jacket ribs
        t = 2 * np.pi * k / 40
        m.add(box([.080, 0, .0685], [.092, .0022, .0050], "alloy", .0006).rot("x", t).move(c))
    for k in range(10):
        t = 2 * np.pi * k / 10
        for x, d in ((-.0, -1), (.160, 1)):
            hd.add(screw(c + [x + (.0052 if d < 0 else -.0055), np.cos(t) * .0555, np.sin(t) * .0555], [d, 0, 0], .0030, "cap", "metal"))
        hd.add(screw(c + [.031, np.cos(t) * .0712, np.sin(t) * .0712], [1, 0, 0], .0022, "cap", "metal"))
    # step-down gear case and drive shaft into the engine
    f = roundoutline([(-.030, .085), (.060, .072), (.150, .085), (.178, .150), (.150, .212), (.060, .236), (-.040, .232), (-.060, .160)], .035, 7, .03)
    m.add(plate(f, .042, lambda ab, t: np.column_stack([2.268 + t, ab]), "magnesium", .05, .005))
    for q in f[::4]:
        p = q * .93 + A([.060, .155]) * .07
        hd.add(screw([2.2468, p[0], p[1]], [-1, 0, 0], .0030, "cap", "metal"))
    # three-phase terminals in high-voltage orange, resolver plug and coolant unions
    m.add(box(c + [.040, 0, .0800], [.062, .062, .024], "alloy", .005))
    for i in (-1, 0, 1):
        p = c + [.016, .019 * i, .083]
        hd.add(fitting(p, [-1, 0, 0], .0068, "orange"), tube(crspline([p + [-.010, 0, 0], p + [-.034, -.010, .004], p + [-.030, -.070, .012 + .006 * i], [2.085, -.045 + .02 * i, .243], [2.112, -.078 + .020 * i, .246]], 30), .0072, 14, "cable"))
    hd.add(label(c + [.044, 0, .0922], [0, 0, 1], .030, .022, "yellow", [1, 0, 0]), connector(c + [.140, .046, .052], [0, .7, .7], .0068, "black", "anoblue"), fitting(c + [.060, .062, -.028], [0, .9, -.35], .0080, "anoblue"), fitting(c + [.120, .062, -.028], [0, .9, -.35], .0080, "anored"))
    for k in range(4):
        hd.add(screw(c + [.040 + .026 * (1 if k % 2 else -1), .026 * (1 if k > 1 else -1), .0922], [0, 0, 1], .0024, "torx", "metal"))
    return m, hd


def store():
    """Battery case, power electronics and the fuel cell above them."""
    m, hd = Mesh(), Mesh()
    m.add(box([1.905, 0, .180], [.310, .400, .196], "carbon", .012), box([1.905, 0, .2835], [.318, .408, .0120], "alloy", .003), box([1.905, 0, .2925], [.290, .380, .0070], "carbon", .002))
    for s in (1, -1):
        for x in np.linspace(1.765, 2.045, 9):
            hd.add(screw([x, s * .1975, .2895], [0, 0, 1], .0032, "cap", "metal"))
        for z in (.12, .18, .24):
            m.add(box([1.905, s * .2015, z], [.290, .0040, .010], "carbon", .001))
        for x in (1.80, 2.01):
            hd.add(clevis([x, s * .214, .105], [1, 0, 0], [0, -s, 0], .0085, .018, .012, .0036))
    for x in np.linspace(1.80, 2.01, 5):
        for y in (-.145, .145):
            hd.add(screw([x, y, .2962], [0, 0, 1], .0026, "torx", "metal"))
    hd.add(label([1.905, .09, .2963], [0, 0, 1], .10, .060, "yellow", [1, 0, 0]), label([1.905, -.06, .2963], [0, 0, 1], .16, .040, "label", [1, 0, 0]))
    # manual service disconnect, main contactor plugs, coolant unions, vent
    m.add(box([2.066, .085, .200], [.016, .075, .058], "orange", .005))
    hd.add(box([2.077, .085, .200], [.010, .050, .016], "orange", .004), screw([2.0745, .112, .220], [1, 0, 0], .0030, "cap", "metal"), screw([2.0745, .058, .220], [1, 0, 0], .0030, "cap", "metal"))
    for i, y in enumerate((-.150, -.105, -.060)):
        hd.add(connector([2.060, y, .235], [1, 0, 0], .0100, "orange", "orange", .034))
    for y, c in ((.160, "anoblue"), (.185, "anored")):
        hd.add(fitting([2.060, y, .110], [1, 0, 0], .0080, c))
    # fuel cell: rubberised bladder in its fabric cover with straps, filler neck and collector
    rows = []
    for x in np.linspace(1.765, 2.205, 34):
        t = (x - 1.985) / .220
        k = max(1 - abs(t) ** 9, .02) ** .5
        o = roundoutline([(-.225, .312), (.225, .312), (.205, .500), (.120, .592), (-.120, .592), (-.205, .500)], .045, 7, .05)
        c = A([0, .45])
        w = 1 + .006 * np.sin(np.arange(len(o)) * .55 + x * 40) * np.sin(x * 23)
        rows.append(np.column_stack([np.full(len(o), x), c + (o - c) * [k, k] * w[:, None]]))
    g = grid(A(rows), "pad", closed=True)
    m.add(outward(g.add(cap(rows[0], "pad"), cap(rows[-1], "pad", flip=True))))
    for i in (9, 24):
        P = rows[i]
        d = A([.014, 0, 0])
        c = A([rows[i][0, 0], 0, .45])
        L = lambda off, f: np.vstack([(c + (P - c) * f) + off, (c + (P - c) * f)[:1] + off])
        m.add(outward(grid(np.stack([L(-d, 1.004), L(-d, 1.012), L(d, 1.012), L(d, 1.004)]), "strap")))
        hd.add(box([P[0, 0], 0, .5985], [.034, .040, .006], "metal", .0015))
    m.add(rev([(0, 0), (.056, 0), (.056, .008), (.046, .012), (.046, .020), (.036, .024), (0, .024)], 44, "titanium").rot("x", np.pi / 2).move([1.90, .070, .594]))
    for i in range(12):
        a = 2 * np.pi * i / 12
        hd.add(screw([1.90 + np.cos(a) * .0510, .070 + np.sin(a) * .0510, .602], [0, 0, 1], .0026, "cap", "metal"))
    hd.add(hose([[2.06, -.05, .602], [2.10, -.055, .625], [2.20, -.050, .600], [2.28, .010, .500], [2.33, .066, .430]], .0070, 34, "braid", "anoblue"), connector([2.03, .095, .600], [0, 0, 1], .0085, "black", "gold"))
    return m, hd


def electronics():
    m, hd = Mesh(), Mesh()
    m.add(box([2.115, -.115, .160], [.088, .170, .150], "alloy", .007), box([2.115, -.115, .2380], [.092, .174, .0060], "alloy", .0014))
    for k in range(17):
        m.add(box([2.0755 + .0049 * k, -.115, .2470], [.0014, .150, .0130], "alloy", .0003))
    for s in (1, -1):
        for x in (2.078, 2.152):
            hd.add(screw([x, -.115 + s * .080, .2412], [0, 0, 1], .0028, "cap", "metal"))
    for i, (y, z, c) in enumerate(((-.175, .195, "anored"), (-.145, .195, "anoblue"), (-.115, .195, "gold"), (-.085, .195, "anoblue"), (-.160, .150, "gold"), (-.100, .150, "anored"))):
        hd.add(connector([2.159, y, z], [1, 0, 0], .0085 if i < 4 else .0110, "black", c))
        hd.add(bundle([[2.185, y, z], [2.205, y, z + .010], [2.222, y + .02, z + .06], [2.215, y + .05, .330], [2.20, y * .3, .420]], .0015, 4, .0030, 24, seed=i))
    hd.add(label([2.1592, -.115, .115], [1, 0, 0], .090, .030, "label", [0, 0, 1]), label([2.1592, -.180, .115], [1, 0, 0], .024, .024, "yellow", [0, 0, 1]))
    # separate control box on rubber mounts
    m.add(box([2.02, .165, .262], [.110, .060, .032], "alloy", .004))
    for k in range(9):
        m.add(box([1.978 + .0105 * k, .165, .2800], [.0024, .050, .0060], "alloy", .0005))
    for dx in (-.048, .048):
        hd.add(tube([[2.02 + dx, .200, .246], [2.02 + dx, .200, .262]], .0060, 14, "rubber"), screw([2.02 + dx, .200, .262], [0, 0, 1], .0030, "cap", "metal"))
    return m, hd


def radiators():
    at = [1.77, .43, .382]
    m, hd = Mesh(), Mesh()
    g, k = Mesh(), Mesh()
    g.add(box([0, 0, 0], [.420, .044, .204], "core", .002))
    nt = 17
    for sd in (-1, 1):
        for i in range(nt):  # flat tubes, then folded fins between them
            z = -.096 + .012 * i
            g.add(box([0, sd * .0215, z], [.418, .0050, .0024], "alloy", .0008))
        for i in range(nt - 1):
            z = -.096 + .012 * i + .006
            n = 106
            x = np.linspace(-.207, .207, n)
            zz = z + .0046 * np.where(np.arange(n) % 2, 1, -1)
            r = grid(np.stack([np.column_stack([x, np.full(n, sd * .0232), zz]), np.column_stack([x, np.full(n, sd * .0205), zz])]), "metal")
            k.add(r, r.copy().flip())
    for e in (-.224, .224):  # end tanks with weld beads and unions
        P = [[e, 0, -.108], [e, 0, -.104], [e, 0, .104], [e, 0, .108]]
        g.add(tube(P, [.024, .0285, .0285, .024], 26, "alloy"))
        for sd in (-1, 1):
            k.add(seam_bead(np.linspace([e - np.sign(e) * .016, sd * .0225, -.100], [e - np.sign(e) * .016, sd * .0225, .100], 90), .0013, "metal"))
        for z in (-.112, .112):
            k.add(put(rev([(0, 0), (.0120, 0), (.0120, .008), (.0090, .010), (0, .010)], 6, "titanium"), [e, 0, z * .97], [0, 0, np.sign(z)]))
    for z in (-.106, .106):
        g.add(box([0, 0, z], [.424, .050, .0035], "alloy", .001))
        for x in (-.16, 0, .16):
            k.add(rev([(.0040, 0), (.0100, 0), (.0100, .006), (.0040, .006)], 18, "rubber").rot("x", np.pi / 2 * np.sign(z)).move([x, 0, z]), screw([x, 0, z * 1.055], [0, 0, np.sign(z)], .0032, "cap", "titanium"))
    k.add(label([.224, .0290, .02], [0, 1, 0], .030, .060, "label", [0, 0, 1]))
    for q in (g, k):
        q.v[:] = q.v * [.9, 1, .9]
        q.rot("x", RAD(20)).rot("z", RAD(15)).move(at)  # clears the undercut of all eleven sidepods
    port = lambda x, z: list(Mesh(A([[x, 0, z]]) * [.9, 1, .9], np.zeros((0, 4), int)).rot("x", RAD(20)).rot("z", RAD(15)).move(at).v[0])
    # silicone hoses on beaded pipes
    for P, r in (([port(.224, .118), [2.01, .470, .500], [2.08, .355, .430], [2.20, .262, .420], [2.33, .232, .418]], .0190), ([port(-.224, -.118), [1.62, .345, .225], [1.80, .286, .160], [2.10, .240, .140], [2.300, .150, .145]], .0190)):
        c = crspline(P, 44)
        t = frames(c)[0]
        g.add(tube(c[:14], r + .0024, 22, "blue"), tube(c[10:34], r, 22, "alloy"), tube(c[30:], r + .0024, 22, "blue"))
        for i in (1, 12, 32, 42):
            k.add(hoseclamp(c[i], t[i], r + .0026, .009, 1.1))
    # charge air cooler: bar and plate core with cast end tanks
    c = A([1.91, .48, .226])
    g.add(box(c, [.200, .150, .096], "core", .003))
    for i in range(11):
        z = c[2] - .045 + .009 * i
        g.add(box([c[0], c[1], z], [.206, .156, .0022], "alloy", .0005))
        for j in range(24):
            k.add(box([c[0] - .096 + .0083 * j, c[1] + .0752, z + .0045], [.0009, .0040, .0066], "metal", .0001))
    for sd in (1, -1):
        P = [[c[0] + sd * .100, c[1] - .055, c[2]], [c[0] + sd * .118, c[1] - .050, c[2]], [c[0] + sd * .122, c[1] + .050, c[2]], [c[0] + sd * .100, c[1] + .055, c[2]]]
        g.add(box([c[0] + sd * .112, c[1], c[2]], [.024, .158, .102], "alloy", .010))
        k.add(seam_bead(np.linspace([c[0] + sd * .1005, c[1] - .076, c[2] + .0505], [c[0] + sd * .1005, c[1] + .076, c[2] + .0505], 80), .0014, "metal"))
    g.add(tube(crspline([[2.022, .470, .243], [2.07, .450, .275], [2.18, .350, .350], [2.40, .205, .500], [2.54, .118, .505], [2.60, .066, .494]], 40), .0225, 24, "carbon"))
    k.add(hoseclamp([2.046, .462, .256], [.6, -.25, .4], .0250, .010, .5))
    m.add(g, g.mirror())
    hd.add(k, k.mirror())
    return m, hd


def powerunit():
    return dict(ice=engine(), turbo=turbo(), exhaust=headers(), mguk=motor(), battery=store(), control=electronics(), radiators=radiators())
