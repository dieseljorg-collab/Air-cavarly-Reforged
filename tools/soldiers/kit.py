"""What the soldiers wear and carry, made with Blender's modifiers and edit tools on the man of human.py and the clothes of
garments.py. Every item has a fine version (many objects with stuffs) and a light one, onto which the fine one is baked."""
import bpy                         # before bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import human
import stuffs
from garments import active, apply, body, cut, extend, obj, rim

MID = -0.005                       # the trunk's axis lies at this y


class Item:
    def __init__(self, name):
        self.name, self.high, self.low = name, [], []

    def add(self, high, low=None, bone=None, stuff=None):
        """bone: rigid on this bone; otherwise the light version follows the skin under it."""
        for o in high if isinstance(high, (list, tuple)) else [high]:
            if stuff:
                paint(o, stuff)
            self.high.append(o)
        for o in low if isinstance(low, (list, tuple)) else [low] if low else []:
            o["bone"] = bone or ""
            self.low.append(o)


def paint(o, stuff):
    o.data.materials.clear()
    o.data.materials.append(stuffs.get(stuff))
    for p in o.data.polygons:
        p.use_smooth = True
    if stuff != "skin" and len(o.data.polygons) < 12000:
        o.data.set_sharp_from_angle(angle=0.75)
    return o


def copy(o, name):
    c = o.copy()
    c.data = o.data.copy()
    c.name = name
    bpy.context.scene.collection.objects.link(c)
    return c


def join(obs, name):
    active(obs[0])
    for o in obs:
        o.select_set(True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    return o


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def light(o, name, n, smooth=4):
    """The light version of something soft: a smoothed copy, decimated to n triangles."""
    c = copy(o, name)
    if smooth:
        apply(c, "SMOOTH", iterations=smooth, factor=0.5)
    apply(c, "TRIANGULATE")
    apply(c, "DECIMATE", ratio=min(1.0, n / max(1, tris(c))))
    return c


def drop_faces(o, test):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if test(f.calc_center_median(), f.normal)], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    return o


class Skin:
    """Something to lay things on."""

    def __init__(self, *obs):
        v, f = [], []
        for o in obs:
            n = len(v)
            v += [o.matrix_world @ q.co for q in o.data.vertices]
            f += [[i + n for i in p.vertices] for p in o.data.polygons]
        self.tree = BVHTree.FromPolygons(v, f)

    def ray(self, at, way):
        hit = self.tree.ray_cast(Vector(at), Vector(way).normalized())
        return hit[0]

    def front(self, x, z, back=False):
        """The same straight ahead (or behind) at x."""
        y = 1 if back else -1
        p = self.ray((x, 0.45 * y, z), (0, -y, 0)) or Vector((x, 0.12 * y, z))
        return p, Vector((x * 2.0, y * 0.25 + 0.0, 0)).normalized()

    def round(self, az, z, r=0.27):
        """(point, outward) at azimuth az (0 front, 90 his left, 180 back) and height z."""
        a = np.radians(az)
        out = Vector((np.sin(a), -np.cos(a), 0))
        p = self.ray(Vector((0, MID, z)) + out * r, -out)
        return (p if p else Vector((0, MID, z)) + out * 0.17), out


def patch(skin, az, z, w, h, thick, stuff, nu=7, nv=7, off=0.0, out=None, at=None, puff=0.0, up=(0, 0, 1)):
    """A piece of cloth sewn on: a grid laid on what is there, given thickness, its edges rounded."""
    if out is None:
        p, out = skin.round(az, z)
    else:
        p, out = Vector(at), Vector(out).normalized()
    upv = Vector(up)
    side = upv.cross(out).normalized()
    upv = out.cross(side).normalized()
    v, f, last = [], [], 0.0
    for j in range(nv):
        for i in range(nu):
            a, b = i / (nu - 1) - 0.5, j / (nv - 1) - 0.5
            q = p + side * (a * w) + upv * (b * h)
            hit = skin.ray(q + out * 0.25, -out)
            d = (hit - q).dot(out) if hit else last
            d = max(-0.05, min(0.05, d))
            last = d
            v.append(q + out * (d + off + puff * (1 - (2 * a) ** 4) * (1 - (2 * b) ** 4)))
    for j in range(nv - 1):
        for i in range(nu - 1):
            k = j * nu + i
            f.append((k, k + 1, k + nu + 1, k + nu))
    o = obj("patch", v, f)
    apply(o, "SMOOTH", iterations=3, factor=0.5)
    apply(o, "SOLIDIFY", thickness=thick + 0.004, offset=(thick - 0.004) / (thick + 0.004))
    apply(o, "BEVEL", width=min(0.003, thick * 0.4), segments=2, limit_method="ANGLE", angle_limit=0.9)
    fix(o)
    return paint(o, stuff)


def fix(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    return o


def strap(skin, pts, w, thick, stuff, n=40, off=0.001):
    """Webbing along a way given as [(point, outward)], pulled onto what is there."""
    P = [Vector(p) for p, _ in pts]
    O = [Vector(o).normalized() for _, o in pts]
    v, f = [], []
    seg = np.linspace(0, len(P) - 1, n)
    line = []
    for t in seg:
        i = min(int(t), len(P) - 2)
        k = t - i
        line.append((P[i].lerp(P[i + 1], k), O[i].lerp(O[i + 1], k).normalized()))
    for i, (p, o) in enumerate(line):
        d = (line[min(i + 1, n - 1)][0] - line[max(i - 1, 0)][0]).normalized()
        s = o.cross(d).normalized()
        hit = skin.ray(p + o * 0.15, -o)
        if hit and (hit - p).length < 0.12:
            p = hit
        v += [p + o * off - s * w / 2, p + o * off * 1.5, p + o * off + s * w / 2]
    for i in range(n - 1):
        for k in range(2):
            a = i * 3 + k
            f.append((a, a + 1, a + 4, a + 3))
    o = obj("strap", v, f)
    apply(o, "SMOOTH", iterations=2, factor=0.4)
    apply(o, "SOLIDIFY", thickness=thick + 0.003, offset=(thick - 0.003) / (thick + 0.003))
    fix(o)
    return paint(o, stuff)


def brick(size, bevel, seg=3, puff=0.0, cuts=0):
    """A box with rounded edges, its middle on the origin."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for q in bm.verts:
        q.co = Vector((q.co.x * size[0], q.co.y * size[1], q.co.z * size[2]))
    me = bpy.data.meshes.new("brick")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("brick", me)
    bpy.context.scene.collection.objects.link(o)
    apply(o, "BEVEL", width=bevel, segments=seg, limit_method="NONE")
    if puff:
        apply(o, "SUBSURF", levels=2, subdivision_type="SIMPLE")
        for q in o.data.vertices:
            a, b = 2 * q.co.x / size[0], 2 * q.co.z / size[2]
            q.co.y += np.sign(q.co.y) * puff * max(0, 1 - a * a) * max(0, 1 - b * b)
    return o


def put(o, p, out, up=(0, 0, 1)):
    """Turns it so that its front (-y) looks along `out`, and moves it to p."""
    out = Vector(out).normalized()
    upv = Vector(up)
    side = upv.cross(out).normalized()
    upv = out.cross(side)
    m = Matrix((side, -out, upv)).transposed().to_4x4()
    m.translation = Vector(p)
    o.data.transform(m)
    o.data.update()
    return o


def pouch(item, skin, az, top, size, stuff, bone="hips", flap=0.42, tabs=1, lean=0.0, inset=0.006, puff=0.004, r=0.010):
    """A pouch on the belt: its bag, flap and closing tab; the light version is a plain rounded box."""
    w, d, h = size
    p, out = skin.round(az, top - h / 2)
    q, _ = skin.round(az, top - 0.01)
    mid = Vector((0, MID, q.z))
    far = max([(h[0] - mid).length for h in [skin.tree.ray_cast(mid + Vector((0, 0, dz)) + out * 0.27, -out) for dz in (0, -0.02, -0.035)] if h[0]] or [0.17])
    c = Vector((0, MID, top - h / 2)) + out * (far + d / 2 - inset)
    up = Vector((0, 0, 1)) + out * lean
    high = [paint(put(brick(size, r, 3, puff), c, out, up), stuff)]
    if flap:
        o = brick((w + 0.004, d * 0.5 + 0.004, h * flap), 0.004, 2, puff)
        o.data.transform(Matrix.Translation((0, -d * 0.25 - 0.003, h * (0.5 - flap / 2) + 0.003)))
        high.append(paint(put(o, c, out, up), stuff))
        for t in range(tabs):
            x = (t - (tabs - 1) / 2) * w * 0.5
            o = brick((0.020, 0.007, h * 0.26), 0.002, 2)
            o.data.transform(Matrix.Translation((x, -d / 2 - 0.005 - puff, h * (0.5 - flap))))
            high.append(paint(put(o, c, out, up), "canvas_dark" if stuff != "canvas_dark" else "leather"))
    low = put(brick((w + 0.003, d + puff * 1.5 + 0.004, h + 0.003), r, 1), c, out, up)
    drop_faces(low, lambda m, n, o=out: n.dot(-o) > 0.9)
    item.add(high, low, bone)
    return c, out


def ring(at, axis, r, thick, seg=32):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, major_segments=seg, minor_segments=8, location=(0, 0, 0))
    o = bpy.context.active_object
    o.data.transform(Vector(axis).to_track_quat("Z", "Y").to_matrix().to_4x4())
    o.data.transform(Matrix.Translation(Vector(at)))
    return o


def rod(a, b, r, seg=20, r2=None, bevel=0.0, bseg=2):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length, location=(0, 0, 0))
    o = bpy.context.active_object
    if bevel:
        apply(o, "BEVEL", width=bevel, segments=bseg, limit_method="ANGLE", angle_limit=0.9)
    o.data.transform((b - a).to_track_quat("Z", "Y").to_matrix().to_4x4())
    o.data.transform(Matrix.Translation((a + b) / 2))
    return o


# --- the man ------------------------------------------------------------------------------------------------

def _skin_colours(h, o, src, tone, brows, stubble, shaved):
    """Paints skin, lips, eyes, brows and hair on the fine head, in Blender's vertex colours."""
    v = np.array([q.co for q in o.data.vertices])
    base = np.array(stuffs.lin(tone))
    c = np.tile(base, (len(v), 1))
    rnd = np.random.default_rng(3)
    spots = rnd.normal(size=(7, 3)) * 60
    n = sum(np.sin(v @ s + i) for i, s in enumerate(spots)) / 4
    c *= (1 + 0.04 * n)[:, None]
    L, R = h.joint("l-eye"), h.joint("r-eye")
    mouth = np.array((0, 0, 0.0))
    lips = h.v[src["lips"]]
    mouth = lips.mean(0)

    def near(p, r):
        return np.exp(-(((v - p) / r) ** 2).sum(1))
    nose = np.array((0, v[np.abs(v[:, 0]) < 0.01][:, 1].min(), L[2] - 0.042))
    for p, r, k in ((nose, (0.018, 0.025, 0.014), 0.5), ((0.042, -0.095, L[2] - 0.040), (0.022, 0.03, 0.02), 0.45), ((-0.042, -0.095, L[2] - 0.040), (0.022, 0.03, 0.02), 0.45),
                    ((0.088, 0.0, L[2] - 0.02), (0.012, 0.03, 0.04), 0.5), ((-0.088, 0.0, L[2] - 0.02), (0.012, 0.03, 0.04), 0.5)):
        c *= 1 - (near(np.array(p), np.array(r)) * k)[:, None] * np.array((0.02, 0.24, 0.26))
    for e in (L, R):                                  # the sockets
        c *= 1 - 0.28 * near(e + (0, -0.02, 0.008), np.array((0.020, 0.03, 0.012)))[:, None]
    beard = np.clip((L[2] - 0.045 - v[:, 2]) / 0.02, 0, 1) * np.clip((v[:, 2] - (L[2] - 0.15)) / 0.02, 0, 1) * np.clip((0.0 - v[:, 1]) / 0.03, 0, 1)
    c *= 1 - (beard * stubble)[:, None] * np.array((0.42, 0.36, 0.30))
    w = src["lipmask"]
    c = c * (1 - w[:, None]) + w[:, None] * c * np.array((0.80, 0.56, 0.55))
    hair = np.array(stuffs.lin(brows))
    for e, s in ((L, 1), (R, -1)):
        x = (v[:, 0] - e[0]) * s
        mid = e[2] + 0.0195 + 0.05 * np.clip(x, -0.03, 0.006) - 0.30 * np.clip(x - 0.008, 0, 1)
        k = np.clip(1.4 - np.abs(v[:, 2] - mid) / (0.0042 - 0.06 * np.clip(x, -0.005, 0.03)), 0, 1) * (np.abs(x + 0.002) < 0.021) * (v[:, 1] < -0.06)
        c = c * (1 - 0.85 * k[:, None]) + hair * 0.85 * k[:, None]
    line = L[2] + 0.055 - 0.9 * np.clip(v[:, 1] + 0.055, 0, 0.055) - 1.3 * np.clip(v[:, 1] + 0.0, 0, 0.05)
    k = np.clip((v[:, 2] - line) / 0.006, 0, 1) * (v[:, 2] > L[2] - 0.065) * np.clip((np.abs(v[:, 0]) < 0.0815).astype(float) + (v[:, 1] > 0.045), 0, 1) * shaved
    c = c * (1 - 0.8 * k[:, None]) + hair * 0.8 * k[:, None]
    for e in (L, R):                                  # the eyeballs
        ball = src["eye"] & (np.abs(v[:, 0] - e[0]) < 0.02)
        d = np.hypot(v[:, 0] - e[0], v[:, 2] - e[2])
        c[ball] = (0.40, 0.37, 0.34)
        c[ball & (d < 0.0070)] = (0.055, 0.045, 0.03)
        c[ball & (d < 0.0030)] = (0.01, 0.01, 0.01)
    a = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.hstack([np.clip(c, 0, 1), np.ones((len(c), 1))]).astype(np.float32).ravel())


def _part(h, name, test, eyes=False):
    """Faces of the man himself by a test on their middles; returns the object and the vertex numbers."""
    groups = {"body"}
    keep = np.zeros(len(h.v), bool)
    keep[h.index["body"]] = True
    if eyes:
        keep[h.index["helper-l-eye"]] = keep[h.index["helper-r-eye"]] = True
    faces = [f for _, f in h.faces if keep[f[0]] and test(h.v[f].mean(0))]
    used = np.unique(np.concatenate(faces))
    back = {int(a): i for i, a in enumerate(used)}
    return obj(name, h.v[used], [[back[i] for i in f] for f in faces]), used


def head(h, name, tone, brows, stubble=0.5, n=820, seen_top=0.065):
    it = Item(name)
    eye = h.joint("l-eye")
    cutz = eye[2] - 0.20
    o, used = _part(h, name, lambda c: c[2] > cutz and abs(c[0]) < 0.12 and c[2] > cutz + 0.35 * max(0, -c[1] - 0.02) * 0, True)
    isin = lambda g: np.isin(used, h.index[g])
    g = o.vertex_groups.new(name="eye")
    g.add([int(i) for i in np.nonzero(isin("helper-l-eye") | isin("helper-r-eye"))[0]], 1.0, "REPLACE")
    # the lips by MakeHuman's own mask, read through its UVs
    img = bpy.data.images.load(human.DATA + "/textures/mpfb_lips.jpg")
    px = np.array(img.pixels[:], np.float32).reshape(img.size[1], img.size[0], 4)[..., 0]
    uv = np.zeros((len(h.v), 2))
    for (_, f), t in zip(h.faces, h.fuv):
        uv[f] = h.uv[t]
    q = np.clip((uv[used] * (img.size[0], img.size[1])).astype(int), 0, img.size[0] - 1)
    lip = px[q[:, 1], q[:, 0]] * isin("body")
    gl = o.vertex_groups.new(name="lip")
    for i in np.nonzero(lip > 0.02)[0]:
        gl.add([int(i)], float(lip[i]), "REPLACE")
    low = copy(o, name + "_low")
    apply(o, "SUBSURF", levels=2)

    def grp(ob, k):
        out = np.zeros(len(ob.data.vertices))
        i = ob.vertex_groups[k].index
        for q in ob.data.vertices:
            for e in q.groups:
                if e.group == i:
                    out[q.index] = e.weight
        return out
    _skin_colours(h, o, {"lips": used[lip > 0.5], "lipmask": grp(o, "lip"), "eye": grp(o, "eye") > 0.5}, tone, brows, stubble, 1.0)
    paint(o, "skin")
    # the light one: nobody sees the top under the helmet; more triangles stay in the face
    drop_faces(low, lambda c, nn: c.z > eye[2] + seen_top or (c - Vector((0, -0.03, eye[2] - 0.05))).length < 0.045)
    bm = bmesh.new()                                  # the way into the mouth gets a back wall
    bm.from_mesh(low.data)
    rim = [e for e in bm.edges if e.is_boundary and all((q.co - Vector((0, -0.03, eye[2] - 0.05))).length < 0.065 for q in e.verts)]
    bmesh.ops.holes_fill(bm, edges=rim, sides=0)
    bm.to_mesh(low.data)
    bm.free()
    g = low.vertex_groups.new(name="face")
    for q in low.data.vertices:
        face = np.clip((-q.co.y - 0.02) / 0.05, 0, 1) * (q.co.z > eye[2] - 0.13)
        g.add([q.index], 1.0 - 0.85 * float(face), "REPLACE")
    apply(low, "TRIANGULATE")
    apply(low, "DECIMATE", ratio=min(1, n / tris(low)), vertex_group="face", vertex_group_factor=1.0)
    low.vertex_groups.clear()
    it.add(o, low)
    return it


def hands(h, name, tone, n=420):
    it = Item(name)
    for sx in (1, -1):
        w = human.spread(np.array((0.27 * sx, 0, 0.89)), sx)
        e = human.spread(np.array((0.25 * sx, 0.05, 1.15)), sx)
        d = (w - e) / np.linalg.norm(w - e)
        o, used = _part(h, name, lambda c: c[0] * sx > 0.35 and (c - w) @ d > -0.035)
        low = light(o, name + "_low", n, 0)
        apply(o, "SUBSURF", levels=1)
        v = np.array([q.co for q in o.data.vertices])
        c = np.tile(stuffs.lin(tone), (len(v), 1))
        k = np.clip(((v - w) @ d - 0.09) / 0.05, 0, 1)
        c = c * (1 - k[:, None] * np.array((0.08, 0.22, 0.22)))
        a = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        a.data.foreach_set("color", np.hstack([c, np.ones((len(c), 1))]).astype(np.float32).ravel())
        it.add(o, low, stuff="skin")
    return it


def boots(item, h, top, loose, laces, n=300):
    """From his own feet: offset, remeshed so that the toes vanish, with sole and heel."""
    for sx in (1, -1):
        o, _ = _part(h, "boot", lambda c: c[2] < top + 0.02 and c[0] * sx > 0)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        cut(bm, (0, 0, top), (0, 0, 1))
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
        bm.to_mesh(o.data)
        bm.free()
        apply(o, "DISPLACE", strength=0.010, mid_level=0.0)
        apply(o, "REMESH", mode="VOXEL", voxel_size=0.007)
        apply(o, "SMOOTH", iterations=10, factor=0.5)
        for q in o.data.vertices:
            k = np.clip((q.co.z - 0.12) / (top - 0.12), 0, 1)
            c = Vector((0.11 * sx, 0.0, q.co.z))
            q.co = c + (q.co - c) * (1 + loose * k)
            if q.co.z < 0.07:                         # a toe cap's height
                q.co.z += 0.010 * np.clip((-q.co.y - 0.06) / 0.08, 0, 1) * np.clip(q.co.z / 0.04, 0, 1)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        cut(bm, (0, 0, 0.022), (0, 0, -1))
        bm.to_mesh(o.data)
        bm.free()
        # sole: the outline of the cut, drawn down
        s = copy(o, "sole")
        bm = bmesh.new()
        bm.from_mesh(s.data)
        cut(bm, (0, 0, 0.0235), (0, 0, 1))
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
        bm.to_mesh(s.data)
        bm.free()
        lo = copy(o, "boot_low")
        bm = bmesh.new()
        bm.from_mesh(s.data)
        pts = [q.co.copy() for q in bm.verts]
        bm.free()
        mid = sum(pts, Vector()) / len(pts)
        ang = np.linspace(0, 2 * np.pi, 48, endpoint=False)
        hull = []
        P = np.array([(q.x - mid.x, q.y - mid.y) for q in pts])
        for a in ang:
            u = np.array((np.cos(a), np.sin(a)))
            hull.append(mid.xy + Vector(u) * float((P @ u).max() * 0.0 + np.max([0.02] + [np.linalg.norm(x) for x in P if x @ u > 0.985 * np.linalg.norm(x)])))
        V = [(p.x + (p.x - mid.x) * 0.06, p.y + (p.y - mid.y) * 0.02, z) for z in (0.0, 0.026) for p in hull]
        k = len(hull)
        F = [[i, (i + 1) % k, k + (i + 1) % k, k + i] for i in range(k)] + [list(range(k))[::-1], list(range(k, 2 * k))]
        bpy.data.objects.remove(s)
        s = fix(obj("sole", V, F))
        apply(s, "BEVEL", width=0.003, segments=2, limit_method="ANGLE", angle_limit=0.9)
        high = [paint(o, "boot"), paint(s, "sole")]
        if laces:
            sk = Skin(o)
            for i in range(9):
                z = 0.095 + i * (top - 0.115) / 9
                p = sk.ray((0.11 * sx, -0.5, z), (0, 1, 0))
                if p is None:
                    continue
                a, b = p + Vector((-0.020, 0.004, 0)), p + Vector((0.020, 0.004, 0.012 * (-1) ** i))
                high.append(paint(rod(a, b, 0.0032, 8), "black"))
        # light: boot and sole as one shape
        lo2 = copy(s, "sole_low")
        apply(lo2, "DECIMATE", ratio=0.16)
        apply(lo, "TRIANGULATE")
        apply(lo, "DECIMATE", ratio=n / tris(lo))
        item.add(high, [lo, lo2])


# --- headgear --------------------------------------------------------------------------------------------------

def _dome(centre, axes, rim_at, flare=None, nu=64, nv=22, name="dome"):
    """A UV sphere's upper part, its lowest ring on the helmet's rim line."""
    V, F = [], []
    c = Vector(centre)
    for j in range(nv + 1):
        k = j / nv
        for i in range(nu):
            a = 2 * np.pi * i / nu
            x, y = np.sin(a), -np.cos(a)
            low = np.arcsin(np.clip((rim_at(a) - c.z) / axes[2], -0.95, 0.95))
            e = low + (np.pi / 2 - low) * k ** 0.92
            r = max(0.0, np.cos(e))
            p = Vector((x * r * axes[0], y * r * axes[1], np.sin(e) * axes[2]))
            # not quite an egg: fuller at the sides
            p.x *= 1 + 0.03 * np.sin(2 * e)
            if flare:
                f = flare(a, k)
                p += Vector((x, y, 0)) * f
            V.append(c + p)
    for j in range(nv):
        for i in range(nu):
            a, b = j * nu + i, j * nu + (i + 1) % nu
            F.append((a, b, b + nu, a + nu))
    o = obj(name, V, F)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    return o


def _bump(a, mid, wide):
    d = (np.degrees(a) - mid + 180) % 360 - 180
    return float(np.exp(-(d / wide) ** 2))


def _low_dome(make, thick):
    o = make(26, 6)
    apply(o, "SOLIDIFY", thickness=thick, offset=-1, use_rim_only=False)
    bm = bmesh.new()
    bm.from_mesh(o.data)                      # inside only the band that can be seen from below stays
    bm.normal_update()
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    return o


def chin_strap(h, x, y, z, stuff, w=0.014, drop=0.016):
    """From the helmet's sides down round the chin."""
    eye = h.joint("l-eye")
    sk = Skin(_strapman(h))
    chin = (0, -0.5, eye[2] - 0.098)
    pts = []
    for s in (-1, 1):
        side = [((s * x, y, z), (s, 0, 0)), ((s * 0.070, -0.030, eye[2] - 0.060), (s, -0.25, 0)), ((s * 0.045, -0.070, eye[2] - 0.098), (s * 0.8, -0.8, -0.35)),
                ((s * 0.018, -0.100, eye[2] - 0.112), (s * 0.3, -1.0, -0.5))]
        pts += side if s < 0 else side[::-1]
    return strap(sk, pts, w, 0.002, stuff, 44, 0.001)


_man = {}


def _strapman(h):
    if id(h) not in _man:
        _man[id(h)], _ = _part(h, "strapman", lambda c: c[2] > 1.4)
        _man[id(h)].hide_render = True
    return _man[id(h)]


def pasgt(h, name="PASGT"):
    """The Kevlar helmet in its woodland cover, with the band and its two cat eyes."""
    it = Item(name)
    e = h.joint("l-eye")[2]
    c, ax = (0, -0.008, e + 0.022), (0.1250, 0.1460, 0.1260)

    def rim_at(a):
        return e + 0.030 - 0.068 * _bump(a, 90, 42) - 0.068 * _bump(a, 270, 42) - 0.066 * _bump(a, 180, 62) + 0.012 * 0

    def flare(a, k):
        t = max(0, 1 - k / 0.32) ** 2
        return t * (0.006 + 0.010 * _bump(a, 90, 50) + 0.010 * _bump(a, 270, 50) + 0.006 * _bump(a, 180, 50) + 0.012 * _bump(a, 0, 40))

    def make(nu, nv):
        return _dome(c, ax, rim_at, flare, nu, nv)
    o = make(72, 26)
    apply(o, "SOLIDIFY", thickness=0.009, offset=-1)
    apply(o, "SUBSURF", levels=1)
    it.add(o, _low_dome(make, 0.009), "head", "camo")
    sk = Skin(o)
    band = []
    for a in np.linspace(0, 360, 60):
        r = np.radians(a)
        out = Vector((np.sin(r), -np.cos(r), 0.15))
        q = Vector((c[0], c[1], e + 0.050 - 0.012 * _bump(r, 180, 80)))
        hit = sk.ray(q + out.normalized() * 0.3, -out)
        band.append((hit or q, out))
    it.add(strap(sk, band, 0.020, 0.0016, "canvas_dark", 120))
    for s in (-1, 1):
        q = sk.ray((s * 0.022, 0.4, e + 0.040), (0, -1, 0))
        it.add(put(brick((0.016, 0.003, 0.010), 0.001, 1), q + Vector((0, 0.003, 0)), (0, 1, 0)), stuff="white")
    st = chin_strap(h, 0.100, -0.005, e - 0.010, "nylon", 0.018)
    it.add(st, light(st, "strap_low", 90, 0), "head")
    return it


def ssh68(h, name="SSh68"):
    """The steel helmet of 1968: bare olive steel, its little brim all round."""
    it = Item(name)
    e = h.joint("l-eye")[2]
    c, ax = (0, -0.006, e + 0.030), (0.1200, 0.1470, 0.1270)

    def rim_at(a):
        return e + 0.036 - 0.026 * _bump(a, 90, 50) - 0.026 * _bump(a, 270, 50) - 0.040 * _bump(a, 180, 60)

    def flare(a, k):
        t = max(0, 1 - k / 0.20) ** 2
        return t * (0.014 + 0.010 * _bump(a, 0, 45) + 0.004 * _bump(a, 180, 60))

    def make(nu, nv):
        return _dome(c, ax, rim_at, flare, nu, nv)
    o = make(72, 26)
    apply(o, "SOLIDIFY", thickness=0.004, offset=-1)
    apply(o, "SUBSURF", levels=1)
    it.add(o, _low_dome(make, 0.006), "head", "steel")
    sk = Skin(o)
    for a in (62, 180, 298):                  # the liner's rivets
        r = np.radians(a)
        out = Vector((np.sin(r), -np.cos(r), 0))
        q = sk.ray(Vector((c[0], c[1], e + 0.052)) + out * 0.3, -out)
        if q:
            it.add(rod(q - out * 0.002, q + out * 0.0022, 0.005, 12, 0.0035), stuff="steel")
    st = chin_strap(h, 0.096, -0.005, e + 0.015, "leather", 0.014)
    it.add(st, light(st, "strap_low", 90, 0), "head")
    return it


def soft_hat(h, name, kind):
    """boonie: the woodland hot weather hat. cap: the Soviet field cap with its peak and star."""
    it = Item(name)
    e = h.joint("l-eye")[2]
    c = Vector((0, -0.012, 0))
    hi = e + (0.122 if kind == "boonie" else 0.118)
    lo = e + 0.040
    stuff = "camo" if kind == "boonie" else "khaki_cap"

    def make(nu):
        V, F = [], []
        prof = [(1.00, lo), (1.02, lo + (hi - lo) * 0.45), (1.00, hi - 0.014), (0.93, hi - 0.003), (0.60, hi + 0.002), (0.0, hi + 0.002)]
        if kind == "cap":
            prof = [(1.00, lo - 0.004), (1.02, lo + (hi - lo) * 0.5), (0.99, hi - 0.010), (0.92, hi - 0.001), (0.55, hi + 0.001), (0.0, hi)]
        for r, z in prof:
            for i in range(nu):
                a = 2 * np.pi * i / nu
                dz = -0.010 * np.cos(a) * 0 + (0.006 * np.cos(a) if z > lo + 0.02 else 0) * (1 if kind == "cap" else -0.3)
                V.append((c.x + np.sin(a) * r * 0.0905, c.y - np.cos(a) * r * 0.1135, z + dz))
        for j in range(len(prof) - 1):
            for i in range(nu):
                a, b = j * nu + i, j * nu + (i + 1) % nu
                F.append((a, b, b + nu, a + nu))
        n = len(V)
        if kind == "boonie":
            for j, (r, dz) in enumerate(((1.0, 0), (1.28, -0.006), (1.56, -0.016))):
                for i in range(nu):
                    a = 2 * np.pi * i / nu
                    wob = 0.010 * np.sin(2 * a + 0.5) + 0.005 * np.sin(5 * a)
                    V.append((c.x + np.sin(a) * (r * 0.0905 + 0), c.y - np.cos(a) * (0.1135 + (r - 1) * 0.0905), lo + 0.004 + dz + wob * (r - 1) * 1.6))
            for j in range(2):
                for i in range(nu):
                    a, b = n + j * nu + i, n + j * nu + (i + 1) % nu
                    F.append((a, a + nu, b + nu, b))
        o = obj("hat", V, F)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(o.data)
        bm.free()
        return o

    def peak(nu):
        V, F = [], []
        for j, t in enumerate((0.0, 0.5, 1.0)):
            for i in range(nu):
                a = np.radians(-62 + 124 * i / (nu - 1))
                out = 0.058 * t * np.cos(a * 1.35) ** 0.7 if abs(a * 1.35) < np.pi / 2 else 0
                V.append((c.x + np.sin(a) * (0.0905 + out * 0.5), c.y - np.cos(a) * (0.1135) - out, lo + 0.002 - 0.020 * t - 0.010 * t * abs(np.sin(a)) * 1.5))
        for j in range(2):
            for i in range(nu - 1):
                a = j * nu + i
                F.append((a, a + 1, a + nu + 1, a + nu))
        return obj("peak", V, F)
    o, l = make(64), make(18)
    apply(o, "SOLIDIFY", thickness=0.003, offset=0)
    apply(o, "SUBSURF", levels=1)
    apply(l, "SOLIDIFY", thickness=0.004, offset=0) if kind == "boonie" else None
    it.add(o, l, "head", stuff)
    sk = Skin(o)
    if kind == "cap":
        p, q = peak(24), peak(9)
        for x in (p, q):
            apply(x, "SOLIDIFY", thickness=0.004, offset=0)
            fix(x)
        it.add(p, q, "head", stuff)
        at = sk.ray((0, -0.5, lo + 0.036), (0, 1, 0))
        pts = []
        for i in range(10):
            a = np.pi * i / 5
            r = 0.0125 if i % 2 == 0 else 0.0052
            pts.append((np.sin(a) * r, -0.002, np.cos(a) * r))
        st = obj("star", pts + [(0, -0.005, 0)], [(i, (i + 1) % 10, 10) for i in range(10)])
        it.add(put(st, at + Vector((0, -0.002, 0)), (0, -1, 0)), stuff="subdued")
    else:
        pts = []
        for a in np.linspace(0, 360, 50):
            r = np.radians(a)
            out = Vector((np.sin(r), -np.cos(r), 0))
            pts.append((sk.ray(Vector((c.x, c.y, lo + 0.022)) + out * 0.4, -out) or c, out))
        it.add(strap(sk, pts, 0.022, 0.002, "canvas_dark", 90))
    return it


# --- uniforms and webbing ---------------------------------------------------------------------------------------

def collar(skin_body, stuff, z=1.492, high=0.036, gap=0.028):
    """A turned-down collar round the neck, open in front."""
    V, F = [], []
    n = 40
    prof = ((0.000, 0.0), (0.004, high), (0.012, high + 0.002), (0.024, high * 0.35), (0.032, -0.012))
    for r, dz in prof:
        for i in range(n):
            a = np.radians(14 + 332 * i / (n - 1))
            x, y = np.sin(a), -np.cos(a)
            drop = 0.030 * np.clip(-y, 0, 1) ** 2
            point = 0.016 * (r > 0.02) * (np.exp(-((np.degrees(a) - 14) / 12) ** 2) + np.exp(-((np.degrees(a) - 346) / 12) ** 2))
            V.append((x * (0.071 + r), 0.010 + y * (0.074 + r) - 0.012 * (y < 0) * abs(y), z + dz - drop - point))
    for j in range(len(prof) - 1):
        for i in range(n - 1):
            a = j * n + i
            F.append((a, a + 1, a + n + 1, a + n))
    o = fix(obj("collar", V, F))
    lo = copy(o, "collar_low")
    apply(lo, "TRIANGULATE")
    apply(lo, "DECIMATE", ratio=150 / tris(lo))
    apply(lo, "SOLIDIFY", thickness=0.003, offset=0, use_rim_only=True)
    apply(o, "SOLIDIFY", thickness=0.0035, offset=0)
    apply(o, "SUBSURF", levels=1)
    return paint(o, stuff), lo


def arm_patch(it, skin, sx, t, turn, w, h_, thick, stuff, off=0.0):
    """A pocket or badge on the upper arm: t down from shoulder to elbow, turned round the arm."""
    a = Vector(human.spread(np.array((0.20 * sx, 0.02, 1.43)), sx))
    b = Vector(human.spread(np.array((0.25 * sx, 0.05, 1.15)), sx))
    d = (b - a).normalized()
    out = Vector((sx, 0, 0)) - d * d.dot(Vector((sx, 0, 0)))
    out = Matrix.Rotation(np.radians(turn) * -sx, 3, d) @ out.normalized()
    c = a.lerp(b, t)
    p = skin.ray(c + out * 0.3, -out)
    if p:
        it.add(patch(skin, 0, 0, w, h_, thick, stuff, out=out, at=p, up=-d, off=off))


def flap_pocket(it, skin, az, z, w, h_, stuff, thick=0.004, flap=0.05):
    it.add(patch(skin, az, z, w, h_, thick, stuff, puff=0.003))
    it.add(patch(skin, az, z + h_ / 2 - flap / 2 + 0.004, w + 0.006, flap, thick + 0.005, stuff))


def leg_pocket(it, tr, sx, z, w, h_, stuff):
    out = Vector((sx, 0.05, 0))
    for zz, ww, hh, t in ((z, w, h_, 0.008), (z + h_ / 2 - 0.022, w + 0.006, 0.050, 0.013)):
        p = tr.ray((sx * 0.6, 0.005, zz), -out)
        if p:
            it.add(patch(tr, 0, 0, ww, hh, t, stuff, out=out, at=p, puff=0.004))


def fly(it, skin, z0, z1, stuff, buttons=0, w=0.042):
    """The front's covered edge, in short lengths."""
    it.add(patch(skin, 0, (z0 + z1) / 2, w, z1 - z0, 0.003, stuff, 5, 24))
    for i in range(buttons):
        z = z0 + (z1 - z0) * (i + 0.5) / buttons
        p, out = skin.round(0, z)
        it.add(rod(p, p + out * 0.008, 0.007, 14), stuff="button")


def uniform(h, cloth, side):
    """Jacket, trousers and boots. cloth: {piece: simulated object}"""
    us = side == "US"
    it = Item(side + "_Uniform")
    stuff = "camo" if us else "khaki"
    jk, tr = cloth[side + "_Jacket"], cloth[side + "_Trousers"]
    for o in (jk, tr):
        paint(o, stuff)
    sj, st = Skin(jk), Skin(tr)
    lj = light(jk, "jacket_low", 1250)
    lt = light(tr, "trousers_low", 760)
    drop_faces(lt, lambda c, n: c.z > 0.985)
    hem = copy(jk, "hem")                                   # the skirt's inside, for the light shape's edge
    bpy.data.objects.remove(hem)
    it.add(jk, lj)
    it.add(tr, lt)
    co, cl = collar(None, stuff)
    it.add(co, cl)
    for sx in (1, -1):
        leg_pocket(it, st, sx, 0.66, 0.155, 0.19, stuff)
        for z in (0.865,):
            flap_pocket(it, sj, 38 * sx, z, 0.125, 0.10, stuff, 0.005, 0.045)
        if not us:
            flap_pocket(it, sj, 30 * sx, 1.325, 0.115, 0.13, stuff)
            arm_patch(it, sj, sx, 0.52, 0, 0.10, 0.13, 0.006, stuff)
            arm_patch(it, sj, sx, 0.36, 0, 0.105, 0.045, 0.010, stuff)
        else:
            arm_patch(it, sj, sx, 0.80, 25, 0.13, 0.13, 0.003, stuff)
            arm_patch(it, sj, sx, 0.33, 0, 0.055, 0.060, 0.002, "subdued")
    fly(it, sj, 0.81, 1.445 if us else 1.405, stuff, 0 if us else 0)
    nh, nl = len(it.high), len(it.low)
    boots(it, h, 0.285 if us else 0.408, 0.10 if us else 0.30, us)
    fine = [o for o in it.high[nh:] if 0.25 < max(q.co.z for q in o.data.vertices)]
    for cover, legs in ((Skin(tr), fine), (Skin(lt), it.low[nl:])):        # the legs of the boots stay inside the trousers
        for o in legs:
            for q in o.data.vertices:
                if q.co.z < 0.2:
                    continue
                mid = Vector((0.11 if q.co.x > 0 else -0.11, 0.0, q.co.z))
                out = q.co - mid
                hits = [d for d in (cover.tree.ray_cast(mid + Vector((0, 0, dz)), out)[3] for dz in (-0.03, -0.015, 0, 0.02)) if d]
                if hits and out.length > min(hits) - 0.012:
                    q.co = mid + out.normalized() * max(0.03, min(hits) - 0.012)
    if not us:                                              # the striped shirt in the open neck
        pass
    return it


def vest(h, jk, name="US_Vest"):
    """The PASGT fragmentation vest: cut off the man, offset over the jacket, filled out and stitched."""
    it = Item(name)
    o = body(h, "vest")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cut(bm, (0, 0, 1.035), (0, 0, -1))
    cut(bm, (0, 0.02, 1.478), (0, -0.42, 1), lambda p: p.z > 1.38 and abs(p.x) < 0.14)
    for sx in (1, -1):
        cut(bm, (0.178 * sx, 0, 1.40), Vector((sx, 0, 0.10)), lambda p, sx=sx: p.x * sx > 0.05)
    bm.to_mesh(o.data)
    bm.free()
    apply(o, "SMOOTH", iterations=14, factor=0.5)
    apply(o, "DISPLACE", strength=0.030, mid_level=0.0)
    apply(o, "SUBSURF", levels=1)
    apply(o, "SHRINKWRAP", target=jk, wrap_method="NEAREST_SURFACEPOINT", wrap_mode="OUTSIDE", offset=0.012)
    apply(o, "SMOOTH", iterations=14, factor=0.5)
    bm = bmesh.new()                                        # the standing collar, open in front
    bm.from_mesh(o.data)
    neck = rim(bm, lambda p: p.z > 1.40 and abs(p.x) < 0.115)
    neck = [e for e in neck if not (abs((e.verts[0].co + e.verts[1].co).x / 2) < 0.035 and (e.verts[0].co.y + e.verts[1].co.y) / 2 < 0)]

    def rise(co, k):
        r = Vector((co.x, co.y - 0.01, 0))
        return co + Vector((0, 0, 0.014)) + r.normalized() * 0.002
    extend(bm, neck, 3, rise)
    bm.to_mesh(o.data)
    bm.free()
    lo = light(o, "vest_low", 560, 2)
    apply(lo, "SOLIDIFY", thickness=0.014, offset=-1, use_rim_only=True)
    fix_out(lo)
    apply(o, "SUBSURF", levels=1)
    apply(o, "SOLIDIFY", thickness=0.014, offset=-1)
    it.add(o, lo, stuff="camo")
    sk = Skin(o)
    it.add(patch(sk, 3, 1.24, 0.085, 0.36, 0.005, "camo", 6, 24))
    for sx in (1, -1):
        flap_pocket(it, sk, 32 * sx, 1.145, 0.135, 0.13, "camo", 0.005, 0.05)
        it.add(patch(sk, 34 * sx, 1.345, 0.070, 0.022, 0.004, "nylon", 6, 4))       # the grenade loops
        # the shoulder pads
        out = Vector((sx * 0.55, 0, 1))
        p = sk.ray(Vector((0.145 * sx, 0.015, 1.9)), (0, 0, -1))
        if p:
            it.add(patch(sk, 0, 0, 0.085, 0.17, 0.007, "camo", out=out, at=p, up=(0, 1, 0)))
    it.add(patch(sk, 30, 1.315, 0.10, 0.022, 0.0015, "subdued", 8, 4, off=0.001)) if False else None
    return it


def fix_out(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()


def belt(it, skin, z, w, stuff, off, buckle, low_n=20, grow=0.004):
    """Round the waist, over whatever is under it."""
    pts, lo = [], []
    rad = {}
    for a in np.linspace(0, 360, 73)[:-1]:
        r = 0
        for dz in (-w / 2, 0, w / 2):
            p, out = skin.round(a, z + dz)
            r = max(r, (p - Vector((0, MID, z + dz))).length)
        rad[int(round(a))] = r
    k = sorted(rad)
    R = np.array([rad[a] for a in k])
    R = np.max([np.roll(R, s) * (1 - 0.01 * abs(s)) for s in range(-4, 5)], 0)          # tight webbing spans hollows
    for s in range(6):
        R = (np.roll(R, 1) + 2 * R + np.roll(R, -1)) / 4

    def make(nu, thick):
        V, F = [], []
        for dz in (-w / 2, w / 2):
            for i in range(nu):
                a = 360 * i / nu
                r = np.interp(a, k + [360], list(R) + [R[0]]) + off
                V.append((np.sin(np.radians(a)) * r, MID - np.cos(np.radians(a)) * r, z + dz))
        for i in range(nu):
            j = (i + 1) % nu
            F.append((i, j, nu + j, nu + i))
        o = obj("belt", V, F)
        apply(o, "SOLIDIFY", thickness=thick, offset=0)
        return fix(o)
    it.add(make(72, 0.005), make(low_n, 0.008), "hips", stuff)
    p = Vector((0, MID - R[0] - off - 0.004, z))
    if buckle == "star":
        o = brick((0.064, 0.008, 0.047), 0.004, 2, 0.002)
        it.add(put(o, p, (0, -1, 0)), stuff="brass")
        pts = []
        for i in range(10):
            a = np.pi * i / 5
            r = 0.019 if i % 2 == 0 else 0.008
            pts.append((np.sin(a) * r, 0, np.cos(a) * r))
        s = obj("star", pts + [(0, -0.005, 0)], [(i, (i + 1) % 10, 10) for i in range(10)])
        it.add(put(s, p + Vector((0, -0.0075, 0)), (0, -1, 0)), stuff="brass")
        it.add(ring(p + Vector((0, -0.0065, 0)), (0, 1, 0), 0.0205, 0.0014), stuff="brass")
    else:
        it.add(put(brick((0.060, 0.008, 0.055), 0.004, 2), p, (0, -1, 0)), stuff="black")
    return R


def us_web(h, vest_item, jk, name="US_Web"):
    """ALICE gear: belt, suspenders (sewn flat onto the vest), two ammunition pouches, two canteens, first aid pouch, mask carrier, butt pack."""
    it = Item(name)
    under = Skin(vest_item.high[0], jk)
    belt(it, under, 1.030, 0.056, "nylon", 0.006, "alice")
    b = Skin(it.high[0])
    sk = Skin(*vest_item.high)
    for sx in (1, -1):
        f = lambda x, z, back=False: sk.front(x * sx, z, back)
        pts = [f(0.088, 1.05), f(0.086, 1.14), f(0.088, 1.24), f(0.092, 1.34), (Vector((0.096 * sx, -0.070, 1.47)), (0, -0.55, 1)), (Vector((0.098 * sx, 0.01, 1.50)), (0, 0, 1)),
               (Vector((0.092 * sx, 0.08, 1.46)), (0, 0.6, 1)), f(0.080, 1.36, True), f(0.060, 1.26, True), f(0.050, 1.15, True), f(0.050, 1.05, True)]
        vest_item.add(strap(sk, pts[:4], 0.026, 0.003, "nylon", 18))
        vest_item.add(strap(sk, pts[2:9], 0.046, 0.007, "nylon", 46))         # padded over the shoulder
        vest_item.add(strap(sk, pts[7:], 0.026, 0.003, "nylon", 24))
        pouch(it, b, 27 * sx, 1.050, (0.105, 0.058, 0.165), "nylon", tabs=1)
        pouch(it, b, 112 * sx, 1.050, (0.125, 0.085, 0.185), "nylon", tabs=2, r=0.030, puff=0.006)
    pouch(it, b, 180, 1.060, (0.235, 0.115, 0.215), "nylon", tabs=2, r=0.022, puff=0.012)
    p, out = sk.round(-27, 1.36)
    o = brick((0.055, 0.030, 0.085), 0.006, 2, 0.002)
    it.add(put(o, p + out * 0.018, out), put(brick((0.057, 0.032, 0.087), 0.008, 1), p + out * 0.018, out), "chest", "nylon")
    # the mask carrier on the left hip, strapped round the thigh
    return it


def su_web(h, jk, u, name="SU_Web"):
    """Leather belt with the star, Y-straps, magazine and grenade pouches, water bottle, bayonet, mask bag on its sling."""
    it = Item(name)
    under = Skin(*[o for o in u.high if max(v.co.z for v in o.data.vertices) > 1.1])
    belt(it, Skin(jk), 1.037, 0.050, "leather", 0.004, "star")
    b = Skin(it.high[0])
    sk = under
    for sx in (1, -1):
        f = lambda x, z, back=False: sk.front(x * sx, z, back)
        pts = [f(0.090, 1.06), f(0.090, 1.16), f(0.092, 1.27), f(0.095, 1.37), (Vector((0.098 * sx, -0.075, 1.46)), (0, -0.6, 1)), (Vector((0.100 * sx, 0.01, 1.50)), (0, 0, 1)),
               (Vector((0.088 * sx, 0.09, 1.45)), (0, 0.7, 1)), f(0.060, 1.36, True), f(0.030, 1.27, True), f(0.008, 1.17, True), f(0.005, 1.06, True)]
        u.add(strap(sk, pts, 0.030, 0.003, "strap", 70))
    pouch(it, b, -52, 1.055, (0.165, 0.050, 0.205), "canvas", flap=0.40, tabs=2, r=0.012)            # four magazines
    pouch(it, b, 46, 1.050, (0.110, 0.055, 0.130), "canvas", flap=0.45, tabs=1)                      # two grenades
    pouch(it, b, 148, 1.050, (0.120, 0.070, 0.170), "canvas", flap=0.35, tabs=1, r=0.028, puff=0.006)   # water bottle
    # the mask bag at the left hip on a sling over the right shoulder
    c, out = pouch(it, b, 96, 1.000, (0.215, 0.075, 0.215), "canvas_dark", flap=0.42, tabs=2, r=0.016, puff=0.010)
    f, g = sk.round, sk.front
    pts = [(c + Vector((0, -0.08, 0.10)), (0.9, -0.4, 0)), f(66, 1.10), g(0.095, 1.20), g(0.035, 1.28), g(-0.030, 1.36), (Vector((-0.105, -0.06, 1.47)), (0, -0.5, 1)), (Vector((-0.110, 0.015, 1.50)), (0, 0, 1)),
           (Vector((-0.10, 0.09, 1.45)), (0, 0.7, 1)), g(-0.05, 1.36, True), g(0.02, 1.27, True), g(0.10, 1.17, True), (c + Vector((0, 0.07, 0.10)), (0.9, 0.4, 0))]
    u.add(strap(sk, pts, 0.028, 0.003, "canvas_dark", 90))
    # bayonet in its scabbard
    p, out = b.round(74, 1.03)
    p = p + out * 0.018
    it.add(rod(p + Vector((0, 0, 0.005)), p - Vector((0, 0, 0.17)), 0.013, 12, 0.009, 0.003), stuff="black")
    it.add(rod(p + Vector((0, 0, 0.11)), p + Vector((0, 0, 0.005)), 0.013, 12, 0.012, 0.004), rod(p + Vector((0, 0, 0.11)), p - Vector((0, 0, 0.17)), 0.014, 6), "hips", "leather")
    return it


# --- what only some carry ------------------------------------------------------------------------------------------

def cross_on(it, p, out, r=0.045, up=(0, 0, 1)):
    it.add(put(rod((0, 0.0005, 0), (0, -0.0022, 0), r, 32), p, out, up), stuff="white")
    for s in ((1.45, 0.48), (0.48, 1.45)):
        it.add(put(brick((r * s[0], 0.0035, r * s[1]), 0.0005, 1), p + Vector(out) * 0.002, out, up), stuff="red")


def medic(h, jk, over, side):
    """The aid bag on the back with its cross, and the armband on the left arm."""
    it = Item(side + "_MedicKit")
    sk = Skin(*over)
    stuff = "nylon" if side == "US" else "canvas"
    z = 1.265
    p, out = sk.round(180, z)
    far = max((sk.round(180 + a, zz)[0] - Vector((0, MID, zz))).dot(out) for a in (-20, 0, 20) for zz in (1.13, 1.2, 1.265, 1.33, 1.38))
    size = (0.30, 0.135, 0.245)
    c = Vector((0, MID + far + size[1] / 2 - 0.006, z))
    it.add(put(brick(size, 0.030, 4, 0.010), c, out), put(brick((size[0] + 0.004, size[1] + 0.022, size[2] + 0.004), 0.030, 1), c, out), "chest", stuff)
    fl = brick((size[0] + 0.006, 0.07, 0.11), 0.012, 2, 0.008)
    fl.data.transform(Matrix.Translation((0, -size[1] / 2 + 0.030, 0.070)))
    it.add(put(fl, c, out), stuff=stuff)
    cross_on(it, c + out * (size[1] / 2 + 0.0145) + Vector((0, 0, -0.030)), out, 0.052)
    for s in (-1, 1):
        fr = [(c + Vector((0.10 * s, -0.06, 0.11)), (0, 0.5, 1)), (Vector((0.140 * s, 0.06, 1.52)), (0, 0.4, 1)), (Vector((0.140 * s, 0.0, 1.53)), (0, 0, 1)), (Vector((0.140 * s, -0.07, 1.47)), (0, -0.7, 1)),
              sk.front(0.138 * s, 1.36), sk.round(58 * s, 1.27), sk.round(80 * s, 1.21), sk.round(110 * s, 1.18)]
        o = strap(sk, fr, 0.030, 0.003, stuff, 50, 0.002)
        it.add(o, light(o, "sl", 60, 0))
    # armband
    sx = 1
    a = Vector(human.spread(np.array((0.20, 0.02, 1.43)), 1))
    b = Vector(human.spread(np.array((0.25, 0.05, 1.15)), 1))
    d = (b - a).normalized()
    sj = Skin(jk)

    def band(nu, off):
        V, F = [], []
        u = Vector((0, 1, 0)).cross(d).normalized()
        w = d.cross(u)
        for t in (0.42, 0.62):
            q = a.lerp(b, t)
            rr = [(sj.ray(q + (u * np.cos(x) + w * np.sin(x)) * 0.085, -(u * np.cos(x) + w * np.sin(x))) or q) for x in np.linspace(0, 2 * np.pi, nu, endpoint=False)]
            R = np.array([(p - q).length for p in rr])
            R = np.maximum(R, R.mean() * 0.97)
            for x, r in zip(np.linspace(0, 2 * np.pi, nu, endpoint=False), R):
                V.append(q + (u * np.cos(x) + w * np.sin(x)) * (r + off + 0.002))
        for i in range(nu):
            j = (i + 1) % nu
            F.append((i, j, nu + j, nu + i))
        o = obj("band", V, F)
        apply(o, "SOLIDIFY", thickness=0.002, offset=1)
        return fix(o)
    it.add(band(40, 0.002), band(10, 0.005), "upper_arm_L", "white")
    sk2 = Skin(it.high[-1])
    out = (Vector((1, 0, 0)) - d * d.x).normalized()
    q = a.lerp(b, 0.52)
    p = sk2.ray(q + out * 0.3, -out)
    if p:
        for s in ((0.058, 0.020), (0.020, 0.058)):
            it.add(patch(sk2, 0, 0, s[0], s[1], 0.0012, "red", out=out, at=p, up=-d))
    return it


def gunner(h, over, side):
    """Belts of linked rounds over the chest for the American, the box pouch and a pack for the Soviet."""
    it = Item(side + "_GunnerKit")
    sk = Skin(*over)
    if side == "US":
        f = sk.round
        pts = [(Vector((0.085, 0.05, 1.50)), (0, 0.3, 1)), (Vector((0.088, -0.02, 1.52)), (0, -0.2, 1)), (Vector((0.088, -0.08, 1.46)), (0, -0.7, 1)), sk.front(0.060, 1.38), sk.front(0.015, 1.29), sk.front(-0.035, 1.20), sk.front(-0.095, 1.11), f(-62, 1.085)]
        base = strap(sk, pts, 0.056, 0.008, "black", 90, 0.002)
        lo = strap(sk, pts, 0.062, 0.018, "black", 18, 0.002)
        it.add(base, lo, "chest")
        line = [Vector(v.co) for v in base.data.vertices]
        b = Skin(base)
        # the rounds, one by one across the belt
        P = [Vector(p) for p, _ in pts]
        O = [Vector(o).normalized() for _, o in pts]
        L = [0.0]
        for i in range(len(P) - 1):
            L.append(L[-1] + (P[i + 1] - P[i]).length)
        n = int(L[-1] / 0.0135)
        for k in range(n):
            s = (k + 0.5) * 0.0135
            i = max(j for j in range(len(P) - 1) if L[j] <= s)
            t = (s - L[i]) / (L[i + 1] - L[i])
            q, o = P[i].lerp(P[i + 1], t), O[i].lerp(O[i + 1], t).normalized()
            hit = b.ray(q + o * 0.1, -o)
            if not hit:
                continue
            d = (P[i + 1] - P[i]).normalized()
            x = o.cross(d).normalized()
            hit = hit + o * 0.004
            it.add(rod(hit - x * 0.030, hit + x * 0.014, 0.0058, 10), stuff="brass")
            it.add(rod(hit + x * 0.014, hit + x * 0.036, 0.0045, 10, 0.001), stuff="leather")
    else:
        b = sk
        pouch(it, b, 180, 1.045, (0.215, 0.105, 0.185), "canvas", flap=0.4, tabs=2, r=0.014, puff=0.006)
    return it


def rocket_pack(h, over):
    """The RPG-7 gunner's bag with two rockets in it."""
    it = Item("E_RocketKit")
    sk = Skin(*over)
    far = max((sk.round(180 + a, zz)[0] - Vector((0, MID, zz))).dot(Vector((0, 1, 0))) for a in (-20, 0, 20) for zz in (1.13, 1.2, 1.265, 1.33, 1.38))
    size = (0.30, 0.12, 0.40)
    c = Vector((0, MID + far + size[1] / 2 - 0.004, 1.235))
    out = (0, 1, 0)
    it.add(put(brick(size, 0.030, 4, 0.008), c, out), put(brick((size[0] + 0.004, size[1] + 0.018, size[2] + 0.004), 0.030, 1), c, out), "chest", "canvas")
    for z in (0.10, -0.09):
        o = brick((size[0] + 0.008, size[1] + 0.022, 0.026), 0.006, 2)
        it.add(put(o, c + Vector((0, 0, z)), out), stuff="canvas_dark")
    for x in (-0.072, 0.072):
        a = c + Vector((x, 0.005, 0.15))
        seg = ((0, 0.020, 0.020), (0.10, 0.020, 0.0425), (0.17, 0.0425, 0.0425), (0.20, 0.0425, 0.034), (0.285, 0.034, 0.010), (0.315, 0.010, 0.008))
        for (z0, r0, _), (z1, r1, _) in zip(seg, seg[1:]):
            it.add(rod(a + Vector((0, 0, z0)), a + Vector((0, 0, z1)), r0, 24, r1), stuff="green_tube" if z1 < 0.30 else "brass")
        V = [(a + Vector((0, 0, 0.03)), 0.022), (a + Vector((0, 0, 0.11)), 0.044), (a + Vector((0, 0, 0.20)), 0.043), (a + Vector((0, 0, 0.315)), 0.009)]
        lows = [rod(p, q, r, 8, r2) for (p, r), (q, r2) in zip(V, V[1:])]
        it.add([], join(lows, "rocket_low"), "chest")
    for s in (-1, 1):
        fr = [(c + Vector((0.10 * s, -0.05, 0.17)), (0, 0.5, 1)), (Vector((0.140 * s, 0.05, 1.51)), (0, 0.3, 1)), (Vector((0.140 * s, -0.01, 1.52)), (0, 0, 1)), (Vector((0.140 * s, -0.08, 1.45)), (0, -0.7, 1)),
              sk.front(0.138 * s, 1.36), sk.round(58 * s, 1.27), sk.round(80 * s, 1.21), sk.round(110 * s, 1.18)]
        o = strap(sk, fr, 0.034, 0.003, "canvas_dark", 50, 0.002)
        it.add(o, light(o, "sl", 60, 0))
    return it


def pack(h, over, side):
    """US: the medium ALICE pack. Soviet: the rolled greatcoat-and-sack of the motor rifleman."""
    it = Item(side + "_Pack")
    sk = Skin(*over)
    far = max((sk.round(180 + a, zz)[0] - Vector((0, MID, zz))).dot(Vector((0, 1, 0))) for a in (-20, 0, 20) for zz in (1.2, 1.265, 1.33, 1.38))
    us = side == "US"
    stuff = "nylon" if us else "canvas"
    size = (0.33, 0.17, 0.33) if us else (0.30, 0.15, 0.31)
    c = Vector((0, MID + far + size[1] / 2 - 0.004, 1.315 if us else 1.30))
    out = Vector((0, 1, 0))
    it.add(put(brick(size, 0.045, 4, 0.016), c, out), put(brick((size[0] + 0.004, size[1] + 0.030, size[2] + 0.004), 0.042, 1), c, out), "chest", stuff)
    if us:
        for i in range(3):
            w = (0.095, 0.045, 0.125)
            q = c + Vector(((i - 1) * 0.108, size[1] / 2 + 0.028 - (0.010 if i != 1 else 0), -0.085))
            it.add(put(brick(w, 0.010, 3, 0.004), q, out), put(brick((w[0] + 0.002, w[1] + 0.008, w[2] + 0.002), 0.012, 1), q, out), "chest", stuff)
            fl = brick((w[0] + 0.004, 0.026, 0.055), 0.005, 2)
            fl.data.transform(Matrix.Translation((0, -0.016, 0.040)))
            it.add(put(fl, q, out), stuff=stuff)
        fl = brick((size[0] - 0.01, 0.10, 0.15), 0.030, 3, 0.006)
        fl.data.transform(Matrix.Translation((0, -size[1] / 2 + 0.036, 0.098)))
        it.add(put(fl, c, out), stuff=stuff)
        for x in (-0.07, 0.07):
            it.add(put(brick((0.022, 0.006, 0.13), 0.002, 1), c + Vector((x, size[1] / 2 + 0.024, 0.075)), out), stuff="canvas_dark")
    else:
        it.add(ring(c + Vector((0, 0.0, size[2] / 2 - 0.035)), (0, 0, 1), 0.10, 0.012), stuff="canvas_dark")
        a, b = c + Vector((-0.165, 0.0, size[2] / 2 + 0.030)), c + Vector((0.165, 0.0, size[2] / 2 + 0.030))
        it.add(rod(a, b, 0.058, 28, bevel=0.012), rod(a, b, 0.060, 9), "chest", "khaki")          # the rolled tent cape
        for x in (-0.085, 0.085):
            it.add(ring(c + Vector((x, 0, size[2] / 2 + 0.030)), (1, 0, 0), 0.0585, 0.005), stuff="leather")
    for s in (-1, 1):
        fr = [(c + Vector((0.10 * s, -0.06, 0.10)), (0, 0.5, 1)), (Vector((0.140 * s, 0.05, 1.52)), (0, 0.3, 1)), (Vector((0.140 * s, -0.01, 1.53)), (0, 0, 1)), (Vector((0.140 * s, -0.08, 1.46)), (0, -0.7, 1)),
              sk.front(0.138 * s, 1.36), sk.round(58 * s, 1.27), sk.round(80 * s, 1.21), sk.round(110 * s, 1.18)]
        o = strap(sk, fr, 0.040, 0.004, stuff, 50, 0.002)
        it.add(o, light(o, "sl", 60, 0))
    return it
