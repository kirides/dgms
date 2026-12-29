# Makes the files of a 3D area for a resource pack (docs/modding.md, "Areas in 3D") out of a Blender file:
#   blender -b "Area.blend" -P tools/places3d/export.py -- area.json OUT_FOLDER [--only high] [--samples 256]
# The Blender file shows the area as the pictures of the game do: from the south, 30 degrees from above, 16 px of the
# picture for one unit. It has a collection "<Area> 1", "<Area> 2", ... for each part, a collection "Walkable" and
# "Water"; what is in other collections is left out. area.json says where the pictures of the places lie in it:
#   { area, margin, w, h, order = [picture, ...], places = { picture: place }, pics = { picture: [x, y] } }
#
# Each part becomes one mesh with one texture. The texture holds the colours of all materials together with sun, shadows
# and light from the sky (Cycles), so that the game only has to show it. For each level of detail:
#   <level>_<n>.bin   vertices (20 bytes: x, y, height as floats in px of the picture, texture place as 2 x 16 bit,
#                     normal as 4 x 8 bit), then the numbers of the corners, 16 bit each
#   <level>_<n>.jpg   its texture; of low and lowest also as .dds, see bc1.py
# and for all levels:
#   heights.bin       how high the ground is that one sees at each 4 x 4 px of the picture, one byte each
#   area.lua          what the game has to know about them
import bpy, bmesh, sys, os, json, math, struct
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bc1
from mathutils import Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
def option(name, usual):
    return args[args.index("--" + name) + 1] if "--" + name in args else usual
AREA, OUT = json.load(open(args[0])), args[1]
SAMPLES = int(option("samples", 256))
ONLY = option("only", None)
PARTS = option("parts", None)
os.makedirs(OUT, exist_ok=True)

ZK = 16 * math.cos(math.radians(30))  # px of the picture for a unit of height
W, H = AREA["w"] + 2 * AREA["margin"], AREA["h"] + 2 * AREA["margin"]
CELL, ZERO = 4, 64  # px of a cell of the heights, and what is added to them
# side of the texture; triangles for a unit of area of the ground and of other things; the fewest a thing may have; about
# how many a part may have
LEVELS = {
    "high": dict(side=2048, ground=3, other=16, least=360, most=36000),
    "medium": dict(side=1024, ground=1.6, other=7, least=160, most=16000),
    "low": dict(side=512, ground=1.4, other=3, least=70, most=8000),
    "lowest": dict(side=256, ground=.7, other=1.2, least=24, most=2600),  # what is far away on small devices
}
TO_EYE = Vector((0, -math.cos(math.radians(30)), math.sin(math.radians(30))))

scene = bpy.context.scene
name = AREA["area"]
parts = [bpy.data.collections[f"{name} {i + 1}"] for i in range(len(AREA["order"]))]
water = [o for o in bpy.data.objects if any(c.name == "Water" for c in o.users_collection)]
level = min((o.matrix_world @ v.co).z for o in water for v in o.data.vertices) if water else None

def to_px(v): return v.x * 16 + W / 2, H / 2 - v.y * 8, v.z * ZK

# Everything as meshes of its own at its place in the world, modifiers applied
def solid(o, depsgraph):
    me = bpy.data.meshes.new_from_object(o.evaluated_get(depsgraph), depsgraph=depsgraph)
    me.transform(o.matrix_world)
    if o.matrix_world.determinant() < 0: me.flip_normals()
    return me
dg = bpy.context.evaluated_depsgraph_get()
high = []
for c in parts:
    group = []
    for o in list(c.all_objects):
        if o.type not in ("MESH", "CURVE") or o.hide_render: continue
        n = bpy.data.objects.new("full " + o.name, solid(o, dg))
        group.append((n, o.name[len(c.name):].strip().rstrip("0123456789.").strip()))
    high.append(group)
for c in parts:  # the copies take their place: twice the same surface would lie in its own shadow
    for o in list(c.all_objects): o.hide_render = True
for group in high:
    for o, _ in group: scene.collection.objects.link(o)
BUILT = ("crate", "stool", "ladder", "block", "portal", "signal", "totem")  # small parts close to each other
BOXES = ("crate", "block")  # with few triangles only their hull is left, their texture shows the rest
PROPS = ("berg", "cone", "heap", "ball", "flat", "drift", "crate", "stool", "ladder", "block", "portal", "signal", "totem", "foam")

everything = bmesh.new()
for group in high:
    for o, _ in group: everything.from_mesh(o.data)
SCENE = BVHTree.FromBMesh(everything); everything.free()
# From where the game may show it: from all sides, see Land.TILT
EYES = []
for tilt in (20, 45, 75):
    for side in range(0, 360, 30):
        t, a = math.radians(tilt), math.radians(side)
        EYES.append(Vector((math.sin(a) * math.cos(t), -math.cos(a) * math.cos(t), math.sin(t))))
SPOTS = [(1 / 3, 1 / 3, 1 / 3), (.9, .05, .05), (.05, .9, .05), (.05, .05, .9), (.5, .45, .05), (.05, .5, .45), (.45, .05, .5), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)]
def seen(corners, normal):
    a, b, c = corners
    for eye in EYES:
        if normal.dot(eye) <= 0: continue
        for u, v, w in SPOTS:
            # begins a little before the face: what was made simpler lies partly inside of the original
            if SCENE.ray_cast(a * u + b * v + c * w + eye * .3 + normal * .12, eye)[0] is None: return True
    return False
# Open surfaces may be turned the wrong way round, then only their back is seen
def sort_out(bm, ground):
    gone = []; turned = []; stays = set()
    for f in bm.faces:
        co = [v.co for v in f.verts]
        if seen(co, f.normal) or ground and f.normal.z > 0: stays.add(f)
        elif seen(co, -f.normal) or ground: stays.add(f); turned.append(f)
        else: gone.append(f)
    def narrow(f): return f.calc_area() < .05 * max(e.calc_length() for e in f.edges)
    # a narrow one between others that are seen would leave a crack
    gone = [f for f in gone if not (narrow(f) and any(g in stays for e in f.edges for g in e.link_faces))]
    bmesh.ops.reverse_faces(bm, faces=turned); bmesh.ops.delete(bm, geom=gone, context="FACES")

# The light on a surface is that of its front: open ones, like the walls, are turned to where they are seen
def face_out(o):
    bm = bmesh.new(); bm.from_mesh(o.data)
    if any(len(e.link_faces) == 1 for e in bm.edges):
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # all of a piece to the same side; which one, most faces say
        def free(at, n): return any(n.dot(eye) > 0 and SCENE.ray_cast(at + n * .02 + eye * .02, eye)[0] is None for eye in EYES)
        left = set(bm.faces); wrong = []
        while left:
            piece = [left.pop()]; votes = 0
            for f in piece:
                at = f.calc_center_median(); votes += (free(at, f.normal) - free(at, -f.normal)) * f.calc_area()
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left: left.remove(g); piece.append(g)
            if votes < 0: wrong += piece
        if wrong: bmesh.ops.reverse_faces(bm, faces=wrong)
        bm.to_mesh(o.data)
    bm.free()

def heights():
    bm = bmesh.new()
    for group in high:
        for o, kind in group:
            if not any(p in o.name.lower() for p in PROPS): bm.from_mesh(o.data)
    tree = BVHTree.FromBMesh(bm); bm.free()
    cols, rows = -(-W // CELL), -(-H // CELL)
    out = bytearray(cols * rows); sea = (level if level is not None else 0) * ZK
    for j in range(rows):
        for i in range(cols):
            sx, sy = i * CELL + CELL / 2, j * CELL + CELL / 2
            at = Vector(((sx - W / 2) / 16, (H / 2 - sy) / 8, 0))
            hit = tree.ray_cast(at + TO_EYE * 200, -TO_EYE)[0]
            h = hit.z * ZK if hit else sea
            out[j * cols + i] = max(0, min(255, round(max(h, sea) + ZERO)))
    open(os.path.join(OUT, "heights.bin"), "wb").write(out)
    return cols, rows

# A copy without what is deep under water, and how many triangles it should get
def copied(o, kind, l):
    me = o.data.copy(); bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    if level is not None:  # deep under water
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < level - .35 for v in f.verts)], context="FACES")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    area = sum(f.calc_area() for f in bm.faces)
    n = len(bm.faces); bm.to_mesh(me); bm.free()
    if n == 0: return None
    small = bpy.data.objects.new("low " + o.name, me); scene.collection.objects.link(small)
    if l["least"] < 100 and any(b in kind for b in BOXES):
        bm = bmesh.new(); bm.from_mesh(me); hull = bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[g for g in bm.faces if g not in set(hull["geom"])], context="FACES")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(5), verts=bm.verts, edges=bm.edges)
        bmesh.ops.triangulate(bm, faces=bm.faces); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        n = len(bm.faces); bm.to_mesh(me); bm.free(); return small, kind, n, n
    want = area * l["ground"] if kind == "ground" else max(l["least"], 260 if any(b in kind for b in BUILT) else 0, area * l["other"] * (3 if "foam" in kind else 1))
    return small, kind, n, min(n, want)

# The grounds of two parts may end a px before each other: each gets a narrow rim
def rim(bm):
    out = {}
    edges = [e for e in bm.edges if len(e.link_faces) == 1]
    for e in edges:
        a, b = (v.co for v in e.verts); d = Vector((b.y - a.y, a.x - b.x, 0))
        if d.length < 1e-6: continue
        d.normalize()
        if d.dot(e.link_faces[0].calc_center_median() - a) > 0: d = -d
        for v in e.verts: out[v] = out.get(v, Vector()) + d
    new = bmesh.ops.extrude_edge_only(bm, edges=edges)["geom"]
    old = {tuple(v.co): d for v, d in out.items()}
    for v in new:
        if isinstance(v, bmesh.types.BMVert):
            d = old.get(tuple(v.co))
            if d and d.length > .1: v.co += d.normalized() * .12
            v.co.z -= .02
    faces = [f for f in new if isinstance(f, bmesh.types.BMFace)]
    bm.normal_update(); bmesh.ops.reverse_faces(bm, faces=[f for f in faces if f.normal.z < 0])
    bmesh.ops.triangulate(bm, faces=faces)

def reduced(small, kind, n, want):
    if want < n:
        m = small.modifiers.new("less", "DECIMATE"); m.ratio = want / n; m.use_symmetry = False
        bpy.context.view_layer.update(); g = bpy.context.evaluated_depsgraph_get()
        small.data = bpy.data.meshes.new_from_object(small.evaluated_get(g), depsgraph=g); small.modifiers.clear()
    bm = bmesh.new(); bm.from_mesh(small.data)
    sort_out(bm, kind == "ground")
    if kind == "ground": rim(bm)
    # Where the search for the full shape begins: near, but well above the ground, whose rim lies under the edge of a shore
    mark = bm.verts.layers.float.new("reach")
    for v in bm.verts: v[mark] = -.5 if kind == "ground" else .1 if any(b in kind for b in BUILT) else .25
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(small.data); bm.free()
    return small

def select(objects, active):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects: o.select_set(True)
    bpy.context.view_layer.objects.active = active

def write(o, path):
    me = o.data; me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    nrm = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", nrm); nrm = nrm.reshape(-1, 3)
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi)
    tri = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("loops", tri)
    p = co[vi]; px = np.stack([p[:, 0] * 16 + W / 2, H / 2 - p[:, 1] * 8, p[:, 2] * ZK], -1).astype("<f4")
    q = np.clip(np.round(np.stack([uv[:, 0], 1 - uv[:, 1]], -1) * 65535), 0, 65535).astype("<u2")
    n = np.clip(np.round((nrm * .5 + .5) * 255), 0, 255).astype(np.uint8); n = np.concatenate([n, np.full((len(n), 1), 255, np.uint8)], 1)
    row = np.concatenate([px.view(np.uint8).reshape(-1, 12), q.view(np.uint8).reshape(-1, 4), n], 1)
    rows, back = np.unique(row, axis=0, return_inverse=True); index = back.reshape(-1)[tri]
    # corners near each other in the file are near each other in the memory of the graphics chip
    order = np.argsort(index.reshape(-1, 3).min(1), kind="stable"); index = index.reshape(-1, 3)[order].reshape(-1)
    if len(rows) > 65535: raise SystemExit(f"{path}: {len(rows)} corners, 65535 are possible")
    with open(path, "wb") as f: f.write(rows.tobytes()); f.write(index.astype("<u2").tobytes())
    space = [float(f(px[:, k])) for f in (np.min, np.max) for k in range(3)]
    return dict(space=space, vertices=len(rows), corners=len(index), box=[float(px[:, 0].min()), float((px[:, 1] - px[:, 2]).min()), float(px[:, 0].max()), float((px[:, 1] - px[:, 2]).max())])

def prepare_cycles():
    p = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try: p.compute_device_type = kind
        except TypeError: continue
        p.refresh_devices(); found = [d for d in p.devices if d.type == kind]
        if found:
            for d in p.devices: d.use = d.type == kind
            scene.cycles.device = "GPU"; break
    scene.render.engine = "CYCLES"; scene.cycles.samples = SAMPLES; scene.cycles.use_denoising = False
    b = scene.render.bake
    b.use_selected_to_active = True; b.use_cage = True; b.max_ray_distance = 1; b.use_clear = True
    b.use_pass_direct = b.use_pass_indirect = b.use_pass_diffuse = b.use_pass_emit = True
    b.use_pass_glossy = b.use_pass_transmission = False

# All of a part as one object, as Cycles bakes from each object on its own. Its materials may go by position, not by object
def joined(group):
    copies = []
    for x, _ in group:
        c = x.copy(); c.data = x.data.copy(); scene.collection.objects.link(c); copies.append(c); x.hide_render = True
    select(copies, copies[0]); bpy.ops.object.join()
    return bpy.context.view_layer.objects.active

def pixels(image):
    a = np.empty(len(image.pixels), np.float32); image.pixels.foreach_get(a); return a.reshape(image.size[1], image.size[0], 4)

# The texels that are not `good` get the colours around them, from smaller and smaller versions of the picture
def filled(colour, good):
    levels = [(colour * good[..., None], good.astype(np.float32))]
    while levels[-1][1].shape[0] > 1:
        c, w = levels[-1]; k = w.shape[0] // 2
        c = c.reshape(k, 2, k, 2, -1).sum((1, 3)); w = w.reshape(k, 2, k, 2).sum((1, 3)); d = np.maximum(w, 1)
        levels.append((c / d[..., None], w / d))
    under = levels[-1][0]
    for c, w in reversed(levels[:-1]):
        under = under.repeat(2, 0).repeat(2, 1); under = c + under * (1 - w[..., None])
    return under

def texture(o, full, l, path):
    side = l["side"]
    image = bpy.data.images.new(os.path.basename(path), side, side); m = bpy.data.materials.new("bake"); m.use_nodes = True
    way = [bpy.data.images.new(n, side, side, float_buffer=True) for n in ("full normal", "own normal", "open")]
    for i in way: i.colorspace_settings.name = "Non-Color"
    node = m.node_tree.nodes.new("ShaderNodeTexImage"); m.node_tree.nodes.active = node
    o.data.materials.clear(); o.data.materials.append(m)
    o.data.polygons.foreach_set("material_index", [0] * len(o.data.polygons))
    cage = bpy.data.objects.new("cage", o.data.copy()); scene.collection.objects.link(cage); cage.hide_render = True
    reach = o.data.attributes["reach"].data
    for v, n in zip(cage.data.vertices, o.data.vertex_normals):
        far = reach[v.index].value; v.co += Vector((0, 0, -far)) if far < 0 else n.vector * far
    o.hide_render = False
    usual = dict(margin=0, use_cage=True, cage_object=cage.name, max_ray_distance=1)
    select([full, o], o)
    node.image = image; bpy.ops.object.bake(type="COMBINED", **usual)
    scene.cycles.samples = 1
    node.image = way[0]; bpy.ops.object.bake(type="NORMAL", normal_space="OBJECT", **usual)
    scene.cycles.samples = 16
    node.image = way[2]; bpy.ops.object.bake(type="AO", **usual)
    scene.cycles.samples = 1; select([o], o)
    node.image = way[1]; bpy.ops.object.bake(type="NORMAL", normal_space="OBJECT", margin=0, use_selected_to_active=False)
    scene.cycles.samples = SAMPLES
    # Nothing was found there, or the inside of something, or what lies under something else: that is hidden, but would show
    # as a dark rim
    there, own, free = (pixels(i)[..., :3] for i in way)
    good = (there.max(-1) > 0) & (own.max(-1) > 0) & (((there * 2 - 1) * (own * 2 - 1)).sum(-1) > 0) & (free[..., 0] > .15)
    print(f"{(own.max(-1) > 0).mean():.0%} of the texture used, {good.sum() / (own.max(-1) > 0).sum():.0%} of it good", flush=True)
    a = pixels(image); a[..., :3] = filled(a[..., :3], good); a[..., 3] = 1; image.pixels.foreach_set(a.ravel()); image.update()
    if side <= 512: bc1.write(a[::-1, :, :3] * 255, path[:-4] + ".dds")
    image.filepath_raw = path; image.file_format = "JPEG"; image.save(filepath=path, quality=92)
    for i in way + [image]: bpy.data.images.remove(i)
    bpy.data.objects.remove(cage)

for o in water: o.hide_render = True
for c in bpy.context.view_layer.layer_collection.children:
    if c.name in ("Player", "Walkable", "Edge"): c.exclude = True
prepare_cycles()
if "--skip-heights" not in args:
    cols, rows = heights()
    lines = [f"  name = {json.dumps(name)},", f"  w = {W},", f"  h = {H},", "  places = {"]
    for p in AREA["order"]:
        x, y = AREA["pics"][p]; lines.append(f"    [{AREA['places'][p]}] = {{ {x + AREA['margin']}, {y + AREA['margin']} }},")
    lines += ["  },", f'  heights = {{ file = "heights.bin", cell = {CELL}, columns = {cols}, rows = {rows}, zero = {ZERO} }},']
    if level is not None: lines.append(f"  sea = {{ height = {level * ZK:.2f}, colour = {{ {option('sea', '0.267, 0.220, 0.816')} }} }},")
    open(os.path.join(OUT, "head.txt"), "w").write("\n".join(lines) + "\n")
wholes = {}
for lname, l in LEVELS.items():
    if ONLY and lname not in ONLY.split(","): continue
    for i, group in enumerate(high):
        if PARTS and str(i + 1) not in PARTS.split(","): continue
        if i not in wholes:
            for x, kind in group:
                if kind != "ground": face_out(x); continue
                bm = bmesh.new(); bm.from_mesh(x.data)  # folded over at a shore
                bmesh.ops.reverse_faces(bm, faces=[f for f in bm.faces if f.normal.z < 0]); bm.to_mesh(x.data); bm.free()
            wholes[i] = joined(group)
        low = [x for x in (copied(o, k, l) for o, k in group) if x]
        room = l["most"]; cap = 1e9  # when it is too much, the largest things get less
        for k, want in enumerate(sorted(w for _, _, _, w in low)):
            if want * (len(low) - k) > room: cap = room / (len(low) - k); break
            room -= want
        low = [reduced(o, k, n, min(want, cap)) for o, k, n, want in low]
        select(low, low[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active
        while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="uv"); o.data.shade_smooth(); o.data.set_sharp_from_angle(angle=math.radians(40))
        select([o], o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0, area_weight=0, scale_to_bounds=False)
        bpy.ops.uv.select_all(action="SELECT"); bpy.ops.uv.pack_islands(margin_method="FRACTION", margin=1.5 / l["side"], rotate=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        info = write(o, os.path.join(OUT, f"{lname}_{i + 1}.bin"))
        o.hide_render = True
        texture(o, wholes[i], l, os.path.join(OUT, f"{lname}_{i + 1}.jpg"))
        box = ", ".join(f"{math.floor(v) if k < 2 else math.ceil(v)}" for k, v in enumerate(info["box"]))
        space = ", ".join(f"{math.floor(v) if k < 3 else math.ceil(v)}" for k, v in enumerate(info["space"]))
        small = f', compressed = "{lname}_{i + 1}.dds"' if l["side"] <= 512 else ""
        line = f'{{ file = "{lname}_{i + 1}.bin", texture = "{lname}_{i + 1}.jpg", vertices = {info["vertices"]}, corners = {info["corners"]}, box = {{ {box} }}, space = {{ {space} }}{small} }}'
        open(os.path.join(OUT, f"{lname}_{i + 1}.txt"), "w").write(line)
        print("PART", lname, i + 1, info["corners"] // 3, "triangles", info["vertices"], "corners", flush=True)
        bpy.data.objects.remove(o)

# Parts can be made by several runs at a time (--only, --parts): the one that ends last writes the list
head = os.path.join(OUT, "head.txt"); have = {}
for l in LEVELS:
    files = [os.path.join(OUT, f"{l}_{i + 1}.txt") for i in range(len(parts))]
    if all(os.path.exists(f) for f in files): have[l] = [open(f).read() for f in files]
if have and os.path.exists(head):
    text = "return {\n" + open(head).read()
    for l, rows in have.items(): text += f"  {l} = {{\n" + "".join(f"    {r},\n" for r in rows) + "  },\n"
    open(os.path.join(OUT, "area.lua"), "w").write(text + "}\n")
print("DONE")
