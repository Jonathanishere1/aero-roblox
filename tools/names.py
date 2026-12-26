"""Checks that every partner name lies wholly on a surface that shows it. Reads build/shots/names_<team>.json (tools/textures.mjs) and
build/cars/map_<team>.npz (tools/cars/side_map.py). usage: python names.py [team ...]"""
import json, os, sys
import numpy as np
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); bad = 0
for t in sys.argv[1:] or "ferrari mercedes mclaren redbull aston alpine williams haas racingbulls audi cadillac".split():
    m = np.load(f"{R}/build/cars/map_{t}.npz"); face, part = m["face"], m["part"]; seen = set()
    for q in json.load(open(f"{R}/build/shots/names_{t}.json")):
        # wings, halo and mirrors have places of their own
        if q["side"] == "R" or (q["side"] == "L" and (q["x"] > 3.42 or (q["x"] < -.42 and q["z"] > .62) or (q["x"] < .66 and q["z"] > .605) or (q["z"] > .84 and q["x"] < 1.7))) or (q["side"] == "T" and q["x"] > 3.4): continue
        a = np.radians(q["rot"]); n = 24
        if q["side"] == "L":
            u, v = np.meshgrid(np.linspace(-.5, .5, n) * q["w"], np.linspace(-.5, .5, 7) * q["h"]); x = q["x"] + u * np.cos(a) + v * np.sin(a); z = q["z"] - u * np.sin(a) + v * np.cos(a)
            j, i = np.clip((z * 100).round().astype(int), 0, 105), np.clip(((x + 1.35) * 100).round().astype(int), 0, 560); ok = face[j, i] > .58
            if ok.mean() < .97: # the nearest place where it fits
                best = None
                for dx in np.arange(-.3, .31, .02):
                    for dz in np.arange(-.12, .121, .01):
                        jj, ii = np.clip(((z + dz) * 100).round().astype(int), 0, 105), np.clip(((x + dx + 1.35) * 100).round().astype(int), 0, 560)
                        if (face[jj, ii] > .58).mean() > .985:
                            c = abs(dx) + 2 * abs(dz)
                            if best is None or c < best[0]: best = (c, dx, dz)
                bad += 1; print(f"{t:12s}{q['t']:18s} x {q['x']:.2f} z {q['z']:.3f} h {q['h']:.3f} w {q['w']:.2f}: {ok.mean() * 100:.0f}% shown", f"-> x {q['x'] + best[1]:.2f} z {q['z'] + best[2]:.3f}" if best else "-> no room")
print("names cut off:", bad)
