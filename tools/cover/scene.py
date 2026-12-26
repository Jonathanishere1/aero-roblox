"""Draws the cover and the icon of the Roblox page: the game's own car model in AERO colours, with no team or partner names.
blender -b -P tools/cover/scene.py -- <cover|icon|home> <out.png> [scale %] [samples]"""
import bpy, sys, os, glob, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
import numpy as np
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
a = sys.argv[sys.argv.index("--") + 1:]
KIND, OUT, SCALE, SPP = a[0], a[1], int(a[2]) if len(a) > 2 else 100, int(a[3]) if len(a) > 3 else 160
TEAM, WHEELS = "ferrari", "broad"
WF, WR = (0.0, .810, .3225), (3.40, .762, .3100)  # wheel centres, as in tools/cars/aerogeo/gear.py
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def load(path, skip=(), only=()):
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=path); new = [o for o in bpy.data.objects if o not in before]
    keep = []
    for o in new:
        n = o.name.split(".")[0]
        if o.type != "MESH" or n.startswith(tuple(skip) or ("\0",)): bpy.data.objects.remove(o)
        else: keep.append(o)
    return keep
D = ROOT + "/build/cars"
body = []
for f in sorted(glob.glob(f"{D}/{TEAM}_*.glb")): body += load(f)
body += load(f"{D}/common.glb", skip=("pu_", "radiators"))
wheels = load(f"{D}/wheels_{WHEELS}.glb")

STEER = math.radians(-9)
car = bpy.data.objects.new("car", None); sc.collection.objects.link(car)
for o in body: o.parent = car
for o in wheels:
    front = o.name.startswith("wf"); c = WF if front else WR
    for s in (1, -1):
        q = o if s == 1 else o.copy()
        if s == -1: sc.collection.objects.link(q)
        m = Matrix.Translation((c[0], s * c[1], c[2])) @ (Matrix.Rotation(STEER, 4, "Z") if front else Matrix()) @ (Matrix.Scale(-1, 4, (0, 1, 0)) if s == -1 else Matrix()) @ o.matrix_world
        q["m"] = [v for r in m for v in r]
for o in [o for o in sc.objects if "m" in o]:
    v = list(o["m"]); o.matrix_world = Matrix([v[i:i + 4] for i in range(0, 16, 4)]); o.parent = car

# ---- colours
RED = (.62, .012, .010); WHITE = (.80, .79, .77)
def mat(name): return bpy.data.materials.get(name)
def bsdf(m): return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
def tint(name, c, **k):
    for m in bpy.data.materials:
        if m.name.split(".")[0] == name:
            b = bsdf(m)
            for l in list(b.inputs["Base Color"].links): m.node_tree.links.remove(l)
            b.inputs["Base Color"].default_value = (*c, 1)
            for q, v in k.items(): b.inputs[q.replace("_", " ")].default_value = v
# the vertex colours hold shading and heat for the game, not paint: use the plain colour of every material
import json, struct
for f in glob.glob(D + "/common.glb") + glob.glob(f"{D}/{TEAM}_*.glb") + [f"{D}/wheels_{WHEELS}.glb"]:
    h = open(f, "rb").read(); g = json.loads(h[20:20 + struct.unpack_from("<I", h, 12)[0]])
    for m in g["materials"]: tint(m["name"], tuple(m["pbrMetallicRoughness"].get("baseColorFactor", (1, 1, 1, 1))[:3]))
tint("helmet", WHITE); tint("suit", (.02, .02, .022)); tint("strap", (.55, .02, .02)); tint("rimtint", (.02, .02, .022), Metallic=.6, Roughness=.3); tint("band", (.80, .015, .012))
tint("carbon", (.016, .016, .018), Roughness=.32, Coat_Weight=.6)
img = bpy.data.images.load(ROOT + "/build/cover/livery.png"); top = bpy.data.images.load(ROOT + "/build/cover/livery_top.png")
liv = bpy.data.materials.new("livery"); liv.use_nodes = True; nt = liv.node_tree; b = bsdf(liv); N = nt.nodes.new; L = nt.links.new
co = N("ShaderNodeTexCoord"); co.object = car; sep = N("ShaderNodeSeparateXYZ"); L(co.outputs["Object"], sep.inputs[0])
def math_(op, x, y):
    n = N("ShaderNodeMath"); n.operation = op
    for i, v in enumerate((x, y)):
        if isinstance(v, (int, float)): n.inputs[i].default_value = v
        else: L(v, n.inputs[i])
    return n.outputs[0]
u = math_("DIVIDE", math_("SUBTRACT", sep.outputs[0], -1.35), 5.6); v = math_("DIVIDE", sep.outputs[2], 1.05); w = math_("DIVIDE", math_("ADD", sep.outputs[1], 1), 2)
def tex(im, x, y):
    c = N("ShaderNodeCombineXYZ"); L(x, c.inputs[0]); L(y, c.inputs[1]); t = N("ShaderNodeTexImage"); t.image = im; t.extension = "EXTEND"; t.interpolation = "Cubic"; L(c.outputs[0], t.inputs[0]); return t
side = tex(img, u, v); over = tex(top, u, w)
geo = N("ShaderNodeNewGeometry"); ns = N("ShaderNodeSeparateXYZ"); L(geo.outputs["Normal"], ns.inputs[0]); up = math_("GREATER_THAN", ns.outputs[2], .12)
mix = N("ShaderNodeMix"); mix.data_type = "RGBA"; L(math_("MULTIPLY", over.outputs["Alpha"], up), mix.inputs[0]); L(side.outputs["Color"], mix.inputs[6]); L(over.outputs["Color"], mix.inputs[7]); L(mix.outputs[2], b.inputs["Base Color"])
b.inputs["Roughness"].default_value = .30; b.inputs["Coat Weight"].default_value = 1; b.inputs["Coat Roughness"].default_value = .05
plain_white = bpy.data.materials.new("plain_white"); plain_white.use_nodes = True; q = bsdf(plain_white); q.inputs["Base Color"].default_value = (*WHITE, 1); q.inputs["Roughness"].default_value = .3; q.inputs["Coat Weight"].default_value = 1
for o in body:
    n = o.name.split(".")[0]
    for sl in o.material_slots:
        if sl.material and sl.material.name.split(".")[0] == "paint": sl.material = liv
        elif sl.material and n.startswith("fw_flap") and sl.material.name.split(".")[0] in ("carbon", "gloss"): sl.material = plain_white
        elif sl.material and n.startswith("rw_") and "end" in n and sl.material.name.split(".")[0] in ("carbon", "gloss"): sl.material = liv
print("PARTS", sorted({o.name.split(".")[0] for o in body}))

# ---- the room: one seamless red sheet
def flat(name, c, rough, spec=.5):
    m = bpy.data.materials.new(name); m.use_nodes = True; q = bsdf(m); q.inputs["Base Color"].default_value = (*c, 1); q.inputs["Roughness"].default_value = rough; q.inputs["Specular IOR Level"].default_value = spec; return m
CAM = dict(cover=((-4.75, -4.25, .86), (1.02, .0, .66), 44.5, (1920, 1080)), icon=((-5.0, -3.3, .95), (.56, 0, .84), 60.5, (1024, 1024)), home=((-5.6, -3.7, 1.75), (1.05, 0, .52), 49, (1920, 1080)))[KIND]
eye, aim, lens, size = Vector(CAM[0]), Vector(CAM[1]), CAM[2], CAM[3]
view = (aim - eye); view.z = 0; view.normalize(); right = Vector((view.y, -view.x, 0))
back = 6.4 # metres from the aim point to the wall
prof = [(-14, 0)] + [(back - 2.2 + 2.2 * math.sin(t), 2.2 - 2.2 * math.cos(t)) for t in np.linspace(0, math.pi / 2, 24)] + [(back, 14)]
vs, fs = [], []
for d, z in prof:
    for s in (-24, 24): p = aim + view * d + right * s; vs.append((p.x, p.y, z))
for i in range(len(prof) - 1): fs.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
me = bpy.data.meshes.new("sweep"); me.from_pydata(vs, [], fs); me.polygons.foreach_set("use_smooth", [True] * len(fs)); sweep = bpy.data.objects.new("sweep", me); sc.collection.objects.link(sweep)
sweep.data.materials.append(flat("sweep", (.47, .007, .005) if KIND != "home" else (.006, .010, .022), .5, .3))

# ---- the name, standing on the floor behind the car
def word(text, h, d, s, depth=.30, z=0.0, space=1.0):
    c = bpy.data.curves.new("word", "FONT"); c.body = text; c.font = bpy.data.fonts.load(ROOT + "/build/cover/title.ttf"); c.size = 1; c.extrude = depth / 2; c.bevel_depth = .012; c.bevel_resolution = 2; c.space_character = space; c.align_x = "CENTER"
    o = bpy.data.objects.new("word", c); sc.collection.objects.link(o); bpy.context.view_layer.update(); y0 = min(v[1] for v in o.bound_box); hh = max(v[1] for v in o.bound_box) - y0; k = h / hh
    c.extrude, c.bevel_depth = depth / 2 / k, .012 / k
    rot = Matrix((( right.x, 0, -view.x, 0), (right.y, 0, -view.y, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    p = aim + view * d + right * s
    o.matrix_world = Matrix.Translation((p.x, p.y, z)) @ rot @ Matrix.Scale(k, 4) @ Matrix.Translation((0, -y0, 0)); o.data.materials.append(flat("letters", (.86, .85, .83), .5)); return o
if KIND == "home": word("AERO", 1.75, 3.9, .1, z=.62, space=1.08)
elif KIND == "cover": word("AERO", 2.16, 3.6, .16, z=.66, space=1.06)
else: word("AERO", 1.66, 3.2, .0, z=.92, space=.97)

# ---- wind-tunnel smoke: threads that follow the measured height of the car
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
trees = []
for o in [o for o in sc.objects if o.parent == car and o.type == "MESH"]:
    if "_hd" in o.name or not o.name.startswith(("nose", "fw_main", "fw_flap", "monocoque", "halo", "engine_cover", "ec_", "sidepods", "rw_", "rear_wing", "tail", "ck_driver", "wf_tyre", "wr_tyre")): continue
    m = o.evaluated_get(dg).data; mw = o.matrix_world; trees.append(BVHTree.FromPolygons([mw @ q.co for q in m.vertices], [tuple(p.vertices) for p in m.polygons]))
def height(x, y):
    h = 0
    for t in trees:
        r = t.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))
        if r[0]: h = max(h, r[0].z)
    return h
def thread(y, z0, gap, r=.0085):
    X = np.arange(-7.5, 12, .05); H = np.array([max(height(x, y + e) for e in (-.03, 0, .03)) if -1.6 < x < 4.6 else 0 for x in X])
    # the widest reach of the body over a short window, then smoothed, so that a thread glides over gaps
    R = 14; hull = np.array([H[max(0, i - R):i + R + 1].max() for i in range(len(H))]); z = np.maximum(z0, hull + gap)
    k = np.exp(-np.linspace(-2.4, 2.4, 45) ** 2); k /= k.sum(); z = np.convolve(np.pad(z, 22, mode="edge"), k, "valid"); z = np.maximum(z, H + .02)
    z += np.where(X > 4.2, .10 * (1 - np.exp(-(X - 4.2) / 1.2)), 0)
    c = bpy.data.curves.new("smoke", "CURVE"); c.dimensions = "3D"; c.bevel_depth = r; c.bevel_resolution = 3; s = c.splines.new("POLY"); s.points.add(len(X) - 1)
    for i, p in enumerate(s.points): p.co = (X[i], y, z[i], 1); p.radius = min(1, max(.0, (5.35 - X[i]) / 1.6))
    o = bpy.data.objects.new("smoke", c); sc.collection.objects.link(o); o.data.materials.append(SM)
SM = bpy.data.materials.new("smoke"); SM.use_nodes = True; q = bsdf(SM); q.inputs["Base Color"].default_value = (1, .50, .01, 1); q.inputs["Roughness"].default_value = .6; q.inputs["Emission Color"].default_value = (1, .50, .01, 1); q.inputs["Emission Strength"].default_value = .45
if os.environ.get("SMOKE", "1") == "1":
    for i in range(7):
        if KIND == "home": thread(1.25, .16 + i * .085, .01 + i * .02)
        else: thread(0.0, .34 + i * .15, .035 + i * .085)

# ---- markings on the tyre walls that face the camera, laid on the measured rubber
tm = bpy.data.materials.new("tyremark"); tm.use_nodes = True; q = bsdf(tm); tt = tm.node_tree.nodes.new("ShaderNodeTexImage"); tt.image = bpy.data.images.load(ROOT + "/build/cover/tyre.png"); tm.node_tree.links.new(tt.outputs["Color"], q.inputs["Base Color"]); tm.node_tree.links.new(tt.outputs["Alpha"], q.inputs["Alpha"]); q.inputs["Roughness"].default_value = .55
for kind, c, turn in (("wf_tyre", WF, STEER), ("wr_tyre", WR, 0)):
    o = [o for o in wheels if o.name.startswith(kind)][0]; m = o.data; R = max(v.co.z for v in m.vertices); R = max(R, -min(v.co.z for v in m.vertices))
    M = Matrix.Translation((c[0], -c[1], c[2])) @ Matrix.Rotation(turn, 4, "Z"); t = BVHTree.FromPolygons([Vector((v.co.x, -v.co.y, v.co.z)) for v in m.vertices], [tuple(f.vertices) for f in m.polygons])
    n, rad = 240, np.linspace(.735 * R, .915 * R, 7); vs, fs, uv = [], [], []
    for i in range(n + 1):
        a_ = 2 * math.pi * i / n + .5
        for j, q_ in enumerate(rad):
            h = t.ray_cast(Vector((q_ * math.cos(a_), -1, q_ * math.sin(a_))), Vector((0, 1, 0))); y = h[0].y if h[0] else 0; vs.append(M @ Vector((q_ * math.cos(a_), y - .0015, q_ * math.sin(a_)))); uv.append((1 - i / n, j / 6))
    for i in range(n):
        for j in range(6): k = i * 7 + j; fs.append((k, k + 1, k + 8, k + 7))
    me = bpy.data.meshes.new("mark"); me.from_pydata(vs, [], fs); l = me.uv_layers.new()
    for q_ in me.loops: l.data[q_.index].uv = uv[q_.vertex_index]
    me.polygons.foreach_set("use_smooth", [True] * len(fs)); me.materials.append(tm); sc.collection.objects.link(bpy.data.objects.new("mark", me)); print("TYRE", kind, round(R, 3))
trees.clear(); bpy.data.orphans_purge()

# ---- light: a big soft one above, a hard key from the left, a rim from behind
def area(p, to, w, h, e, c=(1, 1, 1)):
    l = bpy.data.lights.new("a", "AREA"); l.shape = "RECTANGLE"; l.size, l.size_y, l.energy, l.color = w, h, e, c; o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = p; o.rotation_euler = (Vector(to) - Vector(p)).to_track_quat("-Z", "Y").to_euler(); return o
P = lambda d, s, z: aim + view * d + right * s + Vector((0, 0, z - aim.z))
area(P(-.6, 0, 5.2), (1.2, 0, .3), 6.5, 2.0, 300); area(P(-5.5, -5.5, 4.2), (.6, 0, .4), .7, .7, 940, (1, .97, .93)); area(P(-4.5, 6.5, 1.8), (1.2, 0, .5), 1.0, 3.4, 150); area(P(1.2, 0, 6.5), P(4.5, 0, 1.5), 9, 1.5, 420)
wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True; wd.node_tree.nodes["Background"].inputs[0].default_value = (.9, .75, .72, 1); wd.node_tree.nodes["Background"].inputs[1].default_value = .12

cam = bpy.data.cameras.new("c"); cam.lens = lens; cam.clip_end = 200; o = bpy.data.objects.new("c", cam); sc.collection.objects.link(o); sc.camera = o; o.location = eye; o.rotation_euler = (aim - eye).to_track_quat("-Z", "Y").to_euler()
if KIND == "cover": cam.shift_y = .048
if KIND == "home": cam.shift_y = .03
sc.render.engine = "CYCLES"; sc.render.resolution_x, sc.render.resolution_y = size; sc.render.resolution_percentage = SCALE
cy = sc.cycles; cy.samples = SPP; cy.use_adaptive_sampling = True; cy.adaptive_threshold = .02; cy.use_denoising = True; cy.denoiser = "OPENIMAGEDENOISE"; cy.max_bounces = 6; cy.sample_clamp_indirect = 6
pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
for d in pr.devices: d.use = d.type == "METAL"
cy.device = "GPU"
sc.view_settings.view_transform = "Khronos PBR Neutral"; sc.view_settings.exposure = float(os.environ.get("EV", 0)); sc.render.image_settings.file_format = "PNG"; sc.render.filepath = OUT
print("READY", round(__import__("time").process_time(), 1), "s; triangles", sum(len(o.data.polygons) for o in sc.objects if o.type == "MESH"), flush=True)
bpy.ops.render.render(write_still=True)
