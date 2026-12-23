"""The Mi-17's paint: tan and green over a pale belly, the sheet's panel lines, its instrument
panels (drawing details X, XI, XII and I-IX, 1:1)."""
import bpy
import numpy as np

import mil_lib as K
import mi17_hull as H
import paint as P

SKINS = {}          # object name prefix -> region name


def layout(a):
    a.sw_box, a.sw_at = (1600, 2032), [1600, 2020]
    a.region("hull", 0, 0, 1850, 735, 0, 0)
    a.region("boom", 0, 740, 1905, 300, 6.88, 0)
    a.region("cowl", 0, 1045, 945, 330, 2.68, 0)
    a.region("tank", 950, 1045, 595, 250, 3.83, 0)
    a.region("stab", 1550, 1045, 345, 155, -.02, 15.1)
    a.region("fin", 1550, 1205, 345, 300, 16.40, 1.08)


def panels(a):
    """Instrument panels, measured on the sheet (559 px/m in the crop they were read from)."""
    y = 1380
    out = {}
    q = 1 / 559.0

    def dials(p, x0, yb, lst):
        for cx, cy, r, *rest in lst:
            kw = rest[0] if rest else {}
            p.dial((cx - x0) * q, (yb - cy) * q, r * q * .92, **kw)
    # X: the commander's panel (port)
    p = P.Panel(a, "pX", .519, .409, 4, y + 4, 900)
    dials(p, 400, 1410, [(482, 1232, 22, {"needle": 200}), (534, 1238, 21, {"needle": 310, "arc": (-150, 150)}), (586, 1216, 22, {"needle": 20, "needles": 2}), (645, 1223, 26, {"needle": 90}),
                         (466, 1285, 20, {"needle": 240}), (513, 1297, 22, {"needle": 330, "needles": 2}), (588, 1297, 38, {"kind": "att"}), (656, 1298, 21, {"needle": 270}), (427, 1300, 17, {}),
                         (466, 1337, 20, {"needle": 120}), (513, 1352, 22, {"needle": 45, "needles": 2}), (587, 1371, 20, {"needle": 0}), (655, 1372, 22, {"needle": 160, "needles": 2})])
    p.plate((429 - 400) * q, (1410 - 1339) * q, .055, .058, (60, 62, 60))
    p.lamps((450 - 400) * q, (1410 - 1387) * q, .13, .046, 6, 3)
    p.lamps((520 - 400) * q, (1410 - 1388) * q, .088, .034, 4, 2)
    p.rim(); p.finish()
    # XII: the co-pilot's
    p = P.Panel(a, "pXII", .522, .411, 480, y + 4, 900)
    dials(p, 848, 1405, [(879, 1212, 21, {"needle": 300, "arc": (-150, 150)}), (951, 1210, 22, {"needle": 20, "needles": 2}), (1001, 1214, 22, {"needle": 210}), (1048, 1213, 21, {"needle": 80}),
                         (878, 1271, 21, {"needle": 330, "needles": 2}), (956, 1288, 40, {"kind": "att"}), (1031, 1286, 21, {"needle": 270}), (1078, 1264, 21, {"needle": 100}),
                         (1105, 1320, 21, {"needle": 60}), (878, 1329, 21, {"needle": 180, "needles": 2}), (882, 1372, 18, {"needle": 140}), (925, 1367, 21, {"needle": 10}), (981, 1366, 28, {"needle": 45, "needles": 2}), (1112, 1370, 17, {})])
    p.plate((1047 - 848) * q, (1405 - 1355) * q, .118, .118, (205, 208, 205))
    p.lamps((1047 - 848) * q, (1405 - 1355) * q, .09, .09, 3, 6)
    p.rim(); p.finish()
    # XI: the centre pedestal
    p = P.Panel(a, "pXI", .24, .25, 956, y + 4, 900)
    for i in range(4):
        p.dial(.034 + i * .057, .205, .021, needle=60 * i)
    p.lamps(.10, .172, .08, .022, 5, 1)
    p.plate(.075, .125, .12, .05)
    p.switches(.03, .12, .125, 5)
    p.plate(.075, .075, .125, .036)
    p.switches(.03, .12, .072, 6)
    p.plate(.205, .08, .045, .12)
    for i in range(3):
        p.switches(.192, .218, .045 + i * .034, 2)
    p.plate(.158, .09, .035, .11, (150, 34, 26))
    p.rim(); p.finish()
    # V, VI, VII: the overhead electrical and radio consoles in one strip
    w = 1.34
    p = P.Panel(a, "pOver", w, .30, 4, y + 380, 640)
    for i, cx in enumerate((.21, .67, 1.13)):
        p.plate(cx, .15, .40, .28, (74, 128, 128), (30, 50, 50))
    for u, v, pw, ph in ((.16, .22, .20, .09), (.16, .085, .12, .09), (.55, .20, .20, .10), (.52, .075, .15, .10), (.74, .22, .15, .09), (.75, .08, .20, .09), (.88, .14, .11, .23),
                         (1.05, .21, .20, .12), (1.24, .21, .14, .12), (1.04, .075, .12, .09), (1.25, .085, .13, .07)):
        p.plate(u, v, pw, ph)
    for u, v in ((.13, .085), (.76, .23), (1.02, .20), (1.10, .20), (1.17, .085), (.52, .11), (.57, .11), (.84, .245), (.92, .245)):
        p.dial(u, v, .024, needle=(u * 900) % 360, big=6)
    for i in range(4):
        for j in range(2):
            p.knob(.475 + i * .046, .175 + j * .045, .013)
    p.switches(.08, .24, .235, 6); p.switches(.47, .57, .05, 5, cap=True); p.switches(.68, .82, .10, 6); p.switches(.84, .92, .15, 3, cap=True); p.switches(.84, .92, .075, 4)
    p.switches(1.19, 1.29, .18, 4); p.switches(1.20, 1.30, .08, 4); p.switches(1.0, 1.08, .06, 4); p.knob(1.24, .235, .016); p.knob(.80, .06, .013)
    p.lamps(.30, .06, .12, .05, 4, 3)
    p.rim(); p.finish()
    # II: the circuit breaker boards, side by side above it
    p = P.Panel(a, "pBrk", .92, .28, 870, y + 380, 640, (30, 32, 32))
    for r in range(3):
        p.switches(.03, .44, .235 - r * .085, 20)
        p.switches(.48, .89, .235 - r * .085, 20)
        for c in (.235, .685):
            p.label(c, .195 - r * .085, .40)
    p.rim(); p.finish()
    # III / IX: the sloping side consoles
    p = P.Panel(a, "pSide", .74, .27, 1552, 1515, 640)
    p.plate(.12, .20, .15, .09); p.plate(.15, .09, .24, .08); p.plate(.55, .17, .11, .12); p.plate(.64, .20, .09, .08); p.plate(.55, .05, .13, .06)
    for u, v in ((.085, .20), (.15, .20), (.385, .21), (.34, .12), (.41, .12), (.55, .19), (.64, .20)):
        p.dial(u, v, .026, needle=(u * 700) % 360, big=8)
    for i in range(5):
        p.knob(.055 + i * .046, .095, .013)
    p.lamps(.27, .21, .12, .05, 4, 2); p.switches(.33, .43, .055, 4); p.switches(.50, .60, .05, 3)
    p.rim(); p.finish()
    # cabin: quilted soundproofing and the ribbed floor, small tiles
    p = P.Panel(a, "quilt", .6, .6, 1200, 1384, 230, (104, 112, 98))
    k = p.k
    for i in range(5):
        for j in range(5):
            b = p._box(.06 + i * .12, .06 + j * .12, .116, .116)
            p.d.rounded_rectangle(b, .02 * k, fill=(112, 121, 106), outline=(82, 90, 78), width=3)
            p.d.ellipse((b[0] - 5, b[1] - 5, b[0] + 5, b[1] + 5), fill=(70, 76, 66))
    p.finish()
    p = P.Panel(a, "floor", .6, .6, 1350, 1384, 230, (58, 60, 54))
    for i in range(30):
        b = p._box(.01 + i * .02, .3, .009, .6)
        p.d.rectangle(b, fill=(74, 76, 68))
    p.finish()


def skin_paint(a):
    camo = P.Camo((158, 141, 98), (78, 88, 50), (122, 142, 152), 19, 1.6, .50) if H.MT else P.Camo((150, 128, 92), (70, 78, 48), (112, 126, 130), 7, 1.7, .49)
    # --- pod ---
    c = P.Canvas(a, "hull", H.POD)
    V = c.h - np.arange(c.h)
    v = np.repeat((V / c.ppm)[:, None], c.w, 1)
    c.rgb = camo.paint(c.X, c.Y, c.Y + 1.02)
    for x in (.86,):
        c.ring(x, 110, 0)
    for x in (1.18, 2.19, 3.24, 4.99, 7.52):
        c.ring(x)
    for x in np.arange(3.6, 7.5, .35):
        c.rivets((x, -1.0), (x, .85), step=.045, off=.004, k=75)
    for y in (.36, -.46):
        c.line((2.19, y), (7.5, y), k=135, rivets=.05)
    c.line((2.19, .85), (9.6, .74), k=150, rivets=.05)
    c.line((1.18, .72), (2.19, .82), k=120)
    # sliding door rails' dirt, the door's own edge
    c.line((2.30, .385), (3.97, .385), k=200, w=2)
    c.line((2.30, -1.10), (3.97, -1.10), k=200, w=2)
    c.poly([(2.36, -1.05), (3.085, -1.05), (3.085, .325), (2.36, .325)], r=.07, k=90, rivets=.05)
    # nose: glazing frames, armour plate, hatches behind the pilot (side view)
    c.poly([(1.86, -.28), (2.17, -.28), (2.17, -.56), (1.86, -.56)], r=.05)
    c.poly([(1.86, -.60), (2.17, -.60), (2.17, -.88), (1.86, -.88)], r=.05)
    c.poly([(1.91, -.97), (2.17, -.97), (2.17, -1.03), (1.91, -1.03)], k=190)
    c.disc(1.51, -.60, .075); c.disc(1.75, -.77, .10); c.disc(1.54, -.965, .07)
    for x, y in ((.80, -.52), (1.25, -.50), (1.66, -.52), (.80, -.87), (1.25, -.88), (1.66, -.87)):
        c.disc(x, y, .016, k=220)
    # black round the windscreen, against glare
    c.poly([(1.22, -1.04), (1.62, -1.10), (1.62, -1.15), (1.22, -1.12)], k=120)
    # cabin sides: service hatches
    for x, y, w, h in ((3.86, -.43, .15, .11), (3.99, -.43, .08, .10), (3.53, -.94, .15, .13), (4.71, .62, .13, .09), (7.34, -.15, .22, .12), (7.32, -.43, .32, .14), (5.60, -.05, .18, .22), (7.43, -1.05, .12, .10)):
        c.poly([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], r=.03)
    c.disc(6.55, .29, .055); c.disc(4.88, -.33, .055)
    # tail: frames, a louvre, the ramp's edge
    for x in (8.27, 9.12):
        c.line((x, -.9), (x, .84), k=120, rivets=.06)
    c.poly([(8.89, .17), (9.25, .17), (9.25, .33), (8.89, .33)], k=130, fill=(52, 56, 44))
    for i in range(8):
        c.line((8.93 + i * .04, .19), (8.93 + i * .04, .31), k=220)
    # belly seams
    for q in (.62, 1.05):
        c.seam_v(q, 2.2, 7.5)
    c.seam_v(.02, 1.0, 9.9, k=150)
    # grime: boots at the door sill, exhaust on the shoulder, dust low down
    c.smoke(5.1, .88, 4.5, .22, .5)
    dust = np.clip((-.75 - c.Y) / .5, 0, 1)[..., None] * .22
    c.rgb = c.rgb * (1 - dust) + np.array([140, 122, 94], np.float32) * dust
    rear = np.interp(c.Y, (-.45, .42), (.93, 1.235))
    mask = np.clip(np.minimum.reduce([(rear - c.X), (c.Y + .425), (.575 - .27 * np.clip(c.X - .4, 0, 2) - c.Y)]) * 90 + .5, 0, 1)[..., None]
    mask = mask * (0 if H.MT else 1)
    c.rgb = c.rgb * (1 - mask) + np.array([27, 28, 30], np.float32) * mask
    c.finish(1)
    # --- boom ---
    c = P.Canvas(a, "boom", H.BOOM)
    c.rgb = camo.paint(c.X, c.Y, c.Y - .80)
    for x in (7.95, 9.50, 10.90, 11.35, 12.85, 13.95, 15.1, 16.36):
        c.ring(x)
    for x in np.arange(8.3, 16.3, .5):
        c.ring(x, 45, .06)
    c.line((8.0, .98), (16.3, 1.12), k=120, rivets=.06)
    c.line((8.0, 1.30), (16.3, 1.30), k=90, rivets=.06)
    c.poly([(14.35, 1.02), (14.75, .98), (15.25, 1.18), (14.75, 1.36), (14.35, 1.33), (14.15, 1.18)], k=130, rivets=.05)
    for x in (9.8, 10.4, 12.3, 13.4, 14.6):
        c.poly([(x - .08, 1.36), (x + .08, 1.36), (x + .08, 1.45), (x - .08, 1.45)], r=.02)
    c.smoke(7.9, 1.25, 7.5, .36, .62)
    c.finish(2)
    # --- engine cowls and gearbox housing ---
    r = a.regions["cowl"]
    for nm, loft, x0, x1 in (("cowl", H.ENGINE, 2.68, 3.97), ("cowl2", H.HOUSING, 3.97, 7.93)):
        o = int((x0 - 2.68) * a.ppm)
        a.region(nm + "_p", r["x"] + o, r["y"], int((x1 - x0) * a.ppm), r["h"], x0, 0)
        c = P.Canvas(a, nm + "_p", loft)
        c.rgb = camo.paint(c.X, c.Y, None)
        if loft is H.ENGINE:
            c.line((2.75, 1.36), (3.97, 1.36), k=150, rivets=.05)
            c.line((2.75, .95), (3.97, .95), k=150, rivets=.05)
            c.ring(3.40, 90); c.ring(3.96, 170)
            for x in (3.1, 3.7):
                c.poly([(x - .07, 1.45), (x + .07, 1.45), (x + .07, 1.52), (x - .07, 1.52)], r=.02)
        else:
            c.ring(4.71, 100); c.ring(5.13); c.ring(6.27); c.ring(6.33, 120); c.ring(6.86)
            c.line((4.0, 1.81), (6.27, 1.81), k=160, rivets=.05)
            c.line((4.0, .95), (6.3, .95), k=140, rivets=.05)
            c.disc(5.98, 1.53, .11)
            c.poly(K.disc_poly(5.65, 1.33, .36, 24, .16), k=140, rivets=.06)
            # louvred panel, fairing line down to the deck
            c.poly([(6.63, 1.60), (6.82, 1.60), (6.82, 1.92), (6.63, 1.92)], k=170, fill=(40, 42, 34))
            for i in range(7):
                c.line((6.65, 1.63 + i * .042), (6.80, 1.63 + i * .042), k=230, w=2)
            c.line((6.28, .90), (7.10, 1.36), (7.80, 1.56), k=190, w=2)
            c.poly([(6.40, 1.32), (6.84, 1.32), (6.84, 1.96), (6.40, 1.96)], k=130, rivets=.05)
            c.smoke(4.7 if H.MT else 4.95, 1.34, 3.3, .22, .85, power=.8)
        c.finish(3 if loft is H.ENGINE else 4)
    # --- tanks, fin, stabiliser: flat projections ---
    class Flat:
        """A 'loft' whose girth is a straight run of v, for tanks and surfaces."""
        def __init__(self, x0, x1, y0, y1):
            self.x0, self.x1, self.y0, self.y1 = x0, x1, y0, y1
        def side(self, x, n):
            return [(self.y0 + (self.y1 - self.y0) * i / n, .5) for i in range(n + 1)]
        def half(self, x, y):
            return .5
    c = P.Canvas(a, "tank", Flat(3.83, 7.13, 0, 1.38))
    c.rgb = camo.paint(c.X, c.Y - 1.3, c.Y - .28)
    for x in (4.42, 5.3, 5.93, 6.62):
        c.ring(x, 120)
    c.line((3.9, .69), (7.05, .69), k=100, rivets=.06)
    c.disc(4.15, 1.05, .07)
    c.finish(5)
    c = P.Canvas(a, "stab", Flat(-.02, 1.90, 15.1, 15.96))
    c.rgb = camo.paint(c.X * .6 + 14, c.Y - 14.4, None)
    c.line((0, 15.42), (1.9, 15.42), k=130, rivets=.05)
    for x in np.arange(.2, 1.8, .22):
        c.line((x, 15.42), (x, 15.93), k=80)
    c.finish(6)
    c = P.Canvas(a, "fin", Flat(16.38, 18.32, 1.08, 2.76))
    c.rgb = camo.paint(c.X, c.Y, None)
    c.line((16.95, 1.75), (17.7, 1.60), k=130, rivets=.05); c.line((17.45, 2.24), (17.98, 2.10), k=130, rivets=.05)
    c.line((17.05, 1.2), (17.93, 2.5), k=110, rivets=.05); c.line((16.6, 1.24), (17.9, 2.52), k=90)
    c.finish(7)


def unwrap_all(a, b):
    tabs = {"hull": K.girth_table(H.POD), "boom": K.girth_table(H.BOOM), "eng": K.girth_table(H.ENGINE), "hous": K.girth_table(H.HOUSING)}

    def on(tab, region):
        def fn(v):
            x, y, s = H.F.inv(v)
            return a.uv(region, x, K.girth(tabs[tab], x, y, s))
        return fn

    def tank(v):
        x, y, s = H.F.inv(v)
        import math
        ang = math.atan2(y + .815, max(abs(s) - 1.33, -.02) if abs(s) > 1.2 else .02)
        if abs(s) < 1.2:
            return a.uv("tank", x, .02 if y < -.815 else 1.36)
        return a.uv("tank", x, .69 + ang / (math.pi / 2) * .60)
    fns = {"Mi17_Hull": on("hull", "hull"), "Mi17_CabinDoor": on("hull", "hull"), "Mi17_Ramp": on("hull", "hull"), "Mi17_RearDoor": on("hull", "hull"), "Mi17_Boom": on("boom", "boom"),
           "Mi17_EngineCowl": on("eng", "cowl"), "Mi17_Housing": on("hous", "cowl"), "Mi17_Tank": tank,
           "Mi17_Stab": lambda v: a.uv("stab", abs(v[0]), H.F.inv(v)[0]), "Mi17_Fin": lambda v: a.uv("fin", *H.F.inv(v)[:2])}
    for obs in b.nodes.values():
        for o in obs:
            for k, f in fns.items():
                if o.name.startswith(k):
                    K.unwrap(o, f)
