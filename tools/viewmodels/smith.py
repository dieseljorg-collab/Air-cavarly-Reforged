"""The gunsmith's bench: shapes made with Blender's own modifiers (bevel, boolean, screw, solidify, mirror, array,
subdivision), procedural metals, plastics and wood, and the bake of one weapon onto one texture sheet.

Axes as in the game's other weapons: origin at the top of the pistol grip, barrel +Y, up +Z, his right +X. Metres."""
import math

import bpy                                   # before bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

MM = 0.001


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _made.clear()


# --- objects and modifiers -----------------------------------------------------------------------------------
def link(me, name="part"):
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def active(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def mod(o, kind, **kw):
    """Adds a modifier and applies it."""
    m = o.modifiers.new("m", kind)
    for k, v in kw.items():
        setattr(m, k, v)
    active(o)
    bpy.ops.object.modifier_apply(modifier=m.name)
    return o


def bevel(o, w, seg=1, angle=35, **kw):
    return mod(o, "BEVEL", width=w, segments=seg, limit_method="ANGLE", angle_limit=math.radians(angle), use_clamp_overlap=True, **kw)


def cut(o, *tools, op="DIFFERENCE"):
    for t in tools:
        mod(o, "BOOLEAN", object=t, operation=op, solver="EXACT")
        bpy.data.objects.remove(t)
    return o


def fuse(o, *tools):
    return cut(o, *tools, op="UNION")


def move(o, x=0.0, y=0.0, z=0.0):
    o.data.transform(Matrix.Translation((x, y, z)))
    return o


def turn(o, deg, axis="X", at=(0, 0, 0)):
    c = Vector(at)
    o.data.transform(Matrix.Translation(c) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-c))
    return o


def copy(o):
    c = o.copy()
    c.data = o.data.copy()
    bpy.context.scene.collection.objects.link(c)
    return c


def mirror(o):
    """A second one on his other side (the two in one object)."""
    return mod(o, "MIRROR", use_axis=(True, False, False), use_mirror_merge=False)


def row(o, n, step):
    return mod(o, "ARRAY", count=n, use_relative_offset=False, use_constant_offset=True, constant_offset_displace=step)


def join(*obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def plate(pts, w, x=0.0, r=0.0, b=0.0, seg=1, rseg=3, axis="X"):
    """An outline [(y, z) or (y, z, corner radius)] of thickness w across x, its corners rounded, its edges bevelled by b.
    axis "Z": the outline is (x, y), the thickness up."""
    me = bpy.data.meshes.new("plate")
    o = link(me, "plate")
    bm = bmesh.new()
    vs = [bm.verts.new((-w / 2, p[0], p[1])) for p in pts]
    rad = [p[2] if len(p) > 2 else r for p in pts]
    bm.faces.new(vs)
    for v, q in zip(vs, rad):
        if q > 0:
            a = (v.link_edges[0].other_vert(v).co - v.co).normalized()
            c = (v.link_edges[1].other_vert(v).co - v.co).normalized()
            half = a.angle(c) / 2
            if half < math.pi / 2 - 0.03:
                room = min(e.calc_length() for e in v.link_edges) * 0.96      # what the last corner left
                bmesh.ops.bevel(bm, geom=[v], offset=min(q / math.tan(half), room), offset_type="OFFSET", segments=rseg, profile=0.5, affect="VERTICES", clamp_overlap=False)
    bm.to_mesh(me)
    bm.free()
    mod(o, "SOLIDIFY", thickness=w, offset=1.0, use_even_offset=False)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lo = min(v.co.x for v in bm.verts)
    for v in bm.verts:
        v.co.x -= lo + w / 2
    bm.to_mesh(me)
    bm.free()
    if axis == "Z":
        o.data.transform(Matrix(((0, 1, 0, 0), (0, 0, 1, 0), (1, 0, 0, 0), (0, 0, 0, 1))))
    else:
        move(o, x)
    return bevel(o, b, seg) if b else o


def box(c, s, b=0.0, seg=1):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.data.transform(Matrix.Diagonal((*s, 1)))
    move(o, *c)
    return bevel(o, b, seg) if b else o


def lathe(profile, at=(0, 0, 0), way=(0, 1, 0), seg=24, squash=1.0, ring=False):
    """ring: the profile goes round and closes on itself (a hole stays open through the middle). A profile [(along, radius)] turned round an axis with the screw modifier; radius 0 at an end closes it."""
    if ring and profile[0] != profile[-1]:
        profile = profile + profile[:1]
    me = bpy.data.meshes.new("lathe")
    me.from_pydata([(max(r, 1e-6), 0, a) for a, r in profile], [(i, i + 1) for i in range(len(profile) - 1)], [])
    o = link(me, "lathe")
    mod(o, "SCREW", steps=seg, render_steps=seg, axis="Z", use_merge_vertices=True, merge_threshold=2e-6, use_normal_calculate=True)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=4e-6)
    if not ring:
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o.data.transform(Matrix.Diagonal((squash, 1, 1, 1)))
    o.data.transform(Vector(way).to_track_quat("Z", "Y").to_matrix().to_4x4())
    return move(o, *at)


def rod(a, b, r, r2=None, seg=16, b_=0.0):
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    r2 = r if r2 is None else r2
    p = [(0, r), (L, r2)] if not b_ else [(0, r - b_), (b_, r), (L - b_, r2), (L, r2 - b_)]
    return lathe(p, a, b - a, seg)


def wire(pts, r, seg=8, smooth=4, flat=None):
    """A bent rod through points (a curve with a round bevel); flat: (width, thickness) makes it a strap."""
    cu = bpy.data.curves.new("wire", "CURVE")
    cu.dimensions = "3D"
    s = cu.splines.new("NURBS" if smooth else "POLY")
    s.points.add(len(pts) - 1)
    for p, q in zip(s.points, pts):
        p.co = (*q, 1)
    if smooth:
        s.use_endpoint_u = True
        s.order_u = 3
        s.resolution_u = smooth
    if flat:
        prof = bpy.data.curves.new("prof", "CURVE")
        prof.dimensions = "2D"
        t = prof.splines.new("POLY")
        w, h = flat[0] / 2, flat[1] / 2
        t.points.add(3)
        for p, q in zip(t.points, ((-w, -h), (w, -h), (w, h), (-w, h))):
            p.co = (*q, 0, 1)
        t.use_cyclic_u = True
        cu.bevel_mode, cu.bevel_object = "OBJECT", link(prof, "prof")
    else:
        cu.bevel_depth = r
        cu.bevel_resolution = max(0, seg // 4 - 1)
    cu.use_fill_caps = True
    o = link(cu, "wire")
    active(o)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.object
    if flat:
        bpy.data.objects.remove(bpy.data.objects["prof"])
    return o


def loft(rings, seg=20, power=2.6, levels=0):
    """A soft body through cross-sections [(centre, half across, half along)]: across and along are vectors."""
    vs, fs = [], []
    for c, a, b in rings:
        c, a, b = Vector(c), Vector(a), Vector(b)
        for i in range(seg):
            t = math.tau * i / seg
            u, w = math.cos(t), math.sin(t)
            vs.append(c + a * math.copysign(abs(u) ** (2 / power), u) + b * math.copysign(abs(w) ** (2 / power), w))
    for j in range(len(rings) - 1):
        for i in range(seg):
            k = (i + 1) % seg
            fs.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
    fs += [tuple(range(seg)), tuple(range(len(vs) - 1, len(vs) - 1 - seg, -1))]
    me = bpy.data.meshes.new("loft")
    me.from_pydata(vs, [], fs)
    o = link(me, "loft")
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return mod(o, "SUBSURF", levels=levels) if levels else o


def slot(y0, y1, z, h, x0=-0.05, x1=0.05):
    """A cutter: a long hole with round ends through x."""
    return plate([(y0, z - h / 2), (y1, z - h / 2), (y1, z + h / 2), (y0, z + h / 2)], x1 - x0, (x0 + x1) / 2, r=h * 0.499, rseg=5)


def screw_head(at, way, r=0.0035, h=0.0012, slotted=True):
    o = lathe([(-0.001, r), (h * 0.7, r), (h, r * 0.85)], at, way, 14)
    return o


# --- what things are made of -----------------------------------------------------------------------------------
def lin(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


# colour, roughness, metal, wear (bright edges) and its colour, grain depth (mm) and scale, blotches
STUFF = {
    "anodised": ("3e3f41", 0.55, 0.35, 0.55, "9a9a9c", 0.010, 2600, 0.10),          # receivers: hard grey anodising
    "parked": ("2f2f2c", 0.52, 0.45, 0.35, "85827a", 0.010, 2600, 0.16),            # phosphated steel, a little brown
    "dark": ("272726", 0.48, 0.45, 0.40, "8c8c8c", 0.004, 3000, 0.10),
    "plastic": ("1f1f1f", 0.50, 0.0, 0.14, "4a4a4b", 0.014, 1500, 0.06),
    "checker": ("1c1c1c", 0.58, 0.0, 0.14, "4a4a4b", 0.0, 0, 0.05),                 # the grip's checkering
    "rubber": ("161616", 0.85, 0.0, 0.0, "444444", 0.02, 900, 0.05),
    "mag": ("63666d", 0.46, 0.35, 0.50, "b8babd", 0.004, 3000, 0.10),               # grey dry-film aluminium
    "bright": ("8d8b86", 0.30, 0.75, 0.3, "d0cec8", 0.0, 0, 0.12),                  # bolt, worn steel
    "chrome": ("a9a8a4", 0.24, 0.75, 0.2, "dddddd", 0.0, 0, 0.08),
    "brass": ("b08a3e", 0.30, 0.65, 0.2, "e6c47c", 0.0, 0, 0.14),
    "copper": ("9c5a35", 0.32, 0.65, 0.2, "d08a5c", 0.0, 0, 0.1),
    "greentip": ("2f5a34", 0.45, 0.2, 0.2, "9c5a35", 0.0, 0, 0.1),
    "orangetip": ("b0431c", 0.45, 0.2, 0.2, "9c5a35", 0.0, 0, 0.1),
    "walnut": ("6b4226", 0.42, 0.0, 0.25, "8d6340", 0.0, 0, 0.0),
    "fibre": ("3a2a1e", 0.55, 0.0, 0.2, "6a5444", 0.01, 1200, 0.1),                 # the M14's brown plastic handguard
    "scope": ("1c1c1e", 0.38, 0.3, 0.45, "8a8a8a", 0.0, 0, 0.06),
    "glass": ("0b1420", 0.06, 0.3, 0.0, "0b1420", 0.0, 0, 0.0),
    "web": ("4a4c38", 0.9, 0.0, 0.0, "4a4c38", 0.0, 0, 0.1),
    "od": ("3f422e", 0.60, 0.0, 0.25, "6a6c55", 0.012, 1400, 0.08),                 # the ammunition box
    "white": ("d8d6cc", 0.6, 0.0, 0.0, "d8d6cc", 0.0, 0, 0.0),
    "red": ("8e1d16", 0.5, 0.0, 0.0, "8e1d16", 0.0, 0, 0.0),
    # the man behind it: hands and sleeves
    "skin": ("b98768", 0.52, 0.0, 0.0, "b98768", 0.0, 0, 0.0),
    "nomex": ("5d6450", 0.88, 0.0, 0.0, "5d6450", 0.0, 0, 0.05),                    # flyer's glove: sage cloth, grey leather palm
    "woodland": ("59613f", 0.90, 0.0, 0.0, "59613f", 0.0, 0, 0.0),                  # BDU sleeve
    "flight": ("5a6149", 0.90, 0.0, 0.0, "5a6149", 0.0, 0, 0.05),                   # flight suit sleeve
    "button": ("3b3a26", 0.55, 0.0, 0.0, "3b3a26", 0.0, 0, 0.0),
    "void": ("050505", 0.9, 0.0, 0.0, "050505", 0.0, 0, 0.0),
}
_made = {}
LETTERING = {}                                # "left"/"right" -> (image, y0, y1, z0, z1): engraving, black = sunk in


def stuff(name):
    if name not in _made:
        _made[name] = _make(name)
    return _made[name]


def _make(name):
    hexc, rough, metal, wear, wearc, grain, gscale, blotch = STUFF[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new

    def sock(s, x):
        if hasattr(x, "links"):
            L(x, s)
        elif isinstance(x, (int, float)):
            s.default_value = x
        else:
            s.default_value = (*x, 1) if len(s.default_value) == 4 else x

    def op(kind, a, b=0.0, c=None):
        n = N("ShaderNodeMath")
        n.operation = kind
        sock(n.inputs[0], a)
        sock(n.inputs[1], b)
        if c is not None:
            sock(n.inputs[2], c)
        return n.outputs[0]

    def step(v, lo, hi):
        r = N("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = lo, hi
        L(v, r.inputs["Value"])
        return r.outputs["Result"]

    def mix(f, a, b):
        n = N("ShaderNodeMix")
        n.data_type = "RGBA"
        sock(n.inputs[0], f)
        sock(n.inputs[6], a)
        sock(n.inputs[7], b)
        return n.outputs[2]

    def noise(scale, detail=2.0, stretch=(1, 1, 1), distortion=0.0):
        mp = N("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        L(geo.outputs["Position"], mp.inputs["Vector"])
        t = N("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = scale, detail
        t.inputs["Distortion"].default_value = distortion
        L(mp.outputs[0], t.inputs["Vector"])
        return t.outputs[0]

    def occlusion(dist, inside=False):
        a = N("ShaderNodeAmbientOcclusion")
        a.samples = 8
        a.inside = a.only_local = inside
        a.inputs["Distance"].default_value = dist
        return a.outputs["AO"]

    geo = N("ShaderNodeNewGeometry")
    xyz = N("ShaderNodeSeparateXYZ")
    L(geo.outputs["Position"], xyz.inputs[0])
    nrm = N("ShaderNodeSeparateXYZ")
    L(geo.outputs["True Normal"], nrm.inputs[0])
    base = lin(hexc)
    col = base
    rgh = rough
    height = None
    if name == "walnut":                       # long grain with dark pores, oiled
        rings = noise(38, 3, (1, 0.10, 1), 1.2)
        pores = noise(900, 2, (1, 0.035, 1))
        col = mix(step(rings, 0.32, 0.68), lin("4e2e1d"), lin("6d432b"))
        col = mix(op("MULTIPLY", step(pores, 0.56, 0.70), 0.45), col, lin("2c180d"))
        rgh = op("ADD", 0.36, op("MULTIPLY", step(pores, 0.5, 0.7), 0.25))
        height = op("MULTIPLY", step(pores, 0.72, 0.56), 0.00005)
    if blotch:
        v = step(noise(28, 4), 0.28, 0.72)
        col = mix(v, tuple(x * (1 - blotch * 2.2) for x in base), tuple(min(1, x * (1 + blotch * 2.2)) for x in base))
        rgh = op("ADD", rough - 0.06, op("MULTIPLY", step(noise(60, 4), 0.3, 0.7), 0.12))
    if grain:
        height = op("MULTIPLY", noise(gscale, 1.0), grain * MM * 2)
    if name == "checker":                      # small pyramids in two slanting rows
        u = op("MULTIPLY", op("ADD", xyz.outputs["Y"], op("MULTIPLY", xyz.outputs["Z"], 1.0)), 1 / 0.0019)
        w = op("MULTIPLY", op("SUBTRACT", xyz.outputs["Y"], op("MULTIPLY", xyz.outputs["Z"], 1.0)), 1 / 0.0019)
        t = op("MINIMUM", op("PINGPONG", u, 0.5), op("PINGPONG", w, 0.5))
        side = step(op("ABSOLUTE", nrm.outputs["X"]), 0.75, 0.9)
        height = op("MULTIPLY", op("MULTIPLY", op("MINIMUM", t, 0.32), side), 0.0011)
        col = mix(op("MULTIPLY", step(t, 0.16, 0.02), op("MULTIPLY", side, 0.7)), base, tuple(x * 0.35 for x in base))
    def attr(k):
        a = N("ShaderNodeAttribute")
        a.attribute_name = k
        return a.outputs["Fac"]
    if name in ("skin", "nomex"):              # see hands.py: how far from a joint, back or palm side, nails
        fold = op("ADD", attr("joint"), op("MULTIPLY", op("SUBTRACT", noise(170, 2), 0.5), 0.0022))
        back = step(attr("back"), 0.35, 0.75)
        near = op("POWER", 2.718, op("MULTIPLY", op("POWER", op("DIVIDE", fold, 0.0062 if name == "skin" else 0.010), 2.0), -1.0))
        lines = op("PINGPONG", op("DIVIDE", fold, 0.0021 if name == "skin" else 0.0060), 0.5)
        groove = op("MULTIPLY", op("MULTIPLY", step(lines, 0.24, 0.02), near), back)
        crease = op("MULTIPLY", step(op("ABSOLUTE", fold), 0.0011, 0.0002), op("SUBTRACT", 1.0, back))
        groove = op("MAXIMUM", groove, crease)
        if name == "skin":
            nail = step(attr("nail"), 0.35, 0.60)
            col = mix(step(noise(45, 4), 0.30, 0.70), lin("ad7c5e"), lin("c39273"))
            col = mix(op("MULTIPLY", attr("red"), 0.60), col, lin("b06a55"))
            col = mix(op("MULTIPLY", op("SUBTRACT", 1.0, back), 0.40), col, lin("cc9a80"))
            col = mix(op("MULTIPLY", step(noise(230, 2), 0.60, 0.74), 0.22), col, lin("8f5b42"))     # freckles, grime
            col = mix(op("MULTIPLY", groove, 0.42), col, lin("7c4a36"))
            rim = op("MULTIPLY", step(attr("nail"), 0.10, 0.42), step(attr("nail"), 0.75, 0.50))
            col = mix(nail, mix(op("MULTIPLY", rim, 0.45), col, lin("8a5441")), lin("cf9f8a"))
            rgh = op("SUBTRACT", op("ADD", 0.46, op("MULTIPLY", noise(300, 2), 0.16)), op("MULTIPLY", nail, 0.20))
            veins = op("MULTIPLY", op("MULTIPLY", step(op("ABSOLUTE", op("SUBTRACT", noise(33, 1, (1, 0.35, 1), 0.6), 0.5)), 0.05, 0.0), back), 0.00045)
            pores = op("MULTIPLY", noise(1300, 1.0), 0.00011)
            height = op("ADD", op("SUBTRACT", op("ADD", veins, pores), op("MULTIPLY", groove, 0.00042)), op("MULTIPLY", nail, 0.0003))
        else:
            palm = op("SUBTRACT", 1.0, step(op("ADD", attr("back"), op("MULTIPLY", noise(60, 1), 0.01)), 0.46, 0.50))
            seam = op("MULTIPLY", step(op("ABSOLUTE", op("SUBTRACT", attr("back"), 0.48)), 0.09, 0.03), 1.0)
            cloth = mix(step(noise(40, 3), 0.3, 0.7), lin("555c48"), lin("666e57"))
            hide_ = mix(step(noise(70, 4), 0.3, 0.7), lin("6c6b62"), lin("85837a"))
            col = mix(palm, cloth, hide_)
            col = mix(op("MULTIPLY", seam, 0.5), col, lin("33372a"))
            col = mix(op("MULTIPLY", groove, 0.35), col, lin("2f3327"))
            rgh = op("SUBTRACT", 0.90, op("MULTIPLY", palm, 0.28))
            height = op("SUBTRACT", op("SUBTRACT", op("MULTIPLY", noise(900, 1.0), 0.00025), op("MULTIPLY", groove, 0.0011)), op("MULTIPLY", seam, 0.0006))
            height = op("ADD", height, op("MULTIPLY", noise(90, 2, (1, 0.6, 1), 0.6), 0.0016))
    if name in ("woodland", "flight"):
        if name == "woodland":                 # the same camouflage as the soldiers wear (tools/soldiers/stuffs.py)
            col = mix(step(noise(9, 2.5, (1, 0.7, 1), 1.0), 0.505, 0.515), lin("59613f"), lin("5e4532"))
            col = mix(step(noise(10.5, 2.0, (1.1, 0.7, 1), 0.9), 0.585, 0.595), col, lin("a79a72"))
            col = mix(step(noise(11.5, 2.5, (0.9, 0.7, 1.2), 1.6), 0.590, 0.598), col, lin("23231f"))
        weave = noise(1100, 1.0)
        col = mix(op("MULTIPLY", step(weave, 0.62, 0.38), 0.16), col, lin("1d1e18"))
        height = op("ADD", op("MULTIPLY", weave, 0.00022), op("MULTIPLY", noise(75, 2, (1, 1, 1), 0.5), 0.0022))
    if name == "web":
        t = op("PINGPONG", op("MULTIPLY", op("ADD", xyz.outputs["Y"], xyz.outputs["X"]), 1 / 0.0012), 0.5)
        height = op("MULTIPLY", t, 0.0005)
    worn = 0.0
    if wear:                                   # rubbed bright where edges stick out
        edge = step(occlusion(0.0011, True), 0.93, 0.62)
        patch = step(noise(95, 4), 0.42, 0.62)
        worn = op("MULTIPLY", op("MULTIPLY", edge, patch), wear)
        if metal:                              # and a few fine scratches
            sc = step(noise(420, 1.0, (1, 0.06, 0.5), 0.5), 0.70, 0.735)
            worn = op("MAXIMUM", worn, op("MULTIPLY", op("MULTIPLY", sc, step(noise(22, 2), 0.50, 0.66)), wear * 0.55))
        col = mix(worn, col, lin(wearc))
        rgh = op("SUBTRACT", rgh, op("MULTIPLY", worn, 0.18))
    sunk = None
    for side, (im, y0, y1, z0, z1) in LETTERING.items():
        if name not in ("anodised", "dark", "parked", "scope", "od", "plastic"):
            break
        c = N("ShaderNodeCombineXYZ")
        L(op("DIVIDE", op("SUBTRACT", xyz.outputs["Y"], y0), y1 - y0), c.inputs[0])
        L(op("DIVIDE", op("SUBTRACT", xyz.outputs["Z"], z0), z1 - z0), c.inputs[1])
        t = N("ShaderNodeTexImage")
        t.image, t.extension = im, "CLIP"
        L(c.outputs[0], t.inputs[0])
        s = op("MULTIPLY", t.outputs["Color"], step(op("MULTIPLY", nrm.outputs["X"], -1 if side == "left" else 1), 0.8, 0.95))
        sunk = s if sunk is None else op("MAXIMUM", sunk, s)
    if sunk is not None:
        if name == "od":                       # painted on, not cut in
            col = mix(sunk, col, lin("b9a63e"))
        else:
            height = op("SUBTRACT", height if height is not None else 0.0, op("MULTIPLY", sunk, 0.00022))
            col = mix(op("MULTIPLY", sunk, 0.55), col, tuple(x * 0.25 for x in base))
    shade = op("MULTIPLY", op("POWER", occlusion(0.030), 0.9), op("POWER", occlusion(0.006), 0.8))
    shade = op("ADD", op("MULTIPLY", shade, 0.66), 0.34)
    k = N("ShaderNodeVectorMath")
    k.operation = "SCALE"
    sock(k.inputs[0], col if hasattr(col, "links") else col)
    L(shade, k.inputs["Scale"])
    e = N("ShaderNodeEmission")
    L(k.outputs[0], e.inputs["Color"])
    c = N("ShaderNodeCombineColor")
    L(shade, c.inputs[0])
    sock(c.inputs[1], rgh)
    sock(c.inputs[2], op("MAXIMUM", metal, op("MULTIPLY", worn, 0.7)) if metal else 0.0)
    o = N("ShaderNodeEmission")
    L(c.outputs[0], o.inputs["Color"])
    bv = N("ShaderNodeBevel")                  # every edge a little round
    bv.samples = 6
    bv.inputs["Radius"].default_value = 0.00055
    b = N("ShaderNodeBsdfDiffuse")
    if height is not None:
        bump = N("ShaderNodeBump")
        bump.inputs["Distance"].default_value = 1.0
        L(height, bump.inputs["Height"])
        L(bv.outputs[0], bump.inputs["Normal"])
        L(bump.outputs[0], b.inputs["Normal"])
    else:
        L(bv.outputs[0], b.inputs["Normal"])
    out = N("ShaderNodeOutputMaterial")
    tex = N("ShaderNodeTexImage")
    nt.nodes.active = tex
    m["emit"], m["orm"], m["bsdf"], m["out"], m["tex"] = e.name, o.name, b.name, out.name, tex.name
    L(e.outputs[0], out.inputs["Surface"])
    return m


# --- a weapon: parts that stay, parts that move ------------------------------------------------------------------
class Gun:
    def __init__(self, name):
        self.name = name
        self.parts = {}                        # "" = the weapon itself, else the moving part's name -> objects
        self.at = {}                           # moving part -> its pivot
        self.marks = {}

    def add(self, o, what, part="", sharp=32):
        o.data.materials.clear()
        o.data.materials.append(stuff(what))
        for p in o.data.polygons:
            p.material_index = 0
            p.use_smooth = True
        o.data.set_sharp_from_angle(angle=math.radians(sharp))
        self.parts.setdefault(part, []).append(o)
        return o

    def mark(self, name, x, y, z):
        self.marks[name] = Vector((x, y, z))

    def finish(self, root=""):
        """One object per moving part, tidy meshes."""
        out = {}
        for part, obs in self.parts.items():
            for o in obs:
                mod(o, "WEIGHTED_NORMAL", keep_sharp=True, weight=60)
                mod(o, "TRIANGULATE", quad_method="BEAUTY", ngon_method="BEAUTY", min_vertices=4)
            o = join(*obs) if len(obs) > 1 else obs[0]
            o.name = self.name + ("_" + part if part else "")
            out[part] = o
        return out


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# --- the sheet -----------------------------------------------------------------------------------------------------
def unwrap(obs, closeness, margin=4 / 2048):
    """Lays everything out on one sheet; closeness(point) -> how large it is seen."""
    for o in obs:
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UV")
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=0.0, area_weight=0.5, correct_aspect=False, scale_to_bounds=False)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    from bpy_extras import mesh_utils
    isles = []
    for o in obs:
        uv = o.data.uv_layers[0].data
        for isl in mesh_utils.mesh_linked_uv_islands(o.data):
            area = sum(o.data.polygons[i].area for i in isl)
            flat = 0.0
            for i in isl:
                q = [uv[l].uv for l in o.data.polygons[i].loop_indices]
                flat += abs(sum(q[j].x * q[j - 1].y - q[j - 1].x * q[j].y for j in range(len(q)))) / 2
            c = sum((Vector(o.data.polygons[i].center) for i in isl), Vector()) / len(isl)
            isles.append((uv, [l for i in isl for l in o.data.polygons[i].loop_indices], area, flat, c))
    usual = sorted(i[3] / i[2] for i in isles if i[2] > 1e-6)
    usual = usual[len(usual) // 2]
    for uv, loops, area, flat, c in isles:
        k = closeness(c)
        if area < 2e-9 or flat / area > usual * 4:         # slivers left by a cut: no size of their own, or they take the sheet
            first = uv[loops[0]].uv.copy()
            for l in loops:
                uv[l].uv = first + (uv[l].uv - first) * 1e-4
            continue
        for l in loops:
            uv[l].uv = uv[l].uv * k
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=margin, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def unfold(o):
    """A small thing's own layout, in metres."""
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="UV")
    active(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    k = scale_of(o)
    for l in o.data.uv_layers[0].data:
        l.uv = l.uv * k


def scale_of(o):
    """Metres per UV unit."""
    a = u = 0.0
    uv = o.data.uv_layers[0].data
    for p in o.data.polygons:
        q = [uv[l].uv for l in p.loop_indices]
        u += abs(sum(q[i].x * q[i - 1].y - q[i - 1].x * q[i].y for i in range(len(q)))) / 2
        a += p.area
    return math.sqrt(a / max(u, 1e-12))


def pack(obs, margin=9 / 1024):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=margin, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(groups, size, samples, path, margin=3):
    """groups: objects that stand together (they shade one another); all on one sheet. Writes <path>_colour/_orm/_normal.png"""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = False
    sc.render.bake.margin = margin
    sc.render.bake.margin_type = "EXTEND"
    sc.render.bake.use_selected_to_active = False
    every = [o for g in groups for o in g]
    for what, src in (("colour", "emit"), ("orm", "orm"), ("normal", "bsdf")):
        im = bpy.data.images.new(what, size, size, float_buffer=what == "normal", is_data=what != "colour")
        im.generated_color = (0.5, 0.5, 1, 1) if what == "normal" else (0.03, 0.03, 0.03, 1)
        for m in _made.values():
            nt = m.node_tree
            nt.links.new(nt.nodes[m[src]].outputs[0], nt.nodes[m["out"]].inputs["Surface"])
            nt.nodes[m["tex"]].image = im
            nt.nodes.active = nt.nodes[m["tex"]]
        sc.cycles.samples = samples if what != "orm" else max(2, samples // 2)
        first = True
        for g in groups:
            for o in every:
                o.hide_render = o not in g
            bpy.ops.object.select_all(action="DESELECT")
            for o in g:
                o.select_set(True)
            bpy.context.view_layer.objects.active = g[0]
            bpy.ops.object.bake(type="NORMAL" if what == "normal" else "EMIT", use_clear=False, margin=margin)
            first = False
        im.filepath_raw = "%s_%s.png" % (path, what)
        im.file_format = "PNG"
        im.save()
    for o in every:
        o.hide_render = False


def sheet_material(name, path=None):
    """The finished material: what the game shows (the game makes its own from the same pictures)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    if path:
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]

        def im(k, data):
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = bpy.data.images.load("%s_%s.png" % (path, k))
            if data:
                t.image.colorspace_settings.name = "Non-Color"
            return t.outputs[0]
        nt.links.new(im("colour", False), b.inputs["Base Color"])
        s = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(im("orm", True), s.inputs[0])
        nt.links.new(s.outputs[1], b.inputs["Roughness"])
        nt.links.new(s.outputs[2], b.inputs["Metallic"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(im("normal", True), nm.inputs["Color"])
        nt.links.new(nm.outputs[0], b.inputs["Normal"])
    return m


# --- a look at it -------------------------------------------------------------------------------------------------------
def look(path, eye, at, size=(1400, 700), ortho=None, fov=40, samples=12):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    for m in _made.values():                   # before the bake: lit, from the same nodes
        nt = m.node_tree
        if "lit" not in m:
            b = nt.nodes.new("ShaderNodeBsdfPrincipled")
            sp = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(nt.nodes[m["emit"]].inputs["Color"].links[0].from_socket, b.inputs["Base Color"])
            nt.links.new(nt.nodes[m["orm"]].inputs["Color"].links[0].from_socket, sp.inputs[0])
            nt.links.new(sp.outputs[1], b.inputs["Roughness"])
            nt.links.new(sp.outputs[2], b.inputs["Metallic"])
            nt.links.new(nt.nodes[m["bsdf"]].inputs["Normal"].links[0].from_socket, b.inputs["Normal"])
            m["lit"] = b.name
        nt.links.new(nt.nodes[m["lit"]].outputs[0], nt.nodes[m["out"]].inputs["Surface"])
    if "LookCam" not in bpy.data.objects:
        cam = bpy.data.objects.new("LookCam", bpy.data.cameras.new("LookCam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        w = bpy.data.worlds.new("w")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.68, 0.75, 1)
        w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
        sc.world = w
        s = bpy.data.objects.new("LookSun", bpy.data.lights.new("LookSun", "SUN"))
        s.data.energy, s.data.angle = 3.2, 0.05
        s.rotation_euler = (math.radians(38), math.radians(-28), 0)
        sc.collection.objects.link(s)
        sc.view_settings.view_transform = "Standard"
    cam = sc.camera
    cam.location = eye
    cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    cam.data.clip_start = 0.005
    if ortho:
        cam.data.type, cam.data.ortho_scale = "ORTHO", ortho
    else:
        cam.data.type, cam.data.angle = "PERSP", math.radians(fov)
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
