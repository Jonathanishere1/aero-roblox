"""Quick look: python preview.py out_dir view,view [part,part]"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo.scene import *
from aerogeo import car
out, views = sys.argv[1], sys.argv[2].split(",")
only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
team = sys.argv[4] if len(sys.argv) > 4 else "ferrari"
os.makedirs(out, exist_ok=True)
reset()
g = studio()
objs = car.build(team, only)
n = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
print("triangles", n, "objects", len(objs))
shoot(views, out, ground=g)
