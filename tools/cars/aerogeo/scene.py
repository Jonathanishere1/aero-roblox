"""Bridge from kernel meshes to Blender objects: welding, sharp edges, shape keys, occlusion, previews."""
from .kernel import *
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# colour, metallic, roughness, coat. Preview values only: the app maps material names to its own shaders.
MATS = {
    "paint": ((.62, .012, .012), .0, .28, 1.0), "white": ((.75, .75, .74), .0, .30, 1.0), "carbon": ((.018, .018, .020), .0, .42, .35),
    "gloss": ((.010, .010, .011), .0, .14, 1.0), "black": ((.002, .002, .002), .0, .9, .0), "liner": ((.012, .012, .013), .0, .75, .0),
    "metal": ((.55, .55, .56), 1.0, .28, .0), "titanium": ((.42, .38, .34), 1.0, .32, .0), "inconel": ((.35, .24, .16), 1.0, .35, .0),
    "alloy": ((.62, .63, .65), 1.0, .38, .0), "rubber": ((.012, .012, .012), .0, .72, .0), "sidewall": ((.016, .016, .016), .0, .55, .0),
    "band": ((.75, .02, .02), .0, .5, .0), "magnesium": ((.030, .030, .034), .6, .34, .3), "disc": ((.05, .048, .046), .2, .55, .0),
    "caliper": ((.30, .30, .32), .9, .35, .0), "plank": ((.10, .075, .05), .0, .8, .0), "visor": ((.02, .02, .03), .3, .05, 1.0),
    "helmet": ((.70, .012, .012), .0, .18, 1.0), "suit": ((.40, .012, .012), .0, .85, .0), "pad": ((.035, .035, .038), .0, .85, .0),
    "core": ((.30, .30, .31), .8, .5, .0), "led": ((.9, .02, .02), .0, .4, .0), "orange": ((.8, .22, .02), .0, .45, .0), "cable": ((.85, .30, .02), .0, .5, .0),
    "screen": ((.02, .05, .06), .0, .1, 1.0), "gold": ((.80, .56, .20), 1.0, .3, .0),
    "steel": ((.60, .57, .52), 1.0, .20, .0), "foil": ((.78, .74, .66), 1.0, .28, .0), "braid": ((.34, .35, .37), .9, .45, .0), "anored": ((.55, .02, .02), 1.0, .3, .0),
    "anoblue": ((.02, .10, .55), 1.0, .3, .0), "bronze": ((.36, .20, .12), 1.0, .3, .0), "drum": ((.030, .026, .022), .1, .34, .6), "lens": ((.75, .76, .78), .1, .06, 1.0),
    "glove": ((.03, .03, .032), .0, .8, .0), "silver": ((.72, .73, .74), .9, .38, .0), "label": ((.80, .80, .78), .0, .5, .0), "display": ((.01, .02, .03), .0, .1, 1.0),
    "yellow": ((.85, .70, .03), .0, .45, .0), "green": ((.03, .45, .12), .0, .45, .0), "blue": ((.03, .18, .70), .0, .45, .0), "plastic": ((.012, .012, .013), .0, .25, 1.0), "wheelface": ((.02, .02, .021), .0, .5, .0), "strap": ((.5, .02, .02), .0, .8, .0), "mirror": ((.8, .82, .85), 1.0, .03, .0), "soot": ((.008, .007, .006), .0, .95, .0), "gap": ((.001, .001, .001), .0, 1.0, .0), "rimtint": ((.6, .02, .02), .3, .3, .5),
}


def material(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    c, met, ro, coat = MATS[name]
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Metallic"].default_value = met
    b.inputs["Roughness"].default_value = ro
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = .04
    m.diffuse_color = (*c, 1)
    return m


def weld(m, tol=2e-5):
    """Merge coincident vertices of a mesh and drop collapsed faces. Returns the index map so morphs can follow."""
    k = np.round(m.v / tol).astype(np.int64)
    _, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    faces, keep = [], []
    for i, f in enumerate(m.f):
        q = []
        for a in f:
            if a < 0:
                continue
            b = inv[a]
            if not q or q[-1] != b:
                q.append(b)
        if len(q) > 1 and q[0] == q[-1]:
            q.pop()
        if len(q) >= 3 and len(set(q)) == len(q):
            faces.append(q)
            keep.append(i)
    return first, faces, m.m[keep], m.uv[first]


def emit(name, m, morphs=None, pivot=(0, 0, 0), parent=None, angle=38, props=None, col=None):
    first, faces, mats, uv = weld(m)
    used = np.unique(np.concatenate([np.asarray(f) for f in faces]))
    remap = np.full(len(first), -1)
    remap[used] = np.arange(len(used))
    first, uv = first[used], uv[used]
    faces = [[int(remap[i]) for i in f] for f in faces]
    pv = A(pivot, float)
    v = m.v[first] - pv
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], faces)
    names = sorted(set(mats))
    for n in names:
        me.materials.append(material(n))
    ix = {n: i for i, n in enumerate(names)}
    me.polygons.foreach_set("material_index", [ix[a] for a in mats])
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()
    me.validate()
    me.set_sharp_from_angle(angle=np.radians(angle))
    if m.t.any():
        me.attributes.new("HEAT", "FLOAT", "POINT").data.foreach_set("value", m.t[first])
    ob = bpy.data.objects.new(name, me)
    (col or bpy.context.scene.collection).objects.link(ob)
    ob.location = pv
    if parent:
        ob.parent = parent
    if morphs:
        ob.shape_key_add(name="Basis", from_mix=False)
        for k, mm in morphs.items():
            if len(mm.v) != len(m.v):
                raise ValueError(f"{name}: morph {k} changed topology {len(mm.v)} vs {len(m.v)}")
            sk = ob.shape_key_add(name=k, from_mix=False)
            sk.data.foreach_set("co", (mm.v[first] - pv).ravel())
            sk.value = 0
    for k, a in (props or {}).items():
        ob[k] = a
    return ob


def bake_ao(objs, occluders=None, rays=20, dist=.55, seed=7):
    """Store ambient occlusion in a vertex colour layer. Occluders default to the baked objects themselves."""
    vs, fs, n = [], [], 0
    for o in occluders or objs:
        M = o.matrix_world
        vs += [M @ v.co for v in o.data.vertices]
        fs += [[i + n for i in p.vertices] for p in o.data.polygons]
        n += len(o.data.vertices)
    tree = BVHTree.FromPolygons(vs, fs)
    rng = np.random.default_rng(seed)
    u = (np.arange(rays) + rng.random(rays)) / rays
    ph = np.arange(rays) * 2.399963
    d = np.column_stack([np.sqrt(u) * np.cos(ph), np.sqrt(u) * np.sin(ph), np.sqrt(1 - u)])
    for o in objs:
        me = o.data
        ao = np.ones(len(me.vertices))
        W = o.matrix_world
        n_ = len(me.vertices)
        # small hardware: one vertex in five is traced, the rest take the nearest traced value
        step = 5 if o.name.split(".")[0].endswith("_hd") else 1
        for i in range(0, n_, step):
            v = me.vertices[i]
            nn = A(v.normal)
            if nn @ nn < .5:
                continue
            t = np.cross(nn, [0, 0, 1.] if abs(nn[2]) < .9 else [1., 0, 0])
            t /= np.linalg.norm(t)
            b = np.cross(nn, t)
            D = d @ np.stack([t, b, nn])
            p = W @ v.co + Vector(nn * .0035)
            hit = 0.
            for q in D:
                r = tree.ray_cast(p, Vector(q), dist)
                if r[0] is not None:
                    hit += 1 - (r[3] / dist) ** 1.5
            ao[i] = 1 - hit / rays
        if step > 1 and n_:
            from scipy.spatial import cKDTree
            P_ = np.zeros(n_ * 3)
            me.vertices.foreach_get("co", P_)
            P_ = P_.reshape(-1, 3)
            ao = ao[::step][cKDTree(P_[::step]).query(P_)[1]]
        ao = np.clip(ao, 0, 1) ** 1.1
        ht = np.zeros(n_)
        if me.attributes.get("HEAT"):
            me.attributes["HEAT"].data.foreach_get("value", ht)
        layer = me.color_attributes.get("COLOR_0") or me.color_attributes.new("COLOR_0", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", np.column_stack([ao, ht, ao, np.ones_like(ao)]).ravel())


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


VIEWS = {
    "side": ((1.45, -7.2, .95), (1.45, 0, .42), 60), "front34": ((-3.6, -2.9, 1.55), (.75, .0, .33), 50), "rear34": ((6.6, -3.0, 1.75), (2.0, 0, .40), 50),
    "top": ((1.45, .001, 8.2), (1.45, 0, 0), 60), "front": ((-6.5, 0, .75), (0, 0, .45), 80), "rear": ((9.5, 0, .85), (3, 0, .45), 80),
    "under": ((-1.9, -2.6, -1.7), (1.4, 0, .1), 45), "pod": ((-.6, -2.6, 1.0), (1.35, -.35, .36), 60), "wing": ((-2.9, -1.35, .75), (-.75, -.25, .15), 70),
    "tail": ((5.6, -1.7, 1.15), (3.45, -.1, .45), 60), "cock": ((.2, -1.7, 1.75), (1.35, 0, .65), 65), "full": ((1.42, -11.5, 1.0), (1.42, 0, .47), 68), "pu": ((.4, -2.6, 1.5), (2.45, 0, .28), 60), "fw2": ((-3.4, -.05, .75), (-.7, 0, .18), 70), "wheel": ((-.5, -2.6, .55), (0, -.75, .33), 75),
}


def studio():
    sc = bpy.context.scene
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.35, .37, .40, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .55
    for loc, e, s in (((1.5, -3.5, 5.5), 420, 4), ((-4, 3, 4), 260, 3), ((6, 3, 3.5), 260, 3)):
        l = bpy.data.lights.new("a", "AREA")
        l.energy, l.size = e, s
        o = bpy.data.objects.new("a", l)
        sc.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector((1.4, 0, .3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    me = bpy.data.meshes.new("ground")
    me.from_pydata([(-20, -20, -.05), (20, -20, -.05), (20, 20, -.05), (-20, 20, -.05)], [], [(0, 1, 2, 3)])
    g = bpy.data.materials.new("ground")
    g.use_nodes = True
    b = next(n for n in g.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (.16, .165, .17, 1)
    b.inputs["Roughness"].default_value = .55
    me.materials.append(g)
    go = bpy.data.objects.new("ground", me)
    sc.collection.objects.link(go)
    return go


def shoot(views, out, size=(1200, 640), ground=None):
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("c")
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.eevee.taa_render_samples = 24
    sc.view_settings.view_transform = "AgX"
    sc.render.image_settings.file_format = "JPEG"
    for v in views:
        loc, tgt, lens = VIEWS[v]
        co.location = loc
        co.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.lens = lens
        if ground:
            ground.hide_render = v == "under"
        sc.render.filepath = f"{out}/{v}.jpg"
        bpy.ops.render.render(write_still=True)
