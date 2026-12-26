"""Export every component as GLB. usage: python build_all.py out_dir team[,team] [--common] [--wheels] [--no-team]
--common adds the shared parts, --wheels the wheel sets, --no-team skips the team parts (used to split the work between processes)."""
import sys, os, json, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aerogeo.scene import *
from aerogeo import car
from aerogeo.teams import TEAMS, CATEGORIES

out, teams = sys.argv[1], [t for t in sys.argv[2].split(",") if t]
os.makedirs(out, exist_ok=True)
RAYS = int(os.environ.get("AO_RAYS", 16))


def export(obs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
        o.data.color_attributes.active_color = o.data.color_attributes["COLOR_0"]
        o.data.color_attributes.render_color_index = 0
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=False, export_texcoords=False, export_tangents=False,
                              export_morph=True, export_morph_normal=True, export_animations=False, export_skins=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True, export_extras=False, export_cameras=False, export_lights=False)


def metrics(obs):
    """Frontal, plan and wetted area plus bounding box from the actual triangles (projected areas counted once by rasterising)."""
    r = {}
    for o in obs:
        me = o.data
        v = np.zeros(len(me.vertices) * 3)
        me.vertices.foreach_get("co", v)
        v = v.reshape(-1, 3) + A(o.location)
        me.calc_loop_triangles()
        t = np.zeros(len(me.loop_triangles) * 3, int)
        me.loop_triangles.foreach_get("vertices", t)
        t = t.reshape(-1, 3)
        a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
        n = np.cross(b - a, c - a) / 2
        r[o.name] = dict(wet=round(float(np.linalg.norm(n, axis=1).sum()), 4), tris=len(t), lo=v.min(0).round(4).tolist(), hi=v.max(0).round(4).tolist())
    return r


def project(obs, axis, h=.004):
    """Silhouette area along an axis by scan conversion of triangles into a boolean grid."""
    i, j = [k for k in range(3) if k != axis]
    W = np.zeros((int(5.8 / h), int(2.2 / h)), bool)
    off = A([-1.5, -1.1, -.1])
    for o in obs:
        me = o.data
        v = np.zeros(len(me.vertices) * 3)
        me.vertices.foreach_get("co", v)
        v = (v.reshape(-1, 3) + A(o.location) - off) / h
        me.calc_loop_triangles()
        t = np.zeros(len(me.loop_triangles) * 3, int)
        me.loop_triangles.foreach_get("vertices", t)
        p = v[t.reshape(-1, 3)][:, :, [i, j]]
        # sample each triangle with enough barycentric points
        L = np.max(np.abs(p - np.roll(p, 1, 1)), axis=(1, 2))
        for lo, hi, n in ((0, 1.5, 2), (1.5, 4, 5), (4, 12, 14), (12, 40, 44), (40, 1e9, 160)):
            q = p[(L >= lo) & (L < hi)]
            if not len(q):
                continue
            u, w = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, n + 1))
            k = u + w <= 1.0001
            u, w = u[k], w[k]
            for s in range(0, len(q), 4000):
                z = q[s:s + 4000]
                pt = z[:, None, 0] * (1 - u - w)[None, :, None] + z[:, None, 1] * u[None, :, None] + z[:, None, 2] * w[None, :, None]
                g = np.clip(pt.astype(int).reshape(-1, 2), 0, [W.shape[0] - 1, W.shape[1] - 1])
                W[g[:, 0], g[:, 1]] = True
    return round(float(W.sum() * h * h), 4)


rep = {}
arg = lambda k: k in sys.argv
if arg("--wheels"):
    t0 = time.time()
    for st in (os.environ["STYLE"].split(",") if os.environ.get("STYLE") else car.STYLES):
        reset()
        w = car.place(car.wheels(st))
        bpy.context.view_layer.update()
        for k in ("wf_", "wr_"):
            g = [o for o in w if o.name.startswith(k)]
            bake_ao(g, g, RAYS, .25)
        export(w, f"{out}/wheels_{st}.glb")
    print(f"wheels: {time.time() - t0:.1f} s, {sum(len(o.data.vertices) for o in w)} vertices", flush=True)
for team in teams:
    if arg("--no-team") and not arg("--common"):
        break
    t0 = time.time()
    reset()
    com = car.place(car.common())
    cats = {c: car.place(car.component(team, c)) for c in CATEGORIES}
    bpy.context.view_layer.update()
    every = com + [o for c in cats.values() for o in c]
    if not arg("--no-team"):
        # closed bodywork ignores the machinery behind it, so a pipe near the skin leaves no smudge
        own = [o for c in cats.values() for o in c]
        skin = [o for o in own if o.name.startswith(("sidepods", "sp_", "engine_cover", "ec_"))]
        bake_ao(skin, [o for o in every if not o.name.startswith(("pu_", "radiators", "fs_inboard", "rs_inboard"))], RAYS)
        bake_ao([o for o in own if o not in skin], every, RAYS)
        rep[team] = {}
        for c, obs in cats.items():
            export(obs, f"{out}/{team}_{c}.glb")
            rep[team][c] = dict(parts=metrics(obs), front=project(obs, 0), plan=project(obs, 2), side=project(obs, 1))
    if arg("--common") and team == teams[0]:
        bake_ao(com, every, RAYS)
        export(com, f"{out}/common.glb")
        rep["common"] = dict(parts=metrics(com), front=project(com, 0), plan=project(com, 2), side=project(com, 1))
    print(f"{team}: {time.time() - t0:.1f} s, {sum(len(o.data.vertices) for o in every)} vertices", flush=True)
if rep:
    json.dump(rep, open(f"{out}/metrics_{'common' if arg('--no-team') else teams[0]}.json", "w"), separators=(",", ":"))
