"""M16A2 (with the M203 launcher as its own parts) and the CAR-15 carbine of the aircrews, traced in the pixels of a museum
photograph of an M16A2 from both sides (Armémuseum AM.016070): 0.814 mm to the pixel, 1006 mm from muzzle to butt."""
import math

from smith import *

K = 0.814 * MM


def q(x, y, r=None):
    """Photograph pixel -> (y, z[, radius in mm]) from the top of the pistol grip."""
    p = ((868 - x) * K, (546 - y) * K)
    return p if r is None else (*p, r * MM)


BORE = q(0, 490.5)[1]
SIGHT = BORE + 0.0655                   # 2.6 inches over the bore
POST_Y = q(234, 0)[0]


def Y(x):
    return (868 - x) * K


def Z(y):
    return (546 - y) * K


def lower(g, full_auto=False):
    body = plate([q(671, 503), q(671, 519, 3), q(684, 531, 8), q(686, 566), q(683, 567), q(683, 575), q(768, 589), q(768, 548, 2), q(786, 547), q(846, 546), q(884, 546, 2),
                  q(892, 531, 12), q(917, 529), q(917, 503)], 0.0222, b=0.0014, rseg=4)
    well = plate([q(671.5, 504), q(671.5, 518, 3), q(685, 530, 8), q(686.5, 566), q(682, 566, 1), q(682, 576, 1), q(768.5, 590, 1), q(768.5, 544, 3), q(779, 538, 3), q(779, 530, 2), q(757, 526, 2), q(755, 504)],
                 0.0272, b=0.0022, rseg=4)
    cut(well, plate([q(690, 560), q(762, 571), q(762, 620), q(690, 620)], 0.0236))
    g.add(body, "anodised")
    g.add(well, "anodised")
    # the ring at the back that takes the stock's tube
    g.add(lathe([(0, 0.0128), (0.002, 0.0155), (0.020, 0.0160), (0.022, 0.0145)], (0, Y(919), Z(489)), seg=28), "anodised")
    # right: the fence round the magazine catch and its button
    fence = plate([q(788, 506, 1), q(788, 544, 2), q(764, 545, 2), q(764, 507, 1)], 0.0042, 0.0131, b=0.0012)
    cut(fence, plate([q(785, 510, 2), q(785, 541, 2), q(769, 541, 2), q(769, 510, 2)], 0.02, 0.0135 + 0.01))
    g.add(fence, "anodised")
    g.add(plate([q(764, 507), q(764, 556, 2), q(756, 556, 3), q(754, 514, 2), q(684, 514, 1), q(684, 507, 1)], 0.0032, 0.0138, b=0.0012), "anodised")
    g.add(plate([q(782, 515, 3), q(782, 535, 3), q(772, 535, 3), q(772, 515, 3)], 0.0045, 0.0128, b=0.0007), "parked")
    # left: catch with its arm, bolt release, selector, pins
    g.add(rod((-0.0125, Y(745), Z(530)), (-0.0150, Y(745), Z(530)), 0.0062, seg=18, b_=0.0006), "parked")
    g.add(plate([q(738, 526, 1.5), q(738, 534, 1.5), q(782, 534, 1.5), q(782, 526, 1.5)], 0.0016, -0.0152, b=0.0005), "parked")
    g.add(plate([q(765, 490, 2), q(765, 498, 1), q(770, 503), q(770, 518, 1), q(780, 518, 1), q(780, 503), q(786, 498, 1), q(786, 490, 2)], 0.004, -0.0136, b=0.0009), "parked")
    g.add(rod((-0.0105, Y(851), Z(527)), (-0.0132, Y(851), Z(527)), 0.0058, seg=18, b_=0.0006), "parked")
    g.add(plate([q(848, 524, 2), q(848, 545, 1.5), q(856, 545, 1.5), q(857, 524, 2)], 0.0035, -0.0146, b=0.0009), "parked")       # on BURST: lever forward/down
    for x, y, w, r in ((677, 513, 0.0143, 0.0032), (878, 513, 0.0118, 0.0032), (818, 534, 0.0114, 0.0019), (791, 525, 0.0114, 0.0019)):
        g.add(rod((-w, Y(x), Z(y)), (w, Y(x), Z(y)), r, seg=14, b_=0.0005), "parked")
    # trigger and its guard
    guard = plate([q(769, 548), q(769, 588, 1), q(846, 590, 1), q(846, 548)], 0.0125, b=0.0)
    cut(guard, plate([q(773, 552, 9), q(773, 575, 5), q(778, 583.5, 3), q(825, 585.5, 3), q(836, 570, 7), q(834, 556, 8), q(820, 551, 6), q(790, 551, 6)], 0.05, rseg=5))
    g.add(bevel(guard, 0.0012), "anodised")
    g.add(plate([q(803, 546), q(822, 546), q(820, 560, 6), q(817, 574, 4), q(815, 582, 0.6), q(812, 581.5, 0.6), q(813, 570, 5), q(811, 558, 6)], 0.0064, b=0.0012, rseg=4), "parked")


def grip(g):
    # front and back of the grip down its length, in the photograph: (front x, y, back x, y, half width mm)
    sec = [((842, 545), (886, 545), 11.5), ((843, 560), (888, 556), 13.0), ((846, 583), (895, 570), 14.2), ((853, 592), (905, 585), 14.2), ((860, 603), (911, 593), 14.2), ((859, 611), (916, 600), 14.4),
           ((855, 616), (921, 607), 14.5), ((862, 621), (925, 612), 14.4), ((870, 628), (930, 619), 14.2), ((880, 643), (941, 633), 14.4), ((887, 657), (950, 645), 15.0), ((885, 667), (952, 651), 15.4), ((894, 671), (949, 656), 14.0)]
    rings = []
    for (fx, fy), (bx, by), w in sec:
        f, b = Vector((0, *q(fx, fy))), Vector((0, *q(bx, by)))
        rings.append(((f + b) / 2, (w * MM, 0, 0), (f - b) / 2))
    o = loft(rings, 20, 2.9)
    g.add(bevel(o, 0.0015, 1, 50), "checker", sharp=45)
    g.add(loft(rings[:3], 20, 3.0) if 0 else plate([q(842, 544), q(843, 556, 1), q(888, 553, 1), q(886, 544)], 0.0235, b=0.004, seg=2), "plastic", sharp=45)


def upper(g, a2=True):
    """Receiver with the carrying handle, port, deflector, forward assist, rear sight."""
    r = 0.0148
    tube = lathe([(0, 0.0118), (0.003, r), (Y(671) - Y(903) - 0.003, r), (Y(671) - Y(903), r - 0.0015)], (0, Y(903), BORE), seg=32)
    slab = plate([q(671, 505), q(671, 472), q(900, 472), q(900, 492, 10), q(884, 505, 6)], 0.0250, b=0.002, rseg=4)
    fuse(tube, slab)
    well = plate([q(688, 473, 5), q(688, 494, 1), q(785, 494, 1), q(785, 473, 5)], 0.02, 0.0148, rseg=4)
    cut(tube, well)
    g.add(bevel(tube, 0.0006, 1), "anodised")
    handle = plate([q(671, 476), q(671, 434, 16), q(688, 417, 14), q(836, 403.5), q(838, 404), q(838, 427), q(879, 428, 1.5), q(886, 448, 5), q(905, 463, 1), q(905, 478)] if a2 else
                   [q(671, 476), q(671, 434, 16), q(688, 417, 14), q(842, 403, 4), q(858, 403, 6), q(868, 412, 5), q(879, 440, 3), q(886, 450, 5), q(905, 463, 1), q(905, 478)], 0.0152, rseg=6)
    cut(handle, plate([q(677, 437, 13), q(690, 424.5, 9), q(812, 424.5, 11), q(829, 445, 5), q(823, 455, 6), q(687, 455, 11)], 0.05, rseg=6))
    for o in (row(box((0, Y(674), SIGHT + 0.0005), (0.0058, 0.02, 0.011), 0.0), 1, (0, 0, 0)),):
        bpy.data.objects.remove(o)
    groove = rod((0, Y(660), Z(416.5) + 0.0048), (0, Y(842), Z(403.5) + 0.0042), 0.0052, seg=20)               # the trough you aim along
    cut(handle, groove)
    cut(handle, rod((0, -0.06, SIGHT + 0.0008), (0, 0.22, SIGHT + 0.0008), 0.0053, seg=20), box((0, 0.08, SIGHT + 0.0108), (0.0106, 0.28, 0.020)))     # open along the sight line
    g.add(bevel(handle, 0.0022, 2, 50), "anodised", sharp=40)
    # the handle stands on the receiver with a soft foot
    g.add(plate([q(671.5, 480), q(671.5, 461, 1), q(903, 461, 2), q(904, 480)], 0.0186, b=0.003, seg=3), "anodised")
    g.add(plate([q(702, 478), q(702, 465, 2), q(733, 465, 2), q(733, 478)], 0.0042, -0.0115, b=0.0012), "anodised")      # the cam pin's pocket
    # port: edge, carrier, bolt, door
    bolt = lathe([(0, 0.0102), (0.001, 0.0118), (0.052, 0.0118), (0.0525, 0.0100), (0.079, 0.0100), (0.080, 0.0092)], (0, Y(787), BORE), seg=28)
    for i in range(7):
        cut(bolt, rod((0.0125, Y(783 - i * 5.2), BORE - 0.006), (0.0125, Y(783 - i * 5.2), BORE + 0.002), 0.0017, seg=8))
    g.add(bolt, "bright", "Bolt")
    g.add(rod((0.0155, Y(790), Z(497)), (0.0155, Y(684), Z(497)), 0.0016, seg=10), "parked")
    g.add(rod((0.0155, Y(745), Z(497)), (0.0155, Y(718), Z(497)), 0.0023, seg=10), "bright")
    door = plate([q(688, 499), q(688, 519, 2), q(785, 519, 2), q(785, 499)], 0.0012, 0.0172, b=0.0004)
    turn(door, -9, "Y", (0.0165, 0, Z(498)))
    g.add(door, "parked")
    g.add(plate([q(742, 503, 2), q(742, 514, 2), q(730, 514, 2), q(730, 503, 2)], 0.0030, 0.0176, b=0.001), "parked")
    if a2:
        d = plate([q(812, 486, 2), q(809, 462, 4), q(794, 460, 4), q(783, 468, 3), q(783, 486, 1)], 0.0125, 0.0148, b=0.004, seg=3)
        cut(d, turn(box((0.030, Y(786), Z(470)), (0.02, 0.05, 0.05)), 38, "Z", (0.021, Y(790), 0)))
        g.add(bevel(d, 0.0008, 1, 30), "anodised", sharp=45)
    # forward assist
    a, b = Vector((0.0125, Y(828), BORE + 0.0005)), Vector((0.0205, Y(893), BORE + 0.0005))
    g.add(rod(a, b, 0.0042, 0.0088, seg=20), "anodised")
    way = (b - a).normalized()
    g.add(lathe([(0, 0.0070), (0.006, 0.0070), (0.0065, 0.0086), (0.0135, 0.0088), (0.0150, 0.0072)], b - way * 0.004, way, 20), "parked")
    # charging handle
    g.add(plate([q(893, 451), q(893, 463), q(906, 463, 1), q(906, 451, 1)], 0.0340, b=0.0012), "dark", "Charge")
    g.add(box((0, Y(880), Z(459)), (0.0150, 0.026, 0.0075), 0.001), "dark", "Charge")
    l = plate([(-0.0300, Y(905), 0.0012), (-0.0300, Y(888), 0.002), (-0.0215, Y(880), 0.002), (-0.0140, Y(864), 0.0012), (-0.0100, Y(866), 0.0012), (-0.0120, Y(886), 0.001), (-0.0120, Y(905), 0.001)], 0.0078,
              b=0.0010, axis="Z")
    g.add(move(l, 0, 0, Z(457.5)), "parked", "Charge")
    # front collar with its ring
    g.add(lathe([(0, 0.0150), (0.0005, 0.0200), (0.0050, 0.0208), (0.0052, 0.0200), (0.0068, 0.0200), (0.0070, 0.0228), (0.0215, 0.0288), (0.0235, 0.0282), (0.0235, 0.015)], (0, Y(671), BORE), seg=32), "dark")
    if a2:
        rear_sight_a2(g)
    else:
        rear_sight_a1(g)


def rear_sight_a2(g):
    zb, yb = Z(428), Y(855)
    base = plate([q(838, 428), q(838, 404, 1), q(849, 401, 4), q(862, 401.5, 5), q(872, 411, 2), q(872, 428)], 0.0236, rseg=4)
    cut(base, box((0, yb, Z(419) + 0.02), (0.0150, 0.06, 0.04)))                   # the gap between the ears
    g.add(bevel(base, 0.0009, 2, 40), "anodised", sharp=40)
    g.add(box((0, yb, zb + 0.0035), (0.0150, 0.0245, 0.006), 0.0006), "anodised")
    g.add(rod((-0.0075, yb, Z(415.5) - 0.0015), (0.0075, yb, Z(415.5) - 0.0015), 0.0021, seg=12), "parked")          # the windage screw
    # the knob, knurled
    k = lathe([(0, 0.0072), (0.0085, 0.0088), (0.0095, 0.0080)], (0.0118, yb, Z(416)), (1, 0, 0), 36)
    cuts = [rod((0.0110, yb + 0.0092 * math.cos(a), Z(416) + 0.0092 * math.sin(a)), (0.0230, yb + 0.0092 * math.cos(a), Z(416) + 0.0092 * math.sin(a)), 0.0006, seg=4) for a in
            [math.tau * i / 18 for i in range(18)]]
    cut(k, join(*cuts))
    g.add(k, "parked")
    g.add(rod((-0.0115, yb, Z(416)), (-0.0132, yb, Z(416)), 0.0036, seg=14, b_=0.0005), "parked")
    # elevation drum in its slot
    for dz in (0.0030, -0.0030):
        g.add(lathe([(-0.0012, 0.0128), (-0.0008, 0.0134), (0.0008, 0.0134), (0.0012, 0.0128)], (0, yb, Z(438) + dz), (0, 0, 1), 32), "parked")
    g.add(rod((0, yb, Z(438) - 0.005), (0, yb, Z(438) + 0.005), 0.0118, seg=28), "dark")
    # two apertures on one L: 0-2 (5 mm hole) and the small one (1.8 mm); which one stands is a moving part
    for part, hole, outer, y in (("PeepWide", 0.0026, 0.0056, yb - 0.0012), ("PeepFine", 0.0010, 0.0050, yb - 0.0012)):
        ring = lathe([(-0.0011, hole), (-0.0011, outer), (0.0011, outer * 0.94), (0.0011, hole + 0.0012), (0.0002, hole)], (0, y, SIGHT), seg=32, ring=True)
        foot = box((0, y, SIGHT - outer - 0.0012), (0.0078, 0.0022, 0.0052))
        g.add(ring, "parked", part)
        g.add(foot, "parked", part)
        g.add(lathe([(-0.0011, 0.0024), (-0.0011, 0.0050), (0.0011, 0.0050), (0.0011, 0.0024)], (0, y + 0.0055, SIGHT - outer - 0.0035), (0, 0, 1), 20, ring=True), "parked", part)       # the other one, lying
    g.mark("SightWide", 0, yb - 0.0012, SIGHT)
    g.mark("SightFine", 0, yb - 0.0012, SIGHT)


def rear_sight_a1(g):
    yb = Y(855)
    for s in (-1, 1):
        g.add(plate([q(843, 418), q(843, 404, 2), q(849, 400, 5), q(861, 400, 5), q(867, 406, 2), q(867, 418)], 0.0030, 0.0089 * s, b=0.0009), "anodised")
    g.add(rod((-0.0110, yb, Z(412.5) - 0.0035), (0.0110, yb, Z(412.5) - 0.0035), 0.0019, seg=10), "parked")
    g.add(lathe([(0, 0.0068), (0.0035, 0.0072), (0.0042, 0.0066)], (0.0104, yb, Z(412.5) - 0.0035), (1, 0, 0), 20), "parked")
    ring = lathe([(-0.0010, 0.0016), (-0.0010, 0.0052), (0.0010, 0.0050), (0.0010, 0.0026), (0.0002, 0.0016)], (0, yb, SIGHT), seg=32, ring=True)
    g.add(ring, "parked", "PeepWide")
    g.add(box((0, yb, SIGHT - 0.0068), (0.0084, 0.0022, 0.0050)), "parked", "PeepWide")
    g.add(lathe([(-0.0010, 0.0016), (-0.0010, 0.0048), (0.0010, 0.0048), (0.0010, 0.0016)], (0, yb + 0.005, SIGHT - 0.0088), (0, 0, 1), 20, ring=True), "parked", "PeepWide")
    g.mark("SightWide", 0, yb, SIGHT)


def front_sight(g, dy=0.0):
    """The tower: two legs, the ears round the post, sling swivel, bayonet lug."""
    t = plate([q(219, 479), q(224, 421, 2), q(228, 411, 6), q(238, 410, 6), q(247, 420, 3), q(277, 460, 1), q(277, 479)], 0.0128, rseg=4)
    cut(t, plate([q(227, 470, 1.5), q(229, 448, 2), q(238, 447, 1), q(239, 436, 2), q(248, 432, 3), q(269, 460, 2), q(268, 468, 1.5)], 0.05, rseg=3),
        box((0, POST_Y, SIGHT + 0.0005), (0.0084, 0.034, 0.0155)))
    g.add(bevel(move(t, 0, dy), 0.0011, 2, 40), "parked", sharp=40)
    foot = box((0, POST_Y + dy, SIGHT - 0.0078), (0.0084, 0.0115, 0.0022), 0.0005)
    g.add(foot, "parked")
    g.add(lathe([(0, 0.0036), (0.0012, 0.0036), (0.0016, 0.0032)], (0, POST_Y + dy, SIGHT - 0.0068), (0, 0, 1), 18), "parked")
    g.add(box((0, POST_Y + dy, SIGHT - 0.0032), (0.0018, 0.0018, 0.0064)), "dark")          # the post, its tip on the sight line
    for x in (225, 268):
        g.add(lathe([(-0.0045, 0.0125), (-0.0035, 0.0135), (0.0035, 0.0135), (0.0045, 0.0125)], (0, Y(x) + dy, BORE), seg=24), "parked")
        g.add(box((0, Y(x) + dy, BORE - 0.0140), (0.0105, 0.0082, 0.0055), 0.0012), "parked")
        g.add(rod((-0.0068, Y(x) + dy, BORE - 0.0120), (0.0068, Y(x) + dy, BORE - 0.0120), 0.0017, seg=8), "dark")
    lug = plate([q(208, 504, 1), q(209, 512, 1), q(213, 516, 1), q(222, 518), q(224, 521, 1), q(231, 521, 1), q(232, 504)], 0.0095, b=0.001)
    g.add(move(lug, 0, dy), "parked")
    sw = wire([(0, Y(264), Z(517)), (0.009, Y(265), Z(520)), (0.0115, Y(270), Z(536)), (0.009, Y(273), Z(543)), (0, Y(274), Z(545)), (-0.009, Y(273), Z(543)), (-0.0115, Y(270), Z(536)), (-0.009, Y(265), Z(520)), (0, Y(264), Z(517))], 0.0014)
    g.add(move(sw, 0, dy), "parked", "Guard" if not dy else "")
    g.add(move(box((0, Y(267), Z(513)), (0.008, 0.007, 0.010), 0.0012), 0, dy), "parked")


def birdcage(g, y, closed=True):
    """Flash suppressor, its back end at y."""
    o = lathe([(0, 0.0095), (0.0005, 0.0108), (0.006, 0.0108), (0.0065, 0.0098), (0.0085, 0.0098), (0.009, 0.0109), (0.0425, 0.0109), (0.0440, 0.0098), (0.0440, 0.0062), (0.012, 0.0062), (0.010, 0.0029), (0.009, 0.0)], (0, y, BORE), seg=30)
    cs = []
    for i in range(5 if closed else 6):
        a = math.radians((-72 + 36 * i) if closed else 60 * i)
        c = plate([(y + 0.0155, -0.0016), (y + 0.037, -0.0016), (y + 0.037, 0.0016), (y + 0.0155, 0.0016)], 0.012, 0.0115, r=0.00155, rseg=3)
        turn(c, math.degrees(math.pi / 2 - a) * -1, "Y")
        cs.append(move(c, 0, 0, BORE))
    cut(o, *cs)
    g.add(o, "parked")


def barrel(g, a2=True):
    g.add(lathe([(0, 0.0095), (Y(70) - Y(640), 0.0095)] if a2 else [(0, 0.008), (Y(76) - Y(640), 0.0078)], (0, Y(640), BORE), seg=24), "parked")


def handguard(g):
    """The round one: two alike halves, ribs, cooling holes along the top and the bottom."""
    y0, y1 = Y(643), Y(281)
    r0, r1 = 0.0300, 0.0258
    n = 21
    L = y1 - y0
    p = [(0, r0 - 0.0035), (0.0008, r0 - 0.0008), (0.009, r0)]
    step_ = (L - 0.016) / n
    for i in range(n):
        a = 0.010 + i * step_
        ra = r0 + (r1 - r0) * a / L
        rb = r0 + (r1 - r0) * (a + step_) / L
        p += [(a + 0.0006, ra - 0.0016), (a + 0.0028, ra - 0.0016), (a + 0.0036, ra), (a + step_ - 0.0004, rb)]
    p += [(L - 0.0008, r1 - 0.0006), (L, r1 - 0.003)]
    o = lathe(p, (0, y0, BORE), seg=30)
    holes = []
    for s in (1, -1):
        for i in range(2, n - 1, 2):
            y = y0 + 0.010 + (i + 0.58) * step_
            holes.append(lathe([(0, 0.0030), (0.02, 0.0030)], (0, y, BORE + s * 0.0215), (0, 0, s), 10))
    cut(o, join(*holes))
    seam = box((0, (y0 + y1) / 2, BORE), (0.08, L + 0.01, 0.0009))
    inner = lathe([(-0.01, 0.0235), (L + 0.01, 0.0200)], (0, y0, BORE), seg=24)
    cut(seam, inner)
    cut(o, seam)
    g.add(o, "plastic", "Guard", sharp=40)
    g.add(lathe([(0, 0.0238), (L - 0.004, 0.0205)], (0, y0 + 0.002, BORE), seg=20), "mag", "Guard")              # the heat shield behind the holes
    g.add(lathe([(0, 0.010), (0, 0.0262), (0.003, 0.0262), (0.0035, 0.0101)], (0, y1 - 0.0005, BORE), seg=30), "parked")


def magazine(g, part="Mag"):
    """30 rounds, curved, pressed ribs; two rounds show between the lips."""
    f = [(690, 560), (690, 585), (688, 612), (684, 636), (677, 664), (667, 697)]
    b = [(767, 560), (767, 590), (766, 620), (761, 650), (753, 680), (742, 716)]
    o = plate([q(*p) for p in f] + [q(*p) for p in reversed(b)], 0.0222, b=0.0030, seg=3)
    for k0, k1, d in ((0.19, 0.28, 0.0012), (0.52, 0.56, 0.0008), (0.60, 0.64, 0.0008), (0.82, 0.86, 0.0009)):
        for s in (1, -1):
            pts = [q(x0 + (x1 - x0) * k0, y0 + (y1 - y0) * k0) for (x0, y0), (x1, y1) in zip(f, b)]
            pts += [q(x0 + (x1 - x0) * k1, y0 + (y1 - y0) * k1) for (x0, y0), (x1, y1) in zip(reversed(f), reversed(b))]
            cut(o, plate(pts, 0.004, s * (0.0111 + 0.002 - d)))
    g.add(bevel(o, 0.0004, 1, 50), "mag", part, sharp=40)
    fl = plate([q(664, 696, 1), q(666, 701, 1), q(742, 721, 1), q(745, 716, 1)], 0.0252, b=0.0010)
    g.add(fl, "mag", part)
    for s in (1, -1):
        g.add(plate([q(694, 562), q(697, 548, 2), q(760, 550, 2), q(763, 562)], 0.0012, 0.0088 * s, b=0.0), "mag", part)
    for s, z in ((1, 550), (-1, 556)):
        cartridge(g, part, (0.0032 * s, Y(758), Z(z)), 4 if s < 0 else 2)


def cartridge(g, part, at, rot=0, k=1.0, tip="greentip"):
    """5.56 mm from the back of its case, pointing forward."""
    x, y, z = at
    g.add(lathe([(0, 0.0044 * k), (0.0008, 0.0048 * k), (0.0012, 0.0040 * k), (0.0022, 0.0040 * k), (0.0028, 0.0048 * k), (0.0360 * k, 0.0045 * k), (0.0400 * k, 0.0032 * k), (0.0446 * k, 0.0032 * k)], (x, y, z), seg=14), "brass", part)
    g.add(lathe([(0, 0.0028 * k), (0.0050 * k, 0.00275 * k), (0.0090 * k, 0.0021 * k)], (x, y + 0.0440 * k, z), seg=12), "copper", part)
    g.add(lathe([(0, 0.0021 * k), (0.0028 * k, 0.0012 * k), (0.0042 * k, 0.0002)], (x, y + 0.0530 * k, z), seg=10), tip, part)


def stock(g):
    rings = []
    for x, y0, y1, w in ((917, 470, 530, 14.0), (921, 468.5, 533, 15.5), (950, 468, 540, 16.2), (985, 468, 551, 17.0), (1020, 468, 563, 17.6), (1130, 468, 595, 18.6), (1244, 468, 629, 19.2)):
        rings.append(((0, Y(x), (Z(y0) + Z(y1)) / 2), (w * MM, 0, 0), (0, 0, (Z(y0) - Z(y1)) / 2)))
    g.add(loft(rings, 24, 3.6), "plastic", sharp=50)
    bp = plate([q(1244, 467, 3), q(1256, 470, 3), q(1252, 630, 3), q(1241, 630, 3)], 0.0385, b=0.004, seg=2)
    grooves = [box((0, Y(1256), Z(478 + i * 9.2)), (0.06, 0.0022, 0.0022)) for i in range(17)]
    cut(bp, join(*grooves))
    g.add(bp, "rubber")


def launcher(g, part="M203"):
    """M203: receiver, barrel with its grip ribs, trigger and guard, the pierced handguard, the leaf and the quadrant sight."""
    z = BORE - 0.0560
    bar = lathe([(0, 0.0215), (0.002, 0.0232), (0.020, 0.0232)] + sum([[(0.024 + i * 0.0105, 0.0232), (0.0255 + i * 0.0105, 0.0262), (0.0310 + i * 0.0105, 0.0262), (0.0325 + i * 0.0105, 0.0232)] for i in range(13)], []) +
                [(0.166, 0.0232), (0.285, 0.0232), (0.288, 0.0245), (0.303, 0.0245), (0.305, 0.0230), (0.305, 0.0203), (0.04, 0.0203), (0.039, 0.0)], (0, 0.230, z), seg=30)
    g.add(bar, "dark", part)
    rec = plate([(0.236, BORE - 0.027), (0.236, z - 0.022, 0.006), (0.172, z - 0.024, 0.006), (0.155, z - 0.004, 0.006), (0.155, BORE - 0.027)], 0.0440, b=0.0070, seg=3)
    g.add(rec, "anodised", part)
    g.add(plate([(0.175, BORE - 0.026, 0.001), (0.480, BORE - 0.026, 0.001), (0.480, BORE - 0.0335, 0.001), (0.175, BORE - 0.0335, 0.001)], 0.017, b=0.0018), "anodised", part)     # the rail the barrel slides on
    gu = plate([(0.168, z - 0.016), (0.214, z - 0.018), (0.208, z - 0.058, 0.010), (0.160, z - 0.060, 0.008), (0.157, z - 0.010)], 0.0105)
    cut(gu, plate([(0.171, z - 0.018, 0.004), (0.210, z - 0.020, 0.004), (0.204, z - 0.0535, 0.008), (0.164, z - 0.0555, 0.007), (0.162, z - 0.020, 0.004)], 0.05))
    g.add(bevel(gu, 0.0009), "parked", part)
    g.add(plate([(0.190, z - 0.014), (0.180, z - 0.014), (0.183, z - 0.030, 0.006), (0.190, z - 0.046, 0.0008), (0.193, z - 0.045, 0.0008), (0.190, z - 0.030, 0.006)], 0.0070, b=0.001), "parked", part)
    g.add(plate([(0.240, z + 0.018, 0.002), (0.266, z + 0.018, 0.002), (0.266, z + 0.007, 0.003), (0.240, z + 0.007, 0.003)], 0.006, -0.0245, b=0.001), "parked", part)        # barrel latch
    # its own handguard: pressed, three rows of holes, open below
    y0, y1 = Y(643), Y(281)
    L = y1 - y0
    h = lathe([(0, 0.0285), (0.001, 0.0300), (L - 0.001, 0.0285), (L, 0.0270), (L, 0.0250), (0, 0.0265)], (0, y0, BORE), seg=36, ring=True)
    holes = []
    for row_, a in enumerate((-58, 0, 58)):
        for i in range(8):
            c = lathe([(0, 0.0046), (0.03, 0.0046)], (0, y0 + 0.030 + i * 0.0335 + (0.0165 if row_ == 1 else 0), 0.015), (0, 0, 1), 12)
            holes.append(move(turn(c, a, "Y"), 0, 0, BORE))
    cut(h, join(*holes), box((0, (y0 + y1) / 2, BORE - 0.030), (0.08, L + 0.02, 0.0160)))
    g.add(h, "plastic", part, sharp=40)
    g.add(lathe([(0, 0.0215), (L - 0.004, 0.0205)], (0, y0 + 0.002, BORE), seg=20), "dark", part)
    # leaf sight on top of it
    yl = y0 + 0.150
    g.add(box((0, yl, BORE + 0.0305), (0.026, 0.062, 0.0050), 0.0010), "parked", part)
    leaf = plate([(-0.0125, yl - 0.028, 0.002), (0.0125, yl - 0.028, 0.002), (0.0125, yl + 0.026, 0.002), (-0.0125, yl + 0.026, 0.002)], 0.0022, axis="Z")
    cut(leaf, plate([(-0.0080, yl - 0.020, 0.001), (0.0080, yl - 0.020, 0.001), (0.0080, yl + 0.021, 0.001), (-0.0080, yl + 0.021, 0.001)], 0.02, axis="Z"))
    g.add(move(bevel(leaf, 0.0004, 1), 0, 0, BORE + 0.0345), "parked", part)
    for i in range(5):
        g.add(box((0, yl - 0.016 + i * 0.009, BORE + 0.0345), (0.018, 0.0012, 0.0014)), "parked", part)
    # quadrant sight on the left of the carrying handle
    yq, zq = Y(760), Z(441)
    g.add(box((-0.0125, yq, zq + 0.012), (0.0100, 0.030, 0.0100), 0.001), "parked", part)
    g.add(lathe([(0, 0.0165), (0.0008, 0.0175), (0.0042, 0.0175), (0.0050, 0.0165)], (-0.0170, yq, zq + 0.010), (-1, 0, 0), 28), "parked", part)
    g.add(lathe([(0, 0.0055), (0.0055, 0.0050)], (-0.0220, yq, zq + 0.010), (-1, 0, 0), 14), "dark", part)
    g.add(plate([(yq - 0.006, zq + 0.016, 0.002), (yq + 0.098, zq + 0.016, 0.002), (yq + 0.098, zq + 0.004, 0.002), (yq - 0.006, zq + 0.004, 0.002)], 0.0030, -0.0235, b=0.0006), "parked", part)
    for y in (yq + 0.002, yq + 0.093):
        g.add(box((-0.0300, y, zq + 0.016), (0.0110, 0.0022, 0.0150), 0.0005), "parked", part)


def lettering(family):
    """The maker's marks on the left of the lower receiver, in the photograph's pixels x 12."""
    from PIL import Image, ImageDraw, ImageFont
    k = 14
    x0, y0, x1, y1 = 660, 495, 910, 600
    im = Image.new("L", ((x1 - x0) * k, (y1 - y0) * k), 0)
    d = ImageDraw.Draw(im)

    def t(x, y, s, h):
        f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", int(h * k))
        d.text(((x - x0) * k, (y - y0) * k), s, font=f, fill=255, anchor="mm")
    car = family == "car"
    t(709, 536, "PROPERTY OF", 4.2)
    t(709, 541.5, "U.S. GOVT.", 4.2)
    t(709, 547, "GAU-5/A/A" if car else "M16A2", 4.6)
    t(709, 552.5, "CAL 5.56MM", 4.2)
    t(709, 559, "0 184 207" if car else "6 027 318", 4.8)
    t(815, 511, "COLT'S FIREARMS DIVISION" if not car else "COLT'S PATENT FIREARMS MFG. CO.", 3.6)
    t(815, 516, "HARTFORD, CONN. U.S.A.", 3.6)
    t(834, 522, "SEMI", 4.0)
    t(873, 522, "SAFE", 4.0)
    t(853, 511, "AUTO" if car else "BURST", 4.0)
    b = bpy.data.images.new("letters", im.width, im.height, is_data=True)
    a = np.asarray(im.transpose(Image.FLIP_TOP_BOTTOM), np.float32) / 255
    b.pixels.foreach_set(np.stack([a, a, a, np.ones_like(a)], -1).ravel())
    b.pack()
    LETTERING.clear()
    # y falls as the photograph's x grows: the picture is laid from y(x0) to y(x1)
    LETTERING["left"] = (b, Y(x0), Y(x1), Z(y1), Z(y0))


def carbine_front(g):
    """CAR-15: the short round handguard with its two rows of holes, 11.5 inch barrel, the long flash and noise suppressor."""
    dy = -0.132
    y0, y1 = Y(643), Y(281) + dy
    L = y1 - y0
    p = [(0, 0.0265), (0.0008, 0.0292), (0.006, 0.0300)]
    o = lathe(p + [(L * 0.5, 0.0296), (L - 0.006, 0.0290), (L - 0.0008, 0.0282), (L, 0.0255)], (0, y0, BORE), seg=36)
    holes = []
    for i in range(6):
        for s in (1, -1):
            holes.append(lathe([(0, 0.0034), (0.02, 0.0034)], (0, y0 + 0.030 + i * 0.0205, BORE + s * 0.022), (0, 0, s), 12))
    seam = box((0, (y0 + y1) / 2, BORE), (0.08, L + 0.01, 0.0009))
    cut(seam, lathe([(-0.01, 0.0235), (L + 0.01, 0.0230)], (0, y0, BORE), seg=24))
    cut(o, join(*holes), seam)
    g.add(o, "plastic", sharp=40)
    for s in (1, -1):                                        # two long flutes down each side
        for a in (62, 118):
            f = box((0, (y0 + y1) / 2, BORE + 0.0300), (0.0042, L - 0.024, 0.0016), 0.0006)
            g.add(turn(f, a * s, "Y", (0, 0, BORE)), "plastic")
    g.add(lathe([(0, 0.0238), (L - 0.004, 0.0225)], (0, y0 + 0.002, BORE), seg=20), "mag")
    g.add(lathe([(0, 0.010), (0, 0.0272), (0.003, 0.0272), (0.0035, 0.0101)], (0, y1 - 0.0005, BORE), seg=30), "parked")
    end = 0.462
    g.add(lathe([(0, 0.0095), (end - Y(640), 0.0079)], (0, Y(640), BORE), seg=22), "parked")
    front_sight(g, dy)
    o = lathe([(0, 0.0100), (0.0006, 0.0112), (0.0100, 0.0112), (0.0105, 0.0100), (0.0125, 0.0100), (0.0135, 0.0142), (0.0700, 0.0142), (0.0712, 0.0134), (0.0735, 0.0134), (0.0745, 0.0142), (0.1070, 0.0142), (0.1085, 0.0130), (0.1085, 0.0080), (0.0750, 0.0080), (0.0740, 0.0032), (0.0700, 0)], (0, end, BORE), seg=32)
    cs = []
    for i in range(6):
        c = plate([(end + 0.0790, -0.0017), (end + 0.1000, -0.0017), (end + 0.1000, 0.0017), (end + 0.0790, 0.0017)], 0.014, 0.0140, r=0.0016, rseg=3)
        cs.append(move(turn(c, 60 * i + 30, "Y"), 0, 0, BORE))
    g.add(cut(o, *cs), "parked")
    g.mark("Muzzle", 0, end + 0.1085, BORE)


def sliding_stock(g):
    """The two-position stock on its tube, drawn out."""
    z = Z(489)
    g.add(lathe([(0, 0.0142), (Y(919) + 0.215, 0.0142)], (0, -0.215, z), seg=26), "parked")
    g.add(lathe([(0, 0.0172), (0.006, 0.0180), (0.0065, 0.0165), (0.010, 0.0165)], (0, Y(919) - 0.010, z), seg=24), "parked")
    body = plate([(-0.120, z + 0.0190, 0.003), (-0.296, z + 0.0190, 0.004), (-0.300, z - 0.098, 0.006), (-0.282, z - 0.104, 0.004), (-0.262, z - 0.088, 0.010), (-0.206, z - 0.026, 0.016), (-0.120, z - 0.0190, 0.004)], 0.0370, rseg=4)
    cut(body, plate([(-0.222, z - 0.024, 0.004), (-0.284, z - 0.024, 0.004), (-0.284, z - 0.080, 0.006), (-0.268, z - 0.076, 0.006)], 0.06))
    g.add(bevel(body, 0.0050, 2, 45), "plastic", sharp=50)
    g.add(plate([(-0.292, z + 0.0205, 0.004), (-0.304, z + 0.0205, 0.004), (-0.308, z - 0.104, 0.004), (-0.294, z - 0.106, 0.004)], 0.0385, b=0.003), "plastic")
    g.add(plate([(-0.168, z - 0.018), (-0.214, z - 0.018), (-0.212, z - 0.032, 0.003), (-0.176, z - 0.030, 0.004)], 0.0120, b=0.0015), "parked")


def car15():
    lettering("car")
    g = Gun("VM_CAR15")
    lower(g, True)
    grip(g)
    upper(g, False)
    carbine_front(g)
    magazine(g)
    sliding_stock(g)
    g.mark("Ejection", 0.016, Y(736), BORE + 0.004)
    return g


def m16a2():
    lettering("m16")
    g = Gun("VM_M16A2")
    lower(g)
    grip(g)
    upper(g)
    barrel(g)
    front_sight(g)
    birdcage(g, Y(75))
    handguard(g)
    launcher(g)
    magazine(g)
    stock(g)
    g.mark("Muzzle", 0, Y(20), BORE)
    g.mark("Ejection", 0.016, Y(736), BORE + 0.004)
    g.mark("LaunchMuzzle", 0, 0.54, BORE - 0.056)
    return g
