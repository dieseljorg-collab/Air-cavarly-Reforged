"""The jets' crews of 1988: a one-piece flying suit, survival gear and parachute harness, G-trousers, gloves, boots, helmet with
its visor down and the oxygen mask. Used by items.py for the side AIR; the nations differ in colour only (TONES)."""
import bpy                         # before bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

import human
import kit
import stuffs
from garments import _refine, active, apply, body, cut, obj, simulate
from kit import Item, Skin, arm_patch, brick, patch, put, ring, rod, strap

# suit, G-trousers and vest, straps, helmet, mask, gloves
TONES = {"west": ("58604a", "4b523e", "6a6a50", "b9bcb8", "4c564e", "596150"), "raf": ("505a44", "454c3a", "6a6a50", "3f4a3c", "3a3f3a", "b0a88e"),
         "east": ("55606a", "444c3c", "8a866e", "d6d6ce", "3c4040", "4a3526")}


def stuffs_of(tone):
    for n, c, soft in zip(("suit", "gsuit", "webbing", "shell", "mask", "glove"), TONES[tone], (1.0, .6, 0, 0, .1, .5)):
        stuffs.STUFF[n] = (c, soft, 0, .15 if n == "shell" else 0)
    stuffs.STUFF.update({"lens": ("15181a", 0, 0, 0), "metal": ("5c5f60", 0, 0, .2), "rubber": ("1d1e1e", 0, 0, 0), "zip": ("2b2c26", 0, 0, 0), "boot": ("232120", .2, 0, .3), "sole": ("14130f", 0, 0, 0)})


def suit(h, collider, frames=40):
    """One piece from neck to ankles, dropped with the cloth simulation."""
    o = body(h, "Suit")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for sx in (1, -1):
        w = human.spread(np.array((0.27 * sx, 0, 0.89)), sx)
        e = human.spread(np.array((0.25 * sx, 0.05, 1.15)), sx)
        d = Vector(w - e).normalized()
        cut(bm, Vector(w) - d * 0.012, d, lambda p, sx=sx: p.x * sx > 0.30)
    cut(bm, (0, 0.02, 1.497), (0, -0.30, 1), lambda p: p.z > 1.40 and abs(p.x) < 0.15)
    cut(bm, (0, 0, .150), (0, 0, -1))
    bm.to_mesh(o.data)
    bm.free()
    _refine(o, 0.0145, 1)
    pins = {}
    for v in o.data.vertices:
        p = v.co
        if p.z < .30:                                       # zipped close round the boots
            k = float(np.clip((.30 - p.z) / .15, 0, 1))
            c = Vector((0.11 * np.sign(p.x), 0.012, p.z))
            d = p - c
            v.co = c + d.normalized() * (d.length * (1 - k ** 3) + .066 * k ** 3)
            if p.z < .165:
                pins[v.index] = 1.0
        elif p.z > 1.47 and abs(p.x) < 0.11:
            pins[v.index] = 1.0
        elif 1.03 < p.z < 1.07 and abs(p.x) < .24:
            pins[v.index] = .7                              # taken in at the waist
        elif p.z > 1.44 and 0.05 < abs(p.x) < 0.17:
            pins[v.index] = 0.5
    for v in o.data.vertices:
        if abs(v.co.x) > .30:
            sx = 1 if v.co.x > 0 else -1
            w = Vector(human.spread(np.array((0.27 * sx, 0, 0.89)), sx))
            if (v.co - w).length < .065 and v.index not in pins:
                pins[v.index] = 1.0
    return simulate(o, collider, pins, frames, 0.11)


def cloth(h, o):
    it = Item("Suit")
    kit.paint(o, "suit")
    sk = Skin(o)
    lo = kit.light(o, "suit_low", 2100)
    it.add(o, lo)
    co, cl = kit.collar(None, "suit")
    it.add(co, cl)
    it.add(patch(sk, 0, 1.18, .018, .50, .003, "zip", 4, 40))
    it.add(patch(sk, 0, 1.18, .050, .52, .0015, "suit", 5, 40))
    for sx in (1, -1):
        arm_patch(it, sk, sx, .55, 15, .09, .15, .004, "suit")
        arm_patch(it, sk, sx, .30, 0, .075, .075, .002, "subdued")
        for zz, hh, t in ((.33, .20, .006), (.415, .040, .010)):        # the pockets on the shins
            out = Vector((sx * .9, -.5, 0)).normalized()
            p = sk.ray(Vector((.11 * sx, 0, zz)) + out * .3, -out)
            if p:
                it.add(patch(sk, 0, 0, .12, hh, t, "suit", out=out, at=p, puff=.003))
    it.add(patch(sk, 24, 1.355, .095, .050, .002, "rubber", 7, 5))         # the name over the heart
    kit.boots(it, h, .245, .04, True, 340)
    return it


def gear(h, o):
    """G-trousers, the torso harness with its fittings, the vest's pockets and the life jacket's two cells."""
    it, sk = Item("Gear"), Skin(o)
    for sx in (1, -1):
        for zz, w, hh, n in ((.72, .165, .27, 9), (.395, .135, .20, 7)):            # bladders on thighs and calves, laced outside
            out = Vector((sx * .45, -1, 0)).normalized()
            p = sk.ray(Vector((.10 * sx, -.01, zz)) + out * .35, -out)
            if p:
                it.add(patch(sk, 0, 0, w, hh, .010, "gsuit", 9, 11, out=out, at=p, puff=.006))
            out = Vector((sx, .12, 0)).normalized()
            p = sk.ray(Vector((.10 * sx, 0, zz)) + out * .35, -out)
            if p:
                it.add(patch(sk, 0, 0, .030, hh, .006, "zip", 4, 11, out=out, at=p))
    it.add(patch(sk, 0, 1.075, .25, .13, .011, "gsuit", 11, 7, puff=.006))
    # harness
    for sx in (1, -1):
        f = lambda x, z, back=False: sk.front(x * sx, z, back)                 # noqa: E731, B023
        pts = [f(.100, 1.00), f(.098, 1.10), f(.096, 1.22), f(.094, 1.34), (Vector((.098 * sx, -.070, 1.47)), (0, -.55, 1)), (Vector((.100 * sx, .01, 1.50)), (0, 0, 1)),
               (Vector((.094 * sx, .08, 1.46)), (0, .6, 1)), f(.075, 1.36, True), f(.050, 1.24, True), f(.040, 1.10, True), f(.050, 1.00, True)]
        s = strap(sk, pts, .048, .006, "webbing", 70)
        it.add(s, kit.light(s, "harness_low", 170, 0))
        # round the thigh
        loop = []
        for a in np.linspace(0, 360, 15):
            r = np.radians(a)
            n = Vector((np.sin(r) * sx, -np.cos(r), 0))
            z = .865 + .045 * np.cos(np.radians(a - 90))
            c = Vector((.112 * sx, 0, z))
            hit = sk.ray(c, n)
            loop.append((hit if hit and (hit - c).length < .17 else c + n * .10, n))
        s = strap(sk, loop, .044, .005, "webbing", 60)
        it.add(s)
        for z, big in ((1.385, 1.0), (1.02, .8)):                                # the release fittings
            p, n = f(.096, z)
            p = p + n * .012
            it.add(put(brick((.050 * big, .018, .066 * big), .005, 2), p, n), put(brick((.050 * big, .018, .066 * big), .006, 1), p, n), "chest" if z > 1.1 else "hips", "metal")
            it.add(put(ring((0, 0, 0), (0, 1, 0), .013 * big, .0035), p + n * .012, n), stuff="metal")
    for z in (1.285,):
        s = strap(sk, [sk.front(x, z) for x in (-.10, -.05, 0, .05, .10)], .044, .005, "webbing", 22)
        it.add(s, kit.light(s, "chest_low", 50, 0))
    it.add(put(brick((.050, .014, .052), .004, 2), sk.front(0, 1.285)[0] + Vector((0, -.012, 0)), (0, -1, 0)), stuff="metal")
    for sx in (1, -1):                                                         # the cells of the life jacket under the arms, survival pockets
        p, n = sk.round(68 * sx, 1.20)
        size = (.125, .055, .235)
        it.add(put(brick(size, .020, 3, .008), p + n * .024, n), put(brick(size, .022, 1), p + n * .026, n), "spine", "gsuit")
        for dz in (.06, -.06):
            q = brick((.128, .004, .018), .001, 1)
            it.add(put(q, p + n * (.024 + .032) + Vector((0, 0, dz)), n), stuff="webbing")
        p, n = sk.round(33 * sx, 1.175)
        size = (.085, .036, .115)
        it.add(put(brick(size, .010, 3, .003), p + n * .016, n), put(brick(size, .012, 1), p + n * .017, n), "spine", "gsuit")
        it.add(put(brick((.088, .020, .040), .004, 2, .002), p + n * .028 + Vector((0, 0, .040)), n), stuff="gsuit")
    return it


def gloves(h):
    it = kit.hands(h, "Gloves", (.3, .3, .3), 420)
    for o in it.high:
        apply(o, "DISPLACE", strength=.0022, mid_level=0.0)
        kit.paint(o, "glove")
    for o in it.low:
        apply(o, "DISPLACE", strength=.0022, mid_level=0.0)
    return it


def helmet(h):
    """Shell low over ears and neck, rolled edge, the visor's housing and the dark visor pulled down."""
    it = Item("Helmet")
    e = h.joint("l-eye")[2]
    c, ax = (0, -.006, e + .030), (.1210, .1450, .1330)

    def rim_at(a):
        return e + .052 - .125 * kit._bump(a, 90, 50) - .125 * kit._bump(a, 270, 50) - .112 * kit._bump(a, 180, 62)

    def make(nu, nv):
        return kit._dome(c, ax, rim_at, lambda a, k: .004 * (kit._bump(a, 90, 34) + kit._bump(a, 270, 34)) * max(0, 1 - k) ** .5, nu, nv)
    o = make(80, 28)
    apply(o, "SOLIDIFY", thickness=.010, offset=-1)
    apply(o, "SUBSURF", levels=1)
    lo = make(30, 8)
    apply(lo, "SOLIDIFY", thickness=.010, offset=-1, use_rim_only=False)
    it.add(o, lo, "head", "shell")
    sk = Skin(o)
    edge = []
    for a in np.linspace(0, 360, 73):                        # the roll along the edge
        r = np.radians(a)
        d = Vector((np.sin(r), -np.cos(r), 0))
        q = Vector((c[0], c[1], rim_at(r) + .006))
        hit = sk.ray(q + d * .3, -d)
        edge.append((hit or q + d * .11) - d * .003)
    cu = bpy.data.curves.new("roll", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution = "3D", .0062, 3
    sp = cu.splines.new("POLY")
    sp.points.add(len(edge) - 2)
    for q, p in zip(sp.points, edge[:-1]):
        q.co = (*p, 1)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new("roll", cu)
    bpy.context.scene.collection.objects.link(ob)
    active(ob)
    bpy.ops.object.convert(target="MESH")
    it.add(bpy.context.active_object, stuff="rubber")
    # housing over the brow, round knobs at the temples
    for lift, z0, z1, wide, stuff, low in ((.010, .066, .116, 86, "shell", True),):
        ho = _band(c, ax, e + z0, e + z1, wide, lift, 40, 10)
        apply(ho, "SOLIDIFY", thickness=lift + .003, offset=-1)
        apply(ho, "BEVEL", width=.004, segments=2, limit_method="ANGLE", angle_limit=.9)
        hl = _band(c, ax, e + z0, e + z1, wide, lift, 12, 3)
        apply(hl, "SOLIDIFY", thickness=lift + .003, offset=-1)
        it.add(ho, hl, "head", stuff)
    for s in (1, -1):
        p = sk.ray((s * .4, c[1] - .020, e + .060), (-s, 0, 0))
        it.add(rod(p - Vector((s * .004, 0, 0)), p + Vector((s * .013, 0, 0)), .020, 24, bevel=.004), rod(p - Vector((s * .004, 0, 0)), p + Vector((s * .013, 0, 0)), .020, 10), "head", "rubber")
        q = sk.ray((s * .4, c[1] - .045, e - .035), (-s, 0, 0))
        if q:
            it.add(put(brick((.026, .010, .042), .003, 2), q + Vector((s * .004, 0, 0)), (s, -.3, 0)), stuff="metal")
    return it


def _band(c, ax, z0, z1, wide, lift, nu, nv):
    """A strip of the helmet's own shape, lifted off it: az -wide..wide, from z0 to z1 in front (it narrows to the sides)."""
    V, F = [], []
    for j in range(nv + 1):
        for i in range(nu + 1):
            a = np.radians(-wide + 2 * wide * i / nu)
            k = abs(-1 + 2 * i / nu) ** 2.2
            mid, half = (z0 + z1) / 2, (z1 - z0) / 2 * (1 - .55 * k)
            z = mid + (-1 + 2 * j / nv) * half
            el = np.arcsin(np.clip((z - c[2]) / (ax[2] + lift), -.97, .97))
            r = np.cos(el)
            V.append((c[0] + np.sin(a) * r * (ax[0] + lift) * (1 + .03 * np.sin(2 * el)), c[1] - np.cos(a) * r * (ax[1] + lift), z))
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            F.append((a, a + 1, a + nu + 2, a + nu + 1))
    return kit.fix(obj("band", V, F))


def visor(h):
    """Dark glass from the brow to the mask; a mesh and a material of its own in the game, for its shine."""
    it = Item("Visor")
    e = h.joint("l-eye")[2]
    c, ax = (0, -.006, e + .030), (.1210, .1450, .1330)

    def make(nu, nv):
        V, F = [], []
        for j in range(nv + 1):
            for i in range(nu + 1):
                u = -1 + 2 * i / nu
                a = np.radians(76 * u)
                low = e - .038 + .040 * abs(u) ** 3 + .022 * np.exp(-(u / .16) ** 2)        # room for the mask's nose
                z = low + (e + .078 - low) * j / nv
                el = np.arcsin(np.clip((max(z, e - .028) - c[2]) / (ax[2] + .006), -.97, .97))
                r = np.cos(el)
                V.append((np.sin(a) * r * (ax[0] + .0045), c[1] - np.cos(a) * r * (ax[1] + .0045), z))
        for j in range(nv):
            for i in range(nu):
                a = j * (nu + 1) + i
                F.append((a, a + 1, a + nu + 2, a + nu + 1))
        o = kit.fix(obj("visor", V, F))
        return apply(o, "SOLIDIFY", thickness=.003, offset=-1)
    it.add(make(48, 20), make(18, 6), "head", "lens")
    return it


def mask(h):
    """The rubber cup over nose and mouth in its hard shell, its two straps, the valve and the ribbed hose to the harness."""
    it = Item("Mask")
    e = h.joint("l-eye")[2]
    mouth = Vector((0, -.112, e - .055))
    o = brick((.092, .082, .120), .034, 4)
    apply(o, "SUBSURF", levels=1)
    for q in o.data.vertices:                              # narrow over the nose, full at the chin
        k = np.clip((q.co.z + .060) / .120, 0, 1)
        q.co.x *= 1.08 - .50 * k ** 1.5
        q.co.y += .030 * k ** 1.4 - .010 * (1 - k)
    lo = kit.copy(o, "mask_low")
    m = Matrix.Translation(mouth)
    o.data.transform(m)
    lo.data.transform(m)
    apply(lo, "TRIANGULATE")
    apply(lo, "DECIMATE", ratio=230 / kit.tris(lo))
    it.add(o, lo, "head", "mask")
    sk = Skin(o)
    for s in (1, -1):
        p = sk.ray(mouth + Vector((s * .2, -.012, -.012)), (-s, 0, 0))
        it.add(rod(p - Vector((s * .004, 0, 0)), p + Vector((s * .008, 0, 0)), .014, 20, bevel=.003), stuff="rubber")
        a, b = mouth + Vector((s * .040, .004, .004)), Vector((s * .108, -.052, e - .030))
        st = obj("bayonet", [a + Vector((0, 0, .008)), a - Vector((0, 0, .008)), b - Vector((0, 0, .008)), b + Vector((0, 0, .008))], [(0, 1, 2, 3)])
        sl = kit.copy(st, "strap_low")
        for q, t in ((st, .004), (sl, .004)):
            apply(q, "SOLIDIFY", thickness=t, offset=0)
        it.add(st, sl, "head", "webbing")
    front = sk.ray(mouth + Vector((0, -.3, -.018)), (0, 1, 0))
    under = sk.ray(mouth + Vector((0, -.018, -.3)), (0, 0, 1))
    it.add(rod(under + Vector((0, 0, .008)), under - Vector((0, 0, .014)), .0165, 20, bevel=.003), stuff="rubber")
    it.add(rod(front + Vector((0, .006, 0)), front + Vector((0, -.012, 0)), .020, 24, bevel=.004), rod(front + Vector((0, .006, 0)), front + Vector((0, -.012, 0)), .020, 10), "head", "rubber")
    # the hose: a curve given a round section, its ribs by displacing every second ring
    P = [under + Vector((0, 0, .006)), under + Vector((0, -.006, -.050)), Vector((.030, -.175, e - .215)), Vector((.070, -.185, e - .300)), Vector((.092, -.160, e - .345))]
    for name, rings, seg, rib in (("hose", 90, 14, .0022), ("hose_low", 12, 7, 0)):
        V, F = [], []
        line = [_bez(P, k / rings) for k in range(rings + 1)]
        for k, p in enumerate(line):
            t = (line[min(k + 1, rings)] - line[max(k - 1, 0)]).normalized()
            u = t.cross(Vector((1, 0, 0))).normalized()
            w = t.cross(u)
            r = .0135 + (rib if k % 2 else -rib * .4)
            V += [p + (u * np.cos(2 * np.pi * i / seg) + w * np.sin(2 * np.pi * i / seg)) * r for i in range(seg)]
        F = [(k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i) for k in range(rings) for i in range(seg)]
        o = kit.fix(obj(name, V, F))
        if name == "hose":
            it.add(o, stuff="rubber")
        else:
            o["bone"] = ""
            o["hose"] = 1
            it.low.append(o)
    return it


def _bez(P, t):
    Q = list(P)
    while len(Q) > 1:
        Q = [a.lerp(b, t) for a, b in zip(Q, Q[1:])]
    return Q[0]


def make(man, suit_ob):
    return [cloth(man, suit_ob), gear(man, suit_ob), gloves(man), helmet(man), visor(man), mask(man),
            kit.head(human.Human(dict(human.YOUNG, **{"chin/chin-prominent-incr": 0.3})), "HeadA", (0.80, 0.60, 0.48), (0.25, 0.17, 0.10), 0.2, 420)]
