"""python jump.py <out dir> <jump_gear.glb> [size]: what a paratrooper of 1988 wears on top of his uniform.

Main pack on his back with the yellow static line stowed across it, harness with its chest strap and leg straps, the chest
reserve on his belly: skinned to the soldiers' rig ("Jump_Full", and "Jump_Open" with the empty pack) into <out>/JUMP.blend for
build_soldiers.py. The rucksack that hangs under the reserve and the M1950 weapons case at his left leg come loose, so they are
plain meshes in jump_gear.glb, their origin at the hips bone. All on one sheet, <out>/JUMP_colour.png and _normal.png.

The bags are stuffed by Blender's cloth simulation: a sewn bag with pressure inside, held by its straps."""
import math
import os
import sys

import bpy                         # before bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import stuffs
from garments import active, apply, obj
from kit import Item, Skin, brick, light, paint, put, ring, rod, strap

out_dir, glb = sys.argv[1:3]
size = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
here = os.path.dirname(os.path.abspath(__file__))
with bpy.data.libraries.load(os.path.join(here, "parts", "US.blend")) as (_, to):
    to.objects = ["F_Rifleman"]
man = to.objects[0]
sc.collection.objects.link(man)
ARMS = {g.index for g in man.vertex_groups if g.name.startswith(("upper_arm", "forearm", "hand"))}
trunk = kit.copy(man, "trunk")                    # webbing goes round the trunk, under the arms
hang_down = {v.index for v in man.data.vertices if sum(g.weight for g in v.groups if g.group in ARMS) > .35}
bm = bmesh.new()
bm.from_mesh(trunk.data)
bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.verts[i] for i in hang_down], context="VERTS")
bm.to_mesh(trunk.data)
bm.free()
SK = Skin(trunk)
MID = kit.MID
HIPS = Vector((0, 0, .97))


def stuffed(size, bevel, pressure, holds=(), shrink=.0, frames=36, flat=0.0):
    """A sewn bag of `size` filled until its cloth is tight. holds: [(axis, place, half width)] bands where straps hold it in."""
    o = brick(size, bevel, 3)
    apply(o, "REMESH", mode="VOXEL", voxel_size=.014)
    apply(o, "SMOOTH", iterations=2, factor=.5)
    g = o.vertex_groups.new(name="pin")
    for v in o.data.vertices:
        for ax, at, half in holds:
            if abs(v.co[ax] - at) < half:
                g.add([v.index], 1.0, "REPLACE")
        if v.co.y > size[1] / 2 - .012:                    # the side on his back is held by the harness
            g.add([v.index], 1.0, "REPLACE")
    m = o.modifiers.new("Cloth", "CLOTH")
    s = m.settings
    s.quality = 8
    s.mass = .25
    s.tension_stiffness = s.compression_stiffness = 25
    s.shear_stiffness = 12
    s.bending_stiffness = .6
    s.vertex_group_mass = "pin"
    s.use_pressure = True
    s.uniform_pressure_force = pressure
    s.shrink_min = shrink
    s.effector_weights.gravity = .35
    m.point_cache.frame_end = frames
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    active(o)
    bpy.ops.object.modifier_apply(modifier="Cloth")
    apply(o, "SUBSURF", levels=1)
    return o


def at(o, c, out):
    return put(o, c, out)


def over(o, way, w, thick, stuff, n=60, off=.0015):
    """Webbing laid on a bag: the way of (point, outward) is pulled in from outside until it touches."""
    skin = o if isinstance(o, Skin) else Skin(o)
    P, O = [Vector(p) for p, _ in way], [Vector(q).normalized() for _, q in way]
    hits = []
    for t in np.linspace(0, len(P) - 1, n):
        i = min(int(t), len(P) - 2)
        p, q = P[i].lerp(P[i + 1], t - i), O[i].lerp(O[i + 1], t - i).normalized()
        hits.append((skin.ray(p + q * .35, -q), q))
    hits = [(h, q) for h, q in hits if h is not None]
    assert len(hits) > n * .6, (len(hits), n)
    hits = [(h + q * off, q) for h, q in hits]
    return strap(Skin(obj("none", [(9, 9, 9), (9.1, 9, 9), (9, 9.1, 9)], [(0, 1, 2)])), hits, w, thick, stuff, n, .0)


def on(skin, p, way, gap=.0):
    """The place on the skin that is met from p along way, `gap` in front of it."""
    w = Vector(way).normalized()
    h = skin.ray(p, w)
    assert h is not None, p
    return h - w * gap


BACK = Vector((0, 1, 0))
FRONT = Vector((0, -1, 0))
far = max((SK.round(180 + a, z)[0] - Vector((0, MID, z))).dot(BACK) for a in (-20, 0, 20) for z in (1.15, 1.25, 1.35, 1.42))


def main_pack(it, full):
    s = (.37, .19 if full else .055, .46)
    c = Vector((0, MID + far + s[1] / 2 - .006, 1.275))
    bag = stuffed(s, .045 if full else .02, 9.0 if full else 1.2, ((2, .045, .012), (2, -.055, .012)) if full else (), frames=36)
    for v in bag.data.vertices:
        v.co.x *= 1 - .13 * max(0, -v.co.z / .23) ** 1.5
    at(bag, c, BACK)
    it.add(bag, None, "chest", "para_pack")
    it.low.append(light(bag, "pack_low", 420 if full else 130, 1))
    it.low[-1]["bone"] = "chest"
    sk = Skin(bag)
    # seams round the edge of the pack tray, side flaps
    for x in (-.115, .115):
        way = [(Vector((x, c.y, c.z + dz)), BACK) for dz in (-.19, -.09, 0, .09, .19)]
        it.add(over(sk, way, .012, .003, "para_seam"), None)
    if full:
        # the static line, folded to and fro under two retainer bands, its snap hook over his right shoulder
        for k, z in enumerate((.075, .052, .029, -.030, -.053, -.076)):
            way = [(c + Vector((x, .05, z + .004 * math.sin(k * 2 + x * 20))), Vector((x * 2.2, 1, 0))) for x in np.linspace(-.15, .15, 9)]
            o = over(sk, way, .019, .006, "static", 50, .003)
            it.add(o, light(o, "sl", 36, 0) if k in (1, 4) else None, "chest")
        for x in (-.125, .125):
            way = [(c + Vector((x, .05, z)), BACK) for z in np.linspace(-.105, .105, 7)]
            it.add(over(Skin(bag, *it.high[-2:]), way, .022, .004, "para_seam", 30, .010), None)
        # from the stows up to the shoulder
        way = [(c + Vector((-.13, .05, .075)), BACK), (c + Vector((-.135, .05, .15)), BACK), (c + Vector((-.14, .04, .19)), (0, 1, 1)), (c + Vector((-.145, .0, .20)), (0, .2, 1)), (Vector((-.150, .06, 1.53)), (0, .2, 1)),
               (Vector((-.150, -.03, 1.53)), (0, -.3, 1)), (Vector((-.152, -.10, 1.44)), FRONT)]
        o = over(Skin(bag, man), way, .018, .005, "static", 60, .010)
        it.add(o, light(o, "sl2", 60, 0), "chest")
        hook = ring(on(SK, Vector((-.150, -.4, 1.43)), BACK, .016) + Vector((0, 0, -.018)), (1, 0, 0), .020, .004)
        it.add(hook, light(hook, "hk", 24, 0), "chest", "alloy")
    # where the risers come out
    for s1 in (-1, 1):
        o = brick((.060, .050, .060), .012, 3, .004)
        q = Vector((.125 * s1, c.y - s[1] / 2 + .03, 1.475))
        it.add(at(o, q, BACK), at(brick((.061, .052, .060), .012, 1), q, BACK), "chest", "para_seam")


def harness(it):
    for s in (-1, 1):
        # main lift web: over the shoulder, down the chest to the hip
        way = [(Vector((.118 * s, MID + far * .8, 1.47)), (0, .8, .6)), (Vector((.125 * s, .05, 1.53)), (0, .3, 1)), (Vector((.125 * s, -.02, 1.53)), (0, -.2, 1)), (Vector((.125 * s, -.09, 1.46)), (0, -.8, 1)),
               SK.front(.128 * s, 1.37), SK.front(.130 * s, 1.27), SK.round(48 * s, 1.17), SK.round(56 * s, 1.07), SK.round(62 * s, .99)]
        o = strap(SK, way, .046, .006, "harness", 70, .004)
        it.add(o, light(o, "sl", 90, 0), "chest")
        # the canopy release below the collar bone
        p, n = SK.front(.126 * s, 1.415)
        o = put(brick((.040, .020, .070), .006, 3, .002), p + n * .018, n)
        it.add(o, put(brick((.040, .020, .070), .006, 1), p + n * .018, n), "chest", "alloy")
        # side strap round to the pack
        way = [SK.round(a * s, 1.20 - .0004 * a) for a in (52, 75, 100, 125, 150)]
        o = strap(SK, way, .040, .005, "harness", 40, .004)
        it.add(o, light(o, "sl", 40, 0), "chest")
        # leg strap: round the thigh high up, from the saddle under him to the hip
        leg = "thigh_" + ("L" if s > 0 else "R")
        ctr = Vector((.105 * s, 0, .80))
        pts = []
        for k in range(17):
            a = k / 16 * TAU
            rise = .050 * math.cos(a - math.radians(80) * s)           # higher on the outside
            d = Vector((math.sin(a), -math.cos(a), 0))
            q = ctr + Vector((0, 0, rise))
            hit = SK.ray(q + d * .22, -d)
            if hit is None or (hit - q).length > .16 or hit.x * s < .008:
                hit = q + d * .085
                hit.x = max(hit.x * s, .010) * s
            pts.append((hit, d))
        o = strap(SK, pts, .044, .006, "harness", 60, .003)
        it.add(o, light(o, "sl", 110, 0), leg)
    # chest strap with its snap
    way = [SK.front(x, 1.335) for x in (-.128, -.08, -.03, .03, .08, .128)]
    o = strap(SK, way, .044, .006, "harness", 40, .006)
    it.add(o, light(o, "sl", 50, 0), "chest")
    p, n = SK.front(.03, 1.335)
    o = put(brick((.050, .014, .056), .004, 2), p + n * .016, n)
    it.add(o, light(o, "sn", 24, 0), "chest", "alloy")


TAU = 2 * math.pi


def reserve(it):
    far_f = max((SK.round(a, z)[0] - Vector((0, MID, z))).dot(FRONT) for a in (-25, 0, 25) for z in (1.06, 1.12, 1.2))
    s = (.36, .155, .205)
    c = Vector((0, MID - far_f - s[1] / 2 + .008, 1.135))
    bag = stuffed(s, .050, 9.0, ((0, 0.0, .010),), frames=36)
    at(bag, c, FRONT)
    it.add(bag, light(bag, "res_low", 260, 1), "spine", "para_pack")
    sk = Skin(bag)
    for x in (-.118, 0, .118):
        way = [(c + Vector((x, .0, .05)), (0, 0, 1)), (c + Vector((x, -.03, .05)), (0, -1, 1)), (c + Vector((x, -.03, .04)), FRONT), (c + Vector((x, -.03, -.04)), FRONT), (c + Vector((x, -.03, -.05)), (0, -1, -1))]
        o = over(sk, way, .020, .003, "para_seam", 40)
        it.add(o, None)
    # the ripcord handle at his right
    p = sk.ray(c + Vector((-.125, -.4, .01)), (0, 1, 0))
    o = ring(p + Vector((0, -.008, 0)), (0, 1, 0), .034, .0055)
    o.data.transform(Matrix.Translation(Vector((0, 0, 0))))
    it.add(o, light(o, "rip", 48, 0), "spine", "ripcord")
    for x in (-.172, .172):                       # the connectors to the harness
        o = ring(on(sk, c + Vector((x * 3, .045, .045)), (-x, 0, 0), -.006) , (1, 0, 0), .020, .004)
        it.add(o, light(o, "cn", 24, 0), "spine", "alloy")
    # the waist band that holds it on him
    for s1 in (-1, 1):
        way = [SK.round(a * s1, 1.135) for a in (28, 50, 75, 100, 130)]
        o = strap(SK, way, .040, .004, "harness", 30, .003)
        it.add(o, light(o, "sl", 36, 0), "spine")
    return c


def ruck(it):
    """The medium ALICE pack upside down in its lowering harness."""
    s = (.35, .19, .40)
    c = Vector((0, -.315, .735))
    bag = stuffed(s, .055, 8.0, ((2, .10, .012), (2, -.10, .012), (0, 0, .010)), frames=36)
    at(bag, c, FRONT)
    it.add(bag, light(bag, "ruck_low", 300, 1), "hips", "nylon")
    sk = Skin(bag)
    for i in range(3):
        q = sk.ray(c + Vector(((i - 1) * .112, -.4, .075)), (0, 1, 0)) + Vector((0, -.012, 0))
        o = stuffed((.098, .050, .125), .012, 5.0, (), frames=24)
        it.add(put(o, q, FRONT), put(brick((.100, .060, .128), .014, 1), q, FRONT), "hips", "nylon")
        f = brick((.102, .030, .050), .006, 2)
        f.data.transform(Matrix.Translation((0, -.018, -.040)))
        it.add(put(f, q, FRONT), None, stuff="nylon")
    al = Skin(*it.high)
    for z in (.0, -.115):
        way = [(c + Vector((math.sin(a) * .09, 0, z)), (math.sin(a), -math.cos(a), 0)) for a in np.linspace(-1.9, 1.9, 13)]
        o = over(al, way, .036, .005, "harness", 60, .004)
        it.add(o, light(o, "sl", 48, 0), "hips")
    for x in (-.075, .075):
        way = [(c + Vector((x, .03, .1)), (0, 0, 1)), (c + Vector((x, -.03, .13)), (0, -1, 1)), (c + Vector((x, -.03, .10)), FRONT), (c + Vector((x, -.03, -.12)), FRONT), (c + Vector((x, -.03, -.13)), (0, -1, -1)), (c + Vector((x, .03, -.1)), (0, 0, -1))]
        o = over(al, way, .036, .005, "harness", 60, .006)
        it.add(o, light(o, "sl", 48, 0), "hips")
        o = ring(on(sk, c + Vector((x * 1.7, .02, .5)), (0, 0, -1), .010), (1, 0, 0), .018, .004)
        it.add(o, light(o, "cn", 24, 0), "hips", "alloy")
    # the lowering line, folded in its pocket
    q = on(sk, c + Vector((.5, 0, -.02)), (-1, 0, 0), .006)
    o = brick((.030, .09, .17), .010, 3)
    o.data.transform(Matrix.Translation(q))
    it.add(o, light(o, "lp", 30, 0), "hips", "canvas_dark")


def case(it):
    """The M1950 weapons case: padded canvas, wider at the top, zip down the side, strapped to his left leg."""
    c = Vector((.262, .02, .67))
    o = stuffed((.105, .225, .86), .035, 3.0, ((2, .12, .012), (2, -.18, .012)), frames=30)
    for v in o.data.vertices:                                    # narrower at the muzzle
        k = max(0, -v.co.z / .43)
        v.co.y *= 1 - .32 * k
        v.co.x *= 1 - .15 * k
    o.data.transform(Matrix.Rotation(math.radians(4), 4, "X") @ Matrix.Rotation(math.radians(-3), 4, "Y"))
    o.data.transform(Matrix.Translation(c))
    it.add(o, light(o, "case_low", 190, 1), "hips", "canvas")
    sk = Skin(o)
    for z in (.12, -.18):
        way = [(c + Vector((0, math.sin(a) * .06, z)), (math.cos(a), math.sin(a), 0)) for a in np.linspace(0, TAU, 17)]
        b = over(sk, way, .030, .004, "canvas_dark", 50, .003)
        it.add(b, light(b, "sl", 50, 0), "hips")
    way = [(c + Vector((0, -.045, z)), (1, 0, 0)) for z in np.linspace(.38, -.36, 15)]
    it.add(over(sk, way, .012, .003, "black", 60), None)


# --- make them ---------------------------------------------------------------------------------------------------------
I = {}
for n, f in (("Jump_Full", lambda it: (main_pack(it, True), harness(it), reserve(it))), ("Jump_Open", lambda it: (main_pack(it, False), harness(it), reserve(it))),
             ("Ruck", ruck), ("Case", case)):
    it = Item(n)
    f(it)
    for h in it.high:
        stuffs_ok = h.data.materials
    I[n] = it
lows = {}
for n, it in I.items():
    for o in it.low:
        o.vertex_groups.clear()
        g = o.vertex_groups.new(name=o["bone"])
        g.add([v.index for v in o.data.vertices], 1.0, "REPLACE")
        o.data.materials.clear()
        for p in o.data.polygons:
            p.use_smooth = True
    l = kit.join(it.low, n)
    l.data.name = n
    l.data.set_sharp_from_angle(angle=1.1)
    lows[n] = l
L = list(lows.values())
for o in L:
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="UV")
active(L[0])
for o in L:
    o.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.2, island_margin=0.0, area_weight=.5, correct_aspect=False, scale_to_bounds=False)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=5.0 / 1024, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")
print("light triangles", {n: kit.tris(o) for n, o in lows.items()})

sc.render.engine = "CYCLES"
sc.cycles.use_denoising = False
sc.render.bake.margin = 3
sheet = bpy.data.materials.new("Soldier_Jump")
sheet.use_nodes = True
tex = sheet.node_tree.nodes.new("ShaderNodeTexImage")
sheet.node_tree.nodes.active = tex
for o in L:
    o.data.materials.append(sheet)
man.hide_render = trunk.hide_render = True
for what, kind in (("emit", "EMIT"), ("bsdf", "NORMAL")):
    stuffs.wire(what)
    im = bpy.data.images.new("JUMP" + what, size, size, float_buffer=kind == "NORMAL", is_data=kind == "NORMAL")
    im.generated_color = (.5, .5, 1, 1) if kind == "NORMAL" else (.14, .15, .11, 1)
    tex.image = im
    sc.cycles.samples = 10 if kind == "EMIT" else 4
    for n, it in I.items():
        for k, other in I.items():
            for o in other.high:
                o.hide_render = k != n
            lows[k].hide_render = k != n
        active(lows[n])
        for o in it.high:
            o.select_set(True)
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=.022, max_ray_distance=.05, margin=3, use_clear=False)
    im.filepath_raw, im.file_format = "%s/JUMP_%s.png" % (out_dir, "colour" if kind == "EMIT" else "normal"), "PNG"
    im.save()
sheet.node_tree.nodes.remove(tex)
bpy.data.libraries.write("%s/JUMP.blend" % out_dir, {lows["Jump_Full"], lows["Jump_Open"]})
bpy.ops.object.select_all(action="DESELECT")
for n in ("Ruck", "Case"):
    lows[n].vertex_groups.clear()
    lows[n].data.transform(Matrix.Translation(-HIPS))
    lows[n].select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(glb), export_format="GLB", use_selection=True, export_yup=True, export_animations=False, export_tangents=True)
print("done")
