"""Writes the parameters that shaped each component to tools/cars/data/shape.json: flap pivots for the converter, sizes for the part facts."""
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo.teams import TEAMS
from aerogeo.body import sidepod_section, cover_section
from aerogeo.gear import front_wing
from aerogeo.rear import rear_wing
import numpy as np


def conv(o):
    if isinstance(o, dict): return {k: conv(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)): return [conv(v) for v in o]
    if isinstance(o, (np.floating, float)): return round(float(o), 5)
    if isinstance(o, (np.integer,)): return int(o)
    return o


def poly_area(q):
    y, z = q[:, 0], q[:, 1]
    return .5 * abs(np.sum(y * np.roll(z, -1) - np.roll(y, -1) * z))


out = {}
for t, d in TEAMS.items():
    g = conv(d)
    p = d["sidepods"]
    f, (y0, y1, z0, z1) = sidepod_section(p)
    A_ = {x: poly_area(f(x)) for x in np.linspace(1.0, 3.1, 43)}
    mx = max(A_.values())
    # traits measured on the generated surfaces
    g["sidepods"]["derived"] = conv(dict(inletArea=2 * (y1 - y0) * (z1 - z0) * .93, maxArea=2 * mx, undercut=float(np.mean([f(x)[4][0] - f(x)[6][0] for x in np.linspace(1.2, 2.2, 11)])),
                                         deckDrop=float(f(1.5)[2][1] - f(2.5)[2][1]), waist=float(f(1.6)[4][0] - f(2.5)[4][0]), inletZ=(z0 + z1) / 2,
                                         rearArea=2 * A_[min(A_, key=lambda x: abs(x - 2.75))]))
    c = cover_section(d["engine_cover"])
    xs = np.linspace(1.75, 3.2, 30)
    side = np.trapezoid([c(x)[0][1] - c(x)[4][1] for x in xs], xs)
    hw, zb, zt = d["engine_cover"]["inlet"]
    g["engine_cover"]["derived"] = conv(dict(finArea=side, spineRear=c(2.8)[0][1], inletArea=2 * hw * (zt - zb) * .80))
    for w, fn in (("front_wing", front_wing), ("rear_wing", rear_wing)):
        b = fn(d[w])
        g[w]["pivots"] = conv(dict(flap1=b["piv1"], flap2=b["piv2"]))
    out[t] = g
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data/shape.json"), "w"), separators=(",", ":"))
print({t: (round(v["sidepods"]["derived"]["inletArea"], 4), round(v["sidepods"]["derived"]["undercut"], 3), round(v["sidepods"]["derived"]["deckDrop"], 3), round(v["sidepods"]["derived"]["waist"], 3)) for t, v in out.items()})
