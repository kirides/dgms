# Makes the files of a 3D area for a resource pack (docs/modding.md, "Areas in 3D") out of a Blender file:
#   blender -b "Area.blend" -P tools/places3d/export.py -- area.json OUT_FOLDER [--only high] [--samples 256]
# The Blender file shows the area as the pictures of the game do: from the south, 30 degrees from above, 16 px of the
# picture for one unit. It has a collection "<Area> 1", "<Area> 2", ... for each part, a collection "Walkable" and
# "Water"; what is in other collections is left out. area.json says where the pictures of the places lie in it:
#   { area, margin, w, h, order = [picture, ...], places = { picture: place }, pics = { picture: [x, y] } }
# and, where it is not as usual:
#   scene: the scene of the file; parts: [[collection, ...], ...]: what each part is made of
#   shift: [x, y] px that the middle of the world is away from the middle of the picture
#   around: collections with what lies around the maps, like trees and rocks up to the horizon. What is near is shown:
#           large things as parts of their own, things that are there many times share one small mesh each
#   groups: 8: of what is there many times, so many times 300 are shown, 4 times if nothing is said
#   group: 60: so many instead of 300 in each part, for things that have many corners even when they are simple
#   floor: [columns, rows]: into so many parts a painted "Water" is cut, which is no water then but the ground
#   farms: { picture: number }: instead of places, for the picture of a farm
#   fine: 2.5: so many times the usual triangles, for a room, of which only one is shown at a time
#         { level: 2.5, ... } for each level
#   whole: [part of a name, ...]: these keep all of their triangles, except in lowest
#   sharp: 2: textures of low and lowest have sides so many times as long, for a small area with fine paint
#   moved: { number of a part: [place, x, y, w, h, dx, dy] }: while the player is in this place, the part lies dx, dy px away
#           from where it is else, and so does the ground in that part of the picture. For a place whose halves the landscape
#           has further apart than the picture
#   skip: [part of a name, ...]: these objects are left out, as those that come and go with the story
#   tint: { but: [number of a part, ...], times, plus: [r, g, b] }: colour * times + plus, for a place whose picture lies like
#           glass on the one behind it
#   sea: false: "Water" is left out
#   only, except: { number of a part: [place, ...] }: it is shown while the player is there, or is not there
#
# Each part becomes one mesh with one texture. The texture holds the colours of all materials together with sun, shadows
# and light from the sky (Cycles), so that the game only has to show it. For each level of detail:
#   <level>_<n>.bin   vertices (20 bytes: x, y, height as floats in px of the picture, texture place as 2 x 16 bit,
#                     normal as 4 x 8 bit), then the numbers of the corners, 16 bit each
#   <level>_<n>.jpg   its texture; of low and lowest also as .dds, see bc1.py
# and for all levels:
#   heights.bin       how high the ground is that one sees at each 4 x 4 px of the picture, one byte each
#   area.lua          what the game has to know about them
import time
import bpy, bmesh, sys, os, json, math, struct
import numpy as np
from collections import Counter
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
ONCE = not ONLY or "," in ONLY  # there are levels that can take over the light of the first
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
for n in ("low", "lowest"): LEVELS[n]["side"] *= AREA.get("sharp", 1)
for n, l in LEVELS.items():
    by = AREA.get("fine", 1); by = by.get(n, 1) if isinstance(by, dict) else by
    for k in ("ground", "other", "least", "most"): l[k] = l[k] * by
for n, l in LEVELS.items(): l["packed"] = n in ("low", "lowest")
TO_EYE = Vector((0, -math.cos(math.radians(30)), math.sin(math.radians(30))))

if "scene" in AREA: bpy.context.window.scene = bpy.data.scenes[AREA["scene"]]
scene = bpy.context.scene
name = AREA["area"]
parts = [[bpy.data.collections[c] for c in p] for p in AREA.get("parts") or [[f"{name} {i + 1}"] for i in range(len(AREA["order"]))]]
FLOOR = AREA.get("floor", 0)
water = [o for o in bpy.data.objects if any(c.name == "Water" for c in o.users_collection)] if AREA.get("sea", True) or FLOOR else []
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
walkable = [o for o in scene.objects if any(c.name.split(".")[0] == "Walkable" for c in o.users_collection)]
for o in scene.objects:
    if any(c.name.split(".")[0] in ("Player", "Walkable", "Edge", "People") for c in o.users_collection): o.hide_render = True
def copy_of(o, kind): return bpy.data.objects.new("full " + o.name, solid(o, dg)), kind
used = []
extra = [o for o in scene.objects if any(c.name.split(".")[0] == "Terminals" for c in o.users_collection)]
for k, p in enumerate(parts):
    group = []
    for o in extra:  # "... map 131 terminal": belongs to that picture
        at = o.name.split(" map ")[-1].split()[0]; order = AREA["order"]
        if k == max([j for j, q in enumerate(order) if q.startswith(at)], default=0): group.append(copy_of(o, "terminal")); used.append(o)
    for c in p:
        for o in list(c.all_objects):
            if any(w in o.name for w in AREA.get("skip", [])): o.hide_render = True  # nor its shadow and its light
            if o.type not in ("MESH", "CURVE") or o.hide_render or o in used: continue
            group.append(copy_of(o, o.name.removeprefix(c.name).strip().rstrip("0123456789.").strip())); used.append(o)
    high.append(group)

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
        if o.type not in ("MESH", "CURVE") or o.hide_render or o in used: continue
        used.append(o)
        if o.data.users > 1 and o.dimensions.length < 40:
            at = o.matrix_world.translation
            if outside(at.x, at.y) < AROUND: many.setdefault(o.data.name, []).append(o)
            continue
        n, kind = copy_of(o, "around")
        if cut(n.data): lands.append((n, "around"))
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
if lands: high.append(lands)
for o in used: o.hide_render = True  # the copies take their place: twice the same surface would lie in its own shadow
for group in high:
    for o, _ in group: scene.collection.objects.link(o)
BUILT = ("crate", "stool", "ladder", "block", "portal", "signal", "totem")  # small parts close to each other
THIN = ("ladder", "rail", "fence", "gate", "bridge", "pole", "rope")  # nothing would be left of them with few triangles
WAYS = ("bridge", "plank")  # all of their boards are shown, as there is nothing under them
BOXES = ("crate", "block")  # with few triangles only their hull is left, their texture shows the rest; heaps too
PROPS = ("berg", "cone", "heap", "ball", "flat", "drift", "crate", "stool", "ladder", "block", "portal", "signal", "totem", "foam")

everything = bmesh.new()
for group in high[:MAPS]:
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
        if seen(co, f.normal) or ground and (f.normal.z > 0 or f.normal.z > -.35 and not seen(co, -f.normal)): stays.add(f)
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
        bm.normal_update()  # faces next to each other that look about the same way are turned together
        # From how many sides: a ramp without a bottom is seen from below too, but only from a few
        def free(at, n): return sum(n.dot(eye) > 0 and SCENE.ray_cast(at + n * .02 + eye * .02, eye)[0] is None for eye in EYES)
        left = set(bm.faces); wrong = []
        while left:
            piece = [left.pop()]; votes = 0
            for f in piece:
                at = f.calc_center_median(); votes += (free(at, f.normal) - free(at, -f.normal)) * f.calc_area()
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left and g.normal.dot(f.normal) > .5: left.remove(g); piece.append(g)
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
    zero = -math.floor(h.min()); step = max(1, math.ceil((h.max() + zero) / 255 * 100) / 100)
    for place, x, y, w, k, dx, dy in AREA.get("moved", {}).values():
        c = [round(v / CELL) for v in (x + AREA["margin"], y + AREA["margin"], w, k, dx, dy)]; was = h.copy()
        for j in range(c[1], c[1] + c[3]):
            for i in range(c[0], c[0] + c[2]):
                if 0 <= j < rows and 0 <= i < cols and 0 <= j - c[5] < rows and 0 <= i - c[4] < cols: h[j, i] = was[j - c[5], i - c[4]]
    open(os.path.join(OUT, "heights.bin"), "wb").write(np.clip(np.round((h + zero) / step), 0, 255).astype(np.uint8).tobytes())
    return cols, rows, zero, step

# What is painted on in the models lies on a larger surface or hardly before it, like the panels on a wall. The texture of
# what is behind shows it as well, and in the game the two would flicker: such faces are left out. Gives { object: faces }
# Near by, where it is sharper than the texture, only what lies in the same plane
def painted(group, FLAT):
    V, F, whose, patch, areas = [], [], [], [], []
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
        for q in me.polygons: F.append([b + k for k in q.vertices]); whose.append((o.name, q.index, kind)); patch.append(mine[q.index])
    if not F: return {}
    tree = BVHTree.FromPolygons(V, F); gone = {}; dead = set(); lift = {}
    normals = []
    for f in F:
        n = Vector()
        for k in range(len(f)): n += V[f[k]].cross(V[f[(k + 1) % len(f)]])
        normals.append(n.normalized())
    for k in sorted(range(len(F)), key=lambda k: areas[patch[k]]):
        n = normals[k]; name, index, kind = whose[k]
        if areas[patch[k]] > 60 or n.length < .5: continue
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
def copied(o, kind, l):  # l["flat"]: how far what is painted on may lie before the rest, in units
    me = o.data.copy(); bm = bmesh.new(); bm.from_mesh(me)
    gone = left_out.get(l["flat"], {}).get(o.name)
    if gone: bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[bm.faces[k] for k in gone], context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    if level is not None:  # deep under water
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < level - .35 for v in f.verts)], context="FACES")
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
    want = area * l["ground"] if kind == "ground" else max(l["least"], 260 if any(b in kind for b in BUILT) else 0, l["least"] * 6 if any(b in kind.lower() for b in THIN) else 0, area * l["other"] * (3 if "foam" in kind else 1))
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

# In a scene of its own: in the one with everything, each change takes a third of a second
bench = bpy.data.scenes.new("bench")
def thinned(o, ratio):
    bench.collection.objects.link(o); m = o.modifiers.new("less", "DECIMATE"); m.ratio = ratio; m.use_symmetry = False
    layer = bench.view_layers[0]; layer.update(); g = layer.depsgraph
    o.data = bpy.data.meshes.new_from_object(o.evaluated_get(g), depsgraph=g); o.modifiers.clear(); bench.collection.objects.unlink(o)

# A thing built of many simple pieces, like boards and slabs, would fall apart: its pieces stay as they are or, when they are
# among the smallest, are left out, since the picture on what is behind them shows them too. Gives what is left to thin out
SIMPLE = 40  # triangles
LARGE = 12  # length * width from which a floor or a wall always stays: without it one would look into nothing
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
    pieces = sorted_pieces(small, want, any(b in kind.lower() for b in WAYS)) if want < n and kind != "ground" else None
    crown = pieces and pieces[3]
    if pieces: _, n, want, _ = pieces
    if want < n:
        thinned(small, want / n)
    bm = bmesh.new(); bm.from_mesh(small.data)
    if pieces: bm.from_mesh(pieces[0])
    sort_out(bm, kind == "ground")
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

class TooMany(Exception): pass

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
    px = np.stack([p[:, 0] * 16 + CX + by[0], CY + by[1] - p[:, 1] * 8, p[:, 2] * ZK], -1).astype("<f4")
    q = np.clip(np.round(np.stack([uv[:, 0], 1 - uv[:, 1]], -1) * 65535), 0, 65535).astype("<u2")
    n = np.clip(np.round((nrm * .5 + .5) * 255), 0, 255).astype(np.uint8); n = np.concatenate([n, np.full((len(n), 1), 255, np.uint8)], 1)
    row = np.concatenate([px.view(np.uint8).reshape(-1, 12), q.view(np.uint8).reshape(-1, 4), n], 1)
    rows, back = np.unique(row, axis=0, return_inverse=True); index = back.reshape(-1)[tri]
    # corners near each other in the file are near each other in the memory of the graphics chip
    order = np.argsort(index.reshape(-1, 3).min(1), kind="stable"); index = index.reshape(-1, 3)[order].reshape(-1)
    if len(rows) > 65535: raise TooMany(f"{path}: {len(rows)} corners, 65535 are possible")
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

# Only what is near throws its light and shadow here: the rest would only cost time
NEAR = 20
spaces = {}
def around(i):
    def space(k):
        if k not in spaces:
            co = [o.matrix_world @ Vector(c) for o, _ in high[k] for c in o.bound_box]
            spaces[k] = [f(c[j] for c in co) for f in (min, max) for j in (0, 1)] if co else [0, 0, 0, 0]
        return spaces[k]
    for k, group in enumerate(high):
        if i < MAPS and k < MAPS: a, b = space(i), space(k); far = max(a[0] - b[2], b[0] - a[2], a[1] - b[3], b[1] - a[3]) > NEAR
        else: far = False
        for o in [wholes[k]] if k in wholes else [o for o, _ in group]: o.hide_render = far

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
    baking.cycles.device = scene.cycles.device if kind in ("COMBINED", "AO") else "CPU"; baking.cycles.samples = samples
    bpy.context.window.scene = baking; bpy.context.view_layer.update()
    try:
        select([x for x in (full, o) if x], o)
        bpy.ops.object.bake(type=kind, use_selected_to_active=bool(full), margin=0, **more)
    finally: bpy.context.window.scene = scene
# The light is worked out once, for the finest level: the others get the finished picture of that one
finest = {}
def texture(o, number, full, l, path):
    made = finest.get(number)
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
    around(number)
    usual = dict(full=made or full, cage=cage, use_cage=True, cage_object=cage.name, max_ray_distance=1)
    node.image = image; bake("EMIT", 8, o, **usual) if made else bake("COMBINED", SAMPLES, o, **usual)
    node.image = way[0]; bake("NORMAL", 1, o, normal_space="OBJECT", **usual)
    node.image = way[2]
    if not made: bake("AO", 8, o, **usual)
    node.image = way[1]; bake("NORMAL", 1, o, normal_space="OBJECT")
    # Nothing was found there, or the inside of something, or what lies under something else: that is hidden, but would show
    # as a dark rim
    there, own, free = (pixels(i)[..., :3] for i in way)
    good = (there.max(-1) > 0) & (own.max(-1) > 0) & (((there * 2 - 1) * (own * 2 - 1)).sum(-1) > 0) & ((free[..., 0] > .15) | bool(made))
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
    if not made and ONCE:
        light = m.node_tree.nodes.new("ShaderNodeEmission"); node.image = image
        m.node_tree.links.new(node.outputs[0], light.inputs[0]); m.node_tree.links.new(light.outputs[0], next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs[0])
        finest[number] = o
    for i in way + ([] if number in finest and finest[number] == o else [image]): bpy.data.images.remove(i)
    bpy.data.objects.remove(cage)

for o in water: o.hide_render = True
prepare_cycles()
if "--skip-heights" not in args:
    cols, rows, zero, step = heights()
    lines = [f"  name = {json.dumps(name)},", f"  w = {W},", f"  h = {H},"]
    for kind in ("places", "farms"):
        if not AREA.get(kind): continue
        lines.append(f"  {kind} = {{")
        for p in AREA["order"]:
            if str(p) not in AREA[kind]: continue
            x, y = AREA["pics"][p]; lines.append(f"    [{AREA[kind][p]}] = {{ {x + AREA['margin']}, {y + AREA['margin']} }},")
        lines.append("  },")
    lines += [f'  heights = {{ file = "heights.bin", cell = {CELL}, columns = {cols}, rows = {rows}, zero = {zero}, step = {step}{chr(44) + " cover = " + chr(34) + "cover.bin" + chr(34) if covered else ""} }},']
    if level is not None and not FLOOR: lines.append(f"  sea = {{ height = {level * ZK:.2f}, colour = {{ {option('sea', '0.267, 0.220, 0.816')} }} }},")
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
def unwrapped(low, l):
    select(low, low[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active
    while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="uv"); o.data.shade_smooth(); o.data.set_sharp_from_angle(angle=math.radians(40))
    select([o], o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0, area_weight=0, scale_to_bounds=False)
    # Of a roof with steps, one part may lie over another there: such faces get places of their own
    tools = bpy.context.scene.tool_settings; tools.use_uv_select_sync = True
    for limit in (25, 1, None):
        if limit != 25:  # what was laid out on its own fills the whole texture: back to the size of the rest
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
    return o

def finish(o, full, lname, l, i, places=None):
    move = AREA.get("moved", {}).get(str(i + 1)); two = None
    try:
        info = write(o, os.path.join(OUT, f"{lname}_{i + 1}.bin"), places)
        if move: two = write(o, os.path.join(OUT, f"{lname}_{i + 1}_moved.bin"), places, move[5:])
    except TooMany: bpy.data.objects.remove(o); raise
    o.hide_render = True
    texture(o, i, full, l, os.path.join(OUT, f"{lname}_{i + 1}.jpg"))
    small = f', compressed = "{lname}_{i + 1}.dds"' if l["side"] <= 512 or l["packed"] else ""
    for word in ("only", "except"):
        if str(i + 1) in AREA.get(word, {}): small += f", {word} = {{ {', '.join(f'[{p}] = true' for p in AREA[word][str(i + 1)])} }}"
    def row(file, info, more=""):
        box = ", ".join(f"{math.floor(v) if k < 2 else math.ceil(v)}" for k, v in enumerate(info["box"]))
        space = ", ".join(f"{math.floor(v) if k < 3 else math.ceil(v)}" for k, v in enumerate(info["space"]))
        return f'{{ file = "{file}.bin", texture = "{lname}_{i + 1}.jpg", vertices = {info["vertices"]}, corners = {info["corners"]}, box = {{ {box} }}, space = {{ {space} }}{small}{more} }}'
    line = row(f"{lname}_{i + 1}", info, f", except = {{ [{move[0]}] = true }}" if move else "")
    if move: line += ",\n    " + row(f"{lname}_{i + 1}_moved", two, f", only = {{ [{move[0]}] = true }}")
    open(os.path.join(OUT, f"{lname}_{i + 1}.txt"), "w").write(line)
    print("PART", lname, i + 1, info["corners"] // 3, "triangles", info["vertices"], "corners", flush=True)
    if finest.get(i) != o: bpy.data.objects.remove(o)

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
    for k, x in enumerate(o.data.materials): m = index[x.name]; places[k] = (many[m][0], [bpy.data.objects[n].matrix_world for _, q, n in spots if q == m])
    print("CROWD", len(spots), "things of", len(low), "kinds,", each, "triangles each at most", flush=True)
    finish(o, whole, lname, l, i, places)

LARGE = 8  # units, from corner to corner
def part(group, whole, lname, l, i):
    low = [x for x in (copied(o, k, l) for o, k in group) if x]
    # When it is too much: what is large comes first, but takes at most seven tenths if there is something else. The rest is
    # for the small things, each a part of it, and the smallest are left out before nothing would be left of any
    large = [x for x in low if x[0].dimensions.length > LARGE]; small = [x for x in low if x[0].dimensions.length <= LARGE]
    def shared(things, room):
        if sum(x[3] for x in things) <= room: return list(things)
        cap = 1e9
        for k, want in enumerate(sorted(x[3] for x in things)):
            if want * (len(things) - k) > room: cap = room / (len(things) - k); break
            room -= want
        return [(o, k, n, min(want, cap)) for o, k, n, want in things]
    wanted = sum(x[3] for x in small)
    large = shared(large, max(l["most"] * .7, l["most"] - wanted)); room = l["most"] - sum(x[3] for x in large)
    small.sort(key=lambda x: -x[0].dimensions.length * (4 if any(b in x[1].lower() for b in THIN + BUILT + ("terminal", "tree")) else 1)); most = int(room / min(24, l["least"]))
    for x in small[most:]: bpy.data.objects.remove(x[0])
    whole_ = AREA.get("whole", []) if lname != "lowest" else []
    low = [reduced(o, k, n, n if any(w in k for w in whole_) else want) for o, k, n, want in large + shared(small[:most], room)]
    finish(unwrapped([o for o in low if len(o.data.polygons)], l), whole, lname, l, i)

wholes, looked = {}, {}
crowds = groups() if many else []
COUNT = len(high) + len(crowds)
# One part after the other with all of its levels, and then nothing of it stays: several runs at a time need the memory
for i in range(COUNT):
    if PARTS and str(i + 1) not in PARTS.split(","): continue
    for lname, l in LEVELS.items():
        if ONLY and lname not in ONLY.split(","): continue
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
            for flat in (.08, .015) if i < MAPS else ():
                t = time.time(); found = painted(group, flat); left_out.setdefault(flat, {}).update(found)
                print(f"PAINTED {i + 1}: {sum(map(len, found.values()))} of {sum(len(x.data.polygons) for x, _ in group)} faces, {time.time() - t:.0f} s", flush=True)
            wholes[i] = joined(group)
        # A part has room for 65535 corners, and angular things have many
        for less, flat in ((1, .015), (1, .03), (1, .08), (.85, .08), (.7, .08), (.6, .08), (.5, .08), (.4, .08)):
            if flat < l["flat"]: continue
            if i < MAPS and flat not in looked.setdefault(i, {.015, .08}): left_out.setdefault(flat, {}).update(painted(group, flat)); looked[i].add(flat)
            try: part(group, wholes[i], lname, dict(l, flat=flat, most=l["most"] * less, side=l["side"] if i < len(parts) else min(l["side"], 1024)), i); break
            except TooMany as e: print("AGAIN", e, flush=True)
        else: raise SystemExit(f"{lname} {i + 1}: too many corners")
    for o in [x for x in (finest.pop(i, None), wholes.pop(i, None)) if x]: bpy.data.objects.remove(o)
    for things in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for x in [x for x in things if not x.users]: things.remove(x)

# Parts can be made by several runs at a time (--only, --parts): the one that ends last writes the list
head = os.path.join(OUT, "head.txt"); have = {}
for l in LEVELS:
    files = [os.path.join(OUT, f"{l}_{i + 1}.txt") for i in range(COUNT)]
    if all(os.path.exists(f) for f in files): have[l] = [open(f).read() for f in files]
if have and os.path.exists(head):
    text = "return {\n" + open(head).read()
    for l, rows in have.items(): text += f"  {l} = {{\n" + "".join(f"    {r},\n" for r in rows) + "  },\n"
    open(os.path.join(OUT, "area.lua"), "w").write(text + "}\n")
print("DONE")
