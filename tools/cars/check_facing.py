"""List connected shells whose faces point inwards (closed or nearly closed shells only)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo.scene import *
from aerogeo import car
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
bad = {}
items = [i for c in car.CATEGORIES for i in car.component("ferrari", c)] + car.common() + car.wheels()
for n, m, _, _ in items:
    first, faces, mats, _ = weld(m)
    v = m.v[first]
    a = np.concatenate([[f[i] for i in range(len(f))] for f in faces]); b = np.concatenate([[f[i - 1] for i in range(len(f))] for f in faces])
    k, lab = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(len(v), len(v))), False)
    fl = np.array([lab[f[0]] for f in faces])
    for c in np.unique(fl):
        fs = [faces[i] for i in np.where(fl == c)[0]]
        t = np.array([[f[0], f[j], f[j + 1]] for f in fs for j in range(1, len(f) - 1)])
        o = v[t.ravel()].mean(0)
        p, q, r = v[t[:, 0]] - o, v[t[:, 1]] - o, v[t[:, 2]] - o
        vol = np.einsum("ij,ij->i", p, np.cross(q, r)).sum() / 6
        area = np.linalg.norm(np.cross(q - p, r - p), axis=1).sum() / 2
        if vol < -1e-9 and abs(vol) > 1e-4 * area ** 1.5:
            bad.setdefault(n, []).append((mats[np.where(fl == c)[0][0]], len(fs), round(float(vol / area ** 1.5), 4)))
for n, b in bad.items(): print(n, len(b), b[:4])
print("nodes with inward shells:", len(bad))
