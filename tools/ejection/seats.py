"""The ejection seats of the game's jets, shaped with Blender's tools (tools/coldwar/craft.py) after photographs:
  ACES2  F-16C, F-15C, A-10A     MK10  Tornado (Martin-Baker Mk 10A)     H7  RF-4C (Martin-Baker Mk H7)
  K36    MiG-29, Su-24M, Su-17M4 (Zvezda K-36DM)         GQ7  F-104G (Martin-Baker GQ-7A)     KM1  MiG-21, MiG-23 (KM-1M)
A seat's origin is where its cushion meets its back; it looks along +Y, up +Z, metres. Parts of each:
  <seat>_Body, _Handle (comes up when it is pulled), _Straps (let go when man and seat part), K36_Booms (its two stabilisers, out).
Empties: _Rocket where its motor burns. Build: python tools/ejection/build_seats.py"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[1:1] = [os.path.join(HERE, "..", "coldwar")]
import kit                                                        # noqa: E402
from craft import V, Part, ball, bridge, cube, extrude, rounded, span, tube                # noqa: E402
from mathutils import Matrix                                      # noqa: E402

COLOURS = {
    "Kit": (.50, .33, .030), "KmGrey": (.120, .145, .135), "Pad": (.215, .215, .200), "OliveQuilt": (.110, .108, .078), "OliveSeam": (.045, .044, .030), "OliveWeb": (.070, .085, .042), "Ochre": (.34, .20, .050),
    "Grey": (.060, .066, .070), "DarkGrey": (.030, .033, .036), "Black": (.012, .012, .013), "Steel": (.26, .27, .28), "Yellow": (.62, .42, .015), "Stripe": (.010, .010, .010),
    "Cushion": (.016, .017, .018), "Olive": (.080, .092, .048), "Green": (.055, .088, .040), "GreenSeam": (.030, .050, .022), "Webbing": (.16, .145, .078), "WhiteWeb": (.42, .40, .35), "Gold": (.24, .17, .045),
    "Red": (.42, .018, .014), "Orange": (.55, .13, .015), "Canister": (.030, .085, .048), "Label": (.55, .55, .50), "Canopy": (.50, .48, .42), "Blue": (.035, .055, .11), "Hot": (.05, .035, .025)}


def rx(deg):
    return Matrix.Rotation(math.radians(deg), 4, 'X')


def pad(b, a, c, mat, r=.022, puff=.010, rot=None, n=2):
    """A stuffed cushion between two corners: a cube, loop cuts, its big faces blown up, rounded."""
    a, c = V(a), V(c)
    mid, s = (a + c) / 2, V(abs(p - q) for p, q in zip(a, c))
    o = cube((0, 0, 0), s).loops(n)
    thin = min(range(3), key=lambda i: s[i])
    for v in o.ob.data.vertices:
        k = 1.0
        for i in range(3):
            if i != thin:
                k *= max(0.0, 1 - (2 * v.co[i] / s[i]) ** 2) ** .6
        v.co[thin] += math.copysign(puff * k, v.co[thin])
    o.bevel(r, 2, 50).subsurf(1)
    o.turn(Matrix.Translation(mid) @ (rot or Matrix.Identity(4)))
    o.to(b, mat)


def belt(b, pts, w, mat, t=.0035, side=(1, 0, 0)):
    """Webbing along a line; `side`: the way it is wide."""
    P, s = [V(p) for p in kit.round_path([V(p) for p in pts], .05, 4)], V(side).normalized()
    rings = []
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        n = d.cross(s).normalized()
        u = n.cross(d).normalized()
        rings.append([p + u * w / 2 + n * t / 2, p - u * w / 2 + n * t / 2, p - u * w / 2 - n * t / 2, p + u * w / 2 - n * t / 2])
    bridge(rings).to(b, mat)


def buckle(b, c, n, mat="Steel", w=.050, h=.034):
    n = V(n).normalized()
    q = n.to_track_quat('Y', 'Z').to_matrix().to_4x4()
    o = extrude(rounded(w, h, .008, 2), 'y', -.006, .006)
    o.cut(cube((0, 0, 0), (w * .62, .05, h * .36)), mat="Black")
    o.turn(Matrix.Translation(c) @ q).to(b, mat)


def spline(pts, n=5):
    """A smooth curve through the points, evenly stepped."""
    P = [V(p) for p in pts]
    P = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    o = []
    for a, b_, c, d in zip(P, P[1:], P[2:], P[3:]):
        for i in range(n):
            t = i / n
            o.append((b_ * 2 + (c - a) * t + (a * 2 - b_ * 5 + c * 4 - d) * t * t + (b_ * 3 - a - c * 3 + d) * t ** 3) * .5)
    return o + [P[-2]]


def loop(b, pts, r, mats, every=.022, seg=8):
    """A firing handle: a bent bar painted in bands."""
    P = spline(pts, 8)
    total = sum((q - p).length for p, q in zip(P, P[1:]))
    bands = max(2, round(total / every)) if len(mats) > 1 else 1
    steps = bands * 2 if bands > 1 else max(8, round(total / .018))
    line, d = [(0.0, P[0])], 0.0
    for p, q in zip(P, P[1:]):
        d += (q - p).length
        line.append((d, q))

    def where(x):
        for (d0, p0), (d1, p1) in zip(line, line[1:]):
            if x <= d1:
                return p0.lerp(p1, (x - d0) / max(1e-9, d1 - d0))
        return P[-1]
    Q = [where(total * i / steps) for i in range(steps + 1)]
    rings, u = [], None
    for i, p in enumerate(Q):
        t = (Q[min(i + 1, steps)] - Q[max(i - 1, 0)]).normalized()
        u = t.orthogonal().normalized() if u is None else (u - t * u.dot(t)).normalized()
        w = t.cross(u)
        rings.append([p + (u * math.cos(k * math.tau / seg) + w * math.sin(k * math.tau / seg)) * r for k in range(seg)])
    n = steps // bands if bands > 1 else steps
    for i in range(bands):
        b.loft(rings[i * n:(i + 1) * n + 1], mats[i % len(mats)], True)


def rivets(b, a, c, n, axis, mat, r=.0045, h=.003):
    a, c = V(a), V(c)
    b.bolts([a.lerp(c, i / (n - 1)) for i in range(n)], axis, r, h, mat)


def hose(b, pts, r, mat="Black", seg=7):
    b.pipe(spline(pts, 4), r, mat, seg)


def bottle(b, a, c, r, mat, cap="Steel", seg=14):
    """A cylinder with domed ends and a neck."""
    a, c = V(a), V(c)
    ln, d = (c - a).length, (c - a).normalized()
    b.lathe([(0, 0), (r * .55, .004), (r * .92, r * .35), (r, r * .8), (r, ln - r * .8), (r * .92, ln - r * .35), (r * .45, ln - .004), (r * .40, ln + r * .5), (0, ln + r * .5)], a, d, mat, seg)
    b.lathe([(r * 1.03, 0), (r * 1.03, .012)], a + d * ln * .72, d, cap, seg, cap=False)


def rocket(b, xs, y, z):
    for x in xs:
        b.lathe([(.020, 0), (.022, .03), (.034, .085), (.030, .085), (.018, .03), (0, .03)], (x, y, z), (0, -.25, -1), "Hot", 14, cap=False)


D_RING = [(.231, .268, .070), (.231, .282, .135), (.231, .296, .195), (.231, .320, .227), (.231, .356, .228), (.231, .380, .200), (.231, .374, .135), (.231, .362, .070)]


# --- McDonnell Douglas ACES II -----------------------------------------------------------------------------------------
def aces2():
    b, h, s = Part("ACES2_Body"), Part("ACES2_Handle"), Part("ACES2_Straps")

    def half(_):
        # bucket side: a plate with pressed beads, a folded edge, rows of rivets
        poly = [(-.10, -.30), (.26, -.30), (.385, -.17), (.40, .02), (.36, .085), (.20, .060), (.02, .060), (-.10, .10)]
        extrude(poly, 'x', .226, .244).bevel(.004, 1).to(b, "Grey")
        edge = [(.235, y, z) for y, z in ((-.10, .10), (.02, .062), (.20, .062), (.36, .087), (.402, .02))]
        for p, q in zip(edge, edge[1:]):
            b.cyl(p, q, .0085, "Grey", 7)
        for i in range(5):
            y = -.035 + i * .065
            cube((.246, y, -.175), (.014, .030, .145 if i < 4 else .10)).bevel(.0065, 2, 20, True).to(b, "Grey")
        rivets(b, (.244, -.08, -.285), (.244, .24, -.285), 12, (1, 0, 0), "Steel")
        rivets(b, (.244, -.07, .035), (.244, .34, .035), 14, (1, 0, 0), "Steel")
        # the box for the handle by the knee, the handle: a yellow D leaning forward
        extrude([(.235, .02), (.392, .02), (.385, .100), (.252, .100)], 'x', .205, .256).bevel(.005, 1).to(b, "Grey")
        loop(h, D_RING, .0125, ["Yellow"])
        extrude([(.286, .108), (.352, .108), (.368, .190), (.358, .212), (.326, .214), (.304, .196)], 'x', .2270, .2350).to(h, "Stripe")
        # main beam behind, its two slide blocks
        extrude([(-.205, -.30), (-.150, -.30), (-.170, .90), (-.215, .90)], 'x', .192, .232).bevel(.004, 1).to(b, "DarkGrey")
        for z in (-.18, .25, .66):
            cube((.212, -.222, z), (.060, .026, .075)).bevel(.005, 1).to(b, "Steel")
            rivets(b, (.196, -.236, z), (.228, -.236, z), 2, (0, -1, 0), "DarkGrey", .006, .004)
        # side of the back, belts' anchors
        extrude([(-.16, -.28), (-.07, -.28), (-.055, .10), (-.085, .56), (-.165, .56)], 'x', .205, .236).bevel(.004, 1).to(b, "Grey")
        rivets(b, (.236, -.135, .14), (.236, -.145, .52), 9, (1, 0, 0), "Steel")
        buckle(b, (.215, .03, .055), (.5, 0, 1), "Steel", .050, .032)
        # head box cheek, pitot on its arm
        extrude([(-.215, .58), (-.085, .58), (-.065, .70), (-.085, .915), (-.215, .925)], 'x', .165, .205).bevel(.006, 1).to(b, "Grey")
        b.pipe(kit.round_path([V((.207, -.15, .84)), V((.240, -.15, .88)), V((.246, -.13, .965)), V((.246, -.085, .972))], .03, 4), .0085, "DarkGrey", 8)
        b.lathe([(.008, 0), (.0125, .010), (.0125, .055), (.006, .072), (0, .068)], (.246, -.090, .972), (0, 1, 0), "Steel", 10)
    b.both(half)
    h.both(lambda _: None)
    # mirrored by hand: the handles are in h
    for m, part in ((kit.MIRROR, h),):
        part.mx = m
        loop(h, D_RING, .0125, ["Yellow"])
        extrude([(.286, .108), (.352, .108), (.368, .190), (.358, .212), (.326, .214), (.304, .196)], 'x', .2270, .2350).to(h, "Stripe")
        part.mx = Matrix.Identity(4)
    # floor and front of the bucket, cushions
    span((-.235, -.15, -.305), (.235, .265, -.285)).to(b, "Grey")
    extrude([(.262, -.300), (.385, -.172), (.402, .0), (.384, .0), (.368, -.166), (.250, -.288)], 'x', -.235, .235).bevel(.003, 1).to(b, "Grey")
    span((-.222, -.06, -.16), (.222, .375, -.055)).bevel(.012, 2).to(b, "DarkGrey")
    pad(b, (-.208, -.045, -.075), (.208, .375, -.008), "Cushion", .020, .008)
    for x in (-.07, .07):
        belt(b, [(x * 2.2, .02, .001), (x * 1.1, .20, .006), (x, .345, .003)], .034, "Webbing")
    # back: shell, cushion in two parts, lumbar
    span((-.205, -.175, -.28), (.205, -.085, .58)).bevel(.008, 1).to(b, "DarkGrey")
    pad(b, (-.185, -.095, .225), (.185, -.032, .530), "Cushion", .020, .008)
    pad(b, (-.185, -.095, .005), (.185, -.028, .215), "Cushion", .020, .010)
    # head box: the parachute container with its riveted lid, head pad
    extrude([(-.220, .57), (-.105, .57), (-.085, .70), (-.108, .935), (-.160, .965), (-.220, .955)], 'x', -.166, .166).bevel(.010, 2).to(b, "Grey")
    extrude(rounded(.285, .165, .018, 3), 'y', 0, .006).turn(Matrix.Translation((0, -.099, .872)) @ rx(5)).bevel(.002, 1).to(b, "DarkGrey")
    for z in (.805, .938):
        rivets(b, (-.128, -.090 - (z - .87) * .09, z), (.128, -.090 - (z - .87) * .09, z), 8, (0, 1, 0), "Steel")
    pad(b, (-.112, -.095, .615), (.112, -.040, .780), "Cushion", .018, .010)
    belt(b, [(.055, -.090, .79), (.055, -.062, .86), (.055, -.100, .950), (.055, -.19, .968)], .030, "Webbing")
    # recovery sequencer, drogue mortar, emergency bottle, hoses and the arming lever
    span((.105, -.285, .38), (.185, -.215, .62)).bevel(.008, 1).to(b, "Grey")
    b.cyl((-.115, -.258, .52), (-.115, -.258, .80), .046, "DarkGrey", 16)
    b.lathe([(.050, 0), (.050, .018), (0, .018)], (-.115, -.258, .80), (0, 0, 1), "Steel", 16)
    bottle(b, (-.262, -.09, -.20), (-.262, -.09, .06), .026, "Canister")
    hose(b, [(-.255, -.09, .09), (-.262, -.02, .18), (-.246, -.12, .34), (-.215, -.16, .50)], .010)
    hose(b, [(.250, -.05, -.02), (.272, .06, -.05), (.262, .12, -.19), (.246, .05, -.255)], .009)
    extrude([(.06, .055), (.16, .055), (.145, .105), (.075, .105)], 'x', -.262, -.236).bevel(.004, 1).to(b, "Grey")
    loop(b, [(-.250, .078, .100), (-.250, .070, .150), (-.250, .140, .158), (-.250, .145, .100)], .0065, ["Yellow"], seg=6)
    span((-.030, -.246, -.28), (.030, -.215, .86)).bevel(.004, 1).to(b, "Steel")        # the catapult tube's housing
    rocket(b, (-.10, .10), -.12, -.300)
    straps(s, "Webbing", .62, -.06)
    return dict(name="ACES2", parts=[b, h, s], rocket=(0, -.15, -.38))


def straps(s, mat, z, y, fitting="Steel"):
    """From the reel in the seat's back over the man's shoulders, and across his lap."""
    for m in (Matrix.Identity(4), kit.MIRROR):
        s.mx = m
        belt(s, [(.060, y, z), (.085, y + .06, z + .010), (.100, .065, z - .020), (.100, .150, z - .070)], .042, mat)
        buckle(s, (.100, .153, z - .082), (0, .75, .6), fitting, .052, .036)
        belt(s, [(.222, .02, .050), (.205, .09, .110), (.140, .215, .165), (.035, .255, .170)], .044, mat, side=(0, .5, .86))
        s.mx = Matrix.Identity(4)
    extrude(rounded(.072, .052, .012, 3), 'y', 0, .016).bevel(.003, 1).turn(Matrix.Translation((0, .252, .170)) @ rx(20)).to(s, fitting)


# --- Zvezda K-36DM -----------------------------------------------------------------------------------------------------
def k36():
    b, h, s, d = Part("K36_Body"), Part("K36_Handle"), Part("K36_Straps"), Part("K36_Booms")

    def half(_):
        # frame beam beside the back, slide rail behind
        extrude([(-.13, -.28), (-.03, -.28), (-.035, .30), (-.075, .62), (-.15, .62)], 'x', .205, .236).bevel(.005, 1).to(b, "DarkGrey")
        extrude([(-.215, -.30), (-.155, -.30), (-.175, .96), (-.225, .96)], 'x', .135, .170).bevel(.004, 1).to(b, "Black")
        rivets(b, (.236, -.085, -.22), (.236, -.090, .55), 12, (1, 0, 0), "Steel")
        # bucket side with its bolster
        extrude([(-.06, -.28), (.30, -.28), (.36, -.20), (.37, -.03), (.30, .01), (-.06, .04)], 'x', .215, .240).bevel(.005, 1).to(b, "DarkGrey")
        pad(b, (.160, .07, -.045), (.222, .37, .060), "Green", .020, .010)
        # the paddle that keeps the arm in
        extrude(rounded(.095, .36, .040, 5), 'x', .0, .016).bevel(.005, 2).turn(Matrix.Translation((.246, .005, .255)) @ rx(6)).to(b, "DarkGrey")
        b.cyl((.236, -.02, .10), (.262, -.02, .10), .020, "Steel", 12)
        # stabiliser tube beside the head: a black cylinder that looks forward
        b.lathe([(0, 0), (.030, .0), (.046, .008), (.050, .020), (.050, .33), (.044, .345), (0, .345)], (.196, -.005, .628), (0, -1, -.10), "Black", 20)
        b.lathe([(.053, 0), (.055, .004), (.055, .016), (.053, .020)], (.196, -.06, .6225), (0, -1, -.10), "DarkGrey", 20, cap=False)
        cube((.175, -.13, .640), (.060, .13, .050)).bevel(.006, 1).to(b, "DarkGrey")
        # leg rest with the strap that draws the legs in
        b.lathe([(0, 0), (.055, 0), (.064, .008), (.064, .060), (.055, .068), (0, .068)], (.085, .418, -.125), (1, 0, 0), "Blue", 20)
        belt(b, [(.118, .395, -.055), (.118, .470, -.075), (.118, .492, -.135), (.118, .470, -.190)], .046, "Orange")
        span((.085, .365, -.19), (.155, .415, -.07)).bevel(.006, 1).to(b, "DarkGrey")
    b.both(half)
    # pan: box and quilted cushion
    span((-.222, -.09, -.285), (.222, .345, -.245)).bevel(.006, 1).to(b, "DarkGrey")
    span((-.205, -.04, -.245), (.205, .350, -.055)).bevel(.012, 2).to(b, "Black")
    quilt(b, (-.158, -.030, -.070), (.158, .355, -.006), "z", 4, 4)
    # back: shell and quilted cushion, a cross belt with its buckle
    span((-.205, -.150, -.28), (.205, -.075, .60)).bevel(.008, 1).to(b, "Black")
    quilt(b, (-.178, -.080, .015), (.178, -.028, .530), "y", 5, 7)
    for x in (-.070, .070):
        belt(b, [(x, -.060, .600), (x, -.018, .560), (x * 1.1, -.014, .470)], .032, "GreenSeam")
        buckle(b, (x * 1.1, -.012, .455), (0, 1, .1), "Steel", .040, .046)
    extrude(rounded(.150, .030, .006, 2), 'y', 0, .008).turn(Matrix.Translation((0, -.070, .578))).to(b, "Orange")
    span((-.172, -.215, .56), (.172, -.120, .70)).bevel(.006, 1).to(b, "Black")
    # head: the black box of the parachute and its broad round headrest
    extrude([(-.285, .655), (-.070, .655), (-.060, .70), (-.075, .965), (-.120, .995), (-.285, .985)], 'x', -.176, .176).bevel(.014, 2).to(b, "Black")
    for g in (-1, 1):
        rivets(b, (g * .177, -.265, .69), (g * .177, -.265, .96), 6, (g, 0, 0), "Steel", .006)
        rivets(b, (g * .177, -.095, .69), (g * .177, -.100, .96), 6, (g, 0, 0), "Steel", .006)
        extrude(rounded(.07, .05, .006, 2), 'x', 0, .002).turn(Matrix.Translation((g * .1765 - (.002 if g < 0 else 0), -.18, .88))).to(b, "Label")
    o = extrude(headrest(), 'y', -.030, .020).loops(1).bevel(.018, 3, 50).turn(Matrix.Translation((0, -.040, .815)))
    o.to(b, "Green")
    for x in (-.088, -.044, 0, .044, .088):
        q = .158 - abs(x) ** 2 * 3.2
        b.pipe([(x, -.019, .815 - .140), (x, -.0175, .815), (x, -.019, .815 + q * .86)], .0022, "GreenSeam", 5)
    # the double red handle between the knees on its black foot
    cube((0, .318, -.005), (.085, .060, .060)).bevel(.010, 2).to(b, "Black")
    for g in (-1, 1):
        loop(h, [(g * .014, .318, .010), (g * .010, .320, .070), (g * .022, .326, .128), (g * .058, .331, .150), (g * .092, .330, .126), (g * .086, .325, .078), (g * .040, .318, .010)], .0105, ["Red"])
    # boxes, pipes and levers at the sides
    span((.244, .02, -.20), (.285, .17, -.06)).bevel(.008, 1).to(b, "DarkGrey")
    for i, c in enumerate(("Steel", "Red", "Label")):
        b.cyl((.262, .045 + i * .045, -.06), (.262, .045 + i * .045, -.018), .012, c, 10)
    hose(b, [(.262, .09, -.20), (.280, -.02, -.10), (.250, -.10, .16), (.225, -.13, .42)], .010)
    hose(b, [(-.240, .10, -.10), (-.275, .02, .02), (-.248, -.09, .25), (-.226, -.12, .50)], .010)
    bottle(b, (-.262, .02, -.18), (-.262, .22, -.18), .024, "Steel", "Black")
    b.pipe([(-.245, .26, -.02), (-.262, .30, .08), (-.262, .31, .12)], .008, "Steel", 7)
    b.cyl((0, -.235, -.28), (0, -.235, .62), .040, "DarkGrey", 16)                  # the gun that fires it up the rails
    b.cyl((-.105, -.235, -.285), (.105, -.235, -.285), .034, "Black", 14)            # the motor across its foot
    rocket(b, (-.065, .065), -.235, -.300)
    # the two stabilisers run out: three telescopic tubes each, a little turning parachute at the end
    for g in (-1, 1):
        a, w = V((g * .196, -.34, .594)), V((g * .10, -.90, .42)).normalized()
        b0 = V((g * .196, -.30, .600))
        d.cyl(b0, a + w * .05, .036, "Steel", 14)
        for r, p, q in ((.034, .0, .62), (.027, .58, 1.20), (.020, 1.16, 1.72)):
            d.cyl(a + w * p, a + w * q, r, "Steel", 12)
        c = a + w * 1.74
        u = w.orthogonal().normalized()
        t = w.cross(u)
        n = 12
        mouth, crown = c + w * .30, c + w * .46
        rim = [mouth + (u * math.cos(math.tau * i / n) + t * math.sin(math.tau * i / n)) * .20 for i in range(n)]
        mid = [c + w * .40 + (u * math.cos(math.tau * i / n) + t * math.sin(math.tau * i / n)) * .15 for i in range(n)]
        for i in range(n):
            j = (i + 1) % n
            col = "Canopy" if i % 2 else "Orange"
            d.add([rim[i], rim[j], mid[j], mid[i]], [(0, 1, 2, 3), (3, 2, 1, 0)], col)
            d.add([mid[i], mid[j], crown], [(0, 1, 2), (2, 1, 0)], col)
            if i % 2 == 0:
                d.pipe([c, rim[i]], .0022, "Canopy", 3)
    straps(s, "WhiteWeb", .595, -.05)
    return dict(name="K36", parts=[b, h, s, d], rocket=(0, -.24, -.38))


def headrest():
    """Broad and round, narrower at the foot."""
    o = []
    for i in range(28):
        a = math.tau * i / 28
        c, q = math.cos(a), math.sin(a)
        x = math.copysign(abs(c) ** .62, c) * .165
        z = math.copysign(abs(q) ** .66, q) * .158
        o.append((x * (1 - .16 * max(0, -q) ** 1.5), z))
    return o


def quilt(b, a, c, out, nu, nv):
    """A cushion stitched into fields: one pad for each, with the seam's colour between them."""
    a, c = V(a), V(c)
    i = {"y": 1, "z": 2}[out]
    v = 2 if i == 1 else 1
    base0, base1 = a.copy(), c.copy()
    base1[i] = a[i] + (c[i] - a[i]) * .72
    span(base0, base1).bevel(.010, 2).to(b, "GreenSeam")
    o = []
    for p in range(nu):
        for q in range(nv):
            lo, hi = a.copy(), c.copy()
            lo[0], hi[0] = a[0] + (c[0] - a[0]) * p / nu, a[0] + (c[0] - a[0]) * (p + 1) / nu
            lo[v], hi[v] = a[v] + (c[v] - a[v]) * q / nv, a[v] + (c[v] - a[v]) * (q + 1) / nv
            lo[i] = a[i] + (c[i] - a[i]) * .55
            for k in (0, v):
                lo[k] += .0016
                hi[k] -= .0016
            o.append(span(lo, hi))
    for q in o:
        q.bevel(min(.014, (c[i] - a[i]) * .40), 1, 50, True).to(b, "Green")


# --- Martin-Baker Mk 10A ---------------------------------------------------------------------------------------------------
def mk10():
    b, h, s = Part("MK10_Body"), Part("MK10_Handle"), Part("MK10_Straps")

    def half(_):
        # main beams of light grey metal from the pan to the head box, rollers on the guide rail
        extrude([(-.175, -.30), (-.095, -.30), (-.110, .55), (-.125, .965), (-.195, .965)], 'x', .186, .212).bevel(.004, 1).to(b, "Grey")
        for z in (-.15, .02, .19, .36):
            cube((.214, -.135, z), (.006, .042, .100)).bevel(.0025, 1).to(b, "DarkGrey")
        rivets(b, (.212, -.170, -.25), (.212, -.172, .92), 18, (1, 0, 0), "Steel")
        for z in (-.20, .22, .62):
            b.cyl((.155, -.205, z), (.192, -.205, z), .022, "Steel", 12)
        # pan side and the wing that guards the leg
        extrude([(-.10, -.29), (.29, -.29), (.35, -.20), (.45, -.215), (.47, -.10), (.40, .000), (.30, -.005), (.00, .030), (-.10, .035)], 'x', .214, .232).bevel(.004, 1).to(b, "Grey")
        rivets(b, (.232, -.05, .010), (.232, .28, -.018), 11, (1, 0, 0), "Steel")
        cube((.235, .10, -.14), (.012, .22, .11)).bevel(.005, 1).to(b, "Grey")
        # the trip rods' tubes beside the head, the drogue gun
        b.cyl((.226, -.16, .30), (.226, -.17, .86), .017, "Steel", 12)
        b.lathe([(.022, 0), (.024, .008), (.024, .05), (.018, .06)], (.226, -.161, .36), (0, 0, 1), "Yellow", 12)
        # thigh bolster
        pad(b, (.110, .08, -.055), (.205, .42, .052), "Olive", .034, .012)
        # belts that hang from the head box down over the front
        belt(b, [(.060, -.13, .985), (.062, -.052, .975), (.064, -.030, .88), (.062, -.028, .66), (.050, -.050, .555)], .040, "Gold")
        buckle(b, (.205, .03, .052), (.5, 0, 1))
    b.both(half)
    span((-.222, -.15, -.300), (.222, .310, -.278)).to(b, "Grey")
    extrude([(.295, -.295), (.375, -.20), (.385, -.06), (.370, -.06), (.358, -.196), (.285, -.283)], 'x', -.222, .222).bevel(.003, 1).to(b, "Grey")
    span((-.205, -.06, -.20), (.205, .365, -.065)).bevel(.014, 2).to(b, "DarkGrey")
    pad(b, (-.200, -.045, -.085), (.200, .400, -.010), "Olive", .024, .010)
    # back: shell, long cushion
    span((-.188, -.150, -.28), (.188, -.085, .56)).bevel(.008, 1).to(b, "DarkGrey")
    pad(b, (-.168, -.095, .270), (.168, -.030, .535), "Olive", .024, .010)
    pad(b, (-.168, -.095, .010), (.168, -.026, .265), "Olive", .024, .012)
    span((-.184, -.200, .50), (.184, -.110, .64)).bevel(.006, 1).to(b, "DarkGrey")
    # the big head box: parachute and drogue, its leather front
    extrude([(-.235, .575), (-.085, .575), (-.060, .625), (-.055, .90), (-.080, .965), (-.235, .990)], 'x', -.184, .184).bevel(.022, 3).to(b, "DarkGrey")
    pad(b, (-.150, -.085, .600), (.150, -.038, .930), "Cushion", .028, .008)
    extrude(rounded(.085, .026, .003, 1), 'x', 0, .0025).turn(Matrix.Translation((.1835, -.145, .87))).to(b, "Red")
    extrude(rounded(.060, .050, .003, 1), 'x', 0, .0025).turn(Matrix.Translation((.1835, -.150, .80))).to(b, "Label")
    for g in (-1, 1):
        rivets(b, (g * .184, -.215, .61), (g * .184, -.215, .95), 7, (g, 0, 0), "Steel", .006)
    # firing handle: black and yellow, flat in the front of the pan
    cube((0, .395, -.050), (.100, .040, .050)).bevel(.008, 1).to(b, "DarkGrey")
    loop(h, [(-.038, .397, -.035), (-.046, .406, .030), (-.036, .414, .074), (0, .418, .094), (.036, .414, .074), (.046, .406, .030), (.038, .397, -.035)], .0105, ["Yellow", "Stripe"])
    # what hangs on it: separation handle, bottle, go-forward lever, pipes
    b.cyl((.248, .11, -.02), (.248, .19, .045), .009, "Steel", 8)
    b.cyl((.248, .19, .045), (.248, .225, .075), .014, "Yellow", 10)
    bottle(b, (-.255, -.08, -.22), (-.255, .17, -.22), .028, "Canister")
    span((-.262, .02, -.15), (-.232, .17, -.05)).bevel(.006, 1).to(b, "DarkGrey")
    hose(b, [(-.255, .17, -.20), (-.275, .24, -.13), (-.250, .20, -.03), (-.232, .02, .10), (-.218, -.12, .28)], .010)
    hose(b, [(.232, .02, -.20), (.262, -.04, -.10), (.232, -.12, .10), (.226, -.16, .29)], .009, "Yellow")
    b.cyl((0, -.215, -.28), (0, -.215, .97), .038, "Grey", 16)
    b.lathe([(.046, 0), (.046, .030), (.030, .036), (0, .036)], (0, -.215, .97), (0, 0, 1), "Steel", 16)
    span((-.16, -.10, -.345), (.16, .10, -.300)).bevel(.012, 2).to(b, "DarkGrey")            # the rocket pack under the pan
    rocket(b, (-.12, -.04, .04, .12), 0, -.335)
    straps(s, "Gold", .585, -.055)
    return dict(name="MK10", parts=[b, h, s], rocket=(0, -.03, -.42))


# --- Martin-Baker Mk H7 -----------------------------------------------------------------------------------------------------
def h7(n="H7"):
    b, h, s = Part(n + "_Body"), Part(n + "_Handle"), Part(n + "_Straps")
    gq = n == "GQ7"                                       # Martin-Baker GQ-7A: a hard parachute box round the beam, no face curtain, a yellow kit

    def half(_):
        extrude([(-.185, -.30), (-.110, -.30), (-.115, .50), (-.135, .985), (-.200, .985)], 'x', .168, .194).bevel(.004, 1).to(b, "Black")
        rivets(b, (.194, -.155, -.25), (.194, -.170, .95), 18, (1, 0, 0), "Steel")
        for z in (-.20, .18, .60):
            b.cyl((.135, -.215, z), (.174, -.215, z), .022, "Steel", 12)
        # bucket: a deep black tub whose sides stand up
        extrude([(-.10, -.30), (.28, -.30), (.37, -.255), (.395, -.10), (.36, .005), (.22, .035), (.00, .095), (-.10, .095)], 'x', .216, .236).bevel(.005, 1).to(b, "Black")
        for p, q in zip([(.226, -.10, .096), (.226, .00, .096), (.226, .22, .036), (.226, .36, .006)], [(.226, .00, .096), (.226, .22, .036), (.226, .36, .006), (.226, .396, -.10)]):
            b.cyl(p, q, .0085, "DarkGrey", 7)
        rivets(b, (.236, -.07, -.27), (.236, .30, -.27), 13, (1, 0, 0), "Steel")
        rivets(b, (.236, -.07, .055), (.236, .30, .000), 12, (1, 0, 0), "Steel")
        if gq:
            # the hard box, a wing each side of the head's pad
            extrude([(-.190, .640), (-.085, .640), (-.030, .700), (-.022, .930), (-.060, .985), (-.190, .985)], 'x', .104, .200).bevel(.016, 3).to(b, "Grey")
            rivets(b, (.2005, -.160, .68), (.2005, -.160, .95), 7, (1, 0, 0), "Steel")
            span((.120, -.030, .790), (.180, -.0215, .850)).bevel(.003, 1).to(b, "Label")
            pad(b, (.072, -.100, .300), (.160, -.030, .600), "Olive", .024, .008)
        else:
            # the parachute's horseshoe: a green lobe beside each shoulder
            pad(b, (.060, -.100, .300), (.196, .000, .700), "Green", .040, .012)
            belt(b, [(.130, -.060, .712), (.130, .006, .690), (.130, .022, .52), (.130, .004, .315)], .030, "Webbing")
        # loops of the face curtain over the head
        if not gq: loop(h, [(.020, -.060, .978), (.018, .000, .990), (.030, .048, .982), (.066, .066, .974), (.102, .048, .982), (.114, .000, .990), (.112, -.060, .978)], .0095, ["Yellow", "Stripe"])
        buckle(b, (.205, .03, .098), (.5, 0, 1))
        cube((.245, .15, -.13), (.024, .13, .085)).bevel(.006, 1).to(b, "DarkGrey")
    b.both(half)
    h.mx = kit.MIRROR
    if not gq: loop(h, [(.020, -.060, .978), (.018, .000, .990), (.030, .048, .982), (.066, .066, .974), (.102, .048, .982), (.114, .000, .990), (.112, -.060, .978)], .0095, ["Yellow", "Stripe"])
    h.mx = Matrix.Identity(4)
    span((-.226, -.15, -.305), (.226, .290, -.285)).to(b, "Black")
    extrude([(.278, -.300), (.368, -.255), (.394, -.10), (.378, -.10), (.354, -.248), (.270, -.288)], 'x', -.226, .226).bevel(.003, 1).to(b, "Black")
    span((-.205, -.06, -.20), (.205, .360, -.060)).bevel(.012, 2).to(b, "Kit" if gq else "Green")          # the survival kit he sits on
    pad(b, (-.195, -.045, -.080), (.195, .360, -.008), "Green", .024, .010)
    for x in (-.11, .11):
        belt(b, [(x, -.03, .004), (x, .18, .010), (x, .350, -.006), (x, .372, -.08)], .030, "Webbing")
    span((-.170, -.160, -.28), (.170, -.095, .74)).bevel(.008, 1).to(b, "Black")
    pad(b, (-.165, -.105, .005), (.165, -.030, .290), "Olive", .026, .010)
    pad(b, (-.066, -.105, .285), (.066, -.036, .560), "Olive", .022, .008)
    # head: pad and the curtain's box on top
    pad(b, (-.110, -.105, .735), (.110, -.045, .900), "Cushion", .020, .008)
    span((-.168, -.190, .72), (.168, -.100, .93)).bevel(.010, 1).to(b, "DarkGrey")
    if not gq: extrude([(-.215, .930), (-.060, .930), (-.050, .955), (-.075, 1.000), (-.215, 1.010)], 'x', -.150, .150).bevel(.010, 2).to(b, "Black")
    # lower handle
    cube((0, .372, -.020), (.090, .036, .050)).bevel(.008, 1).to(b, "DarkGrey")
    loop(h, [(-.036, .374, -.010), (-.046, .382, .045), (-.034, .390, .088), (0, .393, .104), (.034, .390, .088), (.046, .382, .045), (.036, .374, -.010)], .0095, ["Yellow", "Stripe"])
    # drogue gun, time release, bottles, hoses
    b.cyl((.222, -.155, .36), (.222, -.165, .80), .022, "Canister", 14)
    b.lathe([(.026, 0), (.026, .020), (.014, .030), (.014, .07), (0, .07)], (.222, -.165, .80), (0, 0, 1), "Steel", 14)
    b.cyl((-.222, -.155, .40), (-.222, -.165, .76), .024, "DarkGrey", 14)
    extrude(rounded(.030, .11, .003, 1), 'y', 0, .003).turn(Matrix.Translation((.222, -.132, .60))).to(b, "Red")
    bottle(b, (.262, -.07, -.02), (.262, .10, .025), .025, "Canister")
    bottle(b, (-.262, -.06, -.17), (-.262, .15, -.17), .026, "Canister")
    hose(b, [(.236, .06, .10), (.262, -.05, .22), (.245, -.13, .30), (.222, -.155, .37)], .011, "Canister")
    hose(b, [(-.262, .16, -.16), (-.282, .22, -.06), (-.250, .12, .07), (-.225, -.08, .22), (-.222, -.15, .39)], .010)
    b.pipe([(-.245, .22, .02), (-.256, .25, .09)], .008, "Steel", 7)
    b.add(*knob((-.256, .254, .10), .015), "Yellow")
    b.cyl((0, -.215, -.28), (0, -.215, .99), .038, "DarkGrey", 16)
    b.lathe([(.046, 0), (.046, .030), (0, .034)], (0, -.215, .99), (0, 0, 1), "Steel", 16)
    span((-.15, -.10, -.345), (.15, .10, -.302)).bevel(.012, 2).to(b, "DarkGrey")
    rocket(b, (-.10, 0, .10), 0, -.335)
    straps(s, "Webbing", .600, -.03)
    return dict(name=n, parts=[b, h, s], rocket=(0, -.03, -.42))


def gq7():
    return h7("GQ7")


# --- KM-1M -------------------------------------------------------------------------------------------------------------
def diamonds(b, hw, z0, z1, y, out, w, t):
    """A cushion on the seat's back stitched in diamonds w wide and t high: what of each lies within the edges."""
    span((-hw, y, z0), (hw, y + out * .70, z1)).bevel(.010, 2).to(b, "OliveSeam")
    def clip(p, k, lim, sign):
        o = []
        for a, c in zip(p, p[1:] + p[:1]):
            da, dc = sign * (a[k] - lim), sign * (c[k] - lim)
            if da <= 0:
                o.append(a)
            if da * dc < 0:
                f = da / (da - dc)
                o.append((a[0] + (c[0] - a[0]) * f, a[1] + (c[1] - a[1]) * f))
        return o
    g = .0010
    for i in range(-8, 9):
        for j in range(-1, 30):
            cx, cz = i * w / 2, z0 + j * t / 2
            if (i + j) % 2:
                continue
            p = [(cx - w / 2 + g, cz), (cx, cz - t / 2 + g), (cx + w / 2 - g, cz), (cx, cz + t / 2 - g)]
            for k, lim, sign in ((0, hw - .012, 1), (0, -hw + .012, -1), (1, z1 - .012, 1), (1, z0 + .012, -1)):
                p = clip(p, k, lim, sign) if len(p) > 2 else p
            if len(p) < 3 or abs(sum(a[0] * c[1] - c[0] * a[1] for a, c in zip(p, p[1:] + p[:1]))) < .0006:
                continue
            extrude(p, 'y', y + out * .5, y + out).bevel(min(.008, out * .25), 1, 50, True).to(b, "OliveQuilt")


def km1():
    """MiG-21, MiG-23, after photographs: quilted back in diamonds, grey arm pads, paddles, the high head box with its two drogue tubes."""
    b, h, s = Part("KM1_Body"), Part("KM1_Handle"), Part("KM1_Straps")

    def half(_):
        # side beam with the rollers that run in the rail
        extrude([(-.200, -.30), (-.115, -.30), (-.120, .62), (-.150, .98), (-.205, .98)], 'x', .165, .192).bevel(.005, 1).to(b, "DarkGrey")
        rivets(b, (.192, -.150, -.25), (.192, -.155, .60), 14, (1, 0, 0), "Steel")
        for z in (-.18, .25, .70):
            b.cyl((.120, -.222, z), (.172, -.222, z), .022, "Steel", 12)
        # bucket: a side that steps down to the front
        extrude([(-.12, -.30), (.29, -.30), (.37, -.22), (.375, -.05), (.33, .015), (.10, .050), (-.12, .060)], 'x', .214, .236).bevel(.006, 1).to(b, "KmGrey")
        rivets(b, (.236, -.08, -.27), (.236, .29, -.27), 12, (1, 0, 0), "Steel")
        rivets(b, (.236, -.08, .035), (.236, .30, -.005), 10, (1, 0, 0), "Steel")
        # the padded grey roll beside back and thigh
        b.pipe(spline([(.224, -.075, .565), (.232, -.050, .45), (.232, -.040, .25), (.230, -.015, .12), (.226, .060, .068), (.226, .200, .052), (.226, .325, .030)], 5), .019, "Pad", 9)
        # paddle that folds forward and holds the arm
        extrude([(-.120, .180), (-.045, .180), (-.030, .220), (-.035, .500), (-.060, .545), (-.120, .545)], 'x', .248, .262).bevel(.005, 2).to(b, "KmGrey")
        b.cyl((.236, -.105, .20), (.268, -.105, .20), .016, "Steel", 12)
        b.cyl((.236, -.105, .52), (.268, -.105, .52), .016, "Steel", 12)
        # head box: a cheek each side, then the tube with a drogue in it lying behind
        extrude([(-.215, .640), (-.075, .640), (-.010, .700), (.010, .780), (.000, .900), (-.060, .990), (-.215, 1.000)], 'x', .142, .176).bevel(.012, 3).to(b, "KmGrey")
        rivets(b, (.1765, -.190, .68), (.1765, -.190, .96), 7, (1, 0, 0), "Steel")
        rivets(b, (.1765, -.085, .68), (.1765, -.065, .93), 7, (1, 0, 0), "Steel")
        # reel of the shoulder belt
        b.cyl((.070, -.082, .595), (.128, -.082, .595), .026, "Black", 14)
        # foot rest and the strap that draws the leg in
        b.lathe([(0, 0), (.040, 0), (.046, .006), (.046, .052), (.040, .058), (0, .058)], (.110, .392, -.200), (1, 0, 0), "DarkGrey", 16)
        belt(b, [(.140, .372, -.120), (.140, .430, -.145), (.140, .448, -.200), (.140, .426, -.250)], .036, "Webbing")
    b.both(half)
    span((-.226, -.14, -.305), (.226, .300, -.285)).to(b, "KmGrey")
    extrude([(.285, -.300), (.368, -.222), (.374, -.060), (.356, -.060), (.350, -.212), (.276, -.286)], 'x', -.224, .224).bevel(.003, 1).to(b, "KmGrey")
    span((-.205, -.06, -.20), (.205, .352, -.055)).bevel(.012, 2).to(b, "Olive")           # survival kit
    pad(b, (-.198, -.045, -.078), (.198, .356, -.006), "OliveQuilt", .024, .010)
    span((-.176, -.165, -.28), (.176, -.095, .64)).bevel(.008, 1).to(b, "KmGrey")
    diamonds(b, .198, .010, .575, -.100, .055, .098, .128)
    for x, z in ((.168, .09), (.168, .30), (.168, .50)):                 # press studs at the cushion's edge
        for g in (-1, 1):
            b.lathe([(.009, 0), (.009, .004), (.004, .005), (.004, .003), (0, .003)], (g * x, -.0455, z), (0, 1, 0), "Gold", 10)
    # head: the broad leather pad between the cheeks, box behind, drogue tubes across its back
    span((-.146, -.205, .645), (.146, -.090, .985)).bevel(.010, 2).to(b, "KmGrey")
    pad(b, (-.138, -.105, .675), (.138, -.045, .945), "Cushion", .026, .012)
    for z in (.755, .885):
        b.pipe([(-.120, -.0345, z), (0, -.0335, z), (.120, -.0345, z)], .0022, "Black", 5)
    for z in (.72, .88):
        b.lathe([(0, 0), (.040, 0), (.046, .008), (.046, .292), (.040, .300), (0, .300)], (-.150, -.250, z), (1, 0, 0), "KmGrey", 18)
        for x in (-.11, .095):
            b.lathe([(.048, 0), (.050, .003), (.050, .013), (.048, .016)], (x, -.250, z), (1, 0, 0), "Steel", 18, cap=False)
    # the two red grips between the knees, each a triangle
    cube((0, .322, -.008), (.100, .050, .056)).bevel(.010, 2).to(b, "Black")
    for g in (-1, 1):
        loop(h, [(g * .014, .322, .010), (g * .014, .325, .070), (g * .018, .329, .128), (g * .040, .332, .142), (g * .072, .331, .118), (g * .062, .327, .064), (g * .030, .322, .010)], .0100, ["Red"])
    # right front: the harness's emergency release; bottles, pipes
    cube((.246, .285, -.07), (.022, .060, .060)).bevel(.006, 1).to(b, "DarkGrey")
    b.pipe([(.256, .285, -.05), (.262, .305, .010), (.262, .330, .030)], .009, "Red", 8)
    bottle(b, (-.262, -.02, -.19), (-.262, .20, -.19), .026, "DarkGrey")
    bottle(b, (.262, -.06, -.20), (.262, .12, -.20), .022, "Steel", "Black")
    hose(b, [(-.262, .20, -.18), (-.280, .24, -.08), (-.256, .12, .09), (-.240, -.10, .14), (-.215, -.16, .40)], .010)
    hose(b, [(.262, .12, -.19), (.276, .16, -.10), (.256, .02, .09), (.240, -.11, .13), (.215, -.17, .42)], .009)
    b.cyl((0, -.235, -.28), (0, -.235, .68), .042, "DarkGrey", 16)               # the gun in the rails
    span((-.14, -.13, -.345), (.14, .07, -.302)).bevel(.012, 2).to(b, "DarkGrey")
    rocket(b, (-.08, .08), -.03, -.335)
    straps(s, "OliveWeb", .595, -.045)
    # the crossed straps of the harness on the man's back lie on the cushion
    extrude([(-.070, .215), (-.050, .190), (.050, .190), (.070, .215), (.070, .335), (.050, .360), (-.050, .360), (-.070, .335)], 'y', -.046, -.036).bevel(.004, 1).to(s, "Ochre")
    for g in (-1, 1):
        belt(s, [(g * .115, -.040, .520), (g * .062, -.034, .330), (g * -.062, -.034, .220), (g * -.130, -.038, .050)], .038, "OliveWeb")
    return dict(name="KM1", parts=[b, h, s], rocket=(0, -.03, -.42))


def knob(c, r):
    o = ball(c, r, 10, 6)
    me = o.ob.data
    return [v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons]


ALL = [aces2, k36, mk10, h7, gq7, km1]
