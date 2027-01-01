# Makes a resource pack of people in 3D out of simple figures in a Blender file: gives them bones, lets them stand, run and
# cheer, and writes them as .glb in four levels of detail.
#
#   blender -b people.blend --python people.py -- <folder of the pack> [game=dwds] [prefix="DW person "] [only=0,1,30] [same=33:6,36:17]
#
# Each figure is one object, "<prefix><number of its sprite in the game> ...". It looks along -Y, stands on z = 0, 16 px of the
# map are one unit, and it is built of separate closed shapes: a leg, a shoe, an arm, the head. Which bone a shape hangs at
# is told by where it is. same: sprite 33 is the figure of 6. The pack only holds what is in the Blender file.
import bpy, math, os, re, sys
from mathutils import Euler, Quaternion, Vector
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
OUT = args[0]
opt = dict(a.split("=", 1) for a in args[1:])
GAME, PREFIX = opt.get("game", "dwds"), opt.get("prefix", "DW person ")
ONLY = [int(x) for x in opt["only"].split(",")] if "only" in opt else None
SAME = [tuple(map(int, x.split(":"))) for x in opt["same"].split(",")] if "same" in opt else []
LEVELS = {"high": 6000, "medium": 2500, "low": 1200, "lowest": 700}  # triangles
PX = 1 / 16
FPS = 30
os.makedirs(OUT, exist_ok=True)

# name: parent, where it turns (px)
BONES = {
    "hips": (None, (0, 0, 8.3)), "chest": ("hips", (0, 0, 10.5)), "head": ("chest", (0, .2, 15.8)),
}
for side, s in (("l", 1), ("r", -1)):
    BONES |= {f"thigh_{side}": ("hips", (s * 2.1, .1, 8.0)), f"shin_{side}": (f"thigh_{side}", (s * 2.2, 0, 4.9)), f"foot_{side}": (f"shin_{side}", (s * 2.3, .2, 2.0)),
              f"arm_{side}": ("chest", (s * 3.7, .1, 14.2)), f"hand_{side}": (f"arm_{side}", (s * 5.3, .1, 11.2))}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def shapes(me):
    """number of the closed shape of each vertex"""
    group = np.arange(len(me.vertices))
    e = np.empty(len(me.edges) * 2, int); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
    while True:
        new = group.copy()
        least = group[e].min(1)
        np.minimum.at(new, e[:, 0], least); np.minimum.at(new, e[:, 1], least)
        new = new[new]
        if (new == group).all(): return group
        group = new


def weights(me):
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3) / PX
    out = {b: np.zeros(len(co)) for b in BONES}
    group = shapes(me)
    for g in np.unique(group):
        i = np.nonzero(group == g)[0]
        p = co[i]; lo, hi = p.min(0), p.max(0); mid = (lo + hi) / 2
        side = "l" if mid[0] > 0 else "r"
        if hi[2] > 17.4: out["head"][i] = 1
        elif abs(mid[0]) > 3.6 and mid[2] > 6 and hi[2] < 16.5:                       # sleeves, forearms, hands
            if lo[2] > 9.2: out[f"arm_{side}"][i] = 1
            else: out[f"hand_{side}"][i] = 1
        elif abs(mid[0]) > 1.2 and lo[2] < 7 and hi[2] < 11.5:                        # legs
            if hi[2] < 3.2: out[f"foot_{side}"][i] = 1
            else:
                k = smooth(3.8, 6.0, p[:, 2])                                         # the knee
                out[f"thigh_{side}"][i], out[f"shin_{side}"][i] = k, 1 - k
        elif lo[2] < 7.4 and hi[2] < 10.5 and abs(mid[0]) < .5 and hi[0] - lo[0] > 8.5:    # a skirt goes a little with the legs
            low = (1 - smooth(5.5, 9, p[:, 2])) * .45
            l = smooth(-3, 3, p[:, 0])
            out["thigh_l"][i], out["thigh_r"][i], out["hips"][i] = low * l, low * (1 - l), 1 - low
        else:
            k = smooth(8.5, 12, p[:, 2])
            out["chest"][i], out["hips"][i] = k, 1 - k
    return out


# Poses: name of a bone: degrees around x (forward and back), y, z; "up", "ahead": px of the hips ---------------------------

def swing(t, back=0): return math.sin(2 * math.pi * (t + back))


def stand(t):
    b = swing(t)
    d = {"up": .12 * b, "chest": (1.2 * b, 0, 0), "head": (-1.5 * swing(t, -.1), 0, 1.5 * swing(t, .3))}
    for side, s in (("l", 1), ("r", -1)):
        d[f"arm_{side}"] = (2 * swing(t, -.12), s * (-3 - 2 * b), 0); d[f"hand_{side}"] = (-6 - 2 * b, 0, 0)
        d[f"thigh_{side}"] = (0, 0, 0)
    return d


def walk(t):
    d = {"up": .75 * abs(math.cos(2 * math.pi * t)) - .35, "hips": (4, 0, 7 * swing(t)), "chest": (5, 0, -15 * swing(t)), "head": (-7 + 2 * swing(2 * t), 0, 8 * swing(t))}
    for side, off in (("l", 0), ("r", .5)):
        s = 1 if side == "l" else -1
        a = swing(t, off)                                   # 1: this leg is in front
        up = max(0, math.cos(2 * math.pi * (t + off)))      # and now it comes forward
        d[f"thigh_{side}"] = (-8 - 46 * a, 0, 0); d[f"shin_{side}"] = (10 + 62 * up + 12 * max(0, -a), 0, 0); d[f"foot_{side}"] = (-8 * a + 22 * max(0, -a), 0, 0)
        d[f"arm_{side}"] = (48 * a + 6, s * -8, 0); d[f"hand_{side}"] = (-58 - 14 * max(0, -a), 0, 0)
    return d


def cheer(t):
    j = max(0, math.sin(2 * math.pi * t)); low = max(0, -math.sin(2 * math.pi * t))
    d = {"up": 4.5 * j - .9 * low, "chest": (4 * low - 6 * j, 0, 0), "head": (-10 * j + 4 * low, 0, 0)}
    for side, s in (("l", 1), ("r", -1)):
        d[f"arm_{side}"] = (-10, s * -(120 + 28 * j - 20 * low), 0); d[f"hand_{side}"] = (-10 - 25 * low, s * -12, 0)
        d[f"thigh_{side}"] = (-26 * low + 10 * j, s * -6 * j, 0); d[f"shin_{side}"] = (50 * low + 24 * j, 0, 0); d[f"foot_{side}"] = (-24 * low + 20 * j, 0, 0)
    return d


MOVES = {"stand": (stand, 2.4, 12), "walk": (walk, 16 / 30, 16), "cheer": (cheer, .8, 12)}  # seconds, poses


def skeleton(name):
    arm = bpy.data.armatures.new(name); o = bpy.data.objects.new(name, arm); bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o; bpy.ops.object.mode_set(mode="EDIT")
    for b, (parent, at) in BONES.items():
        e = arm.edit_bones.new(b); e.head = Vector(at) * PX; e.tail = e.head + Vector((0, 0, 2 * PX))     # all the same way, so that turning means the same for each
        if parent: e.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    o.animation_data_create()
    bpy.context.scene.render.fps = FPS
    for move, (f, seconds, n) in MOVES.items():
        act = bpy.data.actions.new(move); o.animation_data.action = act
        for k in range(n + 1):
            d = f(k / n % 1); frame = k / n * seconds * FPS
            for b in BONES:
                p = o.pose.bones[b]; p.rotation_mode = "QUATERNION"
                rest = p.bone.matrix_local.to_3x3()
                turn = Euler([math.radians(x) for x in d.get(b, (0, 0, 0))]).to_matrix()
                p.rotation_quaternion = (rest.inverted() @ turn @ rest).to_quaternion()
                p.keyframe_insert("rotation_quaternion", frame=frame)
                if b == "hips":
                    p.location = rest.inverted() @ Vector((0, 0, d.get("up", 0) * PX)); p.keyframe_insert("location", frame=frame)
        t = o.animation_data.nla_tracks.new(); t.name = move
        s = t.strips.new(move, 0, act); s.name = move
        if hasattr(s, "action_slot") and act.slots: s.action_slot = act.slots[0]
        o.animation_data.action = None
    return o


def srgb(c): return [12.92 * x if x <= .0031308 else 1.055 * x ** (1 / 2.4) - .055 for x in c[:3]]


def painted(me, name):
    """One picture with a field for each colour takes the place of the materials"""
    n = len(me.materials); size = 8
    im = bpy.data.images.new(name, size * n, size); px = np.ones((size, size * n, 4), "f4")
    for k, m in enumerate(me.materials):
        c = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value
        px[:, k * size:(k + 1) * size, :3] = srgb(c)
    im.pixels.foreach_set(px.ravel()); im.pack()
    which = np.empty(len(me.polygons), int); me.polygons.foreach_get("material_index", which)
    loops = np.empty(len(me.polygons), int); me.polygons.foreach_get("loop_total", loops)
    u = (np.repeat(which, loops) + .5) / n
    layer = me.uv_layers.new(name="UVMap"); layer.data.foreach_set("uv", np.stack([u, np.full(len(u), .5)], 1).ravel().astype("f4"))
    m = bpy.data.materials.new(name); m.use_nodes = True
    t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = im
    b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED"); m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    b.inputs["Metallic"].default_value = 0
    me.materials.clear(); me.materials.append(m)
    me.polygons.foreach_set("material_index", np.zeros(len(me.polygons), int))


figures = {}
for o in bpy.data.objects:
    m = re.match(re.escape(PREFIX) + r"(\d+)", o.name)
    if m and o.type == "MESH" and (ONLY is None or int(m[1]) in ONLY): figures[int(m[1])] = o.data
work = bpy.data.scenes.new("export"); bpy.context.window.scene = work
rig = skeleton("rig")
entries = []
for number, source in sorted(figures.items()):
    files = {}
    base = source.copy(); painted(base, f"person {number:02d}")
    for level, most in LEVELS.items():
        o = bpy.data.objects.new("figure", base.copy()); work.collection.objects.link(o)
        for x in work.objects: x.select_set(False)
        bpy.context.view_layer.objects.active = o; o.select_set(True)
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        if tris > most:
            d = o.modifiers.new("fewer", "DECIMATE"); d.ratio = most / tris; d.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=d.name)
        for b, w in weights(o.data).items():
            g = o.vertex_groups.new(name=b)
            for i in np.nonzero(w > .001)[0].tolist(): g.add([i], float(w[i]), "REPLACE")
        o.parent = rig; o.modifiers.new("rig", "ARMATURE").object = rig; rig.select_set(True)
        file = f"person_{number:02d}_{level}.glb"
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, file), export_format="GLB", use_selection=True, use_active_scene=True, export_yup=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                                  export_force_sampling=True, export_frame_step=2, export_optimize_animation_size=True, export_normals=True, export_tangents=False, export_materials="EXPORT",
                                  export_image_format="AUTO", export_skins=True, export_morph=False, export_def_bones=False, export_cameras=False, export_lights=False)
        files[level] = file, sum(len(p.vertices) - 2 for p in o.data.polygons)
        bpy.data.objects.remove(o)
    entries.append(f'      [{number}] = {{ model = {{ file = "{files["high"][0]}", medium = "{files["medium"][0]}", low = "{files["low"][0]}", lowest = "{files["lowest"][0]}",\n'
                   f'        scale = 16, animations = {{ stand = "stand", walk = "walk", cheer = "cheer" }} }} }},\n')
    for a, b in SAME:
        if b == number: entries.append(entries[-1].replace(f"[{number}]", f"[{a}]"))
    print("PERSON", number, {k: v[1] for k, v in files.items()}, flush=True)
if ONLY is None or not os.path.exists(os.path.join(OUT, "resources.lua")):
    open(os.path.join(OUT, "resources.lua"), "w", encoding="utf8", newline="\n").write("return {\n  people = {\n    %s = {\n%s    },\n  },\n}\n" % (GAME, "".join(entries)))
