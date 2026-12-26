"""What the livery sheet covers on each car: for every centimetre of the side picture and of the top picture, the outermost painted surface.
Writes build/cars/map_<team>.npz (side: distance from the centre line, part, sideways slope; top: height, part). tools/livery.js
carries the colours of the sides over the top with top_<team>.bin, and tools/names.py checks with the map that no name is cut off.
usage: python side_map.py [team ...]"""
import glob, json, struct, sys, os
import numpy as np
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")); D = ROOT + "/build/cars"
TEAMS = "ferrari mercedes mclaren redbull aston alpine williams haas racingbulls audi cadillac".split()
PAINTED = {"nose", "sidepods", "sp_inlets", "monocoque", "engine_cover", "ec_intake"}
S, X0, X1, ZH = 100, -1.35, 4.25, 1.05
KIND = {5120: "i1", 5121: "u1", 5122: "i2", 5123: "u2", 5125: "u4", 5126: "f4"}; WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

def meshes(path):
    b = open(path, "rb").read(); n = struct.unpack_from("<I", b, 12)[0]; g = json.loads(b[20:20 + n]); data = 28 + n
    def acc(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]; w = WIDTH[a["type"]]
        return np.frombuffer(b, "<" + KIND[a["componentType"]], a["count"] * w, data + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w)
    for q in g["nodes"]:
        if "mesh" not in q: continue
        for p in g["meshes"][q["mesh"]]["primitives"]:
            yield q["name"], g["materials"][p["material"]]["name"], acc(p["attributes"]["POSITION"]).astype(float) + q.get("translation", [0, 0, 0]), acc(p["indices"]).reshape(-1, 3).astype(int)

COMMON = sorted(glob.glob(D + "/common*.glb"))

def raster(size, a, b, d, F, near, part, k, slope):
    """keeps the largest d at each cell"""
    for f in F:
        xa, xb, xd = a[f], b[f], d[f]; i0, i1 = int(np.ceil(xa.min())), int(np.floor(xa.max())); j0, j1 = int(np.ceil(xb.min())), int(np.floor(xb.max()))
        i0, j0, i1, j1 = max(i0, 0), max(j0, 0), min(i1, size[1] - 1), min(j1, size[0] - 1)
        if i1 < i0 or j1 < j0: continue
        det = (xb[1] - xb[2]) * (xa[0] - xa[2]) + (xa[2] - xa[1]) * (xb[0] - xb[2])
        if abs(det) < 1e-9: continue
        I, J = np.meshgrid(np.arange(i0, i1 + 1), np.arange(j0, j1 + 1)); u = ((xb[1] - xb[2]) * (I - xa[2]) + (xa[2] - xa[1]) * (J - xb[2])) / det; v = ((xb[2] - xb[0]) * (I - xa[2]) + (xa[0] - xa[2]) * (J - xb[2])) / det
        ok = (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6); z = u * xd[0] + v * xd[1] + (1 - u - v) * xd[2]; J, I, z = J[ok], I[ok], z[ok]; w = z > near[J, I]
        near[J[w], I[w]] = z[w]; part[J[w], I[w]] = k; slope[J[w], I[w]] = det and 1

def run(t):
    names, sh, tp = [], (int(ZH * S) + 1, int((X1 - X0) * S) + 1), (int(2 * S) + 1, int((X1 - X0) * S) + 1)
    side, sp, sn, top, tpart, tn = np.full(sh, -1.0), np.full(sh, -1), np.zeros(sh), np.full(tp, -1.0), np.full(tp, -1), np.zeros(tp)
    for file in [*(f"{D}/{t}_{c}.glb" for c in ("nose", "sidepods", "engine_cover")), *COMMON]:
        for node, mat, P, F in meshes(file):
            if node not in PAINTED or mat not in ("paint", "gloss", "carbon"): continue
            if node not in names: names.append(node)
            k = names.index(node); x, z, y = P[:, 0], P[:, 1], P[:, 2] # y > 0 here is the left side
            raster(sh, (x - X0) * S, z * S, y, F, side, sp, k, sn); raster(tp, (x - X0) * S, (y + 1) * S, z, F, top, tpart, k, tn)
    # how squarely the surface faces the side, from its depth
    gz, gx = np.gradient(np.where(side < 0, np.nan, side), 1 / S); face = np.nan_to_num(1 / np.sqrt(1 + gz ** 2 + gx ** 2))
    fill = top.copy()
    while (fill < 0).any(): # holes take the height of their neighbours
        q = np.pad(fill, 1, mode="edge"); near = np.max([q[:-2, 1:-1], q[2:, 1:-1], q[1:-1, :-2], q[1:-1, 2:]], 0); fill = np.where(fill < 0, near, fill)
    (np.clip(fill / .004, 0, 255).round().astype(np.uint8)).tofile(f"{D}/top_{t}.bin"); np.savez_compressed(f"{D}/map_{t}.npz", side=side, part=sp, face=face, top=top, tpart=tpart, names=np.array(names)); return side, face
if __name__ == "__main__":
    for t in sys.argv[1:] or TEAMS:
        s, f = run(t); print(t, "painted cells", int((s >= 0).sum()), "facing out", int((f > .58).sum()))
