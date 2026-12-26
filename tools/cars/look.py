"""Quick pictures of one team from the angles of trackside photographs.
python look.py out.png team view[,view] [part,part]      views: side front mid rear 34 tail"""
import sys, os, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo.scene import *
from aerogeo import car, corner
t0 = time.time()
out, team, views = sys.argv[1], sys.argv[2], sys.argv[3].split(",")
only = sys.argv[4].split(",") if len(sys.argv) > 4 else None
PAINT = dict(ferrari=(.62, .012, .012), mercedes=(.03, .035, .04), mclaren=(.80, .20, .01), redbull=(.012, .018, .09), aston=(.0, .13, .10), alpine=(.70, .20, .42), williams=(.02, .16, .55), haas=(.72, .72, .72), racingbulls=(.72, .72, .74), audi=(.30, .29, .28), cadillac=(.75, .75, .75))
MATS["paint"] = (PAINT[team], .1, .28, 1.0)
MATS["rimtint"] = ((.010, .010, .011), .1, .35, .4)
reset(); studio()
its = [i for c in car.CATEGORIES for i in car.component(team, c)] + ([] if os.environ.get("BARE") else [i for i in car.common() if not i[0].startswith(("pu_", "radiators"))])
obs = car.place([i for i in its if not only or any(i[0].startswith(o) for o in only)])
if not only or any(o.startswith("w") for o in only):
    for n, m, _, _ in car.wheels(car.WHEEL_OF[team]):
        c = car.WF if n[1] == "f" else car.WR
        for s in (1, -1):
            obs.append(emit(f"{n}{s}", (m.copy() if s > 0 else m.mirror()).move([c[0], s * c[1], c[2]])))
def eye(az, el, D, tgt):  # az: 0 = square on from the left, 90 = head on
    a, e = np.radians(az), np.radians(el)
    return tuple(A(tgt) + D * A([-np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)])), tgt
V = dict(side=(8.6, 10, 40, (1.40, 0, .50), 235, (1500, 420)), front=(8.6, 10, 40, (-.30, 0, .36), 590, (1100, 620)), mid=(8.6, 10, 40, (1.70, 0, .52), 440, (1200, 620)), rear=(8.6, 10, 40, (3.35, 0, .55), 640, (1000, 620)),
         tail=(-140, 12, 30, (3.2, 0, .45), 420, (1100, 700)), under=(60, -14, 12, (.5, 0, .15), 90, (1100, 700)))
V["34"] = (52, 13, 40, (.75, 0, .42), 330, (1200, 700))
sc = bpy.context.scene
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 8; sc.view_settings.view_transform = "AgX"; sc.render.image_settings.file_format = "PNG"
from PIL import Image
ims = []
for v in views:
    az, el, D, tgt, lens, size = V[v]
    loc, tgt = eye(az, el, D, tgt)
    co.location = loc; co.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.lens, cam.clip_end = lens, 200
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.filepath = out + "." + v + ".png"
    bpy.ops.render.render(write_still=True)
    ims.append(Image.open(sc.render.filepath).convert("RGB")); os.remove(sc.render.filepath)
W = max(i.width for i in ims); S = Image.new("RGB", (W, sum(i.height for i in ims))); y = 0
for i in ims: S.paste(i, (0, y)); y += i.height
S.save(out); print(f"{team} {time.time() - t0:.1f} s", flush=True)
