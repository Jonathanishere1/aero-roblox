"""Machinery that shows through the bodywork. For points on the radiators and the power unit, looks straight up and straight out: the skin must be in the way.
usage: python check_inside.py team[,team]"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo.scene import *
from aerogeo import car, unit
from mathutils.bvhtree import BVHTree
inner = [(n if n == "radiators" else "pu_" + n, q[0].v) for n, q in unit.powerunit().items()]
cell = [m for n, m, _, _ in car.common() if n == "monocoque"]
for t in sys.argv[1].split(","):
    skin = [m for c in ("sidepods", "engine_cover") for n, m, _, _ in car.component(t, c) if not n.endswith("_hd")] + cell
    V, F, k = [], [], 0
    for m in skin:
        V.append(m.v); F += [[int(i) + k for i in f if i >= 0] for f in m.f]; k += len(m.v)
    B = BVHTree.FromPolygons(np.vstack(V).tolist(), F)
    for n, v in inner:
        p = v[:: max(1, len(v) // 1500)]
        p = p[(p[:, 0] > 1.2) & (p[:, 0] < 3.05)]
        for d, name in (((0, 0, 1), "up"), (None, "out")):
            bad = [q for q in p if B.ray_cast(Vector(q), Vector(d if d else (0, 1 if q[1] >= 0 else -1, 0)))[0] is None and (d or q[2] > .16)]
            if len(bad) > 3:
                b = A(bad); print(t, n, name, len(bad), "of", len(p), "x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (b[:, 0].min(), b[:, 0].max(), np.abs(b[:, 1]).min(), np.abs(b[:, 1]).max(), b[:, 2].min(), b[:, 2].max()))
print("checked", sys.argv[1])
