"""Assemble team components and the shared (standard) parts as Blender objects."""
from .scene import *
from .body import *
from .gear import *
from . import rear
from .rear import rear_wing, rear_susp, rw_defaults
from . import skin, unit
from .cockpit import cockpit, halo, tcam
from .corner import STYLES, WHEEL_OF, brakes, front_susp, wheel_mesh
from .teams import TEAMS, CATEGORIES


def lift_diffuser(m, h=1.0):
    o = m.copy()
    t = smoothstep(XD, 3.70, o.v[:, 0]) * np.clip((o.v[:, 2] - .045) / .10, 0, 1)
    o.v[:, 2] += h * .035 * t
    return o


def component(team, cat):
    """[(node name, mesh, morphs, pivot)] for one team component."""
    p = TEAMS[team][cat]
    if cat == "nose":
        b = nose(p)
        hd = skin.nose_hd(b, p)
        def tip(m):
            t = m.copy()
            t.v[:, 0] -= .035 * (1 - smoothstep(-1.27, -.75, t.v[:, 0]))
            return t
        return [("nose", b, dict(tip=tip(b)), None), ("nose_hd", hd, dict(tip=tip(hd)), None)]
    if cat == "front_wing":
        b = front_wing(p)
        v = {k: front_wing(p, {k: 1.0}) for k in ("chord", "camber", "load")}
        out = []
        for k in ("main", "flap1", "flap2", "endplates", "strakes", "detail", "main_hd", "flap1_hd", "flap2_hd", "endplates_hd", "detail_hd"):
            if b[k] is None:
                continue
            mo = {q: v[q][k] for q in v if k.replace("_hd", "") in ("main", "flap1", "flap2") and not np.allclose(v[q][k].v, b[k].v)}
            out.append(("fw_" + k, b[k], mo, dict(flap1=b["piv1"], flap2=b["piv2"]).get(k.replace("_hd", ""))))
        return out
    if cat == "rear_wing":
        b = rear_wing(p)
        v = {k: rear_wing(p, {k: 1.0}) for k in ("chord", "camber")}
        out = []
        for k in ("main", "flap1", "flap2", "endplates", "pylons", "endplates_hd", "pylons_hd"):
            mo = {q: v[q][k] for q in v if k in ("main", "flap1", "flap2") and not np.allclose(v[q][k].v, b[k].v)}
            out.append(("rw_" + k, b[k], mo, dict(flap1=b["piv1"], flap2=b["piv2"]).get(k)))
        return out
    if cat == "sidepods":
        b, i = sidepods(p)
        v = {k: sidepods(p, {k: 1.0}) for k in ("undercut", "width", "downwash", "inlet", "louvres")}
        hd = lambda m: skin.sidepods_hd(m, p).both()
        return [("sidepods", b, {k: q[0] for k, q in v.items()}, None), ("sidepods_hd", hd(b), {k: hd(q[0]) for k, q in v.items() if k != "louvres"}, None), ("sp_inlets", i, dict(inlet=v["inlet"][1]), None)]
    if cat == "engine_cover":
        b, i = engine_cover(p)
        mo = dict(fin=engine_cover(p, dict(fin=-.85))[0], tight=engine_cover(p, dict(tight=1.0))[0])
        return [("engine_cover", b, mo, None), ("engine_cover_hd", skin.engine_cover_hd(b, p), {k: skin.engine_cover_hd(q, p) for k, q in mo.items()}, None), ("ec_intake", i, {}, None)]
    if cat == "floor":
        a, e, fb = floor(p), floor(p, dict(edge=1.0)), floorboard(p)
        hd = lambda m: skin.floor_hd(m, p, curve(p["edge"], .05), curve(p["lift"], .10)).both()
        return [("floor", a, dict(edge=e), None), ("floor_hd", hd(a), dict(edge=hd(e)), None), ("floorboard", fb, {}, None), ("floorboard_hd", skin.floorboard_hd(fb, p).both(), {}, None)]
    if cat == "diffuser":
        b = diffuser(p)
        hd = skin.diffuser_hd(b, p, curve(p["roof"], .06), curve([(XD, .553), (2.98, .47), (3.10, .425), (3.3, .405), (3.70, .372)], .04)).both()
        return [("diffuser", b, dict(height=lift_diffuser(b)), None), ("diffuser_hd", hd, dict(height=lift_diffuser(hd)), None)]
    if cat == "front_suspension":
        return [("fs_" + dict(hd="upper_hd").get(k, k), m.both(), {}, None) for k, m in front_susp(p)[0].items()]
    if cat == "rear_suspension":
        return [("rs_" + dict(hd="upper_hd").get(k, k), m.both(), {}, None) for k, m in rear_susp(p)[0].items()]


def common():
    cell = monocoque()
    out = [("monocoque", cell, {}, None), ("monocoque_hd", skin.monocoque_hd(cell), {}, None)]
    for k, q in dict(halo=halo(), tcam=tcam(), tail=rear.tail(), pu_tailpipe=rear.exhaust_pipe(), pu_gearbox=rear.gearbox()).items():
        out += [(k, q[0], {}, None), (k + "_hd", q[1], {}, None)]
    out += [("ck_" + k, m, {}, None) for k, m in cockpit().items()]
    for k, q in unit.powerunit().items():
        n = k if k == "radiators" else "pu_" + k
        out += [(n, q[0], {}, None), (n + "_hd", q[1], {}, None)]
    return out


def wheels(style="ten"):
    """Wheel parts in hub-local coordinates, +Y outboard."""
    out = []
    for f, tag in ((True, "wf_"), (False, "wr_")):
        t, r, hd = wheel_mesh(f, style)
        out += [(tag + k, m, {}, None) for k, m in dict(tyre=t, rim=r, rim_hd=hd, **brakes(f)).items()]
    return out


def place(items, **kw):
    obs = []
    for n, m, mo, pv in items:
        for k, q in (mo or {}).items():
            if not np.array_equal(q.f, m.f):
                raise ValueError(f"{n}/{k}: morph changed faces")
        obs.append(emit(n, m, mo or None, pv or (0, 0, 0), **kw))
    return obs


def build(team, only=None):
    """Full car for previews."""
    its = []
    for c in CATEGORIES:
        its += component(team, c)
    its += common()
    obs = place([i for i in its if not only or any(i[0].startswith(o) for o in only)])
    if only and not any(o.startswith("w") for o in only):
        return obs
    for n, m, _, _ in wheels(WHEEL_OF[team]):
        c = WF if n[1] == "f" else WR
        for s in (1, -1):
            mm = (m.copy() if s > 0 else m.mirror()).move([c[0], s * c[1], c[2]])
            obs.append(emit(f"{n}{s}", mm))
    return obs
