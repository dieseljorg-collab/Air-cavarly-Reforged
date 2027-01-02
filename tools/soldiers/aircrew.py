"""The helicopters' and transports' crews of 1988, used by items.py for the sides HW (US) and HE (Soviet); and the Soviet jet pilot's own
helmet and mask (side AIRE). The flying suit is airman.py's. Shapes after photographs: SPH-4 (big ear domes, the visor's track and knob
on the brow, boom microphone), the Apache's IHADSS with its eyepiece, ZSh-3 over the leather ShL-82 headset, ZSh-5 with the KM-34 mask."""
import bpy                         # before bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

import airman
import human
import kit
import stuffs
from garments import active, apply, body, cut, obj
from kit import Item, Skin, arm_patch, brick, patch, put, ring, rod, strap

C, AX = (0, -.006, .030), (.1210, .1450, .1330)                 # the shells' middle (z from the eyes) and half axes

# name: (colour, creases, dirt, wear)
COMMON = {"lens": ("121416", 0, 0, 0), "metal": ("74787a", 0, 0, .2), "rubber": ("1d1e1e", 0, 0, 0), "zip": ("33342c", 0, 0, 0), "sole": ("14130f", 0, 0, 0), "paper": ("b9b6a6", 0, 0, 0),
          "ink": ("4a4a46", 0, 0, 0), "red": ("8c211a", 0, 0, 0), "glass": ("2c3a30", 0, 0, 0)}
STUFFS = {
    "HW": {"suit": ("5a624a", 1.0, 0, 0), "mesh": ("46462f", .5, 0, 0), "pouch": ("4f5038", .5, 0, 0), "webbing": ("6c6a50", 0, 0, 0), "shell": ("434a35", 0, 0, .25), "plate": ("50563c", .7, 0, 0),
           "glove": ("5f6650", .5, 0, 0), "palm": ("8d8468", .4, 0, 0), "boot": ("232120", .2, 0, .3), "patch": ("2f3226", 0, 0, 0), "strapping": ("3f4331", 0, 0, 0), "cup": ("56614a", 0, 0, 0)},
    "HE": {"suit": ("646c6c", 1.0, 0, 0), "mesh": ("6b6747", .6, 0, 0), "pouch": ("746d49", .6, 0, 0), "webbing": ("8a8468", 0, 0, 0), "shell": ("c9c8bd", 0, 0, .12), "plate": ("6d6744", .7, 0, 0),
           "glove": ("4a3526", .5, 0, .2), "palm": ("3f2c20", .4, 0, .2), "boot": ("232120", .2, 0, .3), "patch": ("2f3a4a", 0, 0, 0), "strapping": ("5a4a38", 0, 0, 0), "cup": ("4c3322", .2, 0, .3),
           "hide": ("5b3d28", .6, 0, .35), "seam": ("3e2919", 0, 0, .3)},
    "AIRE": {"kmask": ("7f9aa6", 0, 0, 0), "edge": ("2f4a3c", 0, 0, 0), "collar": ("c9c9c2", 0, 0, 0)},
}


def stuffs_of(side):
    stuffs.STUFF.update({**COMMON, **STUFFS[side]})


# --- small tools ------------------------------------------------------------------------------------------------

def tube(name, pts, r, rings=40, seg=12):
    """A rod bent along a soft line through pts (Blender's own curve and bevel)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.resolution_u, cu.use_fill_caps = "3D", r, max(1, seg // 4 - 1), max(1, rings // max(1, len(pts) - 1)), True
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for q, p in zip(sp.points, pts):
        q.co = (*p, 1)
    sp.use_endpoint_u, sp.order_u = True, min(4, len(pts))
    o = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(o)
    active(o)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.active_object
    o.name = name
    return kit.fix(o)


def both(it, name, pts, r, stuff, bone="head", low_rings=5, low_seg=8):
    lo = tube(name + "_low", pts, r * 1.05, low_rings, 4)
    it.add(tube(name, pts, r), lo, bone, stuff)


def ease(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def off(a):
    """Degrees from straight ahead, 0..180, for an azimuth in radians."""
    return abs((np.degrees(a) + 180) % 360 - 180)


def dome(h, rim_at, push=None, grow=0.0, thick=.010, n=(96, 30), low=(32, 9), axes=AX, mid=C):
    """A helmet: a rounded shell down to rim_at(azimuth), push(point, outward) -> outward metres for its bulges. (fine, light)"""
    e = h.joint("l-eye")[2]
    c = (mid[0], mid[1], e + mid[2])
    ax = tuple(x + grow for x in axes)

    def make(nu, nv):
        o = kit._dome(c, ax, lambda a: e + rim_at(off(a)), None, nu, nv)
        if push:
            for q in o.data.vertices:
                d = Vector((q.co.x - c[0], q.co.y - c[1], (q.co.z - c[2]) * .6))
                q.co += d.normalized() * push(Vector((q.co.x, q.co.y, q.co.z - e)))
        return o
    o, lo = make(*n), make(*low)
    apply(o, "SOLIDIFY", thickness=thick, offset=-1)
    apply(o, "SUBSURF", levels=1)
    apply(lo, "SOLIDIFY", thickness=thick, offset=-1, use_rim_only=True)
    return o, lo


def roll(it, h, sk, rim_at, r=.0055, stuff="rubber", up=.005):
    """The rubber along a helmet's edge."""
    e = h.joint("l-eye")[2]
    edge = []
    for a in np.linspace(0, 360, 97)[:-1]:
        t = np.radians(a)
        d = Vector((np.sin(t), -np.cos(t), 0))
        q = Vector((0, C[1], e + rim_at(off(t)) + up))
        hit = sk.ray(q + d * .3, -d)
        edge.append((hit or q + d * .11) - d * .003)
    cu = bpy.data.curves.new("roll", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution = "3D", r, 3
    sp = cu.splines.new("POLY")
    sp.points.add(len(edge) - 1)
    for q, p in zip(sp.points, edge):
        q.co = (*p, 1)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new("roll", cu)
    bpy.context.scene.collection.objects.link(ob)
    active(ob)
    bpy.ops.object.convert(target="MESH")
    it.add(bpy.context.active_object, stuff=stuff)


def boom(it, h, s=1, start=(.116, -.040, -.050), mouth=(.020, -.1400, -.070)):
    """The microphone before his lips on its arm from the ear."""
    e = h.joint("l-eye")[2]
    a, b = Vector((start[0] * s, start[1], e + start[2])), Vector((mouth[0] * s, mouth[1], e + mouth[2]))
    both(it, "boom", [a, a + Vector((.004 * s, -.035, -.010)), Vector((.085 * s, -.118, e - .070)), b + Vector((.030 * s, .002, 0)), b], .0030, "rubber")
    m = brick((.030, .013, .017), .004, 3)
    l = brick((.030, .013, .017), .004, 1)
    for q in (m, l):
        put(q, b + Vector((0, -.002, 0)), (.25 * s, -1, 0))
    it.add(m, l, "head", "rubber")
    k = rod(a - Vector((.008 * s, 0, 0)), a + Vector((.007 * s, 0, 0)), .011, 20, bevel=.002)
    it.add(k, rod(a - Vector((.008 * s, 0, 0)), a + Vector((.007 * s, 0, 0)), .011, 8), "head", "metal")


# --- headgear -----------------------------------------------------------------------------------------------------

def _sph_rim(d):
    return .050 - .128 * ease((d - 50) / 20) + .020 * ease((d - 112) / 40)


def _ears(size=.022, y=.008, z=-.022, ry=.062, rz=.062):
    return lambda p: size * float(ease(1.25 - ((p.y - y) / ry) ** 2 - ((p.z - z) / rz) ** 2)) * (abs(p.x) > .06)


def _knob(it, sk, h, z=.092):
    e = h.joint("l-eye")[2]
    p = sk.ray((0, -.5, e + z), (0, 1, 0))
    out = Vector((0, -1, .45)).normalized()
    it.add(rod(p - out * .004, p + out * .014, .0085, 20, bevel=.002), rod(p - out * .004, p + out * .014, .010, 8), "head", "rubber")
    for r in (0, 90):
        b = brick((.030, .008, .009), .003, 2)
        b.data.transform(Matrix.Rotation(np.radians(r + 45), 4, "Y"))
        it.add(put(b, p + out * .014, out), stuff="rubber")


def sph4(h):
    it = Item("SPH4")
    e = h.joint("l-eye")[2]
    o, lo = dome(h, _sph_rim, _ears())
    it.add(o, lo, "head", "shell")
    sk = Skin(o)
    roll(it, h, sk, _sph_rim)
    c, ax = (C[0], C[1], e + C[2]), AX
    for o, nu, nv, lift in ((None, 44, 12, .009), ("low", 14, 4, .009)):                 # the cover the visor slides under
        b = airman._band(c, ax, e + .046, e + .124, 84, lift, nu, nv)
        apply(b, "SOLIDIFY", thickness=lift + .003, offset=-1)
        if o is None:
            apply(b, "BEVEL", width=.004, segments=2, limit_method="ANGLE", angle_limit=.9)
            cover = b
        else:
            it.add(cover, b, "head", "shell")
    sk2 = Skin(*it.high[:1], cover)
    track = []                                                                          # the slot and its rail up the middle
    for t in np.linspace(0, 1, 9):
        z, y = .066 + .066 * np.sin(t * 1.45), 0
        p = sk2.ray((0, -.5, e + z), (0, 1, 0))
        if p:
            track.append((p, Vector((0, -1, .3 + 2.2 * t))))
    it.add(strap(sk2, track, .017, .003, "rubber", 24, .001))
    _knob(it, sk2, h)
    for s in (1, -1):
        for y, z in ((-.060, .046), (.066, .040)):                                         # the screws of the cover and the suspension
            p = sk2.ray((.4 * s, y, e + z), (-s, 0, 0))
            if p:
                it.add(rod(p - Vector((.003 * s, 0, 0)), p + Vector((.0025 * s, 0, 0)), .0062, 14, bevel=.001), stuff="metal")
        p = sk2.ray((.4 * s, .008, e - .022), (-s, 0, 0))                                   # the phone's hub on the ear dome
        it.add(ring(p - Vector((.0022 * s, 0, 0)), (s, 0, 0), .017, .0022), stuff="rubber")
    boom(it, h)
    st = kit.chin_strap(h, .100, -.005, e - .040, "strapping", .018)
    it.add(st, kit.light(st, "strap_low", 70, 0), "head")
    cable = [Vector((.106, .046, e - .062)), Vector((.110, .060, e - .088)), Vector((.100, .066, e - .112))]
    both(it, "cable", cable, .0042, "rubber", "head", 2)
    return it


def visor(h, name="VisorDown"):
    it = airman.visor(h)
    it.name = name
    mid = Vector((C[0], C[1], h.joint("l-eye")[2] + C[2]))
    kit.drop_faces(it.low[0], lambda c, n: n.dot(c - mid) < .03)                            # the light one needs no inside
    return it


def ihadss(h):
    """The Apache's helmet: a ridge over the crown, square cheeks, the eyepiece before the right eye."""
    it = Item("IHADSS")
    e = h.joint("l-eye")[2]

    def rim(d):
        return .046 - .124 * ease((d - 54) / 14) + .016 * ease((d - 112) / 40)
    ears = _ears(.014, .006, -.020, .060, .066)

    def push(p):
        ridge = .013 * np.exp(-(p.x / .016) ** 2) * float(ease((p.z - .060) / .05))
        return ridge + ears(p) + .004 * float(ease((p.z - .10) / .05)) * (abs(p.x) < .09)
    o, lo = dome(h, rim, push, .001)
    it.add(o, lo, "head", "shell")
    sk = Skin(o)
    roll(it, h, sk, rim)
    boom(it, h)
    a = Vector((-.116, -.045, e - .052))
    lens = Vector((-.034, -.140, e - .004))
    both(it, "hdu", [a, a + Vector((.004, -.040, -.004)), Vector((-.083, -.122, e - .046)), Vector((-.066, -.133, e - .030))], .0135, "rubber", low_seg=8)
    q = Vector((-.066, -.133, e - .030))
    it.add(rod(q, q + (lens - q) * .72, .0125, 24, .015, bevel=.002), rod(q, q + (lens - q) * .72, .0125, 8, .015), "head", "rubber")
    for seg, lo_ in ((28, False), (10, True)):
        g = rod(lens - Vector((0, .0012, 0)), lens + Vector((0, .0012, 0)), .0155, seg)
        if lo_:
            it.add(g0, g, "head", "glass")
        else:
            g0 = g
    it.add(ring(lens, (0, 1, 0), .0160, .0016), stuff="rubber")
    st = kit.chin_strap(h, .100, -.005, e - .040, "strapping", .018)
    it.add(st, kit.light(st, "strap_low", 70, 0), "head")
    return it


def headset(h):
    """Two green ear cups on a sprung band, for the transport pilots, with the boom microphone."""
    it = Item("Headset")
    e = h.joint("l-eye")[2]
    arc = []
    man = Skin(kit._strapman(h))
    for a in np.linspace(-88, 88, 15):
        t = np.radians(a)
        d = Vector((np.sin(t), 0, np.cos(t)))
        p = man.ray(Vector((0, .002, e + .010)) + d * .4, -d)
        arc.append(p + d * .006 if p else Vector((0, .002, e + .01)) + d * .1)
    for k, (w, th, stuff, lowed) in enumerate(((.026, .006, "rubber", True), (.010, .009, "metal", False))):
        V, F = [], []
        for p in arc:
            V += [p - Vector((0, w / 2, 0)), p + Vector((0, w / 2, 0))]
        F = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(arc) - 1)]
        o = kit.fix(obj("band", V, F))
        l = kit.copy(o, "band_low") if lowed else None
        apply(o, "SOLIDIFY", thickness=th, offset=1)
        apply(o, "SUBSURF", levels=2)
        if l:
            apply(l, "SOLIDIFY", thickness=th, offset=1)
        it.add(o, l, "head", stuff)
    for s in (1, -1):
        for x0, x1, r, stuff in ((.074, .094, .037, "rubber"), (.092, .120, .034, "cup")):
            def cup(seg, b):
                q = rod((x0 * s, .006, e - .020), (x1 * s, .006, e - .020), r, seg, bevel=b, bseg=4 if seg > 12 else 1)
                for v in q.data.vertices:
                    v.co.z = e - .020 + (v.co.z - e + .020) * 1.22
                return q
            it.add(cup(40, .011), cup(10, .009), "head", stuff)
    boom(it, h, 1, (.112, -.012, -.040))
    return it


def hair(h, name, colour, n=190):
    """Cropped hair with some body to it, for men without a helmet: the scalp itself, lifted and roughened."""
    it = Item(name)
    e = h.joint("l-eye")[2]

    def grows(c):
        y = c[1]
        line = e + .052 - .9 * np.clip(y + .055, 0, .055) - 1.3 * np.clip(y, 0, .05)
        return c[2] > line and c[2] > e - .060 and (abs(c[0]) < .0800 or y > .045 or c[2] > e + .030)
    o, _ = kit._part(h, name, grows)
    lo = kit.copy(o, name + "_low")
    apply(o, "SUBSURF", levels=3)
    t = bpy.data.textures.new("hair", "CLOUDS")
    t.noise_scale = .010
    apply(o, "DISPLACE", strength=.007, mid_level=0.0)
    apply(o, "DISPLACE", strength=.0035, mid_level=.5, texture=t, texture_coords="GLOBAL")
    apply(lo, "DISPLACE", strength=.008, mid_level=0.0)
    apply(lo, "TRIANGULATE")
    apply(lo, "DECIMATE", ratio=min(1, n / kit.tris(lo)))
    stuffs.STUFF[name.lower()] = (colour, .9, 0, .2)
    it.add(o, lo, "head", name.lower())
    return it


def _hide_rim(d):
    return .036 - .112 * ease((d - 34) / 46) + .010 * ease((d - 112) / 40)


def leather(h, name="ShL"):
    """The soft leather headset: close to the head, round phones over the ears, seams over the crown, the throat microphones."""
    it = Item(name)
    e = h.joint("l-eye")[2]
    axes, mid = (.0935, .1235, .1120), (0, -.0085, .024)
    cups = _ears(.016, .008, -.022, .050, .050)
    o, lo = dome(h, _hide_rim, lambda p: cups(p) * 1.0, 0, .005, (88, 26), (28, 8), axes, mid)
    it.add(o, lo, "head", "hide")
    sk = Skin(o)
    roll(it, h, sk, _hide_rim, .0034, "seam", .004)
    m = Vector((0, mid[1], e + mid[2]))
    for x in (-.038, .038):                                                                  # seams from brow to nape
        pts = []
        for t in np.linspace(26, 166, 17):
            r = np.radians(t)
            d = Vector((x * 2.2 * np.sin(r), -np.cos(r), np.sin(r))).normalized()
            p = sk.ray(m + d * .4, -d)
            if p:
                pts.append((p, d))
        it.add(strap(sk, pts, .007, .0016, "seam", 50, .0004))
    for s in (1, -1):
        p = sk.ray((.4 * s, .008, e - .022), (-s, 0, 0))
        it.add(ring(p - Vector((.0030 * s, 0, 0)), (s, 0, 0), .019, .0026), stuff="seam")
        it.add(rod(p - Vector((.004 * s, 0, 0)), p + Vector((.004 * s, 0, 0)), .016, 24, bevel=.002), stuff="rubber")
    jaw, pts = Skin(kit._strapman(h)), []
    for s in (-1, 1):
        side = [((s * .080, -.018, e - .078), (s, -.15, 0)), ((s * .062, -.045, e - .098), (s, -.5, -.3)), ((s * .040, -.076, e - .110), (s * .7, -.8, -.5)), ((s * .014, -.096, e - .116), (s * .2, -.9, -.7))]
        pts += side if s < 0 else side[::-1]
    st = strap(jaw, pts, .018, .003, "hide", 44, .001)
    it.add(st, kit.light(st, "strap_low", 70, 0), "head")
    # round the throat: a band with the two microphones
    neck = Skin(kit._strapman(h))
    V, W = [], []
    z = e - .140
    for a in np.linspace(0, 360, 33):
        t = np.radians(a)
        d = Vector((np.sin(t), -np.cos(t), 0))
        p = neck.ray(Vector((0, .010, z + .012 * np.cos(t) * -1)) + d * .2, -d)
        V.append((p or Vector((0, .01, z)) + d * .062, d))
    b = strap(neck, V, .016, .003, "rubber", 66, .001)
    it.add(b, kit.light(b, "throat_low", 60, 0), "neck")
    for s in (1, -1):
        t = np.radians(22 * s)
        d = Vector((np.sin(t), -np.cos(t), 0))
        p = neck.ray(Vector((0, .010, z - .012)) + d * .2, -d)
        if p:
            it.add(rod(p, p + d * .011, .013, 20, bevel=.002), rod(p, p + d * .011, .013, 7), "neck", "rubber")
    return it


def _zsh(it, h, rim, up, jets=False):
    """The white Soviet shell with its visor: pushed up over the crown, or down."""
    e = h.joint("l-eye")[2]
    o, lo = dome(h, rim, _ears(.008, .004, -.010, .055, .060) if jets else None, .002)
    it.add(o, lo, "head", "shell")
    sk = Skin(o)
    roll(it, h, sk, rim, .0050, "edge" if jets else "rubber")
    c, ax = (C[0], C[1], e + C[2]), tuple(x + .002 for x in AX)
    z0, z1, wide = (.058, .128, 70) if up else (.050, .078, 80)
    stuff = "lens" if up else "shell"
    f = airman._band(c, ax, e + z0, e + z1, wide, .008, 44, 12)
    l = airman._band(c, ax, e + z0, e + z1, wide, .008, 14, 4)
    for q in (f, l):
        apply(q, "SOLIDIFY", thickness=.005, offset=-1)
    it.add(f, l, "head", stuff)
    sk2 = Skin(it.high[0])
    for s in (1, -1):                                                                     # the visor's arms and their pivots
        p = sk2.ray((.4 * s, -.004, e + .036), (-s, 0, 0))
        q = sk2.ray((.4 * s, -.066, e + (.082 if up else .050)), (-s, 0, 0))
        if p and q:
            line = [(p, (s, 0, 0)), (p.lerp(q, .5), (s, -.2, 0)), (q, (s, -.5, .1))]
            it.add(strap(sk2, line, .017, .004, "metal" if jets else "shell", 20, .004))
            it.add(rod(p - Vector((.002 * s, 0, 0)), p + Vector((.011 * s, 0, 0)), .015, 24, bevel=.003),
                   rod(p - Vector((.002 * s, 0, 0)), p + Vector((.011 * s, 0, 0)), .015, 8), "head", "metal")
    return sk2


def zsh3(h, up, name):
    """Over the leather headset, so its rim stays above the ears."""
    it = Item(name)
    _zsh(it, h, lambda d: .050 - .046 * ease((d - 46) / 26) - .020 * ease((d - 120) / 40), up)
    return it


def zsh5(h):
    """A jet pilot's: cheeks and nape covered, green rubber round the face, clips for the mask."""
    it = Item("Helmet")
    e = h.joint("l-eye")[2]
    sk = _zsh(it, h, lambda d: .050 - .126 * ease((d - 46) / 22) + .014 * ease((d - 120) / 40), True, True)
    for s in (1, -1):
        p = sk.ray((.4 * s, -.040, e - .046), (-s, 0, 0))
        if p:
            it.add(put(brick((.030, .010, .036), .003, 2), p + Vector((.003 * s, 0, 0)), (s, -.25, 0)), put(brick((.030, .010, .036), .003, 1), p + Vector((.003 * s, 0, 0)), (s, -.25, 0)), "head", "metal")
    # the white strap under his chin, round the throat
    neck = Skin(kit._strapman(h))
    V = []
    for a in np.linspace(0, 360, 33):
        t = np.radians(a)
        d = Vector((np.sin(t), -np.cos(t), 0))
        p = neck.ray(Vector((0, .010, e - .142 - .012 * np.cos(t))) + d * .2, -d)
        V.append((p or Vector((0, .01, e - .14)) + d * .062, d))
    b = strap(neck, V, .020, .004, "collar", 66, .001)
    it.add(b, kit.light(b, "throat_low", 60, 0), "neck")
    return it


def km34(h):
    """The pale blue KM-34 mask: airman.py's cup in its colours, with the dark strap over its front."""
    it = airman.mask(h)
    return it


# --- what he wears --------------------------------------------------------------------------------------------------

def suit(h, o, soviet):
    it = Item("Suit")
    kit.paint(o, "suit")
    sk = Skin(o)
    it.add(o, kit.light(o, "suit_low", 2100))
    co, cl = kit.collar(None, "suit")
    it.add(co, cl)
    it.add(patch(sk, 0, 1.18, .016, .52, .003, "zip", 4, 40))
    for sx in (1, -1):
        arm_patch(it, sk, sx, .50, 20 if sx > 0 else 0, .085, .13, .004, "suit")                # pen pocket, zipped
        arm_patch(it, sk, sx, .30, 0, .070, .075, .002, "patch")
        arm_patch(it, sk, sx, .44, 20 if sx > 0 else 0, .070, .008, .0065, "zip")
        # the slanting zips on the breast, the thigh pockets, the pockets on the shins
        p, out = sk.round(30 * sx, 1.335)
        it.add(patch(sk, 30 * sx, 1.335, .115, .008, .003, "zip", 8, 3, up=(.35 * sx, 0, 1)))
        for zz, hh, w, t, lean in ((.70, .17, .125, .005, .55), (.33, .19, .12, .006, .5)):
            out = Vector((sx * .9, -lean, 0)).normalized()
            p = sk.ray(Vector((.11 * sx, 0, zz)) + out * .3, -out)
            if p:
                it.add(patch(sk, 0, 0, w, hh, t, "suit", out=out, at=p, puff=.004))
            p = sk.ray(Vector((.11 * sx, 0, zz + hh / 2 - .012)) + out * .3, -out)
            if p:
                it.add(patch(sk, 0, 0, w * .9, .009, t + .004, "zip", 8, 3, out=out, at=p))
    it.add(patch(sk, 24, 1.375, .090, .045, .002, "patch", 7, 5))
    kit.boots(it, h, .245, .04, True, 340)
    return it


def _shell(h, over, name, stuff, z0, arm, neck, thick, n, grow=.022):
    """A vest cut off the man, filled out and pulled over what he wears (shrinkwrap), its edge bound."""
    o = body(h, name)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cut(bm, (0, 0, z0), (0, 0, -1))
    cut(bm, (0, .02, neck), (0, -.75, 1), lambda p: p.z > 1.30 and abs(p.x) < .14)
    for sx in (1, -1):
        cut(bm, (arm * sx, 0, 1.40), Vector((sx, 0, .30)), lambda p, sx=sx: p.x * sx > .05)
    bm.to_mesh(o.data)
    bm.free()
    apply(o, "SMOOTH", iterations=12, factor=.5)
    apply(o, "DISPLACE", strength=grow, mid_level=0.0)
    apply(o, "SUBSURF", levels=1)
    apply(o, "SHRINKWRAP", target=over, wrap_method="NEAREST_SURFACEPOINT", wrap_mode="OUTSIDE", offset=.008)
    apply(o, "SMOOTH", iterations=10, factor=.5)
    apply(o, "SHRINKWRAP", target=over, wrap_method="NEAREST_SURFACEPOINT", wrap_mode="OUTSIDE", offset=.005)
    apply(o, "SMOOTH", iterations=2, factor=.5)
    lo = kit.light(o, name + "_low", n, 2)
    apply(lo, "SOLIDIFY", thickness=thick, offset=-1, use_rim_only=True)
    kit.fix_out(lo)
    apply(o, "SUBSURF", levels=1)
    apply(o, "SOLIDIFY", thickness=thick, offset=-1)
    kit.paint(o, stuff)
    return o, lo


def _pocket(it, sk, az, z, size, bone="spine", stuff="pouch", flap=.36, snap=True):
    """A stitched pocket standing off the vest, with its flap and snap."""
    p, n = sk.round(az, z)
    w, d, hh = size
    it.add(put(brick(size, .010, 3, .004), p + n * (d * .40), n), put(brick((w, d + .006, hh), .012, 1), p + n * (d * .42), n), bone, stuff)
    f = put(brick((w + .005, .010, hh * flap), .004, 2, .002), p + n * (d * .90) + Vector((0, 0, hh * (.5 - flap / 2) + .002)), n)
    it.add(f, stuff=stuff)
    if snap:
        q = p + n * (d * .9 + .006) + Vector((0, 0, hh * (.5 - flap) + .012))
        it.add(rod(q, q + n * .003, .0058, 12, bevel=.001), stuff="rubber")


def vest_west(h, o):
    """The SRU-21/P: an open mesh vest full of pockets, radio on his left breast."""
    it = Item("Vest")
    v, lo = _shell(h, o, "vest", "mesh", 1.085, .168, 1.470, .006, 430, .014)
    it.add(v, lo)
    sk = Skin(v)
    it.add(patch(sk, 0, 1.22, .030, .27, .004, "strapping", 5, 24))
    it.add(patch(sk, 0, 1.22, .010, .27, .007, "zip", 4, 24))
    for az, z, size in ((34, 1.325, (.072, .036, .135)), (-34, 1.335, (.085, .026, .095)), (36, 1.165, (.105, .036, .115)), (-36, 1.170, (.105, .036, .125)),
                        (72, 1.170, (.080, .030, .110)), (-72, 1.170, (.080, .030, .110))):
        _pocket(it, sk, az, z, size)
    both(it, "aerial", [sk.round(40, 1.39)[0] + Vector((.006, -.022, 0)), sk.round(44, 1.43)[0] + Vector((.010, -.022, .020)), sk.round(48, 1.45)[0] + Vector((.014, -.020, .055))], .0035, "rubber", "chest", 2)
    p, n = sk.round(-62, 1.330)                                                            # the strobe and the knife's sheath
    it.add(put(brick((.022, .020, .090), .004, 2), p + n * .010, n), put(brick((.022, .022, .090), .004, 1), p + n * .010, n), "chest", "strapping")
    return it


def vest_east(h, o):
    """The NAZ-I's vest: a plain khaki waistcoat with the radio, pistol and flares in it."""
    it = Item("Vest")
    v, lo = _shell(h, o, "vest", "mesh", 1.095, .168, 1.472, .008, 430, .014)
    it.add(v, lo)
    sk = Skin(v)
    it.add(patch(sk, 0, 1.22, .012, .25, .006, "zip", 4, 24))
    for az, z, size in ((33, 1.315, (.090, .034, .130)), (-33, 1.335, (.080, .024, .085)), (35, 1.160, (.100, .032, .105)), (-35, 1.165, (.110, .032, .115)), (-74, 1.24, (.075, .040, .190))):
        _pocket(it, sk, az, z, size)
    for k in range(3):                                                                     # signal flares in their loops
        p, n = sk.round(-28 - 8 * k, 1.335)
        q = p + n * .034
        it.add(rod(q - Vector((0, 0, .035)), q + Vector((0, 0, .040)), .0075, 14, bevel=.001), rod(q - Vector((0, 0, .035)), q + Vector((0, 0, .040)), .0075, 6), "chest", ("red", "pouch", "red")[k])
    return it


def armour_west(h, o):
    """The gunner's: the aircrew armour's two hard plates in their carrier, broad straps over the shoulders, a strap round the ribs."""
    it = Item("Armour")
    v, lo = _shell(h, o, "carrier", "mesh", 1.060, .150, 1.455, .008, 330, .012)
    it.add(v, lo)
    sk = Skin(v)
    for back in (False, True):
        az = 180 if back else 0
        p, n = sk.round(az, 1.245)
        # a plate is stiff: a curved slab, its front flat enough to lay a hand on
        for seg, light in (((15, 17), False), ((6, 6), True)):
            V, F = [], []
            nu, nv = seg
            for j in range(nv):
                for i in range(nu):
                    a, b = -1 + 2 * i / (nu - 1), -1 + 2 * j / (nv - 1)
                    w = .150 * (1 - .34 * max(0, b - .25) ** 1.6 - .04 * b * b)
                    V.append(p + Vector((a * w * (-1 if back else 1), n.y * (.024 - .050 * a * a - .012 * max(0, b) ** 2), b * .170)))
            F = [(j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i) for j in range(nv - 1) for i in range(nu - 1)]
            q = kit.fix(obj("plate", V, F))
            apply(q, "SOLIDIFY", thickness=.024, offset=1 if (q.data.polygons[0].normal.y * n.y) < 0 else -1)
            if not light:
                apply(q, "BEVEL", width=.008, segments=3, limit_method="ANGLE", angle_limit=.9)
                apply(q, "SUBSURF", levels=1)
                fine = q
            else:
                it.add(fine, q, "spine", "plate")
        if not back:
            sp = Skin(fine)
            it.add(patch(sp, 0, 1.190, .170, .130, .006, "plate", 9, 9, puff=.006))
            it.add(patch(sp, 0, 1.240, .176, .042, .011, "plate", 9, 5))
            for s in (1, -1):
                it.add(patch(sp, 0, 1.345, .016, .075, .005, "strapping", 4, 8, out=(0, -1, 0), at=sp.ray((.055 * s, -.5, 1.345), (0, 1, 0))))
            it.add(patch(sp, 0, 1.318, .070, .034, .003, "patch", 6, 5))
    for sx in (1, -1):
        out = Vector((sx * .45, 0, 1))
        p = sk.ray(Vector((.118 * sx, .010, 1.9)), (0, 0, -1))
        if p:
            it.add(patch(sk, 0, 0, .075, .20, .010, "plate", 7, 13, out=out, at=p, up=(0, 1, 0)))
        it.add(patch(sk, 88 * sx, 1.155, .16, .050, .006, "strapping", 9, 5))
    return it


def armour_east(h, o):
    """The 6B3: khaki cloth over titanium, four magazine pockets below and four for grenades above."""
    it = Item("Armour")
    v, lo = _shell(h, o, "b3", "plate", 1.030, .170, 1.475, .016, 440, .030)
    it.add(v, lo)
    sk = Skin(v)
    for az in (-37, -13, 13, 37):
        _pocket(it, sk, az, 1.125, (.070, .030, .150), flap=.30)
    for az in (20, 40):
        _pocket(it, sk, az, 1.300, (.060, .028, .075), "chest")
    _pocket(it, sk, -32, 1.310, (.110, .022, .090), "chest")
    for s in (1, -1):
        it.add(patch(sk, 90 * s, 1.18, .11, .030, .005, "webbing", 7, 4))
        it.add(patch(sk, 90 * s, 1.27, .11, .030, .005, "webbing", 7, 4))
    for z in (1.16, 1.24, 1.32):
        it.add(patch(sk, 180, z, .30, .005, .002, "strapping", 15, 3))
    return it


def harness(h, over, soviet):
    """The seat's belts, over everything: two shoulder straps into the round lock on his belly, the lap belt."""
    it, sk = Item("Belts"), Skin(*over)
    f = lambda x, z, back=False: sk.front(x, z, back)                                    # noqa: E731
    for sx in (1, -1):
        top = lambda y, lean: (sk.ray((.094 * sx, y, 1.75), (0, 0, -1)) or Vector((.094 * sx, y, 1.48)), (0, lean, 1))       # noqa: E731, B023
        pts = [f(.020 * sx, 1.075), f(.034 * sx, 1.15), f(.040 * sx, 1.25), (f(.052 * sx, 1.34)[0], (0, -1, .1)), (f(.072 * sx, 1.405)[0], (0, -1, .5)), top(-.045, -.6), top(.010, 0),
               top(.060, .6), (f(.080 * sx, 1.40, True)[0], (0, 1, .3)), f(.060 * sx, 1.32, True)]
        s = strap(sk, pts, .040, .004, "webbing", 64, .005)
        apply(s, "SMOOTH", iterations=6, factor=.5)
        it.add(s, kit.light(s, "harness_low", 130, 0))
        p, n = f(.041 * sx, 1.27)
        it.add(put(brick((.048, .012, .030), .003, 2), p + n * .006, n), put(brick((.048, .014, .030), .003, 1), p + n * .006, n), "chest", "metal")
        lap = [f(.030 * sx, 1.058), (f(.090 * sx, 1.035)[0], (.5 * sx, -1, 0)), sk.round(62 * sx, 1.005), sk.round(98 * sx, .985)]
        s = strap(sk, lap, .050, .004, "webbing", 36, .002)
        it.add(s, kit.light(s, "lap_low", 60, 0))
    p, n = f(0, 1.066)
    it.add(rod(p - n * .004, p + n * .018, .032, 32, bevel=.004), rod(p - n * .004, p + n * .018, .032, 9), "spine", "metal")
    it.add(rod(p + n * .016, p + n * .022, .017, 24, bevel=.002), stuff="red" if soviet else "rubber")
    return it


def gun_belt(h, over):
    """The gunner's safety harness: a broad belt, its ring behind and the line to the cabin."""
    it, sk = Item("GunBelt"), Skin(*over)
    kit.belt(it, sk, 1.045, .056, "webbing", .004, "plain")
    p, n = sk.round(180, 1.045)
    it.add(ring(p + n * .020 + Vector((0, 0, -.012)), (1, 0, .2), .022, .004), stuff="metal")
    for s in (1, -1):
        p, n = sk.round(58 * s, 1.045)
        it.add(put(brick((.050, .010, .078), .003, 2), p + n * .010, n), put(brick((.050, .012, .078), .003, 1), p + n * .010, n), "hips", "metal")
    return it


def board(h, o):
    """The kneeboard on his left thigh, with the day's card on it."""
    it, sk = Item("Board"), Skin(o)
    at = sk.ray((.105, -.5, .745), (0, 1, 0))
    n = Vector((.12, -1, .06)).normalized()
    p = at + n * .006
    it.add(put(brick((.125, .008, .185), .003, 2), p, n), put(brick((.125, .010, .185), .003, 1), p, n), "thigh_L", "rubber")
    it.add(put(brick((.110, .003, .160), .001, 1), p + n * .005 + Vector((0, 0, -.006)), n), stuff="paper")
    it.add(put(brick((.060, .010, .014), .002, 2), p + n * .008 + Vector((0, 0, .080)), n), stuff="metal")
    for k in range(9):
        w = (.088, .07, .09, .05)[k % 4]
        it.add(put(brick((w, .001, .0022), .0003, 1), p + n * .0070 + Vector((-.046 + w / 2, 0, .050 - .014 * k)), n), stuff="ink")
    loop = []
    for a in np.linspace(0, 360, 25):
        t = np.radians(a)
        d = Vector((np.sin(t), -np.cos(t), 0))
        q = sk.ray(Vector((.105, -.01, .745)), d)
        loop.append((q or Vector((.105, 0, .745)) + d * .09, d))
    s = strap(sk, loop, .030, .003, "strapping", 50, .001)
    it.add(s, kit.light(s, "board_low", 70, 0))
    return it


def gloves(h):
    """Flying gloves: thin cloth backs, leather palms."""
    it = airman.gloves(h)
    for o in it.high:
        sx = 1 if sum(q.co.x for q in o.data.vertices) > 0 else -1
        palm = Vector(human.spread(np.array((-.998 * sx, -.012, -.054)) + human.J["shoulder"] * (sx, 1, 1), sx) - human.J["shoulder"] * (sx, 1, 1))
        o.data.materials.append(stuffs.get("palm"))
        for f in o.data.polygons:
            if f.normal.dot(palm) > .15 and abs(f.center.x) > .56:
                f.material_index = 1
    return it


def make(side, h, o):
    import items
    if side == "AIRE":
        out = [airman.cloth(h, o), airman.gear(h, o), airman.gloves(h), zsh5(h), km34(h)]
        return out + [kit.head(human.Human(items.SLAV), "HeadA", (.80, .61, .49), (.34, .24, .14), .25, 560)]
    soviet = side == "HE"
    s = suit(h, o, soviet)
    v = (vest_east if soviet else vest_west)(h, o)
    a = (armour_east if soviet else armour_west)(h, o)
    out = [s, v, a, harness(h, [o, *v.high], soviet), gun_belt(h, [o, *a.high]), gloves(h), board(h, o)]
    if soviet:
        out += [leather(h), zsh3(h, True, "ZSh3"), zsh3(h, False, "ZSh3Down"), visor(h)]
        out += [kit.head(human.Human(items.SLAV), "HeadA", (.80, .61, .49), (.34, .24, .14), .4, 620), kit.head(human.Human(items.ASIAN), "HeadB", (.70, .51, .37), (.07, .06, .05), .25, 620)]
    else:
        out += [sph4(h), visor(h), ihadss(h), headset(h), hair(h, "HairA", "3a2a1c"), hair(h, "HairB", "17130f")]
        out += [kit.head(human.Human(items.WEST), "HeadA", (.80, .60, .48), (.22, .15, .09), .35, 620, .14), kit.head(human.Human(items.AFRICAN), "HeadB", (.43, .28, .20), (.06, .05, .045), .25, 620, .14)]
    return out
