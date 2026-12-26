"""Wheels, brakes and front suspension. Wheel parts are in hub coordinates: +Y outboard, axle on Y, X rearward, Z up."""
from .parts import *
from .body import CELL_W, XA
from .rear import legs, ball

RFT, RRT = .3525, .3550
# One 18 inch rim is standard; what teams choose is the design inside it. All of them are black, with a deep closed dish between the
# tyre and the middle; the pattern of the spokes, or a closed cover, sits inside a radius of 16.5 cm. Read off side-on photographs.
SETS = dict(twin=("twin", "ten"), broad=("broad", "broad"), six=("six", "six"), five=("five", "slot"), ten=("ten", "ten"), cover=("cover", "cover"), disc=("cover", "six"))
STYLES = tuple(SETS)
WHEEL_OF = dict(ferrari="twin", mercedes="broad", mclaren="six", redbull="five", aston="cover", alpine="disc", williams="disc", haas="twin", racingbulls="cover", audi="ten", cadillac="disc")
RS = .1660  # where the dish ends and the spokes begin
pol = lambda r, a, y: A([r * np.cos(a), y, r * np.sin(a)])


def tyre(R, w, bead=.236):
    """Slick with moulded ribs at the rim, a bulged sidewall and a crowned tread."""
    h = w / 2
    b = h + .013
    side = [(bead, h - .012), (bead + .006, h - .004), (bead + .0125, h - .0005), (bead + .0135, h + .0022), (bead + .0165, h + .0030), (bead + .0178, h + .0012), (bead + .024, h + .0050), (bead + .0262, h + .0072)]
    wall = [(bead + .035, h + .0100), (bead + .046, h + .0121), (bead + .057, b), (bead + .068, b + .0012), (bead + .078, b + .0004), (R - .034, h + .0066), (R - .0262, h + .0030)]
    sh = [(R - .0250, h + .0036), (R - .0236, h + .0022), (R - .0165, h - .0050), (R - .0100, h - .0130), (R - .0052, h - .0230), (R - .0024, h - .0360)]
    tr = [(R - .0014 * (1 - k / 5) ** 2, (h - .050) * (1 - k / 5)) for k in range(0, 6)]
    half = side + wall + sh + tr
    full = half + [(r, -a) for r, a in half[-2::-1]]
    m = revolve(full, 128, "rubber")
    n = len(full) - 1
    col = np.tile(np.arange(n), 128)
    lo, hi = len(side) - 1, len(side) + len(wall) - 1
    m.m[(col >= lo) & (col < hi)] = "sidewall"
    m.m[(col >= n - hi) & (col < n - lo)] = "sidewall"
    f = m.f
    v = m.v
    nn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    k = v[f[:, :3]].mean(1)
    r = np.hypot(k[:, 0], k[:, 2])
    s = r > r.max() * .985
    return m if (nn[s] * k[s] * [1, 0, 1]).sum() > 0 else m.flip()


def _spoke(path, wd, dp, pk, mat="magnesium"):
    """Milled spoke along (r, angle, face height) stations with a relieved pocket in its face."""
    rows = []
    for (r, a, y), w, d, p in zip(path, wd, dp, pk):
        er, et = A([np.cos(a), 0, np.sin(a)]), A([-np.sin(a), 0, np.cos(a)])
        q = [(0, -p), (w * .52, -p), (w * .62, -p * .15), (w * .90, 0), (w, -.0016), (w * .92, -d * .45), (w * .46, -d), (0, -d)]
        q = A(q)
        full = np.vstack([q, (q * [-1, 1])[-2:0:-1]])
        rows.append(er * r + full[:, :1] * et + (y + full[:, 1:]) * A([0, 1.0, 0]))
    g = grid(A(rows), mat, closed=True)
    g.add(cap(rows[0], mat), cap(rows[-1], mat))
    return outward(g)


def dish_y(r, h, front=True):
    """Height of the face of the dish at radius r."""
    k = 1.0 if front else 1.55
    return h - np.interp(r, [.150, RS, .180, .195, .210, .224, .2335], [.0475 * k, .0445 * k, .0405 * k, .0365 * k, .0320 * k, .0262 * k, .0195])


def rim(w, style="ten", dish=.055, front=True):
    m, hd = Mesh(), Mesh()
    h = w / 2
    ho = h - dish
    prof = [(.2475, h - .0045), (.2475, h - .0095), (.2445, h - .0120), (.2405, h - .0128), (.2350, h - .0165), (.2305, h - .026), (.2292, h - .046), (.2215, h - .070), (.2198, h - .090), (.2190, 0), (.2205, -h + .060), (.2290, -h + .034), (.2318, -h + .0185), (.2400, -h + .0128), (.2445, -h + .0118), (.2475, -h + .0095), (.2475, -h + .0045), (.2452, -h + .0020), (.2362, -h + .0022), (.2288, -h + .012), (.2170, -h + .040), (.2120, -h + .066), (.2110, 0), (.2122, h - .094), (.2150, h - .072), (.2222, h - .048), (.2240, h - .029), (.2302, h - .0150), (.2375, h - .0052), (.2440, h - .0028), (.2475, h - .0045)]
    m.add(outward(revolve(prof, 112, "plastic")))
    Y = lambda r: float(dish_y(r, h, front))
    # the closed dish; its face carries the painted ring of the team
    rr = [.2335, .229, .224, .217, .210, .2025, .195, .1875, .180, .173, RS + .0015]
    face_ = [(r, Y(r)) for r in rr] + [(RS, Y(RS) - .0010), (RS, Y(RS) - .0075)]
    back = [(r, Y(r) - .0085) for r in rr[::-1]]
    m.add(outward(revolve(face_ + back + face_[:1], 128, "rimtint")))
    # hub centre with a gold drive ring on the inboard face
    m.add(rev([(.026, ho + .002), (.040, ho + .004), (.049, ho + .001), (.0555, ho - .008), (.0590, ho - .024), (.0590, ho - .036), (.0560, ho - .040), (.026, ho - .040), (.026, ho + .002)], 56, "plastic"))
    m.add(rev([(.030, ho - .0402), (.0585, ho - .0402), (.0585, ho - .0438), (.056, ho - .0452), (.030, ho - .0452), (.030, ho - .0402)], 56, "gold"))
    for i in range(10):
        a = 2 * np.pi * (i + .5) / 10
        if i % 2:
            hd.add(screw(pol(.0475, a, ho - .0452), [0, -1, 0], .0030, "csk", "metal"))
        else:
            hd.add(put(rev([(0, .0002), (.0052, .0002), (.0050, -.0030), (0, -.0030)], 14, "black"), pol(.0445, a, ho - .0453), [0, -1, 0]))
    # collar round the nut; its face takes the coloured ring some teams paint there
    m.add(outward(rev([(.0525, ho - .0015), (.0525, ho + .0022), (.0535, ho + .0033), (.0655, ho + .0036), (.0668, ho + .0024), (.0668, ho - .0015), (.0525, ho - .0015)], 72, "rimtint")))
    T = np.linspace(0, 1, 18)
    end = RS + .0045
    yo = Y(RS) - .0022
    face = lambda t: ho - .001 + (yo - ho) * smoothstep(-.10, 1.05, t) - .004 * np.sin(np.pi * t)
    def add(th, fan=0., sw=0., w0=.0105, w1=.0085, d0=.030, d1=.015, root=.047, pocket=.0042, n=T, flare=.008):
        r = root + (end - root) * n
        a = th + fan * smoothstep(.12, 1.0, n) + sw * n ** 1.15
        wd = w0 + (w1 - w0) * smoothstep(0, .8, n) + flare * smoothstep(.80, 1.0, n) ** 1.5 + flare * .5 * (1 - smoothstep(0, .12, n))
        dp = d0 + (d1 - d0) * smoothstep(0, .85, n)
        pk = .0003 + pocket * smoothstep(.10, .22, n) * (1 - smoothstep(.80, .92, n))
        m.add(_spoke(np.column_stack([r, a, face(n)]), wd, dp, pk, "plastic"))
    kind = SETS[style][0 if front else 1]
    if kind == "ten":
        for i in range(10):
            add(2 * np.pi * i / 10, w0=.0105, w1=.0088, pocket=.0050)
    elif kind == "twin":  # ten spokes that fork half way out
        for i in range(10):
            for d in (-1, 1):
                add(2 * np.pi * i / 10 + d * .030, d * .048, w0=.0056, w1=.0056, pocket=.0024, flare=.005)
    elif kind == "broad":
        for i in range(8):
            add(2 * np.pi * i / 8, w0=.0150, w1=.0185, pocket=.0062, flare=.004)
    elif kind == "six":
        for i in range(6):
            add(2 * np.pi * i / 6, w0=.0130, w1=.0165, pocket=.0060, flare=.010)
    elif kind == "five":
        for i in range(5):
            for d in (-1, 1):
                add(2 * np.pi * i / 5 + d * .170, d * -.030, w0=.0088, w1=.0092, pocket=.0036)
    elif kind == "slot":  # closed cover with eight long slots
        nr, na = 12, 15
        R = np.linspace(.056, end, nr)
        for i in range(8):
            a0, a1 = 2 * np.pi * i / 8, 2 * np.pi * (i + 1) / 8
            top = []
            for r in R:
                t = (r - .056) / (end - .056)
                g = .0068 * smoothstep(0, .10, t) * (1 - smoothstep(.90, 1.0, t)) + .0002
                aa = np.linspace(a0 + g / r, a1 - g / r, na)
                y = float(face((r - .047) / (end - .047)))
                top.append(np.column_stack([r * np.cos(aa), np.full(na, y) - .0016 * (np.abs(np.linspace(-1, 1, na)) ** 6), r * np.sin(aa)]))
            top = A(top)
            from .gear import shell
            m.add(outward(shell(top, top - [0, .0050, 0], "rimtint")))
    else:  # closed cover, lightly domed, held by a ring of screws
        R = np.linspace(.044, end, 14)
        q = [(r, float(face((r - .047) / (end - .047))) + .0035 * np.sin(np.pi * (r - .044) / (end - .044))) for r in R]
        m.add(outward(revolve(q + [(r, y - .0040) for r, y in q[::-1]] + q[:1], 128, "rimtint")))
        for i in range(8):
            a = 2 * np.pi * (i + .5) / 8
            hd.add(screw(pol(.158, a, float(np.interp(.158, [k_[0] for k_ in q], [k_[1] for k_ in q])) + .0004), [0, 1, 0], .0026, "csk", "fastener" if False else "metal"))
    # valve, pressure sensor, balance weights, barcode
    hd.add(tube([pol(.2190, 1.72, Y(.219) - .003), pol(.2120, 1.72, Y(.212) + .014)], [.0040, .0036], 12, "metal"), tube([pol(.2126, 1.72, Y(.212) + .012), pol(.2085, 1.72, Y(.212) + .021)], [.0044, .0040], 6, "black"), rev([(.0041, 0), (.0068, 0), (.0068, .003), (.0041, .003)], 6, "metal").move(pol(.2180, 1.72, Y(.218))))
    hd.add(put(box([0, .004, 0], [.030, .009, .016], "black", .003), pol(.2120, 1.30, 0), -pol(1, 1.30, 0)))
    for a in (.50, .575, .65, 2.94, 3.015):
        hd.add(put(box([0, .0018, 0], [.0135, .0036, .018], "metal", .0010), pol(.2145, a, h - .076), -pol(1, a, 0)))
    hd.add(put(box([0, .0003, 0], [.040, .0006, .016], "label"), pol(.2112, 4.0, -.02), -pol(1, 4.0, 0)))
    # wheel nut: scalloped drive, retention ring, axle nose
    k = 72
    th = np.arange(k) / k * 2 * np.pi
    sc = lambda r, d: r + d * np.clip(np.cos(th * 6) * 2.2, -1, 1)
    R = []
    for y, r, d in ((ho - .002, .0405, 0), (ho + .0050, .0405, 0), (ho + .0062, .0390, 0), (ho + .0066, .0318, .0022), (ho + .0205, .0305, .0022), (ho + .0235, .0282, .0016), (ho + .0238, .0215, 0), (ho + .0120, .0205, 0)):
        rr = sc(r, d)
        R.append(np.column_stack([np.cos(th) * rr, np.full(k, y), np.sin(th) * rr]))
    m.add(outward(grid(A(R), "band", closed=True)))
    m.add(rev([(.0202, ho + .010), (.0202, ho + .026), (.0186, ho + .0300), (.0160, ho + .0325), (.0110, ho + .0332), (.0102, ho + .0290), (0, ho + .0290)], 36, "titanium"))
    for i in range(3):
        a = 2 * np.pi * i / 3 + .4
        hd.add(put(box([0, 0, 0], [.0072, .0100, .0046], "gold", .0012), pol(.0202, a, ho + .0275), pol(1, a, 0), up=[0, 1, 0]))
    for i in range(6):
        hd.add(rev([(0, .0001), (.0023, .0001), (0, .00012)], 10, "black").move(pol(.0350, 2 * np.pi * (i + .5) / 6, ho + .0066)))
    hd.add(rev([(.0405, ho + .0012), (.0425, ho + .0012), (.0425, ho + .0036), (.0405, ho + .0036), (.0405, ho + .0012)], 48, "steel"))
    return m, hd


def wheel_mesh(front=True, style="ten"):
    R, w = (RFT, .280) if front else (RRT, .375)
    r, hd = rim(w + .02, style, .060 if front else .095, front)
    return tyre(R, w), r, hd


def brakes(front=True):
    r = .1650 if front else .1400
    yo = .008 if front else .018
    ho = .150 - .060 if front else .1975 - .095
    disc, dhd, cal, chd, up, uhd, drum, dr2 = (Mesh() for _ in range(8))
    # disc: carbon ring with rows of radial cooling holes, worn faces, chamfered edges
    disc.add(rev([(.0820, yo + .0155), (r - .0012, yo + .0155), (r, yo + .0143), (r, yo - .0143), (r - .0012, yo - .0155), (.0820, yo - .0155), (.0820, yo + .0155)], 120, "disc"))
    c = np.linspace(0, 2 * np.pi, 9)[:-1]
    for k in range(4):
        n = 84
        a = 2 * np.pi * (np.arange(n) + .5 * (k % 2)) / n
        y = yo - .0105 + .0070 * k
        V = []
        for t in a:
            er, et = A([np.cos(t), 0, np.sin(t)]), A([-np.sin(t), 0, np.cos(t)])
            V.append(np.vstack([er * (r + .00025) + .0027 * (np.cos(c)[:, None] * et + np.sin(c)[:, None] * A([0, 1.0, 0])) + [0, y, 0], [er * (r + .00025) + [0, y, 0]]]))
        V = A(V)
        f = A([[i * 9 + (j + 1) % 8, i * 9 + j, i * 9 + 8, -1] for i in range(n) for j in range(8)])
        dhd.add(Mesh(V.reshape(-1, 3), f, None, "black"))
    # titanium bell with drive bobbins and lightening holes
    disc.add(rev([(.034, yo + .024), (.060, yo + .022), (.076, yo + .013), (.0835, yo + .012), (.0835, yo - .012), (.0740, yo - .012), (.0660, yo - .002), (.034, yo + .012), (.034, yo + .024)], 72, "titanium"))
    for i in range(12):
        t = 2 * np.pi * i / 12
        dhd.add(rev([(0, -.0165), (.0060, -.0165), (.0060, .0165), (.0046, .0180), (0, .0180)], 14, "gold").move(pol(.0800, t, yo)), screw(pol(.0800, t, yo + .0180), [0, 1, 0], .0028, "torx", "metal"))
        q = pol(.0560, t + .26, yo + .0226)
        dhd.add(rev([(0, .0001), (.0066, .0001), (.0066, .0004), (0, .0004)], 14, "black").rot("z", 0).move(q))
    # caliper: one-piece body bridging the disc, ribs and windows, three pistons a side
    a0, a1 = (RAD(134), RAD(228)) if front else (RAD(-128), RAD(-42))
    n = 61
    T = np.linspace(0, 1, n)
    rows = []
    for t in T:
        a = a0 + (a1 - a0) * t
        e = np.clip(min(t, 1 - t) / .06, 0, 1) ** .5
        pis = max(np.exp(-((t - k) / .085) ** 2) for k in (.20, .50, .80))
        rib = max(np.exp(-((t - k) / .035) ** 4) for k in (.02, .35, .65, .98))
        ri, ro = r - .050 + .004 * (1 - pis), r + .0085 + .0125 * rib * e
        yi, yw = .0185, .0385 + .0085 * pis * e + .002 * rib
        rb = r + .0045
        q = [(ri, -yw + .005), (ri + .005, -yw), (rb - .006, -yw), (ro - .001, -yw * .80), (ro, -yw * .66), (ro, yw * .66), (ro - .001, yw * .80), (rb - .006, yw), (ri + .005, yw), (ri, yw - .005), (ri, yi), (rb, yi), (rb, -yi), (ri, -yi)]
        rows.append(A([pol(rr, a, yo + yy) for rr, yy in q]))
    g = grid(A(rows), "caliper", closed=True)
    def cap14(R):
        i = Mesh(R, [[0, 1, 2, 13], [2, 3, 12, 13], [3, 4, 5, 12], [5, 6, 11, 12], [6, 7, 11, -1], [7, 8, 9, 10], [7, 10, 11, -1]], None, "caliper")
        return i
    g.add(cap14(rows[0]), cap14(rows[-1]))
    cal.add(outward(g))
    for t in (.20, .50, .80):
        a = a0 + (a1 - a0) * t
        for s in (-1, 1):
            c_ = pol(r - .024, a, yo + s * .0462)
            chd.add(put(rev([(0, -.001), (.0185, -.001), (.0185, .0018), (.0168, .0032), (.0100, .0034), (.0092, .0012), (0, .0012)], 28, "titanium"), c_, [0, s, 0]))
            for j in range(5):
                b = 2 * np.pi * j / 5
                chd.add(screw(c_ + [np.cos(b) * .0135, s * .0033, np.sin(b) * .0135], [0, s, 0], .0014, "torx", "metal"))
        for s in (-1, 1):  # cooling pins standing on the pad backs, seen through the bridge
            for j in range(7):
                b = a + (j - 3) * .030
                chd.add(tube([pol(r - .010, b, yo + s * .0170), pol(r + .012, b, yo + s * .0170)], .0013, 6, "metal"))
    for t in (.045, .955):
        a = a0 + (a1 - a0) * t
        for s in (-1, 1):
            chd.add(screw(pol(r - .022, a, yo + s * .0400), [0, s, 0], .0052, "hex", "titanium"))
        chd.add(tube([pol(r + .018, a + .02, yo - .020), pol(r + .034, a + .02, yo - .020)], .0032, 10, "metal"), tube([pol(r + .031, a + .02, yo - .020), pol(r + .038, a + .02, yo - .020)], .0042, 10, "black"))
    am = (a0 + a1) / 2
    chd.add(tube(bez([pol(r - .020, a1 - .10, yo - .046), pol(r + .020, a1, yo - .060), pol(r + .026, a1 + .10, yo), pol(r + .020, a1, yo + .056), pol(r - .020, a1 - .10, yo + .046)], 26), .0022, 8, "steel"))
    chd.add(hose([pol(r - .030, am, yo - .047), pol(r - .055, am, yo - .080), pol(.090, am - .5, -.130), pol(.060, am - .9, -.175)], .0042, 26, "braid", "anored"))
    # upright: machined body with webbed arms, bearing housing, axle and drive ring
    up.add(rev([(.030, .036), (.052, .034), (.060, .026), (.064, -.010), (.066, -.030), (.066, -.070), (.058, -.090), (.044, -.100), (0, -.100), (0, -.092)], 48, "alloy"))
    zt, zb = (.132, -.132) if front else (.145, -.145)
    for z0, z1, w0, w1 in ((.040, zt, .070, .040), (-.040, zb, .070, .044)):
        up.add(plate(roundoutline([(-w0 / 2, z0), (w0 / 2, z0), (w1 / 2, z1), (-w1 / 2, z1)], .010, 5), .040, lambda ab, t: np.column_stack([ab[:, 0], -.062 + t - .05 * np.abs(ab[:, 1]) * .4, ab[:, 1]]), "alloy", .2, .004))
        for s in (-1, 1):
            up.add(plate(roundoutline([(s * w0 * .20 - .006, z0 + np.sign(z0) * .012), (s * w0 * .20 + .006, z0 + np.sign(z0) * .012), (s * w1 * .22 + .005, z1 - np.sign(z0) * .014), (s * w1 * .22 - .005, z1 - np.sign(z0) * .014)], .003, 3), .046, lambda ab, t: np.column_stack([ab[:, 0], -.062 + t - .05 * np.abs(ab[:, 1]) * .4, ab[:, 1]]), "black", .3, .0006))
        for s in (-1, 1):
            uhd.add(screw([s * w1 * .30, -.0835 - .02 * abs(z1), z1 - np.sign(z0) * .008], [0, -1, 0], .0036, "hex", "titanium"))
    up.add(box([.075 if not front else -.075, -.072, -.012], [.090, .026, .036], "alloy", .006))
    up.add(rev([(0, .030), (.0285, .030), (.0285, .058), (.0250, .064), (.0195, .066), (.0195, ho + .012), (0, ho + .012)], 40, "bronze"))
    up.add(rev([(.024, .046), (.0560, .046), (.0560, .0520), (.0535, .0535), (.024, .0535), (.024, .046)], 56, "titanium"))
    for i in range(22):
        a = 2 * np.pi * i / 22
        uhd.add(rev([(0, .0002), (.0050, .0002), (.0048, -.002), (0, -.002)], 12, "black").move(pol(.0470, a, .0536)))
    for i in range(12):
        a = 2 * np.pi * i / 12
        uhd.add(screw(pol(.0605, a, .0265), [0, 1, 0], .0024, "cap", "metal"), screw(pol(.0600, a, -.0885), [0, -1, 0], .0024, "cap", "metal"))
    uhd.add(connector([.020, -.098, .045], [.3, -1, .4], .0060, "black", "anored"), bundle([[.026, -.112, .052], [.045, -.150, .085], [.020, -.175, .120], [.012, -.190, .130]], .0012, 4, .0022, 18, ties=2))
    # drum: closed carbon can with three cooling windows on the outer face
    R2 = .2045
    yi, yf = (-.112, .046) if front else (-.118, .058)
    drum.add(outward(revolve([(R2 - .0065, yf - .0035), (R2 - .0020, yf - .0105), (R2, yf - .0200), (R2, yi + .030), (R2 - .0012, yi + .0285), (R2 - .0012, yi + .0262), (R2, yi + .0245), (R2 - .0015, yi + .008), (R2 - .0090, yi - .002), (R2 - .022, yi - .006), (.150, yi - .010), (.068, yi - .008), (.068, yi - .005), (.150, yi - .007), (R2 - .023, yi - .003), (R2 - .0110, yi + .003), (R2 - .0040, yi + .012), (R2 - .0030, yf - .0200), (R2 - .0050, yf - .0110), (R2 - .0090, yf - .0062), (R2 - .0065, yf - .0035)], 112, "drum")))
    ring = lambda ra, rb, ya, yb: outward(revolve([(ra, ya), (rb, yb), (rb, yb - .003), (ra, ya - .003), (ra, ya)], 112, "drum"))
    drum.add(ring(.176, R2 - .0060, yf + .0012, yf - .0030), ring(.066, .096, yf + .0060, yf + .0050))
    for i in range(3):
        a = 2 * np.pi * i / 3 + (.55 if front else .15)
        g = revolve([(.0955, yf + .0052), (.1370, yf + .0040), (.1765, yf + .0010), (.1765, yf - .0018), (.1370, yf + .0010), (.0955, yf + .0022), (.0955, yf + .0052)], 26, "drum", arc=1.26, start=a)
        drum.add(outward(g))
        for t in (a - .012, a + 1.26):
            drum.add(plate(roundoutline([(.094, -.010), (.178, -.013), (.178, .0015), (.094, .0055)], .002, 3), .0030, lambda ab, tt, t=t: np.column_stack([np.cos(t) * ab[:, 0] - np.sin(t) * tt, yf + ab[:, 1], np.sin(t) * ab[:, 0] + np.cos(t) * tt]), "drum", .1, .0008))
        for t in (.10, .63, 1.16):
            dr2.add(screw(pol(.188, a + t, yf - .0008), [0, 1, 0], .0026, "csk", "metal"), screw(pol(.0880, a + t, yf + .0053), [0, 1, 0], .0024, "csk", "metal"))
    for i in range(12):
        a = 2 * np.pi * i / 12 + .1
        dr2.add(screw(pol(R2 + .0002, a, yi + .040), pol(1, a, 0), .0030, "csk", "metal"))
    # moulded split line across the can, sealing strip and temperature labels
    th = np.linspace(RAD(60), RAD(300), 90)
    y_ = yf - .024 - (yf - yi - .064) * .5 * (1 - np.cos((th - th[0]) / (th[-1] - th[0]) * 2 * np.pi)) * .9
    P = np.column_stack([np.cos(th) * R2, y_, np.sin(th) * R2])
    N = P * [1, 0, 1] / R2
    dr2.add(ribbon(P, N, .0016), ribbon(P + [0, .0035, 0] + N * .0004, N, .0050, .0002, "orange"))
    for a, y in ((.35, -.02), (.35, -.038), (2.4, .012)):
        dr2.add(put(box([0, .0002, 0], [.034, .0004, .013], "label"), pol(R2 + .0002, a, y), pol(1, a, 0), up=[0, 1, 0]))
    # inboard carrier ring with clamped tabs
    drum.add(rev([(R2 - .012, yi - .004), (R2 + .0015, yi - .004), (R2 + .0045, yi - .008), (R2 + .0045, yi - .016), (R2 + .0010, yi - .020), (R2 - .018, yi - .018), (R2 - .018, yi - .012), (R2 - .012, yi - .004)], 96, "carbon"))
    for i in range(10):
        a = 2 * np.pi * i / 10 + .2
        dr2.add(put(box([0, .0012, 0], [.020, .0030, .017], "titanium", .0010), pol(R2 + .0045, a, yi - .012), pol(1, a, 0), up=[0, 1, 0]))
        for s in (-1, 1):
            dr2.add(screw(pol(R2 + .0072, a + s * .031, yi - .012), pol(1, a, 0), .0021, "torx", "metal"))
    # intake scoop ahead of the axle, split by guide vanes
    x0 = -.215 if front else -.185
    S = []
    for t in np.linspace(0, 1, 14):
        w_, h_ = .026 + .020 * t, .150 + .010 * (1 - t) - .030 * t
        o = roundoutline([(-w_, -h_ / 2), (w_, -h_ / 2), (w_, h_ / 2), (-w_, h_ / 2)], .017, 7, 1.0)
        S.append(np.column_stack([x0 + .150 * t + .018 * (1 - t) * (o[:, 1] / h_ * 2) ** 2 + .012 * (1 - t) * (o[:, 0] / w_), yi - .056 + .046 * t ** 1.4 + o[:, 0], .012 + o[:, 1]]))
    S = A(S)
    c = S.mean(1, keepdims=True)
    I = S - (S - c) / np.maximum(np.linalg.norm(S - c, axis=2, keepdims=True), 1e-9) * .0028
    lip = [I[0] * .5 + S[0] * .5 - [.0016, 0, 0]]
    g = grid(np.concatenate([I[::-1], lip, S]), "gloss", closed=True)
    g.m[: (len(I) - 1) * S.shape[1]] = "liner"
    drum.add(outward(g), cap(I[-1], "black"))
    for z in (-.030, .012, .054):
        drum.add(plate(roundoutline([(x0 + .012, -.024), (x0 + .100, -.034), (x0 + .100, .034), (x0 + .012, .024)], .004, 3), .0022, lambda ab, t, z=z: np.column_stack([ab[:, 0], yi - .054 + .26 * (ab[:, 0] - x0) + ab[:, 1] * .82, z + t]), "carbon", .06, .0006))
    # fence behind the axle line, held off the drum on slim posts, with stacked winglets between
    an = np.linspace(RAD(-72), RAD(70), 30)
    yfen = yi - .052
    ro_, ri_ = R2 + .016, .118
    ol = np.vstack([np.column_stack([np.cos(an) * ro_, np.sin(an) * ro_]), np.column_stack([np.cos(an[::-1]) * ri_ + .012, np.sin(an[::-1]) * ri_])])
    drum.add(plate(roundoutline(ol, [.004] * len(ol), 2, .02), .0056, lambda ab, t: np.column_stack([ab[:, 0], yfen - .10 * (ab[:, 0] - .12) ** 2 * 4 + t, ab[:, 1]]), "gloss", .03, .0024))
    for a in (-60, -34, -8, 18, 44, 64):
        a = RAD(a)
        dr2.add(tube([pol(R2 - .010, a, yi - .010), pol(R2 - .004, a, yfen + .002)], .0024, 8, "gloss"), screw(pol(R2 - .004, a, yfen - .0052), [0, -1, 0], .0028, "torx", "metal"))
    nw = 5 if front else 7
    for k in range(nw):
        z = (-.120 if front else -.140) + (.225 if front else .280) * k / (nw - 1)
        x_ = np.sqrt(max(R2**2 - z**2, .0)) - .060
        yy = np.linspace(yfen + .002, yi - .012, 7)
        s = (yy - yy[0]) / (yy[-1] - yy[0])
        drum.add(wing(yy, np.column_stack([x_ + .008 * s, z + .012 * s ** 2]), np.full(7, .078 if front else .070), RAD(13 + 2 * k), .09, .075, 12, "carbon"))
    return dict(disc=disc, disc_hd=dhd, caliper=cal, caliper_hd=chd, upright=up, upright_hd=uhd, drum=drum, drum_hd=dr2)


# ------------------------------------------------------------------ front suspension
def front_susp(p):
    push = p.get("rod", "push") == "push"
    c = p.get("chord", .088)
    ad = p.get("antidive", .045)
    U, L = A([.010, .640, .455]), A([-.012, .655, .190])
    m = {k: Mesh() for k in ("upper", "lower", "rod", "track", "inboard", "hd")}
    hd = m["hd"]
    yb = lambda x: float(CELL_W(x)) - .010
    up = ([-.105, yb(-.10) - .005, .500 + ad * .3], [.345, yb(.345), .500 - ad])
    lo = ([-.095, yb(-.095) - .010, .262], [.375, yb(.375) - .010, .245])
    for a, q in (("upper", up), ("lower", lo)):
        o = U if a == "upper" else L
        for k, e in enumerate(q):
            legs(m[a], hd, o, e, c * (.86 if a == "upper" else .80), c * (1.05 if a == "upper" else 1.0), .20)
    rod = ([.005, .610, .235], [.055, yb(.05) - .010, .520]) if push else ([.005, .610, .430], [.055, yb(.05) - .012, .265])
    legs(m["rod"], hd, *rod, c * .60, c * .70, .26)
    trk = ([-.115, .640, .350], [-.112, yb(-.11) - .010, .395])
    legs(m["track"], hd, *trk, c * .62, c * .74, .26)
    # moulded collars where links enter the chassis
    for e, o, cc, t in ((up[0], U, 1.05, .20), (up[1], U, 1.05, .20), (lo[0], L, 1.0, .20), (lo[1], L, 1.0, .20), (rod[1], rod[0], .70, .26), (trk[1], trk[0], .74, .26)):
        e, o = A(e), A(o)
        d = U_(o - e)
        q = e + d * (.006 / max(d[1], .3))
        g = strut(q - d * .026, q + d * .020, c * cc * 1.17, c * cc * 1.045, t * 1.22, "gloss", 8, 18)
        m["upper" if e[2] > .38 else "lower"].add(g)
    # outboard forged brackets, joints and bolts
    for q, k in ((U, "upper"), (L, "lower")):
        for s in (-1, 1):
            m[k].add(plate(roundoutline([(q[0] - .024, q[1] - .010), (q[0] + .024, q[1] - .010), (q[0] + .017, q[1] + .048), (q[0] - .017, q[1] + .048)], .008, 5), .0060, lambda ab, t, q=q, s=s: np.column_stack([ab[:, 0], ab[:, 1], q[2] + s * .0135 + t]), "titanium", .1, .0014))
        hd.add(screw(q + [0, 0, .0165], [0, 0, 1], .0052, "hex", "titanium"), screw(q - [0, 0, .0165], [0, 0, -1], .0052, "cap", "titanium"), ball(q, .0120, "steel"))
    hd.add(clevis(A(rod[0]), [1, 0, 0], [0, .6, -1 if push else 1], .0090, .020, .024, .0045), clevis(A(trk[0]), [0, 0, 1], [0, 1, 0], .0085, .018, .022, .0042))
    # brake line, speed sensor loom and tethers clipped to the trailing edge of the arms
    ln = lambda P0, P1, f0, f1, dx, dz: [A(P0) + (A(P1) - A(P0)) * t + [dx, 0, dz] for t in np.linspace(f0, f1, 5)]
    hd.add(tube(crspline(ln(U, up[1], .06, .965, c * .54, -.002), 30), .0029, 8, "braid"), bundle(ln(L, lo[1], .06, .965, c * .52, .003), .0012, 3, .0019, 34, ("black", "black", "cable"), 0, 4))
    for t in (.2, .4, .6, .8):
        for P0, P1 in ((U, up[1]), (L, lo[1])):
            hd.add(box(P0 + (A(P1) - P0) * t + [c * .535, 0, 0], [.010, .0075, .0085], "black", .0012))
    # rockers, torsion bars, heave damper and roll bar inside the nose of the chassis
    ib = m["inboard"]
    ib.add(tube([[.02, .040, .478], [.20, .040, .478]], .0165, 20, "alloy"), tube([[.20, .040, .478], [.26, .040, .478]], .006, 12, "steel"), tube([[.24, 0, .485], [.24, .115, .485]], .010, 14, "steel"), tube([[.055, .135, .400], [.055, .135, .535]], .0125, 18, "titanium"))
    ib.add(plate(roundoutline([(.030, .070), (.085, .058), (.100, .150), (.040, .160)], .012, 5), .014, lambda ab, t: np.column_stack([ab[:, 0], ab[:, 1], .505 + t]), "titanium", .1, .003), spring([.050, .040, .478], [.175, .040, .478], .023, .0034, 7, "blue", 14))
    return m, dict(upper=(0, 0, .50), lower=(0, 0, .25))
