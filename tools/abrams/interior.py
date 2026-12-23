"""The inside of the M1A1: the turret crew stations and the driver's compartment.

Laid out from photographs of real vehicles (gunner's and commander's stations, breech, driver's bar)
and the published ring size. Same frame as exterior.py. Parts:
  TurretInside  walls, floor, seats, sights, panels (turns with the turret)
  Breech        everything that elevates with the gun
  BreechBlock   the sliding block, ReadyDoor the loader's blast door (both move in the game)
  DriverInside  the driver's compartment (fixed to the hull)
"""
import math
from mathutils import Vector, Matrix
from shapes import Part
from panels import NAMES
from exterior import RING, TRUNNION, CUPOLA

CREAM, BLACK, STEEL, RUBBER, FLOOR = "InCream", "InBlack", "InSteel", "InRubber", "InFloor"
RED, OLIVE, SEAT, BRASS, CABLE, WINDOW = "InRed", "InOlive", "InSeat", "InBrass", "InCable", "Window"
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
LOADER = Vector((-.505, -.30, 2.345))
FLOOR_Z, REAR = .66, -.93
# plan of the crew space above the ring, going round from the gun opening's right edge
WALL = [(.42, 1.26), (.78, 1.20), (1.13, .72), (1.145, .30), (1.15, 0), (1.13, REAR), (-1.10, REAR), (-1.12, 0), (-1.115, .30), (-1.10, .68), (-.72, 1.18), (-.30, 1.26)]


def roof_z(y):
    return 2.345 if y < .30 else 2.345 - (y - .30) * .080


def ring(cx, cy, z, r, n=24):
    return [(cx + math.cos(k * math.tau / n) * r, cy + math.sin(k * math.tau / n) * r, z) for k in range(n)]


# --- fittings used again and again -----------------------------------------------------------
def coil(p, a, b, r=.018, turns=9, wire=.0045):
    """A coiled intercom lead hanging between two points."""
    a, b = Vector(a), Vector(b)
    n = turns * 6
    sag = (b - a).length * .12
    pts = []
    for i in range(n + 1):
        t = i / n
        c = a.lerp(b, t) - Z * (sag * 4 * t * (1 - t))
        d = (b - a).normalized()
        u = d.cross(X if abs(d.x) < .8 else Y).normalized()
        w = d.cross(u)
        q = t * turns * math.tau
        pts.append(c + (u * math.cos(q) + w * math.sin(q)) * r)
    p.pipe(pts, wire, CABLE, 3)


def cable(p, pts, r=.009, mat=CABLE):
    """A cable eased round its corners."""
    pts = [Vector(q) for q in pts]
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        for t in (.25, .5, .75):
            a, b = pts[i - 1].lerp(pts[i], .5 + t / 2), pts[i].lerp(pts[i + 1], t / 2)
            out.append(a.lerp(b, t))
    p.pipe(out + [pts[-1]], r, mat, 5)


def face(n):
    """right and up of somebody looking at a face whose normal is n"""
    n = Vector(n).normalized()
    r = Z.cross(n)
    r = r.normalized() if r.length > .01 else X
    return r, n.cross(r)


def cabinet(p, c, n, w, h, d, mat=CREAM, lid=True, label=None, bevel=.008, latches=2):
    """A box on a wall: c is the middle of its front, n points into the room."""
    c, n = Vector(c), Vector(n).normalized()
    r, u = face(n)
    m = Matrix((r, u, n)).transposed()
    p.box(c - n * (d / 2), (w, h, d), mat, bevel, m)
    if lid:
        p.box(c + n * .004, (w * .88, h * .84, .012), mat, .004, m)
        for k in range(latches):
            x = (k + .5) / latches * w - w / 2
            p.box(c + r * x + u * (h * .44) + n * .012, (.022, .034, .012), STEEL, 0, m)
    f = [c + r * (sx * (w / 2 - .012)) + u * (sy * (h / 2 - .012)) for sx in (-1, 1) for sy in (-1, 1)]
    p.bolts(f, n, .006, .005, STEEL, 5)
    if label:
        name, lw, lh = label
        p.label(c + n * (.0115 if lid else .0015), r, u, lw, lh, NAMES[name])


def panel(p, c, n, name, w, h, d=.05, mat=BLACK, knobs=()):
    """A switch panel: the drawn face plus real knobs and switches standing on it at (u, v, kind)."""
    c, n = Vector(c), Vector(n).normalized()
    r, u = face(n)
    m = Matrix((r, u, n)).transposed()
    p.box(c - n * (d / 2 + .001), (w, h, d), mat, .005, m)
    p.label(c + n * .001, r, u, w * .985, h * .985, NAMES[name])
    for a, b, kind in knobs:
        q = c + r * ((a - .5) * w) + u * ((.5 - b) * h)
        if kind == "k":
            p.lathe([(.011, 0), (.009, .016), (0, .017)], q, n, BLACK, 8)
            p.box(q + n * .018, (.003, .018, .004), CREAM, 0, m)
        elif kind == "t":
            p.cyl(q, q + n * .005, .006, STEEL, 6)
            p.cyl(q, q + n * .020 + u * .010, .0025, STEEL, 5, True, .0035)
        elif kind == "b":
            p.lathe([(.009, 0), (.009, .008), (.006, .012), (0, .012)], q, n, RED, 8)


def grip(p, base, up, mat=BLACK, h=.12):
    """An upright pistol grip with its trigger and thumb button."""
    b, u = Vector(base), Vector(up).normalized()
    p.lathe([(.019, 0), (.021, h * .25), (.018, h * .5), (.021, h * .8), (.024, h * .95), (.016, h * 1.05)], b, u, mat, 8)
    p.box(b + u * (h * .72) + Y * .024, (.012, .014, .034), RED)
    p.lathe([(.006, 0), (.006, .010)], b + u * (h * 1.04), u, RED, 6)


def pads(p, c, n, w=.20, r=.028):
    """Rubber brow pad above an eyepiece."""
    c, n = Vector(c), Vector(n).normalized()
    s = face(n)[0]
    pts = [c + s * (w / 2 * math.sin(a)) - n * (.045 * (1 - math.cos(a))) for a in [math.radians(k * 24 - 72) for k in range(7)]]
    p.pipe(pts, r, RUBBER, 7)


def eyepiece(p, c, n, r=.034, d=.05):
    c, n = Vector(c), Vector(n).normalized()
    p.lathe([(r * .72, -d), (r * .72, -.012), (r, 0), (r * .92, .010), (r * .62, .004), (r * .55, -.012)], c, n, RUBBER, 14, cap=False)
    p.lathe([(r * .60, -.012), (0, -.008)], c, n, "InLens", 14)


def seat(p, c, w, d, mat=SEAT, t=.07):
    c = Vector(c)
    p.box(c, (w, d, t), mat, t * .38)
    p.box(c - Z * (t * .62), (w * .92, d * .92, .018), BLACK, .004)


# --- turret ------------------------------------------------------------------------------------
def shell(t):
    n = len(WALL)
    top = [(x * .985, y, roof_z(y)) for x, y in WALL]
    low = [(x, y, RING.z) for x, y in WALL]
    # walls (the last side is the gun opening)
    for i in range(n - 1):
        a, b = i, i + 1
        if WALL[a][1] == REAR and WALL[b][1] == REAR:
            continue
        t.add([low[a], low[b], top[b], top[a]], [(0, 1, 2, 3)], CREAM)
    # ceiling: the flat part with both hatches, then the slope to the front
    z = 2.345
    hatch = [ring(CUPOLA.x, CUPOLA.y, z, .40), ring(LOADER.x, LOADER.y, z, .345)]
    t.sheet([top[3:9]] + hatch, CREAM, -Z)
    t.sheet([top[8:] + top[:4]], CREAM, (0, -.08, -1))
    # hatch openings
    t.facing(t.lathe([(.40, 0), (.40, .24)], (CUPOLA.x, CUPOLA.y, z), Z, CREAM, 24, cap=False), (CUPOLA.x, CUPOLA.y, z + .1))
    t.lathe([(.43, 0), (.43, .022), (.395, .022), (.395, 0)], (CUPOLA.x, CUPOLA.y, z - .022), Z, STEEL, 24, cap=False)
    t.facing(t.lathe([(.345, 0), (.345, .07), (0, .075)], (LOADER.x, LOADER.y, z), Z, CREAM, 24, cap=False), (LOADER.x, LOADER.y, z - .1))
    t.lathe([(.37, 0), (.37, .02), (.342, .02), (.342, 0)], (LOADER.x, LOADER.y, z - .02), Z, RUBBER, 24, cap=False)
    # gun opening: rotor shield behind the breech, dark
    t.add([(.42, 1.26, 1.50), (-.30, 1.26, 1.50), (-.30, 1.26, 2.28), (.42, 1.26, 2.28), (.42, 1.62, 1.50), (-.30, 1.62, 1.50), (-.30, 1.62, 2.24), (.42, 1.62, 2.24)],
          [(7, 6, 5, 4), (3, 7, 4, 0), (6, 2, 1, 5), (3, 2, 6, 7), (1, 0, 4, 5)], CREAM)
    # ledge from the walls in to the race, the race with its ring gear, the basket below
    t.sheet([low, ring(0, RING.y, RING.z, 1.02, 40)], CREAM, Z)
    prof = [(1.02, RING.z), (1.02, 1.47), (1.045, 1.47), (1.045, 1.40), (1.01, 1.40), (1.01, 1.36)]
    for (r0, z0), (r1, z1), m in zip(prof, prof[1:], (CREAM, STEEL, STEEL, STEEL, CREAM)):
        a, b = ring(0, RING.y, z0, r0, 40), ring(0, RING.y, z1, r1, 40)
        t.facing(t.loft([b, a], m, True, cap=False), (0, RING.y, 1.435))
    a, b = ring(0, RING.y, FLOOR_Z, 1.01, 40), ring(0, RING.y, 1.36, 1.01, 40)
    t.facing(t.loft([a, b], "InMesh", True, cap=False), (0, RING.y, 1.0))
    for k in range(40):                       # teeth of the ring gear
        if k % 2 == 0:
            q = math.tau * (k + .5) / 40
            t.box((math.cos(q) * 1.03, RING.y + math.sin(q) * 1.03, 1.435), (.03, .05, .06), STEEL, 0, Matrix.Rotation(q, 3, 'Z'))
    for k in range(10):                       # basket posts
        q = math.tau * (k + .25) / 10
        t.box((math.cos(q) * .985, RING.y + math.sin(q) * .985, 1.01), (.03, .06, .70), CREAM, .004, Matrix.Rotation(q, 3, 'Z'))
    t.sheet([ring(0, RING.y, FLOOR_Z, 1.01, 40)], FLOOR, Z)
    t.lathe([(.30, 0), (.30, .03), (.27, .045), (0, .05)], (0, RING.y, FLOOR_Z), Z, FLOOR, 20)     # slip ring cover
    for x, y, w, d in ((-.55, .10, .46, .9), (.62, .62, .42, .30)):
        t.box((x, y, FLOOR_Z + .006), (w, d, .012), FLOOR, .004)
    # weld seams and ribs across the ceiling
    for y in (.30, .72):
        t.box((0, y, roof_z(y) - .006), (2.1, .035, .014), CREAM)
    for x in (.02,):
        t.span((x - .02, REAR, 2.325), (x + .02, .28, 2.345), CREAM, .004)


def bulkhead(t):
    """The wall to the ammunition in the bustle, with the commander's side blast door shut."""
    y = REAR
    z0, z1, z2, z3 = RING.z, 1.62, 2.27, 2.345
    # left door opening shows the ready rack
    xa, xb = -.98, -.06
    for (x0, x1, a, b) in ((-1.10, xa, z0, z3), (xb, 1.13, z0, z3), (xa, xb, z0, z1), (xa, xb, z2, z3)):
        t.add([(x0, y, a), (x1, y, a), (x1, y, b), (x0, y, b)], [(3, 2, 1, 0)], CREAM)
    d = .16
    t.add([(xa, y, z1), (xb, y, z1), (xb, y, z2), (xa, y, z2), (xa, y - d, z1), (xb, y - d, z1), (xb, y - d, z2), (xa, y - d, z2)],
          [(7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)], BLACK)
    # seventeen round bases in three offset rows
    for row in range(3):
        k = 6 if row != 1 else 5
        for i in range(k):
            x = xa + .10 + i * .144 + (.072 if row == 1 else 0)
            z = z1 + .105 + row * .215
            c = Vector((x, y - .055, z))
            t.lathe([(.068, -.10), (.068, -.004), (.064, 0)], c, Y, BRASS, 14, cap=False)
            round_base(t, c)
            t.box(c + Vector((.066, .012, -.045)), (.012, .03, .028), STEEL, .003)
    # rails for the sliding doors
    for z in (z1 - .025, z2 + .025):
        t.span((-1.08, y, z - .018), (1.08, y + .035, z + .018), STEEL, .004)
    # the semi-ready door on the commander's side
    door(t, Vector((.56, y + .03, (z1 + z2) / 2)), .92, z2 - z1)


def round_base(t, c):
    """The steel stub base of a 120 mm round, as a disc cut from the panel sheet."""
    n, r = 14, .064
    u0, v0, u1, v1 = NAMES["round_a"]
    pts = [Vector(c)] + [Vector(c) + (X * -math.cos(a) + Z * math.sin(a)) * r for a in [math.tau * i / n for i in range(n)]]
    _, fs = t.add(pts, [(0, i + 1, (i + 1) % n + 1) for i in range(n)], "Panel")
    uv = t.bm.loops.layers.uv.get("Panel") or t.bm.loops.layers.uv.new("Panel")
    for f in fs:
        for lp in f.loops:
            d = (lp.vert.co - Vector(c)) / r
            lp[uv].uv = ((u0 + u1) / 2 - d.x * (u1 - u0) * .485, (v0 + v1) / 2 + d.z * (v1 - v0) * .485)


def door(p, c, w, h):
    p.box(c, (w, .04, h), CREAM, .008)
    for k in (-1, 0, 1):
        p.box(c + Vector((k * w * .3, .026, 0)), (.05, .018, h * .9), CREAM, .005)
    for s in (-1, 1):
        p.box(c + Vector((0, .024, s * h * .38)), (w * .94, .014, .05), CREAM, .004)
        p.bolts([c + Vector((k * w * .115, .02, s * h * .46)) for k in (-4, -2, 2, 4)], Y, .010, .008, STEEL, 6)
    p.pipe([c + Vector((-w * .40, .02, -.09)), c + Vector((-w * .40, .07, -.09)), c + Vector((-w * .40, .07, .09)), c + Vector((-w * .40, .02, .09))], .010, STEEL, 6)


def gunner(t):
    # primary sight: the body hanging from the roof, its long housing, the eyepiece and brow pad
    t.span((.52, .74, 2.02), (1.02, 1.12, 2.29), CREAM, .02)                 # sight head
    t.span((.545, .66, 1.72), (.755, .98, 2.03), CREAM, .012)                  # laser / optics box
    t.span((.53, .70, 1.985), (.77, .99, 2.03), CREAM, .008)
    t.bolts([(x, .70, 2.03) for x in (.56, .65, .74)], Z, .012, .012, STEEL, 6)
    for x in (.575, .605):
        t.span((x, .655, 1.80), (x + .008, .665, 1.93), BLACK)               # wiper slots
    t.label((.69, .6555, 1.925), X, Z, .062, .082, NAMES["danger"])
    t.box((.69, .650, 1.845), (.062, .02, .075), RED, .003)
    t.label((.69, .6385, 1.845), X, Z, .060, .073, NAMES["laser_guard"])
    t.lathe([(.017, 0), (.017, .018), (.012, .024)], (.69, .638, 1.868), -Y, STEEL, 10)
    # gauge and helmet label on the housing over the gunner's head
    t.span((.44, .72, 2.10), (.60, .92, 2.27), CREAM, .03)
    t.lathe([(.058, 0), (.058, .035), (.050, .042)], (.50, .72, 2.17), -Y, CREAM, 18, cap=False)
    disc(t, (.50, .682, 2.17), -Y, .052, "gauge_psi")
    t.label((.80, .7385, 2.20), X, Z, .11, .034, NAMES["helmet"])
    t.pipe([(.70, .735, 2.24), (.70, .67, 2.25), (.98, .67, 2.25), (.98, .735, 2.24)], .011, CREAM, 6)
    # eyepiece block with the control panel to its right
    t.span((.77, .62, 1.74), (.88, .90, 2.03), CREAM, .010)
    t.box((.825, .60, 1.86), (.10, .10, .09), BLACK, .015)
    eyepiece(t, (.825, .54, 1.86), -Y, .038, .05)
    pads(t, (.825, .545, 1.925), -Y, .15, .024)
    panel(t, (.985, .60, 1.85), (-.30, -1, 0), "gps_right", .17, .238, .10,
          knobs=((.25, .15, "k"), (.72, .16, "t"), (.25, .34, "t"), (.72, .36, "k"), (.72, .60, "k"), (.25, .85, "k"), (.72, .85, "t")))
    # auxiliary sight: a fat white tube through the front, brow pad across it
    t.cyl((.415, 1.24, 1.75), (.415, .70, 1.72), .048, CREAM, 14)
    t.lathe([(.056, 0), (.056, .05), (.050, .06)], (.415, .74, 1.722), -Y, CREAM, 14)
    eyepiece(t, (.415, .635, 1.718), -Y, .046, .06)
    t.cyl((.35, .635, 1.785), (.50, .645, 1.80), .024, RUBBER, 9)
    # manual firing device, its red handle, the elevation crank
    t.box((.50, .72, 1.56), (.12, .16, .16), CREAM, .02)
    t.lathe([(.05, 0), (.05, .04), (.03, .06)], (.50, .64, 1.60), -Y, CREAM, 12)
    t.cyl((.50, .60, 1.60), (.51, .55, 1.585), .012, RED, 8)
    t.cyl((.445, .555, 1.60), (.575, .545, 1.57), .016, RED, 8)
    t.label((.51, .533, 1.585), Vector((.13, -.01, -.03)), Vector((.03, 0, .13)), .11, .018, NAMES["manual"])
    t.lathe([(.045, 0), (.045, .02)], (.41, .60, 1.40), -Y, STEEL, 14)
    t.pipe([(.41, .58, 1.40), (.41, .55, 1.40), (.35, .55, 1.47)], .010, STEEL, 6)
    t.cyl((.35, .55, 1.47), (.35, .47, 1.47), .017, BLACK, 8)
    # power control handles on their pedestal
    t.box((.68, .66, 1.38), (.16, .20, .34), CREAM, .02)
    t.box((.68, .55, 1.42), (.10, .10, .09), CREAM, .018)
    t.cyl((.55, .52, 1.42), (.81, .52, 1.42), .018, STEEL, 8)
    for x in (.56, .80):
        grip(t, (x, .515, 1.38), (0, -.25, 1), BLACK, .13)
        t.box((x + (.026 if x < .7 else -.026), .51, 1.45), (.014, .03, .10), RED if x < .7 else BLACK, .004)
    # computer control panel on the right, thermal power box above
    panel(t, (1.03, .38, 1.66), (-1, -.45, .15), "ccp", .21, .19, .09, CREAM)
    cabinet(t, (1.03, .29, 1.95), (-1, -.30, 0), .27, .22, .13, latches=2)
    t.box((1.015, .27, 1.95), (.014, .08, .02), BLACK, .004)
    # vertical bottles, the big brace, pipes in the front corner
    t.lathe([(.035, 0), (.035, .30), (.02, .33)], (.44, 1.12, 1.80), Z, "InGrey", 12)
    t.lathe([(.026, 0), (.026, .16)], (.505, .80, 1.78), Z, CREAM, 10)
    t.lathe([(.027, 0), (.027, .05), (.02, .055)], (.505, .80, 1.94), Z, RED, 10)
    t.cyl((.42, 1.10, 2.27), (.50, .74, 1.77), .012, BRASS, 7)
    cable(t, [(.50, .74, 2.11), (.47, .72, 2.04), (.47, .78, 1.95), (.47, .80, 1.60)], .006, STEEL)
    for k, x in enumerate((.90, .94, .98)):
        cable(t, [(x, .98, 2.05), (x + .02, .94, 1.95), (x + .02, .84, 1.75), (x, .80, 1.56)], .008)
    cable(t, [(.52, 1.12, 2.24), (.36, 1.0, 2.24), (.36, 1.1, 2.12), (.44, 1.15, 2.05)], .009)
    # seat: small pad, curved back
    seat(t, (.70, .10, 1.10), .34, .30)
    t.hexa([(.55, -.10, 1.16), (.85, -.10, 1.16), (.85, -.05, 1.16), (.55, -.05, 1.16), (.58, -.17, 1.46), (.82, -.17, 1.46), (.82, -.11, 1.46), (.58, -.11, 1.46)], SEAT, .02)
    t.box((.70, .06, .88), (.12, .16, .38), CREAM, .01)
    t.box((.64, .64, .74), (.30, .16, .04), STEEL, .01)


def disc(t, c, n, r, name, k=20):
    """A round dial face."""
    c = Vector(c)
    rt, up = face(n)
    u0, v0, u1, v1 = NAMES[name]
    pts = [c] + [c + (rt * math.cos(a) + up * math.sin(a)) * r for a in [math.tau * i / k for i in range(k)]]
    _, fs = t.add(pts, [(0, i + 1, (i + 1) % k + 1) for i in range(k)], "Panel")
    uv = t.bm.loops.layers.uv.get("Panel") or t.bm.loops.layers.uv.new("Panel")
    for f in fs:
        for lp in f.loops:
            d = (lp.vert.co - c) / r
            lp[uv].uv = ((u0 + u1) / 2 + d.dot(rt) * (u1 - u0) * .47, (v0 + v1) / 2 + d.dot(up) * (v1 - v0) * .47)


def commander(t):
    # sight extension: tube back from the gunner's sight, the drop box, the eyecup
    t.cyl((.66, .80, 2.20), (.66, .36, 2.20), .055, CREAM, 14)
    t.prism([(.18, 2.10), (.40, 2.06), (.42, 2.28), (.18, 2.28)], 'x', .555, .765, CREAM, .012)
    t.bolts([(.5545, y, z) for y in (.21, .30, .39) for z in (2.115, 2.265)], -X, .008, .006, STEEL, 6)
    t.label((.5545, .30, 2.20), -Y, Z, .11, .046, NAMES["plate"])
    t.lathe([(.075, 0), (.070, .03), (.052, .09)], (.655, .185, 2.165), -Y, CREAM, 16)
    eyepiece(t, (.655, .045, 2.165), -Y, .055, .06)
    pads(t, (.655, .055, 2.245), -Y, .20, .024)
    # .50 cal sight and its elevation wheel under the front of the cupola
    t.box((.40, .10, 2.25), (.10, .16, .12), CREAM, .015)
    eyepiece(t, (.40, .012, 2.25), -Y, .030, .03)
    t.pipe([(.24 + math.cos(k * math.tau / 14) * .06, .06, 2.24 + math.sin(k * math.tau / 14) * .06) for k in range(14)], .009, BLACK, 6, True)
    t.cyl((.24, .06, 2.24), (.24, .14, 2.24), .014, STEEL, 8)
    t.cyl((.30, .06, 2.24), (.30, -.02, 2.24), .012, BLACK, 8)
    # vision blocks round the cupola: frames with the daylight in them
    for k in range(6):
        m = Matrix.Rotation(-math.radians(k * 60), 3, 'Z')
        o = Vector((CUPOLA.x, CUPOLA.y, 2.52))
        q = lambda x, y, z: o + m @ Vector((x, y, z))
        for a, b in (((-.15, .335, .035), (.15, .40, .065)), ((-.15, .335, -.05), (.15, .40, -.03)), ((-.15, .335, -.05), (-.115, .40, .06)), ((.115, .335, -.05), (.15, .40, .06))):
            c = q(*[(a[i] + b[i]) / 2 for i in range(3)])
            t.box(c, [abs(a[i] - b[i]) for i in range(3)], BLACK, 0, m)
        t.add([q(-.115, .392, -.03), q(.115, .392, -.03), q(.115, .392, .035), q(-.115, .392, .035)], [(3, 2, 1, 0)], WINDOW)
    o = Vector((CUPOLA.x, CUPOLA.y, 2.585))
    t.sheet([ring(o.x, o.y, o.z, .40), ring(o.x, o.y, o.z, .29)], CREAM, -Z)
    t.facing(t.lathe([(.29, 0), (.29, .03), (0, .035)], o, Z, CREAM, 24, cap=False), o - Z * .1)
    t.facing(t.lathe([(.20, 0), (.18, -.035), (0, -.04)], o + Z * .03, Z, SEAT, 18, cap=False), o - Z * .8)      # head pad in the hatch
    t.pipe([o + Vector((-.12, -.24, .02)), o + Vector((-.12, -.24, -.03)), o + Vector((.12, -.24, -.03)), o + Vector((.12, -.24, .02))], .010, STEEL, 6)
    # his panel on the right wall and the power control handle under it
    panel(t, (1.075, -.02, 2.06), (-1, -.12, -.10), "tcp", .33, .23, .07, BLACK,
          knobs=((.52, .54, "t"), (.625, .54, "b"), (.79, .54, "b"), (.93, .54, "t")))
    t.box((1.05, .02, 1.79), (.14, .16, .08), CREAM, .018)
    t.lathe([(.042, 0), (.042, .12), (.03, .13)], (.99, .02, 1.79), -X, CREAM, 12)
    grip(t, (.90, .02, 1.79), (-.15, -.2, 1), BLACK, .15)
    coil(t, (.92, .05, 1.90), (1.09, .16, 1.70), .016, 8)
    # intercom box, light, boxes down the wall
    cabinet(t, (1.045, -.36, 2.10), -X, .16, .14, .10, OLIVE, False)
    t.lathe([(.013, 0), (.011, .018)], (1.045, -.32, 2.13), -X, BLACK, 8)
    t.lathe([(.013, 0), (.011, .018)], (1.045, -.40, 2.13), -X, BLACK, 8)
    coil(t, (1.02, -.36, 2.04), (.95, -.42, 1.62), .020, 11)
    cabinet(t, (1.03, -.68, 1.96), -X, .34, .24, .12, OLIVE, False, ("radio", .32, .10))
    t.pipe([(1.03, -.83, 1.88), (.98, -.83, 1.88), (.98, -.53, 1.88), (1.03, -.53, 1.88)], .008, STEEL, 5)
    cabinet(t, (1.04, -.62, 1.68), -X, .40, .20, .12, CREAM, True)
    t.label((1.135, .36, 2.235), -Y, Z, .13, .056, NAMES["caution"])
    t.lathe([(.05, 0), (.05, .03), (.035, .045), (0, .05)], (.98, -.78, 2.345), -Z, "InLamp", 12)
    for k in range(3):
        cable(t, [(1.12, .30 - k * .02, 2.31), (1.11, -.10, 2.31 - k * .014), (1.11, -.50, 2.31 - k * .014), (1.10, -.86, 2.30)], .008)
    # seat with its perforated guard, the platform he stands on
    seat(t, (.66, -.56, 1.40), .38, .32, SEAT, .08)
    t.box((.66, -.56, 1.31), (.40, .34, .05), BLACK, .01)
    t.hexa([(.48, -.86, 1.50), (.86, -.86, 1.50), (.86, -.79, 1.50), (.48, -.79, 1.50), (.48, -.885, 1.80), (.86, -.885, 1.80), (.86, -.83, 1.80), (.48, -.83, 1.80)], SEAT, .02)
    t.span((.44, -.76, FLOOR_Z), (.46, -.36, 1.34), "InMesh")
    t.box((.66, -.56, 1.0), (.10, .14, .60), CREAM, .01)
    t.box((.60, -.32, 1.02), (.38, .16, .025), STEEL, .005)
    # the white box and red-topped fire bottle beside him
    t.span((.26, -.78, FLOOR_Z), (.42, -.40, 1.22), CREAM, .012)
    t.pipe([(.30, -.44, 1.22), (.30, -.44, 1.27), (.30, -.62, 1.27), (.30, -.62, 1.22)], .007, BRASS, 5)
    t.lathe([(.055, 0), (.06, .02), (.06, .26), (.03, .31), (.03, .34)], (.34, -.29, FLOOR_Z), Z, RED, 12)
    t.box((.34, -.29, FLOOR_Z + .36), (.03, .09, .03), STEEL, .005)


def loader(t):
    # coax ammunition box and its feed chute, left front
    t.span((-1.0, .52, RING.z), (-.44, 1.02, 1.96), CREAM, .012)
    t.span((-1.01, .51, 1.935), (-.43, 1.03, 1.975), CREAM, .006)
    t.label((-.72, .5185, 1.80), X, Z, .34, .072, NAMES["ammo"])
    for x in (-.88, -.56):
        t.box((x, .512, 1.925), (.03, .015, .07), STEEL, .003)
    t.loft([[(x, y, z + d) for x, d in ((-.60, 0), (-.44, 0), (-.44, .02), (-.60, .02))] for y, z in ((.72, 1.97), (.78, 2.09), (.94, 2.13))], BLACK)
    # his panel on the left wall, intercom box, night light, gloves box
    panel(t, (-1.035, .18, 2.10), (1, -.05, -.10), "loader", .27, .172, .07, BLACK, knobs=((.73, .29, "k"), (.18, .71, "t")))
    cabinet(t, (-1.02, -.18, 2.10), X, .16, .14, .09, OLIVE, False)
    for y in (-.14, -.22):
        t.lathe([(.013, 0), (.011, .018)], (-1.02, y, 2.13), X, BLACK, 8)
    coil(t, (-1.0, -.18, 2.04), (-.94, -.30, 1.66), .020, 11)
    cabinet(t, (-1.0, -.10, 1.72), X, .46, .22, .12, CREAM, True, None, .01, 3)
    cabinet(t, (-1.01, -.62, 1.80), X, .30, .34, .11, CREAM, True)
    t.label((-1.09, -.62, 2.13), Y, Z, .13, .056, NAMES["caution"])
    t.lathe([(.045, 0), (.045, .03), (.03, .045), (0, .05)], (-.95, .22, 2.345), -Z, "InLampBlue", 12)
    t.lathe([(.05, 0), (.05, .03), (.035, .045), (0, .05)], (-.95, -.78, 2.345), -Z, "InLamp", 12)
    # stowed helmets and a canvas bag against the wall
    helmet(t, Vector((-.86, .30, 1.60)))
    t.box((-.98, .36, 1.62), (.16, .22, .16), OLIVE, .04)
    # pipes and wiring on the ceiling and along the wall
    for k in range(4):
        cable(t, [(-.98 + k * .02, .86, 2.27), (-1.02 + k * .018, .40, 2.32), (-1.05 + k * .018, -.10, 2.325), (-1.05 + k * .018, -.88, 2.32)], .009, CABLE if k % 2 else CREAM)
    for y in (.5, .05, -.45):
        t.box((-1.02, y, 2.325), (.11, .03, .03), STEEL, .004)
    t.cyl((-.30, .60, 2.30), (-.30, -.80, 2.325), .016, CREAM, 8)
    # seat, folding knee switch, grab handle
    t.lathe([(.16, 0), (.17, .02), (.17, .055), (.15, .075), (0, .08)], (-.72, -.58, 1.16), Z, SEAT, 18)
    t.cyl((-.72, -.58, FLOOR_Z), (-.72, -.58, 1.17), .032, CREAM, 10)
    t.box((-.18, -.86, 1.24), (.14, .03, .20), BLACK, .008)
    t.pipe([(-.20, .16, 2.33), (-.20, .16, 2.27), (-.42, .16, 2.27), (-.42, .16, 2.33)], .012, STEEL, 6)
    # turret drive's hydraulic reservoir over the gun
    t.span((-.27, .86, 2.17), (.33, 1.20, 2.27), "InTan", .03)
    t.label((.03, .8585, 2.22), X, Z, .30, .075, NAMES["min_level"])
    cable(t, [(-.22, .86, 2.25), (-.18, .80, 2.29), (.0, .80, 2.29), (.05, .86, 2.27)], .010)
    cable(t, [(.12, .86, 2.27), (.16, .80, 2.29), (.30, .80, 2.29), (.34, .90, 2.25)], .010)
    # hull floor below his feet: stowage and a spare box
    t.span((-.98, .30, FLOOR_Z), (-.60, .72, 1.02), CREAM, .012)
    t.box((-.79, .51, 1.03), (.40, .44, .025), CREAM, .005)
    t.box((-.30, .72, .80), (.40, .30, .26), OLIVE, .012)


def clutter(t):
    """Wiring looms, clips, ribs and stowage that fill the bare stretches of wall."""
    for s, x in ((1, 1.137), (-1, -1.108)):
        for y in (.18, -.26, -.48, -.90):
            t.box((x * .992, y, 1.93), (.022, .035, .80), CREAM, .005)
        for k in range(3):
            z = 1.585 + k * .024
            cable(t, [(x - s * .025, .60, z), (x - s * .018, .1, z), (x - s * .018, -.4, z), (x - s * .02, -.88, z)], .010, CABLE if k else CREAM)
        for y in (.40, .0, -.30, -.70):
            t.box((x - s * .022, y, 1.61), (.034, .025, .085), STEEL, .003)
    # looms dropping from the commander's panel and the radio to the ring
    for k in range(4):
        cable(t, [(1.09, .10 - k * .022, 1.95), (1.085, .13 - k * .022, 1.82), (1.10, .10 - k * .03, 1.70), (1.08, .08 - k * .03, 1.545)], .008)
        cable(t, [(1.08, -.56 - k * .03, 1.85), (1.06, -.52 - k * .03, 1.81), (1.09, -.44 - k * .02, 1.70), (1.08, -.42 - k * .02, 1.545)], .008)
        cable(t, [(-1.07, .10 + k * .03, 2.02), (-1.05, .11 + k * .03, 1.90), (-1.08, .20 + k * .02, 1.75), (-1.06, .20 + k * .02, 1.545)], .008)
    # ventilation hose from the bulkhead to the commander's side
    hose = [Vector(p) for p in ((1.05, -.90, 1.60), (1.03, -.84, 1.66), (1.03, -.80, 1.80), (1.06, -.86, 1.95))]
    t.pipe(hose, .030, OLIVE, 8)
    for a, b in zip(hose, hose[1:]):
        for i in range(5):
            t.lathe([(.034, -.005), (.034, .005)], a.lerp(b, i / 5), b - a, OLIVE, 8, cap=False)
    # turret power box and junction boxes on the ring ledge
    cabinet(t, (.93, .62, 1.60), (-.5, -1, 0), .20, .12, .12, CREAM, False)
    for x in (.89, .93, .97):
        t.lathe([(.014, 0), (.014, .022), (.010, .03)], (x, .605 - (x - .93) * .5 + .0, 1.60), (-.5, -1, 0), STEEL, 8)
    cabinet(t, (-.40, 1.02, 1.62), -Y, .14, .16, .12, CREAM, False)
    # first-aid tin, torch in its clips, flat stowage pocket
    cabinet(t, (-1.02, -.40, 1.97), X, .12, .16, .07, OLIVE, True, None, .006, 1)
    t.cyl((-1.06, -.80, 1.64), (-1.06, -.80, 1.86), .022, OLIVE, 9)
    t.lathe([(.030, 0), (.030, .04)], (-1.06, -.80, 1.86), Z, OLIVE, 9)
    t.box((-1.06, .44, 1.90), (.05, .20, .22), "InCanvas", .015)
    t.box((-1.03, .44, 1.985), (.012, .19, .07), "InCanvas", .004)
    # ceiling: conduit loom and lamps over the breech
    for k in range(3):
        cable(t, [(.10 + k * .022, .28, 2.33), (.09 + k * .022, -.2, 2.334), (.08 + k * .022, -.88, 2.33)], .009, CABLE if k != 1 else CREAM)
    for y in (.1, -.35, -.75):
        t.box((.115, y, 2.334), (.10, .022, .026), STEEL, .003)


def helmet(t, c):
    t.lathe([(.115, -.02), (.125, .04), (.11, .11), (.07, .155), (0, .17)], c, Z, OLIVE, 14, True)
    for s in (-1, 1):
        t.lathe([(.045, 0), (.05, .02), (.03, .045), (0, .05)], c + Vector((0, s * .11, .02)), (0, s, 0), RUBBER, 10)


def turret_inside():
    t = Part("TurretInside", RING)
    shell(t)
    bulkhead(t)
    gunner(t)
    commander(t)
    loader(t)
    clutter(t)
    return t


def ready_door():
    p = Part("ReadyDoor", (-.52, REAR + .085, 1.945))
    door(p, Vector((-.52, REAR + .085, 1.945)), .92, .65)
    return p


def breech():
    g = Part("Breech", TRUNNION)
    z = TRUNNION.z
    ax = lambda y: Vector((0, y, z))
    # recoil cylinder in the cradle, the collar with its bolts, brackets on top
    g.lathe([(.235, 1.56), (.235, 1.30), (.222, 1.28), (.222, 1.02), (.250, 1.00), (.250, .955), (.20, .95)], (0, 0, z), Y, CREAM, 24, cap=False)
    g.bolts([ax(.955) + X * math.cos(a) * .228 + Z * math.sin(a) * .228 for a in [math.tau * k / 14 for k in range(14)]], -Y, .011, .012, STEEL, 6)
    for x in (-.15, .15):
        g.box((x, 1.16, z + .20), (.06, .16, .09), CREAM, .012)
    g.box((0, 1.16, z + .245), (.36, .05, .03), BRASS, .004)
    g.cyl((.21, 1.26, z + .13), (.21, .98, z + .13), .035, STEEL, 10)
    # breech ring: a great dark block, open behind for the chamber
    w, y0, y1, zb, zt = .235, .955, .50, z - .27, z + .20
    n = 24
    hole = [(math.cos(math.tau * k / n) * .088, y1, z + math.sin(math.tau * k / n) * .088) for k in range(n)]
    c = .035
    out = [(-w + c, zb), (w - c, zb), (w, zb + c), (w, zt - c * 2), (w - c * 2, zt), (-w + c * 2, zt), (-w, zt - c * 2), (-w, zb + c)]
    g.sheet([[(x, y1, zz) for x, zz in out], hole], BLACK, -Y)
    g.loft([[(x, y0, zz) for x, zz in out], [(x, y1, zz) for x, zz in out]], BLACK, cap=False)
    a, b = [(x, y1, zz) for x, _, zz in hole], [(x * .80, y1 + .28, z + (zz - z) * .80) for x, _, zz in hole]
    vs, fs = g.loft([a, b], STEEL, True, cap=False)
    for f in fs:
        f.normal_flip() if f.normal.dot(f.calc_center_median() - Vector((0, f.calc_center_median().y, z))) > 0 else None
    g.add([Vector((0, y1 + .28, z))] + [Vector(q) for q in b], [(0, (k + 1) % n + 1, k + 1) for k in range(n)], "InVoid")
    # operating handle, armed/safe lever on the loader's side
    g.cyl((-w, .62, z - .08), (-w - .045, .62, z - .08), .032, STEEL, 12)
    g.pipe([(-w - .035, .62, z - .08), (-w - .045, .50, z - .02), (-w - .045, .44, z + .03)], .013, STEEL, 7)
    g.cyl((-w - .045, .445, z + .025), (-w - .045, .37, z + .075), .019, BLACK, 8)
    # recoil guard: a heavy grey box with a trough down the middle where the stub case drops
    ya, yb, m = .56, -.16, 10

    def section(y, top, half, deep):
        """Across the guard at y: outside, over the top, down round the trough and back."""
        arc = [(half * math.cos(math.pi * k / m), top - .05 - deep * math.sin(math.pi * k / m)) for k in range(m + 1)]
        pts = [(.255, z - .25), (.285, z - .20), (.285, top - .05), (.245, top), (half + .012, top)] + arc
        pts += [(-half - .012, top), (-.245, top), (-.285, top - .05), (-.285, z - .20), (-.255, z - .25)]
        return [(x, y, zz) for x, zz in pts]
    g.loft([section(ya, z + .17, .135, .235), section(.30, z + .165, .135, .235), section(.02, z + .10, .150, .19), section(yb, z + .015, .165, .13)], "InGuard")
    for s in (-1, 1):
        g.box((s * .205, .20, z + .165), (.05, .22, .03), "InGuard", .010, Matrix.Rotation(.12, 3, 'X'))
        g.box((s * .165, .36, z + .172), (.05, .08, .035), "InGuard", .008)
        g.bolts([(s * .286, y, z - .10) for y in (-.05, .15, .35)], (s, 0, 0), .012, .010, STEEL, 6)
        g.box((s * .235, -.185, z - .06), (.085, .05, .11), "InGuard", .012)
        g.box((s * .235, -.215, z - .03), (.10, .03, .03), STEEL, .006)
    g.span((-.245, ya - .01, z + .10), (.245, .97, z + .205), "InGuard", .03)
    g.box((-.14, .80, z + .207), (.16, .07, .003), CREAM)
    g.lathe([(.030, 0), (.034, .008), (.022, .014), (0, .008)], (.06, .70, z + .205), Z, BLACK, 12)
    for x, y in ((-.19, .62), (.19, .62), (-.19, .92), (.19, .92)):
        g.lathe([(.012, 0), (.012, .006), (0, .007)], (x, y, z + .205), Z, STEEL, 6)
    g.box((0, -.17, z - .20), (.46, .03, .07), "InGuard", .008)
    g.cyl((-.235, -.26, z - .09), (-.235, -.18, z - .09), .024, STEEL, 10)
    g.cyl((.235, -.24, z - .09), (.235, -.18, z - .09), .018, BRASS, 8)
    # loader's shoulder guard, folded up on the left
    g.pipe([(-.30, .50, z + .10), (-.34, .42, z + .16), (-.34, -.10, z + .10), (-.30, -.14, z + .02)], .016, CREAM, 7)
    g.box((-.345, .14, z + .13), (.03, .40, .08), SEAT, .012)
    # coaxial machine gun, right of the breech
    c = Vector((.313, 1.02, 2.045))
    g.box(c, (.062, .46, .10), "InGuard", .008)
    g.box(c + Vector((0, -.02, .062)), (.056, .24, .028), "InGuard", .006)
    for k in range(8):
        g.box(c + Vector((0, -.10 + k * .024, .080)), (.034, .010, .010), BLACK)
    g.lathe([(.032, 0), (.030, .10), (.024, .13), (.026, .15), (.020, .17)], c + Vector((0, -.23, 0)), -Y, STEEL, 12)
    g.cyl(c + Vector((0, .22, 0)), (.313, 1.60, 2.045), .016, STEEL, 8)
    g.box(c + Vector((0, .02, -.075)), (.10, .24, .05), CREAM, .008)
    cable(g, [c + Vector((.02, -.20, -.04)), c + Vector((.06, -.30, -.12)), c + Vector((.05, -.36, -.28))], .005, STEEL)
    return g


def breech_block():
    """The block that slides down behind the chamber; at rest (closed) in the model."""
    o = Vector((0, .60, TRUNNION.z))
    p = Part("BreechBlock", o)
    p.box(o + Vector((0, -.112, -.01)), (.21, .022, .22), STEEL, .006)
    p.lathe([(.022, 0), (.022, .008), (.010, .012)], o + Vector((0, -.123, .0)), -Y, BLACK, 10)
    p.box(o + Vector((0, -.124, -.07)), (.12, .008, .02), BLACK)
    return p


def shell_round():
    """The 120 mm round the loader is handling: steel base, olive combustible case, dark nose."""
    p = Part("Round", (0, 0, 0))
    p.lathe([(0, -.40), (.074, -.40), (.078, -.395), (.078, -.385), (.074, -.38), (.074, -.30)], (0, 0, 0), Y, BRASS, 16, cap=False)
    p.lathe([(.074, -.30), (.074, .06), (.060, .13)], (0, 0, 0), Y, OLIVE, 16, cap=False)
    p.lathe([(.060, .13), (.059, .28), (.056, .33), (.022, .40), (.020, .47), (0, .475)], (0, 0, 0), Y, BLACK, 16, cap=False)
    p.lathe([(.0605, .17), (.0605, .185)], (0, 0, 0), Y, "InRed", 16, cap=False)
    return p


# --- driver --------------------------------------------------------------------------------------
def driver():
    d = Part("DriverInside")
    w = .58
    # tunnel section: rear bulkhead (open under the turret), sides, floor, roof falling with the glacis
    # his head is up among the periscopes: the roof there is drawn a little higher than the deck, so
    # that he looks straight out through them (the hull's outside is not drawn in this view)
    prof = [(.98, .50, 1.50), (2.14, .50, 1.50), (2.15, .50, 1.335), (3.02, .50, 1.27), (3.42, .84, 1.22)]
    for (y0, f0, r0), (y1, f1, r1) in zip(prof, prof[1:]):
        d.add([(-w, y0, f0), (-w, y1, f1), (-w, y1, r1), (-w, y0, r0)], [(0, 1, 2, 3)], CREAM)
        d.add([(w, y0, f0), (w, y1, f1), (w, y1, r1), (w, y0, r0)], [(3, 2, 1, 0)], CREAM)
        d.add([(-w, y0, f0), (w, y0, f0), (w, y1, f1), (-w, y1, f1)], [(0, 1, 2, 3)], FLOOR)
        if y0 > 2.145:
            d.add([(-w, y0, r0), (w, y0, r0), (w, y1, r1), (-w, y1, r1)], [(3, 2, 1, 0)], CREAM)
    d.add([(-w, 3.42, .84), (w, 3.42, .84), (w, 3.42, 1.22), (-w, 3.42, 1.22)], [(0, 1, 2, 3)], CREAM)
    d.add([(-w, .98, .50), (w, .98, .50), (w, .98, 1.50), (-w, .98, 1.50)], [(3, 2, 1, 0)], "InVoid")
    # roof with the hatch hole; the periscopes stand in its front edge
    zz = lambda y: 1.50
    hole = [(x, y, zz(y)) for x, y, _ in ring(0, 1.72, 0, .36, 28)]
    d.sheet([[(-w, .98, zz(.98)), (w, .98, zz(.98)), (w, 2.15, zz(2.15)), (-w, 2.15, zz(2.15))], hole], CREAM, -Z)
    d.facing(d.loft([hole, [(x, y, 1.60) for x, y, _ in hole]], CREAM, True, cap=False), (0, 1.72, 1.55))
    d.sheet([[(x, y, 1.60) for x, y, _ in hole]], CREAM, -Z)
    d.facing(d.lathe([(.22, 0), (.20, -.03), (0, -.035)], (0, 1.68, 1.60), Z, SEAT, 18, cap=False), (0, 1.68, .8))
    for a in (-38, 0, 38):
        m = Matrix.Rotation(math.radians(-a), 3, 'Z')
        o = Vector((0, 1.72, 1.42))
        q = lambda x, y, z: o + m @ Vector((x, y, z))
        for lo, hi in (((-.165, .37, .052), (.165, .43, .085)), ((-.165, .35, -.095), (.165, .43, -.048)), ((-.165, .37, -.05), (-.125, .43, .055)), ((.125, .37, -.05), (.165, .43, .055))):
            d.box(q(*[(lo[i] + hi[i]) / 2 for i in range(3)]), [abs(lo[i] - hi[i]) for i in range(3)], BLACK, .004, m)
        d.add([q(-.125, .415, -.048), q(.125, .415, -.048), q(.125, .415, .052), q(-.125, .415, .052)], [(0, 1, 2, 3)], WINDOW)
        for x in (-.10, .10):
            d.lathe([(.012, 0), (.012, .012), (0, .014)], q(x, .35, -.072), m @ -Y, STEEL, 6)
    for s in (-1, 1):       # the roof's front edge either side of them, and the shelf under them
        edge = [(.34, 1.93), (.60, 1.86), (.60, 1.92), (.36, 1.99)]
        shelf = [(0, 2.06), (.60, 1.86), (.60, 2.16), (0, 2.16)]
        for poly, z0, z1 in ((edge, 1.325, 1.505), (shelf, 1.325, 1.337)):
            d.prism([(s * x, y) for x, y in poly], 'z', z0, z1, CREAM)
    bar(d)
    # gauges to the left of the bar, master panel on the right
    panel(d, (-.40, 2.36, 1.12), (.55, -1, .15), "driver_gauges", .29, .207, .10, BLACK)
    panel(d, (.46, 1.98, 1.13), (-1, -.62, .18), "driver_master", .40, .186, .10, BLACK,
          knobs=[(.095 + k * .16, .24, "t") for k in range(6)] + [(.91, .79, "k")])
    # fire handles, parking brake, shut-off
    for k in range(2):
        q = Vector((-.50, 1.98 + k * .10, 1.22))
        d.cyl(q, q + Vector((.06, -.02, 0)), .008, STEEL, 6)
        d.cyl(q + Vector((.06, -.02, -.04)), q + Vector((.06, -.02, .04)), .011, RED, 8)
    cabinet(d, (-.50, 2.03, 1.21), X, .30, .14, .08, CREAM, False)
    d.pipe([(.34, 2.60, .72), (.34, 2.42, .86), (.34, 2.34, .98)], .013, STEEL, 7)
    d.cyl((.34, 2.35, .96), (.34, 2.28, 1.06), .021, BLACK, 8)
    # seat: reclined, in three padded pieces, with a headrest
    for a, b, wd, t in (((2.02, .66), (1.62, .60), .44, .09), ((1.60, .62), (1.24, .96), .42, .09), ((1.22, .99), (1.12, 1.18), .24, .08)):
        a, b = Vector((0, *a)), Vector((0, *b))
        m = Matrix.Rotation(math.atan2(b.z - a.z, b.y - a.y), 3, 'X')
        d.box((a + b) / 2, (wd, (b - a).length, t), SEAT, .03, m)
    d.box((0, 1.70, .54), (.36, .50, .06), CREAM, .008)
    # service brake: a wide pedal, footrest beside it
    d.hexa([(.02, 2.98, .62), (.22, 2.98, .62), (.22, 3.01, .60), (.02, 3.01, .60), (.02, 3.07, .84), (.22, 3.07, .84), (.22, 3.10, .82), (.02, 3.10, .82)], RUBBER, .006)
    d.cyl((.12, 3.09, .78), (.12, 3.36, .92), .016, STEEL, 7)
    d.box((-.20, 3.05, .66), (.22, .05, .24), STEEL, .006, Matrix.Rotation(-.35, 3, 'X'))
    # stowage and fittings on the walls
    cabinet(d, (-.50, 1.52, 1.02), X, .40, .34, .09, CREAM, True)
    cabinet(d, (.50, 1.42, 1.06), -X, .30, .26, .09, CREAM, True)
    cabinet(d, (.50, 1.44, .72), -X, .40, .30, .10, OLIVE, True)
    d.lathe([(.055, 0), (.055, .34), (.03, .38)], (-.49, 2.62, .56), Z, RED, 12)
    d.lathe([(.05, 0), (.05, .03), (.035, .045), (0, .05)], (-.42, 1.30, 1.44), -Z, "InLamp", 12)
    for k in range(3):
        cable(d, [(-.55, 1.05, 1.40 - k * .022), (-.55, 1.9, 1.36 - k * .022), (-.54, 2.5, 1.32 - k * .022), (-.50, 3.0, 1.22 - k * .03)], .009)
        cable(d, [(.55, 1.05, 1.40 - k * .022), (.55, 2.2, 1.345 - k * .022), (.54, 2.7, 1.29 - k * .022), (.46, 3.2, 1.12 - k * .03)], .009)
    hose = [(.55, 2.62, 1.24), (.42, 2.60, 1.24), (.28, 2.62, 1.235), (.20, 2.66, 1.20)]
    d.pipe(hose, .030, RUBBER, 9)
    for i in range(12):
        c = Vector(hose[0]).lerp(Vector(hose[2]), i / 11)
        d.lathe([(.034, -.006), (.034, .006)], c, X, RUBBER, 9, cap=False)
    d.pipe([(-.55, 2.55, 1.235), (-.18, 2.55, 1.235)], .026, "InGrey", 9)
    return d


def bar(d):
    """The steering and throttle bar with the gear selector under it, after the driver's photo."""
    c = Vector((0, 2.42, 1.13))
    d.box(c + Vector((0, .03, .085)), (.30, .05, .052), CREAM, .006)
    d.label(c + Vector((0, .0045, .085)), X, Z, .292, .048, NAMES["driver_alert"])
    for x, m in ((-.112, RED), (-.052, "InAmber"), (.105, RED)):
        d.lathe([(.010, 0), (.009, .006), (0, .009)], c + Vector((x, .004, .085)), -Y, m, 8)
    for x in (.0, .055):
        d.lathe([(.013, 0), (.013, .006), (.007, .006), (.007, .010), (0, .010)], c + Vector((x, .004, .085)), -Y, BLACK, 6, False)
    # cover, ends, ribbed twist grips
    d.box(c, (.26, .09, .085), CREAM, .018)
    d.bolts([c + Vector((x, -.045, -.028)) for x in (-.118, .118)], -Y, .010, .006, BRASS, 8)
    for s in (-1, 1):
        d.lathe([(.043, 0), (.046, .006), (.043, .012), (.020, .014)], c + Vector((s * .13, 0, 0)), (s, 0, 0), BLACK, 14)
        prof = [(.018, .012), (.018, .035), (.036, .036), (.036, .042)]
        for k in range(12):
            prof += [(.0245, .046 + k * .011), (.028, .050 + k * .011), (.0245, .055 + k * .011)]
        prof += [(.030, .19), (.022, .20), (0, .201)]
        d.lathe(prof, c + Vector((s * .13, 0, 0)), Vector((s, -.22, -.06)), RUBBER, 12)
    # selector housing: slot with notches, the brown knob, the round bottom cover
    q = c + Vector((0, 0, -.115))
    d.box(q + Vector((0, .01, .058)), (.25, .08, .02), CREAM, .004)
    d.box(q, (.17, .085, .10), CREAM, .012)
    for s in (-1, 1):
        d.box(q + Vector((s * .10, 0, .02)), (.05, .07, .06), CREAM, .010)
        d.lathe([(.018, 0), (.018, .008), (.008, .009), (.008, .016)], q + Vector((s * .102, -.036, .022)), -Y, STEEL, 6, False)
    d.box(q + Vector((0, -.041, .022)), (.13, .006, .020), "InVoid")
    for x in (-.055, -.02, .02, .055):
        d.box(q + Vector((x, -.0415, .037)), (.008, .006, .014), "InVoid")
    d.box(q + Vector((-.025, -.058, .010)), (.042, .034, .022), "InKnob", .006)
    d.lathe([(.095, 0), (.095, .012), (.07, .035), (.02, .045), (0, .045)], q + Vector((0, 0, -.05)), -Z, CREAM, 20)
    d.bolts([q + Vector((math.cos(a) * .084, math.sin(a) * .084, -.062)) for a in [math.tau * k / 8 for k in range(8)]], -Z, .009, .007, STEEL, 6)
    d.cyl(q + Vector((0, .03, -.05)), q + Vector((0, .30, -.50)), .035, CREAM, 10)
    cable(d, [q + Vector((-.10, .02, -.02)), q + Vector((-.14, .06, -.10)), q + Vector((-.12, .12, -.22)), q + Vector((-.16, .2, -.40))], .009)
    cable(d, [q + Vector((-.09, .0, .02)), q + Vector((-.11, .0, -.06)), q + Vector((-.09, .08, -.16)), q + Vector((-.05, .2, -.36))], .007)


def all_parts():
    return [(turret_inside(), None), (ready_door(), "TurretInside"), (breech(), "TurretInside"), (breech_block(), "Breech"), (shell_round(), None), (driver(), None)]
