"""Every team component must build, stay finite and keep its topology under every morph."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo import car
import numpy as np
bad = 0
for t in (sys.argv[1].split(",") if len(sys.argv) > 1 else car.TEAMS):
    for c in car.CATEGORIES:
        try:
            for n, m, mo, pv in car.component(t, c):
                if not np.isfinite(m.v).all(): print(t, n, "not finite"); bad += 1
                for k, q in (mo or {}).items():
                    if q.f.shape != m.f.shape or not np.array_equal(q.f, m.f):
                        d = -1 if q.f.shape != m.f.shape else int((q.f != m.f).any(1).sum())
                        print(t, n, k, "faces differ", d, m.f.shape, q.f.shape); bad += 1
        except Exception as e:
            print(t, c, "failed:", repr(e)[:160]); bad += 1
print("problems", bad)
