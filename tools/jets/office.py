"""The plain cockpit of the jets of spec_jet.py: a leaning front panel with painted dials, a coaming, the head-up
display's glass, consoles, stick, throttle and pedals. The game lays its live needles, horizons and map over the painted
faces; where they go is written to data/cockpits/<jet>.json by report(). The full cockpits (tools/pits/) take its place.

A jet's `office` table: style "west" or "east", w half the panel's width, hud False or the s of its glass, dials
[(kind, u, v, radius, name)], maps [(u, v, width, height)], and what is only painted: lamps [(u, v, w, h, words)]."""
import json
import math
import os

import jet_lib as L
from jet_lib import Image, ImageDraw, ImageFont, S

LEAN = math.radians(14)
PV = (-.205, .235)                             # the panel's lower and upper edge
STYLE = {
    "west": dict(face=(58, 61, 63), box=(44, 46, 48), text=(214, 216, 208), dim=(150, 152, 146), console=(54, 57, 59)),
    "east": dict(face=(62, 104, 104), box=(50, 86, 86), text=(226, 228, 220), dim=(176, 186, 180), console=(58, 98, 98)),
}
# kind: what the game shows, ticks, numbers, scale [start in degrees, sweep, full value]
FACE = {
    "airspeed": (16, "0 1 2 3 4 5 6 7", (0, 315, 700)), "altitude": (10, "0 1 2 3 4 5 6 7 8 9", (0, 360, 1000)), "heading": (36, "N 3 6 E 12 15 S 21 24 W 30 33", (0, 360, 360)),
    "rpm": (10, "0 50 100", (0, 300, 1.0)), "torque": (10, "2 6 10", (30, 270, 1.0)), "fuel": (10, "0 1/2 F", (225, 270, 1)), "vsi": (8, "", (90, 360, 6000)), "radalt": (10, "0 5 10 15", (0, 300, 1500)), "clock": (12, "12 3 6 9", (0, 360, 60)),
    "attitude": (12, "", None),
}


class Office:
    def __init__(self, k, o):
        self.k, self.o = k, dict(dict(style="west", w=.33, hud=0.0, at=0.0, dials=[], maps=[], lamps=[], hud_w=.115), **o)
        self.st = STYLE[self.o["style"]]
        self.eye = k.q["crew"][0]
        self.px, self.py = self.eye[0] - .60, self.eye[1] - .52
        self.PW = self.o["w"]

    def on(self, u, v, out=0.0):
        c, n = math.cos(LEAN), math.sin(LEAN)
        return self.px - v * n + out * c, self.py + v * c + out * n, u + self.o["at"]

    def plate(self, name, corners, mat):
        ob = S.mesh_object(name, [self.k.D(*c) for c in corners], [(0, 1, 2, 3)], self.k.b.m[mat], False)
        self.k.b.add("pit", ob)
        return ob

    def build(self):
        k, o, m = self.k, self.o, self.k.b.m
        ex, ey, es = self.eye
        PW, at = self.PW, o["at"]
        A = lambda *q: k.b.add("pit", *q)                    # noqa: E731
        tilt = -math.degrees(LEAN)
        lin = lambda c: tuple((v / 255) ** 2.2 for v in c)           # noqa: E731
        m["office"] = S.material(k.n + "_Office", lin(self.st["box"]), .7)
        P_ = lambda n, u, v, w, h, d, mat, out=0.0, r=.003: k.box(n, self.on(u, v, out + d / 2), (d, h, w), m[mat], r, tilt)       # noqa: E731
        w = PW + .012
        A(k.shell("hood", [(ex - 1.0, at - w * .50, at + w * .50, ey - .33, ey - .295), (ex - .88, at - w * .80, at + w * .80, ey - .33, ey - .275), (ex - .70, at - w, at + w, ey - .325, ey - .262), (ex - .615, at - w, at + w, ey - .30, ey - .268)], m["coam"], .025))
        A(P_("panelback", 0, sum(PV) / 2, 2 * PW, PV[1] - PV[0], .04, "office", -.043))
        if o["hud"] is not False:
            self.hud(A, o["hud"])
        for u, v, sw, sh in o["maps"]:
            for du, dv, bw, bh in ((0, sh / 2 + .007, sw + .028, .014), (0, -sh / 2 - .007, sw + .028, .014), (sw / 2 + .007, 0, .014, sh), (-sw / 2 - .007, 0, .014, sh)):
                A(P_("bezel", u + du, v + dv, bw, bh, .012, "black"))
        for kind, u, v, r, *_ in o["dials"]:                # thin rims
            A(k.J.lathe("rim", [(r * 1.02, 0), (r * 1.02, .007), (r * 1.13, .007), (r * 1.16, 0)], self.on(u, v), m["black"], 20, k.F.dir(math.cos(LEAN), math.sin(LEAN))))
        gu = -PW + .035
        A(k.tube("gearh", [self.on(gu, -.13, 0), self.on(gu, -.13, .045)], .006, m["steel"], 8), k.J.lathe("gearw", [(0, -.008), (.017, -.008), (.017, .008), (0, .008)], self.on(gu, -.13, .052), m["red_lamp"], 14, k.F.dir(0, 0, 1)))
        # consoles and what the hands and feet need
        for s in (-1, 1):
            A(k.shell("console", [(ex - .54, es + s * .195, es + s * .335, ey - .80, ey - .54), (ex - .10, es + s * .195, es + s * .335, ey - .80, ey - .50), (ex + .45, es + s * .195, es + s * .335, ey - .80, ey - .48)], m["office"], .008))
            A(k.box("pedal", (ex - .64, ey - .80, es + s * .10), (.02, .12, .085), m["steel_d"], .004, 20))
        A(k.J.lathe("stickb", [(.055, 0), (.045, .03), (.022, .05), (.018, .07)], (ex - .36, ey - .95, es), m["black"], 14, k.F.dir(0, 1)))
        A(k.tube("stick", [(ex - .36, ey - .90, es), (ex - .37, ey - .62, es), (ex - .33, ey - .47, es)], .013, m["steel_d"], 8), k.tube("grip", [(ex - .33, ey - .48, es), (ex - .322, ey - .40, es), (ex - .300, ey - .335, es)], .02, m["coam"], 10, [.017, .021, .020]), k.box("trim", (ex - .296, ey - .325, es), (.012, .012, .012), m["steel"], .002))
        A(k.shell("quadrant", [(ex - .38, es - .32, es - .205, ey - .54, ey - .495), (ex - .05, es - .32, es - .205, ey - .52, ey - .472)], m["black"], .012))
        for ds in ((-.018, .018) if k.trunk or len(k.q["nozzles"]) > 1 else (0,)):
            A(k.tube("throttle", [(ex - .25, ey - .49, es - .262 + ds), (ex - .25, ey - .415, es - .262 + ds)], .010, m["steel_d"], 8), k.tube("tgrip", [(ex - .27, ey - .40, es - .262 + ds), (ex - .22, ey - .39, es - .262 + ds)], .016, m["coam"], 10))
        A(k.box("floor", (ex - .25, ey - .97, at), (1.5, .02, 2 * PW), m["black"]))

    def hud(self, A, s):
        k, m, hw = self.k, self.k.b.m, self.o["hud_w"]
        ex, ey = self.eye[:2]
        X = lambda x: ex - 3.60 + x                       # noqa: E731
        Y = lambda y: ey - 1.14 + y                       # noqa: E731
        A(k.shell("hudpod", [(X(2.66), s - .055, s + .055, Y(.85), Y(.89)), (X(2.78), s - .085, s + .085, Y(.85), Y(.935)), (X(3.0), s - .085, s + .085, Y(.85), Y(.925)), (X(3.03), s - .08, s + .08, Y(.86), Y(.915))], m["black"], .02),
          k.J.lathe("hudlens", [(0, .003), (.052, .003), (.058, 0), (.058, -.02)], (X(2.90), Y(.938), s), m["steel_d"], 20, k.F.dir(0, 1)))
        xt, yt, xb, yb = X(3.05), Y(self.o.get("hud_top", 1.195)), X(2.90), Y(.945)
        n = 10
        top = [(hw - .035 + .035 * math.sin(i / (n - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(i / (n - 1) * math.pi / 2))) for i in range(n)]
        rim = [(-hw, 0), (hw, 0)] + top[::-1] + [(-u, t) for u, t in top]
        at = lambda u, t: (xb + (xt - xb) * t, yb + (yt - yb) * t, s + u)      # noqa: E731
        foot = lambda sd: [k.F.inv(p) for p in L.polish.smooth([k.D(*q) for q in ((xb + .03, yb - .075, s + sd * .055), (xb + .005, yb - .045, s + sd * .084), at(sd * (hw - .004), .02), at(sd * (hw + .001), .20), at(sd * hw, .45))], 28)]      # noqa: E731
        A(k.tube("hudframe", foot(1) + [at(u, t) for u, t in top[::-1]] + [at(-u, t) for u, t in top] + foot(-1)[::-1], .0044, m["black"], 10))
        g = S.mesh_object("hudglass", [k.D(*at(u, t)) for u, t in rim], [tuple(range(len(rim)))], m["hudglass"], False)
        uv = g.data.uv_layers.new(name="UVMap")
        for lp in g.data.loops:
            u, t = rim[lp.vertex_index]
            uv.data[lp.index].uv = (.5 + u / (2 * hw), t)
        k.b.add("hud", g)

    # --- the painted faces ------------------------------------------------------------------------------------------
    def regions(self):
        """(name, wide, high) in atlas pixels; they lie on their side."""
        return [("office", int((PV[1] - PV[0]) * 800), int(2 * self.PW * 800)), ("consoles", 560, 104)]

    def paint(self, a):
        o, st, K_ = self.o, self.st, 1600.0
        PW = self.PW
        font = lambda px: ImageFont.truetype(L.FONT, px)                     # noqa: E731
        img = Image.new("RGB", (int(2 * PW * K_), int((PV[1] - PV[0]) * K_)), st["face"])
        d = ImageDraw.Draw(img)
        X = lambda u: (u + PW) * K_                          # noqa: E731
        Y = lambda v: (PV[1] - v) * K_                       # noqa: E731

        def bx(u, v, w, h, fill, line=(26, 27, 28)):
            d.rectangle((X(u - w / 2), Y(v + h / 2), X(u + w / 2), Y(v - h / 2)), fill=fill, outline=line)

        def tx(u, v, t, px=9, col=st["text"]):
            d.text((X(u), Y(v)), t, font=font(int(px * K_ / 1100)), fill=col, anchor="mm")
        for kind, u, v, r, *name in o["dials"]:
            n, big, scale = FACE[kind]
            start, sweep = scale[:2] if scale else (0, 360)
            for q, c in ((r * 1.12, (26, 27, 28)), (r, (9, 10, 10))):
                d.ellipse((X(u - q), Y(v + q), X(u + q), Y(v - q)), fill=c)
            for i in range(n + (0 if sweep == 360 else 1)):
                an = math.radians(start + sweep * i / n)
                f = r * (.80 if i % 2 == 0 else .88)
                d.line((X(u + f * math.sin(an)), Y(v + f * math.cos(an)), X(u + r * .97 * math.sin(an)), Y(v + r * .97 * math.cos(an))), fill=st["text"], width=1)
            big = big.split()
            for i, t in enumerate(big):
                an = math.radians(start + sweep * i / (len(big) if sweep == 360 else len(big) - 1))
                tx(u + r * .60 * math.sin(an), v + r * .60 * math.cos(an), t, max(7, int(r * 1100 * .30)))
            if name and name[0]:
                tx(u, v - r * .32, name[0], max(6, int(r * 1100 * .2)), st["dim"])
        for u, v, w, h in o["maps"]:
            bx(u, v, w, h, (4, 8, 7))
        for u, v, w, h, words in o["lamps"]:                  # a block of small windows, one for each word
            words = words.split()
            rows = max(1, round((len(words) * h / w * 2.4) ** .5))
            cols = math.ceil(len(words) / rows)
            bx(u, v, w, h, st["box"])
            for i, t in enumerate(words):
                cu, cv = u - w / 2 + w * (i % cols + .5) / cols, v + h / 2 - h * (i // cols + .5) / rows
                bx(cu, cv, w / cols * .86, h / rows * .74, (16, 17, 17))
                tx(cu, cv, t, max(5, min(9, int(w / cols * .86 * 1100 / max(len(t), 3) * 1.35))), (196, 170, 70))
        tx(-PW + .035, -.085, "GEAR" if o["style"] == "west" else "ШАССИ", 8)
        for i in range(12):
            for v in (PV[0] + .01, PV[1] - .008):
                q = -PW + .02 + (2 * PW - .04) * i / 11
                d.ellipse((X(q) - 2, Y(v) - 2, X(q) + 2, Y(v) + 2), fill=(30, 31, 32))
        lay(a, "office", img)
        e = .0015
        region_uv(a, self.plate("officeart", [self.on(-PW, PV[0], e), self.on(PW, PV[0], e), self.on(PW, PV[1], e), self.on(-PW, PV[1], e)], "skin"), "office")
        west = o["style"] == "west"
        rows = "FUEL TRIM COMM LIGHTS POWER OXYGEN ECM NAV".split() if west else "ТОПЛИВО ТРИММЕР РАДИО СВЕТ СЕТЬ КИСЛОРОД ПОМЕХИ НАВИГ".split()
        w, h = 180, 970
        img = Image.new("RGB", (w, h), tuple(int(c * .72) for c in st["console"]))
        d = ImageDraw.Draw(img)
        for i, t in enumerate(rows):
            y = h * i / len(rows)
            d.rectangle((4, y + 3, w - 5, y + h / len(rows) - 3), fill=st["console"], outline=(22, 23, 24))
            d.text((w / 2, y + 12), t, font=font(12), fill=st["text"], anchor="mm")
            n = 2 + i % 3
            for j in range(n):
                cx, cy = w * (j + .5) / n, y + h / len(rows) * .60
                if (i + j) % 2:
                    d.ellipse((cx - 12, cy - 12, cx + 12, cy + 12), fill=(14, 15, 15), outline=st["dim"])
                    d.line((cx, cy, cx + 6, cy - 9), fill=st["text"], width=2)
                else:
                    d.rectangle((cx - 5, cy - 14, cx + 5, cy + 14), fill=(16, 17, 17))
                    d.rectangle((cx - 3, cy - 12, cx + 3, cy), fill=(176, 178, 172))
        lay(a, "consoles", img)
        ex, ey, es = self.eye
        zs = [(ex - .52, ey - .5382), (ex - .10, ey - .50), (ex + .42, ey - .4811)]
        for sd in (-1, 1):
            i0, i1 = sorted((es + sd * .203, es + sd * .327))
            for (xa, ya), (xb, yb) in zip(zs, zs[1:]):
                q = self.plate("conart", [(xb, yb + .002, i0), (xb, yb + .002, i1), (xa, ya + .002, i1), (xa, ya + .002, i0)], "skin")
                region_uv(a, q, "consoles", (xa - zs[0][0]) / .94, (xb - zs[0][0]) / .94)

    # --- where the live instruments go ----------------------------------------------------------------------------------
    def write(self, path):
        g = lambda p: [round(c, 4) for c in L.godot(self.k.D(*p))]                       # noqa: E731
        c, n = round(math.cos(LEAN), 4), round(math.sin(LEAN), 4)
        out = dict(screens=[dict(center=g(self.on(u, v, .002)), normal=[0.0, n, c], up=[0.0, c, -n], size=[w, h], page="tsd") for u, v, w, h in self.o["maps"]],
                   dials=[dict(dict(center=g(self.on(u, v, .002)), normal=[0.0, n, c], up=[0.0, c, -n], radius=r, kind=kind), **({"scale": list(FACE[kind][2])} if FACE[kind][2] else {})) for kind, u, v, r, *_ in self.o["dials"]])
        rows = lambda q: ",\n  ".join(json.dumps(r) for r in q)                          # noqa: E731
        with open(path, "w") as f:
            f.write('{\n "screens": [\n  %s\n ],\n "dials": [\n  %s\n ]\n}\n' % (rows(out["screens"]), rows(out["dials"])))


def lay(a, key, img):
    """A picture into its region, turned a quarter to the left."""
    r = a.regions[key]
    a.img.paste(img.resize((r["h"], r["w"]), Image.LANCZOS).transpose(Image.ROTATE_90), (r["x"], r["y"]))


def region_uv(a, o, key, v0=0.0, v1=1.0):
    """A plate over the piece of a lay()n picture between v0 (its upper edge) and v1 of its height."""
    r = a.regions[key]
    X = lambda v: (r["x"] + 1 + (r["w"] - 2) * v) / a.SIZE               # noqa: E731
    left, right = 1 - (r["y"] + r["h"] - 1) / a.SIZE, 1 - (r["y"] + 1) / a.SIZE
    uv = o.data.uv_layers.new(name="UVMap")
    for lp, q in zip(o.data.loops, ((X(v1), left), (X(v1), right), (X(v0), right), (X(v0), left))):
        uv.data[lp.index].uv = q


COCKPITS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "cockpits")
