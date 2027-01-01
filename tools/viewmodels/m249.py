"""The M249 as the Army and the Marines first got it (1984 to the end of the decade): steel tube stock, no heat shield over the
barrel, a plain feed cover without a rail, the fixed carrying handle and the green 200-round box. Traced in the pixels of FN's side
view of the gun (levelled): 0.842 mm to the pixel, 1038 mm long."""
import math

from smith import *
import m16

K = 0.842 * MM


def Y(x):
    return (x - 470) * K


def Z(y):
    return (354 - y) * K


def q(x, y, r=None):
    return (Y(x), Z(y)) if r is None else (Y(x), Z(y), r * MM)


BORE, SIGHT = Z(271), Z(206)
POST_Y, PEEP_Y = Y(1038), Y(400)
HINGE = (Y(664), Z(237))


def lettering():
    from PIL import Image, ImageDraw, ImageFont
    k = 12
    x0, y0, x1, y1 = 380, 200, 760, 480
    LETTERING.clear()
    for side in ("left", "right"):
        im = Image.new("L", ((x1 - x0) * k, (y1 - y0) * k), 0)

        def t(x, y, s, h):
            f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", int(h * k))
            w = Image.new("L", (int(f.getlength(s)) + 8, int(h * k * 1.5)), 0)
            ImageDraw.Draw(w).text((w.width / 2, w.height / 2), s, font=f, fill=255, anchor="mm")
            if side == "left":                                   # read from the left the gun points the other way
                w = w.transpose(Image.FLIP_LEFT_RIGHT)
            im.paste(w, (int((x - x0) * k - w.width / 2), int((y - y0) * k - w.height / 2)))
        if side == "left":
            t(480, 304, "MACHINE GUN, 5.56MM, M249", 5.2)
            t(480, 311, "FN MFG INC  COLUMBIA SC", 4.4)
            t(480, 318, "041 873", 5.2)
        t(648, 398, "200 CARTRIDGES", 9)
        t(648, 411, "5.56MM", 9)
        t(648, 424, "4 BALL M855 / 1 TRACER M856", 4.6)
        t(648, 434, "LINKED M27", 7)
        p = np.asarray(im.transpose(Image.FLIP_TOP_BOTTOM), np.float32) / 255
        b = bpy.data.images.new("letters_" + side, im.width, im.height, is_data=True)
        b.pixels.foreach_set(np.stack([p, p, p, np.ones_like(p)], -1).ravel())
        b.pack()
        LETTERING[side] = (b, Y(x0), Y(x1), Z(y1), Z(y0))


def receiver(g):
    o = plate([q(346, 262), q(352, 242, 2), q(392, 236, 2), q(566, 236), q(566, 262), q(690, 262), q(690, 326, 2), q(580, 328), q(560, 330), q(366, 330, 4)], 0.0440, b=0.0016)
    g.add(o, "dark")
    for s in (1, -1):                                               # pressed rails along both sides
        g.add(box((0.0224 * s, Y(480), Z(266.5)), (0.0022, Y(566) - Y(395), 0.0030), 0.0006), "dark")
        g.add(box((0.0224 * s, Y(540), Z(287.5)), (0.0034, Y(688) - Y(395), 0.0068), 0.0012), "dark")
        g.add(plate([q(348, 246, 2), q(392, 243, 2), q(392, 290, 2), q(357, 290, 2)], 0.0034, 0.0228 * s, b=0.0011), "parked")
        for x, y, r in ((362, 273, 3.4), (380, 273, 3.4), (381, 318, 3.4), (395, 305, 4.2)):
            g.add(screw_head((0.0236 * s, Y(x), Z(y)), (s, 0, 0), r * MM, 0.0016), "parked")
    # lower: trigger housing
    g.add(plate([q(373, 326), q(376, 344, 4), q(413, 346, 3), q(426, 352, 2), q(578, 352, 2), q(580, 326)], 0.0300, b=0.0016), "parked")
    for s in (1, -1):
        for x, y, r in ((382, 338, 4.0), (473, 341, 5.2), (502, 346, 3.0), (557, 342, 5.4), (530, 344, 1.8)):
            g.add(screw_head((0.0146 * s, Y(x), Z(y)), (s, 0, 0), r * MM, 0.0018), "parked")
    g.add(rod((-0.0200, Y(489), Z(343)), (-0.0140, Y(489), Z(343)), 0.0040, seg=14, b_=0.0006), "parked")        # safety: pushed through, its red ring out
    g.add(rod((-0.0172, Y(489), Z(343)), (-0.0140, Y(489), Z(343)), 0.0043, seg=14), "red")
    # trigger, guard
    g.add(wire([(0, Y(502), Z(352)), (0, Y(503), Z(385)), (0, Y(508), Z(393)), (0, Y(528), Z(401)), (0, Y(552), Z(399)), (0, Y(572), Z(388)), (0, Y(574), Z(370)), (0, Y(570), Z(352))], 0.001, flat=(0.013, 0.0019), smooth=5), "parked")
    g.add(plate([q(514, 352), q(540, 352), q(529, 366, 6), q(531, 384, 8), q(539, 394, 0.5), q(534, 394, 0.5), q(520, 380, 8)], 0.0075, b=0.0012, rseg=4), "parked")
    # left: the well for rifle magazines, its flap shut
    g.add(plate([q(566, 294, 2), q(688, 290, 2), q(688, 322, 2), q(570, 328, 2)], 0.0120, -0.0270, b=0.0024), "dark")
    f = plate([q(574, 298, 2), q(660, 295, 2), q(660, 317, 2), q(577, 321, 2)], 0.0030, -0.0338, b=0.0009)
    g.add(f, "parked")
    g.add(rod((-0.0345, Y(585), Z(296)), (-0.0345, Y(664), Z(293)), 0.0020, seg=10), "parked")
    # right: port with its flap, the cocking handle in its slot
    g.add(plate([q(571, 303, 4), q(579, 294, 4), q(672, 292, 5), q(686, 305, 5), q(684, 318, 4), q(580, 318, 4)], 0.0030, 0.0236, b=0.0011, rseg=4), "parked")
    g.add(rod((0.0240, Y(576), Z(320.5)), (0.0240, Y(686), Z(320.5)), 0.0017, seg=8), "parked")
    hdl = plate([q(566, 255, 2), q(580, 255, 2), q(583, 267, 4), q(636, 269), q(676, 268, 3), q(676, 286, 3), q(638, 287, 2), q(632, 281), q(566, 281, 2)], 0.0052, 0.0262, b=0.0014)
    g.add(hdl, "parked", "Charge")
    g.add(lathe([(0, 0.0074), (0.004, 0.0078), (0.018, 0.0066), (0.0205, 0.0052)], (0.0272, Y(646), Z(277)), (1, 0, 0), 18), "parked", "Charge")
    # feed tray and what shows when the cover stands open
    g.add(plate([q(566, 262), q(566, 254, 1), q(664, 254, 1), q(664, 262)], 0.0560, b=0.0010), "parked")
    g.add(box((0, Y(612), Z(253.3)), (0.016, 0.060, 0.0012)), "bright")
    for s in (1, -1):
        g.add(box((0.0262 * s, Y(654), Z(247)), (0.0040, 0.0150, 0.0160), 0.001), "parked")
    g.add(rod((-0.0300, *HINGE), (0.0300, *HINGE), 0.0042, seg=16, b_=0.0008), "parked")
    # front of the receiver: the trunnion the barrel goes into
    g.add(plate([q(660, 240, 2), q(692, 244, 2), q(692, 300), q(660, 300)], 0.0400, b=0.003), "dark")
    g.add(plate([q(678, 240), q(681, 214, 1), q(684, 214, 1), q(692, 238)], 0.0120, b=0.001), "parked")          # barrel lock
    for x, lx in ((600, 0), (655, 0)):                               # the dovetail the box hangs from
        g.add(plate([q(x - 8, 326), q(x - 6, 336, 1), q(x + 4, 338, 1), q(x + 10, 326)], 0.0360, b=0.001), "parked")


def grip(g):
    sec = [((502, 350), (437, 350), 11.5), ((501, 358), (442, 357), 13.5), ((500, 378), (448, 372), 14.5), ((498, 392), (444, 386), 15.0), ((490, 418), (430, 412), 15.4), ((481, 444), (416, 438), 15.6),
           ((475, 460), (404, 456), 16.2), ((479, 474), (401, 462), 16.6), ((474, 481), (408, 466), 15.5)]
    rings = []
    for (fx, fy), (bx, by), w in sec:
        f, b = Vector((0, *q(fx, fy))), Vector((0, *q(bx, by)))
        rings.append(((f + b) / 2, (w * MM, 0, 0), (f - b) / 2))
    o = loft(rings, 20, 2.9)
    g.add(bevel(o, 0.0015, 1, 50), "plastic", sharp=45)
    for i in range(9):                                                 # the raised bars across it
        k = i / 8
        a, b = Vector((0, *q(498 - 15 * k, 401 + 50 * k))), Vector((0, *q(441 - 27 * k, 398 + 48 * k)))
        m = (a + b) / 2
        r = loft([(m + Vector((0, 0, -0.0011)), (0.0157 + 0.0007 * k, 0, 0), (a - b) * 0.505), (m + Vector((0, 0, 0.0011)), (0.0155 + 0.0007 * k, 0, 0), (a - b) * 0.503)], 20, 2.9)
        g.add(r, "plastic", sharp=45)


def cover(g):
    """Feed cover with the rear sight; swings up round its front hinge."""
    o = plate([q(366, 240, 1), q(368, 230, 3), q(386, 227, 3), q(560, 226, 1), q(570, 219, 1), q(606, 219, 1), q(618, 226, 1), q(650, 227, 2), q(662, 234, 2), q(662, 243, 1), q(570, 243, 1), q(566, 252, 1), q(394, 252, 1)], 0.0450, b=0.0022)
    g.add(o, "dark", "Cover")
    g.add(plate([q(566, 252, 1), q(566, 233, 1), q(656, 233, 1), q(656, 252, 1)], 0.0585, b=0.0026), "dark", "Cover")
    for x in (590, 606):
        g.add(box((0, Y(x), Z(218.6)), (0.0400, 0.0030, 0.0016), 0.0004), "dark", "Cover")
    for s in (1, -1):
        g.add(plate([q(394, 252, 1), q(394, 243, 2), q(455, 231, 3), q(476, 231, 3), q(494, 241, 3), q(516, 241, 3), q(534, 231, 3), q(548, 231, 3), q(564, 246, 2), q(552, 254, 1)], 0.0018, 0.0228 * s, b=0.0006), "parked", "Cover")
        for x in (468, 540):
            g.add(screw_head((0.0236 * s, Y(x), Z(238)), (s, 0, 0), 0.0028, 0.0012), "parked", "Cover")
        g.add(box((0.0235 * s, Y(376), Z(236)), (0.0060, 0.0140, 0.0070), 0.0016), "parked", "Cover")           # the two latches to squeeze
    # rear sight: base, protecting ears, disc with the hole, knobs on the left
    g.add(box((0, Y(412), Z(224.5)), (0.0300, Y(450) - Y(374), 0.0050), 0.0008), "parked", "Cover")
    for s in (1, -1):
        e = plate([q(374, 227), q(375, 210, 6), q(385, 194, 8), q(405, 194, 6), q(440, 205, 3), q(446, 212, 2), q(446, 227)], 0.0030, 0.0138 * s, rseg=5)
        cut(e, rod((0, Y(409), Z(211.5)), (0.05 * s, Y(409), Z(211.5)), 0.0080, seg=20))
        g.add(bevel(e, 0.0008), "parked", "Cover", sharp=40)
    d = lathe([(-0.0016, 0.0031), (-0.0016, 0.0068), (0.0014, 0.0064), (0.0014, 0.0042), (-0.0002, 0.0031)], (0, PEEP_Y, SIGHT), seg=32, ring=True)
    g.add(d, "parked", "Cover")
    g.add(box((0, PEEP_Y, SIGHT - 0.0098), (0.0120, 0.0026, 0.0070), 0.0006), "parked", "Cover")
    g.add(rod((-0.0130, PEEP_Y + 0.0065, SIGHT - 0.0100), (0.0130, PEEP_Y + 0.0065, SIGHT - 0.0100), 0.0022, seg=10), "parked", "Cover")
    for y, r in ((Y(385), 0.0062), (Y(430), 0.0068)):
        kn = lathe([(0, r), (0.0100, r * 1.05), (0.0112, r * 0.9)], (-0.0150, y, Z(215)), (-1, 0, 0), 28)
        cs = [rod((-0.0145, y + r * 1.09 * math.cos(a), Z(215) + r * 1.09 * math.sin(a)), (-0.0275, y + r * 1.09 * math.cos(a), Z(215) + r * 1.09 * math.sin(a)), 0.0007, seg=4) for a in [math.tau * i / 14 for i in range(14)]]
        cut(kn, join(*cs))
        g.add(kn, "parked", "Cover")
    # underside: the feed lever's channel
    g.add(box((0, Y(600), Z(253)), (0.0300, 0.0700, 0.0012), 0.0003), "bright", "Cover")
    g.add(wire([(0.004, Y(480), Z(254)), (0.006, Y(540), Z(254)), (-0.006, Y(600), Z(255.5)), (-0.012, Y(640), Z(255.5))], 0.0016, smooth=4), "parked", "Cover")
    g.mark("SightWide", 0, PEEP_Y, SIGHT)
    g.mark("CoverHinge", 0, *HINGE)


def front(g):
    g.add(lathe([(0, 0.0125), (Y(990) - Y(680), 0.0113), (Y(991) - Y(680), 0.0103), (Y(1003) - Y(680), 0.0103), (Y(1050) - Y(680), 0.0088), (Y(1236) - Y(680), 0.0076)], (0, Y(680), BORE), seg=24), "parked")
    # gas block: two rings and the web between them, bare light metal
    for (x0, x1, yy, r) in ((1003, 1048, 271, 0.0138), (1018, 1048, 306, 0.0128)):
        g.add(rod((0, Y(x0), Z(yy)), (0, Y(x1), Z(yy)), r, seg=24, b_=0.0014), "dark")
    g.add(box((0, Y(1032), Z(288)), (0.0160, Y(1046) - Y(1019), Z(276) - Z(302)), 0.0016), "dark")
    g.add(box((0, Y(1036), Z(253)), (0.0150, Y(1049) - Y(1023), 0.0070), 0.0012), "dark")
    for s in (1, -1):
        g.add(screw_head((0.0070 * s, Y(1033), Z(257)), (s, 0, 0), 0.0032, 0.0008), "parked")
    g.add(lathe([(0, 0.0165), (0.002, 0.0178), (0.0205, 0.0178), (0.0230, 0.0160), (0.0235, 0.0140), (0.0275, 0.0140), (0.0285, 0.0166), (0.0335, 0.0166), (0.0340, 0.0120), (0.0430, 0.0110)], (0, Y(974), Z(306)), seg=26), "parked")
    g.add(lathe([(0, 0.0100), (Y(1068) - Y(1048), 0.0100), (Y(1069) - Y(1048), 0.0155), (Y(1081) - Y(1048), 0.0165), (Y(1083) - Y(1048), 0.0120), (Y(1084) - Y(1048), 0.0045), (Y(1077) - Y(1048), 0.0040), (Y(1076) - Y(1048), 0)], (0, Y(1048), Z(306)), seg=24), "parked")     # regulator
    g.add(rod((0, Y(690), Z(306)), (0, Y(980), Z(306)), 0.0100, seg=18), "parked")
    # front sight: stem, hood, post
    st = plate([q(1023, 252), q(1023, 237, 2), q(1034, 220, 4), q(1034, 208), q(1050, 208), q(1051, 252)], 0.0105, b=0.0012)
    cut(st, rod((-0.02, Y(1036), Z(236)), (0.02, Y(1036), Z(236)), 0.0041, seg=18))
    g.add(st, "parked", sharp=40)
    R = 0.0082
    hood = lathe([(-0.0070, R), (-0.0070, R + 0.0026), (0.0070, R + 0.0026), (0.0070, R), (-0.0070, R)], (0, Y(1042), SIGHT + 0.0006), seg=32, ring=True)
    g.add(hood, "parked")
    g.add(rod((0, POST_Y, SIGHT - R), (0, POST_Y, SIGHT - 0.0035), 0.0021, seg=10), "parked")
    g.add(rod((0, POST_Y, SIGHT - 0.0040), (0, POST_Y, SIGHT), 0.0009, seg=8), "dark")
    # flash hider, flared
    o = lathe([(0, 0.0100), (0.0005, 0.0112), (Y(1262) - Y(1236), 0.0112), (Y(1265) - Y(1236), 0.0090), (Y(1268) - Y(1236), 0.0112), (Y(1271) - Y(1236), 0.0086), (Y(1290) - Y(1236), 0.0104), (Y(1308) - Y(1236), 0.0116), (Y(1308) - Y(1236), 0.0092), (Y(1274) - Y(1236), 0.0062), (Y(1262) - Y(1236), 0.0030), (Y(1260) - Y(1236), 0)], (0, Y(1236), BORE), seg=30)
    cs = []
    for i in range(5):
        c = plate([q(1276, 273), q(1276, 269), q(1298, 268.5), q(1298, 273.5)], 0.012, 0.0115, r=0.0014)
        move(c, 0, 0, -BORE)
        cs.append(move(turn(c, 72 * i - 90 + 36, "Y"), 0, 0, BORE))
    g.add(cut(o, *cs), "parked")
    # receiver's front end over the gas tube, bipod yoke
    for s in (1, -1):
        g.add(plate([q(905, 262, 2), q(950, 264, 8), q(962, 285, 4), q(975, 290, 2), q(975, 322, 2), q(905, 324, 2)], 0.0030, 0.0165 * s, b=0.0008), "dark")
        g.add(screw_head((0.0180 * s, Y(945), Z(275)), (s, 0, 0), 0.0054, 0.0024), "parked")
        g.add(screw_head((0.0180 * s, Y(950), Z(313)), (s, 0, 0), 0.0054, 0.0018), "parked")
    g.add(box((0, Y(935), Z(300)), (0.0330, Y(972) - Y(898), 0.0280), 0.002), "dark")
    # sling ring under it
    g.add(lathe([(-0.0022, 0.0105), (-0.0032, 0.0140), (-0.0020, 0.0165), (0.0020, 0.0165), (0.0032, 0.0140), (0.0022, 0.0105), (-0.0022, 0.0105)], (-0.0170, Y(905), Z(336)), (1, 0, 0), 26, ring=True), "rubber")
    g.add(box((-0.0120, Y(905), Z(322)), (0.0120, 0.0100, 0.0060), 0.001), "parked")
    # bipod folded back under the handguard
    g.add(plate([q(976, 318), q(976, 352, 4), q(998, 352, 4), q(1000, 318)], 0.0260, b=0.002), "parked")
    for s in (1, -1):
        g.add(rod((0.0090 * s, Y(986), Z(345)), (0.0200 * s, Y(986), Z(345)), 0.0052, seg=14, b_=0.0008), "parked")
        leg = wire([(0.0160 * s, Y(992), Z(345)), (0.0165 * s, Y(880), Z(343)), (0.0170 * s, Y(742), Z(352))], 0.004, smooth=3, flat=(0.0105, 0.0120))
        g.add(bevel(leg, 0.0012, 1, 50), "parked")
        g.add(box((0.0165 * s, Y(868), Z(343)), (0.0125, 0.0120, 0.0145), 0.0012), "parked")
        g.add(box((0.0170 * s, Y(737), Z(352.5)), (0.0190, 0.0050, 0.0230), 0.0015), "parked")
    g.mark("Muzzle", 0, Y(1308), BORE)


def handguard(g):
    o = plate([q(690, 266, 2), q(912, 264, 6), q(926, 280, 4), q(926, 308, 2), q(868, 310, 8), q(856, 322, 6), q(856, 357, 3), q(704, 357, 2), q(704, 345, 2), q(690, 342, 2)], 0.0560, rseg=4)
    cut(o, box((0, Y(800), Z(262)), (0.0290, 0.30, 0.0420)), box((0, Y(840), Z(350)), (0.0225, 0.30, 0.0240)))
    g.add(bevel(o, 0.0042, 2, 40), "plastic", "Guard", sharp=45)
    for s in (1, -1):
        g.add(plate([q(706, 272, 1), q(842, 271, 2), q(842, 290, 3), q(832, 300, 3), q(820, 318, 3), q(820, 332, 1), q(706, 332, 1)], 0.0014, 0.0284 * s, b=0.0005), "checker", "Guard")
        g.add(wire([(0.0275 * s, Y(922), Z(295)), (0.0285 * s, Y(880), Z(296)), (0.0285 * s, Y(852), Z(302)), (0.0285 * s, Y(842), Z(318)), (0.0275 * s, Y(842), Z(352))], 0.0042, smooth=5), "plastic", "Guard")
        g.add(rod((0.0265 * s, Y(767), Z(334)), (0.0284 * s, Y(767), Z(334)), 0.0036, seg=14), "void", "Guard")


def handle(g):
    """The carrying handle on the barrel, leaning over to the right out of the line of sight."""
    obs = [lathe([(0, 0.0160), (0.001, 0.0172), (0.0240, 0.0172), (0.0255, 0.0150)], (0, Y(700), BORE), seg=26),
           plate([q(704, 262), q(708, 238, 3), q(722, 238, 3), q(740, 252, 4), q(746, 262)], 0.0120, b=0.002),
           lathe([(0, 0.0085), (0.001, 0.0095), (0.016, 0.0095), (0.018, 0.0078), (0.030, 0.0078), (0.038, 0.0050)], (0, Y(697), Z(229)), seg=20),
           wire([(0, Y(740), Z(229)), (0, Y(786), Z(229)), (0, Y(802), Z(222)), (0, Y(808), Z(196)), (0, Y(806), Z(176))], 0.0046, seg=12, smooth=5)]
    a, b = Vector((0, Y(808), Z(178))), Vector((0, Y(694), Z(150)))
    L, w = (b - a).length, (b - a).normalized()
    pr = [(0, 0.0120), (0.002, 0.0140)]
    for i in range(4):
        pr += [(0.006 + i * (L - 0.012) / 4, 0.0142), (0.006 + (i + 0.5) * (L - 0.012) / 4, 0.0122)]
    gr = lathe(pr + [(L - 0.005, 0.0145), (L - 0.001, 0.0150), (L, 0.0135)], a, w, 20)
    for o in obs + [gr]:
        turn(o, 62, "Y", (0, 0, BORE))
    for o in obs:
        g.add(o, "parked")
    g.add(gr, "plastic")


def stock(g):
    top = plate([q(98, 247, 2), q(350, 246), q(350, 278), q(98, 273, 2)], 0.0240, b=0.0040, seg=2)
    g.add(top, "parked")
    g.add(plate([q(340, 248, 2), q(372, 244, 2), q(372, 330, 2), q(346, 318, 4)], 0.0420, b=0.0035, seg=2), "parked")
    g.add(wire([(0, Y(262), Z(270)), (0, Y(236), Z(286)), (0, Y(206), Z(326)), (0, Y(182), Z(356)), (0, Y(100), Z(361))], 0.001, smooth=3, flat=(0.0200, 0.0100)), "parked")
    g.add(plate([q(92, 236, 3), q(106, 234, 2), q(110, 246), q(108, 372, 2), q(100, 378, 3), q(88, 372, 3), q(86, 250, 3)], 0.0360, b=0.0030, seg=2), "parked")
    g.add(box((0, Y(86), Z(306)), (0.0340, 0.0060, 0.110), 0.002), "rubber")


BELT = 591                                                            # the backs of its rounds


def link_(g, part, at, a):
    """One black M27 link round a case."""
    o = lathe([(0, 0.0052), (0, 0.0057), (0.0180, 0.0057), (0.0180, 0.0052), (0, 0.0052)], at, seg=12, ring=True)
    g.add(o, "dark", part)


def ammo(g):
    """The box under the gun and the belt that climbs from it into the left side of the feed tray."""
    x0, x1, y0, y1 = 580, 708, 344, 490
    mouth = lambda: box((-0.0395, Y(627), Z(364)), (0.0165, Y(672) - Y(582 + 2), Z(326) - Z(402)), 0)       # the belt comes up through it
    b = plate([q(x0, y0, 3), q(x1 - 8, y0, 3), q(x1, y0 + 12, 4), q(x1, y1 - 4, 8), q(x1 - 8, y1, 6), q(x0 + 6, y1, 6), q(x0, y1 - 6, 6)], 0.0780, -0.0120, b=0.0050, seg=2)
    cut(b, mouth())
    g.add(b, "od", "Mag", sharp=45)
    for s in (1, -1):
        for x in (600, 696):                            # moulded ribs
            g.add(box((-0.0120 + 0.0392 * s, Y(x), Z(417)), (0.0024, 0.0050, Z(354) - Z(482)), 0.0009), "od", "Mag")
        for y in (362, 474):
            g.add(box((-0.0120 + 0.0392 * s, Y(648), Z(y)), (0.0024, Y(694) - Y(602), 0.0050), 0.0009), "od", "Mag")
    lid = plate([q(x0 - 1, y0 + 8, 2), q(x0 - 1, y0 - 3, 2), q(x1 - 8, y0 - 3, 2), q(x1 - 4, y0 + 8, 2)], 0.0840, -0.0120, b=0.0020)
    cut(lid, mouth())
    g.add(lid, "od", "Mag")
    g.add(box((0.0030, Y(630), Z(340)), (0.0300, 0.0600, 0.0060), 0.001), "od", "Mag")
    g.add(box((-0.0395, Y(627), Z(376)), (0.0160, Y(671) - Y(585), 0.0010)), "void", "Mag")            # the dark inside
    # the belt: up out of the mouth of the box, along the left side, over into the tray; all of a round lies within the mouth
    pts = [(-0.0395, Z(366)), (-0.0395, Z(354)), (-0.0398, Z(342)), (-0.0415, Z(330)), (-0.0438, Z(318)), (-0.0455, Z(306)), (-0.0458, Z(294)), (-0.0445, Z(282)), (-0.0415, Z(270)), (-0.0360, Z(260)), (-0.0275, Z(252.5)), (-0.0165, Z(249.5)), (-0.0055, Z(249.0))]
    for i, (x, z) in enumerate(pts):
        m16.cartridge(g, "Belt", (x, Y(BELT), z), tip="orangetip" if i == 5 else "greentip")
        link_(g, "Belt", (x, Y(BELT) + 0.0120, z), 0)
        if i:
            px, pz = pts[i - 1]
            c = box(((x + px) / 2, Y(BELT) + 0.0210, (z + pz) / 2), (0.0055, 0.0080, 0.0012), 0)
            g.add(turn(c, math.degrees(math.atan2(-(z - pz), x - px)), "Y", ((x + px) / 2, 0, (z + pz) / 2)), "dark", "Belt")


def m249():
    lettering()
    g = Gun("VM_M249")
    receiver(g)
    grip(g)
    cover(g)
    front(g)
    handguard(g)
    handle(g)
    stock(g)
    ammo(g)
    g.mark("Ejection", 0.026, Y(630), Z(305))
    return g
