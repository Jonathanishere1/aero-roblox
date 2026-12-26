"""Finds a place on each front wing plate where the small fins do not hide the partner's name, from the side and from the front.
Reads the models and build/shots/names_<team>.json. usage: python plate_names.py [team ...]"""
import json, os, sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "cars"))
from side_map import D, TEAMS, meshes, raster
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); S, X0, FW = 200, -1.35, .62; SHAPE = (110, 320)
VIEWS = [(0, 0), (-.81, .41), (-.8, .12), (-1.2, .3)]  # how far the eye is ahead and above, per metre to the side
def cast(M, sx, sz, sign=1):
    near = np.full(SHAPE, -9.); part = np.full(SHAPE, -1); sn = np.zeros(SHAPE)
    for k, (P, F) in enumerate(M): raster(SHAPE, (P[:, 0] - sx * P[:, 2] - X0 + .2) * S, (P[:, 1] - sz * P[:, 2] + .1 + .4 * (sz > 0)) * S, sign * P[:, 2] , F, near, part, k, sn)
    return near
def look(near, x, z, y, sx, sz):
    i = ((x - sx * y - X0 + .2) * S).round().astype(int); j = ((z - sz * y + .1 + .4 * (sz > 0)) * S).round().astype(int)
    return near[np.clip(j, 0, SHAPE[0] - 1), np.clip(i, 0, SHAPE[1] - 1)]
for t in sys.argv[1:] or TEAMS:
    W = [(n + m, P, F) for n, m, P, F in meshes(f"{D}/{t}_front_wing.glb")]
    M = [(P, F[(P[F][:, :, 2] > .55).all(1)]) for n, P, F in W]; E = [(P, F[(P[F][:, :, 2] > .60).all(1)]) for n, P, F in W if n == "fw_endplatesgloss"]
    inner = -cast(E, 0, 0, -1); casts = [cast(M, *v) for v in VIEWS]
    def shown(q, x0, z0, s=1):
        u, v = np.meshgrid(np.linspace(-.5, .5, 25) * q["w"] * s, np.linspace(-.5, .5, 7) * q["h"] * s); x, z = x0 + u, z0 + v
        y = look(inner, x, z, 0 * x, 0, 0); there = (y > .6) & (y < .95)
        return min((there & (look(c, x, z, y + .006, *w) < y + .022)).mean() for c, w in zip(casts, VIEWS))
    for q in json.load(open(f"{R}/build/shots/names_{t}.json")):
        if q["side"] != "L" or q["x"] > -.42 or q["z"] < FW: continue
        x, z = q["x"], q["z"] - FW; now = shown(q, x, z); best = None
        if now < .97:
            for s in (1, .85, .7):
                for dx in np.arange(-.2, .21, .01):
                    for dz in np.arange(-.12, .121, .01):
                        if shown(q, x + dx, z + dz, s) > .97:
                            c = abs(dx) + 1.5 * abs(dz)
                            if best is None or c < best[0]: best = (c, x + dx, z + dz, s)
                if best: break
        print(f"{t:12s}{q['t']:14s} x {x:.2f} z {z:.3f} h {q['h']:.3f} w {q['w']:.2f}: {now * 100:.0f}% clear", f"-> x {best[1]:.2f} z {best[2]:.3f} size {best[3]}" if best else "" if now >= .97 else "-> no room")
