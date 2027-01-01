"""The machine guns on the roofs of the 1988 vehicles, each modelled once after photographs and mounted where it belongs:
NSVT (12.7 mm, on the remote mount of the Soviet tanks), M2HB (.50), MG3 and PKT (7.62 mm).
Shaped with craft.py. Every gun points along +Y with its bore on the line x = 0, z = 0 of its own frame;
`c` is where that frame sits in the part. The real lengths: NSVT 1.56 m, M2HB 1.65 m, MG3 1.23 m, PKT 1.10 m.
"""
import math
import craft
from craft import cube, span, extrude, bridge, rounded, tube
from kit import *


BRASS = "Brass"


class at:
    """`with at(part, c):` works in the gun's own frame."""
    def __init__(self, t, c, turn=None):
        self.t, self.m = t, Matrix.Translation(c) @ (turn.to_4x4() if turn else Matrix.Identity(4))

    def __enter__(self):
        self.old = self.t.mx.copy()
        self.t.mx = self.old @ self.m

    def __exit__(self, *a):
        self.t.mx = self.old


Y, Z = (0, 1, 0), (0, 0, 1)


def belt(t, pts, n, r, length, out=Y):
    """Cartridges side by side in their links along a curve; they lie along `out`."""
    pts = [V(p) for p in pts]
    d = [0.0]
    for a, b in zip(pts, pts[1:]):
        d.append(d[-1] + (b - a).length)
    o = V(out)
    for k in range(n):
        s = d[-1] * k / (n - 1)
        i = max(j for j in range(len(pts) - 1) if d[j] <= s + 1e-9)
        p = pts[i].lerp(pts[i + 1], (s - d[i]) / (d[i + 1] - d[i]))
        t.lathe([(0, -length * .5), (r, -length * .5), (r, length * .16), (r * .55, length * .26), (r * .5, length * .34), (0, length * .5)], p, o, BRASS, 6, cap=False)
        t.lathe([(r * .9, -length * .28), (r * 1.16, -length * .28), (r * 1.16, length * .02), (r * .9, length * .02)], p, o, GUN, 6, cap=False)


def box_ribbed(t, a, b, ribs, slot=None, mat=PAINT):
    """A pressed-steel ammunition box from a to b: beads along both flanks, lid with a turned-down rim, latch, handle."""
    a, b = V(a), V(b)
    span(a, b - V((0, 0, .022))).bevel(.009, 2).to(t, mat)
    span(V((a.x - .006, a.y - .006, b.z - .026)), V((b.x + .006, b.y + .006, b.z))).bevel(.005, 1).to(t, mat)
    h = b.z - a.z
    for k in range(ribs):
        z = a.z + h * (.20 + .60 * k / max(1, ribs - 1)) - .012
        for x in (a.x, b.x):
            t.cyl((x, a.y + .018, z), (x, b.y - .018, z), .0075, mat, 6)
        t.cyl((a.x + .012, a.y, z), (b.x - .012, a.y, z), .0075, mat, 6)
    if slot is not None:                                                              # the lid's mouth the belt comes out of
        m, w = slot
        n = a.x if abs(a.x) < abs(b.x) else b.x
        o = 1 if n < (a.x + b.x) / 2 else -1
        t.box((n + o * (b.x - a.x) * .32, m, b.z), ((b.x - a.x) * .50, w, .003), DARK, 0)
        for s in (-1, 1):
            t.box((n + o * (b.x - a.x) * .32, m + s * (w / 2 + .004), b.z + .003), ((b.x - a.x) * .54, .008, .012), mat, .002)
    for y in (a.y + (b.y - a.y) * .22, a.y + (b.y - a.y) * .78):                      # latches
        s = b.x if abs(b.x) > abs(a.x) else a.x
        o = 1 if s == b.x else -1
        t.box((s + o * .007, y, b.z - .042), (.010, .026, .050), STEEL, 0)
        t.cyl((s + o * .012, y - .015, b.z - .030), (s + o * .012, y + .015, b.z - .030), .005, STEEL, 5)


# --- NSVT ---------------------------------------------------------------------------------------------------------
def nsv_gun(t):
    """The gun alone. Receiver from y -.36 to .16, muzzle at 1.20."""
    # receiver: a deep milled box, stepped narrower behind, buffer housing and electric trigger at the back
    s = extrude([(-.33, -.070), (-.33, .020), (-.29, .040), (.145, .040), (.160, .024), (.160, -.040), (.10, -.066)], 'x', -.034, .034)
    s.bevel(.006, 1).to(t, GUN)
    for x in (-1, 1):
        t.box((x * .036, -.06, -.022), (.006, .36, .020), GUN, 0)                          # guide rail
        t.bolts([(x * .034, y, .014) for y in (-.27, -.20, .09, .13)], (x, 0, 0), .0075, .004, STEEL)
    span((-.027, -.375, -.055), (.027, -.325, .018)).bevel(.008, 1).to(t, GUN)
    t.lathe([(0, -.46), (.020, -.46), (.024, -.45), (.024, -.38), (.017, -.37)], (0, 0, -.022), Y, GUN, 12, cap=False)
    # the feed cover: hinged at the front, higher over the sprocket, pressed ribs, latch behind
    c = extrude([(-.245, .036), (-.235, .066), (-.16, .078), (.035, .078), (.085, .060), (.10, .036)], 'x', -.046, .046)
    c.bevel(.007, 2).to(t, GUN)
    for x in (-.024, 0, .024):
        t.box((x, -.065, .080), (.009, .17, .006), GUN, 0)
    t.cyl((-.050, .098, .040), (.050, .098, .040), .009, STEEL, 8)
    t.box((0, -.252, .052), (.030, .026, .016), STEEL, .003)
    span((-.060, -.12, .012), (-.030, .03, .034)).bevel(.005, 1).to(t, GUN)                 # feed tray lips left and right
    span((.030, -.12, .012), (.066, .03, .034)).bevel(.005, 1).to(t, GUN)
    # barrel: lock nut, stepped tube, gas block with the folded foresight, slotted flash cone
    t.lathe([(.030, .14), (.034, .165), (.034, .195), (.029, .205), (.0245, .215), (.0235, .47), (.0215, .50), (.0205, .70)], (0, 0, 0), Y, GUN, 16, cap=False)
    for k in range(3):
        t.lathe([(.0245, .235 + k * .03), (.028, .238 + k * .03), (.028, .250 + k * .03), (.0245, .253 + k * .03)], (0, 0, 0), Y, GUN, 16, cap=False)
    span((-.021, .690, -.066), (.021, .765, .018)).bevel(.006, 2).to(t, GUN)
    t.lathe([(.0195, .76), (.0185, 1.03), (.0235, 1.035), (.0235, 1.060), (.0195, 1.065), (.0215, 1.08), (.0335, 1.185), (.0335, 1.200), (.0285, 1.200), (.0150, 1.10), (0, 1.10)], (0, 0, 0), Y, GUN, 16, cap=False)
    for k in range(6):
        a = math.tau * k / 6
        t.box((math.cos(a) * .0285, 1.137, math.sin(a) * .0285), (.004, .052, .009), DARK, 0, rot('Y', -math.degrees(a)) @ rot('Z', -7))
    # gas tube under the barrel with its regulator
    t.lathe([(0, .155), (.0165, .155), (.0165, .56), (.0195, .565), (.0195, .69)], (0, 0, -.046), Y, GUN, 12, cap=False)
    t.lathe([(.016, .765), (.016, .790), (.010, .793), (.010, .805), (0, .805)], (0, 0, -.046), Y, STEEL, 10, cap=False)
    span((-.012, .965, .012), (.012, 1.000, .038)).bevel(.004, 1).to(t, GUN)
    t.cyl((0, .983, .034), (0, .983, .088), .0042, GUN, 6)
    for x in (-1, 1):
        t.pipe([(x * .010, .983, .034), (x * .019, .983, .062), (x * .013, .983, .096)], .0030, GUN, 5)


def nsvt(t, c, tilt=6.0):
    """On the commander's cupola of the T-64B and T-80BV: the turning base, arms with the balancing spring, the ribbed
    100-round box behind on the right, the sheet shield before it, the PZU-5 sight. `c`: the middle of the cupola's top."""
    c = V(c)
    with at(t, c):
        # base: a flat ring segment with two cheeks
        t.lathe([(.205, -.02), (.205, .018), (.190, .030), (0, .030)], (0, 0, 0), Z, PAINT, 28, cap=False)
        t.bolts([(math.cos(k * math.tau / 12) * .190, math.sin(k * math.tau / 12) * .190, .024) for k in range(12)], Z, .010, .012, STEEL)
        for x in (-.072, .062):
            k = extrude([(-.15, .012), (.13, .012), (.115, .075), (.055, .250), (.030, .275), (-.020, .275), (-.045, .250), (-.085, .085)], 'x', x, x + .012)
            k.cut(tube((x - .05, .01, .125), (x + .05, .01, .125), .028, 10)).bevel(.004, 1).to(t, PAINT)
        t.cyl((-.092, .005, .245), (.092, .005, .245), .024, STEEL, 12)
        for x in (-.095, .083):
            t.lathe([(0, 0), (.034, 0), (.034, .012), (.026, .016), (0, .018)], (x + (.012 if x < 0 else 0), .005, .245), (1 if x > 0 else -1, 0, 0), PAINT, 12, cap=False)
        # elevation: toothed sector on the left with its gear case and cable, balancing spring on the right
        t.lathe([(0, 0), (.040, 0), (.044, .010), (.044, .045), (.036, .052), (0, .054)], (-.084, -.085, .105), (-1, 0, 0), PAINT, 14, cap=False)
        t.pipe(round_path([V((-.11, -.085, .065)), V((-.12, -.14, .025)), V((-.10, -.19, .022))], .03, 3), .008, RUBBER, 6)
        t.cyl((.098, -.20, .060), (.098, .10, .175), .016, PAINT, 10)
        t.cyl((.098, .10, .175), (.098, .15, .194), .008, STEEL, 6)
        # the sight on the left arm: eyepiece tube, head with its glass
        t.pipe([(-.07, .03, .245), (-.155, .03, .262)], .013, PAINT, 8)
        cube((-.178, .035, .290), (.060, .150, .075)).bevel(.010, 2).to(t, PAINT)
        t.box((-.178, .112, .292), (.042, .006, .050), GLASS, 0)
        t.lathe([(.018, 0), (.016, .05), (.022, .055), (.022, .075), (0, .076)], (-.178, -.04, .292), (0, -1, 0), RUBBER, 10, cap=False)
    with at(t, c + V((0, .005, .245)), rot('X', tilt)):
        # cradle the gun slides in
        for x in (-.052, .044):
            span((x, -.24, -.005), (x + .008, .155, .062)).bevel(.003, 1).to(t, PAINT)
        span((-.052, -.24, -.018), (.052, .155, -.004)).bevel(.003, 1).to(t, PAINT)
        t.cyl((-.035, .155, -.002), (-.035, .36, .010), .009, PAINT, 8)
        t.cyl((.035, .155, -.002), (.035, .36, .010), .009, PAINT, 8)
        t.lathe([(.030, .345), (.040, .345), (.040, .375), (.030, .375), (.030, .345)], (0, 0, .028), Y, PAINT, 14, cap=False)
        with at(t, (0, 0, .078)):
            nsv_gun(t)
        # ammunition box on its tray, feed chute, the folded sheet before it
        box_ribbed(t, (.118, -.44, -.055), (.252, .030, .205), 3, (-.045, .150))
        span((.100, -.43, -.072), (.262, .050, -.056)).bevel(.003, 1).to(t, PAINT)
        t.cyl((.05, -.10, -.030), (.13, -.10, -.064), .014, PAINT, 8)
        t.cyl((.05, .03, -.030), (.13, .02, -.064), .014, PAINT, 8)
        belt(t, [(.185, -.045, .204), (.160, -.045, .218), (.125, -.045, .220), (.098, -.045, .198), (.076, -.045, .150), (.050, -.045, .104)], 8, .0098, .135)
        p = extrude([(.098, .060), (.268, .060), (.268, .072), (.110, .072), (.110, .200), (.098, .200)], 'z', -.065, .215)
        p.bevel(.003, 1).to(t, PAINT)


# --- M2HB ---------------------------------------------------------------------------------------------------------
def m2hb(t, c, belt_=True, mat=GUN, left=True):
    """Browning .50: receiver y -.43 to .20, muzzle at 1.12. `c` is the cradle's pin below the receiver."""
    with at(t, V(c) + V((0, 0, .080))):
        # receiver: bottom and side plates riveted together, back plate, the long top cover with its feed pawl hump
        span((-.041, -.430, -.066), (.041, .170, .040)).bevel(.004, 1).to(t, mat)
        for s in (-1, 1):
            t.bolts([(s * .041, y, z) for y, z in ((-.39, -.05), (-.30, -.05), (-.20, -.05), (-.08, -.05), (.04, -.05), (.13, -.05), (-.39, .02), (-.27, .024), (.14, .024))], (s, 0, 0), .0062, .0035, STEEL)
        k = extrude([(-.400, .038), (-.392, .056), (-.13, .060), (-.10, .074), (.10, .074), (.145, .060), (.155, .038)], 'x', -.037, .037)
        k.bevel(.005, 2).to(t, mat)
        t.cyl((-.043, .150, .044), (.043, .150, .044), .010, STEEL, 8)                       # hinge
        t.box((.043, -.13, .050), (.012, .050, .016), STEEL, .003)                          # cover latch
        # rear sight leaf folded on the cover, hooded front sight on the trunnion block
        t.box((0, -.235, .064), (.046, .060, .010), mat, .002)
        for x in (-.020, .020):
            t.box((x, -.235, .078), (.005, .010, .034), mat, 0)
        t.cyl((-.020, -.235, .094), (.020, -.235, .094), .0035, mat, 5)
        t.pipe([(-.014, .178, .036), (-.014, .178, .078), (.014, .178, .078), (.014, .178, .036)], .0035, mat, 5)
        t.cyl((0, .178, .036), (0, .178, .068), .0028, mat, 5)
        # bolt handle on the right in its slot, feed opening both sides
        t.box((.0425, -.20, .006), (.004, .30, .012), DARK, 0)
        t.lathe([(0, 0), (.007, 0), (.007, .030), (.013, .034), (.014, .070), (.010, .076), (0, .077)], (.042, -.075, .006), (1, 0, 0), STEEL, 10, cap=False)
        for s in (-1, 1):
            t.box((s * .041, .045, .010), (.005, .125, .034), DARK, 0)
            t.box((s * .050, .045, -.012), (.022, .130, .007), mat, 0)
        # back plate with the buffer tube, two turned grips between brackets, butterfly trigger
        span((-.040, -.446, -.072), (.040, -.428, .046)).bevel(.004, 1).to(t, mat)
        t.lathe([(.020, 0), (.020, .070), (.015, .078), (0, .079)], (0, -.445, .008), (0, -1, 0), mat, 12, cap=False)
        for z in (.038, -.066):
            t.pipe([(-.052, -.535, z), (-.040, -.448, z), (.040, -.448, z), (.052, -.535, z)], .0075, mat, 6)
        for s in (-1, 1):
            t.lathe([(0, 0), (.008, 0), (.014, .012), (.0165, .050), (.014, .088), (.008, .100), (0, .100)], (s * .052, -.535, -.064), Z, WOOD, 10, cap=False)
        t.box((0, -.515, .004), (.052, .006, .024), STEEL, .002)
        t.cyl((0, -.52, .004), (0, -.448, .004), .006, STEEL, 6)
        # barrel support: the perforated sleeve, seen through to the barrel
        sleeve(t, .0395, .168, .405, 5, 6, .0125, .030, mat)
        t.lathe([(.024, .400), (.0395, .400), (.0420, .404), (.0420, .424), (.0290, .428), (.023, .428)], (0, 0, 0), Y, mat, 16, cap=False)
        t.lathe([(.024, .17), (.024, .46), (.0255, .47), (.0240, .62), (.0205, .80), (.0190, 1.085), (.0190, 1.118), (.0165, 1.122), (.0070, 1.122), (.0065, 1.02), (0, 1.02)], (0, 0, 0), Y, mat, 16, cap=False)
        # carrying handle clamped on the barrel
        t.lathe([(.024, .490), (.029, .492), (.029, .520), (.024, .522)], (0, 0, 0), Y, mat, 14, cap=False)
        t.pipe(round_path([V((.018, .506, .020)), V((.050, .500, .048)), V((.066, .470, .060)), V((.066, .38, .060))], .02, 3), .0055, mat, 6)
        t.lathe([(0, 0), (.007, 0), (.0125, .010), (.0135, .050), (.0125, .090), (.007, .100), (0, .100)], (.066, .480, .060), (0, -1, 0), WOOD, 9, cap=False)
        # cradle: two cheeks, pins, traversing lever below
        for s in (-1, 1):
            k = extrude([(-.27, -.082), (.13, -.082), (.13, -.036), (.07, -.036), (.05, -.060), (-.20, -.060), (-.22, -.036), (-.27, -.036)], 'x', s * .047 - .004, s * .047 + .004)
            k.to(t, mat)
        span((-.051, -.27, -.092), (.051, .13, -.082)).bevel(.003, 1).to(t, mat)
        for y in (-.245, .10):
            t.cyl((-.064, y, -.050), (.064, y, -.050), .0075, STEEL, 8)
        if belt_:
            s = -1 if left else 1
            a, b = sorted((s * .088, s * .242))
            box_ribbed(t, (a, -.090, -.115), (b, .185, .068), 2, (.045, .152))
            a, b = sorted((s * .040, s * .250))
            span((a, -.10, -.128), (b, .195, -.114)).bevel(.003, 1).to(t, mat)
            belt(t, [(s * .165, .045, .064), (s * .140, .045, .082), (s * .105, .045, .084), (s * .080, .045, .066), (s * .066, .045, .036), (s * .044, .045, .010)], 7, .0098, .136)


def sleeve(t, r, y0, y1, rows, around, h, w, mat, wall=.004):
    """A barrel sleeve with real openings: a tube whose holes are cut out between its ribs."""
    n = around * 2
    ys = [y0]
    pitch = (y1 - y0) / rows
    for k in range(rows):
        ys += [y0 + pitch * k + (pitch - w) / 2, y0 + pitch * k + (pitch + w) / 2]
    ys.append(y1)
    half = math.asin(min(.95, h / r))
    ang = []
    for k in range(around):
        m = math.tau * k / around
        ang += [m - half, m + half]
    vo = [[V((math.cos(a) * r, y, math.sin(a) * r)) for a in ang] for y in ys]
    vi = [[V((math.cos(a) * (r - wall), y, math.sin(a) * (r - wall))) for a in ang] for y in ys]
    L = len(ys)
    pts = [p for ring in vo for p in ring] + [p for ring in vi for p in ring]
    o = lambda i, j: i * n + j % n
    q = lambda i, j: L * n + i * n + j % n
    fo, fd = [], []
    for i in range(L - 1):
        for j in range(n):
            if i % 2 == 1 and j % 2 == 0:                     # an opening: its four walls
                fd += [(o(i, j), q(i, j), q(i, j + 1), o(i, j + 1)), (o(i + 1, j + 1), q(i + 1, j + 1), q(i + 1, j), o(i + 1, j)),
                       (o(i, j + 1), q(i, j + 1), q(i + 1, j + 1), o(i + 1, j + 1)), (o(i + 1, j), q(i + 1, j), q(i, j), o(i, j))]
            else:
                fo.append((o(i, j), o(i + 1, j), o(i + 1, j + 1), o(i, j + 1)))
                fd.append((q(i, j + 1), q(i + 1, j + 1), q(i + 1, j), q(i, j)))
    me = bpy.data.meshes.new("sleeve")
    me.from_pydata([tuple(p) for p in pts], [], fo + fd)
    ob = bpy.data.objects.new("sleeve", me)
    bpy.context.scene.collection.objects.link(ob)
    s = craft.Solid(ob)
    s._edit(lambda: bpy.ops.mesh.normals_make_consistent(inside=False))
    s.to(t, mat)


# --- MG3 ----------------------------------------------------------------------------------------------------------
def mg3_gun(t, stock=True):
    """Receiver y -.36 to .14, slotted jacket to .70, muzzle at .82."""
    span((-.027, -.36, -.040), (.027, .140, .028)).bevel(.006, 2).to(t, GUN)
    k = extrude([(-.34, .024), (-.325, .044), (-.10, .046), (-.07, .056), (.06, .056), (.11, .042), (.12, .024)], 'x', -.029, .029)           # top cover with the feed hump
    k.bevel(.006, 2).to(t, GUN)
    t.box((0, -.20, .049), (.010, .20, .006), GUN, 0)
    t.cyl((-.032, .112, .032), (.032, .112, .032), .007, STEEL, 8)
    span((-.070, -.065, .006), (-.026, .050, .022)).bevel(.004, 1).to(t, GUN)
    t.box((.029, -.01, .010), (.006, .11, .022), DARK, 0)
    t.box((.030, -.17, -.012), (.006, .26, .010), DARK, 0)
    t.pipe([(.028, -.06, -.012), (.060, -.06, -.012), (.064, -.06, -.040)], .0065, STEEL, 6)                    # cocking handle
    # jacket: square with round corners, its long slots open to the barrel inside
    mg3_barrel(t)
    # foresight, rear leaf
    t.box((0, .655, .038), (.007, .016, .030), GUN, 0)
    t.box((0, .09, .050), (.026, .034, .016), GUN, .002)
    t.box((0, .080, .066), (.022, .004, .020), GUN, 0)
    # grip with the trigger in its guard
    k = extrude([(-.245, -.038), (-.205, -.038), (-.222, -.105), (-.240, -.128), (-.272, -.124), (-.268, -.100)], 'x', -.014, .014)
    k.bevel(.007, 2).to(t, GUN)
    t.pipe(round_path([V((0, -.215, -.072)), V((0, -.155, -.072)), V((0, -.150, -.040))], .02, 3), .0045, GUN, 6)
    t.box((0, -.190, -.052), (.006, .010, .026), STEEL, 0)
    if stock:                                                                                                  # the fish-tail butt
        k = bridge([[V((-w, y, a)), V((w, y, a)), V((w, y, b)), V((-w, y, b))] for y, w, a, b in ((-.355, .021, -.032, .026), (-.43, .019, -.030, .026), (-.52, .019, -.048, .036), (-.575, .021, -.074, .040), (-.590, .019, -.080, .038))])
        k.bevel(.008, 2).to(t, GUN)


def mg3_barrel(t):
    jacket(t)
    t.lathe([(.013, .14), (.013, .715), (0, .715)], (0, 0, 0), Y, STEEL, 12, cap=False)
    t.lathe([(.012, .690), (.027, .690), (.029, .695), (.029, .720), (.019, .735), (.017, .750), (.026, .785), (.030, .800), (.030, .822), (.022, .822), (.012, .770), (0, .770)], (0, 0, 0), Y, GUN, 16, cap=False)


def jacket(t):
    w, h, k = .0265, .0265, .010
    sec = [(w, -h + k), (w, h - k), (w - k, h), (-w + k, h), (-w, h - k), (-w, -h + k), (-w + k, -h), (w - k, -h)]
    ys = [.135]
    for i in range(6):
        ys += [.165 + i * .088, .165 + i * .088 + .066]
    ys.append(.700)
    n = len(sec)
    vo = [V((x, y, z)) for y in ys for x, z in sec] + [V((x * .88, y, z * .88)) for y in ys for x, z in sec]
    L = len(ys)
    f = []
    for i in range(L - 1):
        for j in range(n):
            a, b, c, d = i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            q = L * n
            if i % 2 == 1 and j in (0, 4, 2):                                                                 # slots: both flanks and the top
                f += [(a, a + q, b + q, b), (c, c + q, d + q, d), (b, b + q, c + q, c), (d, d + q, a + q, a)]
            else:
                f += [(a, b, c, d), (d + q, c + q, b + q, a + q)]
    me = bpy.data.meshes.new("jacket")
    me.from_pydata([tuple(p) for p in vo], [], f)
    ob = bpy.data.objects.new("jacket", me)
    bpy.context.scene.collection.objects.link(ob)
    s = craft.Solid(ob)
    s._edit(lambda: bpy.ops.mesh.normals_make_consistent(inside=False))
    s.to(t, GUN)


def mg3(t, c):
    """The loader's on its skate mount: carriage, fork, belt box on the left. `c`: on the rail."""
    with at(t, c):
        cube((0, 0, .018), (.10, .075, .036)).bevel(.008, 2).to(t, PAINT)
        t.lathe([(.027, .03), (.027, .085), (.018, .092), (.018, .135), (0, .135)], (0, 0, 0), Z, PAINT, 14, cap=False)
        t.pipe([(.02, .0, .060), (.075, -.01, .060)], .007, STEEL, 6)
        t.lathe([(0, 0), (.012, 0), (.012, .022), (0, .024)], (.070, -.01, .060), (1, 0, 0), STEEL, 10, cap=False)
        span((-.042, -.06, .130), (.042, .08, .142)).bevel(.003, 1).to(t, PAINT)
        for s in (-1, 1):
            k = extrude([(-.055, .132), (.075, .132), (.045, .215), (-.010, .215)], 'x', s * .038 - .004, s * .038 + .004)
            k.bevel(.003, 1).to(t, PAINT)
        t.cyl((-.050, .018, .190), (.050, .018, .190), .008, STEEL, 8)
    with at(t, V(c) + V((0, 0, .225)), rot('X', 3)):
        mg3_gun(t)
        box_ribbed(t, (-.222, -.115, -.165), (-.092, .105, .012), 2, (-.008, .084))
        span((-.225, -.12, -.178), (-.030, .11, -.166)).bevel(.003, 1).to(t, PAINT)
        t.cyl((-.036, .0, -.172), (-.036, .0, -.038), .010, PAINT, 8)
        belt(t, [(-.160, -.008, .008), (-.130, -.008, .038), (-.100, -.008, .040), (-.070, -.008, .030), (-.040, -.008, .020)], 8, .0062, .072)


# --- PKT ----------------------------------------------------------------------------------------------------------
def pkt_gun(t):
    """Receiver y -.32 to .12, muzzle at .80: stamped box with its feed cover, heavy smooth barrel, gas tube below."""
    span((-.025, -.31, -.048), (.025, .120, .020)).bevel(.005, 1).to(t, GUN)
    k = extrude([(-.235, .018), (-.225, .040), (-.06, .050), (.030, .050), (.070, .036), (.075, .018)], 'x', -.031, .031)
    k.bevel(.006, 2).to(t, GUN)
    for x in (-.015, .015):
        t.box((x, -.06, .051), (.007, .14, .005), GUN, 0)
    t.cyl((-.034, .070, .020), (.034, .070, .020), .0065, STEEL, 8)
    span((.024, -.055, .000), (.060, .050, .016)).bevel(.004, 1).to(t, GUN)
    span((-.020, -.345, -.040), (.020, -.305, .012)).bevel(.006, 1).to(t, GUN)
    t.lathe([(0, 0), (.015, 0), (.015, .055), (.011, .060), (0, .060)], (0, -.345, -.018), (0, -1, 0), GUN, 10, cap=False)               # electric trigger
    t.box((-.027, -.12, -.014), (.005, .22, .010), DARK, 0)
    t.pipe([(-.025, -.03, -.014), (-.048, -.03, -.014)], .006, STEEL, 6)
    pkt_barrel(t)


def pkt_barrel(t):
    t.lathe([(.021, .115), (.024, .125), (.024, .150), (.019, .155), (.0175, .40), (.0160, .42), (.0160, .66), (.0185, .665), (.0185, .690), (.0140, .695), (.0150, .70), (.0195, .775), (.0195, .800), (.0160, .800), (.0070, .72), (0, .72)], (0, 0, 0), Y, GUN, 14, cap=False)
    for k in range(4):
        a = math.tau * (k + .5) / 4
        t.box((math.cos(a) * .0180, .748, math.sin(a) * .0180), (.003, .040, .006), DARK, 0, rot('Y', -math.degrees(a)))
    span((-.015, .415, -.050), (.015, .462, .014)).bevel(.004, 1).to(t, GUN)
    t.lathe([(0, .11), (.0125, .11), (.0125, .415)], (0, 0, -.034), Y, GUN, 10, cap=False)
    t.lathe([(.011, .46), (.011, .480), (0, .482)], (0, 0, -.034), Y, STEEL, 8, cap=False)


def kpvt_barrel(t):
    """14.5 mm KPVT of the BTR-70 and BRDM-2: muzzle at 1.28, the jacket's round openings really open."""
    t.lathe([(.040, .13), (.058, .13), (.058, .30), (.052, .33), (.046, .335), (.026, .335)], (0, 0, 0), Y, GUN, 18, cap=False)
    sleeve(t, .046, .335, .935, 7, 6, .0135, .044, GUN)
    t.lathe([(.026, .930), (.046, .930), (.049, .936), (.049, .965), (.040, .985), (.026, .990)], (0, 0, 0), Y, GUN, 18, cap=False)
    t.lathe([(.027, .30), (.027, .99), (.0225, 1.00), (.0225, 1.115), (.027, 1.120), (.027, 1.140), (.023, 1.145), (.026, 1.16), (.041, 1.275), (.041, 1.290), (.035, 1.290), (.011, 1.18), (0, 1.18)], (0, 0, 0), Y, GUN, 16, cap=False)
    for k in range(6):
        a = math.tau * k / 6
        t.box((math.cos(a) * .0345, 1.215, math.sin(a) * .0345), (.004, .050, .010), DARK, 0, rot('Y', -math.degrees(a)) @ rot('Z', -7))


def m240_barrel(t):
    """What looks out of the Bradley's turret of its M240C: blast tube, barrel, gas cylinder, slotted flash hider at .72."""
    t.lathe([(0, .30), (.036, .30), (.036, .46), (.028, .475), (.014, .475)], (0, 0, 0), Y, PAINT, 14, cap=False)
    t.lathe([(.013, .47), (.0125, .62), (.0165, .625), (.0165, .635), (.0145, .64), (.0165, .715), (.0165, .722), (.0125, .722), (.006, .65), (0, .65)], (0, 0, 0), Y, GUN, 12, cap=False)
    for k in range(5):
        a = math.tau * k / 5
        t.box((math.cos(a) * .0155, .680, math.sin(a) * .0155), (.003, .050, .005), DARK, 0, rot('Y', -math.degrees(a)))


def pkt(t, c, foot):
    """On the 2S3's cupola: fork arm from `foot`, the gun at c, its 250-round box on the right."""
    c, foot = V(c), V(foot)
    k = c + V((0, .0, -.085))
    t.lathe([(.046, 0), (.046, .016), (.030, .024), (0, .024)], foot, Z, PAINT, 14, cap=False)
    t.pipe(round_path([foot, V((foot.x, foot.y, k.z - .04)), k], .05, 4), .021, PAINT, 10)
    with at(t, c, rot('X', 4)):
        for s in (-1, 1):
            span((s * .032 - .004, -.10, -.085), (s * .032 + .004, .085, -.020)).bevel(.003, 1).to(t, PAINT)
        span((-.036, -.10, -.092), (.036, .085, -.082)).bevel(.003, 1).to(t, PAINT)
        t.cyl((-.046, .0, -.052), (.046, .0, -.052), .008, STEEL, 8)
        pkt_gun(t)
        box_ribbed(t, (.085, -.150, -.165), (.205, .085, .018), 2, (-.005, .088))
        span((.030, -.155, -.178), (.208, .090, -.166)).bevel(.003, 1).to(t, PAINT)
        t.cyl((.034, -.03, -.172), (.034, -.03, -.088), .010, PAINT, 8)
        belt(t, [(.150, -.005, .014), (.122, -.005, .044), (.095, -.005, .042), (.066, -.005, .026), (.040, -.005, .012)], 7, .0066, .076)


def dshk_gun(t):
    """DShKM, 12.7 mm: receiver y -.44 to .18, finned barrel to .80, muzzle at 1.12; the gas tube under the barrel."""
    span((-.042, -.40, -.062), (.042, .16, .030)).bevel(.007, 2).to(t, GUN)
    k = extrude([(-.14, .026), (-.12, .066), (.03, .070), (.10, .060), (.15, .026)], 'x', -.052, .052)            # feed cover
    k.bevel(.008, 2).to(t, GUN)
    t.box((0, -.26, .036), (.050, .20, .014), GUN, 0)
    span((-.034, -.455, -.052), (.034, -.398, .018)).bevel(.010, 2).to(t, GUN)
    for s in (-1, 1):                                                                       # spade grips
        t.pipe([(s * .030, -.440, .004), (s * .062, -.490, .010), (s * .066, -.500, -.085), (s * .030, -.445, -.046)], .012, GUN, 6)
    prof = [(.030, .155), (.030, .195)]
    for i in range(17):
        y = .200 + i * .034
        prof += [(.0235, y), (.0305, y + .003), (.0305, y + .014), (.0235, y + .017)]
    prof += [(.022, .790), (.030, .800), (.030, .850), (.019, .858), (.018, 1.000), (.022, 1.010), (.040, 1.030), (.043, 1.045), (.043, 1.085), (.036, 1.100), (.014, 1.100), (.013, 1.00), (0, 1.00)]
    t.lathe(prof, (0, 0, 0), Y, GUN, 14, cap=False)
    t.lathe([(.016, .15), (.016, .62), (.022, .63), (.022, .69), (.013, .70), (.013, .83), (0, .83)], (0, 0, -.047), Y, GUN, 10, cap=False)
    span((-.011, .810, -.060), (.011, .845, .0)).bevel(.003, 1).to(t, GUN)
    t.box((0, .825, .056), (.010, .030, .060), GUN, 0)                                        # front sight in its ring
    t.lathe([(.017, -.008), (.021, -.008), (.021, .008), (.017, .008), (.017, -.008)], (0, .825, .088), Y, GUN, 10, cap=False)
    t.box((0, -.08, .088), (.045, .09, .020), GUN, .004)


def dshkm(t, c, tilt=0.0):
    """The DShKM of the T-55 and T-62 on the loader's hatch: turning post, cradle with the two balancing cylinders, belt box
    on the left, the K-10T ring sight. `c`: the middle of the post's foot; the bore lies .29 m over it."""
    c = V(c)
    with at(t, c):
        t.lathe([(0, -.06), (.125, -.06), (.125, .012), (.085, .020), (.076, .030), (.076, .085), (.092, .092), (.092, .120), (0, .124)], (0, 0, 0), Z, PAINT, 20, cap=False)
        t.bolts([(math.cos(k * math.tau / 8) * .106, math.sin(k * math.tau / 8) * .106, .012) for k in range(8)], Z, .010, .010, STEEL)
        for s in (-1, 1):                                                                     # the fork
            k = extrude([(-.075, .115), (.070, .115), (.060, .190), (.032, .290), (-.032, .290), (-.070, .190)], 'x', s * .078 - .007, s * .078 + .007)
            k.cut(tube((s * .078 - .03, 0, .175), (s * .078 + .03, 0, .175), .022, 10)).bevel(.003, 1).to(t, PAINT)
            t.lathe([(.030, 0), (.030, .016), (.022, .022), (0, .022)], (s * .085, 0, .262), (s, 0, 0), PAINT, 12, cap=False)
        # hand wheel and its crank on the right
        t.cyl((.085, -.02, .170), (.150, -.02, .170), .012, STEEL, 8)
        t.lathe([(.088, -.006), (.100, -.006), (.100, .006), (.088, .006), (.088, -.006)], (.150, -.02, .170), (1, 0, 0), STEEL, 16, cap=False)
        for a in (0, 60, 120):
            d = rot('X', a) @ V((0, .09, 0))
            t.cyl(V((.150, -.02, .170)) - d, V((.150, -.02, .170)) + d, .006, STEEL, 4)
        t.cyl((.155, .065, .190), (.215, .065, .190), .012, RUBBER, 7)
        # ring sight on its arm
        t.pipe([(.05, -.03, .285), (.05, -.04, .420)], .009, PAINT, 6)
        cube((.05, -.04, .475), (.115, .030, .125)).cut(cube((.05, -.04, .475), (.075, .10, .085))).bevel(.006, 1).to(t, PAINT)
        t.box((.05, -.040, .475), (.076, .004, .086), GLASS, 0)
    with at(t, c + V((0, .02, .290)), rot('X', tilt)):
        # cradle: trough with two spring cylinders under it
        k = extrude([(-.20, -.085), (.34, -.085), (.40, -.066), (.40, -.050), (-.20, -.050)], 'x', -.055, .055)
        k.bevel(.006, 1).to(t, PAINT)
        for s in (-1, 1):
            k = extrude([(-.16, -.080), (.20, -.080), (.14, .012), (-.09, .012)], 'x', s * .056 - .004, s * .056 + .004)
            k.bevel(.003, 1).to(t, PAINT)
            t.lathe([(0, .18), (.021, .18), (.021, .50), (.012, .51), (.012, .58), (.019, .59), (.019, .64), (0, .645)], (s * .040, 0, -.084), Y, PAINT, 9, cap=False)
        t.box((0, .46, -.070), (.13, .030, .045), PAINT, .005)
        # fifty rounds in their box on the left, the belt over its edge
        box_ribbed(t, (-.265, -.13, -.165), (-.105, .145, .055), 3)
        t.box((-.090, .0, -.06), (.05, .10, .03), PAINT, .004)
        belt(t, [(-.150, .0, .035), (-.118, .0, .075), (-.080, .0, .072), (-.050, .0, .050)], 5, .0095, .125)
        with at(t, (0, .14, 0)):
            dshk_gun(t)
