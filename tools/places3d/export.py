# Makes the files of a 3D area for a resource pack (docs/modding.md, "Areas in 3D") out of a Blender file:
#   blender -b "Area.blend" -P tools/places3d/export.py -- area.json OUT_FOLDER --plan
#   blender -b "Area.blend" -P tools/places3d/export.py -- area.json OUT_FOLDER --shared
#   blender -b "Area.blend" -P tools/places3d/export.py -- area.json OUT_FOLDER --parts 1,2 [--only high] [--samples 256] [--draft]
# The first looks at the whole area: the heights, and plan.json with a fingerprint of each part. The second is for things
# that share a mesh, see below. The third loads only what is near these parts and makes them. batch.py does both for several areas, and only what has changed.
# The Blender file shows the area as the pictures of the game do: from the south, 30 degrees from above, 16 px of the
# picture for one unit. It has a collection "<Area> 1", "<Area> 2", ... for each part, a collection "Walkable" and
# "Water"; what is in other collections is left out. area.json says where the pictures of the places lie in it:
#   { area, margin, w, h, order = [picture, ...], places = { picture: place, or [place, ...] that share it }, pics = { picture: [x, y] } }
# and, where it is not as usual:
#   scene: the scene of the file; parts: [[collection, ...], ...]: what each part is made of
#   shift: [x, y] px that the middle of the world is away from the middle of the picture
#   around: collections with what lies around the maps, like trees and rocks up to the horizon. What is near is shown:
#           large things as parts of their own, things that are there many times share one small mesh each
#   behind: collections with what only the camera behind the player needs, like mountains at the horizon or the roof of a cave:
#           the others would see it from above. Parts of their own, one for each "map <place>", or picture, at the end of the names in it,
#           which is then seen only in that place, unless behind_all is true. They neither get shadow and light from the rest nor throw any on it
#   groups: 8: of what is there many times, so many times 300 are shown, 4 times if nothing is said
#   group: 60: so many instead of 300 in each part, for things that have many corners even when they are simple
#   floor: [columns, rows]: into so many parts a painted "Water" is cut, which is no water then but the ground
#   farms: { picture: number }: instead of places, for the picture of a farm
#   fine: 2.5: so many times the usual triangles, for a room, of which only one is shown at a time
#         { level: 2.5, ... } for each level
#   whole: [part of a name, ...]: these keep all of their triangles
#   melded: [part of a name, ...]: thinned out as a whole, for ground with cliffs of many pieces: else the cliffs are left out first
#   layers: [start of a name, ...]: materials of what lies flat on the ground, like cracks and rubble: baked into the texture of what is
#           below, even where a patch of it is larger than the slabs under it
#   drums: [part of a name, ...]: these upright columns keep each drum on all levels but high, with fewer sides
#   boxes: [part of a name, ...]: for low and lowest the stones on these walls become boxes, and thin ribs go
#   sharp: 2: textures of low and lowest have sides so many times as long, for a small area with fine paint
#   moved: { number of a part: [place, x, y, w, h, dx, dy] }: while the player is in this place, the part lies dx, dy px away
#           from where it is else, and so does the ground in that part of the picture. For a place whose halves the landscape
#           has further apart than the picture
#   skip: [part of a name, ...]: these objects are left out, as those that come and go with the story
#   tint: { but: [number of a part, ...], times, plus: [r, g, b] }: colour * times + plus, for a place whose picture lies like
#           glass on the one behind it
#   ways: [[place, place], ...]: a way joins them that is longer than what the pictures show, like a bridge
#   sea: false: "Water" is left out; or the name of another collection that is the sea
#   fluids: { name of a material: { "colour": [r, g, b], "bright": [r, g, b], "fall": true } }: what is made of it moves in the
#         game and is no part of the baked ones. fall: it runs down, else it is a surface as of a pool.
#         "kind": "glass": it throws no shadow either. "kind": "glow", with "bulbs": how many shine along a cable, with "uv":
#         the name of its texture coordinates, which are taken as they are, and with "level": that of a shared mesh to take
#   floors: [[x, y, height], ...]: px of the area without its margin, where the floor is another one than what one sees there
#           or [[[x, y], ...], height]: inside of this outline, like a strip along the edge of a cliff that one comes near to
#   backs: { place: "rrggbb" }: the colour behind everything there, where it is another one than in the game
#   facing: [name, ...]: objects with this in their name look the right way already, like the tall walls of a closed room,
#         whose backs stand in the open and can be seen from more sides
#   under: true: what one sees only from below stays, like the ceiling under a roof, where the player comes close to it
#   keep: [part of a name, ...]: what is made of these materials stays, even where it seems to be hidden, like the dark gaps
#         between the logs of a wall
#   sheets: what lies around the maps as one cloth, like the leaves of a forest seen from above: none of its pieces is left out
#   flat: { level: units }: how far what is painted on may lie before what is behind it, to be left to the texture
#         0.015 or 0.08 if nothing is said
#   paint: { level: [part of a name, ...] }: these objects are only in the texture of what is right behind them, less than .45 units,
#         like the many plates of a hull, which would fall apart when thinned out
#   alone: true: no map throws light or shadow on another, where high ones stand close to each other and their pictures know nothing of it
#   only, except: { number of a part: [place, ...] }: it is shown while the player is there, or is not there
#
# Things whose mesh is called "lib <something> high" are the same wherever they stand, like trees and boxes. They have meshes
# with "medium", "low" and "lowest" at the end as well, which are taken as they are. All of these lie in one texture that
# holds their colours without light, and the copies are parts of their own, which hold the light at each corner.
# Those in the collection "Story" called "sprite <number> <place>" stand for a sprite that is there only at times, like a rock
# in the way: each is a part of its own that the game shows instead of that sprite.
#
# Each part becomes one mesh with one texture. The texture holds the colours of all materials together with sun, shadows
# and light from the sky (Cycles), so that the game only has to show it. For each level of detail:
#   <level>_<n>.bin   vertices (20 bytes: x, y, height as floats in px of the picture, texture place as 2 x 16 bit,
#                     normal as 4 x 8 bit), then the numbers of the corners, 16 bit each
#   <level>_<n>.jpg   its texture; of low and lowest also as .dds, see bc1.py
#   shared_<level>.jpg  that of all things that share a mesh. In their parts, the light is where the normal is else: half of
#                     what the colours are multiplied with, and 0
# and for all levels:
#   heights.bin       how high the ground is that one sees at each 4 x 4 px of the picture, one byte each
#   area.lua          what the game has to know about them
import time
import bpy, bmesh, sys, os, json, math, struct, hashlib
import numpy as np
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bc1, planes
from mathutils import Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
def option(name, usual):
    return args[args.index("--" + name) + 1] if "--" + name in args else usual
AREA, OUT = json.load(open(args[0])), args[1]
SAMPLES = int(option("samples", 256))
ONLY = option("only", None)
TIMES = "--times" in args  # says how long each step takes, and how much memory
began = time.time()
def step(what):
    if not TIMES: return
    used = ""
    if os.name == "nt":
        import ctypes
        c = (ctypes.c_size_t * 10)(); ctypes.windll.kernel32.K32GetProcessMemoryInfo(ctypes.c_void_p(-1), c, 80); used = f", {c[9] / 2 ** 30:.2f} GB, at most {c[8] / 2 ** 30:.2f}"
    print(f"STEP {time.time() - began:.1f} s{used}: {what}", flush=True)
PLAN = "--plan" in args
SHARED = "--shared" in args
PARTS = [int(k) for k in option("parts", "").split(",") if k]  # from 1
DRAFT = "--draft" in args  # to look at: a smaller texture
VERSION = 19  # one more when parts come out differently than before, so that all of them are made again
if not PLAN and not PARTS and not SHARED: raise SystemExit("--plan, --shared or --parts is needed")
os.makedirs(OUT, exist_ok=True)

ZK = 16 * math.cos(math.radians(30))  # px of the picture for a unit of height
W, H = AREA["w"] + 2 * AREA["margin"], AREA["h"] + 2 * AREA["margin"]
CELL = 4  # px of a cell of the heights
# side of the texture; triangles for a unit of area of the ground and of other things; the fewest a thing may have; about
# how many a part may have
LEVELS = {
    "high": dict(flat=.015, side=2048, ground=3, other=16, least=360, most=36000),
    "medium": dict(flat=.08, side=1024, ground=1.6, other=7, least=160, most=16000),
    "low": dict(flat=.08, side=512, ground=1.4, other=3, least=70, most=12000),
    "lowest": dict(flat=.08, side=256, ground=.7, other=1.2, least=24, most=3500),  # what is far away on small devices
}
if DRAFT: LEVELS["high"]["side"] = 1024
for n in ("low", "lowest"): LEVELS[n]["side"] *= AREA.get("sharp", 1)
for n, l in LEVELS.items():
    by = AREA.get("fine", 1); by = by.get(n, 1) if isinstance(by, dict) else by
    for k in ("ground", "other", "least", "most"): l[k] = l[k] * by
for n, l in LEVELS.items(): l["flat"] = AREA.get("flat", {}).get(n, l["flat"]); l["paint"] = AREA.get("paint", {}).get(n, [])
for n, l in LEVELS.items(): l["packed"] = n in ("low", "lowest")
TO_EYE = Vector((0, -math.cos(math.radians(30)), math.sin(math.radians(30))))

if "scene" in AREA: bpy.context.window.scene = bpy.data.scenes[AREA["scene"]]
scene = bpy.context.scene
name = AREA["area"]
parts = [[bpy.data.collections[c] for c in p] for p in AREA.get("parts") or [[f"{name} {i + 1}"] for i in range(len(AREA["order"]))]]
holds = {}  # name of an object -> names of the collections it is in: Blender looks through all of them each time it is asked
for c in bpy.data.collections:
    for o in c.objects: holds.setdefault(o.name, []).append(c.name)
def within(o, *names): return any(c.split(".")[0] in names for c in holds.get(o.name, ()))
FLOOR = AREA.get("floor", 0)
SEA = AREA.get("sea", True)
water = [o for o in bpy.data.objects if (SEA if isinstance(SEA, str) else "Water") in holds.get(o.name, ())] if SEA or FLOOR else []
level = min((o.matrix_world @ v.co).z for o in water for v in o.data.vertices) if water else None
CX, CY = W / 2 + AREA.get("shift", [0, 0])[0], H / 2 + AREA.get("shift", [0, 0])[1]  # px of the middle of the world
def ground_at(sx, sy): return Vector(((sx - CX) / 16, (CY - sy) / 8, 0))  # what has no height at this px of the picture

# What one would see through water and glass is missing in what is baked, they would become grey: here they are solid
for m in bpy.data.materials:
    if not m.use_nodes or not any(w in m.name.lower() for w in ("water", "glass", "river")): continue
    for n in [n for n in m.node_tree.nodes if n.type == "MIX_SHADER"]:
        kinds = {i.links[0].from_node.type: i.links[0].from_socket for i in n.inputs[1:] if i.links}
        if set(kinds) != {"BSDF_TRANSPARENT", "BSDF_PRINCIPLED"}: continue
        for to in [l.to_socket for l in n.outputs[0].links]: m.node_tree.links.new(kinds["BSDF_PRINCIPLED"], to)

# Everything as meshes of its own at its place in the world, modifiers applied
def solid(o, depsgraph):
    me = bpy.data.meshes.new_from_object(o.evaluated_get(depsgraph), depsgraph=depsgraph)
    me.transform(o.matrix_world)
    if o.matrix_world.determinant() < 0: me.flip_normals()
    return me
dg = bpy.context.evaluated_depsgraph_get()
high = []
walkable = [o for o in scene.objects if within(o, "Walkable")]
for o in scene.objects:
    if within(o, "Player", "Walkable", "Edge", "People"): o.hide_render = True
# What only the camera behind the player sees: hidden from everything else, and copied before it is thrown away with that
# The places of a number in the name of an object: it is one itself, or that of a picture
def places_of(n):
    every = {k: v if isinstance(v, list) else [v] for k, v in AREA.get("places", {}).items()}
    return [n] if any(n in v for v in every.values()) else every.get(str(n), [n])
class Behind:
    def __init__(b, place, objects): b.place, b.objects = place, objects
behinds = []
for c in AREA.get("behind", []):
    these = {}
    for o in sorted(bpy.data.collections[c].all_objects, key=lambda o: o.name):
        if o.type not in ("MESH", "CURVE") or o.hide_render or any(w in o.name for w in AREA.get("skip", [])): continue
        these.setdefault(int(o.name.split(" map ")[-1].split()[0]) if " map " in o.name and not AREA.get("behind_all") else None, []).append(o); o.hide_render = True
    for place in sorted(these, key=str):
        full = [bpy.data.objects.new("behind " + o.name, solid(o, dg)) for o in these[place]]
        for o in full: o.use_fake_user = True
        behinds.append(Behind(place, full))
def box_of(objects):
    co = [o.matrix_world @ Vector(c) for o in objects for c in o.bound_box]
    return [f(c[j] for c in co) for f in (min, max) for j in (0, 1, 2)] if co else None
# Does this throw light or shadow on a part? The higher above it, the further it reaches
def reaches(box, part): return max(part[0] - box[3], box[0] - part[3], part[1] - box[4], box[1] - part[4]) < 6 + min(39, 2 * max(0, box[5] - part[2]))
plan = None if PLAN else json.load(open(os.path.join(OUT, "plan.json")))
wanted = [plan["parts"][k - 1]["box"] for k in PARTS] if plan else []
everywhere = PLAN or any(plan["parts"][k - 1]["kind"] == "around" for k in PARTS)
def needed(o):
    if everywhere: return True
    box = box_of([o]); return any(w and reaches(box, w) for w in wanted)
# What shares a mesh with others: where it is, and in which part. (In a collection that is switched off, matrix_world is not set)
class Copy:
    def __init__(c, o, part):
        c.o, c.name, c.part, c.base = o, o.name, part, o.data.name.rsplit(" high", 1)[0]
        c.sprite = int(o.name.split()[1]) if o.name.startswith("sprite ") and within(o, "Story") else None
        c.at = o.matrix_world.copy() if o.parent else o.matrix_basis.copy()
        co = [c.at @ Vector(q) for q in o.bound_box]; c.box = [f(q[j] for q in co) for f in (min, max) for j in (0, 1, 2)]
copies = {}  # name -> Copy
def is_shared(o): return o.type == "MESH" and o.data.name.startswith("lib ") and " high" in o.data.name
def mesh_of(base, lname): return bpy.data.meshes.get(f"{base} {lname}") or bpy.data.meshes[f"{base} high"]
# What flows: (material, part) -> triangles, each as three points
FLUIDS, flowing = AREA.get("fluids", {}), {}
wetted = {}  # the same -> the texture coordinates of these points
def flows(o): return o.type == "MESH" and any(m and m.name in FLUIDS for m in o.data.materials)
def dry(me, keep=None, at=None):  # takes them out of a mesh into keep: part; is anything left?
    bm = bmesh.new(); bm.from_mesh(me); names = [m.name if m else "" for m in me.materials]
    wet = [f for f in bm.faces if f.material_index < len(names) and names[f.material_index] in FLUIDS]
    if keep is not None:
        turned = at is not None and at.determinant() < 0
        for f in wet:
            name = names[f.material_index]; uv = bm.loops.layers.uv.get(FLUIDS[name].get("uv", "")); l = list(f.loops)[::-1 if turned else 1]
            v = [tuple(at @ x.vert.co if at else x.vert.co) for x in l]; t = [tuple(x[uv].uv) if uv else (0, 0) for x in l]
            for j in range(1, len(v) - 1):
                flowing.setdefault((name, keep), []).append((v[0], v[j], v[j + 1])); wetted.setdefault((name, keep), []).append((t[0], t[j], t[j + 1]))
    bmesh.ops.delete(bm, geom=wet, context="FACES"); n = len(bm.faces); bm.to_mesh(me); bm.free(); return n > 0
# Of what shares a mesh: what flows goes out of it, and stays in the scene for its light. Is anything of it left?
def share(o, k):
    if not flows(o): copies[o.name] = Copy(o, k); return
    c = Copy(o, k); of = [m.name for m in o.data.materials if m and m.name in FLUIDS]
    if PLAN:
        for level in sorted({FLUIDS[m].get("level", "high") for m in of}):
            me = mesh_of(c.base, level).copy(); others = {m: FLUIDS.pop(m) for m in list(FLUIDS) if FLUIDS[m].get("level", "high") != level}
            dry(me, k, c.at); FLUIDS.update(others); bpy.data.meshes.remove(me)
    glows = [m for m in of if FLUIDS[m].get("kind") == "glow"]
    if glows and c.base not in shining:
        me = o.data.copy(); me.name = "shine " + c.base; bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if me.materials[f.material_index].name not in glows], context="FACES"); bm.to_mesh(me); bm.free(); shining[c.base] = me
    if glows: x = bpy.data.objects.new("shine " + o.name, shining[c.base]); x.matrix_world = c.at; scene.collection.objects.link(x)
    left = [m for m in o.data.materials if m and m.name not in FLUIDS]
    if left: copies[o.name] = c; soaked.add(c.base)
    else: o.hide_render = True
shining, soaked = {}, set()
def parted(me, k): return dry(me, k if PLAN else None)  # is anything left?
def copy_of(o, kind): return bpy.data.objects.new("full " + o.name, solid(o, dg)), kind
used = {}  # name -> object
extra = [o for o in scene.objects if within(o, "Terminals")]
for k, p in enumerate(parts):
    group = []
    for o in extra:  # "... map 131 terminal": belongs to that picture
        at = o.name.split(" map ")[-1].split()[0]; order = AREA["order"]
        if k == max([j for j, q in enumerate(order) if q.startswith(at)], default=0):
            if is_shared(o): share(o, k); continue
            used[o.name] = o
            if needed(o): group.append(copy_of(o, "terminal"))
    for c in p:
        for o in list(c.all_objects):
            if any(w in o.name for w in AREA.get("skip", [])): o.hide_render = True  # nor its shadow and its light
            if o.type not in ("MESH", "CURVE") or o.hide_render or o.name in used or o.name in copies: continue
            if is_shared(o): share(o, k); continue
            if flows(o) and all(m and m.name in FLUIDS for m in o.data.materials):  # stays as it is, for its light
                if PLAN: me = solid(o, dg); parted(me, k); bpy.data.meshes.remove(me)
                if all(FLUIDS[m.name].get("kind") == "glass" for m in o.data.materials): o.hide_render = True
                continue
            used[o.name] = o
            if flows(o) and needed(o):
                n = copy_of(o, o.name.removeprefix(c.name).strip().rstrip("0123456789.").strip())
                if parted(n[0].data, k): group.append(n)
                continue
            if needed(o): group.append(copy_of(o, o.name.removeprefix(c.name).strip().rstrip("0123456789.").strip()))
    high.append(group)

for base in soaked:
    for lname in LEVELS:
        if f"{base} {lname}" in bpy.data.meshes: dry(bpy.data.meshes[f"{base} {lname}"])
for o in bpy.data.objects:
    if within(o, "Story") and is_shared(o) and o.name.startswith("sprite "): copies[o.name] = Copy(o, None)

step("copies")
# What lies around the maps, as far as one can see it
AROUND, GRID = 45, 16  # units around the maps
def outside(x, y): return math.hypot(max(abs(x - (W / 2 - CX) / 16) - W / 32, 0), max(abs(y - (CY - H / 2) / 8) - H / 16, 0))
def cut(me):  # to what is near, and the large faces of far land into smaller ones, so that this can be told
    bm = bmesh.new(); bm.from_mesh(me)
    for at, no in ((((W / 2 - CX) / 16 + k * (W / 32 + AROUND), 0, 0), (k, 0, 0)) for k in (-1, 1)):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=no, clear_outer=True)
    for at, no in (((0, (CY - H / 2) / 8 + k * (H / 16 + AROUND), 0), (0, k, 0)) for k in (-1, 1)):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=no, clear_outer=True)
    n = len(bm.faces); bm.to_mesh(me); bm.free()
    return n > 0
lands, many = [], {}  # objects; mesh -> [objects]
for c in AREA.get("around", []):
    for o in list(bpy.data.collections[c].all_objects):
        if any(w in o.name for w in AREA.get("skip", [])): o.hide_render = True
        if o.type not in ("MESH", "CURVE") or o.hide_render or o.name in used or o.name in copies: continue
        if is_shared(o):
            at = Copy(o, None)
            if outside(at.at.translation.x, at.at.translation.y) < AROUND: copies[o.name] = at
            else: o.hide_render = True
            continue
        used[o.name] = o
        if o.data.users > 1 and o.dimensions.length < 40:
            at = o.matrix_world.translation
            if outside(at.x, at.y) < AROUND: many.setdefault(o.data.name, []).append(o)
            continue
        if not needed(o): continue
        kind = "around sheet" if o.name in AREA.get("sheets", []) else "around"; n = copy_of(o, kind)[0]
        if cut(n.data): lands.append((n, kind))
        else: bpy.data.objects.remove(n)
if FLOOR and water:
    n, kind = copy_of(max(water, key=lambda o: (o.matrix_world @ o.data.vertices[0].co).z), "ground"); cut(n.data)
    lo, hi = [[f(v.co[k] for v in n.data.vertices) for k in (0, 1)] for f in (min, max)]
    for k in range(FLOOR[0] * FLOOR[1]):
        o = bpy.data.objects.new(f"full floor {k}", n.data.copy()); bm = bmesh.new(); bm.from_mesh(o.data)
        for axis, j in ((0, k % FLOOR[0]), (1, k // FLOOR[0])):
            for side, no in ((j, -1), (j + 1, 1)):
                if 0 < side < FLOOR[axis]:
                    at = [0, 0, 0]; at[axis] = lo[axis] + (hi[axis] - lo[axis]) * side / FLOOR[axis]; normal = [0, 0, 0]; normal[axis] = no
                    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=normal, clear_outer=True)
        if len(bm.faces): bm.to_mesh(o.data); high.append([(o, "ground")])
        bm.free()
    bpy.data.objects.remove(n)
MAPS = len(high)
if lands or plan and len(plan["parts"]) > MAPS and plan["parts"][MAPS]["kind"] == "around": high.append(lands)
if plan:
    for c in copies.values():
        if not everywhere and not any(w and reaches(c.box, w) for w in wanted): c.o.hide_render = True
    copies = {n: c for n, c in copies.items() if not c.o.hide_render}
for o in used.values(): o.hide_render = True  # the copies take their place: twice the same surface would lie in its own shadow
if plan:
    # With thousands of objects, each step takes seconds: what the copies stand for goes. Of what is there many times one stays
    # as a model, and where the others are
    alone = not any(plan["parts"][k - 1]["kind"] == "crowd" for k in PARTS)
    spots_of = {} if alone else {o.name: o.matrix_world.copy() for things in many.values() for o in things}
    stay = set() if alone else {things[0].name for things in many.values()}
    bpy.data.batch_remove([o for o in scene.objects if o.hide_render and o.type in ("MESH", "CURVE") and o.name not in stay and o not in water])
    many = {} if alone else {m: things[:1] for m, things in many.items()}
for group in high:
    for o, _ in group: scene.collection.objects.link(o)
if plan: bpy.data.orphans_purge(do_recursive=True)
BUILT = ("crate", "stool", "ladder", "block", "portal", "signal", "totem")  # small parts close to each other
THIN = ("ladder", "rail", "fence", "gate", "bridge", "pole", "rope")  # nothing would be left of them with few triangles
WAYS = ("bridge", "plank")  # all of their boards are shown, as there is nothing under them
BOXES = ("crate", "block")  # with few triangles only their hull is left, their texture shows the rest; heaps too
PROPS = ("berg", "cone", "heap", "ball", "flat", "drift", "crate", "stool", "ladder", "block", "portal", "signal", "totem", "foam")

# Where two grounds meet, or the steps of one, their walls may lie in one plane
step(f"{planes.apart([o for group in high[:MAPS] for o, kind in group if kind == 'ground'])} points of walls moved apart")
everything = bmesh.new()
for group in high[:MAPS]:
    for o, _ in group: everything.from_mesh(o.data)
SCENE = BVHTree.FromBMesh(everything); everything.free()
step("tree")
# From where the game may show it: from all sides, see Land.TILT
EYES = []
for tilt in (20, 45, 75):
    for side in range(0, 360, 30):
        t, a = math.radians(tilt), math.radians(side)
        EYES.append(Vector((math.sin(a) * math.cos(t), -math.cos(a) * math.cos(t), math.sin(t))))
SPOTS = [(1 / 3, 1 / 3, 1 / 3), (.9, .05, .05), (.05, .9, .05), (.05, .05, .9), (.5, .45, .05), (.05, .5, .45), (.45, .05, .5), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)]
BELOW = [Vector((math.sin(a) * .9, -math.cos(a) * .9, -.44)) for a in (math.radians(s) for s in range(0, 360, 45))] if AREA.get("under") else []
def seen(corners, normal):
    a, b, c = corners
    for eye in EYES + BELOW:
        if normal.dot(eye) <= 0: continue
        for u, v, w in SPOTS:
            # begins a little before the face: what was made simpler lies partly inside of the original
            if SCENE.ray_cast(a * u + b * v + c * w + eye * .3 + normal * .12, eye)[0] is None: return True
    return False
# Open surfaces may be turned the wrong way round, then only their back is seen
def kept(o): return {k for k, s in enumerate(o.material_slots) if s.material and any(n in s.material.name for n in AREA.get("keep", []))}
def sort_out(bm, ground, keep=()):
    gone = []; turned = []; stays = set()
    for f in bm.faces:
        if f.material_index in keep: stays.add(f); continue
        co = [v.co for v in f.verts]
        if seen(co, f.normal) or ground and (f.normal.z > 0 or f.normal.z > -.35 and not seen(co, -f.normal)): stays.add(f)
        elif seen(co, -f.normal) or ground: stays.add(f); turned.append(f)
        else: gone.append(f)
    def narrow(f): return f.calc_area() < .05 * max(e.calc_length() for e in f.edges)
    # a narrow one between others that are seen would leave a crack
    gone = [f for f in gone if not (narrow(f) and any(g in stays for e in f.edges for g in e.link_faces))]
    bmesh.ops.reverse_faces(bm, faces=turned); bmesh.ops.delete(bm, geom=gone, context="FACES")

# The light on a surface is that of its front: open ones, like the walls, are turned to where they are seen
def face_out(o):
    if any(n in o.name for n in AREA.get("facing", [])): return
    bm = bmesh.new(); bm.from_mesh(o.data)
    if any(len(e.link_faces) == 1 for e in bm.edges):
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.normal_update()  # faces next to each other that look about the same way are turned together
        # From how many sides: a ramp without a bottom is seen from below too, but only from a few
        def free(at, n): return sum(n.dot(eye) > 0 and SCENE.ray_cast(at + n * .02 + eye * .02, eye)[0] is None for eye in EYES)
        left = set(bm.faces); wrong = []
        while left:
            piece = [left.pop()]; votes = 0
            for f in piece:
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left and g.normal.dot(f.normal) > .5: left.remove(g); piece.append(g)
            for f in piece[::max(1, len(piece) // 24)]:  # some of them are enough to tell
                at = f.calc_center_median(); votes += (free(at, f.normal) - free(at, -f.normal)) * f.calc_area()
            if votes < 0: wrong += piece
        if wrong: bmesh.ops.reverse_faces(bm, faces=wrong)
        bm.to_mesh(o.data)
    bm.free()

# How high somebody stands who is seen there: the ground one can walk on, also behind a wall, and a little around it. Where
# nobody walks, what one sees
def heights():
    def tree(meshes):
        bm = bmesh.new()
        for me in meshes: bm.from_mesh(me)
        t = BVHTree.FromBMesh(bm) if bm.faces else None; bm.free(); return t
    walk = tree([solid(o, dg) for o in walkable if o.type == "MESH"])
    seen_ = tree([o.data for group in high[:MAPS] for o, kind in group if not any(p in o.name.lower() for p in PROPS)])
    cols, rows = -(-W // CELL), -(-H // CELL); sea = level * ZK if level is not None else None
    def cast(t):
        out = np.full((rows, cols), np.nan)
        for j in range(rows):
            for i in range(cols):
                hit = t.ray_cast(ground_at(i * CELL + CELL / 2, j * CELL + CELL / 2) + TO_EYE * 400, -TO_EYE)[0] if t else None
                if hit: out[j, i] = hit.z * ZK
        return out
    a, b = cast(walk), cast(seen_)
    # Where one can walk behind something: single cells and what is hardly higher do not count
    c = (b - a > 14).astype(np.uint8); n = sum(np.roll(c, (j, i), (0, 1)) for j in (-1, 0, 1) for i in (-1, 0, 1)); c = ((n >= 5) | (c * n >= 4)).astype(np.uint8)
    global covered; covered = c.sum() > 60
    if covered: open(os.path.join(OUT, "cover.bin"), "wb").write(c.tobytes())
    for _ in range(4):
        p = np.pad(a, 1, constant_values=np.nan); near = np.stack([p[:-2, 1:-1], p[2:, 1:-1], p[1:-1, :-2], p[1:-1, 2:]])
        known = ~np.isnan(near); got = known.any(0); mean = np.where(known, near, 0).sum(0) / np.maximum(known.sum(0), 1)
        close = np.isnan(b) | (np.abs(b - mean) < 12)  # not up a wall or down a cliff
        a = np.where(np.isnan(a) & got & close, mean, a)
    h = np.where(np.isnan(a), b, a); low = sea if sea is not None else np.nanmin(h)
    h = np.where(np.isnan(h), low, h)
    if sea is not None: h = np.maximum(h, sea)
    elif not np.isnan(a).all(): h = np.maximum(h, np.nanmin(a) - 40)  # nobody stands at the bottom of an abyss, and it would make the steps coarse
    zero = -math.floor(h.min()); step = max(1, math.ceil((h.max() + zero) / 255 * 100) / 100)
    for place, x, y, w, k, dx, dy in AREA.get("moved", {}).values():
        c = [round(v / CELL) for v in (x + AREA["margin"], y + AREA["margin"], w, k, dx, dy)]; was = h.copy()
        for j in range(c[1], c[1] + c[3]):
            for i in range(c[0], c[0] + c[2]):
                if 0 <= j < rows and 0 <= i < cols and 0 <= j - c[5] < rows and 0 <= i - c[4] < cols: h[j, i] = was[j - c[5], i - c[4]]
    # Somebody whom a script puts behind a counter: nobody else walks there, so what one sees is its top. x, y, height
    for x, y, high_ in [f for f in AREA.get("floors", []) if len(f) == 3]:
        i, j = int((x + AREA["margin"]) // CELL), int((y + AREA["margin"]) // CELL); h[max(0, j - 2):j + 2, max(0, i - 3):i + 4] = high_
    for outline, high_ in [f for f in AREA.get("floors", []) if len(f) == 2]:
        y, x = (np.mgrid[:rows, :cols] + .5) * CELL - AREA["margin"]; inside = np.zeros(h.shape, bool)
        for (x0, y0), (x1, y1) in zip(outline, outline[1:] + outline[:1]):
            if y0 != y1: inside ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
        h[inside] = high_
    open(os.path.join(OUT, "heights.bin"), "wb").write(np.clip(np.round((h + zero) / step), 0, 255).astype(np.uint8).tobytes())
    return cols, rows, zero, step

# What is painted on in the models lies on a larger surface or hardly before it, like the panels on a wall. The texture of
# what is behind shows it as well, and in the game the two would flicker: such faces are left out. Gives { object: faces }
# Near by, where it is sharper than the texture, only what lies in the same plane
def painted(group, FLAT):
    V, F, whose, patch, areas = [], [], [], [], []; layers, thin = {}, set()  # "layers": materials of what lies on something else, however large it is
    for o, kind in group:
        me = o.data; b = len(V); V += [v.co.copy() for v in me.vertices]; first = len(F)
        bm = bmesh.new(); bm.from_mesh(me);
        bm.faces.ensure_lookup_table(); mine = [-1] * len(bm.faces)
        for f in bm.faces:
            if mine[f.index] >= 0: continue
            n = len(areas); areas.append(0); mine[f.index] = n; todo = [f]
            while todo:
                g = todo.pop(); areas[n] += g.calc_area()
                for e in g.edges:
                    for h in e.link_faces:
                        if mine[h.index] < 0 and h.normal.dot(f.normal) > .9995: mine[h.index] = n; todo.append(h)
        bm.free()
        layer = {k for k, s in enumerate(o.material_slots) if s.material and any(s.material.name.startswith(n) for n in AREA.get("layers", []))}
        for q in me.polygons:
            if q.material_index in layer: layers.setdefault(o.name, set()).add(q.index); thin.add(len(F))
            F.append([b + k for k in q.vertices]); whose.append((o.name, q.index, kind)); patch.append(mine[q.index])
    if not F: return {}
    tree = BVHTree.FromPolygons(V, F); gone = layers; dead = thin; lift = {}
    normals = []
    for f in F:
        n = Vector()
        for k in range(len(f)): n += V[f[k]].cross(V[f[(k + 1) % len(f)]])
        normals.append(n.normalized())
    for k in sorted(range(len(F)), key=lambda k: areas[patch[k]]):
        n = normals[k]; name, index, kind = whose[k]
        if k in thin or areas[patch[k]] > 60 or n.length < .5: continue
        out = None
        corners = [V[q] for q in F[k]]; mid = sum(corners, Vector()) / len(corners); left = True
        # also one that lies across several others
        spots = corners + [(a + b) / 2 for a, b in zip(corners, corners[1:] + corners[:1])] + [mid.lerp(c, .5) for c in corners] + [mid]
        for p in reversed(spots):
            here_ = set()
            for at, _, j, _ in tree.find_nearest_range(p, FLAT * 1.02):
                if patch[j] == patch[k] or j in dead: continue
                if (areas[patch[j]], patch[j]) <= (areas[patch[k]], patch[k]): continue
                m = normals[j]; d = p - at; up = d.dot(m)
                if (d - m * up).length > .012 or abs(up) > FLAT: continue
                if n.dot(m) < .98 and up < -.002: continue  # the back or the edge of something thin
                if kind == "ground" and abs(up) > .01: continue
                here_.add(patch[j])
                if abs(up) < .004 and n.dot(m) > .98: out = m
            if not here_: left = False; break
        if left:
            gone.setdefault(name, set()).add(index); dead.add(k)
            if out: lift.setdefault(name, {})[index] = out
    # In one plane with what is behind, either could be found: in the full shape the painted one lies before it
    for o, _ in group:
        moved = {v: n for k, n in lift.get(o.name, {}).items() for v in o.data.polygons[k].vertices}
        for v, n in moved.items(): o.data.vertices[v].co += n * .012
    return gone

# A copy without what is deep under water, and how many triangles it should get
left_out = {}
# What is never seen of large things, as the inside of walls: with it, their share of triangles would not be enough for the rest
hidden = {}
def unseen(o):
    if o.name not in hidden:
        co = [v.co for v in o.data.vertices]; out = set()
        if o.dimensions.length > BIG:
            keep = kept(o)
            for f in o.data.polygons:
                if f.material_index in keep: continue
                c = [co[k] for k in f.vertices]; parts_ = [(c[0], c[k], c[k + 1]) for k in range(1, len(c) - 1)]
                if not any(seen(t, f.normal) or seen(t, -f.normal) for t in parts_): out.add(f.index)
        hidden[o.name] = out
    return hidden[o.name]
# The stones on a wall become boxes, and thin ribs on it go: in the texture they are there anyway
def boxed(bm):
    left = set(bm.faces); gone = []
    while left:
        piece = [left.pop()]
        for f in piece:
            for e in f.edges:
                for g in e.link_faces:
                    if g in left: left.remove(g); piece.append(g)
        co = [v.co.copy() for f in piece for v in f.verts]; z0, z1 = min(c.z for c in co), max(c.z for c in co)
        best = None
        for e in {e for f in piece for e in f.edges}:  # the narrowest box along one of its edges
            d = (e.verts[1].co - e.verts[0].co).to_2d()
            if d.length < .1: continue
            d.normalize(); u = [c.x * d.x + c.y * d.y for c in co]; v = [c.y * d.x - c.x * d.y for c in co]
            box = (max(u) - min(u)) * (max(v) - min(v))
            if best is None or box < best[0] - 1e-6: best = box, d, min(u), max(u), min(v), max(v)
        if best is None: gone += piece; continue
        _, d, u0, u1, v0, v1 = best; size = sorted((u1 - u0, v1 - v0, z1 - z0))
        if size[1] < .3: gone += piece
        elif len(piece) > 12 and size[2] < 3:
            gone += piece; c = [bm.verts.new((u * d.x - v * d.y, u * d.y + v * d.x, z)) for z in (z0, z1) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
            for q in ((4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)): bm.faces.new([c[k] for k in q])
    bmesh.ops.delete(bm, geom=gone, context="FACES"); bm.normal_update()

# The drums of a column would each shrink by themselves when it is thinned out, with gaps between them: they become prisms
def drummed(bm, sides):
    left = set(bm.faces); gone = []
    while left:
        piece = [left.pop()]
        for f in piece:
            for e in f.edges:
                for g in e.link_faces:
                    if g in left: left.remove(g); piece.append(g)
        if len(piece) <= 6: continue  # a slab
        co = [v.co for f in piece for v in f.verts]; lo, hi = ([m(c[k] for c in co) for k in range(3)] for m in (min, max))
        x, y = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2; w, d = ((hi[k] - lo[k]) / 2 * 1.03 for k in (0, 1))
        a = [(x + w * math.cos((k + .5) * math.tau / sides), y + d * math.sin((k + .5) * math.tau / sides)) for k in range(sides)]
        low, top = ([bm.verts.new((*c, z)) for c in a] for z in (lo[2] - .02, hi[2])); gone += piece
        bm.faces.new(top)
        for k in range(sides): n = (k + 1) % sides; bm.faces.new((low[k], low[n], top[n], top[k]))
    bmesh.ops.delete(bm, geom=gone, context="FACES"); bm.normal_update()

def copied(o, kind, l):  # l["flat"]: how far what is painted on may lie before the rest, in units
    if any(b in o.name for b in l["paint"]): return None
    me = o.data.copy(); bm = bmesh.new(); bm.from_mesh(me)
    gone = set(left_out.get(l["flat"], {}).get(o.name, ())) | (unseen(o) if kind != "ground" and l["least"] < 300 else set())
    drums = l["least"] < 300 and any(b in o.name for b in AREA.get("drums", []))
    if gone and not drums: bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[bm.faces[k] for k in gone], context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    if level is not None:  # deep under water
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < level - .35 for v in f.verts)], context="FACES")
    stones = l["least"] < 100 and any(b in kind for b in AREA.get("boxes", []))
    if stones: boxed(bm)
    if drums: drummed(bm, 12 if l["least"] > 100 else 8 if l["least"] > 40 else 5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    area = sum(f.calc_area() for f in bm.faces)
    n = len(bm.faces); bm.to_mesh(me); bm.free()
    if n == 0: return None
    small = bpy.data.objects.new("low " + o.name, me); scene.collection.objects.link(small)
    if l["least"] < 100 and any(b in kind for b in BOXES) or l["least"] < 300 and ("crate" in kind or "heap" in kind):
        bm = bmesh.new(); bm.from_mesh(me); hull = bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[g for g in bm.faces if g not in set(hull["geom"])], context="FACES")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(5), verts=bm.verts, edges=bm.edges)
        bmesh.ops.triangulate(bm, faces=bm.faces); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        n = len(bm.faces); bm.to_mesh(me); bm.free(); return small, kind, n, n
    if drums: small["whole"] = True  # not thinned out, and sort_out() would take their sides for hidden: they lie a little inside of the full shape
    if stones or drums: return small, kind, n, n
    want = area * l["ground"] if kind == "ground" else max(l["least"], 260 if any(b in kind for b in BUILT) else 0, l["least"] * 6 if any(b in kind.lower() for b in THIN) else 0, area * l["other"] * (3 if "foam" in kind else 1))
    return small, kind, n, min(n, want)

# The grounds of two parts may end a px before each other: each gets a narrow rim, but
# only where there is ground to reach: else it would stick out of a wall, as a thin dark line
def rim(bm):
    out, edges = {}, []
    for e in [e for e in bm.edges if len(e.link_faces) == 1 and abs(e.link_faces[0].normal.z) > .3]:
        a, b = (v.co for v in e.verts); d = Vector((b.y - a.y, a.x - b.x, 0))
        if d.length < 1e-6: continue
        d.normalize()
        if d.dot(e.link_faces[0].calc_center_median() - a) > 0: d = -d
        if not any(SCENE.ray_cast(a.lerp(b, k) + d * .11 + Vector((0, 0, .3)), Vector((0, 0, -1)), .6)[0] for k in (.1, .5, .9)): continue
        edges.append(e)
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

# In a scene of its own: in the one with everything, each change takes a third of a second
bench = bpy.data.scenes.new("bench")
def thinned(o, ratio):
    bench.collection.objects.link(o); m = o.modifiers.new("less", "DECIMATE"); m.ratio = ratio; m.use_symmetry = False
    layer = bench.view_layers[0]; layer.update(); g = layer.depsgraph
    o.data = bpy.data.meshes.new_from_object(o.evaluated_get(g), depsgraph=g); o.modifiers.clear(); bench.collection.objects.unlink(o)

# A thing built of many simple pieces, like boards and slabs, would fall apart: its pieces stay as they are or, when they are
# among the smallest, are left out, since the picture on what is behind them shows them too. Gives what is left to thin out
SIMPLE = 40  # triangles
LARGE = 8  # length * width from which a floor or a wall always stays: without it one would look into nothing
def sorted_pieces(small, want, way=False):
    bm = bmesh.new(); bm.from_mesh(small.data)
    def plain(p): return len(p[1]) <= SIMPLE or sum(f.calc_area() for f in p[1]) > .3 * len(p[1])  # or a floor with many corners
    def split():
        bm.faces.ensure_lookup_table(); seen = set(); pieces = []
        for f in bm.faces:
            if f in seen: continue
            seen.add(f); todo = [f]; faces = []
            while todo:
                g = todo.pop(); faces.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h not in seen: seen.add(h); todo.append(h)
            co = [v.co for g in faces for v in g.verts]
            size = sorted(max(c[k] for c in co) - min(c[k] for c in co) for k in range(3))
            pieces.append((size[2] * max(size[1], .1), faces))
        return pieces
    pieces = split()
    # A floor of hundreds of tiles in one plane is the same with a few large faces
    flat = {f for p in pieces if plain(p) for f in p[1]}
    if flat and len(pieces) >= 8:
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1), verts=list({v for f in flat for v in f.verts}), edges=list({e for f in flat for e in f.edges}))
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3]); pieces = split()
    bm.normal_update()
    def stays(size, faces):  # not a cloud, which is as large but round
        return size >= LARGE and sum(f.calc_area() for f in faces if not .02 < abs(f.normal.z) < .99) > .7 * sum(f.calc_area() for f in faces)
    simple = sorted((p for p in pieces if plain(p)), key=lambda p: -p[0]); round_ = [p for p in pieces if not plain(p)]
    if len(pieces) < 8: bm.free(); return None
    round_.sort(key=lambda p: -p[0])
    much = sum(p[0] for p in simple) or 1; rest = sum(p[0] for p in round_)
    # The leaves of a tree or a bush are many small ones around few round balls, and it is those that make its shape
    crown = round_ and len(simple) > 20 * len(round_) and round_[0][0] > 4 * simple[0][0]
    if crown: room = max(want * .25, want - sum(len(p[1]) for p in round_))
    else: room = want * (max(.5, much / (much + rest)) if round_ and simple else 1)
    # Of a bridge nothing would be behind the boards that are left out: rather all of them, but only their tops
    bm.normal_update(); tops = []
    for _, faces in simple:
        top = [f for f in faces if f.normal.z > .5]; tops.append(top if top and not crown else faces)
    gone = []; used_ = sum(map(len, tops)) if not crown else room + 1
    if used_ <= room or way:
        for (size, faces), top in zip(simple, tops):
            if used_ + len(faces) - len(top) > room and not stays(size, faces): top = set(top); gone += [f for f in faces if f not in top]
            else: used_ += len(faces) - len(top)
    else:
        used_ = 0
        for (size, faces), top in zip(simple, tops):
            if used_ + len(faces) > room and not stays(size, faces):
                if used_ + len(top) > room: gone += faces
                else: used_ += len(top); top = set(top); gone += [f for f in faces if f not in top]
            else: used_ += len(faces)
    round_ = round_[:max(1, int((want - used_) / 12))]  # less than that is nothing any more
    kept = {f for _, faces in simple for f in faces} - set(gone)
    whole = bm.copy()
    # the pieces that stay in one mesh, the round ones in another
    keep = [f in kept for f in bm.faces]; other = {f for _, faces in round_ for f in faces}; roundish = [f in other for f in bm.faces]
    bmesh.ops.delete(whole, geom=[f for f, k in zip(whole.faces, keep) if not k], context="FACES")
    bmesh.ops.delete(bm, geom=[f for f, k in zip(list(bm.faces), roundish) if not k], context="FACES")
    a = bpy.data.meshes.new("pieces"); whole.to_mesh(a); whole.free(); n = len(bm.faces); bm.to_mesh(small.data); bm.free()
    return a, n, max(want - used_, 12 * len(round_) if round_ else 0), crown

def reduced(small, kind, n, want):
    pieces = sorted_pieces(small, want, any(b in kind.lower() for b in WAYS)) if want < n and kind != "ground" and "sheet" not in kind and not any(b in small.name for b in AREA.get("melded", [])) else None
    crown = pieces and pieces[3]
    if pieces: _, n, want, _ = pieces
    if want < n:
        thinned(small, want / n)
    bm = bmesh.new(); bm.from_mesh(small.data)
    if pieces: bm.from_mesh(pieces[0])
    if not small.get("whole"): sort_out(bm, kind == "ground", kept(small))
    if kind == "ground": rim(bm)
    # Where the search for the full shape begins: near, but well above the ground, whose rim lies under the edge of a shore
    mark = bm.verts.layers.float.new("reach")  # before the vertices are looked at: it makes them anew
    # A wall is looked at from its front: from above the search would run along it and find something else
    steep = set()
    if kind == "ground":
        bm.normal_update(); wall = lambda f: abs(f.normal.z) < .35
        bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len({wall(f) for f in e.link_faces}) > 1])
        steep = {v for v in bm.verts if any(wall(f) for f in v.link_faces)}
    deep = bm.faces.layers.int.get("deep") or bm.faces.layers.int.new("deep")
    if kind == "ground":  # a wall that goes down by more than 6 units
        left = {f for f in bm.faces if wall(f)}
        while left:
            piece = [left.pop()]
            for f in piece:
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left and g.normal.dot(f.normal) > .9: left.remove(g); piece.append(g)
            z = [v.co.z for f in piece for v in f.verts]
            if max(z) - min(z) > 6:
                for f in piece: f[deep] = 1
        steep = {v for v in bm.verts if any(wall(f) for f in v.link_faces)}
    for v in bm.verts: v[mark] = (.25 if v in steep else -.5) if kind == "ground" else .1 if any(b in kind for b in BUILT) else .4 if crown else .25
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(small.data); bm.free()
    return small

def select(objects, active):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects: o.select_set(True)
    bpy.context.view_layer.objects.active = active

class TooMany(Exception): rows = 0

# places: { number of a material: [(matrix it was made at, those it is to be at), ...] }, for what is there many times
def write(o, path, places=None, by=(0, 0)):
    me = o.data; me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    nrm = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", nrm); nrm = nrm.reshape(-1, 3)
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi)
    tri = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("loops", tri)
    p = co[vi]
    if places:
        whose = np.empty(len(me.polygons), np.int32); me.polygons.foreach_get("material_index", whose)
        faces = whose[np.array([t.polygon_index for t in me.loop_triangles])]
        P, N, U, T, n0 = [], [], [], [], 0
        for k, (at, others) in places.items():
            mine = tri.reshape(-1, 3)[faces == k].reshape(-1)
            if len(mine) == 0: continue
            loops, back = np.unique(mine, return_inverse=True); back = back.reshape(-1); home = np.array(at.inverted())
            q0 = np.c_[p[loops], np.ones(len(loops))] @ home.T; m0 = nrm[loops] @ np.linalg.inv(home[:3, :3])
            for w in others:
                m = np.array(w); v = m0 @ np.linalg.inv(m[:3, :3]); v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)
                P.append((q0 @ m.T)[:, :3]); N.append(v); U.append(uv[loops]); T.append(back + n0); n0 += len(loops)
        p, nrm, uv, tri = (np.concatenate(x) for x in (P, N, U, T))
    n = np.clip(np.round((nrm * .5 + .5) * 255), 0, 255).astype(np.uint8)
    return stored(path, p, uv, np.concatenate([n, np.full((len(n), 1), 255, np.uint8)], 1), tri, by)
def stored(path, p, uv, n, tri, by=(0, 0)):
    px = np.stack([p[:, 0] * 16 + CX + by[0], CY + by[1] - p[:, 1] * 8, p[:, 2] * ZK], -1).astype("<f4")
    q = np.clip(np.round(np.stack([uv[:, 0], 1 - uv[:, 1]], -1) * 65535), 0, 65535).astype("<u2")
    row = np.concatenate([px.view(np.uint8).reshape(-1, 12), q.view(np.uint8).reshape(-1, 4), n], 1)
    rows, back = np.unique(row, axis=0, return_inverse=True); index = back.reshape(-1)[tri]
    # corners near each other in the file are near each other in the memory of the graphics chip
    order = np.argsort(index.reshape(-1, 3).min(1), kind="stable"); index = index.reshape(-1, 3)[order].reshape(-1)
    if len(rows) > 65535: e = TooMany(f"{path}: {len(rows)} corners, 65535 are possible"); e.rows = len(rows); raise e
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
            if hasattr(p, "use_hiprt"): p.use_hiprt = False  # takes a quarter of a minute to prepare, for three seconds of light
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
    # Pictures without coordinates of their own take those of the object the others are joined to, so it has to be one with pictures
    def painted(c): return c.data.uv_layers and any(m and m.node_tree and any(n.type == "TEX_IMAGE" for n in m.node_tree.nodes) for m in c.data.materials)
    # and joining keeps coordinates together by their name, which two scripts may have given in different ways
    given = lambda m: any(n.type in ("UVMAP", "TANGENT", "NORMAL_MAP") for n in m.node_tree.nodes)
    if not any(m and m.node_tree and given(m) for c in copies for m in c.data.materials):
        for c in copies:
            layer = next((u for u in c.data.uv_layers if u.active_render), None)
            if layer and painted(c): layer.name = "pictures"
    select(copies, next((c for c in copies if painted(c)), copies[0])); bpy.ops.object.join()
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

# Only what is near throws its light and shadow here: the rest would only cost time. What is there many times lies far away
spaces = {}
def together(a, b):  # are these two parts of the map ever shown at the same place?
    if AREA.get("alone") and a is not None and b is not None and a < MAPS and b < MAPS and a != b: return False
    only, but = AREA.get("only", {}), AREA.get("except", {}); all_ = {q for p in AREA.get("places", {}).values() for q in (p if isinstance(p, list) else [p])}
    def where(k): return set(only.get(str(k + 1), all_)) - set(but.get(str(k + 1), ()))
    return a is None or b is None or a >= MAPS or b >= MAPS or a == b or not all_ or bool(where(a) & where(b))
def around(i):
    of = i if i < MAPS else plan["parts"][i].get("of")
    def space(o):
        if o.name not in spaces: spaces[o.name] = box_of([o])
        return spaces[o.name]
    mine = plan["parts"][i]["box"]
    for k, group in enumerate(high):
        for o in [wholes[k]] if k in wholes else [o for o, _ in group]:
            o.hide_render = plan["parts"][i]["kind"] == "crowd" or bool(mine) and k != i and not reaches(space(o), mine) or not together(k, of)
    own = {t[0] for t in plan["parts"][i]["things"]} if plan["parts"][i]["kind"] == "shared" else ()
    for c in copies.values(): c.o.hide_render = plan["parts"][i]["kind"] == "crowd" or c.sprite is not None or c.name in own or bool(mine) and not reaches(c.box, mine) or not together(c.part, of)

# In a scene with only what matters for it: with all objects of the file, each of the four passes takes a quarter of a minute
# to prepare. What only asks for the direction of a surface needs nothing but the two shapes, and no graphics chip
baking = None
def bake(kind, samples, o, full=None, cage=None, **more):
    global baking
    if not baking:
        baking = bpy.data.scenes.new("baking"); baking.world = scene.world; baking.render.engine = "CYCLES"; baking.cycles.use_denoising = False
        for k in ("max_bounces", "diffuse_bounces", "glossy_bounces", "transmission_bounces", "volume_bounces", "transparent_max_bounces", "sample_clamp_direct", "sample_clamp_indirect", "caustics_reflective", "caustics_refractive", "blur_glossy", "use_fast_gi", "seed", "use_adaptive_sampling"):
            setattr(baking.cycles, k, getattr(scene.cycles, k))
        for k in ("view_transform", "look", "exposure", "gamma"): setattr(baking.view_settings, k, getattr(scene.view_settings, k))
        for k in ("use_pass_direct", "use_pass_indirect", "use_pass_diffuse", "use_pass_emit", "use_pass_glossy", "use_pass_transmission", "use_cage", "max_ray_distance", "use_clear"):
            setattr(baking.render.bake, k, getattr(scene.render.bake, k))
    here_ = {x for x in (o, full, cage) if x}
    if kind not in ("NORMAL", "EMIT"):
        away = set()
        def look(c, off):
            off = off or c.exclude or c.collection.hide_render
            if off: away.update(c.collection.objects)
            for d in c.children: look(d, off)
        look(scene.view_layers[0].layer_collection, False)
        here_ |= {x for x in scene.objects if not x.hide_render and x.type in ("MESH", "CURVE", "LIGHT") and x not in away}
    for x in list(baking.collection.objects):
        if x not in here_: baking.collection.objects.unlink(x)
    for x in here_:
        if x.name not in baking.collection.objects: baking.collection.objects.link(x)
    baking.cycles.device = scene.cycles.device if kind in ("COMBINED", "AO") or kind == "DIFFUSE" and samples > 1 else "CPU"; baking.cycles.samples = samples
    bpy.context.window.scene = baking; bpy.context.view_layer.update()
    try:
        select([x for x in (full, o) if x], o)
        bpy.ops.object.bake(type=kind, use_selected_to_active=bool(full), margin=0, **more)
    finally: bpy.context.window.scene = scene
# How far before a face the search for the full shape begins: usually `reach`, further where that is behind the full shape
# already and only the back of it or its inside would be found
def further(o, full, reach):
    bm = bmesh.new(); bm.from_mesh(full.data); bm.transform(full.matrix_world); tree = BVHTree.FromBMesh(bm); bm.free()
    far = [r.value for r in reach]; new = list(far); vs = [v.co for v in o.data.vertices]; changed = 0
    for p in o.data.polygons:
        if p.area < .1: continue
        usual = min(far[k] for k in p.vertices)
        if usual < 0: continue  # looked at from above
        t = [vs[k] for k in p.vertices]; spots = [t[0] * a + t[1] * b + t[2] * c for a, b, c in SPOTS]; n = p.normal
        def works(d):
            good = 0
            for q in spots:
                at, m, _, _ = tree.ray_cast(q + n * d, -n, d + 1)
                if at and m.dot(n) > .2 and not tree.ray_cast(at + n * .004, n, .12)[0]: good += 1
            return good
        had = works(usual)
        if had * 3 >= len(spots) * 2: continue
        best = max((works(d) - d, d) for d in (.4, .6, .9, 1.3))
        if best[0] > had + 2:
            changed += 1
            for k in p.vertices: new[k] = max(new[k], best[1])
    print(f"{changed} faces lie behind the full shape", flush=True)
    return new

def texture(o, number, full, l, path):
    side = l["side"]
    image = bpy.data.images.new(os.path.basename(path), side, side); m = bpy.data.materials.new("bake"); m.use_nodes = True
    way = [bpy.data.images.new(n, side, side, float_buffer=True) for n in ("full normal", "own normal", "open")]
    for i in way: i.colorspace_settings.name = "Non-Color"
    node = m.node_tree.nodes.new("ShaderNodeTexImage"); m.node_tree.nodes.active = node
    o.data.materials.clear(); o.data.materials.append(m)
    o.data.polygons.foreach_set("material_index", [0] * len(o.data.polygons))
    cage = bpy.data.objects.new("cage", o.data.copy()); scene.collection.objects.link(cage); cage.hide_render = True
    reach = further(o, full, o.data.attributes["reach"].data) if full else [r.value for r in o.data.attributes["reach"].data]
    for v, n in zip(cage.data.vertices, o.data.vertex_normals):
        far = reach[v.index] if reach[v.index] < 0 else max(reach[v.index], l.get("out", 0)); v.co += Vector((0, 0, -far)) if far < 0 else n.vector * far
    o.hide_render = False
    around(number)
    usual = dict(full=full, cage=cage, use_cage=True, cage_object=cage.name, max_ray_distance=1)
    node.image = image; bake("COMBINED", SAMPLES, o, **usual)
    node.image = way[0]; bake("NORMAL", 1, o, normal_space="OBJECT", **usual)
    # What only shines or lets light through has no answer to this question: all of it as if it were of plaster
    if full:
        mats = [s.material for s in full.material_slots]; plaster = bpy.data.materials.get("plaster") or bpy.data.materials.new("plaster")
        for k in range(len(mats)): full.material_slots[k].material = plaster
    node.image = way[2]; bake("AO", 8, o, **usual)
    if full:
        for k, m_ in enumerate(mats): full.material_slots[k].material = m_
    node.image = way[1]; bake("NORMAL", 1, o, normal_space="OBJECT")
    step("light")
    # Nothing was found there, or the inside of something, or what lies under something else: that is hidden, but would show
    # as a dark rim
    there, own, free = (pixels(i)[..., :3] for i in way)
    good = (there.max(-1) > 0) & (own.max(-1) > 0) & (((there * 2 - 1) * (own * 2 - 1)).sum(-1) > 0) & (free[..., 0] > .15)
    print(f"{(own.max(-1) > 0).mean():.0%} of the texture used, {good.sum() / (own.max(-1) > 0).sum():.0%} of it good", flush=True)
    # Except where a whole surface is like that, as inside of a door: it is dark there
    found = (there.max(-1) > 0) & (((there * 2 - 1) * (own * 2 - 1)).sum(-1) > 0)
    uvs = o.data.uv_layers.active.data; dark = 0
    for p in o.data.polygons:
        if p.area < .2 or "moved" in AREA: continue  # there a place lies under another one, and is seen on its own too
        t = [uvs[k].uv * side for k in p.loop_indices]; mid = (t[0] + t[1] + t[2]) / 3
        at = [(int(q.x), int(q.y)) for q in [mid] + [mid.lerp(c, .7) for c in t] + [mid.lerp((a_ + b_) / 2, .7) for a_, b_ in zip(t, t[1:] + t[:1])]]
        at = [(y, x) for x, y in at if 0 <= x < side and 0 <= y < side]
        if any(good[q] for q in at) or sum(bool(found[q]) for q in at) < 5: continue
        x0, x1 = int(min(c.x for c in t)), int(max(c.x for c in t)) + 2; y0, y1 = int(min(c.y for c in t)), int(max(c.y for c in t)) + 2
        gy, gx = np.mgrid[max(0, y0):min(side, y1), max(0, x0):min(side, x1)] + .5; inside = np.ones(gx.shape, bool)
        turn = 1 if (t[1] - t[0]).cross(t[2] - t[0]) > 0 else -1
        for a_, b_ in zip(t, t[1:] + t[:1]): inside &= ((b_.x - a_.x) * (gy - a_.y) - (b_.y - a_.y) * (gx - a_.x)) * turn >= 0
        part_ = np.s_[max(0, y0):min(side, y1), max(0, x0):min(side, x1)]; good[part_] |= inside & found[part_]; dark += 1
    # The px around each surface get its colour, not that of what is next to it in the texture
    a = pixels(image); free_ = own.max(-1) == 0
    for _ in range(2):
        n = np.zeros(good.shape, np.float32); c = np.zeros(good.shape + (3,), np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                g = np.roll(good, (dy, dx), (0, 1)); n += g; c += np.roll(a[..., :3], (dy, dx), (0, 1)) * g[..., None]
        new = free_ & ~good & (n > 0); a[new, :3] = c[new] / n[new][:, None]; good |= new
    print(f"{dark} dark faces", flush=True)
    a[..., :3] = filled(a[..., :3], good)
    tint = AREA.get("tint")
    if tint and number + 1 not in tint["but"]: a[..., :3] = np.minimum(1, a[..., :3] * tint["times"] + np.array(tint["plus"], a.dtype))
    a[..., 3] = 1; image.pixels.foreach_set(a.ravel()); image.update()
    if side <= 512 or l["packed"]: bc1.write(a[::-1, :, :3] * 255, path[:-4] + ".dds")
    image.filepath_raw = os.path.abspath(path); image.file_format = "JPEG"; image.save(filepath=os.path.abspath(path), quality=92)
    for i in way + [image]: bpy.data.images.remove(i)
    bpy.data.objects.remove(cage)

# fluid_<n>.bin: its texture coordinates are 1/1024 px across a fall and from its top down
def fluids():
    rows = []
    for n, ((material, k), tris) in enumerate(sorted(flowing.items())):
        kind = FLUIDS[material]; t = np.array(tris, np.float32); no = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); size = np.linalg.norm(no, axis=1, keepdims=True)
        keep = size[:, 0] > 1e-9; t, no = t[keep], (no / np.maximum(size, 1e-9))[keep]; uv = np.array(wetted[(material, k)], np.float32)[keep]
        if kind.get("fall"):
            # each fall for itself, seen from where most of it faces
            _, at = np.unique(np.round(t.reshape(-1, 3), 3), axis=0, return_inverse=True); at = at.reshape(-1, 3); whose = np.arange(at.max() + 1)
            while True:
                low = whose[at].min(1); new = whose.copy(); np.minimum.at(new, at.reshape(-1), np.repeat(low, 3))
                if (new == whose).all(): break
                whose = new
            for w in np.unique(whose):
                mine = whose[at[:, 0]] == w; q = t[mine]; a = np.abs(size[keep][mine]); m = no[mine] * np.where((no[mine] @ np.array([0, -1, 0]))[:, None] < 0, -1, 1)
                m = (m * a).sum(0); m[2] = 0; m = m / max(np.linalg.norm(m), 1e-9); along = np.array([-m[1], m[0], 0])
                u = q @ along * 16; v = -q[..., 2] * ZK; uv[mine] = np.stack([u - u.min(), v - v.min()], -1) / 1024
        uv[..., 1] = 1 - uv[..., 1]; path = os.path.join(OUT, f"fluid_{n + 1}.bin"); p = t.reshape(-1, 3)
        info = stored(path, p, uv.reshape(-1, 2), np.concatenate([np.clip(np.repeat(no, 3, 0) * 127.5 + 127.5, 0, 255), np.full((len(p), 1), 255)], 1).astype(np.uint8), np.arange(len(p)))
        more = "".join(f", {w} = {{ {', '.join(map(str, kind[w]))} }}" for w in ("colour", "bright")) + (", fall = true" if kind.get("fall") else "")
        if "kind" in kind: more += f', kind = "{kind["kind"]}"' + (f", bulbs = {kind['bulbs']}" if "bulbs" in kind else "")
        for word in ("only", "except"):
            if str(k + 1) in AREA.get(word, {}): more += f", {word} = {{ {', '.join(f'[{x}] = true' for x in AREA[word][str(k + 1)])} }}"
        lo, hi = info["space"][:3], info["space"][3:]; b = info["box"]
        rows.append(f'    {{ file = "fluid_{n + 1}.bin", vertices = {info["vertices"]}, corners = {info["corners"]}, box = {{ {math.floor(b[0])}, {math.floor(b[1])}, {math.ceil(b[2])}, {math.ceil(b[3])} }}, space = {{ {", ".join(str(math.floor(v)) for v in lo)}, {", ".join(str(math.ceil(v)) for v in hi)} }}{more} }},')
    return ["  fluids = {", *rows, "  },"] if rows else []

for o in water: o.hide_render = True
prepare_cycles(); step("cycles")
if PLAN:
    cols, rows, zero, step = heights()
    lines = [f"  name = {json.dumps(name)},", f"  w = {W},", f"  h = {H},"]
    for kind in ("places", "farms"):
        if not AREA.get(kind): continue
        lines.append(f"  {kind} = {{")
        for p in AREA["order"]:
            if str(p) not in AREA[kind]: continue
            x, y = AREA["pics"][p]
            which = AREA[kind][p]
            lines += [f"    [{q}] = {{ {x + AREA['margin']}, {y + AREA['margin']} }}," for q in (which if isinstance(which, list) else [which])]
        lines.append("  },")
    if AREA.get("ways"): lines.append("  ways = { " + ", ".join(f"{{ {a}, {b} }}" for a, b in AREA["ways"]) + " },")
    if AREA.get("backs"): lines.append("  backs = { " + ", ".join(f"[{p}] = {{ {', '.join(f'{int(c[k:k + 2], 16) / 255:.3f}' for k in (0, 2, 4))} }}" for p, c in AREA["backs"].items()) + " },")
    lines += [f'  heights = {{ file = "heights.bin", cell = {CELL}, columns = {cols}, rows = {rows}, zero = {zero}, step = {step}{chr(44) + " cover = " + chr(34) + "cover.bin" + chr(34) if covered else ""} }},']
    if level is not None and not FLOOR: lines.append(f"  sea = {{ height = {level * ZK:.2f}, colour = {{ {option('sea', '0.267, 0.220, 0.816')} }} }},")
    lines += fluids()
    open(os.path.join(OUT, "head.txt"), "w").write("\n".join(lines) + "\n")
# High walls under a place are nothing but stone, and would take the room of the texture from all the rest
def coarse(o):
    bm = bmesh.from_edit_mesh(o.data); uv = bm.loops.layers.uv.active; deep = bm.faces.layers.int.get("deep")
    if deep is None: return
    for f in bm.faces:
        if f[deep]:
            for loop in f.loops: loop[uv].uv *= .4
    bmesh.update_edit_mesh(o.data)
def tamed(o):  # A sliver got a huge or no place at all from the scaling, and with that the packing never ends: a small place instead
    bm = bmesh.from_edit_mesh(o.data); uv = bm.loops.layers.uv.active
    def sizes(f):
        q = [loop[uv].uv for loop in f.loops]; return max((a - b).length for a in q for b in q), max((a.vert.co - b.vert.co).length for a in f.loops for b in f.loops)
    ratios = {f: a / b if b > 1e-9 and math.isfinite(a) else math.inf for f in bm.faces for a, b in (sizes(f),)}
    good = sorted(r for r in ratios.values() if math.isfinite(r) and r > 0); usual = good[len(good) // 2] if good else 1; wild = 0
    for f, r in ratios.items():
        if r > usual * 12:
            size = usual * max(1e-3, min(1, math.sqrt(f.calc_area()))); wild += 1
            for k, loop in enumerate(f.loops): loop[uv].uv = (size * math.cos(k * math.tau / len(f.loops)), size * math.sin(k * math.tau / len(f.loops)))
    if wild: print("TAMED", wild, flush=True); bmesh.update_edit_mesh(o.data)
def singly(o):  # each selected face lies flat on its own
    bm = bmesh.from_edit_mesh(o.data); uv = bm.loops.layers.uv.active
    rest = sorted((l_[uv].uv - l_.link_loop_next[uv].uv).length / l_.edge.calc_length() for f in bm.faces if not f.select for l_ in f.loops if l_.edge.calc_length() > 1e-6)
    size = rest[len(rest) // 2] if rest else 1  # as large as with the others
    for k, f in enumerate(x for x in bm.faces if x.select):
        a = f.verts[0].co; side = max(((e.verts[1].co - e.verts[0].co) for e in f.edges), key=lambda e: e.length); side = side.normalized() if side.length > 1e-9 else Vector((1, 0, 0))
        up = f.normal.cross(side) if f.normal.length > .5 else side.orthogonal().normalized()
        for loop in f.loops: d = loop.vert.co - a; loop[uv].uv = (size * d.dot(side) + 7 * (k % 100), size * d.dot(up) + 7 * (k // 100))
    bmesh.update_edit_mesh(o.data)
def unwrapped(low, l, keep=False):
    select(low, low[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active
    while o.data.uv_layers and not keep: o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.active = o.data.uv_layers.new(name="uv"); o.data.shade_smooth(); o.data.set_sharp_from_angle(angle=math.radians(40))
    # Without materials: else Blender lays all out for the proportions of a picture in one of them, and what it turns to fit gets
    # smeared, with a picture of 1024 x 320 to a tenth of its width
    made = [s.material for s in o.material_slots]
    for s in o.material_slots: s.material = None
    select([o], o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0, area_weight=0, scale_to_bounds=False)
    # Of a roof with steps, one part may lie over another there: such faces get places of their own
    tools = bpy.context.scene.tool_settings; tools.use_uv_select_sync = True
    for limit in (25, 1, None):
        if limit != 25:  # what was painted out on its own fills the whole texture: back to the size of the rest
            bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.average_islands_scale(); coarse(o); tamed(o); bpy.ops.uv.pack_islands(shape_method="AABB", margin_method="FRACTION", margin=1.5 / l["side"], rotate=True)
        bpy.ops.mesh.select_all(action="DESELECT"); bpy.ops.uv.select_overlap()
        n = sum(f.select for f in bmesh.from_edit_mesh(o.data).faces)
        print(f"OVERLAP {n} of {len(o.data.polygons)}", flush=True)
        if not limit or not n and limit == 1: break
        if not n: continue
        if limit == 1: singly(o); continue  # smart_project never ends with an angle this small and a face without a normal
        bpy.ops.uv.smart_project(angle_limit=math.radians(limit), island_margin=0, area_weight=0, scale_to_bounds=False)
    bpy.ops.mesh.select_all(action="SELECT"); tools.use_uv_select_sync = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for s, m in zip(o.material_slots, made): s.material = m
    return o

def finish(o, full, lname, l, i, places=None):
    move = AREA.get("moved", {}).get(str(i + 1)); two = None
    try:
        info = write(o, os.path.join(OUT, f"{lname}_{i + 1}.bin"), places)
        if move: two = write(o, os.path.join(OUT, f"{lname}_{i + 1}_moved.bin"), places, move[5:])
    except TooMany: bpy.data.objects.remove(o); raise
    o.hide_render = True; step(f"{lname} {i + 1} shape")
    texture(o, i, full, l, os.path.join(OUT, f"{lname}_{i + 1}.jpg"))
    said(lname, l, i, i, f"{lname}_{i + 1}", info, two)
    bpy.data.objects.remove(o)
# The line of area.lua about a part; of: which part of the map it belongs to, for when it is shown
def said(lname, l, i, of, picture, info, two=None, more=""):
    if l["side"] <= 512 or l["packed"]: more += f', compressed = "{picture}.dds"'
    for word in ("only", "except"):
        if of is not None and str(of + 1) in AREA.get(word, {}): more += f", {word} = {{ {', '.join(f'[{p}] = true' for p in AREA[word][str(of + 1)])} }}"
    move = two and AREA["moved"][str(of + 1)][0]
    def row(file, info, when=""):
        box = ", ".join(f"{math.floor(v) if k < 2 else math.ceil(v)}" for k, v in enumerate(info["box"]))
        space = ", ".join(f"{math.floor(v) if k < 3 else math.ceil(v)}" for k, v in enumerate(info["space"]))
        return f'{{ file = "{file}.bin", texture = "{picture}.jpg", vertices = {info["vertices"]}, corners = {info["corners"]}, box = {{ {box} }}, space = {{ {space} }}{more}{when} }}'
    line = row(f"{lname}_{i + 1}", info, f", except = {{ [{move}] = true }}" if two else "")
    if two: line += ",\n    " + row(f"{lname}_{i + 1}_moved", two, f", only = {{ [{move}] = true }}")
    open(os.path.join(OUT, f"{lname}_{i + 1}.txt"), "w").write(line)
    print("PART", lname, i + 1, info["corners"] // 3, "triangles", info["vertices"], "corners", flush=True)

# Things that are there many times: each once, far away from all others, in the light of the sun, and that mesh wherever it is
# seen. The ones nearest to the ground of the maps, in groups of what is close together, each a part of its own
GROUP, GROUPS = AREA.get("group", 300), AREA.get("groups", 4)
def groups():
    cells = {(round(v.co.x), round(v.co.y)) for g in high[:MAPS] for o, _ in g for v in o.data.vertices}
    cells = np.array(sorted(cells), np.float32); things = []
    look = [TO_EYE] + [e for e in EYES if .6 < e.z < .8][::3]
    for m in sorted(many):
        for o in many[m]:
            box = [o.matrix_world @ Vector(c) for c in o.bound_box]; mid = sum(box, Vector()) / 8; top = max(b.z for b in box)
            spots = [Vector((mid.x, mid.y, top))] + [b.lerp(mid, .3) for b in box]
            if all(SCENE.ray_cast(q, e)[0] for q in spots for e in look): continue  # under the maps
            things.append((float(np.min((cells[:, 0] - mid.x) ** 2 + (cells[:, 1] - mid.y) ** 2)), o.name, m, mid.x, mid.y))
    things = sorted(things)[:GROUP * GROUPS]
    def halved(t, n):
        if n == 1: return [t]
        axis = 3 if np.ptp([x[3] for x in t]) > np.ptp([x[4] for x in t]) else 4
        t.sort(key=lambda x: x[axis]); a = n // 2; k = len(t) * a // n
        return halved(t[:k], a) + halved(t[k:], n - a)
    return [sorted(t) for t in halved(things, -(-len(things) // GROUP))] if things else []
shown = None
def crowd(lname, l, i, group):
    global shown
    kinds = sorted(many)
    if shown is None:
        full = []
        for k, m in enumerate(kinds):
            at = many[m][0].matrix_world.copy(); at.translation = Vector((3000 + 60 * k, 3000, 50)); x = many[m][0]; me = bpy.data.meshes.new_from_object(x.evaluated_get(dg), depsgraph=dg); me.transform(at)
            n = bpy.data.objects.new("full one", me); scene.collection.objects.link(n); full.append((n, "one")); many[m].insert(0, at)
        shown = full, joined(full)
    full, whole = shown
    least = {"high": 60, "medium": 40, "low": 30, "lowest": 16}[lname]
    spots = [(far, m, n) for far, n, m, _, _ in group][:int(l["most"] // least)]; each = min(l["most"] // len(spots), l["each"]); there = Counter(m for _, m, _ in spots)
    low = []; index = {}
    for m, (o, _) in zip(kinds, full):
        if not there[m]: continue
        got = copied(o, "one", l); small = got[0]; n = got[2]
        if each < n:
            pieces = sorted_pieces(small, each)
            if pieces:
                if pieces[2] < pieces[1]: thinned(small, pieces[2] / pieces[1])
                bm = bmesh.new(); bm.from_mesh(small.data); bm.from_mesh(pieces[0]); bm.to_mesh(small.data); bm.free()
            else: thinned(small, each / n)
        small.data.materials.clear(); small.data.materials.append(bpy.data.materials.new(m)); small.data.polygons.foreach_set("material_index", [0] * len(small.data.polygons))
        mark = small.data.attributes.new("reach", "FLOAT", "POINT"); mark.data.foreach_set("value", [.3] * len(small.data.vertices))
        index[small.data.materials[0].name] = m; low.append(small)
    o = unwrapped(low, l); places = {}
    for k, x in enumerate(o.data.materials): m = index[x.name]; places[k] = (many[m][0], [spots_of[n] for _, q, n in spots if q == m])
    print("CROWD", len(spots), "things of", len(low), "kinds,", each, "triangles each at most", flush=True)
    finish(o, whole, lname, l, i, places)

# How much of what one saw of a thing, from the sides it is seen from, is no longer there. Thinned out too much, boards and
# slabs fall apart, and one looks through
def outline(me, middle, r, n=16):
    if not len(me.polygons): return [False] * (n * n * 5)
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(p.vertices) for p in me.polygons]); out = []
    for k in range(5):
        a = -math.pi / 2 + (k - 2) * math.pi / 4; to = Vector((-math.cos(a) * .866, -math.sin(a) * .866, -.5)); side = to.cross(Vector((0, 0, 1))).normalized(); up = side.cross(to)
        for i in range(n):
            for j in range(n): out.append(tree.ray_cast(middle - to * 3 * r + side * ((i + .5) / n * 2 - 1) * r + up * ((j + .5) / n * 2 - 1) * r, to)[0] is not None)
    return out
LOST, MORE = .12, (2, 4)  # then it gets so many times the triangles, as long as the part has room for them: half of `most`
def reduced_well(things, l):
    out = []; room = l["most"] * .5
    for o, kind, n, want in things:
        full = o.data.copy() if l["least"] < 300 and want < n and kind != "ground" else None
        o = reduced(o, kind, n, want)
        if full:
            co = [v.co for v in full.vertices]; low, high_ = (Vector([f(c[k] for c in co) for k in range(3)]) for f in (min, max)); middle = (low + high_) / 2; r = (high_ - low).length / 2 or 1
            there = outline(full, middle, r); lost = lambda me: sum(a and not b for a, b in zip(there, outline(me, middle, r))) / max(1, sum(there)); had = lost(o.data)
            for times in MORE:
                if had < LOST or room < want * times: break
                again = bpy.data.objects.new("low again", full.copy()); scene.collection.objects.link(again); again = reduced(again, kind, n, min(n, want * times)); now = lost(again.data)
                if now < had - .03: room -= len(again.data.polygons) - len(o.data.polygons); had = now; again, o = o, again
                bpy.data.objects.remove(again)
        out.append(o)
    return out

BIG = 8  # units, from corner to corner
def part(group, whole, lname, l, i):
    l = dict(l, out=.45 if any(b in o.name for o, _ in group for b in l["paint"]) else 0)
    low = [x for x in (copied(o, k, l) for o, k in group) if x]
    # When it is too much: what is large comes first, but takes at most seven tenths if there is something else. The rest is
    # for the small things, each a part of it, and the smallest are left out before nothing would be left of any
    large = [x for x in low if x[0].dimensions.length > BIG]; small = [x for x in low if x[0].dimensions.length <= BIG]
    def shared(things, room):
        if sum(x[3] for x in things) <= room: return list(things)
        cap = 1e9
        for k, want in enumerate(sorted(x[3] for x in things)):
            if want * (len(things) - k) > room: cap = room / (len(things) - k); break
            room -= want
        return [(o, k, n, min(want, cap)) for o, k, n, want in things]
    wanted = sum(x[3] for x in small)
    large = shared(large, max(l["most"] * .7, l["most"] - wanted)); room = l["most"] - sum(x[3] for x in large)
    small.sort(key=lambda x: -x[0].dimensions.length * (4 if any(b in x[1].lower() for b in THIN + BUILT + ("terminal", "tree")) else 1))
    most = 0; left = room + .5  # a strip of two triangles takes no more than these, else a few such things would all be left out
    for x in small:
        left -= min(24, l["least"], x[3])
        if left < 0: break
        most += 1
    for x in small[most:]: bpy.data.objects.remove(x[0])
    whole_ = AREA.get("whole", [])
    low = reduced_well([(o, k, n, n if o.get("whole") or any(w in k for w in whole_) else want) for o, k, n, want in large + shared(small[:most], room)], l)
    finish(unwrapped([o for o in low if len(o.data.polygons)], l), whole, lname, l, i)

# It is large and far away, and its own light is all it gets
FEW = {"high": 14000, "medium": 8000, "low": 10000, "lowest": 5000}
def behind_part(lname, l, i, b):
    for x in scene.objects:
        if x.type in ("MESH", "CURVE"): x.hide_render = True
    low = []; whole = sum(len(x.data.polygons) for x in b.objects)
    for x in b.objects:
        o = bpy.data.objects.new("low", x.data.copy()); scene.collection.objects.link(o); low.append(o)
        want = max(24, FEW[lname] * len(x.data.polygons) / whole)
        bm = bmesh.new(); bm.from_mesh(o.data)
        # what is flat comes first: thinned out, a ceiling would be gone, and the camera goes through
        if want < len(bm.faces) * 2:
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
            bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(3), verts=bm.verts, edges=bm.edges, delimit={"MATERIAL"})
        bmesh.ops.triangulate(bm, faces=bm.faces); n = len(bm.faces); bm.to_mesh(o.data); bm.free()
        if want < n: thinned(o, want / n)
    # unwrapped() joins them, and with that their materials
    o = unwrapped(low, l); info = write(o, os.path.join(OUT, f"{lname}_{i + 1}.bin")); path = os.path.join(OUT, f"{lname}_{i + 1}.jpg")
    side = l["side"]; image = bpy.data.images.new("behind", side, side); there = bpy.data.images.new("behind there", side, side, float_buffer=True); there.colorspace_settings.name = "Non-Color"
    def onto(to):
        for s in o.material_slots:
            m = s.material; m.use_nodes = True; tree = m.node_tree
            node = tree.nodes.get("behind bake") or tree.nodes.new("ShaderNodeTexImage"); node.name = "behind bake"; node.image = to; node.select = True; tree.nodes.active = node
    o.hide_render = False
    onto(image); bake("COMBINED", SAMPLES, o, use_cage=False)
    onto(there); bake("NORMAL", 1, o, normal_space="OBJECT", use_cage=False)
    a = pixels(image); a[..., :3] = filled(a[..., :3], pixels(there)[..., :3].max(-1) > 0); a[..., 3] = 1; image.pixels.foreach_set(a.ravel()); image.update()
    if side <= 512 or l["packed"]: bc1.write(a[::-1, :, :3] * 255, path[:-4] + ".dds")
    image.filepath_raw = os.path.abspath(path); image.file_format = "JPEG"; image.save(filepath=os.path.abspath(path), quality=92)
    for x in (image, there): bpy.data.images.remove(x)
    said(lname, l, i, None, f"{lname}_{i + 1}", info, more=", behind = true" + (f", only = {{ {', '.join(f'[{q}] = true' for q in places_of(b.place))} }}" if b.place else ""))
    bpy.data.objects.remove(o)

# Things that share a mesh ------------------------------------------------------------------------------------------------

# Their colours, and what of them shines, without any light: one texture for each level. shared_<level>.npz: for each mesh, the
# corners of its triangles as the parts need them
def shared_texture(lname, l, bases):
    low = []; far = {}
    for k, base in enumerate(bases):
        me = mesh_of(base, lname).copy(); far[k] = np.array([3000 + 60 * k, 3000, 50], np.float32)
        nrm = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", nrm)
        me.attributes.new("n0", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", nrm)
        me.attributes.new("which", "INT", "FACE").data.foreach_set("value", [k] * len(me.polygons))
        co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); me.vertices.foreach_set("co", (co.reshape(-1, 3) + far[k]).ravel())
        o = bpy.data.objects.new("shared one", me); scene.collection.objects.link(o); low.append(o)
    o = unwrapped(low, l, True); side = l["side"]; got = []
    for kind in ("DIFFUSE", "EMIT"):
        image = bpy.data.images.new(kind, side, side, alpha=True); image.generated_color = (0, 0, 0, 0)
        for m in {m for m in o.data.materials if m}:
            m.use_nodes = True; node = m.node_tree.nodes.new("ShaderNodeTexImage"); node.image = image
            for n in m.node_tree.nodes: n.select = n == node
            m.node_tree.nodes.active = node
            for n in m.node_tree.nodes:  # metal has no colour of its own
                if n.type == "BSDF_PRINCIPLED" and not n.inputs["Metallic"].is_linked: n.inputs["Metallic"].default_value = 0
        o.hide_render = False
        bake(kind, 1, o, **({"pass_filter": {"COLOR"}} if kind == "DIFFUSE" else {}))
        got.append(pixels(image)); bpy.data.images.remove(image)
    me = o.data; me.calc_loop_triangles()
    def array(things, key, n, kind=np.float32): a = np.empty(len(things) * n, kind); things.foreach_get(key, a); return a.reshape(-1, n) if n > 1 else a
    tri = array(me.loop_triangles, "loops", 3, np.int32); which = array(me.attributes["which"].data, "value", 1, np.int32)[array(me.loop_triangles, "polygon_index", 1, np.int32)]
    co = array(me.vertices, "co", 3)[array(me.loops, "vertex_index", 1, np.int32)]; nrm = array(me.attributes["n0"].data, "vector", 3); uv = array(me.uv_layers["uv"].data, "uv", 2)
    colour, shine = got; mid = np.clip((uv[tri].mean(1) * side).astype(int), 0, side - 1); bright = shine[mid[:, 1], mid[:, 0], :3].max(-1) > .05
    good = colour[..., 3] > .5; a = np.clip(colour[..., :3] + shine[..., :3], 0, 1); a = filled(a.astype(np.float32), good)
    path = os.path.join(OUT, f"shared_{lname}.jpg")
    if side <= 512 or l["packed"]: bc1.write(a[::-1] * 255, path[:-4] + ".dds")
    image = bpy.data.images.new("shared", side, side); image.pixels.foreach_set(np.concatenate([a, np.ones(a.shape[:2] + (1,), np.float32)], -1).ravel()); image.update()
    image.filepath_raw = os.path.abspath(path); image.file_format = "JPEG"; image.save(filepath=os.path.abspath(path), quality=92); bpy.data.images.remove(image)
    out = {}
    for k, base in enumerate(bases):
        t = tri[which == k].reshape(-1); out[f"p{k}"] = co[t] - far[k]; out[f"n{k}"] = nrm[t]; out[f"u{k}"] = uv[t]; out[f"b{k}"] = np.repeat(bright[which == k], 3)
    np.savez(os.path.join(OUT, f"shared_{lname}.npz"), names=np.array(bases), **out)
    print(f"SHARED {lname}: {len(bases)} meshes, {len(tri)} triangles, {bright.sum()} shine, {good.mean():.0%} of the texture used", flush=True)
    bpy.data.objects.remove(o)

SIMPLER = {"high": "medium", "medium": "low", "low": "lowest", "lowest": "lowest"}  # around the maps
def shared_part(lname, l, i, part):
    own = lname if DRAFT or part["of"] is not None or part.get("sprite") else SIMPLER[lname]; f = np.load(os.path.join(OUT, f"shared_{own}.npz")); at = {n: k for k, n in enumerate(f["names"].tolist())}
    P, N, U, B, W, count = [], [], [], [], [], 0; ready = {}
    for _, base, m in part["things"]:
        if base not in ready:
            k = at[base]; p, n = f[f"p{k}"], f[f"n{k}"]
            if not len(p): continue  # nothing is left of it on this level, as of a thin chain of lights
            _, same = np.unique(np.round(np.concatenate([p, n], 1), 3), axis=0, return_inverse=True); ready[base] = p, n, f[f"u{k}"], f[f"b{k}"], same.reshape(-1)
        p, n, u, b, same = ready[base]; m = np.array(m, np.float32).reshape(3, 4)
        p = p @ m[:, :3].T + m[:, 3]; n = n @ np.linalg.inv(m[:, :3]); n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        if np.linalg.det(m[:, :3]) < 0: turn = np.arange(len(p)).reshape(-1, 3)[:, ::-1].reshape(-1); p, n, u, b, same = p[turn], n[turn], u[turn], b[turn], same[turn]
        P.append(p); N.append(n); U.append(u); B.append(b); W.append(same + count); count += same.max() + 1
    if not P: P, N, U, B, W = [np.zeros((3, 3))], [np.array([[0, 0, 1.]] * 3)], [np.zeros((3, 2))], [np.zeros(3, bool)], [np.arange(3)]
    P, N, U, B, W = (np.concatenate(x) for x in (P, N, U, B, W))
    # The light at each corner, a little inside of its triangle: the corner itself may be in the ground or in another leaf
    # Further inside of a large one: next to a rim it is dark, and that would spread over all of the triangle
    t = P.reshape(-1, 3, 3); size = np.sqrt(np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) / 2 + 1e-9)
    inner = (t + (t.mean(1, keepdims=True) - t) * np.clip(size / 8, .06, .4)[:, None, None]).reshape(-1, 3); weight = np.repeat(size, 3)
    # Where boards lie on a large triangle, as on the side of a crate, all of its corners may be under them. So it is looked at
    # in twelve more places, and no corner is much darker than the brightest of them
    big = np.nonzero(size > .5)[0]; n = N.reshape(-1, 3, 3).mean(1)[big]
    a, b_, c_ = (t[big, k] for k in range(3)); four = [(a, (a + b_) / 2, (a + c_) / 2), (b_, (b_ + c_) / 2, (a + b_) / 2), (c_, (a + c_) / 2, (b_ + c_) / 2), ((a + b_) / 2, (b_ + c_) / 2, (a + c_) / 2)]
    more = np.stack([np.stack(q, 1) for q in four], 1).reshape(-1, 3, 3); more = more + (more.mean(1, keepdims=True) - more) * .35
    # Each of the two on its own: in the same plane they would shade each other, by chance, down to black
    def lit(points, normals):
        total = len(points)
        if not total: return np.zeros((0, 3), np.float32)
        me = bpy.data.meshes.new("light"); me.vertices.add(total); me.vertices.foreach_set("co", points.astype(np.float32).ravel()); me.loops.add(total); me.loops.foreach_set("vertex_index", np.arange(total, dtype=np.int32))
        me.polygons.add(total // 3); me.polygons.foreach_set("loop_start", np.arange(total // 3, dtype=np.int32) * 3); me.update(calc_edges=True); me.shade_smooth(); me.normals_split_custom_set(normals.astype(np.float32).tolist())
        m = bpy.data.materials.new("grey"); m.use_nodes = True; nodes_ = m.node_tree.nodes; nodes_.clear(); a, b_ = nodes_.new("ShaderNodeBsdfDiffuse"), nodes_.new("ShaderNodeOutputMaterial"); a.inputs["Color"].default_value = (.5, .5, .5, 1); m.node_tree.links.new(a.outputs[0], b_.inputs["Surface"])
        me.materials.append(m); c = me.color_attributes.new("light", "FLOAT_COLOR", "CORNER"); me.color_attributes.active_color = c
        o = bpy.data.objects.new("light", me); scene.collection.objects.link(o); around(i)
        bake("DIFFUSE", max(64, SAMPLES * 4), o, pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
        got = np.empty(total * 4, np.float32); o.data.color_attributes["light"].data.foreach_get("color", got); bpy.data.objects.remove(o); return got.reshape(-1, 4)[:, :3]
    light = lit(inner, N); seen = lit(more.reshape(-1, 3), np.repeat(n, 12, 0))
    seen = np.sort(seen.reshape(-1, 12, 3), 1)[:, 8:].mean(1)
    least = np.zeros((len(t), 3), np.float32); least[big] = seen * .5; light = np.maximum(light, np.repeat(least, 3, 0))
    much = np.bincount(W, weight); light = np.stack([np.bincount(W, light[:, k] * weight) / np.maximum(much, 1e-9) for k in range(3)], -1)[W]
    light = np.where(light <= .0031308, light * 12.92, 1.055 * np.maximum(light, 1e-9) ** (1 / 2.4) - .055); light[B] = 1
    light = np.concatenate([np.clip(np.round(light * 127.5), 0, 255), np.zeros((len(P), 1))], 1).astype(np.uint8)
    path = os.path.join(OUT, f"{lname}_{i + 1}.bin"); tri = np.arange(len(P)); of = part["of"]; two = None
    info = stored(path, P, U, light, tri)
    move = AREA.get("moved", {}).get(str(of + 1)) if of is not None else None
    if move: two = stored(path[:-4] + "_moved.bin", P, U, light, tri, move[5:])
    said(lname, dict(l, side=LEVELS[own]["side"], packed=LEVELS[own]["packed"]), i, of, f"shared_{own}", info, two, ", lit = true" + (", sprite = {}, at = {{ {}, {} }}".format(*part.get("sprite")) if part.get("sprite") else ""))

# In parts of so many corners at most, each of what stands close together. Of those around the maps the nearest
ROOM, FARTHEST = 60000, 8
def shared_parts():
    out = []; cells = np.array(sorted({(round(v.co.x), round(v.co.y)) for g in high[:MAPS] for o, _ in g for v in o.data.vertices}), np.float32)
    look = [TO_EYE] + [e for e in EYES if .6 < e.z < .8][::3]; size = {}
    for of in [*range(MAPS), None]:
        things = []
        for c in sorted((c for c in copies.values() if c.part == of and c.sprite is None), key=lambda c: c.name):
            if c.base not in size: size[c.base] = [sum(len(q.vertices) for q in mesh_of(c.base, n).polygons) for n in ("high", "medium")]
            x, y, far = (c.box[0] + c.box[3]) / 2, (c.box[1] + c.box[4]) / 2, 0
            if of is None:
                z = (c.box[2] + c.box[5]) / 2
                if all(SCENE.ray_cast(q, e)[0] for q in (Vector((x, y, c.box[5])), Vector((x, y, z))) for e in look): continue  # under the maps
                far = float(np.min((cells[:, 0] - x) ** 2 + (cells[:, 1] - y) ** 2))
            things.append((far, x, y, size[c.base][of is None], c))
        if of is None:
            things.sort(key=lambda t: t[0]); n = 0
            for k, t in enumerate(things):
                n += t[3]
                if n > ROOM * FARTHEST: things = things[:k]; break
        def halved(t):
            if sum(x[3] for x in t) <= ROOM or len(t) < 2: return [t]
            axis = 1 if np.ptp([x[1] for x in t]) > np.ptp([x[2] for x in t]) else 2; t = sorted(t, key=lambda x: x[axis]); return halved(t[:len(t) // 2]) + halved(t[len(t) // 2:])
        if things: out += [(of, [t[4] for t in g]) for g in halved(things)]
    return out + [(None, [c]) for c in sorted(copies.values(), key=lambda c: c.name) if c.sprite is not None]

# What a part looks like comes from its own things, those near it, the light, and how it is made
def digest(*things):
    h = hashlib.sha1()
    for t in things: h.update(t if isinstance(t, bytes) else json.dumps(t, sort_keys=True, default=str).encode()); h.update(b"|")
    return h.hexdigest()
def values(x, deep=0):  # of nodes and lights: whatever can be set
    out = [x.bl_rna.identifier]
    for p in x.bl_rna.properties:
        if p.identifier in ("rna_type", "name", "location", "location_absolute", "width", "height", "dimensions", "select", "parent", "label", "hide", "session_uid", "users", "preview", "tag", "original", "animation_data", "bl_width_default"): continue
        try: v = getattr(x, p.identifier)
        except Exception: continue
        if p.type in ("BOOLEAN", "INT", "FLOAT"): out.append([p.identifier, [round(float(k), 5) for k in np.ravel(v)] if getattr(p, "is_array", False) else round(float(v), 5)])
        elif p.type in ("STRING", "ENUM"): out.append([p.identifier, sorted(v) if isinstance(v, set) else str(v)])
        elif isinstance(v, bpy.types.Image): out.append([v.name, list(v.size), v.filepath, digest(bytes(v.packed_file.data)) if v.packed_file else None])
        elif isinstance(v, bpy.types.NodeTree): out.append(nodes(v))
        elif isinstance(v, (bpy.types.ColorRamp, bpy.types.CurveMapping, bpy.types.CurveMap)) and deep < 4: out.append(values(v, deep + 1))
        elif p.type == "COLLECTION" and p.identifier in ("elements", "curves", "points") and deep < 4: out.append([values(k, deep + 1) for k in v])
    return out
trees = {}
def nodes(tree):
    me = tree.as_pointer()  # the ones of materials all have the same name
    if me in trees: return trees[me]
    trees[me] = tree.name_full
    got = [[n.name, values(n), [[i.identifier, np.ravel(i.default_value).astype(str).tolist() if hasattr(i, "default_value") and not isinstance(i.default_value, bpy.types.ID) else None] for i in n.inputs]] for n in tree.nodes]
    links = sorted([l.from_node.name, l.from_socket.identifier, l.to_node.name, l.to_socket.identifier] for l in tree.links)
    trees[me] = digest(got, links); return trees[me]
stuffs = {}
def stuff(m):
    if not m: return None
    if m.name not in stuffs: stuffs[m.name] = digest(nodes(m.node_tree) if m.node_tree else values(m))
    return stuffs[m.name]
shapes = {}
def shape(o):
    if o.name in shapes: return shapes[o.name]
    me = o.data; got = [[stuff(s.material) for s in o.material_slots] or [stuff(m) for m in me.materials], [list(map(lambda v: round(v, 4), r)) for r in o.matrix_world]]
    for what, key, kind, n in ((me.vertices, "co", np.float32, 3), (me.loops, "vertex_index", np.int32, 1), (me.polygons, "loop_total", np.int32, 1), (me.polygons, "material_index", np.int32, 1), (me.polygons, "use_smooth", bool, 1)):
        a = np.empty(len(what) * n, kind); what.foreach_get(key, a); got.append(digest((np.round(a, 4) + 0).tobytes() if n == 3 else a.tobytes()))
    for a in me.attributes:
        if a.name.startswith(".") or a.name in ("position", "sharp_face", "material_index"): continue
        key, n = {"FLOAT_VECTOR": ("vector", 3), "FLOAT2": ("vector", 2), "FLOAT_COLOR": ("color", 4), "BYTE_COLOR": ("color", 4), "FLOAT": ("value", 1), "INT": ("value", 1), "BOOLEAN": ("value", 1)}.get(a.data_type, (None, 0))
        if key: v = np.empty(len(a.data) * n, np.float32); a.data.foreach_get(key, v); got.append([a.name, digest(np.round(v, 4).tobytes())])
    shapes[o.name] = digest(got); return shapes[o.name]
def made_plan():
    crowds = groups() if many else []
    light = [[values(o.data), nodes(o.data.node_tree) if o.data.node_tree else None, [list(map(lambda v: round(v, 4), r)) for r in o.matrix_world]] for o in sorted(scene.objects, key=lambda o: o.name) if o.type == "LIGHT" and not o.hide_render]
    usual = [VERSION, light, nodes(scene.world.node_tree) if scene.world and scene.world.node_tree else None, values(scene.view_settings), {k: v for k, v in AREA.items() if k not in ("file", "places", "pics", "farms", "area", "backs", "behind", "floors")}]
    boxes = {o.name: box_of([o]) for g in high for o, _ in g}; out = []; meshes = {}
    def mesh(base, lname):
        me = mesh_of(base, lname)
        if me.name not in meshes: o = bpy.data.objects.new("one", me); meshes[me.name] = shape(o); shapes.pop(o.name); bpy.data.objects.remove(o)
        return meshes[me.name]
    def placed(c): return [c.base, [round(v, 4) for row in c.at for v in row][:12]]
    def beside(box): return [c for c in copies.values() if c.sprite is None and (not box or reaches(c.box, box))]
    for i, group in enumerate(high):
        box = box_of([o for o, _ in group]); near = [o for g in high for o, _ in g if i >= MAPS or box and reaches(boxes[o.name], box)]
        out.append(dict(kind="around" if i >= MAPS else "map", box=box, faces=sum(len(o.data.polygons) for o, _ in group), near=sum(len(o.data.polygons) for o in near),
            key=digest(usual, i, sorted([kind, shape(o)] for o, kind in group), sorted(shape(o) for o in near), sorted([mesh(c.base, "high"), placed(c)] for c in beside(None if i >= MAPS else box)))))
    if crowds:
        ones = {}
        for m in many:
            x = many[m][0]; n = bpy.data.objects.new("one", bpy.data.meshes.new_from_object(x.evaluated_get(dg), depsgraph=dg)); ones[m] = shape(n), len(n.data.polygons); shapes.pop(n.name); bpy.data.objects.remove(n)
        for c in crowds:
            faces = sum(f for _, f in ones.values())
            out.append(dict(kind="crowd", box=None, faces=faces, near=faces, things=c, key=digest(usual, len(out), sorted(ones.items()), [[m, [list(map(lambda v: round(v, 4), r)) for r in bpy.data.objects[n].matrix_world]] for _, n, m, _, _ in c])))
    bases = sorted({c.base for c in copies.values()}); every = digest(VERSION, DRAFT, AREA.get("sharp"), [[b, [mesh(b, n) for n in LEVELS]] for b in bases])
    for of, things in shared_parts():
        box = [f(c.box[j] for c in things) for f, js in ((min, (0, 1, 2)), (max, (3, 4, 5))) for j in js]; near = [o for g in high for o, _ in g if reaches(boxes[o.name], box)]
        c = things[0]; at = c.at.translation; sprite = c.sprite is not None and [c.sprite, round(at.x * 16 + CX), round(CY - at.y * 8 - at.z * ZK)]
        out.append(dict(kind="shared", of=of, sprite=sprite, box=box, faces=len(things), near=sum(len(o.data.polygons) for o in near), things=[[c.name, *placed(c)] for c in things],
            key=digest(usual, every, of, sprite, sorted(placed(c) for c in things), sorted(shape(o) for o in near), sorted([mesh(c.base, "high"), placed(c)] for c in beside(box)))))
    for b in behinds:
        faces = sum(len(o.data.polygons) for o in b.objects)
        out.append(dict(kind="behind", place=b.place, box=None, faces=faces, near=faces, key=digest(usual, "behind 3", b.place if places_of(b.place) == [b.place] else places_of(b.place), sorted(shape(o) for o in b.objects))))
    json.dump(dict(area=name, parts=out, shared=bases, shared_key=every if bases else None), open(os.path.join(OUT, "plan.json"), "w"), indent=1)
    print("PLAN", len(out), "parts"); print("DONE")
if PLAN: made_plan(); sys.exit(0)
if SHARED:
    for lname, l in LEVELS.items():
        if (not ONLY or lname in ONLY.split(",")) and plan["shared"]: shared_texture(lname, l, plan["shared"]); step(f"shared {lname}")
    have = os.path.join(OUT, "shared.json"); json.dump([plan["shared_key"], ONLY], open(have, "w")); print("DONE"); sys.exit(0)

wholes, looked = {}, {}
crowds = [p["things"] for p in plan["parts"] if p["kind"] == "crowd"]
COUNT = len(high) + len(crowds) + sum(p["kind"] == "shared" for p in plan["parts"]) + len(behinds)
if COUNT != len(plan["parts"]): raise SystemExit("plan.json is not of this file")
# One part after the other with all of its levels, and then nothing of it stays: several runs at a time need the memory
for i in range(COUNT):
    if i + 1 not in PARTS: continue
    for lname, l in LEVELS.items():
        if ONLY and lname not in ONLY.split(","): continue
        if plan["parts"][i]["kind"] == "shared": shared_part(lname, l, i, plan["parts"][i]); step(f"{lname} {i + 1} light"); continue
        if plan["parts"][i]["kind"] == "behind": behind_part(lname, l, i, behinds[i - COUNT + len(behinds)]); step(f"{lname} {i + 1} light"); continue
        if i >= len(high):
            for less in (1, .75, .55, .4):
                room = max(l["most"], 16 * GROUP) * less
                try: crowd(lname, dict(l, most=int(room), each=int(500 * less), side=min(l["side"], 1024 if lname == "high" else 512)), i, crowds[i - len(high)]); break
                except TooMany as e: print("AGAIN", e, flush=True)
            else: raise SystemExit(f"{lname} {i + 1}: too many corners")
            continue
        group = high[i]
        if i not in wholes:
            for x, kind in group:
                if kind != "ground": face_out(x); continue
                bm = bmesh.new(); bm.from_mesh(x.data)  # folded over at a shore
                bmesh.ops.reverse_faces(bm, faces=[f for f in bm.faces if f.normal.z < 0]); bm.to_mesh(x.data); bm.free()
            step("turned")
            for flat in (.08, .015) if i < MAPS else ():
                t = time.time(); found = painted(group, flat); left_out.setdefault(flat, {}).update(found)
                print(f"PAINTED {i + 1}: {sum(map(len, found.values()))} of {sum(len(x.data.polygons) for x, _ in group)} faces, {time.time() - t:.0f} s", flush=True)
            wholes[i] = joined(group); step(f"part {i + 1} joined")
        # A part has room for 65535 corners, and angular things have many
        most = 1; tried = set()
        for less, flat in ((1, .015), (1, .08), (.93, .08), (.85, .08), (.78, .08), (.7, .08), (.6, .08), (.5, .08), (.4, .08), (.3, .08)):
            flat = max(flat, l["flat"])
            if less > most or (less, flat) in tried: continue
            tried.add((less, flat))
            if i < MAPS and flat not in looked.setdefault(i, {.015, .08}): left_out.setdefault(flat, {}).update(painted(group, flat)); looked[i].add(flat)
            try: part(group, wholes[i], lname, dict(l, flat=flat, most=l["most"] * less, side=l["side"] if i < len(parts) else min(l["side"], 1024)), i); break
            except TooMany as e: print("AGAIN", e, flush=True); most = less * 65535 / e.rows * 1.04 if e.rows > 68000 else most
        else: raise SystemExit(f"{lname} {i + 1}: too many corners")
    key = os.path.join(OUT, f"part_{i + 1}.json"); have = json.load(open(key)) if os.path.exists(key) else {}
    for lname in LEVELS:
        if not ONLY or lname in ONLY.split(","): have[lname] = [plan["parts"][i]["key"], DRAFT, SAMPLES]
    json.dump(have, open(key, "w"))
    for o in [x for x in (wholes.pop(i, None),) if x]: bpy.data.objects.remove(o)
    for things in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for x in [x for x in things if not x.users]: things.remove(x)

print("DONE")
