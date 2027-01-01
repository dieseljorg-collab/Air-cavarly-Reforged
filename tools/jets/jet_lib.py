"""Shared kit for the jets modelled from drawings (tools/jets/: Su-25, F-16C). They are flown by the computer and only
seen from outside, so the cockpit is a light stand-in. Skins, atlas and parts come from tools/mil/mil_lib.py, the paint
canvas from tools/mil/paint.py, the plain materials and the pilot from the A-10 (tools/a10/ext/).

Drawing frame: x metres aft of the nose, y metres up, s metres to starboard."""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFont

_H = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(_H, "..", d) for d in ("mil", "heli", os.path.join("a10", "ext"))]
import a10_ext                    # noqa: E402
import a10_hull                   # noqa: E402
import a10_paint as T             # noqa: E402
import a10_stores as W            # noqa: E402
import heli_lib as S              # noqa: E402
import mil_lib as K               # noqa: E402
import paint as P                 # noqa: E402
import polish                     # noqa: E402

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
Flat, unwrap_faces, rect, stencils = T.Flat, T.unwrap_faces, T.rect, T.stencils


def mats(prefix, glass=(.10, .13, .13), alpha=.24):
    m = a10_ext.mats()
    for k, v in m.items():
        if v.name.startswith("A10_"):
            v.name = prefix + v.name[3:]
    m["glass"] = S.glass_material(prefix + "_Glass", glass, alpha)
    return m


class Jet:
    """The parts kit of one aircraft, bound to its drawing frame."""

    def __init__(self, name, frame):
        self.name, self.F, self.D, self.kit = name, frame, frame.D, K.Kit(frame)
        self.tube, self.box, self.shell = self.kit.tube, self.kit.box, self.kit.shell
        self.aft = frame.dir(1, 0)

    # --- surfaces ---------------------------------------------------------------------------------------
    def wing(self, name, secs, mat, n=9, sd=1):
        """A lying surface through (s, leading x, trailing x, y, thickness), built to one side."""
        o = K.foil(name, [(self.D(a, y, s), self.D(c, y, s), (0, 0, 1), t) for s, a, c, y, t in secs], mat, n)
        o.data.set_sharp_from_angle(angle=math.radians(40))
        return o if sd > 0 else K.mirrored(o)

    def fin(self, name, secs, mat, n=8):
        """A standing surface through (y, leading x, trailing x, s, thickness)."""
        o = K.foil(name, [(self.D(a, y, s), self.D(c, y, s), (1, 0, 0), t) for y, a, c, s, t in secs], mat, n)
        o.data.set_sharp_from_angle(angle=math.radians(40))
        return o

    def blade(self, name, s, top, bottom, t, mat, lean=0.0):
        """A streamlined pylon: (front x, back x, y) at its top and bottom."""
        def ring(xa, xb, y, off):
            h = [(0, 0), (.04, .55), (.12, .9), (.25, 1), (.75, 1), (.92, .6), (1, .12)]
            o = [(xa + (xb - xa) * u, v * t / 2) for u, v in h]
            return [self.D(x, y, s + off + q) for x, q in o] + [self.D(x, y, s + off - q) for x, q in reversed(o[1:])]
        v = ring(*bottom, lean) + ring(*top, 0)
        k = len(v) // 2
        f = [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)]
        caps = [(i, i + 1, k - 1 - i, k - i) if i else (0, 1, k - 1) for i in range(k // 2)]       # strips across: a many-sided end shades black
        f += [q[::-1] for q in caps] + [tuple(k + j for j in q) for q in caps]
        o = S.mesh_object(name, v, f, mat, True)
        S.fix_normals(o)
        for p in list(o.data.polygons)[k:]:
            p.use_smooth = False
        o.data.set_sharp_from_angle(angle=math.radians(35))
        return o

    def grid(self, name, rows, mat, flip=False):
        """Quads through rows of drawing points, starboard side; the outside is up or outboard."""
        n = len(rows[0])
        v = [self.D(*p) for r in rows for p in r]
        f = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)]
        return S.mesh_object(name, v, f if flip else [q[::-1] for q in f], mat, True)

    def lathe(self, name, prof, c, mat, seg=18, axis=None, caps=False):
        return K.lathe(name, prof, self.D(*c), axis or self.aft, mat, seg, caps=caps)

    # --- the man and his seat -------------------------------------------------------------------------------
    def pilot(self, b, eye):
        """The A-10's pilot, moved so that his eyes are at `eye` (x, y)."""
        have = set(b.nodes.get("pilot", []))
        a10_hull.pilot(b)
        off = self.D(eye[0], eye[1], 0) - a10_hull.D(3.62, 3.262, 0)
        for o in b.nodes["pilot"]:
            if o not in have:
                o.location = o.location + off
        m = b.m
        ex, ey = eye
        A = lambda *o: b.add("seat", *o)         # noqa: E731
        A(self.box("pan", (ex - .07, ey - .84, 0), (.48, .20, .44), m["seat"], .02), self.box("back", (ex + .26, ey - .43, 0), (.10, .74, .42), m["seat"], .02, 13),
          self.box("head", (ex + .33, ey + .04, 0), (.12, .24, .26), m["coam"], .03, 13), self.box("rails", (ex + .42, ey - .41, 0), (.08, .95, .30), m["steel_d"], .01, 13))

    # --- wheels that fold away ----------------------------------------------------------------------------------
    def folding(self, b, nm, pivot, wheel, up, key):
        """A leg `key` that swings about `pivot` so that `wheel` ends up at `up`: clip Gear_Up. All in drawing points."""
        p, v0, v1 = self.D(*pivot), self.D(*wheel) - self.D(*pivot), self.D(*up) - self.D(*pivot)
        return self._turning(b, nm, p, v0.cross(v1), v0, v1, key)

    def door(self, b, nm, hinge, along, shut, mat, deg, thick=.012):
        """A gear door drawn shut (four drawing points on the skin) and hanging open by `deg` until the gear is up."""
        v = [self.D(*q) for q in shut]
        n = (v[1] - v[0]).cross(v[3] - v[0]).normalized()
        o = S.mesh_object("door", [q + n * thick for q in v] + [q - n * thick for q in v], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], mat, False)
        S.fix_normals(o)
        b.add("door_" + nm, o)
        p = self.D(*hinge)
        fr = S.axis_empty("%s_DoorAxis_%s" % (self.name, nm), p, self.D(*along) - p, b.root, .1)
        pv = self._pivot("%s_Door_%s" % (self.name, nm), p, fr)
        self._joined(b, "%s_DoorPanel_%s" % (self.name, nm), "door_" + nm, pv)
        S.clip(pv, "Gear_Up", [(1, math.radians(deg)), (40, math.radians(deg)), (61, 0.0)], index=2, interp='LINEAR')

    @staticmethod
    def _joined(b, name, key, parent):
        K.join(b, name, (key,), parent)
        del b.nodes[key]

    def _pivot(self, name, p, fr):
        pv = S.empty(name, p, fr, .2)
        pv.matrix_parent_inverse.identity()
        pv.location, pv.rotation_euler = (0, 0, 0), (0, 0, 0)
        bpy.context.view_layer.update()
        return pv

    def _turning(self, b, nm, p, axis, v0, v1, key):
        fr = S.axis_empty("%s_GearAxis_%s" % (self.name, nm), p, axis, b.root, .2)
        pv = self._pivot("%s_Gear_%s" % (self.name, nm), p, fr)
        ax = fr.matrix_world.to_3x3() @ Vector((0, 0, 1))
        q0, q1 = v0 - ax * v0.dot(ax), v1 - ax * v1.dot(ax)
        a = math.atan2(ax.dot(q0.cross(q1)), q0.dot(q1))
        self._joined(b, "%s_GearLeg_%s" % (self.name, nm), key, pv)
        S.clip(pv, "Gear_Up", [(1, 0.0), (45, a), (61, a)], index=2, interp='BEZIER')
        return pv

    def store(self, b, name, parts, at, parent=None):
        """A load of its own node, so that it can be dropped."""
        key = "store_" + name
        b.add(key, *parts)
        e = S.empty("%s_%s" % (self.name, name), self.D(*at), parent or b.root, .2)
        self._joined(b, "%s_%s_Mesh" % (self.name, name), key, e)
        return e


# --- paint --------------------------------------------------------------------------------------------------------
class Blotches:
    """Soft-edged fields of several colours over the whole aircraft, the same from above and from the side; a light
    colour underneath. `cols` = [(rgb, share)], the last one takes the rest."""

    def __init__(self, cols, seed, cell=2.0, ppm=24, lean=.35):
        self.k, self.lean = ppm, lean
        self.cols = [np.array(c, np.float32) for c, _ in cols]
        self.f = [P.field(28 * ppm, 26 * ppm, cell * ppm, seed + 40 * i, 2) for i in range(len(cols) - 1)]
        self.q = [np.quantile(f, 1 - sh) for f, (_, sh) in zip(self.f, cols)]

    def paint(self, X, Sd, Y, sharp=130):
        U, V = X + self.lean * Y, Sd + 1.15 * Y
        out = np.broadcast_to(self.cols[-1], X.shape + (3,)).astype(np.float32).copy()
        for f, q, c in reversed(list(zip(self.f, self.q, self.cols))):
            a = np.clip((T.Lizard._s(self, f, U, V) - q) * sharp + .5, 0, 1)[..., None]
            out = out * (1 - a) + c * a
        return out


def mix(rgb, mask, col):
    m = np.clip(mask, 0, 1)[..., None]
    return rgb * (1 - m) + np.array(col, np.float32) * m


def unwrap_all(jet, a, b, rules):
    """rules: [(name start, fn(polygon) -> fn(vertex) -> uv)]. The first that fits is used."""
    for obs in b.nodes.values():
        for o in obs:
            for start, fn in rules:
                if o.name.startswith(start):
                    unwrap_faces(o, fn)
                    break
            else:
                assert not any(mt and mt.name == K.SKIN for mt in o.data.materials), "no paint for " + o.name


def decal(jet, a, b, node, size, draw, at, wide, out, base, seen=("L", "R"), nu=6, nv=4, up=None):
    """A marking on a thin plate that lies just off the skin and carries the camouflage under it.
    draw(d, w, h): paints on a layer of its own; at (x, y) its middle; out(x, y) -> how far outboard the skin is;
    base(X, S, Y) -> the camouflage; up=y level: the plate lies on a wing and (x, y) are (x, s)."""
    r = a.regions["decal"]
    w, h = size
    high = wide * h / w
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw(ImageDraw.Draw(layer), w, h)
    L = np.asarray(layer, np.float32)
    for side in seen:
        sd = 1 if side == "R" else -1
        cur = r.setdefault("cur", [0, 0, 0])
        if cur[0] + w > r["w"]:
            cur[0], cur[1], cur[2] = 0, cur[1] + cur[2] + 2, 0
        assert cur[1] + h <= r["h"], "decal sheet full"
        x0, y0 = r["x"] + cur[0], r["y"] + cur[1]
        cur[0], cur[2] = cur[0] + w + 2, max(cur[2], h)
        dx = -sd
        U, V = np.meshgrid((np.arange(w) + .5) / w - .5, .5 - (np.arange(h) + .5) / h)
        if up is None:
            X, Y = at[0] + dx * wide * U, at[1] + high * V
            rgb = base(X, np.vectorize(out)(X, Y), Y)
            place = lambda px, py: jet.D(px, py, sd * (out(px, py) + .006))            # noqa: E731
        else:                                    # read from behind the trailing edge on top, from ahead below
            X, Sx = at[0] - high * V * up[1], at[1] + wide * U * sd
            rgb = base(X, Sx, np.full_like(X, up[0](at[0], at[1])))
            place = lambda px, py: jet.D(px, up[0](px, py) + .006 * up[1], sd * py)     # noqa: E731
        al = L[..., 3:] / 255
        a.img.paste(Image.fromarray(np.clip(rgb * (1 - al) + L[..., :3] * al, 0, 255).astype(np.uint8)), (x0, y0))
        pts = []
        for j in range(nv + 1):
            for i in range(nu + 1):
                p, q = i / nu - .5, j / nv - .5
                pts.append(place(at[0] + dx * wide * p, at[1] + high * q) if up is None else place(at[0] - high * q * up[1], at[1] + wide * p * sd))
        fc = [(j * (nu + 1) + i, j * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i) for j in range(nv) for i in range(nu)]
        ob = S.mesh_object("decal", pts, fc, b.m["skin"], True)
        want = Vector((sd, 0, 0)) if up is None else Vector((0, 0, up[1]))
        if ob.data.polygons[0].normal.dot(want) < 0:
            ob.data.flip_normals()
        uvl = ob.data.uv_layers.new(name="UVMap")
        for lp in ob.data.loops:
            j, i = divmod(lp.vertex_index, nu + 1)
            uvl.data[lp.index].uv = ((x0 + 1.5 + (w - 3) * i / nu) / a.SIZE, 1 - (y0 + h - 1.5 - (h - 3) * j / nv) / a.SIZE)
        b.add(node, ob)


def text(s, px, ink, edge=None):
    f = ImageFont.truetype(FONT, px)
    e = 3 if edge else 0
    l, t, r, u = f.getbbox(s, stroke_width=e)
    return (r - l + 4, u - t + 4), lambda d, w, h: d.text((2 - l, 2 - t), s, font=f, fill=ink, stroke_width=e, stroke_fill=edge)


def red_star(px):
    def draw(d, w, h):
        def pts(R, c=.382):
            return [(w / 2 + math.sin(math.pi * k / 5) * R * (1 if k % 2 == 0 else c), h * .53 - math.cos(math.pi * k / 5) * R * (1 if k % 2 == 0 else c)) for k in range(10)]
        d.polygon(pts(px * .50), fill=(150, 26, 22, 255)); d.polygon(pts(px * .45), fill=(214, 208, 196, 255)); d.polygon(pts(px * .385), fill=(150, 26, 22, 255))
    return (px, px), draw


def finish(jet, b, statics, extra=()):
    """Join what stands still into the body and what is seen through the glass into nodes of its own."""
    n = jet.name
    K.join(b, n + "_Body", statics, b.root)
    for node, key in (("Glass", "glass"), ("Pit", "pit"), ("Pilot", "pilot"), ("Seats", "seat")) + tuple(extra):
        K.join(b, "%s_%s" % (n, node), (key,), b.root)
    b.mat = K.finish_paint(b.atlas, b.root, n + "_Paint")
    polish.right_way_out(b.root)
    polish.shade_corners(b.root, skip=("Glass",) + tuple("%s_%s" % (n, k) for k, _ in getattr(b, "loads", [])))


def K_dense(xs, step):
    """The stations and more between them, no further apart than `step`."""
    out = [xs[0]]
    for a, c in zip(xs, xs[1:]):
        n = max(1, math.ceil((c - a) / step - 1e-6))
        out += [a + (c - a) * i / n for i in range(1, n + 1)]
    return out


def frame_mats(m, outside):
    """The three of a canopy frame: painted outside, rubber along the glass, dull black towards the pilot."""
    return [outside, m["rubber"], m["frame"]]


def godot(v):
    return tuple(round(x, 3) for x in (v.x, v.z, -v.y))
