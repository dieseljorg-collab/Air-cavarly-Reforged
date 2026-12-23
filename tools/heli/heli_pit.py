"""Cockpit and cabin kit for the imported helicopters: measuring the hull's inside with rays,
stripping an import's crude interior, and the parts we build in its place (liners, floors,
bulkheads, instrument panels with real round gauges or screens, seats, crew, flight controls).

Game frame (Blender): X starboard, Y forward, Z up, metres, ground z 0.
"""
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import heli_lib as S


# --- materials ------------------------------------------------------------------------------------
def mats(soviet=False):
    """The shared interior materials. Soviet cockpits are the famous turquoise; western ones grey."""
    m = {}
    if soviet:
        m["panel"] = S.material("PIT_PanelRU", (0.20, 0.42, 0.42), 0.7)
        m["interior"] = S.material("PIT_InteriorRU", (0.22, 0.40, 0.40), 0.8)
    else:
        m["panel"] = S.material("PIT_Panel", (0.09, 0.095, 0.10), 0.7)
        m["interior"] = S.material("PIT_Interior", (0.18, 0.19, 0.19), 0.8)
    m["cabin"] = S.material("PIT_Cabin", (0.30, 0.32, 0.28), 0.85)
    m["dark"] = S.material("PIT_Dark", (0.03, 0.03, 0.03), 0.6)
    m["metal"] = S.material("PIT_Metal", (0.35, 0.36, 0.37), 0.4, 0.8)
    m["seat"] = S.material("PIT_Seat", (0.12, 0.13, 0.12), 0.7)
    m["cushion"] = S.material("PIT_Cushion", (0.16, 0.14, 0.10), 0.95)
    m["armour"] = S.material("PIT_Armour", (0.10, 0.11, 0.10), 0.6, 0.3)
    m["button"] = S.material("PIT_Button", (0.10, 0.10, 0.095), 0.5)
    m["strap"] = S.material("PIT_Strap", (0.20, 0.19, 0.12), 0.9)
    m["floor"] = S.material("PIT_Floor", (0.07, 0.075, 0.07), 0.9)
    m["frame_in"] = S.material("PIT_FrameIn", (0.05, 0.055, 0.05), 0.6)
    m["flight_suit"] = S.material("PIT_FlightSuit", (0.12, 0.135, 0.085), 0.9)
    m["flight_suit_ru"] = S.material("PIT_FlightSuitRU", (0.15, 0.145, 0.10), 0.9)
    m["canvas"] = S.material("PIT_Canvas", (0.19, 0.20, 0.13), 0.95)
    m["skin_face"] = S.material("PIT_Skin", (0.62, 0.46, 0.36), 0.7)
    m["helmet"] = S.material("PIT_Helmet", (0.07, 0.08, 0.06), 0.5)
    m["helmet_ru"] = S.material("PIT_HelmetRU", (0.80, 0.80, 0.78), 0.4)
    m["gauge"] = gauge_material()
    m["screen"] = S.material("PIT_Screen", (0.02, 0.06, 0.03), 0.3, emission=(0.05, 0.25, 0.08))
    m["placard"] = S.material("PIT_Placard", (0.55, 0.50, 0.20), 0.6)
    m["red"] = S.material("PIT_Red", (0.55, 0.05, 0.04), 0.6)
    m["yellow"] = S.material("PIT_Yellow", (0.75, 0.6, 0.08), 0.6)
    m["flash"] = S.material("PIT_MuzzleFlash", (1.0, 0.7, 0.3), 0.5, emission=(1.0, 0.6, 0.2))
    m["window"] = S.glass_material("PIT_WindowGlass", (0.12, 0.15, 0.17), 0.30)
    return m


def gauge_material():
    """A round instrument face: white ticks and numerals-ish marks round a black dial, a needle.
    Mapped on a disc with UV (0.5, 0.5) at the centre."""
    name = "PIT_GaugeFace"
    mt = bpy.data.materials.get(name)
    if mt is not None:
        return mt
    import numpy as np
    n = 128
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    x = (xx - n / 2 + 0.5) / (n / 2)
    y = (yy - n / 2 + 0.5) / (n / 2)
    r = np.hypot(x, y)
    a = np.degrees(np.arctan2(y, x)) % 360
    col = np.full((n, n, 3), 0.03, np.float32)
    ring = (r > 0.78) & (r < 0.92)
    ticks = ring & ((a % 30) < 3.5)
    small = (r > 0.84) & (r < 0.92) & ((a % 6) < 1.6)
    col[ticks | small] = 0.92
    marks = (r > 0.55) & (r < 0.68) & ((a % 30) > 12) & ((a % 30) < 18) & ((a // 30) % 2 == 0)
    col[marks] = 0.75
    needle = (np.abs(y + 0.0 - x * 0.75) < 0.04) & (x > -0.1) & (r < 0.80)
    col[needle] = (0.95, 0.95, 0.85)
    col[r < 0.08] = 0.4
    col[r > 0.97] = 0.08
    rgba = np.concatenate([col, np.ones((n, n, 1), np.float32)], axis=2)
    img = bpy.data.images.new("PIT_GaugeFace", n, n)
    img.pixels = rgba[::-1].ravel()
    img.pack()
    mt = S.material(name, (0.5, 0.5, 0.5), 0.3)
    nt = mt.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 0.25
    return mt


# --- measuring the hull -------------------------------------------------------------------------
def fib_dirs(n=48):
    out = []
    g = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - z * z)
        out.append(Vector((math.cos(g * i) * r, math.sin(g * i) * r, z)))
    return out


def _glass_idx(me, glass):
    return {i for i, mt in enumerate(me.materials) if mt and any(g.lower() in mt.name.lower() for g in glass)}


def strip_unseen(body, box, glass=("glass",), keep=None, n_dirs=48, blockers=()):
    """Delete the faces of `body` (identity transform) whose centre lies in box ((min), (max)) and
    that no ray can reach from outside (every ray from the face hits the mesh again, glass
    included). Glass faces stay. keep(c, f) -> True keeps a face. Returns the number of faces cut."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    gl = _glass_idx(me, glass)
    # glass blocks the rays too: what is only seen through the canopy is the import's cockpit
    verts = [v.co.copy() for v in bm.verts]
    polys = [[v.index for v in f.verts] for f in bm.faces]
    for ob in blockers:
        off = len(verts)
        verts += [ob.matrix_world @ v.co for v in ob.data.vertices]
        polys += [[off + i for i in p.vertices] for p in ob.data.polygons]
    tree = BVHTree.FromPolygons(verts, polys)
    lo, hi = Vector(box[0]), Vector(box[1])
    dirs = fib_dirs(n_dirs)
    kill = []
    for f in bm.faces:
        if f.material_index in gl:
            continue
        c = f.calc_center_median()
        if not all(lo[i] <= c[i] <= hi[i] for i in range(3)):
            continue
        if keep is not None and keep(c, f):
            continue
        n = f.normal
        seen = False
        for o in (c + n * 0.004, c - n * 0.004):
            for d in dirs:
                if tree.ray_cast(o, d, 40.0)[0] is None:
                    seen = True
                    break
            if seen:
                break
        if not seen:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(me)
    bm.free()
    return len(kill)


def delete_faces_in(body, box, test=None):
    """Delete the faces whose centre is inside box (and test(c, f) if given)."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    lo, hi = Vector(box[0]), Vector(box[1])
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if all(lo[i] <= c[i] <= hi[i] for i in range(3)) and (test is None or test(c, f)):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(body.data)
    bm.free()
    return len(kill)


class Inside:
    """Rays from inside the hull: the distance to its walls, roof and floor, and whether a wall
    point is glass. `obs` are the hull meshes (identity transforms)."""

    def __init__(self, obs, glass=("glass",)):
        verts, polys = [], []
        self.glass_faces = []
        for ob in obs:
            gl = _glass_idx(ob.data, glass)
            off = len(verts)
            mw = ob.matrix_world
            verts += [mw @ v.co for v in ob.data.vertices]
            for p in ob.data.polygons:
                polys.append([off + i for i in p.vertices])
                self.glass_faces.append(p.material_index in gl)
        self.tree = BVHTree.FromPolygons(verts, polys)

    def ray(self, o, d, dist=4.0):
        hit = self.tree.ray_cast(Vector(o), Vector(d).normalized(), dist)
        if hit[0] is None:
            return None, False
        return hit[0], self.glass_faces[hit[2]] if hit[2] < len(self.glass_faces) else False

    def wall(self, y, z, side, x0=0.0):
        p, g = self.ray((x0, y, z), (side, 0, 0))
        return (abs(p.x - x0) + x0 * side if p is not None else None), g

    def roof(self, y, x=0.0, z0=1.5):
        p, _ = self.ray((x, y, z0), (0, 0, 1), 4.0)
        return p.z if p is not None else None

    def floor(self, y, x=0.0, z0=1.5):
        p, _ = self.ray((x, y, z0), (0, 0, -1), 4.0)
        return p.z if p is not None else None

    def sill(self, y, side, z0, cap):
        """Height where the wall turns to glass, scanning up from z0 (at most cap)."""
        z = z0
        while z < cap:
            _, g = self.wall(y, z, side)
            if g:
                return z
            z += 0.01
        return cap

    def section(self, y, z0, z1, inset=0.0, step=0.03, max_hw=9.0):
        """Outline of the inside across y from z0 to z1: [(x, z)], starboard up then port down."""
        right, left = [], []
        z = z0
        while z <= z1 + 1e-6:
            wr, _ = self.wall(y, z, 1)
            wl, _ = self.wall(y, z, -1)
            if wr is not None and wl is not None:
                right.append((min(wr, max_hw) - inset, z))
                left.append((-(min(wl, max_hw) - inset), z))
            z += step
        return right + left[::-1]

    def report(self, ys, zs):
        for y in ys:
            row = []
            for z in zs:
                w, g = self.wall(y, z, 1)
                w2, g2 = self.wall(y, z, -1)
                row.append("%s%s/%s%s" % ("%.2f" % w if w is not None else " -  ", "g" if g else " ",
                                          "%.2f" % w2 if w2 is not None else " -  ", "g" if g2 else " "))
            print("y %5.2f fl %s rf %s | %s" % (y, "%.2f" % (self.floor(y) or -9), "%.2f" % (self.roof(y) or -9), "  ".join(row)))


def liner(name, ins, ys, side, floor_at, sill_at, mat, cap=0.75, nz=10, gap=0.02, smooth=False, flat_sill=False):
    """A wall lining from floor to sill on one side, 2 cm inside the hull. Where a ray finds no
    wall (a hole in the import) the last good width is used. smooth=True runs a 3x3 median over the
    widths and a 3-wide median over the sill heights, so stray ray hits (window frames, bits of
    the import) don't leave spikes along the sill."""
    verts, faces = [], []
    last = [cap] * (nz + 1)
    fls = [floor_at(y) for y in ys]
    sls = [sill_at(y) for y in ys]
    if flat_sill:
        # one straight sill just under the lowest: a canopy's frames make the sill ray jump about
        sls = [min(sls) - 0.03] * len(sls)
    if smooth:
        sls = [sorted(sls[max(0, i - 1):i + 2])[len(sls[max(0, i - 1):i + 2]) // 2] for i in range(len(sls))]
    W = []
    for i, y in enumerate(ys):
        fl, sl = fls[i], sls[i]
        row = []
        for j in range(nz + 1):
            z = fl + (sl - fl) * j / nz
            # the widest of three rays a few cm apart: bits of the import left inside don't dent it
            ws = [ins.wall(y + dy, min(z, sl - 0.01), side)[0] for dy in (-0.06, 0.0, 0.06)]
            ws = [v for v in ws if v is not None and v < cap + 0.3]
            w = max(ws) if ws else None
            if w is None:
                w = last[j]
            w = min(w, cap)
            last[j] = w
            row.append(w)
        W.append(row)
    if flat_sill:
        # widths: each height row as its own straight-ish run (5-wide median along y)
        W = [[sorted(W[a][j] for a in range(max(0, i - 2), min(len(W), i + 3)))[len(range(max(0, i - 2), min(len(W), i + 3))) // 2]
              for j in range(nz + 1)] for i in range(len(W))]
    if smooth:
        n, m = len(W), nz + 1
        W = [[sorted(W[a][b] for a in range(max(0, i - 1), min(n, i + 2)) for b in range(max(0, j - 1), min(m, j + 2)))[
            len([1 for a in range(max(0, i - 1), min(n, i + 2)) for b in range(max(0, j - 1), min(m, j + 2))]) // 2]
            for j in range(m)] for i in range(n)]
    for i, y in enumerate(ys):
        fl, sl = fls[i], sls[i]
        for j in range(nz + 1):
            z = fl + (sl - fl) * j / nz
            verts.append((side * (W[i][j] - gap), y, z))
    for i in range(len(ys) - 1):
        for j in range(nz):
            a = i * (nz + 1) + j
            f = (a, a + nz + 1, a + nz + 2, a + 1)
            faces.append(f if side > 0 else f[::-1])
    return mesh(name, verts, faces, mat, smooth=True)


# --- building blocks ------------------------------------------------------------------------------
def box(name, c, size, mat, tilt=0.0, bevel=0.0, yaw=0.0):
    rot = (-tilt, 0, yaw) if (tilt or yaw) else None
    return S.box(name, Vector(c), size, mat, rot=rot, bevel=bevel)


def cyl(name, p0, p1, r0, r1=None, segs=12, mat=None):
    return S.cylinder(name, Vector(p0), Vector(p1), r0, r1, segs, mat)


def tube(name, pts, r, segs=8, mat=None, radii=None):
    return S.tube(name, [Vector(p) for p in pts], r, segs, mat, True, radii)


def sphere(name, c, r, mat, segs=12, rings=8, scale=(1, 1, 1)):
    return S.uv_sphere(name, Vector(c), r, segs, rings, mat, scale)


def mesh(name, verts, faces, mat, smooth=False):
    return S.mesh_object(name, verts, faces, mat, smooth)


def plate(name, pts, mat, thick=0.0):
    """A flat polygon through pts (and a thickness along its normal when thick > 0)."""
    ob = mesh(name, pts, [tuple(range(len(pts)))], mat)
    if thick > 0:
        S.solidify(ob, thick)
    return ob


class Face:
    """A panel plane facing aft at centre c, leaned back by tilt (rad), turned by yaw (rad, +
    turns its face towards starboard): u = right along the face, v = up along it, d = out of it."""

    def __init__(self, c, tilt, yaw=0.0):
        self.c = Vector(c)
        self.tilt = tilt
        self.yaw = yaw
        cy, sy = math.cos(yaw), math.sin(yaw)
        self.right = Vector((cy, -sy, 0.0))
        fwd = Vector((sy, cy, 0.0))
        self.up = fwd * math.sin(tilt) + Vector((0, 0, math.cos(tilt)))
        self.n = -fwd * math.cos(tilt) + Vector((0, 0, math.sin(tilt)))

    def p(self, u, v, d=0.0):
        return self.c + self.right * u + self.up * v + self.n * d

    def box(self, name, u, v, d, size, mat, bevel=0.0):
        """size: (width, height along the face, depth out of it); d = depth of its front face."""
        return box(name, self.p(u, v, d - size[2] / 2), (size[0], size[2], size[1]), mat, self.tilt, bevel, -self.yaw)


def gauge(name, face, u, v, r, m, d=0.0):
    """A round instrument: bezel, dial face (gauge texture), glass-ish rim."""
    parts = [cyl(name + "_Bezel", face.p(u, v, d), face.p(u, v, d + 0.018), r * 1.15, segs=16, mat=m["dark"])]
    # dial: a disc with UVs round its centre
    segs = 20
    vs = [face.p(u, v, d + 0.019)]
    for k in range(segs):
        a = 2 * math.pi * k / segs
        vs.append(face.p(u + r * math.cos(a), v + r * math.sin(a), d + 0.019))
    fs = [(0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
    dial = mesh(name + "_Dial", vs, fs, m["gauge"])
    uvl = dial.data.uv_layers.new(name="UVMap")
    for poly in dial.data.polygons:
        for li in poly.loop_indices:
            vi = dial.data.loops[li].vertex_index
            if vi == 0:
                uvl.data[li].uv = (0.5, 0.5)
            else:
                a = 2 * math.pi * (vi - 1) / segs
                uvl.data[li].uv = (0.5 + 0.5 * math.cos(a), 0.5 + 0.5 * math.sin(a))
    return parts, dial


def gauge_panel(name, face, w, h, grid, m, r=0.038, depth=0.08, bevel=0.01):
    """A panel of round gauges. grid: list of rows (top first) of gauge counts or lists of radii
    scales. Returns (solid parts, dial parts)."""
    parts = [face.box(name, 0.0, 0.0, 0.0, (w, h, depth), m["panel"], bevel=bevel)]
    dials = []
    rows = len(grid)
    for i, row in enumerate(grid):
        scales = row if isinstance(row, (list, tuple)) else [1.0] * row
        n = len(scales)
        v = h / 2 - (i + 0.5) * h / rows
        for j, sc in enumerate(scales):
            u = -w / 2 + (j + 0.5) * w / n
            p, dl = gauge("%s_G%d%d" % (name, i, j), face, u, v, r * sc, m, 0.0)
            parts += p
            dials.append(dl)
    return parts, dials


MFD_PAGES = 4     # the game's live page atlas for PIT_ScreenMFD: FLT, TSD, ENG, sight (CockpitPages)


def mfd(name, face, u, v, w, h, m, d=0.0, page=0):
    """A multifunction display: bezel with five soft keys a side and the screen, a quad mapped on
    page `page` of the PIT_ScreenMFD atlas (the game draws the pages live). The screen object is
    named <name>_Screen: keep it out of joins with UV-less boxes. Returns parts."""
    if "mfd_screen" not in m:
        m["mfd_screen"] = S.material("PIT_ScreenMFD", (0.01, 0.025, 0.012), 0.3, emission=(0.001, 0.006, 0.002))
    out = [face.box(name + "_Bezel", u, v, d + 0.025, (w, h, 0.03), m["dark"], bevel=0.006)]
    sw, sh = w - 0.06, h - 0.035
    dd = d + 0.0255
    vs = [face.p(u - sw / 2, v - sh / 2, dd), face.p(u + sw / 2, v - sh / 2, dd),
          face.p(u + sw / 2, v + sh / 2, dd), face.p(u - sw / 2, v + sh / 2, dd)]
    scr = mesh(name + "_Screen", vs, [(0, 1, 2, 3)], m["mfd_screen"])
    uvl = scr.data.uv_layers.new(name="UVMap")
    u0, u1 = page / MFD_PAGES, (page + 1) / MFD_PAGES
    for li, uv in enumerate(((u0, 0), (u1, 0), (u1, 1), (u0, 1))):
        uvl.data[li].uv = uv
    out.append(scr)
    for side in (-1, 1):
        for j in range(5):
            vv = v - sh / 2 + (j + 0.5) * sh / 5
            out.append(face.box("%s_Key%d%d" % (name, side, j), u + side * (w / 2 - 0.016), vv, d + 0.031, (0.014, 0.016, 0.008), m["button"]))
    return out


def switch_row(name, face, u0, u1, v, n, m, d=0.0):
    out = []
    for j in range(n):
        u = u0 + (u1 - u0) * j / max(n - 1, 1)
        out.append(face.box("%s_%d" % (name, j), u, v, d + 0.02, (0.016, 0.016, 0.02), m["button"]))
        out.append(cyl("%s_T%d" % (name, j), face.p(u, v, d + 0.03), face.p(u, v + 0.012, d + 0.05), 0.004, segs=5, mat=m["metal"]))
    return out


# --- seats and crew -------------------------------------------------------------------------------
def seat(name, s, floor, m, yaw=0.0, armour=True, width=0.46):
    """Crew seat at pan centre s facing yaw (rad; 0 = nose, pi/2 = port...). Returns parts."""
    x, y, z = s
    cy, sy = math.cos(yaw), math.sin(yaw)

    def P(fwd, up, lat):
        # lat: + to the occupant's right
        return Vector((x + lat * cy + fwd * -sy, y + fwd * cy + lat * sy, z + up))
    bt = math.radians(-12)
    parts = [
        box(name + "_Pan", P(-0.02, -0.04, 0), (width, 0.46, 0.06), m["seat"], 0, 0.015, yaw),
        box(name + "_Cushion", P(0, -0.005, 0), (width - 0.06, 0.40, 0.05), m["cushion"], 0, 0.02, yaw),
        box(name + "_Back", P(-0.27, 0.36, 0), (width + 0.02, 0.07, 0.70), m["seat"], bt, 0.015, yaw),
        box(name + "_BackPad", P(-0.225, 0.35, 0), (width - 0.08, 0.05, 0.54), m["cushion"], bt, 0.02, yaw),
        box(name + "_Head", P(-0.25, 0.80, 0), (0.26, 0.10, 0.17), m["cushion"], bt, 0.03, yaw),
        box(name + "_Base", P(-0.05, (floor - z) / 2 - 0.04, 0), (0.34, 0.34, max(z - floor - 0.08, 0.04)), m["panel"], 0, 0, yaw),
    ]
    if armour:
        parts.append(box(name + "_Armour", P(-0.33, 0.36, 0), (width + 0.10, 0.05, 0.80), m["armour"], bt, 0.01, yaw))
        for k in (1, -1):
            parts.append(box(name + "_Wing%d" % k, P(-0.08, 0.14, k * (width / 2 + 0.025)), (0.03, 0.40, 0.30), m["armour"], 0, 0.008, yaw))
    for k in (1, -1):
        parts.append(tube(name + "_HeadPost%d" % k, [P(-0.33, 0.62, k * 0.07), P(-0.345, 0.76, k * 0.07), P(-0.27, 0.81, k * 0.07)], 0.013, 6, m["metal"]))
        parts.append(tube(name + "_Strap%d" % k, [P(-0.22, 0.66, k * 0.10), P(-0.12, 0.40, k * 0.12), P(-0.02, 0.10, k * 0.06)], 0.017, 5, m["strap"]))
    parts.append(tube(name + "_Lap", [P(-0.10, 0.02, -0.22), P(0.02, 0.10, 0), P(-0.10, 0.02, 0.22)], 0.017, 5, m["strap"]))
    return parts


def crew(name, s, floor, m, hands, yaw=0.0, russian=False, legs=0.60):
    """A seated aviator at seat pan s facing yaw. hands: ((fwd, up, lat) right, (fwd, up, lat) left)
    relative to the seat pan (lat + = his right). Returns one joined object."""
    x, y, z = s
    cy, sy = math.cos(yaw), math.sin(yaw)

    def Q(fwd, up, lat):
        return Vector((x + lat * cy + fwd * -sy, y + fwd * cy + lat * sy, z + up))
    suit = m["flight_suit_ru"] if russian else m["flight_suit"]
    helmet = m["helmet_ru"] if russian else m["helmet"]
    parts = []
    for k in (1, -1):
        hip, knee, foot = (0.0, 0.10, k * 0.11), (0.44, 0.13, k * 0.12), (legs, floor - z + 0.07, k * 0.13)
        parts.append(tube(name + "_Thigh%d" % k, [Q(*hip), Q(*knee)], 0.075, 10, suit))
        parts.append(tube(name + "_Shin%d" % k, [Q(*knee), Q(*foot)], 0.058, 10, suit))
        parts.append(tube(name + "_Boot%d" % k, [Q(foot[0] - 0.05, foot[1], foot[2]), Q(foot[0] + 0.16, foot[1] - 0.02, foot[2])], 0.055, 8, m["dark"]))
    parts.append(tube(name + "_Torso", [Q(0.0, 0.12, 0), Q(-0.06, 0.55, 0)], 0.17, 12, suit, radii=[0.16, 0.19]))
    parts.append(tube(name + "_Vest", [Q(0.04, 0.22, 0), Q(-0.02, 0.50, 0)], 0.2, 12, m["canvas"], radii=[0.19, 0.21]))
    parts.append(tube(name + "_Shoulders", [Q(-0.06, 0.56, -0.2), Q(-0.06, 0.56, 0.2)], 0.09, 10, suit))
    parts.append(tube(name + "_Neck", [Q(-0.06, 0.58, 0), Q(-0.04, 0.70, 0)], 0.05, 8, m["skin_face"]))
    parts.append(sphere(name + "_Head", Q(-0.03, 0.80, 0), 0.10, m["skin_face"], 14, 8))
    parts.append(sphere(name + "_Helmet", Q(-0.05, 0.83, 0), 0.13, helmet, 16, 8, scale=(0.95, 1.0, 0.95)))
    parts.append(tube(name + "_Visor", [Q(0.07, 0.86, -0.09), Q(0.09, 0.86, 0.0), Q(0.07, 0.86, 0.09)], 0.03, 8, m["dark"]))
    for k, hand in zip((1, -1), hands):
        sh = (-0.06, 0.54, k * 0.21)
        el = ((sh[0] + hand[0]) / 2 - 0.08, (sh[1] + hand[1]) / 2 - 0.12, k * 0.25)
        parts.append(tube(name + "_Arm%d" % k, [Q(*sh), Q(*el)], 0.05, 8, suit))
        parts.append(tube(name + "_Fore%d" % k, [Q(*el), Q(*hand)], 0.042, 8, suit))
        parts.append(sphere(name + "_Hand%d" % k, Q(*hand), 0.045, m["dark"], 8, 6))
    return S.join(name, parts)


def eye_of(s, yaw=0.0):
    """Where a crewman's eyes are for a seat pan at s (0.12 ahead of and 0.80 above it)."""
    return Vector((s[0] - math.sin(yaw) * 0.12, s[1] + math.cos(yaw) * 0.12, s[2] + 0.80))


def controls(name, s, floor, m, root, collective_side=-1, cyc_len=None):
    """Cyclic (own node <name>_Cyclic pivoting at its floor boot), collective (<name>_Collective,
    pivot at its aft end), pedals (static). Returns (static parts, cyclic node, collective node)."""
    parts = []
    base = Vector((s[0], s[1] + 0.36, floor + 0.01))
    top = Vector((s[0], s[1] + 0.42, s[2] + 0.18))
    parts.append(cyl(name + "_Boot", base, base + Vector((0, 0, 0.07)), 0.055, 0.035, segs=10, mat=m["dark"]))
    stick = [cyl(name + "_CycStick", base, top, 0.014, segs=8, mat=m["metal"]),
             cyl(name + "_CycGrip", top, top + Vector((0, 0.02, 0.13)), 0.022, 0.026, segs=10, mat=m["dark"]),
             sphere(name + "_CycTrig", top + Vector((0, 0.03, 0.09)), 0.012, m["red"], 6, 4)]
    cyc = S.join(name + "_Cyclic", stick)
    piv = S.empty(name + "_CyclicPivot", base, root, 0.05)
    S.parent_keep(cyc, piv)
    c0 = Vector((s[0] + collective_side * 0.30, s[1] - 0.12, s[2] + 0.02))
    c1 = Vector((s[0] + collective_side * 0.30, s[1] + 0.28, s[2] + 0.12))
    lever = [cyl(name + "_CollArm", c0, c1, 0.017, segs=8, mat=m["metal"]),
             box(name + "_CollHead", c1 + Vector((0, 0.03, 0.01)), (0.06, 0.09, 0.06), m["dark"], bevel=0.01)]
    col = S.join(name + "_Collective", lever)
    cpiv = S.empty(name + "_CollectivePivot", c0, root, 0.05)
    S.parent_keep(col, cpiv)
    parts.append(box(name + "_CollBase", c0, (0.06, 0.08, 0.06), m["dark"]))
    for k in (1, -1):
        parts.append(box(name + "_Pedal%d" % k, (s[0] + k * 0.14, s[1] + 0.70, floor + 0.12), (0.09, 0.03, 0.17), m["dark"], math.radians(-20)))
    return parts, piv, cpiv


def control_clips(cyclics, collectives):
    """Key the cyclic and collective clips (frame 1..61; the cyclic's centred at frame 31)."""
    for p in cyclics:
        S.clip(p, "Cyclic_Pitch", [(1, -0.18), (61, 0.18)], index=0)
        S.clip(p, "Cyclic_Roll", [(1, -0.18), (61, 0.18)], index=1)
    for p in collectives:
        S.clip(p, "Collective", [(1, 0.0), (61, 0.30)], index=0)


def troop_bench(name, x, y0, y1, z, m, facing=1, back=True):
    """A long canvas troop bench along Y at x, seat height z, backs against the wall (facing
    +1 = towards starboard)."""
    parts = [box(name + "_Seat", (x, (y0 + y1) / 2, z - 0.02), (0.40, y1 - y0, 0.05), m["canvas"], bevel=0.01)]
    parts.append(tube(name + "_Rail", [(x + facing * 0.19, y0, z - 0.03), (x + facing * 0.19, y1, z - 0.03)], 0.016, 6, m["metal"]))
    parts.append(tube(name + "_RailB", [(x - facing * 0.19, y0, z - 0.03), (x - facing * 0.19, y1, z - 0.03)], 0.016, 6, m["metal"]))
    n = max(2, int((y1 - y0) / 0.7) + 1)
    for i in range(n):
        yy = y0 + (y1 - y0) * i / (n - 1)
        # legs under the back edge, so the troops' shins never meet them
        parts.append(cyl(name + "_Leg%d" % i, (x - facing * 0.15, yy, z - 0.05), (x - facing * 0.15, yy, z - 0.42), 0.014, segs=6, mat=m["metal"]))
    if back:
        parts.append(box(name + "_Back", (x - facing * 0.20, (y0 + y1) / 2, z + 0.30), (0.04, y1 - y0, 0.50), m["canvas"], bevel=0.01))
    return parts
