"""Build the AH-6J / MH-6J Little Bird (MD 500/530 family) from scratch with Blender's Python API.

Run headless with the bpy wheel (no Blender install needed):
    python -m venv /tmp/bpyenv && /tmp/bpyenv/bin/pip install bpy==5.3.1
    /tmp/bpyenv/bin/python tools/littlebird/build_littlebird.py models/littlebird.glb
    LB_BLEND=/tmp/littlebird.blend ... also saves a .blend to look at and steer.

Reference: drawingdatabase.com "MD Helicopters MH-6 Little Bird" sheet (side/top/front, 1:72).
Measured off the sheet at 79 px per metre (the fuselage length, 7.50 m, matches the MH-6 spec),
then turned into the profile tables below. The sheet shows the six-blade MH-6M; this model is
the J the person asked for (box art): five-blade main rotor, two-blade tail rotor, same airframe.

Axes as the other aircraft: nose +Y, Z up, +X starboard, mast on Y=0, ground at Z=0.
One airframe, two fits (game hides one or the other):
    LB_AH6  - two M134 miniguns (inboard) and two 7-tube 2.75 in rocket pods (outboard)
    LB_MH6  - outboard benches, three troops a side (the game seats its soldiers there)
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

OUT = sys.argv[-1] if sys.argv[-1].endswith(".glb") else "models/littlebird.glb"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
scene.frame_start, scene.frame_end = 1, 61

# --------------------------------------------------------------------------------------------
# materials
def mat(name, rgb, rough=0.55, metal=0.0, alpha=1.0, emit=None, double=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
        m.surface_render_method = 'BLENDED'
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 3.0
    m.use_backface_culling = not double
    return m

M_BODY = mat("LB_Paint", (0.055, 0.058, 0.062), 0.62)          # Night Stalkers black-grey
M_FRAME = mat("LB_Frame", (0.025, 0.026, 0.028), 0.5)
M_GLASS = mat("LB_Glass", (0.10, 0.13, 0.14), 0.05, alpha=0.24)
M_METAL = mat("LB_Metal", (0.22, 0.22, 0.23), 0.35, 0.8)
M_DARK = mat("LB_DarkMetal", (0.05, 0.05, 0.05), 0.4, 0.6)
M_ROTOR = mat("LB_Blade", (0.04, 0.04, 0.045), 0.5)
M_INT = mat("LB_Interior", (0.16, 0.165, 0.17), 0.8)
M_SEAT = mat("LB_Seat", (0.10, 0.11, 0.09), 0.9)
M_PANEL = mat("LB_Panel", (0.03, 0.03, 0.03), 0.6)
M_OD = mat("LB_OliveDrab", (0.11, 0.12, 0.07), 0.7)
M_FLIGHTSUIT = mat("LB_FlightSuit", (0.20, 0.21, 0.15), 0.9)
M_HELMET = mat("LB_Helmet", (0.09, 0.10, 0.08), 0.5)
M_VISOR = mat("LB_Visor", (0.02, 0.02, 0.02), 0.1)
M_SKIN = mat("LB_Skin", (0.55, 0.38, 0.28), 0.7)
M_RED = mat("LB_NavRed", (0.8, 0.02, 0.02), 0.3, emit=(1, 0.05, 0.05))
M_GREEN = mat("LB_NavGreen", (0.02, 0.8, 0.1), 0.3, emit=(0.05, 1, 0.2))
M_WHITE = mat("LB_NavWhite", (0.9, 0.9, 0.9), 0.3, emit=(1, 1, 1))
M_FLASH = mat("LB_Flash", (1.0, 0.7, 0.3), 0.5, emit=(1.0, 0.65, 0.25))
M_STENCIL = mat("LB_Stencil", (0.20, 0.20, 0.19), 0.7)
M_DIAL = None    # made with the dial atlas below

objects = {}

def new_obj(name, me, parent=None):
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    if parent is not None:
        o.parent = parent
    objects[name] = o
    return o

def empty(name, loc=(0, 0, 0), parent=None, size=0.1):
    o = bpy.data.objects.new(name, None)
    o.empty_display_size = size
    scene.collection.objects.link(o)
    o.location = loc
    if parent is not None:
        o.parent = parent
    objects[name] = o
    return o

class MB:
    """Collects geometry for one object: verts, faces, per-face material index, smooth flags."""
    def __init__(self):
        self.v, self.f, self.m, self.s, self.mats = [], [], [], [], []
    def mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)
    def add(self, verts, faces, m, smooth=True):
        o = len(self.v)
        self.v += [tuple(p) for p in verts]
        k = self.mi(m)
        for fc in faces:
            self.f.append(tuple(i + o for i in fc))
            self.m.append(k)
            self.s.append(smooth)
    def build(self, name, parent=None, origin=None):
        me = bpy.data.meshes.new(name)
        vs = self.v
        if origin is not None:
            vs = [(p[0] - origin[0], p[1] - origin[1], p[2] - origin[2]) for p in vs]
        me.from_pydata(vs, [], self.f)
        for m in self.mats:
            me.materials.append(m)
        for i, p in enumerate(me.polygons):
            p.material_index = self.m[i]
            p.use_smooth = self.s[i]
        me.validate()
        o = new_obj(name, me, parent)
        if origin is not None:
            o.location = origin
        return o

# ---- primitive helpers (all return verts, faces) -------------------------------------------
def frame_from(axis):
    a = Vector(axis).normalized()
    t = Vector((0, 0, 1)) if abs(a.z) < 0.9 else Vector((1, 0, 0))
    u = a.cross(t).normalized()
    w = a.cross(u).normalized()
    return a, u, w

def tube(points, radius, seg=10, cap=True, radii=None, ellipse=(1.0, 1.0)):
    """A tube along a polyline. radii: per-point radius. ellipse scales the cross-section."""
    pts = [Vector(p) for p in points]
    V, F = [], []
    n = len(pts)
    prev_u = None
    for i, p in enumerate(pts):
        if i == 0:
            d = pts[1] - pts[0]
        elif i == n - 1:
            d = pts[-1] - pts[-2]
        else:
            d = (pts[i + 1] - pts[i]).normalized() + (pts[i] - pts[i - 1]).normalized()
        a, u, w = frame_from(d)
        if prev_u is not None:
            # parallel transport so the tube doesn't twist
            u = (prev_u - a * prev_u.dot(a)).normalized()
            w = a.cross(u).normalized()
        prev_u = u
        r = radii[i] if radii else radius
        for j in range(seg):
            th = 2 * math.pi * j / seg
            V.append(p + u * (math.cos(th) * r * ellipse[0]) + w * (math.sin(th) * r * ellipse[1]))
    for i in range(n - 1):
        for j in range(seg):
            a0, a1 = i * seg + j, i * seg + (j + 1) % seg
            F.append((a0, a1, a1 + seg, a0 + seg))
    if cap:
        F.append(tuple(range(seg - 1, -1, -1)))
        F.append(tuple((n - 1) * seg + j for j in range(seg)))
    return V, F

def cyl(p0, p1, r, seg=12, cap=True):
    return tube([p0, p1], r, seg, cap)

def box(c, size, rot=None):
    cx, cy, cz = c
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
    V = [Vector((x, y, z)) for x in (-sx, sx) for y in (-sy, sy) for z in (-sz, sz)]
    if rot is not None:
        R = Euler(rot).to_matrix()
        V = [R @ v for v in V]
    V = [v + Vector(c) for v in V]
    F = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return V, F

def sphere(c, r, seg=12, rings=8, scale=(1, 1, 1)):
    V, F = [], []
    for i in range(1, rings):
        ph = math.pi * i / rings
        for j in range(seg):
            th = 2 * math.pi * j / seg
            V.append(Vector((c[0] + r * scale[0] * math.sin(ph) * math.cos(th),
                             c[1] + r * scale[1] * math.sin(ph) * math.sin(th),
                             c[2] + r * scale[2] * math.cos(ph))))
    top = len(V); V.append(Vector((c[0], c[1], c[2] + r * scale[2])))
    bot = len(V); V.append(Vector((c[0], c[1], c[2] - r * scale[2])))
    for i in range(rings - 2):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            F.append((a, b, b + seg, a + seg))
    for j in range(seg):
        F.append((top, (j + 1) % seg, j))
        b0 = (rings - 2) * seg
        F.append((bot, b0 + j, b0 + (j + 1) % seg))
    return V, F

def xform(VF, M):
    V, F = VF
    return [M @ Vector(v) for v in V], F

def slab(outline, thick, axis='x', center=0.0):
    """An extruded flat polygon (fins, plates). outline in the plane normal to `axis`."""
    n = len(outline)
    V = []
    for s in (-0.5, 0.5):
        for (a, b) in outline:
            if axis == 'x':
                V.append(Vector((center + s * thick, a, b)))
            elif axis == 'z':
                V.append(Vector((a, b, center + s * thick)))
            else:
                V.append(Vector((a, center + s * thick, b)))
    F = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        F.append((i, j, n + j, n + i))
    return V, F

def airfoil_fin(root_le, root_te, tip_le, tip_te, t_root, t_tip, axis='x', center=0.0, n=8):
    """A tapered fin with a symmetric airfoil section between two chords given in 2D (a, b)."""
    # section: thickness distribution of a NACA 00xx along the chord
    def th(u):
        return 5 * (0.2969 * math.sqrt(u) - 0.126 * u - 0.3516 * u * u + 0.2843 * u ** 3 - 0.1036 * u ** 4)
    us = [0.5 * (1 - math.cos(math.pi * k / n)) for k in range(n + 1)]
    V, F = [], []
    for (le, te, t) in ((root_le, root_te, t_root), (tip_le, tip_te, t_tip)):
        ring = []
        for u in us:                          # upper side, le -> te
            ring.append((u, th(u) * t / 2))
        for u in reversed(us[1:-1]):          # lower side, te -> le
            ring.append((u, -th(u) * t / 2))
        for (u, s) in ring:
            a = le[0] + (te[0] - le[0]) * u
            b = le[1] + (te[1] - le[1]) * u
            if axis == 'x':
                V.append(Vector((center + s, a, b)))
            else:   # horizontal surface: (a, b) = (x, y), thickness along z
                V.append(Vector((a, b, center + s)))
    m = len(V) // 2
    for i in range(m):
        j = (i + 1) % m
        F.append((i, j, m + j, m + i))
    F.append(tuple(range(m - 1, -1, -1)))
    F.append(tuple(range(m, 2 * m)))
    return V, F

# --------------------------------------------------------------------------------------------
# the fuselage: a loft of superellipse sections
# (y, z_top, z_bottom, half_width) off the blueprint; see the module docstring for the scale
PROF = [
    (2.140, 1.060, 1.060, 0.000),
    (2.128, 1.200, 0.950, 0.165),
    (2.100, 1.300, 0.900, 0.250),
    (2.050, 1.410, 0.845, 0.340),
    (1.990, 1.550, 0.790, 0.420),
    (1.920, 1.640, 0.750, 0.490),
    (1.800, 1.730, 0.690, 0.560),
    (1.670, 1.820, 0.630, 0.610),
    (1.540, 1.900, 0.570, 0.645),
    (1.420, 1.960, 0.510, 0.670),
    (1.290, 2.030, 0.470, 0.690),
    (1.160, 2.070, 0.430, 0.700),
    (0.970, 2.100, 0.385, 0.700),
    (0.780, 2.120, 0.360, 0.700),
    (0.470, 2.120, 0.350, 0.700),
    (0.200, 2.110, 0.350, 0.700),
    (-0.050, 2.090, 0.360, 0.690),
    (-0.300, 2.070, 0.370, 0.670),
    (-0.550, 2.040, 0.400, 0.625),
    (-0.800, 2.010, 0.460, 0.560),
    (-1.050, 1.980, 0.540, 0.500),
    (-1.300, 1.950, 0.630, 0.440),
    (-1.550, 1.920, 0.740, 0.370),
    (-1.800, 1.890, 0.880, 0.290),
    (-1.950, 1.875, 1.060, 0.225),
    (-2.100, 1.860, 1.270, 0.180),
    (-2.300, 1.845, 1.420, 0.150),
    (-2.450, 1.836, 1.548, 0.134),
    (-2.600, 1.820, 1.540, 0.130),
    (-3.000, 1.776, 1.518, 0.120),
    (-3.500, 1.720, 1.491, 0.107),
    (-4.000, 1.665, 1.464, 0.095),
    (-4.410, 1.619, 1.442, 0.084),
    (-4.900, 1.565, 1.415, 0.072),   # boom -2.6 .. -4.9 is a straight cone
    (-5.050, 1.545, 1.430, 0.058),
    (-5.110, 1.510, 1.462, 0.030),
    (-5.125, 1.486, 1.486, 0.000),
]
Y_TIP, Y_TAIL = PROF[0][0], PROF[-1][0]

def pchip(xs, ys):
    """Monotone cubic interpolation (Fritsch-Carlson); xs descending is fine."""
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, n - 1):
        if d[i - 1] * d[i] <= 0:
            m[i] = 0.0
        else:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
    def f(x):
        if (x - xs[0]) * (x - xs[-1]) > 0:
            x = xs[0] if abs(x - xs[0]) < abs(x - xs[-1]) else xs[-1]
        for i in range(n - 1):
            if (x - xs[i]) * (x - xs[i + 1]) <= 0:
                t = (x - xs[i]) / h[i]
                h00 = 2 * t ** 3 - 3 * t ** 2 + 1
                h10 = t ** 3 - 2 * t ** 2 + t
                h01 = -2 * t ** 3 + 3 * t ** 2
                h11 = t ** 3 - t ** 2
                return h00 * ys[i] + h10 * h[i] * m[i] + h01 * ys[i + 1] + h11 * h[i] * m[i + 1]
        return ys[-1]
    return f

_ys = [p[0] for p in PROF][::-1]
ZT = pchip(_ys, [p[1] for p in PROF][::-1])
ZB = pchip(_ys, [p[2] for p in PROF][::-1])
HW = pchip(_ys, [p[3] for p in PROF][::-1])

def NEXP(y):
    """Superellipse exponent: fuller (boxier) through the cabin, round on the boom and nose tip."""
    if y > 1.95:
        return 2.0 + 0.45 * (Y_TIP - y) / (Y_TIP - 1.95)
    if y < -2.4:
        return 2.0
    if y < -1.6:
        return 2.45 - 0.45 * (-1.6 - y) / 0.8
    return 2.45

def ZW(y):
    k = 0.47 if y > -2.0 else 0.47 + 0.03 * min(1.0, (-2.0 - y) / 0.6)
    return ZB(y) + k * (ZT(y) - ZB(y))

def boom_ring(y0, n):
    """Skin ring square to the boom's centre line (not to the ground) at station y0."""
    cz = lambda y: (ZT(y) + ZB(y)) * 0.5
    slope = (cz(y0 - 0.15) - cz(y0 + 0.15)) / -0.30   # dz/dy of the centre line
    pts = []
    for k in range(n):
        th = 2 * math.pi * k / n
        y = y0
        for _ in range(4):
            p = section(y, th)
            y = y0 - slope * (p.z - cz(y0))
        pts.append(section(y, th))
    return pts

def spow(v, e):
    return math.copysign(abs(v) ** e, v)

def section(y, th):
    """Point on the skin at station y, angle th (0 = top, pi/2 = starboard, pi = belly)."""
    n = NEXP(y)
    w, zt, zb, zw = HW(y), ZT(y), ZB(y), ZW(y)
    c, s = math.cos(th), math.sin(th)
    x = w * spow(s, 2 / n)
    if c >= 0:
        z = zw + (zt - zw) * spow(c, 2 / n)
    else:
        z = zw + (zw - zb) * spow(c, 2 / n)
    return Vector((x, y, z))

def field(p):
    """Implicit skin: < 1 inside, 1 on the skin, > 1 outside (for normals and projections)."""
    y = min(max(p.y, Y_TAIL + 1e-4), Y_TIP - 1e-4)
    n = NEXP(y)
    w, zt, zb, zw = max(HW(y), 1e-4), ZT(y), ZB(y), ZW(y)
    h = (zt - zw) if p.z >= zw else (zw - zb)
    return (abs(p.x) / w) ** n + (abs(p.z - zw) / max(h, 1e-4)) ** n

def normal_at(p):
    e = 1e-4
    g = Vector(((field(p + Vector((e, 0, 0))) - field(p - Vector((e, 0, 0)))),
                (field(p + Vector((0, e, 0))) - field(p - Vector((0, e, 0)))),
                (field(p + Vector((0, 0, e))) - field(p - Vector((0, 0, e))))))
    return g.normalized() if g.length > 0 else Vector((0, 0, 1))

def side_x(y, z, sign=1):
    """Skin x at station y, height z (side surfaces)."""
    n = NEXP(y)
    w, zt, zb, zw = HW(y), ZT(y), ZB(y), ZW(y)
    h = (zt - zw) if z >= zw else (zw - zb)
    q = min(abs(z - zw) / max(h, 1e-5), 1.0)
    return sign * w * max(0.0, 1 - q ** n) ** (1 / n)

def top_z(y, x):
    n = NEXP(y)
    w, zt, zw = HW(y), ZT(y), ZW(y)
    q = min(abs(x) / max(w, 1e-5), 1.0)
    return zw + (zt - zw) * max(0.0, 1 - q ** n) ** (1 / n)

def bottom_z(y, x):
    n = NEXP(y)
    w, zb, zw = HW(y), ZB(y), ZW(y)
    q = min(abs(x) / max(w, 1e-5), 1.0)
    return zw - (zw - zb) * max(0.0, 1 - q ** n) ** (1 / n)

def front_y(x, z, y_min=0.0):
    """Frontmost station whose section holds (x, z): the skin point seen from straight ahead."""
    lo, hi = y_min, Y_TIP
    # scan back from the tip for the first station that contains the point
    y = Y_TIP - 0.001
    step = 0.01
    while y > lo and field(Vector((x, y, z))) > 1.0:
        y -= step
    if y <= lo:
        return None
    a, b = y, y + step     # a inside, b outside
    for _ in range(30):
        m = 0.5 * (a + b)
        if field(Vector((x, m, z))) > 1.0:
            b = m
        else:
            a = m
    return 0.5 * (a + b)

# ---- regions on the skin (signed distances in a 2D projection; negative = inside) -----------
def sd_poly(p, poly):
    """Signed distance from 2D point p to a polygon (negative inside)."""
    d = 1e9
    inside = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        ex, ey = b[0] - a[0], b[1] - a[1]
        wx, wy = p[0] - a[0], p[1] - a[1]
        t = max(0.0, min(1.0, (wx * ex + wy * ey) / (ex * ex + ey * ey)))
        dx, dy = wx - ex * t, wy - ey * t
        d = min(d, math.hypot(dx, dy))
        if (a[1] > p[1]) != (b[1] > p[1]):
            xi = a[0] + (p[1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1])
            if p[0] < xi:
                inside = not inside
    return -d if inside else d

def round_poly(poly, r, seg=5):
    """Round every corner of a polygon with radius r (polygon given CCW or CW)."""
    out = []
    n = len(poly)
    for i in range(n):
        p0, p1, p2 = Vector(poly[i - 1]), Vector(poly[i]), Vector(poly[(i + 1) % n])
        a, b = (p0 - p1).normalized(), (p2 - p1).normalized()
        ang = math.acos(max(-1, min(1, a.dot(b))))
        dd = r / math.tan(ang / 2) if ang > 1e-3 else 0
        dd = min(dd, (p0 - p1).length * 0.45, (p2 - p1).length * 0.45)
        s, e = p1 + a * dd, p1 + b * dd
        for k in range(seg + 1):
            t = k / seg
            q = (1 - t) ** 2 * s + 2 * (1 - t) * t * p1 + t * t * e
            out.append((q.x, q.y))
    return out

# front door opening (no doors fitted: Little Birds fly with the cockpit doors off), side (y, z)
FRONT_DOOR = round_poly([(1.45, 0.80), (1.52, 1.25), (1.45, 1.70), (1.30, 2.00), (0.37, 2.00), (0.66, 0.80)], 0.10)
# rear door: outline (seam) and its window
REAR_DOOR = round_poly([(0.62, 0.78), (0.30, 2.02), (-0.27, 2.02), (-0.27, 0.78)], 0.06)
REAR_WIN = round_poly([(0.53, 1.02), (0.30, 1.86), (-0.18, 1.86), (-0.18, 1.02)], 0.10)
Y_ROOF_REAR = 0.37            # rear edge of the overhead glazing
X_ROOF = 0.40                 # half width of the overhead glazing
Z_BAR = 1.51                  # horizontal canopy bar
Z_CHIN = 0.78                 # bottom of the chin windows
X_KEEL = 0.11                 # the opaque centre strip between the chin windows

def door_front_y(z):
    """The door opening's front edge at height z (the canopy's side boundary)."""
    best = None
    pts = FRONT_DOOR
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        if (a[1] - z) * (b[1] - z) <= 0 and a[1] != b[1]:
            y = a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1])
            best = y if best is None else max(best, y)
    return best if best is not None else 1.45

def classify(p):
    """'hole', 'glass' or 'body' for a skin point."""
    side = abs(p.x) > 0.25 and p.z > 0.6
    if side and sd_poly((p.y, p.z), FRONT_DOOR) < 0:
        return "hole"
    if side and sd_poly((p.y, p.z), REAR_WIN) < 0:
        return "doorglass"
    if side and sd_poly((p.y, p.z), REAR_DOOR) < 0:
        return "door"
    # nose glazing
    if p.y > 0.3 and p.z > Z_CHIN:
        if not (abs(p.x) < X_KEEL and p.z < Z_BAR) and p.y > door_front_y(min(max(p.z, 0.81), 1.99)):
            return "glass"
        if abs(p.x) < X_ROOF and p.y > Y_ROOF_REAR and p.z > 1.85:
            return "glass"
    return "body"

# signed distance functions for the region borders, used to straighten the stair-steps
def border_fns(p):
    out = [lambda q: sd_poly((q.y, q.z), FRONT_DOOR),
           lambda q: sd_poly((q.y, q.z), REAR_WIN),
           lambda q: sd_poly((q.y, q.z), REAR_DOOR),
           lambda q: q.z - Z_CHIN,
           lambda q: abs(q.x) - X_KEEL,
           lambda q: q.z - Z_BAR,
           lambda q: abs(q.x) - X_ROOF,
           lambda q: q.y - Y_ROOF_REAR,
           lambda q: q.y - door_front_y(min(max(q.z, 0.81), 1.99))]
    return out

# ---- mesh the skin --------------------------------------------------------------------------
def stations():
    ys = []
    y = Y_TIP
    while y > Y_TAIL:
        ys.append(y)
        if y > 2.0:
            dy = 0.012
        elif y > -0.45:
            dy = 0.035
        elif y > -2.7:
            dy = 0.06
        else:
            dy = 0.12
        y -= dy
    ys.append(Y_TAIL)
    return ys

YS = stations()
NTH = 88
grid_param = []          # per vertex (y, th)
grid = []
for i, y in enumerate(YS):
    for j in range(NTH):
        th = 2 * math.pi * j / NTH
        grid_param.append([y, th])
        grid.append(section(y, th))

def vid(i, j):
    return i * NTH + (j % NTH)

faces = []
for i in range(len(YS) - 1):
    for j in range(NTH):
        faces.append((vid(i, j), vid(i, j + 1), vid(i + 1, j + 1), vid(i + 1, j)))

cls = []
for f in faces:
    c = sum((grid[k] for k in f), Vector()) / 4
    cls.append(classify(c))

# straighten region borders: move border vertices onto the nearest border curve, in (y, th)
vert_classes = {}
for fi, f in enumerate(faces):
    for k in f:
        vert_classes.setdefault(k, set()).add(cls[fi])
fns = border_fns(None)

def snap(k):
    y, th = grid_param[k]
    for _ in range(3):
        p = section(y, th)
        vals = [abs(fn(p)) for fn in fns]
        order = sorted(range(len(fns)), key=lambda i: vals[i])
        for fi in order[:2 if len(vert_classes[k]) > 2 else 1]:
            fn = fns[fi]
            for _ in range(6):
                p = section(y, th)
                g0 = fn(p)
                if abs(g0) < 1e-4:
                    break
                e = 1e-4
                gy = (fn(section(y + e, th)) - fn(section(y - e, th))) / (2 * e)
                gt = (fn(section(y, th + e)) - fn(section(y, th - e))) / (2 * e)
                gg = gy * gy + gt * gt
                if gg < 1e-10:
                    break
                y -= g0 * gy / gg
                th -= g0 * gt / gg
                y = min(max(y, Y_TAIL + 0.01), Y_TIP - 0.01)
    grid_param[k] = [y, th]
    grid[k] = section(y, th)

for k, cs in vert_classes.items():
    if len(cs) > 1:
        snap(k)

body = MB()
glass = MB()
body.add(grid, [f for f, c in zip(faces, cls) if c == "body"], M_BODY)
glass.add(grid, [f for f, c in zip(faces, cls) if c == "glass"], M_GLASS)
# rear doors are separate (fitted on the MH-6, off on the AH-6 so its ammo cans show)
door_mb = MB()
door_mb.add(grid, [f for f, c in zip(faces, cls) if c == "door"], M_BODY)
door_glass_mb = MB()
door_glass_mb.add(grid, [f for f, c in zip(faces, cls) if c == "doorglass"], M_GLASS)
# cap the nose tip and the tail-cone end
tipc = len(body.v)
body.add([section(Y_TIP + 0.004, 0) * 0 + Vector((0, Y_TIP + 0.003, 1.06))], [], M_BODY)
body.f += [(tipc, vid(0, j + 1), vid(0, j)) for j in range(NTH)]
body.m += [0] * NTH; body.s += [True] * NTH
endc = len(body.v)
body.add([Vector((0, Y_TAIL - 0.003, 1.486))], [], M_BODY)
last = len(YS) - 1
body.f += [(endc, vid(last, j), vid(last, j + 1)) for j in range(NTH)]
body.m += [0] * NTH; body.s += [True] * NTH

ROOT = empty("LITTLEBIRD", size=0.5)
o_body = body.build("LB_Body", ROOT)
o_glass = glass.build("LB_Glass", ROOT)
o_glass.data.polygons.foreach_set("use_smooth", [True] * len(o_glass.data.polygons))
# push the glass a hair inward so the frames sit proud of it
for v in o_glass.data.vertices:
    v.co -= normal_at(Vector(v.co)) * 0.003

# ---- frames: strips laid on the skin --------------------------------------------------------
frames = MB()

def strip(points, width=0.03, lift=0.005, m=None, crown=0.003, closed=False, mb=None):
    """A flat, slightly crowned strip following skin points."""
    m = m or M_FRAME
    pts = [Vector(p) for p in points]
    if len(pts) < 2:
        return
    V, F = [], []
    n = len(pts)
    for i, p in enumerate(pts):
        nrm = normal_at(p)
        if closed:
            t = pts[(i + 1) % n] - pts[i - 1]
        else:
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        s = t.cross(nrm).normalized() * width * 0.5
        V += [p + nrm * (lift * 0.4) - s, p + nrm * (lift + crown), p + nrm * (lift * 0.4) + s]
    for i in range(n - 1 + (1 if closed else 0)):
        a, b = i * 3, ((i + 1) % n) * 3
        F += [(a, a + 1, b + 1, b), (a + 1, a + 2, b + 2, b + 1)]
    (mb or frames).add(V, F, m)

def rim(poly2d, sign, depth=0.05, width=0.035):
    """The door opening's edge: a frame on the skin plus a return into the opening."""
    pts = []
    n = len(poly2d)
    # resample the outline evenly
    P = [Vector(p) for p in poly2d]
    L = [(P[(i + 1) % n] - P[i]).length for i in range(n)]
    tot = sum(L)
    k = max(24, int(tot / 0.03))
    acc, seg, out = 0.0, 0, []
    for s in range(k):
        d = tot * s / k
        while acc + L[seg] < d:
            acc += L[seg]; seg += 1
        t = (d - acc) / L[seg]
        q = P[seg].lerp(P[(seg + 1) % n], t)
        out.append(q)
    V, F = [], []
    for i, q in enumerate(out):
        p = Vector((side_x(q.x, q.y, sign), q.x, q.y))
        nrm = normal_at(p)
        nxt, prv = out[(i + 1) % k], out[i - 1]
        t2 = (nxt - prv).normalized()
        out2 = Vector((t2.y, -t2.x))      # outward in (y, z) for a CCW... sign fixed below
        if sd_poly(q + out2 * 0.01, poly2d) < 0:
            out2 = -out2
        qo = q + out2 * width
        po = Vector((side_x(qo.x, qo.y, sign), qo.x, qo.y))
        inward = -nrm
        V += [po + normal_at(po) * 0.004, p + nrm * 0.010, p + inward * depth, p + inward * depth - Vector((0, out2.x, out2.y)) * 0.0]
    for i in range(k):
        a, b = i * 4, ((i + 1) % k) * 4
        F += [(a, b, b + 1, a + 1), (a + 1, b + 1, b + 2, a + 2)]
    frames.add(V, F, M_FRAME)

for sg in (1, -1):
    rim(FRONT_DOOR, sg)
    rim(REAR_DOOR, sg, width=0.02)

def sample_poly(poly, step=0.03):
    P = [Vector(p) for p in poly]
    out = []
    n = len(P)
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]
        k = max(1, int((b - a).length / step))
        for s in range(k):
            out.append(a.lerp(b, s / k))
    return out

for sg in (1, -1):
    # rear door window frame and the door seam
    strip([Vector((side_x(q.x, q.y, sg), q.x, q.y)) for q in sample_poly(REAR_WIN)], 0.04, closed=True, mb=door_mb)
    strip([Vector((side_x(q.x, q.y, sg), q.x, q.y)) for q in sample_poly(REAR_DOOR)], 0.012, lift=0.002, crown=0.002, closed=True)
    # canopy: the horizontal bar and the chin-window sill, from the door edge round to the keel
    for zz, wd in ((Z_BAR, 0.035), (Z_CHIN, 0.04)):
        yd = door_front_y(min(max(zz, 0.81), 1.99))
        xs = side_x(yd, zz)
        pts = []
        for k in range(40):
            x = sg * (abs(xs) - (abs(xs) - (X_KEEL if zz < Z_BAR else 0.0)) * k / 39)
            yy = front_y(x, zz, 0.5)
            if yy is None:
                continue
            yy = max(yy, yd) if abs(x) > abs(xs) * 0.98 else yy
            pts.append(Vector((x, yy, zz)))
        strip(pts, wd)
    # the keel strip edges below the bar
    pts = []
    for k in range(20):
        zz = Z_CHIN + (Z_BAR - Z_CHIN) * k / 19
        yy = front_y(sg * X_KEEL, zz, 0.5)
        if yy:
            pts.append(Vector((sg * X_KEEL, yy, zz)))
    strip(pts, 0.03)
    # overhead glazing edges
    pts = []
    yy = Y_ROOF_REAR
    while yy < Y_TIP:
        z = top_z(yy, X_ROOF)
        if z < Z_BAR + 0.12:
            break
        pts.append(Vector((sg * X_ROOF, yy, z)))
        yy += 0.03
    # then down the windscreen to the bar
    if pts:
        z0 = pts[-1].z
        for k in range(1, 8):
            zz = z0 + (Z_BAR - z0) * k / 7
            yy2 = front_y(sg * X_ROOF, zz, 0.5)
            if yy2:
                pts.append(Vector((sg * X_ROOF, yy2, zz)))
    strip(pts, 0.032)
# centre frame: over the roof glazing and down the windscreen to the bar
pts = []
yy = Y_ROOF_REAR
while True:
    z = top_z(yy, 0.0)
    if z < 1.8:
        break
    pts.append(Vector((0, yy, z)))
    yy += 0.03
for k in range(1, 12):
    zz = pts[-1].z + (Z_BAR - pts[-1].z) * k / 11
    y2 = front_y(0.0, zz, 0.5)
    if y2:
        pts.append(Vector((0, y2, zz)))
strip(pts, 0.032)
# roof cross frames: rear edge and the middle one
for yy in (Y_ROOF_REAR, 1.05):
    strip([Vector((x, yy, top_z(yy, x))) for x in [(-X_ROOF + 2 * X_ROOF * k / 20) for k in range(21)]], 0.032)
# panel lines on the rear pod (engine and fuel access), and the tail-boom joint ring
for yy in (-2.55,):
    strip(boom_ring(yy, 48), 0.03, closed=True)
for sg in (1, -1):
    pl = round_poly([(-0.55, 1.05), (-0.55, 1.75), (-1.35, 1.70), (-1.35, 1.10)], 0.05)
    strip([Vector((side_x(q.x, q.y, sg), q.x, q.y)) for q in sample_poly(pl, 0.04)], 0.012, lift=0.002, crown=0.002, closed=True)
o_frames = frames.build("LB_Frames", ROOT)

# --------------------------------------------------------------------------------------------
# cowling (mast fairing + engine "doghouse"), exhaust, details
def loft(table, nexp, nth=40, close_front=True, close_back=True):
    """Generic superellipse loft: table rows (y, z_top, z_bottom, half_width, z_widest)."""
    V, F = [], []
    for (y, zt, zb, w, zw) in table:
        for j in range(nth):
            th = 2 * math.pi * j / nth
            c, s = math.cos(th), math.sin(th)
            x = w * spow(s, 2 / nexp)
            z = zw + ((zt - zw) if c >= 0 else (zw - zb)) * spow(c, 2 / nexp)
            V.append(Vector((x, y, z)))
    n = len(table)
    for i in range(n - 1):
        for j in range(nth):
            a, b = i * nth + j, i * nth + (j + 1) % nth
            F.append((a, b, b + nth, a + nth))
    if close_front:
        F.append(tuple(range(nth - 1, -1, -1)))
    if close_back:
        F.append(tuple((n - 1) * nth + j for j in range(nth)))
    return V, F

cowl = MB()
COWL = [  # y, top, bottom, half width, widest
    (0.46, 2.10, 1.98, 0.10, 2.05),
    (0.40, 2.19, 1.98, 0.20, 2.08),
    (0.30, 2.28, 1.98, 0.26, 2.12),
    (0.15, 2.34, 1.98, 0.29, 2.15),
    (-0.05, 2.36, 1.97, 0.31, 2.16),
    (-0.60, 2.355, 1.94, 0.31, 2.15),
    (-1.10, 2.34, 1.90, 0.29, 2.12),
    (-1.38, 2.32, 1.88, 0.27, 2.10),
    (-1.52, 2.25, 1.88, 0.23, 2.06),
    (-1.62, 2.12, 1.88, 0.15, 2.00),
    (-1.68, 1.98, 1.88, 0.05, 1.94),
]
cowl.add(*loft(COWL, 3.2, 44), M_BODY)
# engine air inlet louvres on the doghouse sides, exhaust stack behind it
for sg in (1, -1):
    for k in range(6):
        yy = -0.25 - k * 0.07
        x0 = sg * 0.305
        cowl.add(*box((x0, yy, 2.20), (0.012, 0.035, 0.16)), M_FRAME, smooth=False)
    cowl.add(*box((sg * 0.20, -1.0, 2.36), (0.12, 0.55, 0.012)), M_FRAME, smooth=False)
ex = tube([(0, -1.78, 1.86), (0, -1.86, 1.98), (0, -1.97, 2.06)], 0.085, 16, cap=True, ellipse=(1.25, 1.0))
cowl.add(*ex, M_DARK)
cowl.add(*tube([(0, -1.93, 2.04), (0, -1.985, 2.075)], 0.07, 16, cap=True, ellipse=(1.2, 1.0)), M_FRAME)
# whip antenna and anti-collision light on the cowl, nav lights on the boom-pod joint
cowl.add(*cyl((0, -1.2, 2.34), (0, -1.38, 2.80), 0.005, 6), M_FRAME)
cowl.add(*sphere((0, -1.45, 2.37), 0.035, 10, 6), M_RED)
o_cowl = cowl.build("LB_Cowl", ROOT)

det = MB()
for sg, m in ((1, M_GREEN), (-1, M_RED)):
    p = section(-2.0, math.pi / 2 * sg)
    det.add(*sphere((p.x + 0.01 * sg, p.y, p.z + 0.15), 0.025, 8, 5), m)
det.add(*sphere((0, Y_TAIL - 0.01, 1.49), 0.022, 8, 5), M_WHITE)
# steps and the belly: two cargo-hook plates and the FM antenna blade under the pod
det.add(*box((0, -0.20, bottom_z(-0.2, 0) - 0.005), (0.30, 0.35, 0.02)), M_DARK, smooth=False)
det.add(*slab([(-0.9, 0.0), (-1.2, 0.0), (-1.25, -0.25), (-1.05, -0.25)], 0.012, 'x'), M_FRAME, smooth=False)
for v in range(len(det.v) - 8, len(det.v)):
    det.v[v] = (det.v[v][0], det.v[v][1], det.v[v][2] + bottom_z(-1.1, 0) + 0.02)
o_det = det.build("LB_Details", ROOT)

# --------------------------------------------------------------------------------------------
# tail: T-tail, ventral fin, tail rotor gearbox
tail = MB()
tail.add(*airfoil_fin((-4.45, 1.55), (-4.86, 1.55), (-5.08, 2.66), (-5.30, 2.66), 0.065, 0.045), M_BODY)
tail.add(*airfoil_fin((-4.42, 1.47), (-4.80, 1.47), (-4.64, 0.92), (-4.83, 0.92), 0.055, 0.04), M_BODY)
# horizontal stabiliser on top of the fin, with endplates
for sg in (1, -1):
    tail.add(*airfoil_fin((0.0, -5.06), (0.0, -5.36), (sg * 0.56, -5.10), (sg * 0.56, -5.36), 0.045, 0.035, axis='z', center=2.66), M_BODY)
    tail.add(*airfoil_fin((-5.06, 2.50), (-5.37, 2.50), (-5.10, 2.80), (-5.37, 2.80), 0.03, 0.03, axis='x', center=sg * 0.565), M_BODY)
# tail skid
tail.add(*tube([(0, -4.70, 0.95), (0, -4.76, 0.80), (0, -4.86, 0.72), (0, -4.97, 0.74)], 0.012, 8), M_METAL)
# tail rotor gearbox on the port side of the boom end
tail.add(*sphere((-0.07, -4.87, 1.52), 0.09, 12, 8, (1.0, 1.3, 0.9)), M_DARK)
tail.add(*cyl((-0.07, -4.87, 1.52), (-0.20, -4.87, 1.52), 0.035, 10), M_METAL)
o_tail = tail.build("LB_Tail", ROOT)

# tail rotor: 4 blades (person's call, 2026-12-11), 1.40 m, spins about X; origin at the hub
TR_HUB = Vector((-0.235, -4.87, 1.52))
tr = MB()
tr.add(*cyl((0.035, 0, 0), (-0.04, 0, 0), 0.05, 12), M_DARK)
for k in range(4):
    a = math.pi * k / 2
    R = Matrix.Rotation(a, 4, 'X')
    bladeV, bladeF = slab([(-0.055, 0.06), (0.055, 0.06), (0.045, 0.70), (-0.045, 0.70)], 0.014, 'x')
    tr.add([R @ v for v in bladeV], bladeF, M_ROTOR, smooth=False)
o_tr = tr.build("LB_TailRotor", ROOT)
o_tr.location = TR_HUB

# --------------------------------------------------------------------------------------------
# main rotor: 5 blades, 8.33 m, hub at the mast top
HUB = Vector((0, 0, 2.50))
mr = MB()
mr.add(*cyl((0, 0, -0.18), (0, 0, 0.02), 0.065, 14), M_METAL)                      # mast top
mr.add(*sphere((0, 0, 0.08), 0.20, 16, 8, (1, 1, 0.45)), M_DARK)                     # hub cap
mr.add(*cyl((0, 0, -0.06), (0, 0, 0.05), 0.24, 16), M_DARK)                          # hub plates
for k in range(5):
    a = 2 * math.pi * k / 5
    R = Matrix.Rotation(a, 4, 'Z')
    # grip and strap pack, then the blade (chord 0.17, slight taper at the tip)
    mr.add([R @ v for v in box((0.36, 0, 0), (0.30, 0.10, 0.06))[0]], box((0, 0, 0), (1, 1, 1))[1], M_DARK, smooth=False)
    mr.add([R @ v for v in cyl((0.2, 0.09, 0.0), (0.2, 0.25, -0.03), 0.012, 6)[0]], cyl((0, 0, 0), (1, 0, 0), 1, 6)[1], M_METAL)
    V, F = airfoil_fin((0.50, 0.075), (0.50, -0.095), (4.10, 0.07), (4.10, -0.09), 0.022, 0.016, axis='z', center=0.0, n=6)
    mr.add([R @ v for v in V], F, M_ROTOR)
    V, F = box((4.13, -0.01, 0), (0.06, 0.16, 0.016))
    mr.add([R @ v for v in V], F, M_ROTOR, smooth=False)
o_mr = mr.build("LB_MainRotor", ROOT)
o_mr.location = HUB
# mast below the hub
mast = MB()
mast.add(*cyl((0, 0, 2.25), (0, 0, 2.36), 0.09, 14), M_METAL)
mast.add(*cyl((0, 0, 2.30), (0, 0, 2.44), 0.24, 18), M_DARK)            # swashplate
for k in range(3):
    a = 2 * math.pi * k / 3
    mast.add(*cyl((0.20 * math.cos(a), 0.20 * math.sin(a), 2.33), (0.20 * math.cos(a), 0.20 * math.sin(a), 2.47), 0.012, 6), M_METAL)
o_mast = mast.build("LB_Mast", ROOT)

# --------------------------------------------------------------------------------------------
# landing gear: skids and four faired struts
gear = MB()
SKID_X = 0.98
for sg in (1, -1):
    x = sg * SKID_X
    path = [(x, -0.72, 0.045), (x, 1.90, 0.045), (x, 2.05, 0.06), (x, 2.17, 0.10), (x, 2.24, 0.165), (x, 2.27, 0.20)]
    gear.add(*tube(path, 0.036, 12), M_METAL)
    for (yt, yb) in ((0.92, 1.08), (-0.57, -0.42)):
        top = Vector((sg * 0.52, yt, bottom_z(yt, 0.52) + 0.10))
        bot = Vector((x, yb, 0.075))
        gear.add(*tube([top, top.lerp(bot, 0.5), bot], 0.045, 12, ellipse=(0.75, 1.3)), M_BODY)
        gear.add(*sphere(bot, 0.05, 10, 6), M_METAL)
        gear.add(*cyl(bot + Vector((0, 0, -0.02)), bot + Vector((0, 0, -0.04)), 0.045, 10), M_METAL)
    # boarding step on the front strut
    gear.add(*box((sg * 0.80, 0.95, 0.38), (0.22, 0.12, 0.02)), M_DARK, smooth=False)
o_gear = gear.build("LB_Gear", ROOT)

# --------------------------------------------------------------------------------------------
# interior: floor, bulkhead, seats, instrument console, controls
inte = MB()
FLOOR_Z = 0.47
# cockpit + rear floor following the skin
rows = []
for k in range(26):
    yy = 1.80 - k * (2.30 / 25)
    zf = max(FLOOR_Z, bottom_z(yy, 0) + 0.06)
    xs = side_x(yy, zf + 0.01) - 0.01
    rows.append((yy, xs, zf))
V, F = [], []
for i, (yy, xs, zf) in enumerate(rows):
    V += [Vector((-xs, yy, zf)), Vector((xs, yy, zf))]
for i in range(len(rows) - 1):
    a = i * 2
    F.append((a, a + 1, a + 3, a + 2))
inte.add(V, F, M_INT, smooth=False)

def bulkhead(yy, z0, z1, m=M_INT, inset=0.012):
    V, F = [], []
    zs = [z0 + (z1 - z0) * k / 20 for k in range(21)]
    for z in zs:
        xs = side_x(yy, z) - inset
        V += [Vector((-xs, yy, z)), Vector((xs, yy, z))]
    for i in range(20):
        a = i * 2
        F.append((a, a + 1, a + 3, a + 2))
    inte.add(V, F, m, smooth=False)

bulkhead(0.42, FLOOR_Z, 2.05)            # behind the front seats
bulkhead(-0.62, bottom_z(-0.62, 0) + 0.05, 2.0)   # behind the rear cabin
# front seats: low cushions with their backs on the bulkhead
for sg in (1, -1):
    x = sg * 0.33
    inte.add(*box((x, 0.68, 0.66), (0.44, 0.46, 0.10)), M_SEAT)
    inte.add(*box((x, 0.68, 0.56), (0.40, 0.42, 0.10)), M_DARK, smooth=False)
    inte.add(*box((x, 0.47, 1.00), (0.44, 0.08, 0.62)), M_SEAT)
    inte.add(*box((x, 0.50, 1.34), (0.20, 0.06, 0.12)), M_SEAT)
# rear compartment bench seat (the MH-6 often flies without it; harmless)
inte.add(*box((0, -0.28, 0.66), (1.0, 0.45, 0.10)), M_SEAT)
inte.add(*box((0, -0.53, 1.00), (1.0, 0.08, 0.58)), M_SEAT)
# instrument console: a low panel on a centre pedestal so the crew see through the chin windows
PANEL_C = Vector((0, 1.56, 1.12))
PANEL_T = math.radians(-24)          # leaning back
console = Matrix.Translation(PANEL_C) @ Matrix.Rotation(PANEL_T, 4, 'X')
inte.add(*xform(box((0, 0, 0), (0.86, 0.06, 0.32)), console), M_PANEL, smooth=False)
inte.add(*xform(box((0, -0.10, 0.19), (0.90, 0.26, 0.03)), console), M_PANEL, smooth=False)    # glareshield
inte.add(*box((0, 1.50, 0.84), (0.26, 0.26, 0.36)), M_PANEL, smooth=False)                       # pedestal
inte.add(*box((0, 1.10, 0.62), (0.18, 0.55, 0.25)), M_PANEL, smooth=False)                       # centre console
o_int = inte.build("LB_Cockpit", ROOT)

# ---- gauges: dial faces from a small atlas, needles animated ---------------------------------
def make_dial_atlas(path):
    from PIL import Image, ImageDraw, ImageFont
    S = 256
    img = Image.new("RGB", (S * 4, S * 2), (8, 8, 8))
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", 26)
        small = ImageFont.truetype("DejaVuSans-Bold.ttf", 18)
    except Exception:
        font = small = ImageFont.load_default()
    def dial(ix, iy, title, labels, a0, a1, major, minor):
        cx, cy = ix * S + S // 2, iy * S + S // 2
        R = S * 0.46
        d.ellipse((cx - R, cy - R, cx + R, cy + R), fill=(14, 14, 14), outline=(90, 90, 90), width=4)
        for k in range(minor + 1):
            a = math.radians(a0 + (a1 - a0) * k / minor)
            big = k % (minor // major) == 0
            r0 = R * (0.78 if big else 0.86)
            d.line((cx + r0 * math.sin(a), cy - r0 * math.cos(a), cx + R * 0.95 * math.sin(a), cy - R * 0.95 * math.cos(a)),
                   fill=(235, 235, 235), width=5 if big else 2)
        for k, lab in enumerate(labels):
            a = math.radians(a0 + (a1 - a0) * k / max(len(labels) - 1, 1))
            r = R * 0.6
            d.text((cx + r * math.sin(a), cy - r * math.cos(a)), lab, fill=(240, 240, 240), font=font, anchor="mm")
        d.text((cx, cy + R * 0.32), title, fill=(200, 200, 200), font=small, anchor="mm")
    dial(0, 0, "KNOTS", ["0", "25", "50", "75", "100", "125", "150"], -150, 150, 6, 30)
    dial(1, 0, "ALT", [str(i) for i in range(10)], 0, 324, 9, 45)
    dial(2, 0, "VERT SPEED", ["-2", "-1", "0", "1", "2"], -150, 150, 4, 20)       # centred at 9 o'clock in reality; simple here
    dial(3, 0, "% RPM", ["0", "20", "40", "60", "80", "100"], -135, 135, 5, 25)
    dial(0, 1, "TORQUE %", ["0", "20", "40", "60", "80", "100"], -135, 135, 5, 25)
    # attitude ball (sky/ground) and a fuel gauge
    cx, cy = 1 * S + S // 2, 1 * S + S // 2
    R = S * 0.46
    d.pieslice((cx - R, cy - R, cx + R, cy + R), 180, 360, fill=(40, 90, 160))
    d.pieslice((cx - R, cy - R, cx + R, cy + R), 0, 180, fill=(110, 70, 30))
    d.line((cx - R, cy, cx + R, cy), fill=(240, 240, 240), width=4)
    d.line((cx - 50, cy, cx - 15, cy), fill=(250, 200, 0), width=8)
    d.line((cx + 15, cy, cx + 50, cy), fill=(250, 200, 0), width=8)
    dial(2, 1, "FUEL", ["0", "100", "200", "300", "400"], -120, 120, 4, 20)
    dial(3, 1, "TOT", ["4", "5", "6", "7", "8", "9"], -135, 135, 5, 25)
    img.save(path)

import tempfile
atlas_path = os.path.join(tempfile.gettempdir(), "littlebird_dials.png")
make_dial_atlas(atlas_path)
img = bpy.data.images.load(atlas_path)
img.pack()
M_DIAL = bpy.data.materials.new("LB_Dials")
M_DIAL.use_nodes = True
nt = M_DIAL.node_tree
bsdf = nt.nodes["Principled BSDF"]
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = img
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
bsdf.inputs["Emission Strength"].default_value = 0.35
bsdf.inputs["Roughness"].default_value = 0.4

# dial layout on the panel (local panel coords: x across, z up on the face, y out of the face)
DIALS = [  # name, atlas cell, panel x, z, radius, needle clip
    ("ASI", (0, 0), -0.30, 0.06, 0.055, "Gauge_Airspeed"),
    ("ADI", (1, 1), -0.16, 0.06, 0.062, None),
    ("ALT", (1, 0), -0.02, 0.06, 0.055, "Gauge_Altimeter"),
    ("VSI", (2, 0), -0.30, -0.08, 0.05, "Gauge_VerticalSpeed"),
    ("RPM", (3, 0), 0.14, 0.06, 0.055, "Gauge_RotorRPM"),
    ("TRQ", (0, 1), 0.28, 0.06, 0.05, "Gauge_Torque"),
    ("TOT", (3, 1), 0.14, -0.08, 0.045, None),
    ("FUEL", (2, 1), 0.28, -0.08, 0.045, None),
]
dial_mesh = bpy.data.meshes.new("LB_DialFaces")
bm = bmesh.new()
uvl = bm.loops.layers.uv.new()
needles = {}
for (nm, (cu, cv), px, pz, r, clip) in DIALS:
    center = console @ Vector((px, -0.032, pz))
    nrm = (console.to_3x3() @ Vector((0, -1, 0))).normalized()
    ax = (console.to_3x3() @ Vector((1, 0, 0))).normalized()
    az = (console.to_3x3() @ Vector((0, 0, 1))).normalized()
    ring = []
    for k in range(20):
        a = 2 * math.pi * k / 20
        ring.append(bm.verts.new(center + ax * (r * math.cos(a)) + az * (r * math.sin(a))))
    f = bm.faces.new(ring)
    for k, lp in enumerate(f.loops):
        a = 2 * math.pi * k / 20
        lp[uvl].uv = ((cu + 0.5 + 0.46 * math.cos(a)) / 4, 1 - (cv + 0.5 - 0.46 * math.sin(a)) / 2)
    if clip:
        # needle: a thin quad pointing "up" on the dial face, pivot at the centre
        e = empty("LB_Needle_" + nm, center + nrm * 0.004, ROOT, 0.02)
        e.rotation_mode = 'QUATERNION'
        e.rotation_quaternion = console.to_3x3().to_quaternion()
        nme = bpy.data.meshes.new("LB_NeedleMesh_" + nm)
        nme.from_pydata([(-0.004, 0, -0.012), (0.004, 0, -0.012), (0.0015, 0, r * 0.85), (-0.0015, 0, r * 0.85)], [], [(0, 1, 2, 3)])
        nme.materials.append(M_WHITE)
        no = new_obj("LB_NeedleBlade_" + nm, nme, e)
        no.location = (0, 0, 0)
        needles[clip] = (e, nm)
bm.to_mesh(dial_mesh)
bm.free()
dial_mesh.materials.append(M_DIAL)
new_obj("LB_DialFaces", dial_mesh, ROOT)

# ---- flight controls -------------------------------------------------------------------------
controls = {}
for sg, side in ((1, "R"), (-1, "L")):
    x = sg * 0.33
    # cyclic: pivots on the floor
    cm = MB()
    cm.add(*cyl((0, 0, 0), (0, -0.04, 0.52), 0.013, 8), M_DARK)
    cm.add(*cyl((0, -0.04, 0.52), (0, -0.05, 0.62), 0.022, 8), M_PANEL)
    cm.add(*box((0, 0, 0.02), (0.10, 0.10, 0.04)), M_PANEL, smooth=False)
    o = cm.build("LB_Cyclic_" + side, ROOT, origin=None)
    o.location = (x, 1.12, FLOOR_Z)
    controls["cyc_" + side] = o
    # collective: along the seat's left side, pivot at the back
    lm = MB()
    lm.add(*cyl((0, 0, 0), (0, 0.42, 0.05), 0.016, 8), M_DARK)
    lm.add(*cyl((0, 0.36, 0.045), (0, 0.50, 0.06), 0.024, 8), M_PANEL)
    o = lm.build("LB_Collective_" + side, ROOT)
    o.location = (x - 0.27, 0.52, 0.66)
    controls["col_" + side] = o
    # pedals (a pair per seat)
    for ps, pn in ((-1, "L"), (1, "R")):
        pm = MB()
        pm.add(*box((0, 0, 0), (0.08, 0.03, 0.14), (math.radians(-30), 0, 0)), M_DARK, smooth=False)
        pm.add(*cyl((0, 0.03, -0.05), (0, 0.12, -0.08), 0.01, 6), M_METAL)
        o = pm.build("LB_Pedal_%s%s" % (side, pn), ROOT)
        o.location = (x + ps * 0.10, 1.47, 0.80)
        controls["ped_%s%s" % (side, pn)] = o

# ---- crew -------------------------------------------------------------------------------------
def pilot(name, x, arm_side):
    p = MB()
    hip = Vector((x, 0.70, 0.74))
    # torso (vest), head, helmet with NVG mount, arms to the cyclic/collective, legs to the pedals
    p.add(*xform(box((0, 0, 0.27), (0.36, 0.24, 0.50)), Matrix.Translation(hip) @ Matrix.Rotation(math.radians(-8), 4, 'X')), M_FLIGHTSUIT)
    p.add(*box(hip + Vector((0, -0.01, 0.30)), (0.40, 0.27, 0.32)), M_OD)       # armour vest
    p.add(*sphere(hip + Vector((0, 0.06, 0.70)), 0.10, 12, 8, (0.9, 1.0, 1.1)), M_SKIN)
    p.add(*sphere(hip + Vector((0, 0.04, 0.76)), 0.135, 14, 8, (0.95, 1.08, 0.95)), M_HELMET)
    p.add(*box(hip + Vector((0, 0.15, 0.78)), (0.17, 0.05, 0.07)), M_VISOR)
    p.add(*box(hip + Vector((0, 0.16, 0.86)), (0.06, 0.04, 0.05)), M_DARK)
    sh_r = hip + Vector((0.19, 0.0, 0.50))
    sh_l = hip + Vector((-0.19, 0.0, 0.50))
    stick = Vector((x, 1.07, FLOOR_Z + 0.58))
    lever = Vector((x - 0.27, 0.95, 0.74))
    for sh, hand in ((sh_r, stick + Vector((0.0, -0.02, 0.02))), (sh_l, lever)):
        elbow = sh.lerp(hand, 0.5) + Vector((0, -0.10, -0.12))
        p.add(*tube([sh, elbow, hand], 0.045, 8, radii=[0.055, 0.045, 0.038]), M_FLIGHTSUIT)
        p.add(*sphere(hand, 0.04, 8, 6), M_HELMET)
    for sx in (-0.10, 0.10):
        knee = hip + Vector((sx, 0.42, 0.16))
        foot = Vector((x + sx, 1.42, 0.73))
        p.add(*tube([hip + Vector((sx, 0.05, 0.02)), knee, foot], 0.07, 8, radii=[0.085, 0.065, 0.055]), M_FLIGHTSUIT)
        p.add(*box(foot + Vector((0, 0.05, -0.04)), (0.10, 0.26, 0.09)), M_DARK)
    return p.build(name, ROOT)

pilot("LB_Pilot_R", 0.33, 1)
pilot("LB_Pilot_L", -0.33, -1)

# --------------------------------------------------------------------------------------------
# AH-6 weapons: crossbeam ("plank"), M134 inboard, 7-tube rocket pods outboard
AH6 = empty("LB_AH6", (0, 0, 0), ROOT, 0.3)
PLANK_Y, PLANK_Z = 0.19, 0.86
wp = MB()
for sg in (1, -1):
    x0 = side_x(PLANK_Y, PLANK_Z, sg)
    wp.add(*tube([(x0 - sg * 0.03, PLANK_Y, PLANK_Z), (sg * 1.43, PLANK_Y, PLANK_Z)], 0.05, 12, ellipse=(1.0, 0.7)), M_BODY)
    wp.add(*box((sg * 1.36, PLANK_Y, PLANK_Z - 0.07), (0.08, 0.30, 0.10)), M_BODY, smooth=False)   # pod pylon
    wp.add(*box((sg * 0.86, PLANK_Y + 0.05, PLANK_Z - 0.08), (0.08, 0.36, 0.12)), M_BODY, smooth=False)  # gun pylon
o_wp = wp.build("LB_Plank", AH6)

def m134(side, x):
    g = MB()
    z = 0.66
    # receiver + drive motor, feed chute up to the plank (ammo is in the cabin)
    g.add(*box((x, 0.55, z), (0.12, 0.42, 0.13)), M_DARK, smooth=False)
    g.add(*cyl((x, 0.35, z + 0.06), (x, 0.20, z + 0.06), 0.035, 10), M_DARK)
    g.add(*tube([(x, 0.40, z + 0.065), (x - 0.06 * (1 if x > 0 else -1), 0.20, PLANK_Z - 0.02), (x * 0.82, 0.10, PLANK_Z + 0.02)], 0.03, 8, ellipse=(1.6, 0.8)), M_OD)
    g.add(*box((x, 0.80, z), (0.11, 0.10, 0.11)), M_DARK, smooth=False)
    gm = g.build("LB_M134_" + side, AH6)
    # barrel cluster: spins about its own Y axis (origin on the cluster axis)
    b = MB()
    for k in range(6):
        a = 2 * math.pi * k / 6
        ox, oz = 0.032 * math.cos(a), 0.032 * math.sin(a)
        b.add(*cyl((ox, 0.0, oz), (ox, 0.78, oz), 0.0095, 6), M_DARK)
    for yc in (0.03, 0.40, 0.70):
        b.add(*cyl((0, yc - 0.015, 0), (0, yc + 0.015, 0), 0.048, 12), M_METAL)
    bo = b.build("LB_M134_Barrels_" + side, AH6)
    bo.location = (x, 0.85, z)
    mz = empty("LB_Gun_Muzzle_" + side, (x, 1.65, z), AH6, 0.05)
    # muzzle flash: crossed quads, hidden at rest by the game
    f = MB()
    f.add([(-0.06, 0, 0), (0.06, 0, 0), (0.025, 0.32, 0), (-0.025, 0.32, 0)], [(0, 1, 2, 3)], M_FLASH, smooth=False)
    f.add([(0, 0, -0.06), (0, 0, 0.06), (0, 0.32, 0.025), (0, 0.32, -0.025)], [(0, 1, 2, 3)], M_FLASH, smooth=False)
    fl = f.build("LB_Gun_Flash_" + side, AH6)
    fl.location = (x, 1.64, z)
    return bo

GUN_X = 0.86
barrels = {s: m134(s, sg * GUN_X) for s, sg in (("R", 1), ("L", -1))}

def rocket_pod(side, x):
    p = MB()
    z, y0, y1, r = 0.60, -0.80, 0.66, 0.125
    prof = [(y0, 0.06), (y0 + 0.05, 0.11), (y0 + 0.12, r), (y1 - 0.04, r), (y1, r * 0.96)]
    V, F = tube([(x, yy, z) for (yy, rr) in prof], r, 20, cap=False, radii=[rr for (yy, rr) in prof])
    p.add(V, F, M_OD)
    # front face with seven tube mouths
    p.add(*cyl((x, y1 - 0.01, z), (x, y1 + 0.002, z), r * 0.96, 20), M_DARK)
    tubes = [(0, 0)] + [(0.075 * math.cos(2 * math.pi * k / 6), 0.075 * math.sin(2 * math.pi * k / 6)) for k in range(6)]
    for (ox, oz) in tubes:
        p.add(*cyl((x + ox, y1 - 0.04, z + oz), (x + ox, y1 + 0.012, z + oz), 0.036, 10, cap=False), M_METAL)
        p.add(*cyl((x + ox, y1 - 0.03, z + oz), (x + ox, y1 - 0.029, z + oz), 0.035, 10), M_FRAME)
    p.add(*cyl((x, y0 - 0.01, z), (x, y0 + 0.002, z), 0.06, 12), M_DARK)
    # suspension lugs
    for yy in (-0.15, 0.20):
        p.add(*box((x, yy, z + r + 0.03), (0.05, 0.06, 0.07)), M_DARK, smooth=False)
    p.build("LB_RocketPod_" + side, AH6)
    empty("LB_Rocket_Muzzle_" + side, (x, y1 + 0.02, z), AH6, 0.05)

POD_X = 1.36
for s, sg in (("R", 1), ("L", -1)):
    rocket_pod(s, sg * POD_X)
# FLIR turret under the nose (AH-6J)
fl = MB()
fl.add(*cyl((0, 1.82, bottom_z(1.82, 0) + 0.04), (0, 1.82, bottom_z(1.82, 0) - 0.06), 0.07, 12), M_DARK)
fl.add(*sphere((0, 1.82, bottom_z(1.82, 0) - 0.15), 0.12, 14, 8), M_DARK)
fl.add(*box((0, 1.92, bottom_z(1.82, 0) - 0.15), (0.12, 0.03, 0.09)), M_VISOR, smooth=False)
fl.build("LB_FLIR", AH6)

# --------------------------------------------------------------------------------------------
# MH-6 benches: a fold-down bench along each side, three troops each, feet on a footrest
MH6 = empty("LB_MH6", (0, 0, 0), ROOT, 0.3)
bn = MB()
BENCH_Z = 0.80
BENCH_Y0, BENCH_Y1 = 0.95, -0.70
for sg in (1, -1):
    for yy in (0.80, -0.55):
        x0 = side_x(yy, 0.74, sg)
        bn.add(*tube([(x0 - sg * 0.02, yy, 0.74), (sg * 1.28, yy, 0.74)], 0.03, 10), M_METAL)
        # diagonal brace down to the skid strut area
        bn.add(*cyl((sg * 1.20, yy, 0.73), (side_x(yy, 0.50, sg), yy, 0.50), 0.02, 8), M_METAL)
        # footrest hanger
        bn.add(*cyl((sg * 1.27, yy, 0.73), (sg * 1.32, yy, 0.36), 0.016, 8), M_METAL)
    # bench board and cushion, outboard of the doors
    bn.add(*box((sg * 1.02, (BENCH_Y0 + BENCH_Y1) / 2, BENCH_Z - 0.03), (0.50, BENCH_Y0 - BENCH_Y1, 0.04)), M_DARK, smooth=False)
    for k in range(3):
        yc = 0.70 - k * 0.58
        bn.add(*box((sg * 1.02, yc, BENCH_Z + 0.01), (0.44, 0.50, 0.05)), M_SEAT)
    # outboard footrest tube
    bn.add(*tube([(sg * 1.32, 0.95, 0.36), (sg * 1.32, -0.70, 0.36)], 0.022, 10), M_METAL)
    # safety-strap anchor rail on the fuselage
    bn.add(*tube([(side_x(yy, 1.35, sg) + sg * 0.03, yy, 1.35) for yy in (0.62, 0.2, -0.2, -0.5)], 0.012, 6), M_METAL)
o_bn = bn.build("LB_Benches", MH6)

# small details (panel seams, antennas, lights, stencils, cockpit, weapons, benches)
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lb_details.py")).read())

# --------------------------------------------------------------------------------------------
# animations (NLA tracks, 30 fps, frames 1..61)
def key_track(obj, name, path, frames_values, interp='LINEAR'):
    """Keyframe obj.<path> at frames, then move the action to an NLA track called `name`."""
    obj.animation_data_create()
    act = bpy.data.actions.new(name + "_" + obj.name)
    obj.animation_data.action = act
    for f, val in frames_values:
        if path == "rotation_euler":
            obj.rotation_euler = val
        elif path == "location":
            obj.location = val
        elif path == "rotation_quaternion":
            obj.rotation_quaternion = val
        obj.keyframe_insert(path, frame=f)
    for layer in act.layers:
        for strip_ in layer.strips:
            for bag in strip_.channelbags:
                for fc in bag.fcurves:
                    for kp in fc.keyframe_points:
                        kp.interpolation = interp
    obj.animation_data.action = None
    t = obj.animation_data.nla_tracks.new()
    t.name = name
    t.strips.new(name, 1, act)
    return act

def rot_clip(obj, name, axis, values, base=None):
    base = Vector(base if base is not None else obj.rotation_euler)
    ax = {'X': 0, 'Y': 1, 'Z': 2}[axis]
    fv = []
    for f, deg in values:
        e = base.copy()
        e[ax] += math.radians(deg)
        fv.append((f, tuple(e)))
    key_track(obj, name, "rotation_euler", fv)
    obj.rotation_euler = base

# rotors: one turn per clip; main rotor turns anticlockwise seen from above
rot_clip(o_mr, "Rotor_Spin", 'Z', [(1, 0), (16, 90), (31, 180), (46, 270), (61, 360)])
rot_clip(o_tr, "TailRotor_Spin", 'X', [(1, 0), (16, -90), (31, -180), (46, -270), (61, -360)])
# the M134 barrel clusters are spun by the game (FixedGun spin_nodes), no clip
# controls
for s in ("R", "L"):
    rot_clip(controls["col_" + s], "Collective", 'X', [(1, 0), (61, 16)])
    rot_clip(controls["cyc_" + s], "Cyclic_Pitch", 'X', [(1, -12), (31, 0), (61, 12)])
    rot_clip(controls["cyc_" + s], "Cyclic_Roll", 'Y', [(1, -12), (31, 0), (61, 12)])
    for pn, sgn in (("L", 1), ("R", -1)):
        o = controls["ped_%s%s" % (s, pn)]
        b = Vector(o.location)
        key_track(o, "Pedals", "location", [(1, tuple(b + Vector((0, 0.06 * sgn, 0)))), (31, tuple(b)), (61, tuple(b - Vector((0, 0.06 * sgn, 0))))])
        o.location = b
# gauges: needle sweeps (match AircraftDef._littlebird gauges)
SWEEPS = {
    "Gauge_Airspeed": [(1, -150), (61, 150)],        # 0..150 kt
    "Gauge_Altimeter": [(1, 0), (16, 90), (31, 180), (46, 270), (61, 360)],   # 1000 ft per turn
    "Gauge_VerticalSpeed": [(1, -150), (31, 0), (61, 150)],   # +-2000 fpm, centred
    "Gauge_RotorRPM": [(1, -135), (61, 135)],        # 0..110 %
    "Gauge_Torque": [(1, -135), (61, 135)],          # 0..100 %
}
for clip, (e, nm) in needles.items():
    base_q = e.rotation_quaternion.copy()
    fv = []
    for f, deg in SWEEPS[clip]:
        q = base_q @ Matrix.Rotation(math.radians(deg), 3, 'Y').to_quaternion()
        fv.append((f, tuple(q)))
    key_track(e, clip, "rotation_quaternion", fv)
    e.rotation_quaternion = base_q

# --------------------------------------------------------------------------------------------
tris = {}
for o in scene.objects:
    if o.type == 'MESH':
        tris[o.name] = sum(len(p.vertices) - 2 for p in o.data.polygons)
print("triangles total:", sum(tris.values()))
for k in sorted(tris, key=lambda k: -tris[k])[:12]:
    print("  ", k, tris[k])

os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=os.path.abspath(OUT), export_format='GLB', use_selection=False, export_apply=False,
    export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
    export_optimize_animation_size=False, export_yup=True, export_extras=False,
    export_image_format='AUTO')
print("wrote", os.path.abspath(OUT), os.path.getsize(OUT), "bytes")
if os.environ.get("LB_BLEND"):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.environ["LB_BLEND"]))
    print("saved", os.environ["LB_BLEND"])
