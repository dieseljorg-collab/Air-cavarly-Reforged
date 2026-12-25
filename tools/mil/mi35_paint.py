"""The Mi-35M's paint: dark olive all over as on 2302, the sheet's panel lines and rivets,
stencils, wear, and its instrument panels."""
import numpy as np

import mi35_hull as H
import mil_lib as K
import paint as P

OLIVE, OLIVE2 = (72, 73, 52), (62, 64, 46)
CAMO = (OLIVE, OLIVE2, OLIVE, 19, 2.6, .5)
BELLY = None                 # (x, y) -> metres above the edge of the belly's colour; None: one colour all over
STAR = None                  # red stars: (x, y, radius) on the tail boom


class Flat:
    """A 'loft' whose girth is a straight run of v, for wings and fins."""
    def __init__(self, x0, x1, y0, y1):
        self.x0, self.x1, self.y0, self.y1 = x0, x1, y0, y1

    def side(self, x, n):
        return [(self.y0 + (self.y1 - self.y0) * i / n, .5) for i in range(n + 1)]

    def half(self, x, y):
        return .5


def layout(a):
    a.sw_box, a.sw_at = (1560, 2040), [1560, 2020]
    a.region("hull", 0, 0, 1556, 590, -.01, 0)
    a.region("tail", 0, 595, 1320, 500, 8.60, 0)
    a.region("fin", 1560, 0, 465, 350, 14.25, 1.38, 150)
    a.region("stab", 1560, 355, 245, 125, 0, 14.45, 150)
    a.region("wing", 1560, 485, 270, 250, .68, 6.05, 150)
    a.region("canopyg", 1325, 740, 310, 270, .12, 0, 200)
    a.region("canopyp", 1640, 740, 340, 290, 1.42, 0, 200)
    a.region("cowl", 0, 1100, 1066, 330, 2.94, 0)


def panels(a):
    """The pilot's two displays with standby dials between, his consoles; the gunner's panel."""
    y = 1440
    p = P.Panel(a, "pPil", .80, .37, 4, y, 760)
    for u, v, r, kw in ((.40, .305, .036, {"kind": "att"}), (.345, .215, .030, {"needle": 300, "arc": (-150, 150)}), (.455, .215, .030, {"needle": 20, "needles": 2}),
                        (.345, .135, .030, {"needle": 90}), (.455, .135, .030, {"needle": 200})):
        p.dial(u, v, r, **kw)
    for i in range(6):
        p.dial(.055 + i * .062 + (.32 if i > 2 else 0), .045, .024, needle=i * 60, big=8)
    p.lamps(.40, .05, .22, .05, 7, 3)
    p.plate(.165, .22, .27, .25); p.plate(.635, .22, .27, .25)
    p.switches(.04, .29, .355, 8, lab=False); p.switches(.51, .76, .355, 8, lab=False)
    p.rim(); p.finish()
    p = P.Panel(a, "pGun", .62, .24, 620, y, 760)
    for i, (u, kw) in enumerate(((.06, {"needle": 310, "arc": (-150, 150)}), (.14, {"kind": "att"}), (.48, {"needle": 45, "needles": 2}), (.56, {"needle": 120}))):
        p.dial(u, .165, .033, **kw)
    p.plate(.10, .06, .17, .07); p.switches(.035, .165, .06, 6); p.plate(.52, .06, .17, .07); p.switches(.455, .585, .06, 6, cap=True)
    p.lamps(.31, .20, .16, .05, 6, 2)
    p.rim(); p.finish()
    p = P.Panel(a, "pCon", .80, .16, 4, y + 290, 760)
    for u, w in ((.09, .15), (.26, .16), (.44, .16), (.62, .16), (.755, .07)):
        p.plate(u, .08, w, .14)
    p.switches(.03, .15, .11, 5); p.switches(.03, .15, .05, 5); p.knob(.21, .10, .014); p.knob(.26, .10, .014); p.knob(.31, .10, .014); p.lamps(.26, .045, .13, .03, 5, 1)
    p.dial(.40, .08, .028, needle=70, big=8); p.dial(.475, .08, .028, needle=210, big=8); p.switches(.56, .68, .115, 5, cap=True); p.switches(.56, .68, .055, 5); p.knob(.755, .105, .018); p.knob(.755, .05, .014)
    p.rim(); p.finish()
    p = P.Panel(a, "quilt", .6, .6, 1100, y, 230, (92, 106, 100))
    k = p.k
    for i in range(5):
        for j in range(5):
            b = p._box(.06 + i * .12, .06 + j * .12, .116, .116)
            p.d.rounded_rectangle(b, .02 * k, fill=(100, 116, 109), outline=(74, 86, 80), width=3)
            p.d.ellipse((b[0] - 5, b[1] - 5, b[0] + 5, b[1] + 5), fill=(64, 72, 66))
    p.finish()
    p = P.Panel(a, "floor", .6, .6, 1245, y, 230, (54, 60, 58))
    for i in range(30):
        p.d.rectangle(p._box(.01 + i * .02, .3, .009, .6), fill=(70, 77, 74))
    p.finish()


def rect(c, x, y, w, h, r=.02, **k):
    c.poly([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], r=r, **k)


def stencils(c, items):
    """Rows of tiny white or yellow stencil lettering: from a hand's width away, as the eye takes it in."""
    rng = np.random.default_rng(4)
    for x, y, n, rows, col in items:
        for j in range(rows):
            u = x
            for _ in range(n):
                w = float(rng.uniform(.006, .016))
                rect(c, u + w / 2, y - j * .026, w, .008, 0, k=0, fill=col)
                u += w + .007


def star(c, x, y, r):
    """The Soviet red star, white and red edged."""
    for k, col in ((1.30, (150, 24, 20)), (1.18, (205, 205, 196)), (1.0, (150, 24, 20))):
        pts = []
        for i in range(10):
            q = r * k * (1 if i % 2 == 0 else .382)
            t = np.pi / 2 + i * np.pi / 5
            pts.append((x + q * np.cos(t), y + q * np.sin(t)))
        c.poly(pts, k=0, fill=col)


def skin_paint(a):
    camo = P.Camo(*CAMO)
    under = lambda c: BELLY(c.X, c.Y) if BELLY else None          # noqa: E731
    WHITE, YEL = (140, 141, 124), (196, 158, 40)
    # --- hull ---
    c = P.Canvas(a, "hull", H.BODY)
    c.rgb = camo.paint(c.X, c.Y, under(c))
    for x in (.62, 1.44, 2.02, 3.10, 3.80, 5.23, 6.44, 7.0, 7.66, 8.60):
        c.ring(x)
    for x in np.arange(1.7, 8.4, .34):
        c.rivets((x, -.42), (x, 1.2 if x < 6.6 else 1.8), step=.045, off=.004, k=70)
    c.line((.03, 0), (8.6, 0), k=170, rivets=.045)
    c.line((3.1, 1.21), (6.6, 1.21), k=140, rivets=.045); c.line((6.44, .55), (8.6, .62), k=120, rivets=.05); c.line((6.44, 1.25), (8.6, 1.30), k=120, rivets=.05)
    c.line((1.44, .30), (3.8, .42), k=110, rivets=.05)
    # access hatches, ammunition bay, avionics doors, skirt panels
    for x, y, w, h in ((1.02, .12, .30, .16), (2.55, .22, .46, .30), (3.42, .78, .38, .46), (3.42, .22, .38, .34), (5.9, .30, .46, .34), (5.72, 1.06, .30, .12), (7.25, .92, .32, .38), (7.95, .55, .40, .28), (8.2, 1.55, .36, .26), (7.3, 1.62, .4, .26),
                       (1.20, -.20, .34, .16), (2.95, -.20, .32, .18), (3.5, -.20, .32, .18), (6.05, -.20, .26, .16), (6.9, -.24, .22, .14)):
        rect(c, x, y, w, h, .025, rivets=.06)
    for x, y in ((1.7, .10), (2.1, .55), (3.42, 1.10), (5.36, .86), (5.36, .22), (6.6, .95), (8.35, .95)):
        c.disc(x, y, .042)
    # the pilot's door (starboard) and the gunner's hatch sill, black walkway
    rect(c, 2.53, .72, .74, .60, .08, k=210)
    # louvres of the avionics cooling and the generator bay
    for x0, y0, w, h in ((3.0, .62, .10, .22), (7.52, 1.36, .24, .16)):
        rect(c, x0, y0, w, h, .01, fill=(40, 42, 32))
        for i in range(5):
            c.line((x0 - w * .42, y0 - h * .38 + i * h * .19), (x0 + w * .42, y0 - h * .38 + i * h * .19), k=230)
    for q in (.42, .80):
        c.seam_v(q, .6, 6.4)
    c.seam_v(.02, .3, 8.5, k=150)
    stencils(c, [(1.10, .24, 7, 2, WHITE), (2.12, .30, 9, 3, WHITE), (3.30, .52, 10, 4, WHITE), (3.90, -.06, 12, 1, YEL), (5.45, .45, 8, 2, WHITE), (5.90, .60, 7, 2, YEL), (6.62, .72, 9, 3, WHITE), (7.8, .80, 8, 2, WHITE), (.72, .06, 6, 1, WHITE), (2.75, -.10, 9, 1, WHITE)])
    # the laser warning triangle behind the nose
    c.poly([(1.40, .10), (1.56, .10), (1.48, .235)], k=230, fill=YEL)
    c.poly([(1.47, .125), (1.49, .125), (1.487, .19), (1.473, .19)], k=0, fill=(20, 20, 18))
    dust = np.clip((-.12 - c.Y) / .4, 0, 1)[..., None] * .20
    c.rgb = c.rgb * (1 - dust) + np.array([136, 122, 96], np.float32) * dust
    c.smoke(5.9, 1.30, 3.0, .22, .35)
    c.finish(21, .12)
    # --- tail ---
    c = P.Canvas(a, "tail", H.BODY)
    c.rgb = camo.paint(c.X, c.Y, under(c))
    for x in (8.64, 9.59, 11.0, 12.4, 13.9, 14.8, 15.5):
        c.ring(x)
    for x in np.arange(9.9, 15.4, .47):
        c.ring(x, 48, .06)
    for v in (.35, .75, 1.10):
        c.seam_v(v, 9.0, 14.4, k=90)
    for x, y, w, h in ((9.1, 1.2, .3, .24), (10.2, 1.5, .22, .16), (11.9, 1.5, .24, .16), (13.2, 1.62, .2, .12), (14.6, 1.62, .5, .16)):
        rect(c, x, y, w, h, .03, rivets=.06)
    # danger band ahead of the tail rotor
    m = np.clip(np.minimum(c.X - 14.02, 14.20 - c.X) * 90 + .5, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - m) + np.array([150, 34, 26], np.float32) * m
    stencils(c, [(9.3, 1.62, 9, 2, WHITE), (12.6, 1.55, 8, 2, WHITE), (10.9, 1.25, 7, 1, YEL), (13.7, 1.72, 10, 1, WHITE)])
    if STAR:
        star(c, *STAR)
    c.smoke(8.0, 1.75, 6.5, .30, .50)
    c.finish(22, .12)
    # --- cowlings ---
    r = a.regions["cowl"]
    for nm, loft, x0, x1 in (("cowl1", H.ENGINE, 2.94, 4.19), ("cowl2", H.HOUSING, 4.19, 8.86)):
        o = int(round((x0 - 2.94) * a.ppm))
        a.region(nm, r["x"] + o, r["y"], int((x1 - x0) * a.ppm), r["h"], x0, 0)
        c = P.Canvas(a, nm, loft)
        c.rgb = camo.paint(c.X, c.Y, None)
        if loft is H.ENGINE:
            c.line((3.02, 1.50), (4.18, 1.50), k=150, rivets=.05); c.line((3.02, 1.97), (4.18, 2.0), k=110, rivets=.05)
            c.ring(3.29, 110); c.ring(3.85, 90)
            rect(c, 3.55, 1.66, .34, .18, .03, rivets=.05); rect(c, 4.02, 1.36, .20, .12, .02)
            stencils(c, [(3.4, 1.40, 9, 2, WHITE)])
        else:
            c.ring(4.62, 110); c.ring(5.10, 90); c.ring(6.43); c.ring(7.0, 100); c.ring(7.66)
            c.line((4.2, 1.50), (7.7, 1.50), k=140, rivets=.05); c.line((4.2, 2.10), (7.7, 2.14), k=150, rivets=.05)
            c.poly([(6.55, 1.62), (6.95, 1.62), (7.3, 1.80), (6.95, 2.02), (6.55, 2.02)], r=.04, k=140, rivets=.05)
            c.smoke(5.9, 1.62, 3.0, .24, .85, power=.8)
        c.finish(23 if loft is H.ENGINE else 24, .12)
    # --- canopies: frames, black anti-glare around the glass ---
    for nm, loft, sd in (("canopyg", H.GUN, 25), ("canopyp", H.PIL, 26)):
        c = P.Canvas(a, nm, loft)
        c.rgb = camo.paint(c.X, c.Y, None)
        if nm == "canopyp":
            c.line((2.93, 1.0), (2.93, 1.36), k=160, rivets=.04)
        c.finish(sd, .10)
    # --- wings, fin, stabiliser ---
    c = P.Canvas(a, "wing", Flat(.68, 2.48, 6.05, 7.72))
    c.rgb = camo.paint(c.X * 1.4 + 3, c.Y - 6, None)
    c.line((.7, 6.52), (2.42, 6.60), k=130, rivets=.05); c.line((.7, 7.20), (2.42, 7.10), k=130, rivets=.05)
    for x in (1.05, 1.42, 2.02):
        c.line((x, 6.1), (x, 7.65), k=110, rivets=.05)
    c.finish(27, .12)
    c = P.Canvas(a, "stab", Flat(0, 1.63, 14.45, 15.28))
    c.rgb = camo.paint(c.X + 9, c.Y - 14, None)
    c.line((0, 14.95), (1.6, 14.95), k=130, rivets=.05)
    for x in np.arange(.25, 1.6, .22):
        c.line((x, 14.95), (x, 15.25), k=80)
    c.finish(28, .12)
    c = P.Canvas(a, "fin", Flat(14.25, 17.35, 1.38, 3.70))
    c.rgb = camo.paint(c.X, c.Y, None)
    for y0, y1, x0, x1 in ((1.95, 1.88, 14.6, 16.0), (2.45, 2.38, 15.1, 16.4), (2.95, 2.88, 15.7, 16.75), (3.35, 3.28, 16.15, 17.05)):
        c.line((x0, y0), (x1, y1), k=120, rivets=.05)
    c.line((14.75, 1.55), (16.75, 3.55), k=120, rivets=.05); c.line((15.45, 1.50), (17.02, 3.52), k=130, rivets=.05)
    rect(c, 15.55, 2.15, .22, .14, .03); rect(c, 16.05, 2.75, .20, .13, .03)
    c.finish(29, .12)


def unwrap_all(a, b):
    tabs = {k: K.girth_table(v) for k, v in (("body", H.BODY), ("eng", H.ENGINE), ("hous", H.HOUSING), ("g", H.GUN), ("p", H.PIL))}

    def on(tab, region):
        def fn(v):
            x, y, s = H.F.inv(v)
            return a.uv(region, x, K.girth(tabs[tab], x, y, s))
        return fn
    fns = {"Mi35_Hull": on("body", "hull"), "Mi35_CabinDoor": on("body", "hull"), "Mi35_Tail": on("body", "tail"), "Mi35_EngineCowl": on("eng", "cowl"), "Mi35_Housing": on("hous", "cowl"),
           "Mi35_CanopyGunner": on("g", "canopyg"), "Mi35_CanopyPilot": on("p", "canopyp"),
           "Mi35_Wing": lambda v: a.uv("wing", abs(v[0]), H.F.inv(v)[0]), "Mi35_Stab": lambda v: a.uv("stab", abs(v[0]), H.F.inv(v)[0]), "Mi35_Fin": lambda v: a.uv("fin", *H.F.inv(v)[:2])}
    for obs in b.nodes.values():
        for o in obs:
            for k, f in fns.items():
                if o.name.startswith(k):
                    K.unwrap(o, f)
