"""Build the M1A1 for the game: models/vehicles/m1a1.glb and m1a1_interior.glb.

    python build_m1a1.py bake <hull|turret|crew|driver> <cache dir>
    python build_m1a1.py export <cache dir> <models/vehicles dir>

Headless Blender (bpy 4.5) and Pillow. `bake` unwraps one group and paints its textures: colour,
occlusion/roughness/metal, normals, and for the inside the light of the dome lamps. `export` puts
everything together. Baking is random only in sample noise, so the textures can be rebuilt.
"""
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Vector, Matrix
from PIL import Image, ImageDraw, ImageFont
import exterior
import interior
import panels

TAN = (.45, .345, .205)
# name: (kind, linear colour, roughness, metal)
LOOK = dict(
    Paint=("paint", TAN, .78, 0), Rubber=("dusty", (.030, .029, .027), .92, 0), Steel=("dusty", (.13, .115, .095), .55, .6), Glass=("clean", (.020, .035, .045), .08, 0),
    Grille=("paint", (.20, .16, .10), .8, 0), Canvas=("dusty", (.17, .16, .085), .95, 0), Dark=("dusty", (.030, .030, .030), .6, .3),
    InCream=("chip", (.66, .635, .53), .48, 0), InBlack=("worn", (.022, .023, .025), .42, 0), InGuard=("worn", (.038, .043, .052), .45, .2), InSteel=("worn", (.27, .265, .25), .32, .85),
    InRubber=("clean", (.018, .018, .019), .75, 0), InFloor=("floor", (.20, .20, .19), .5, .6), InRed=("chip", (.42, .018, .018), .42, 0), InOlive=("chip", (.085, .095, .045), .6, 0),
    InSeat=("clean", (.022, .022, .024), .62, 0), InBrass=("worn", (.36, .26, .10), .35, .8), InCable=("clean", (.016, .016, .017), .6, 0), InMesh=("mesh", (.40, .385, .32), .6, 0),
    InGrey=("chip", (.28, .30, .32), .45, 0), InLens=("clean", (.012, .045, .038), .05, 0), InVoid=("clean", (.003, .003, .003), .9, 0), InTan=("chip", (.46, .385, .235), .55, 0),
    InKnob=("worn", (.10, .045, .028), .5, 0), InCanvas=("clean", (.19, .175, .10), .92, 0))
GLOW = dict(InLamp=((1, .92, .76), 9), InLampBlue=((.25, .45, 1), 3), InAmber=((1, .5, .05), 2))
GROUPS = dict(hull=["Body", "DriverHatch", "Wheel_R0", "Wheel_R8", "TrackLink"], turret=["Turret", "Gun", "Cupola", "M2"],
              crew=["TurretInside", "ReadyDoor", "Breech", "BreechBlock", "Round"], driver=["DriverInside"])
SUNLIT = np.array([.66, .62, .56], np.float32)       # the game's sun is bright: keeps the tan from bleaching
SIZE = dict(hull=2048, turret=2048, crew=2048, driver=1024)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
UV = "UVMap"
# What lies on the paint (tools/coldwar/ swaps in mud and European green): dust colour on paint and on
# steel, worn edges, how heavy the dust is, the markings' colour, camouflage [(colour, noise offset,
# threshold)] and the colour of exhaust soot on the back plate (None: none).
EARTH = dict(dust=(.50, .405, .27), edge=(.58, .47, .31), dusty=(.36, .285, .19), heavy=1.0, sign=(.022, .021, .020), camo=(), soot=(.045, .038, .030))


# --- scene -----------------------------------------------------------------------------------------
def assemble(which):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = {}
    for part, parent in (exterior if which in ("hull", "turret") else interior).all_parts():
        obs[part.name] = part.build(obs.get(parent))
    return obs


def unwrap(group, obs):
    """One atlas for the group. Pictures and lamps point into the panel sheet instead."""
    for o in bpy.data.objects:
        o.select_set(False)
    for n in GROUPS[group]:
        me = obs[n].data
        old = me.uv_layers.get("Panel")
        keep = {}
        names = [m.name for m in me.materials]
        for p in me.polygons:
            m = names[p.material_index]
            if m == "Panel":
                keep[p.index] = [tuple(old.data[i].uv) for i in p.loop_indices]
            elif m in GLOW:
                r = panels.NAMES[m]
                keep[p.index] = [((r[0] + r[2]) / 2, (r[1] + r[3]) / 2)] * len(p.loop_indices)
            elif m == "Window":
                keep[p.index] = [(0, 0), (1, 0), (1, 1), (0, 1)][:len(p.loop_indices)]
        if old:
            me.uv_layers.remove(old)
        me.uv_layers.new(name=UV)
        for p in me.polygons:
            p.select = p.index not in keep
        obs[n]["keep"] = str(keep)
        obs[n].select_set(True)
        bpy.context.view_layer.objects.active = obs[n]
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin_method='FRACTION', margin=1.6 / SIZE[group], shape_method='AABB')
    bpy.ops.object.mode_set(mode='OBJECT')
    for n in GROUPS[group]:
        me = obs[n].data
        lay = me.uv_layers[UV].data
        for k, uv in eval(obs[n]["keep"]).items():
            for i, q in zip(me.polygons[k].loop_indices, uv):
                lay[i].uv = q


# --- decals ------------------------------------------------------------------------------------------
def decals(cache):
    """Gulf War recognition chevron, a turret number and the name on the gun, as white-on-black masks."""
    def text(name, s, w, h, size):
        im = Image.new("L", (w, h), 0)
        ImageDraw.Draw(im).text((w / 2, h / 2), s, font=ImageFont.truetype(FONT, size), fill=255, anchor="mm")
        im.save(os.path.join(cache, name))
    im = Image.new("L", (256, 256), 0)
    ImageDraw.Draw(im).polygon([(8, 240), (100, 16), (156, 16), (248, 240), (190, 240), (128, 88), (66, 240)], fill=255)
    im.save(os.path.join(cache, "d_chevron.png"))
    text("d_number.png", "A 23", 256, 96, 84)
    text("d_name.png", "SANDSTORM", 512, 80, 74)


# (picture, y middle, z middle, width, height, strength)
DECALS = dict(hull=[("d_chevron.png", -.10, 1.045, .52, .52, .9)], turret=[("d_number.png", .98, 1.93, .34, .13, .9), ("d_name.png", 3.22, 1.90, .42, .066, .85), ("d_chevron.png", -.94, 2.10, .34, .36, .85)])


# --- shading ------------------------------------------------------------------------------------------
class Nodes:
    def __init__(self, mat):
        mat.use_nodes = True
        self.t = mat.node_tree
        self.t.nodes.clear()

    def new(self, kind, **kw):
        n = self.t.nodes.new(kind)
        for k, v in kw.items():
            if k.startswith("i_"):
                n.inputs[k[2:].replace("_", " ")].default_value = v
            else:
                setattr(n, k, v)
        return n

    def link(self, a, b):
        self.t.links.new(a, b)

    def math(self, op, a, b=None, clamp=False):
        n = self.new("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        return n.outputs[0]

    def ramp(self, v, a, b, lo=0.0, hi=1.0):
        n = self.new("ShaderNodeMapRange", clamp=True)
        self.link(v, n.inputs[0])
        for i, x in enumerate((a, b, lo, hi)):
            n.inputs[i + 1].default_value = x
        return n.outputs[0]

    def noise(self, at, scale, detail=4.0, rough=.6, stretch=(1, 1, 1)):
        m = self.new("ShaderNodeMapping")
        m.inputs["Scale"].default_value = stretch
        self.link(at, m.inputs[0])
        n = self.new("ShaderNodeTexNoise", i_Scale=scale, i_Detail=detail, i_Roughness=rough)
        self.link(m.outputs[0], n.inputs["Vector"])
        return n.outputs[0]

    def mix(self, fac, a, b):
        n = self.new("ShaderNodeMix", data_type="RGBA")
        self.link(fac, n.inputs[0]) if not isinstance(fac, (int, float)) else setattr(n.inputs[0], "default_value", fac)
        for i, v in ((6, a), (7, b)):
            if isinstance(v, tuple):
                n.inputs[i].default_value = (*v[:3], 1)
            else:
                self.link(v, n.inputs[i])
        return n.outputs[2]

    def scale(self, col, f):
        n = self.new("ShaderNodeVectorMath", operation="SCALE")
        self.link(col, n.inputs[0])
        self.link(f, n.inputs["Scale"])
        return n.outputs[0]


def shade(mat, group, cache, image):
    """Give a material its painted look; returns what the bakes need."""
    kind, col, rough, metal = LOOK[mat.name]
    n = Nodes(mat)
    outside = group in ("hull", "turret")
    geo = n.new("ShaderNodeNewGeometry")
    pos, nor = geo.outputs["Position"], geo.outputs["Normal"]
    px, pn = n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeSeparateXYZ")
    n.link(pos, px.inputs[0])
    n.link(nor, pn.inputs[0])
    big = n.noise(pos, 1.6 if outside else 3.0, 5)
    fine = n.noise(pos, 38 if outside else 70, 4, .7)
    streak = n.noise(pos, 9 if outside else 16, 4, .6, (1, 1, .07))
    ao = n.new("ShaderNodeAmbientOcclusion", samples=6)
    ao.inputs["Distance"].default_value = .30 if outside else .12
    ao = ao.outputs["AO"]
    bev = n.new("ShaderNodeBevel", samples=4)
    bev.inputs["Radius"].default_value = .012 if outside else .005
    dot = n.new("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    n.link(bev.outputs[0], dot.inputs[0])
    n.link(nor, dot.inputs[1])
    edge = n.ramp(n.math("SUBTRACT", 1.0, dot.outputs["Value"]), .004, .10)
    # edges facing outwards only: hollows are dark in the occlusion
    edge = n.math("MULTIPLY", edge, n.ramp(ao, .55, .8))
    c = n.mix(n.ramp(big, .35, .65), tuple(v * .92 for v in col), tuple(min(1, v * 1.07) for v in col))
    c = n.scale(c, n.ramp(fine, .3, .7, .94, 1.05))
    r = n.math("ADD", rough, n.ramp(fine, .3, .7, -.05, .05))
    m = n.math("ADD", metal, 0.0)
    upright = n.math("SUBTRACT", 1.0, n.math("ABSOLUTE", pn.outputs[2]))
    flat = n.ramp(pn.outputs[2], .5, .95)
    grime = n.ramp(ao, .25, .95, .42 if outside else .50, 1.0)
    if kind in ("paint", "inside"):
        plain = kind == "inside"               # no camouflage, no markings
        for k, (tone, shift, over) in enumerate(() if plain else EARTH["camo"]):
            at = n.new("ShaderNodeVectorMath", operation="ADD")
            n.link(pos, at.inputs[0])
            at.inputs[1].default_value = (shift, shift * 1.7, shift * .6)
            c = n.mix(n.ramp(n.noise(at.outputs[0], .62, 1.5, .45), over - .006, over + .006), c, tone)
        for name, y, z, w, h, force in () if plain else DECALS[group]:
            tex = n.new("ShaderNodeTexImage", extension="CLIP", interpolation="Linear")
            tex.image = bpy.data.images.load(os.path.join(cache, name), check_existing=True)
            sgn = n.math("SIGN", px.outputs[0])
            u = n.math("ADD", n.math("MULTIPLY", n.math("SUBTRACT", px.outputs[1], y), n.math("MULTIPLY", sgn, 1.0 / w)), .5)
            v = n.math("ADD", n.math("MULTIPLY", n.math("SUBTRACT", px.outputs[2], z), 1.0 / h), .5)
            xy = n.new("ShaderNodeCombineXYZ")
            n.link(u, xy.inputs[0])
            n.link(v, xy.inputs[1])
            n.link(xy.outputs[0], tex.inputs[0])
            side = n.math("GREATER_THAN", n.math("MULTIPLY", pn.outputs[0], sgn), .35)
            f = n.math("MULTIPLY", n.math("MULTIPLY", tex.outputs[0], side), n.ramp(fine, .30, .42, force * .7, force))
            c = n.mix(f, c, EARTH["sign"])
        # sun-bleached dust on what faces up, road dust thrown up low down, rain and fuel streaks
        c = n.scale(c, n.math("SUBTRACT", 1.0, n.math("MULTIPLY", n.ramp(streak, .50, .72, 0, .22), upright)))
        dust = n.math("MULTIPLY", flat, n.ramp(big, .3, .7, .15, .55))
        low = n.math("MULTIPLY", n.ramp(px.outputs[2], 1.30, .55), n.ramp(big, .25, .7, .35, .85))
        c = n.mix(n.math("MULTIPLY", n.math("MAXIMUM", dust, low), EARTH["heavy"]), c, EARTH["dust"])
        if EARTH["soot"]:
            soot = n.math("MULTIPLY", n.ramp(px.outputs[1], -3.55, -3.80), n.math("MULTIPLY", n.ramp(px.outputs[2], .95, 1.10), n.ramp(big, .3, .6, .35, .8)))
            c = n.mix(soot, c, EARTH["soot"])
        chip = n.math("MULTIPLY", edge, n.ramp(fine, .50, .60))
        c = n.mix(n.math("MULTIPLY", edge, .30), c, EARTH["edge"])
        c = n.mix(n.math("MULTIPLY", chip, .75), c, (.075, .060, .047))
    elif kind == "dusty":
        d = n.math("MULTIPLY", n.ramp(big, .3, .7, .12, .50), n.ramp(px.outputs[2], 2.2, .5, .35, 1.0))
        c = n.mix(d, c, EARTH["dusty"])
        bright = (.30, .28, .25) if mat.name == "Steel" else tuple(v * 1.8 for v in col)
        c = n.mix(n.math("MULTIPLY", edge, .6), c, bright)
        r = n.math("ADD", r, n.math("MULTIPLY", d, .3))
    elif kind == "chip":
        c = n.scale(c, n.math("SUBTRACT", 1.0, n.math("MULTIPLY", n.ramp(streak, .52, .74, 0, .16), upright)))
        patch = n.ramp(n.noise(pos, 11, 6, .72), .665, .685)            # a few bare patches
        chip = n.math("MAXIMUM", n.math("MULTIPLY", edge, n.ramp(fine, .50, .56)), n.math("MULTIPLY", patch, .8))
        c = n.mix(n.math("MULTIPLY", flat, n.ramp(big, .3, .7, 0, .30)), c, (.30, .25, .17))       # dust off the boots
        c = n.mix(chip, c, (.085, .070, .055))
        r = n.math("ADD", r, n.math("MULTIPLY", chip, .2))
    elif kind == "worn":
        c = n.mix(n.math("MULTIPLY", edge, n.ramp(fine, .40, .60, .15, .9)), c, (.30, .30, .30))
        scratch = n.ramp(n.noise(pos, 30, 3, .6, (1, .05, 1)), .69, .72)
        c = n.mix(n.math("MULTIPLY", scratch, .35), c, (.25, .25, .25))
    elif kind == "floor":
        chk = n.new("ShaderNodeTexChecker", i_Scale=36.0)
        n.link(pos, chk.inputs[0])
        c = n.scale(c, n.ramp(chk.outputs[1], 0, 1, .82, 1.12))
        c = n.mix(n.ramp(big, .4, .7, .1, .6), c, (.20, .16, .105))
    elif kind == "mesh":      # punched plate round the turret basket
        ang = n.math("MULTIPLY", n.math("ARCTAN2", n.math("SUBTRACT", px.outputs[1], exterior.RING.y), px.outputs[0]), 1.0 / .036)
        a = n.math("SUBTRACT", n.math("FRACT", ang), .5)
        b = n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", px.outputs[2], 1 / .036)), .5)
        d = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", a, a), n.math("MULTIPLY", b, b)))
        c = n.mix(n.ramp(d, .30, .24), c, (.012, .012, .012))
    c = n.scale(c, grime)
    pr = n.new("ShaderNodeBsdfPrincipled")
    n.link(c, pr.inputs["Base Color"])
    n.link(r, pr.inputs["Roughness"])
    bump = n.new("ShaderNodeBump", i_Strength=.25 if kind != "clean" else .05, i_Distance=.004 if outside else .002)
    n.link(fine, bump.inputs["Height"])
    n.link(bev.outputs[0], bump.inputs["Normal"])
    n.link(bump.outputs[0], pr.inputs["Normal"])
    em = n.new("ShaderNodeEmission")
    orm = n.new("ShaderNodeCombineColor")
    n.link(n.ramp(ao, .1, 1.0, .25, 1.0), orm.inputs[0])
    n.link(r, orm.inputs[1])
    n.link(m, orm.inputs[2])
    out = n.new("ShaderNodeOutputMaterial")
    img = n.new("ShaderNodeTexImage", image=image)
    n.t.nodes.active = img
    return dict(n=n, colour=c, orm=orm.outputs[0], emit=em, bsdf=pr, out=out, img=img)


def plain(mat, cache):
    """Pictures, lamps and windows: not baked, but they light the room."""
    n = Nodes(mat)
    dummy = bpy.data.images.get("dummy") or bpy.data.images.new("dummy", 8, 8)
    out = n.new("ShaderNodeOutputMaterial")
    if mat.name == "Panel":
        pr = n.new("ShaderNodeBsdfPrincipled", i_Base_Color=(.1, .1, .1, 1))
        n.link(pr.outputs[0], out.inputs[0])
    else:
        col, e = GLOW.get(mat.name, ((.72, .83, 1), 5))
        em = n.new("ShaderNodeEmission", i_Color=(*col, 1), i_Strength=e)
        n.link(em.outputs[0], out.inputs[0])
    n.t.nodes.active = n.new("ShaderNodeTexImage", image=dummy)


def lights(group):
    sc = bpy.context.scene
    lamps = dict(crew=[((0, -.55, 2.25), 7.5), ((.80, -.18, 2.26), 3.5), ((-.55, .25, 2.24), 6.5), ((.62, .42, 1.62), 1.6), ((.60, -.20, 1.95), 3.0)],
                 driver=[((-.15, 1.25, 1.38), 2.2), ((0, 1.98, 1.33), 2.2), ((.1, 2.2, .85), .5)]).get(group, [])
    for at, e in lamps:
        l = bpy.data.lights.new("lamp", "POINT")
        l.energy, l.shadow_soft_size, l.color = e, .10, (1, .95, .86)
        o = bpy.data.objects.new("lamp", l)
        o.location = at
        sc.collection.objects.link(o)


# --- baking ----------------------------------------------------------------------------------------------
def pixels(img):
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[::-1, :, :3]


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055)


def save(a, path, q=92):
    Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(path, quality=q, subsampling=0)


def bake(group, cache):
    os.makedirs(cache, exist_ok=True)
    decals(cache)
    obs = assemble(group)
    unwrap(group, obs)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(cache, group + ".blend"))
    size = SIZE[group]
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = True
    sc.world = bpy.data.worlds.new("w")
    image = bpy.data.images.new("target", size, size, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    sets = {}
    for m in list(bpy.data.materials):
        if m.name in LOOK:
            sets[m.name] = shade(m, group, cache, image)
        else:
            plain(m, cache)
    # each group is baked in place, with only its own parts round it
    for n, o in obs.items():
        o.hide_render = n not in GROUPS[group]
        o.select_set(n in GROUPS[group])
    bpy.context.view_layer.objects.active = obs[GROUPS[group][0]]

    def run(kind, samples, **kw):
        sc.cycles.samples = samples
        bpy.ops.object.bake(type=kind, **kw)
        return pixels(image)

    def emit(key):
        for s in sets.values():
            s["n"].link(s[key], s["emit"].inputs[0])
            s["n"].link(s["emit"].outputs[0], s["out"].inputs[0])
    emit("colour")
    colour = run('EMIT', 10).copy()
    emit("orm")
    orm = run('EMIT', 4).copy()
    orm = orm.reshape(size // 2, 2, size // 2, 2, 3).mean((1, 3))         # half size is plenty for this one
    save(orm, os.path.join(cache, group + "_orm.jpg"), 88)
    for s in sets.values():
        s["n"].link(s["bsdf"].outputs[0], s["out"].inputs[0])
    nor = run('NORMAL', 6).copy()
    save(nor, os.path.join(cache, group + "_normal.jpg"), 90)
    if group in ("crew", "driver"):
        lights(group)
        if "Round" in obs:
            obs["Round"].location = (-.62, -.25, 1.80)        # lit as in the loader's arms
        half = bpy.data.images.new("light", size // 2, size // 2, float_buffer=True)
        half.colorspace_settings.name = "Non-Color"
        for s in sets.values():
            s["img"].image = half
        image = half
        sc.cycles.max_bounces = 5
        light = run('DIFFUSE', 96, pass_filter={'DIRECT', 'INDIRECT'}).copy()
        np.save(os.path.join(cache, group + "_colour.npy"), colour)
        np.save(os.path.join(cache, group + "_light.npy"), light)
        colour = lit(colour, light)
    else:
        colour = colour * SUNLIT
    save(srgb(colour), os.path.join(cache, group + "_colour.jpg"))


def lit(colour, light, level=.95):
    """Paint times lamp light, exposed for the well-lit quarter of the room, bright spots rolled off."""
    lum = light.mean(2)
    gain = level / float(np.percentile(lum[lum > .01], 75))
    h = colour.shape[0]
    chans = []
    for k in range(3):
        im = Image.fromarray(light[:, :, k])
        chans.append(np.asarray(im.resize((h, h), Image.BILINEAR)))
    x = colour * np.stack(chans, 2) * gain
    return x * (1 + x / 2.6) / (1 + x)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[0] == "bake":
        bake(a[1], a[2])
    elif a[0] == "relight":       # only the exposure again, from the saved passes
        c, l = (np.load(os.path.join(a[2], "%s_%s.npy" % (a[1], k))) for k in ("colour", "light"))
        save(srgb(lit(c, l)), os.path.join(a[2], a[1] + "_colour.jpg"))
    else:
        import export_m1a1
        export_m1a1.export(a[1], a[2])
