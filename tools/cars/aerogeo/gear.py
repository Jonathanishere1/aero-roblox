"""Front wing and the small shape helpers other modules share."""
from .kernel import *
from .body import R55, XA, XC, XR, CELL_W, cell_top

RAD = np.radians
WF, WR = (0.0, .810, .3225), (3.40, .762, .3100)      # wheel centres, right side
RFT, RRT = .3525, .3550


def sym(m):
    return m.both()


# ------------------------------------------------------------------ front wing
def fw_defaults():
    return dict(le=[(0, -1.245), (.10, -1.243), (.30, -1.185), (.50, -1.095), (.675, -1.015)], z=[(0, .100), (.12, .096), (.28, .076), (.48, .092), (.675, .128)],
                chord=[(0, .255), (.3, .250), (.5, .235), (.675, .205)], alpha=[(0, 3), (.3, 8), (.5, 8), (.675, 4)], camber=.075,
                f1=[(.10, .165), (.3, .185), (.5, .185), (.675, .150)], a1=[(.10, 18), (.3, 25), (.5, 23), (.675, 15)],
                f2=[(.10, .125), (.3, .150), (.5, .150), (.675, .115)], a2=[(.10, 28), (.3, 39), (.5, 36), (.675, 25)],
                y0=.112, ep="ferrari", foot=.885, dive=[(-.90, .205, .155)], strakes=2, moves=(1, 1))


def front_wing(p, morph=None):
    mo = morph or {}
    ck, cb, tw = 1 + .16 * mo.get("chord", 0), 1 + .45 * mo.get("camber", 0), mo.get("load", 0)
    C = {k: curve(p[k], .07) for k in ("le", "z", "chord", "alpha", "f1", "a1", "f2", "a2")}
    out = {}
    y = np.concatenate([np.linspace(0, .12, 4), np.linspace(.12, .66, 20)[1:]])
    le = np.column_stack([C["le"](y), C["z"](y)])
    ch, al = C["chord"](y), RAD(C["alpha"](y))
    main = wing(y, le, ch, al, p["camber"] * cb, .095, 18, "carbon", caps=True)
    out["main"] = sym(main)
    yf = np.linspace(p["y0"], .660, 24)
    le = np.column_stack([C["le"](yf), C["z"](yf)])
    ch, al = C["chord"](yf), RAD(C["alpha"](yf))
    c1, a1 = C["f1"](yf) * ck, RAD(C["a1"](yf) + 3 * tw * np.sin(np.pi * (yf - .1) / .57))
    l1 = next_le(le, ch, al, .013, .022)
    out["flap1"] = sym(wing(yf, l1, c1, a1, .085 * cb, .085, 15, "carbon"))
    c2, a2 = C["f2"](yf) * ck, RAD(C["a2"](yf) + 4 * tw * np.sin(np.pi * (yf - .1) / .57))
    l2 = next_le(l1, c1, a1, .011, .016)
    f2 = wing(yf, l2, c2, a2, .085 * cb, .08, 15, "carbon")
    te = te_point(l2, c2, a2)
    # gurney tab
    f2.add(outward(grid(A([[[a[0] - .002, yy, a[1]] for a, yy in zip(te, yf)], [[a[0] - .004, yy, a[1] + .008] for a, yy in zip(te, yf)], [[a[0] - .001, yy, a[1] + .008] for a, yy in zip(te, yf)], [[a[0] + .001, yy, a[1]] for a, yy in zip(te, yf)]]), "carbon")))
    out["flap2"] = sym(f2)
    i = len(yf) // 2
    out["piv1"] = (l1[i, 0] + .25 * c1[i], 0, l1[i, 1] + .02)
    out["piv2"] = (l2[i, 0] + .25 * c2[i], 0, l2[i, 1] + .02)
    # slot gap separators
    det = Mesh()
    for yy in (.23, .40, .56):
        a = np.interp(yy, yf, l1[:, 0]), np.interp(yy, yf, l1[:, 1])
        det.add(plate(roundoutline([(a[0] - .030, a[1] - .014), (a[0] + .026, a[1] - .004), (a[0] + .034, a[1] + .010), (a[0] - .016, a[1] + .012)], .006, 4), .0020, lambda ab, t, yy=yy: np.column_stack([ab[:, 0], yy + t, ab[:, 1]]), "metal", .05))
    out["detail"] = sym(det)
    # endplates
    e = Mesh()
    shapes = {
        "ferrari": [(-1.055, .062), (-.470, .056), (-.435, .110), (-.500, .382), (-.560, .388), (-.900, .325), (-1.045, .262)],
        "mercedes": [(-1.065, .062), (-.460, .056), (-.440, .110), (-.525, .390), (-.600, .390), (-.945, .335), (-1.060, .200)],
        "mclaren": [(-1.060, .062), (-.500, .056), (-.460, .120), (-.545, .345), (-.620, .350), (-.860, .345), (-1.040, .190)],
        "redbull": [(-1.080, .062), (-.460, .056), (-.420, .120), (-.515, .400), (-.580, .402), (-.870, .395), (-1.070, .250)],
        "aston": [(-1.055, .062), (-.460, .056), (-.420, .130), (-.470, .355), (-.550, .358), (-.800, .325), (-1.040, .145)],
        "alpine": [(-1.085, .062), (-.460, .056), (-.430, .160), (-.500, .395), (-.560, .395), (-.860, .390), (-1.075, .280)],
        "williams": [(-1.090, .062), (-.450, .056), (-.420, .110), (-.500, .385), (-.560, .388), (-.770, .380), (-1.080, .200)],
        "haas": [(-1.090, .062), (-.460, .056), (-.420, .130), (-.500, .408), (-.560, .406), (-.900, .355), (-1.080, .265)],
        "racingbulls": [(-1.095, .062), (-.460, .056), (-.410, .120), (-.505, .365), (-.570, .368), (-.950, .325), (-1.095, .200)],
        "audi": [(-1.020, .062), (-.460, .056), (-.420, .100), (-.505, .345), (-.570, .350), (-.870, .345), (-.985, .240)],
        "cadillac": [(-1.045, .062), (-.460, .056), (-.420, .120), (-.500, .385), (-.560, .385), (-.800, .365), (-1.020, .275)],
    }[p["ep"]]
    yE = lambda ab: .668 + .055 * smoothstep(-.95, -.45, ab[:, 0]) * smoothstep(.03, .30, ab[:, 1]) - .012 * smoothstep(.2, .37, ab[:, 1])
    e.add(plate(roundoutline(shapes, [.02, .02, .05, .025, .05, .10, .09 if p["ep"] in ("mercedes", "redbull", "racingbulls", "aston", "williams") else .035], 7, .03), .010, lambda ab, t: np.column_stack([ab[:, 0], yE(ab) + t, ab[:, 1]]), "gloss", .03))
    # outboard footplate: arched channel
    F = p["foot"]
    xa_ = max(shapes[0][0] + .045, -1.04)
    xs = np.linspace(xa_, -.480, 24)
    v = np.linspace(0, 1, 12)
    rows = []
    for x in xs:
        t = (x - xa_) / (-.480 - xa_)
        w = (F - .672) * (1 - (1 - np.clip(t * 2.0, 0, 1)) ** 2.2) ** .5 * (1 - .10 * smoothstep(.75, 1, t)) + .003
        yy = .672 + w * v
        zz = .078 + .050 * np.sin(np.pi * v) * smoothstep(0, .7, t) + .030 * v * t - .018 * v**3
        rows.append(np.column_stack([np.full(12, x), yy, zz]))
    top = A(rows)
    n = offset_grid(top, -.0055)
    e.add(outward(shell(top, n, "carbon")))
    for x0, z0, c0 in p["dive"] or ():  # small outboard planes: (leading edge x, z, chord)
        t = np.linspace(0, 1, 9)
        w0 = min(.150, .062 + .42 * c0)
        yy = .684 + w0 * t
        lee = np.column_stack([x0 + .62 * w0 * t ** 2, z0 - .20 * w0 * t ** 2])
        e.add(wing(yy, lee, c0 * (1 - .44 * t), RAD(16), .10, .06, 11, "carbon"))
    out["endplates"] = sym(e)
    s = Mesh()
    for k in range(p["strakes"]):
        yy = .33 + .16 * k
        x0 = float(C["le"](yy)) + .09
        z0 = float(C["z"](yy))
        s.add(plate(roundoutline([(x0, z0 - .028), (x0 + .05, z0 - .046), (x0 + .22, z0 - .030), (x0 + .22, z0 + .030), (x0 + .02, z0 - .002)], .012, 5), .0035, lambda ab, t, yy=yy, x0=x0: np.column_stack([ab[:, 0], yy + .22 * (ab[:, 0] - x0) ** 1.0 * .6 + t, ab[:, 1]]), "carbon", .04))
    out["strakes"] = sym(s) if len(s.v) else None
    from .skin import front_wing_hd
    out.update({k: sym(q) for k, q in front_wing_hd(out, p, (yf, l1, c1, a1, l2, c2, a2)).items()})
    return out


def shell(a, b, mat):
    """Closed thin solid from two matching grids."""
    a, b = A(a), A(b)
    P = np.concatenate([a, b[:, ::-1]], 1)
    m = grid(P, mat, closed=True)
    n = a.shape[1]
    m.add(grid(np.stack([a[0], b[0]]), mat, flip=False), grid(np.stack([a[-1], b[-1]]), mat, flip=True))
    return m
