"""Build the A-10A cockpit: model, artwork and control table, all from layout.py.

    python build_cockpit.py            (needs bpy for its geometry library, numpy, pillow)

Writes models/a10/a10_cockpit.glb, models/a10/a10_cockpit.png and data/cockpits/a10.json.
In the game one shader moves every switch, needle and drum, so the whole cockpit draws in a
handful of calls: each moving part has a number, and its place is looked up from a small table.
"""
import json
import math
import multiprocessing as mp
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import bpy  # noqa: F401  (brings mathutils)
import numpy as np
from mathutils.bvhtree import BVHTree
import art
import layout
from geo import Geo, circle, move, split_long, turn, write_glb

LAMP, SHELL = 7, 8
C = layout.LIGHTS.index
GREY, DARK = (124, 130, 132), (50, 51, 52)
# name: surface, colour, roughness, metal, class
MATS = dict(
    Skin=("body", GREY, .62, 0, SHELL), SkinDark=("body", (62, 67, 72), .7, 0, SHELL), Black=("body", (42, 42, 43), .55, 0, SHELL), Coaming=("body", (19, 19, 20), .95, 0, SHELL),
    Floor=("body", (104, 112, 118), .6, .2, SHELL), Quilt=("body", (158, 158, 146), .95, 0, SHELL), Cloth=("body", (78, 80, 66), .97, 0, SHELL), Frame=("body", (74, 84, 80), .6, 0, SHELL), Void=("body", (6, 6, 7), .95, 0, 0),
    Plate=("body", DARK, .55, 0, 0), Steel=("body", (176, 172, 160), .34, .85, 0), DarkSteel=("body", (84, 82, 78), .42, .8, 0), KnobGrey=("body", (150, 162, 172), .5, 0, 0), KnobBlack=("body", (38, 38, 38), .42, 0, 0),
    White=("body", (232, 230, 218), .5, 0, 0), Red=("body", (176, 26, 22), .42, 0, 0), Green=("body", (40, 120, 60), .45, 0, 0), Yellow=("body", (250, 206, 24), .5, 0, SHELL), Bezel=("body", (22, 22, 23), .38, .2, 0), Bezel2=("body", (150, 156, 160), .42, .5, 0),
    Rubber=("body", (20, 20, 21), .9, 0, 0), Picture=("body", (255, 255, 255), .6, 0, 0), Lit=("body", (255, 255, 255), .35, 0, LAMP), Clear=("body", (196, 200, 196), .18, 0, 0), Mirror=("body", (205, 214, 222), .05, 1.0, 0), Ivory=("body", (206, 200, 178), .4, 0, 0), Brass=("body", (150, 120, 70), .4, .8, 0),
    Glass=("glass", (190, 215, 205), .05, 0, 0), Combiner=("hud", (120, 200, 150), .03, 0, 0), Rwr=("scr_rwr", (255, 255, 255), .2, 0, 0), Tvm=("scr_tvm", (255, 255, 255), .2, 0, 0), Ins=("scr_ins", (255, 255, 255), .2, 0, 0))
for _n, _s in enumerate(layout.LIGHTS):
    if _s:
        MATS["Pic_" + _s] = ("body", (255, 255, 255), .55, 0, _n)      # artwork that glows with its lighting circuit
        MATS["Ink_" + _s] = ("body", (236, 236, 226), .5, 0, _n)       # needles

atlas = art.Atlas()
UV = {}


def picture(key, im, pad=4):
    atlas.later(im, lambda r, k=key: UV.__setitem__(k, r), pad)


def artwork():
    for p in layout.PANELS:
        picture("panel:" + p["id"], art.draw_panel(p))
        for i in p["items"]:
            k = i["kind"]
            if k == "lamp":
                picture("sprite:" + i["id"], art.legend(i["w"], i["h"], i["legend"] or "", i.get("size")))
            elif k == "button" and i["legend"]:
                dark = sum(i["col"]) < 200
                picture("sprite:" + i["id"], art.legend(i["w"], i["h"], i["legend"], None, i["col"] if dark else (178, 176, 162), (232, 232, 222) if dark else (24, 24, 24)))
            elif k == "flag":
                picture("sprite:" + i["id"], art.tag(i["w"], i["h"], [i["legend"]], (214, 70, 24), (20, 20, 20)))
            elif k in ("drum", "wheel"):
                s = f"strip:{i['w']}:{i['h']}:{i.get('chars', '0123456789')}"
                if s not in UV:
                    UV[s] = None
                    picture(s, art.strip(i["w"], i["h"], i.get("chars", "0123456789")))
            elif i.get("words"):
                picture("words:" + i["id"], art.legend(9, 64, "\n".join(i["words"]), 4.0, (38, 38, 40), (236, 234, 220)))
            elif k == "pull" and i["look"] == "fire":
                if "fire" not in UV:
                    UV["fire"] = None
                    picture("fire", art.fire_handle(76, 22))
    picture("white", art.small(art.sprite(6, 6, 4, (255, 255, 255))), 8)
    picture("ball", art.ball()); picture("card", art.compass_card()); picture("band", art.compass_band())
    picture("eject", art.tag(86, 14, ["PULL TO EJECT"], (24, 24, 24), (240, 236, 220), size=6.5))
    picture("bar_tag", art.hazard_tag(96, 14, "EMER BRAKE")); picture("jett_tag", art.hazard_tag(96, 14, "CANOPY JETT"))
    picture("canopy_tag", art.tag(30, 10, ["CANOPY"], (20, 20, 20), (230, 228, 210), size=6)); picture("arm_tag", art.tag(26, 60, ["EJECTION", "CONTROLS"], (24, 24, 24), (240, 236, 220), size=4))
    picture("gear_tag", art.tag(16, 16, ["LG"], (190, 196, 190), (80, 20, 20), size=8))
    atlas.pack()


# --- controls -----------------------------------------------------------------------------------------
RECORDS, COUNT = [], {}


def frame(p):
    """Panel space (mm; x right, y up the panel, z out of its face) into the aircraft (m)."""
    m = move(*p["at"]) @ turn((0, 0, 1), p["turn"]) @ turn((1, 0, 0), p["tilt"]) @ turn((0, 1, 0), p["lean"]) @ turn((0, 0, 1), p["spin"])
    s = np.eye(4); s[0, 0] = s[1, 1] = s[2, 2] = .001
    return m @ s


def gd(v):
    return [round(float(v[0]), 5), round(float(v[2]), 5), round(float(-v[1]), 5)]


def record(i, p, m, pivot=(0, 0, 0), reach=8.0, **kw):
    """A numbered moving part: its place and axes in the game's frame."""
    R = m[:3, :3] * 1000
    q = m @ np.array([*pivot, 1.0])
    d = dict(id=i["id"], kind=i["kind"], name=i["name"], panel=p["id"] if p else "", p=gd(q), n=gd(R[:, 2]), up=gd(R[:, 1]), rt=gd(R[:, 0]), reach=round(reach / 1000, 4))
    for k in ("pos", "start", "spring", "drive", "place", "wrap", "lamp", "latch", "chars", "slide", "look"):
        if i.get(k) is not None:
            d[k] = i[k]
    if i.get("grab"):
        d["grab"] = list(i["grab"])
    if i.get("cal"):
        d["cal"] = [list(c) for c in i["cal"]]
    d.update(kw)
    RECORDS.append(d)
    return len(RECORDS)


def controls(g):
    for p in layout.PANELS:
        fm = frame(p)
        mv, st = p["light"], C(p["light"])
        pic = "Pic_" + p["light"]; ink = "Ink_" + p["light"]
        w, h, u4 = p["w"], p["h"], UV["panel:" + p["id"]]
        uvf = lambda x, y, u4=u4, w=w, h=h: (u4[0] + (u4[2] - u4[0]) * x / w, u4[1] + (u4[3] - u4[1]) * -y / h)
        g.item, g.mx = 0, fm
        poly = [(a, -b) for a, b in p["shape"]] if p["shape"] else [(0, 0), (w, 0), (w, -h), (0, -h)]
        if sum(poly[k][0] * poly[(k + 1) % len(poly)][1] - poly[(k + 1) % len(poly)][0] * poly[k][1] for k in range(len(poly))) < 0:
            poly.reverse()
        holes, deep = [], {}
        for q in p["dials"]:
            if not q.get("bare"):
                holes.append(circle(q["u"], -q["v"], q["r"], 32)); deep[q["id"]] = q
        for i in p["items"]:
            if i["kind"] in ("adi_ball", "sai_ball", "hsi_card"):
                holes.append(circle(i["u"], -i["v"], i["r"], 40))
        g.prism(poly, -p["thick"], 0, "Plate", holes, uvf, pic, bevel=.6 if min(w, h) > 20 else 0)
        for q in deep.values():                          # sunk dial faces with their rims
            g.disc((q["u"], -q["v"], -3.4), q["r"], pic, uvf)
            r = q["r"]
            g.lathe([(r + 1.9, 0), (r + 1.9, 1.6), (r + 1.2, 2.4), (r + .2, 2.4), (r - .4, 1.2), (r - .4, -3.4)], "Bezel", (q["u"], -q["v"], 0), 32, cap=(False, False))
        if p["id"] == "tvm":
            for k in range(26):                          # the ribbed frame of the TV monitor
                g.box((8 + k * (w - 16) / 25, -6.5, .5), (1.6, 11, 1.2), "Bezel2"); g.box((8 + k * (w - 16) / 25, -h + 6.5, .5), (1.6, 11, 1.2), "Bezel2")
            for k in range(20):
                for x in (5, w - 5):
                    g.box((x, -17 - k * (h - 34) / 19, .5), (8, 1.6, 1.2), "Bezel2")
        for i in p["items"]:
            m = fm @ move(i["u"], -i["v"], 0)
            n0 = g.tris; one(g, p, i, m, pic, ink, i["kind"], ("sprite:" + i["id"])); COUNT[i["kind"]] = COUNT.get(i["kind"], 0) + g.tris - n0
        g.item = 0


def one(g, p, i, m, pic, ink, k, sp):
    if i.get("z"):                                       # stands on top of another knob
        m = m @ move(0, 0, i["z"])
    g.mx, g.item = m, 0
    if k == "toggle":
        side, tip = i["side"], i["tip"]
        n = len(i["pos"])
        ang = [-24, 24] if n == 2 else [-24, 0, 24]
        g.lathe([(4.4, 0), (4.4, 1.6), (3.9, 2.0), (3.1, 2.0), (3.1, 3.6), (2.6, 4.2)], "DarkSteel", seg=6 if tip != "guard" else 12, smooth=20)
        if tip == "guard":                              # fence either side of the critical ones
            for s in (-1, 1):
                c, d = ((s * 7, 0, 5), (1.4, 17, 10)) if not side else ((0, s * 7, 5), (17, 1.4, 10))
                g.box(c, d, "Red")
        g.item = record(i, p, m, (0, 0, 2.5), 9.5 if tip != "wide" else 11, deg=ang, ax="y" if side else "x")
        if tip == "wide":
            g.lathe([(1.5, 2), (1.6, 11)], "Steel", seg=8)
            g.box((0, 0, 14.5), (13, 4.2, 8) if not side else (4.2, 13, 8), "Clear", 1.4)
        else:
            top = {"red": "Red", "guard": "Red", "green": "Green"}.get(tip, "Steel")
            g.lathe([(1.35, 2), (1.6, 7), (2.3, 13.5), (2.35, 15.2), (1.6, 16.6), (.4, 17.1)], top, seg=10, smooth=50)
            g.lathe([(1.4, 1), (1.4, 5)], "Steel", seg=8)
    elif k == "rotary":
        r, look = i["r"], i["look"]
        g.lathe([(r * .45, 0), (r * .45, 2)], "DarkSteel", seg=12)
        deg = list(i["degs"])
        if look == "roller":                             # a long thumbwheel lying across the panel
            for q in (-1, 1):
                g.box((q * 23, 0, .8), (2, 11, 1.6), "Bezel"); g.box((0, q * 5.2, .8), (46, 1.2, 1.6), "Bezel")
            g.item = record(i, p, m, (0, 0, -3), 9, deg=deg, ax="x")
            cog = lambda x: [(x, (r - (.7 if q % 2 else 0)) * math.cos(q * math.tau / 28), -3 + (r - (.7 if q % 2 else 0)) * math.sin(q * math.tau / 28)) for q in range(28)]
            g.loft([cog(-21), cog(21)], "KnobGrey", 20)
            return
        g.item = record(i, p, m, (0, 0, 0), r + 3, deg=deg, ax="z")
        if look == "ring":                               # the outer of two knobs on one shaft
            ring = lambda rr, z: [((rr - (.6 if q % 2 else 0)) * math.cos(q * math.tau / 32), (rr - (.6 if q % 2 else 0)) * math.sin(q * math.tau / 32), z) for q in range(32)]
            g.loft([ring(r, 1), ring(r, 7), ring(r * .92, 8)], "KnobGrey", 20); g.box((0, r * .8, 8.05), (1.0, r * .3, .2), "KnobBlack")
            return
        if look == "bat":                                # a lever that leans towards its setting
            g.mx = m @ turn((1, 0, 0), -24)
            g.lathe([(1.35, 0), (1.6, 7), (2.3, 13.5), (2.35, 15.2), (1.6, 16.6), (.4, 17.1)], "Steel", seg=10, smooth=50)
            g.mx = m
            return
        if look in ("pointer", "release"):
            g.lathe([(r * .98, 1), (r, 1.6), (r * .96, 5), (r * .86, 6.2)], "KnobGrey", seg=20)
            b = r * .36
            bar = [(-b, -r * .92), (b, -r * .92), (b, r * .75), (b * .35, r * 1.18), (-b * .35, r * 1.18), (-b, r * .75)]
            g.prism(bar, 5.5, 14 if look == "pointer" else 10.5, "KnobGrey", bevel=.9)
            g.box((0, r * .72, 14.05 if look == "pointer" else 10.55), (.9, r * .62, .2), "KnobBlack")
        else:
            mt = "KnobBlack" if look == "black" else "KnobGrey"
            ring = lambda rr, z, a=0.0: [((rr - (.5 if q % 2 else 0)) * math.cos(q * math.tau / 24), (rr - (.5 if q % 2 else 0)) * math.sin(q * math.tau / 24), z) for q in range(24)]
            g.loft([ring(r, 1), ring(r, 9.5), ring(r * .9, 10.6)], mt, 20)
            g.box((0, r * .5, 10.65), (1.0, r * .85, .3), "White")
    elif k in ("knob", "knob_pull"):
        r, look = i["r"], i.get("look", "black")
        if look == "thumb":                              # the edge of a wheel, turned with a finger
            for q in (-1, 1):
                g.box((q * 7, 0, .8), (1.6, 44, 1.6), "Bezel"); g.box((0, q * 21.5, .8), (15, 1.6, 1.6), "Bezel")
            g.item = record(i, p, m, (0, 0, 7 - r), 13, ax="x", deg=[60, -60], grab=[0, 0, r - 1])
            cog = lambda x: [(x, (r - (1.2 if q % 2 else 0)) * math.cos(q * math.tau / 40), 7 - r + (r - (1.2 if q % 2 else 0)) * math.sin(q * math.tau / 40)) for q in range(40)]
            g.loft([cog(-5), cog(5)], "KnobGrey", 20)
            return
        g.lathe([(r * .5, 0), (r * .5, 2)], "DarkSteel", seg=12)
        kw = dict(slide_out=.008, deg=[0, 0], pos=["RELEASED", "CAGED"]) if k == "knob_pull" else dict(deg=[-135, 135])
        hgt = 17 if look == "tall" else 12
        g.item = record(i, p, m, (0, 0, 0), max(r + 3, 7), ax="z", **kw)
        mt = "KnobBlack" if look == "black" else "KnobGrey"
        if look == "bar":                                # a big round knob with a finger bar across it
            g.lathe([(r * 1.05, 1), (r * 1.05, 3), (r * .95, 5.5), (r * .85, 6.2)], mt, seg=22, smooth=35)
            b = r * .30
            g.prism([(-b, -r * .95), (b, -r * .95), (b, r * .8), (b * .3, r * 1.2), (-b * .3, r * 1.2), (-b, r * .8)], 5.5, 15, mt, bevel=1); g.box((0, r * .75, 15.05), (1, r * .6, .2), "KnobBlack")
            return
        g.lathe([(r * 1.05, 1), (r * 1.05, 2.4), (r * .88, 3), (r * .84, hgt - 1), (r * .7, hgt)], mt, seg=18, smooth=35)
        g.box((0, r * .45, hgt + .02), (.9, r * .7, .2), "White"); g.box((0, r * .86, hgt / 2 + 1), (.9, r * .1, hgt - 4), "White")
    elif k == "button":
        w, h = i["w"], i["h"]
        if i["look"] == "square":
            for s in (-1, 1):
                g.box((s * (w / 2 + .7), 0, 1.6), (1.2, h + 2.6, 3.2), "Bezel"); g.box((0, s * (h / 2 + .7), 1.6), (w + 2.6, 1.2, 3.2), "Bezel")
            g.item = record(i, p, m, (0, 0, 0), max(w, h) / 2 + 2, press=.0025)
            g.box((0, 0, 1.9), (w, h, 4.2), "Plate")
            if i["legend"]:
                on = i["lamp"] is not None
                g.quad((0, 0, 4.05), w - .8, h - .8, "Lit" if on else pic, UV[sp], col=tuple(int(255 * c) for c in i["glow"]) if on else None)
        else:
            z = 10.5 if i["look"] == "round_top" else 0
            if not z:
                g.lathe([(w / 2 + 2, 0), (w / 2 + 2, 2.4), (w / 2 + 1.2, 3), (w / 2 + .3, 3), (w / 2 + .3, 0)], "DarkSteel", seg=18, cap=(False, False))
            g.item = record(i, p, m, (0, 0, z), w / 2 + 3.5, press=.003)
            nm = "But%d_%d_%d" % i["col"]
            g.mats.setdefault(nm, ("body", i["col"], .4, 0, 0))
            g.lathe([(w / 2, z), (w / 2, z + 3.6), (w / 2 - .8, z + 4.6)], nm, seg=18)
    elif k == "lamp":
        w, h = i["w"], i["h"]
        for s in (-1, 1):
            g.box((s * (w / 2 + .35), 0, .6), (.7, h + 1.4, 1.2), "Bezel2" if p["id"] == "caution" else "Bezel"); g.box((0, s * (h / 2 + .35), .6), (w, .7, 1.2), "Bezel2" if p["id"] == "caution" else "Bezel")
        g.item = record(i, p, m, (0, 0, 0), max(4, min(w, h) / 2))
        g.quad((0, 0, .7), w, h, "Lit", UV[sp], col=tuple(int(255 * c) for c in i["glow"]))
    elif k == "needle":
        needle(g, p, i, m, ink)
    elif k in ("drum", "wheel"):
        w, h = i["w"], i["h"]
        chars = i.get("chars", "0123456789"); s = UV[f"strip:{w}:{h}:{chars}"]; n = len(chars) + 2; dv = (s[3] - s[1]) / n
        if k == "wheel":
            for q in (-1, 1):
                g.box((0, q * (h / 2 + 1.2), 1), (w + .4, 1.6, 2), "Bezel")
        g.item = record(i, p, m, (0, 0, 0), max(w, h) / 2 + 1.5, dv=round(dv, 6), size=len(chars))
        g.quad((0, 0, .5), w, h, pic, (s[0], s[1] + dv, s[2], s[1] + 2 * dv))
    elif k == "flag":
        g.item = record(i, p, m, (0, 0, 0), 4)
        g.quad((0, 0, 3.4), i["w"], i["h"], "Picture", UV[sp])
    elif k == "screen":
        w, h, mt = i["w"], i["h"], i["id"].capitalize()
        if i["round"]:
            r = i["r"]
            pts = circle(0, 0, r, 48); g.disc((0, 0, .5), r, mt, lambda x, y: (.5 + x / w, .5 - y / h), 48)
            g.lathe([(r + 3, 0), (r + 3, 3), (r + 2, 4), (r, 4), (r - .6, .5)], "Bezel", seg=48, cap=(False, False))
        else:
            r, seg = i["r"], 5
            pts = [(sx * (w / 2 - r) + r * math.cos(a), sy * (h / 2 - r) + r * math.sin(a)) for sx, sy, b in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)) for a in [(b + q / seg) * math.pi / 2 for q in range(seg + 1)]]
            g.prism(pts, 0, .5, "Bezel", uvf=lambda x, y: (.5 + x / w, .5 - y / h), top=mt)
            big = [(x * (1 + 5 / w), y * (1 + 5 / h)) for x, y in pts]
            g.loft([[(*q, 0) for q in big], [(*q, 2.6) for q in big], [(*q, 2.6) for q in pts], [(*q, .5) for q in pts]], "Bezel", 30, (False, False))
        record(i, p, m, (0, 0, 0), min(w, h) / 2)
    elif k in ("adi_ball", "sai_ball"):
        r = i["r"]; R = r * 1.12; z = -math.sqrt(R * R - r * r * .90) - 2.0
        g.lathe([(r + 3.4, 0), (r + 3.4, 2.6), (r + 2, 3.8), (r, 3.8), (r, -8), (r * .985, -8)], "Bezel", seg=40, cap=(False, False))
        g.item = record(i, p, m, (0, 0, z), r * .8)
        b = UV["ball"]; rows, cols = 24, 48; v, uv, f = [], [], []
        for a in range(rows + 1):
            for c in range(cols + 1):
                la, lo = math.pi / 2 - a / rows * math.pi, (c / cols - .5) * math.tau
                v.append((R * math.cos(la) * math.sin(lo), R * math.sin(la), z + R * math.cos(la) * math.cos(lo)))
                uv.append((b[0] + (b[2] - b[0]) * (.0005 + .999 * ((c / cols + .5) % 1.0 if c not in (cols // 2,) else 0.0)), b[1] + (b[3] - b[1]) * a / rows))
        for a in range(rows):
            for c in range(cols):
                q = (a * (cols + 1) + c, (a + 1) * (cols + 1) + c, (a + 1) * (cols + 1) + c + 1, a * (cols + 1) + c + 1)
                if c != cols // 2 - 1:
                    f.append(q)
                else:                                    # the seam: its right edge ends the picture
                    n = len(v); v += [v[t] for t in q]; uv += [uv[q[0]], uv[q[1]], (b[2] - 1e-4, uv[q[1]][1]), (b[2] - 1e-4, uv[q[0]][1])]; f.append((n, n + 1, n + 2, n + 3))
        g.add(v, f, pic, 60, uv)
        g.item = 0                                       # the little aeroplane stays still
        mk = "Yellow" if k == "adi_ball" else "Ivory"
        for s in (-1, 1):
            g.box((s * r * .42, 0, 2.6), (r * .42, r * .045, .8), mk); g.box((s * r * .22, -r * .05, 2.6), (r * .045, r * .12, .8), mk)
        g.box((0, 0, 2.6), (r * .06, r * .06, .8), mk)
    elif k == "hsi_card":
        r = i["r"]; b = UV["card"]
        g.lathe([(r + 4, 0), (r + 4, 2), (r + 2.4, 3), (r, 3), (r, -3.6)], "Bezel", seg=40, cap=(False, False))
        g.disc((0, 0, -3.8), r, "Void")
        g.item = record(i, p, m, (0, 0, 0), r * .7, sign=1)
        g.disc((0, 0, -3), r - .5, pic, lambda x, y: (b[0] + (b[2] - b[0]) * (.5 + x / r / 2), b[1] + (b[3] - b[1]) * (.5 - y / r / 2)), 40)
        g.item = 0
        g.box((0, 0, 1.4), (1.2, 13, .5), "White"); g.box((0, 1.5, 1.4), (14, 1.2, .5), "White"); g.box((0, -5, 1.4), (6, 1, .5), "White")
        g.add([(-2.5, r + 1, 3.2), (2.5, r + 1, 3.2), (0, r - 4.5, 3.2)], [(0, 2, 1)], "White", 0)
    elif k == "compass":
        r = i["r"]; b = UV["band"]
        g.lathe([(r + 3, 0), (r + 3, 12), (r + 1, 14), (r - 2, 14), (r - 2, 1)], "Bezel", seg=28, cap=(False, False)); g.disc((0, 0, 1), r - 2, "Void")
        g.item = record(i, p, m, (0, 0, 0), r)
        n, R = 36, r - 4.5
        v = [(R * math.sin(a), y, 1 + max(0, R * .55 * math.cos(a)) if False else R * math.cos(a) * .55 + 1) for y in (-7, 7) for a in [q * math.tau / n for q in range(n + 1)]]
        uv = [(b[0] + (b[2] - b[0]) * (1 - (q / n + .5) % 1.0 if q != n // 2 else 1 - 0.0), b[t]) for t in (3, 1) for q in range(n + 1)]
        g.add(v, [(q, q + 1, n + 2 + q, n + 1 + q) for q in range(n)], pic, 60, uv)
        g.item = 0; g.box((0, 0, 13.2), (.8, 18, .3), "Ivory")
    elif k == "breaker":
        g.lathe([(5.2, 0), (5.2, 1.2), (4.4, 1.8), (3.6, 1.8)], "DarkSteel", seg=14, cap=(False, True))
        g.item = record(i, p, m, (0, 0, 0), 9, slide_out=.006)
        g.lathe([(3.3, -4), (3.3, 5.4), (2.7, 6.2)], "KnobBlack" if i.get("look") != "grey" else "KnobGrey", seg=14); g.lathe([(3.36, .2), (3.36, 1.6)], "White", seg=14, cap=(False, False))
        g.lathe([(2.0, 6.25), (1.5, 6.3)], "DarkSteel", seg=10)
    elif k == "hat":
        g.lathe([(10, 0), (10, 2), (8.5, 3.4), (5, 3.4)], "Bezel", seg=20)
        g.item = record(i, p, m, (0, 0, 0), 12)
        g.lathe([(2.4, 2), (2.4, 9), (6, 10), (6.4, 13), (4, 15.4), (1, 15.8)], "KnobGrey", seg=14)
    elif k == "lever":
        lever(g, p, i, m)
    elif k == "pull":
        pull(g, p, i, m)
    elif k == "throttle":
        throttle(g, p, i, m)
    else:
        raise ValueError(k)


def needle(g, p, i, m, ink):
    r, look = i["r"], i["look"]
    L = r * i["length"]
    kw = {}
    if i.get("slide"):
        kw = dict(slide_mm=[c * r * .8 / 1000 for c in i["slide"]])
    up = {"bar_h": 4.4, "bar_v": 4.9, "ball": 2.2, "bug": 1.9, "course": 1.0}.get(look, -1.9)
    if i["id"] == "adi_bank":
        up = 4.0
    if i["id"] in ("hsi_brg",):
        up = 3.2
    if look == "small":
        up = -2.7
    g.item = record(i, p, m, (0, 0, 0), max(4, r * .8), **kw)
    if look == "bar_h":
        g.box((0, 0, up), (L * 2, 1.1, .4), ink)
    elif look == "bar_v":
        g.box((0, 0, up), (1.1, L * 2, .4), ink)
    elif look == "ball":
        g.lathe([(3.2, up - .5), (3.2, up + .6), (2, up + 1.4)], "KnobBlack", seg=14)
    elif look == "tick":
        g.add([(-2.6, r - 7, up), (2.6, r - 7, up), (0, r - .5, up)], [(0, 1, 2)], ink, 0)
    elif look == "bug":
        g.box((-2.6, r - 2.5, up + .5), (2.6, 4.5, 1), "Yellow"); g.box((2.6, r - 2.5, up + .5), (2.6, 4.5, 1), "Yellow")
    elif look == "course":
        g.box((0, r * .62, up), (1.6, r * .5, .4), ink); g.add([(-4, r * .72, up + .2), (4, r * .72, up + .2), (0, r * .98, up + .2)], [(0, 1, 2)], ink, 0); g.box((0, -r * .7, up), (1.6, r * .45, .4), ink)
    else:
        w = max(.7, r * (.045 if look != "small" else .06))
        g.prism([(-w * .9, -L * .22), (w * .9, -L * .22), (w * 1.25, L * .55), (w * .9, L * .72), (0, L), (-w * .9, L * .72), (-w * 1.25, L * .55)], up, up + .5, ink)
        g.lathe([(w * 2.4, up), (w * 2.4, up + 1.0), (w * 1.6, up + 1.4)], "KnobBlack", seg=14)


def lever(g, p, i, m):
    look, sw = i["look"], list(i["swing"])
    if look == "gear":
        g.box((0, 0, .6), (9, 70, 1.2), "Void")
        g.item = record(i, p, m, (0, 0, -18), 26, deg=[-a for a in sw], ax="x", grab=[0, 0, 80])
        g.tube([(0, 0, -18), (0, 0, 40), (-3, 0, 70)], [5, 5, 4.2], "Clear", 8)
        g.mx = m @ move(-3, 0, 82) @ turn((0, 1, 0), 0)
        g.lathe([(17, -8), (18.5, -5), (18.5, 5), (17, 8)], "Clear", seg=26, axis="x", cap=(True, True))
        for x in (-4.5, 0, 4.5):
            g.lathe([(19.2, x - 1), (19.2, x + 1)], "KnobGrey", seg=26, axis="x", cap=(True, True))
        g.mats["GearLit"] = ("body", (255, 40, 30), .3, 0, LAMP)
        w = UV["white"]; g.lathe([(6, 17), (6, 20.5), (4, 22)], "GearLit", seg=14)
        RECORDS[-1]["lamp"] = "GEAR_HANDLE"
    elif look == "spade":                                # air refuelling door lever: grey hub, ivory blade
        g.lathe([(9, 0), (9, 3)], "DarkSteel", seg=18)
        g.item = record(i, p, m, (0, 0, 0), 20, deg=sw, ax="z", grab=[0, -18, 10])
        g.lathe([(11, 3), (11, 9), (9, 11)], "KnobGrey", seg=18)
        g.loft([[(x * a, y, z0 + z * b) for x, z in ((-1, 0), (1, 0), (1, 1), (0, 1.35), (-1, 1))] for y, a, z0, b in ((4, 4, 6, 6), (-10, 5, 7, 7), (-24, 8, 7, 7), (-34, 7, 7, 6), (-40, 2.5, 8, 3))], "Ivory", 50, flip=True)
    elif look == "receiver":                             # air refuelling door lever: an ivory grip that slides along its slot
        g.box((0, 0, .5), (6, 92, 1), "Void")
        for q in (-1, 1):
            g.box((q * 4, 0, .8), (1.6, 94, 1.6), "Bezel2")
        g.item = record(i, p, m, (0, 0, -52), 22, deg=[-a for a in sw], ax="x", grab=[0, 0, 70])
        g.box((0, 0, -20), (3, 8, 72), "Steel", 1)
        g.loft([[(x * a, y, 12 + z * b) for x, z in ((-1, 0), (1, 0), (1.1, .7), (.6, 1.15), (-.6, 1.15), (-1.1, .7))] for y, a, b in ((21, 4, 7), (17, 7, 10), (4, 7.5, 11), (-10, 6, 10), (-20, 4.5, 8), (-23, 2.5, 5))], "Ivory", 50, flip=True)
    elif look == "side":
        g.item = record(i, p, m, (0, -46, 0), 30, deg=[-a for a in sw], ax="x", grab=[0, 46, 12])
        side(g, i)
    elif look == "diseng":                               # canopy actuator lever on the wall, a ball on a cranked arm
        g.box((0, 0, .5), (96, 7, 1), "Void")
        g.item = record(i, p, m, (0, -14, 0), 20, deg=sw, ax="z", grab=[0, 66, 22])
        g.tube([(0, -14, 1), (0, 14, 5), (0, 40, 20), (0, 52, 22)], [3.5, 3.5, 3.2, 3], "Steel", 8)
        g.lathe([(2, -13), (9, -9.5), (13, 0), (9, 9.5), (2, 13)], "KnobGrey", (0, 64, 23), seg=18, smooth=70)
    elif look == "flap":
        g.box((0, 0, .5), (6, 42, 1), "Void")
        g.item = record(i, p, m, (0, 0, -14), 14, deg=[-a for a in sw], ax="x", grab=[0, 0, 34])
        g.box((0, 0, 8), (3, 9, 44), "DarkSteel", 1); g.box((0, 0, 32), (13, 15, 11), "KnobGrey", 3)
    elif look == "canopy":
        g.box((0, 0, 3), (24, 42, 6), "KnobBlack", 2)
        g.item = record(i, p, m, (0, 0, 2), 18, deg=[-a for a in sw], ax="x", grab=[0, 0, 26])
        g.box((0, 0, 15), (7, 9, 24), "KnobBlack", 2); g.box((0, 0, 30), (34, 13, 12), "KnobBlack", 4); g.quad((0, 0, 36.1), 30, 10, "Picture", UV["canopy_tag"])
        g.box((-14, 0, 30), (4, 13.6, 12.4), "Yellow", 1)
    elif look == "seat_arm":
        g.item = record(i, p, m, (0, -30, 2), 26, deg=sw, ax="x", grab=[0, 20, 6])
        g.box((0, 0, 8), (30, 78, 12), "Skin", 4); g.quad((0, 4, 14.1), 26, 60, "Picture", UV["arm_tag"])
    elif look == "ball":
        g.box((0, 0, .6), (5, 40, 1.2), "Void")
        g.item = record(i, p, m, (0, 0, -20), 16, deg=[-a for a in sw], ax="x", grab=[0, 0, 44])
        g.tube([(0, 0, -20), (0, 0, 36)], 2.4, "Steel", 8)
        g.lathe([(3, 34), (9, 38), (11.5, 45), (9, 52), (3, 56)], "KnobBlack", seg=16, smooth=60)


def side(g, i):
    """A flat handle standing against the edge of the pedestal, with its name down the front."""
    g.box((0, 0, 7), (12, 94, 10), "KnobBlack", 2.5)
    g.quad((0, 0, 12.05), 9, 64, "Picture", UV["words:" + i["id"]])
    if i["id"] == "aux_gear":                            # the button that frees it
        g.lathe([(5, 0), (5, 6), (3.5, 8)], "KnobGrey", (0, 53, 3), seg=14)


def pull(g, p, i, m):
    look = i["look"]
    if look == "fire":
        g.box((0, 0, .4), (74, 20, .8), "Void")
        g.item = record(i, p, m, (0, 0, 0), 22, slide_out=i["travel"])
        g.box((0, 0, 9), (76, 21, 16), "Black", 2); g.quad((0, 0, 17.05), 74, 20, "Picture", UV["fire"])
        g.box((-26, 0, -8), (5, 10, 20), "DarkSteel"); g.box((26, 0, -8), (5, 10, 20), "DarkSteel")
        g.mats["FireLit"] = ("body", (255, 26, 12), .3, 0, LAMP)
        g.lathe([(5, 17), (5, 19.6), (3.5, 20.6)], "FireLit", seg=14)
    elif look == "side":
        g.item = record(i, p, m, (0, 0, 0), 30, slide_out=i["travel"], grab=[0, 0, 12])
        side(g, i); g.box((0, 30, -18), (4, 8, 40), "Steel"); g.box((0, -30, -18), (4, 8, 40), "Steel")
    elif look == "loop":
        g.item = record(i, p, m, (0, 0, 0), 20, slide_out=i["travel"])
        pts = [(-13, 0, 2), (-15, 2, 26), (-10, 3, 36), (0, 3, 39), (10, 3, 36), (15, 2, 26), (13, 0, 2)]
        g.tube(pts, 4.2, "KnobGrey", 8)
        g.tube([(-8, 0, 4), (-8, 0, -40)], 2.4, "Steel", 8); g.tube([(8, 0, 4), (8, 0, -40)], 2.4, "Steel", 8)
    elif look in ("tee", "tee_s"):
        s = 1.0 if look == "tee" else .62
        g.lathe([(7 * s, 0), (7 * s, 3)], "DarkSteel", seg=14)
        g.item = record(i, p, m, (0, 0, 0), 24 * s + 3, slide_out=i["travel"])
        g.tube([(0, 0, -45 * s), (0, 0, 22 * s)], 3 * s, "Steel", 8)
        g.box((0, 0, 24 * s), (13 * s, 60 * s, 13 * s), "KnobGrey", 4 * s)
    elif look == "bar":                                  # emergency brake: a flat striped bar lying in its slot
        g.box((0, 0, .5), (12, 100, 1), "Void")
        g.item = record(i, p, m, (0, 0, 0), 30, slide_out=i["travel"])
        left = i["id"] == "emer_brake"; g.box((0, 0, 9), (15, 92, 12), "Black", 2); g.quad((0, 0, 15.05), 90, 13, "Picture", UV["bar_tag" if left else "jett_tag"], up=(-1 if left else 1, 0, 0), right=(0, 1 if left else -1, 0))
        g.box((0, -30, -14), (6, 10, 34), "Steel"); g.box((0, 30, -14), (6, 10, 34), "Steel")


THR = 165.0                                              # depth of the throttle hinge under the panel, mm


def throttle(g, p, i, m):
    s = -1 if i["id"] == "thr_l" else 1
    g.item = record(i, p, m, (0, 0, -THR), 34, throw=dict(depth=THR, off=-52, idle=-34, full=34), grab=[s * 18, 0, 92])
    g.box((0, 0, -20), (6, 26, 150), "DarkSteel", 1.5); g.box((0, 0, 58), (6.5, 22, 60), "Black", 2)
    # split grip: two large rounded halves side by side
    def ring(x, k):
        o = [(-30, 66), (-34, 80), (-31, 104), (-20, 115), (6, 117), (24, 110), (33, 94), (33, 78), (24, 66)]
        cy, cz = 0, 92
        return [(x, cy + (a - cy) * k, cz + (b - cz) * k) for a, b in o]
    w = 40
    rs = [ring(s * .8, .95), ring(s * 2.4, 1.0), ring(s * (w - 7), 1.0), ring(s * (w - 2), .93), ring(s * w, .8)]
    g.loft(rs, "Black", 45, flip=s > 0)
    face = lambda y, z: (s * (w * .55), y, z)
    if s > 0:                                            # right grip, front of it: three switches
        g.box((s * 24, -34.2, 92), (28, 3.2, 40), "Skin", 1)
        g.box((s * 24, -37, 101), (10, 6, 8), "White", 1.5); g.box((s * 24, -37, 84), (10, 6, 8), "White", 1.5)
        g.lathe([(5, 0), (5, 5), (3, 6.5)], "KnobGrey", (s * 10, -34, 108), seg=12, axis="z")
    else:
        g.box((s * 24, -34, 100), (12, 5, 9), "KnobGrey", 1.5); g.lathe([(6, 0), (6, 4), (4, 6)], "Red", (s * 24, 4, 116.5), seg=14)


# --- the airframe round the pilot ------------------------------------------------------------------------
def ribbed(g, pts, r):
    """A breathing hose: rings along a smooth curve."""
    P = [np.array(q) for q in pts]; fine = []
    for k in range(len(P) - 1):
        a, b, c, d = P[max(0, k - 1)], P[k], P[k + 1], P[min(len(P) - 1, k + 2)]
        for q in range(8):
            t = q / 8
            fine.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    fine.append(tuple(P[-1]))
    g.tube(fine, [r if k % 2 else r * .84 for k in range(len(fine))], "Rubber", 10)


def blank(g, at, w, h, tilt=0.0):
    """A plain black plate with its four screws; it costs no room in the artwork."""
    keep = g.mx
    g.mx = move(*at) @ turn((1, 0, 0), tilt)
    g.box((w / 2, -h / 2, -.002), (w - .001, h - .001, .004), "Plate", .0006)
    for x in (.007, w - .007):
        for y in (.007, h - .007):
            g.lathe([(.0034, 0), (.0028, .0010)], "DarkSteel", (x, -y, 0), 8)
    g.mx = keep


def shell(g):
    g.mx, g.item = np.eye(4), 0
    # main board behind the instruments
    x0, y0 = 80, 190
    z = 1.38 - y0 / 1600 - .40
    g.mx = move(x0 / 1600 - .52, (z - .4445) * .071 + .0042, z) @ turn((1, 0, 0), 86) @ np.diag([.001, .001, .001, 1])
    out = [(85, 805), (140, 530), (225, 425), (365, 238), (556, 226), (570, 190), (1058, 190), (1075, 262), (1312, 266), (1350, 478), (1506, 478), (1512, 810), (1310, 810), (1296, 752), (1240, 735), (950, 735), (938, 775), (706, 775), (700, 738), (478, 738), (474, 806)]
    f = lambda x, y: layout.F(x, y)
    pts = [(f(*q)[0], -f(*q)[1]) for q in out]; pts.reverse()
    if sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1] for k in range(len(pts))) < 0:
        pts.reverse()
    hs = [circle(f(810, 383)[0], -f(810, 383)[1], 44, 32), circle(f(520, 318)[0], -f(520, 318)[1], 24, 28)]
    g.prism(pts, -3, 0, "Skin", hs, bevel=.8)
    g.mx = np.eye(4)
    B = lambda a, b, mat, bv=0.0: g.box([(a[k] + b[k]) / 2 for k in range(3)], [abs(a[k] - b[k]) for k in range(3)], mat, bv)
    # floor and footwells
    B((-.29, -1.25, -.02), (.29, .34, 0), "Floor"); B((-.62, .012, -.02), (.62, .34, 0), "Floor"); g.add([(-.51, .34, 0), (.51, .34, 0), (.51, .34, .71), (.21, .34, .93), (-.21, .34, .93), (-.51, .34, .71)], [(0, 1, 2, 3, 4, 5)], "Void", 0)
    for s in (-1, 1):
        for k in range(9):                               # floor rivets
            g.lathe([(.004, 0), (.0025, .0015)], "DarkSteel", (s * .245, -.30 + k * .06, 0), 6)
        B((s * .13, .02, .0005), (s * .235, .30, .004), "SkinDark", .001)
    # consoles: the skin just under the panels, and their inner walls
    slope = [(.012, .4625), (-.3485, .3100), (-1.25, .3100)]
    slopeR = [(.004, .4600), (-.2590, .3160), (-.2600, .3100), (-1.25, .3100)]
    for s, prof, xi in ((-1, slope, .2795), (1, slopeR, .2745)):
        for a, b, pr in ((xi, .437, prof), (.437, .600, slope)):
            top = [(y, zz) for y, zz in pr]
            v = [(s * a, y, zz - .0032) for y, zz in top] + [(s * b, y, zz - .0032) for y, zz in top]
            n = len(top)
            g.add(v, [((k, k + 1, n + k + 1, n + k) if s > 0 else (k, n + k, n + k + 1, k + 1)) for k in range(n - 1)], "Skin", 0)
        if s > 0:                                          # the two halves slope differently: close the step between them
            h = lambda pr, y: float(np.interp(-y, [-q[0] for q in pr], [q[1] for q in pr])) - .0032
            ys = np.linspace(.004, -.352, 20)
            v = [(.437, y, h(prof, y)) for y in ys] + [(.437, y, h(slope, y)) for y in ys]
            n = len(ys)
            for flip in (False, True):
                g.add(v, [((k, k + 1, n + k + 1, n + k) if flip else (k, n + k, n + k + 1, k + 1)) for k in range(n - 1)], "Skin", 0)
        poly = [(y, zz - .0032) for y, zz in prof] + [(-1.25, 0), (.012, 0)]
        g.mx = move(s * xi, 0, 0) @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])
        g.prism(poly[::-1], -.004 if s < 0 else 0, 0 if s < 0 else .004, "Skin", bottom=True)
        g.mx = np.eye(4)
        g.tube([(s * xi, y, zz - .002) for y, zz in prof], .0045, "Bezel2", 6)
        for y in (-.06, -.20, -.36, -.56, -.78, -1.0):     # wall stiffeners and their screws
            top = np.interp(-y, [-q[0] for q in prof], [q[1] for q in prof])
            B((s * (xi - .006), y - .012, .02), (s * (xi - .0005), y + .012, top - .03), "Skin", .002)
            for q in (.05, .14, .23):
                g.lathe([(.004, 0), (.0025, .0018)], "DarkSteel", (s * (xi - .006), y, q), 6, axis="x" if s < 0 else "x")
        B((s * .437, .01, .25), (s * .60, .03, .4585), "SkinDark")
    # side walls, insulation blankets, canopy rails
    for s in (-1, 1):
        ys = np.linspace(.02, -1.25, 14); zs = np.linspace(.29, .69, 6)
        v, fc = [], []
        for a, y in enumerate(ys):
            for b, zz in enumerate(zs):
                puff = .012 * abs(math.sin(a * math.pi / 2)) * abs(math.sin(b * math.pi / 2)) + .008 * (a % 2) * (b % 2)
                puff = puff if b else -.004
                v.append((s * (.598 + .02 * b / 5 - puff), y, zz))
        nb = len(zs)
        for a in range(len(ys) - 1):
            for b in range(nb - 1):
                q = (a * nb + b, (a + 1) * nb + b, (a + 1) * nb + b + 1, a * nb + b + 1)
                fc.append(q if s > 0 else q[::-1])
        g.add(v, fc, "Quilt", 70)
        for y in (-.05, -.33, -.62, -.92, -1.2):
            B((s * .578, y - .011, .33), (s * .598, y + .011, .685), "SkinDark", .003)
        g.loft([[(s * (.590 + a), y, .690 + b) for a, b in ((-.032, 0), (-.026, .022), (-.004, .030), (.034, .030), (.034, -.012), (0, -.012))] for y in (.0, -.65, -1.28)], "Skin", 30, flip=s > 0)
        g.tube([(s * .565, -.02, .655), (s * .560, -.35, .660), (s * .565, -.70, .655)], .007, "Rubber", 8)      # oxygen hose and cable runs
        g.tube([(s * .575, .0, .60), (s * .570, -.5, .605), (s * .575, -1.1, .60)], .0045, "DarkSteel", 6)
        for y in (-.18, -.58, -.98):                       # canopy hooks
            B((s * .552, y - .018, .690), (s * .575, y + .018, .728), "Steel", .004)
    # the nose ahead of the panel: dark walls, and the deck under the side windows
    for s in (-1, 1):
        g.add([(s * .604, .03, 0), (s * .50, .34, 0), (s * .50, .34, .71), (s * .604, .03, .70), (s * .604, -.02, .70), (s * .604, -.02, 0)], [(0, 1, 2, 3), (5, 0, 3, 4)] if s < 0 else [(3, 2, 1, 0), (4, 3, 0, 5)], "SkinDark", 0)
        g.add([(s * .604, -.13, .703), (s * .40, .12, .808), (s * .205, .30, .94), (s * .15, .28, .93), (s * .36, .02, .80), (s * .56, -.10, .690)], [(0, 1, 4, 5), (1, 2, 3, 4)] if s > 0 else [(5, 4, 1, 0), (4, 3, 2, 1)], "Coaming", 50)
        g.add([(s * .47, .024, .45), (s * .604, .024, .45), (s * .604, .024, .70), (s * .43, .024, .80), (s * .36, .024, .80)], [(0, 1, 2, 3, 4)] if s < 0 else [(4, 3, 2, 1, 0)], "SkinDark", 0)
    # knee guard ahead of the left ejection handle, and the stowage box at the end of the right console
    g.mx = move(-.2755, 0, 0) @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])
    g.prism([(-.435, .24), (-.325, .24), (-.325, .355), (-.335, .378), (-.355, .388), (-.385, .385), (-.435, .345)], 0, .004, "SkinDark", bottom=True)
    g.mx = np.eye(4)
    LI, LO, RI, RO = (layout.LX, .146), (layout.LOX, .130), (layout.RX, .146), (layout.ROX, .130)
    for (x0, w), y1, h in ((LI, -.757, .088), (LI, -.846, .087), (LO, -.906, .015), (RI, -.2625, .0365), (RI, -.723, .040), (RI, -.805, .046), (RI, -.852, .046), (RO, -.8215, .037), (RO, -.8595, .0375)):
        blank(g, (x0, y1, layout.ZC), w, h)              # blank plates where nothing is fitted
    ribbed(g, [(-.310, -.967, .312), (-.310, -.968, .345), (-.300, -.965, .368), (-.280, -.950, .372), (-.262, -.925, .345), (-.255, -.90, .30)], .013)      # to the anti-G suit
    g.lathe([(.020, 0), (.020, .004), (.016, .006)], "DarkSteel", (-.310, -.967, layout.ZC), 18)
    ribbed(g, [(.322, -.784, .312), (.322, -.785, .345), (.312, -.790, .370), (.290, -.800, .376), (.268, -.820, .350), (.256, -.85, .30)], .013)              # oxygen
    g.lathe([(.020, 0), (.020, .004), (.016, .006)], "DarkSteel", (.322, -.784, layout.ZC), 18)
    g.lathe([(.013, 0), (.013, .003), (.008, .005), (.008, .009), (.005, .009), (.005, .003)], "DarkSteel", (.372, -.784, layout.ZC), 16)                      # intercom plug
    # utility light on its clip, with a coiled lead
    at = (-.532, -.952, .3475)
    g.lathe([(.004, -.030), (.013, -.029), (.0145, -.026), (.0145, .016), (.017, .018), (.017, .034), (.0145, .036)], "KnobBlack", at, 20, axis="x"); g.lathe([(.0145, .0345), (.004, .0350)], "Glass", at, 20, axis="x")
    g.lathe([(.015, 0), (.015, .005), (.006, .008), (.006, .022)], "DarkSteel", (at[0], at[1], layout.ZC), 14); B((at[0] - .008, at[1] - .016, .332), (at[0] + .008, at[1] + .016, .337), "Steel", .001)
    turns = 11
    g.tube([(-.560 - .0015 * q / 8 + .006 * math.cos(q * math.tau / 8), -.958 - .034 * q / (turns * 8), .328 + .006 * math.sin(q * math.tau / 8)) for q in range(turns * 8 + 1)], .0016, "Rubber", 5)
    # the lidded box at the end of the left console
    B((-.572, -1.103, .305), (-.284, -1.006, .322), "Frame", .004); B((-.576, -1.106, .322), (-.281, -1.003, .336), "Frame", .005); B((-.47, -1.006, .328), (-.38, -1.000, .342), "Steel", .002)
    B((.290, -1.20, .305), (.574, -.905, .352), "Frame", .004); B((.286, -1.204, .354), (.578, -.901, .368), "Frame", .005)
    for x in (.35, .51):
        B((x - .012, -.905, .335), (x + .012, -.897, .365), "Steel", .002)
    g.tube([(.40, -.98, .368), (.40, -.98, .385), (.40, -1.10, .385), (.40, -1.10, .368)], .004, "DarkSteel", 6)
    # pilot's side of the pedestal
    front = [(-.0135, .481), (-.0505, .3665), (-.053, .3625), (-.1375, .104), (-.138, 0), (.10, 0), (.10, .481)]
    for s in (-1, 1):
        g.mx = move(s * .087, 0, 0) @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])
        g.prism([(y, zz) for y, zz in front], -.004, .004, "Skin", bottom=True, bevel=0)
        g.mx = np.eye(4)
    fr = [(y + .0035, zz) for y, zz in front[:5]]
    g.add([(-.089, *q) for q in fr] + [(.089, *q) for q in fr], [(k, k + 1, 5 + k + 1, 5 + k) for k in range(4)], "Skin", 0)
    B((-.089, -.012, .474), (.089, .06, .479), "Skin")
    g.tube([(-.087, *q) for q in front[:5]], .004, "Skin", 6); g.tube([(.087, *q) for q in front[:5]], .004, "Skin", 6)
    # rudder pedals: ribbed treads on their arms, sliding together
    for s, nm in ((-1, "pedal_l"), (1, "pedal_r")):
        m = move(s * .182, .115, .235) @ turn((1, 0, 0), 62) @ np.diag([.001, .001, .001, 1])
        i = dict(id=nm, kind="pedal", name=("Left" if s < 0 else "Right") + " rudder pedal and wheel brake (hold)", start=0)
        g.item = record(i, None, m, (0, 0, 0), 50, ahead=[0, .04, 0])
        g.mx = m
        g.box((0, 0, 0), (118, 76, 8), "DarkSteel", 3)
        for k in range(6):
            g.box((0, -30 + k * 12, 5.5), (112, 5.5, 4), "Steel", 1.2)
        g.box((0, 42, 6), (124, 8, 16), "DarkSteel", 2); g.box((-s * 52, -70, -10), (9, 110, 14), "SkinDark", 2)
        g.mx = np.eye(4)
    g.item = 0
    glareshield(g); windscreen(g); hud(g); seat(g); stick(g); canopy(g)
    # bulkhead behind the seat
    B((-.60, -1.27, 0), (.60, -1.25, .72), "SkinDark"); B((-.30, -1.25, .3), (.30, -1.21, .72), "Skin", .01)


def lip(x):
    return float(np.interp(abs(x), [0, .285, .32, .36, .42, .48, .53, .565], [.957, .957, .935, .895, .80, .725, .688, .682]))


def glareshield(g):
    xs = sorted(set([round(s * q, 4) for s in (-1, 1) for q in (0, .06, .15, .24, .285, .305, .33, .36, .39, .42, .45, .48, .505, .53, .565)]))
    rings = []
    for x in xs:
        z = lip(x); a = abs(x)
        back = float(np.interp(a, [0, .20, .45, .565], [.31, .30, .10, .0]))
        y0 = -.062 + max(0, a - .30) * .08
        rings.append([(x, y0 + .004, z - .042), (x, y0, z - .038), (x, y0, z - .006), (x, y0 + .008, z), (x, y0 + .06, z + .008), (x, max(back, y0 + .09), z + .004), (x, max(back, y0 + .09), z - .02), (x, y0 + .075, z - .026), (x, y0 + .06, z - .042)])
    g.loft(rings, "Coaming", 50, flip=True)
    pts = [(x, -.063 + max(0, abs(x) - .30) * .08, lip(x) - .003) for x in xs]
    g.tube(pts, .0042, "Rubber", 6)
    for s in (-1, 1):                                    # side curtain from the hood down to the consoles
        B = [(s * .43, .0, .79), (s * .50, .0, .70), (s * .565, .0, .67), (s * .585, .015, .46), (s * .43, .015, .46)]
        g.add(B, [(0, 1, 2, 3, 4) if s < 0 else (4, 3, 2, 1, 0)], "Coaming", 0)


POST = [((.205, .30, .945), (.165, -.06, 1.415))]
BOW = [(.602, -.150, .70), (.600, -.140, .80), (.578, -.122, .93), (.530, -.102, 1.07), (.455, -.085, 1.20), (.345, -.070, 1.315), (.185, -.060, 1.400), (0, -.056, 1.428)]


def arch(half):
    return half + [(-x, y, z) for x, y, z in half[-2::-1]]


def bar(g, pts, w, d, mat, up=None):
    """A flat frame member along a line: w across the glass, d deep."""
    g.tube(pts, [w / 2] * len(pts), mat, 8, flat=d / w)


def windscreen(g):
    g.item = 0
    a = arch(BOW)
    prof = lambda p, o, i, y: (p[0] * o / 1.0 if False else p[0], p[1] + y, p[2])
    rings = []
    n = len(a)
    for k, p in enumerate(a):
        q0, q1 = np.array(a[max(0, k - 1)]), np.array(a[min(n - 1, k + 1)])
        t = (q1 - q0) / np.linalg.norm(q1 - q0); inn = np.cross(t, (0, 1, 0)); inn /= np.linalg.norm(inn)
        P = np.array(p)
        rings.append([tuple(P + inn * u + np.array((0, v, 0))) for u, v in ((-.012, -.030), (.018, -.030), (.024, -.022), (.024, .016), (.016, .026), (-.012, .026))])
    c = np.array((0, -.1, 1.0))
    fl = np.dot(np.cross(np.subtract(rings[0][1], rings[0][0]), np.subtract(rings[1][0], rings[0][0])), c - np.array(rings[0][0])) > 0
    g.loft(rings, "Skin", 30, flip=not fl)
    for s in (-1, 1):
        A, Bq = [np.array((s * q[0], q[1], q[2])) for q in POST[0]]
        g.tube([tuple(A), tuple((A + Bq) / 2 + np.array((0, .012, .012))), tuple(Bq)], [.017, .015, .017], "Skin", 8, flat=1.3)
        g.tube([tuple(A), (s * .40, .12, .815), (s * .60, -.13, .705)], [.014, .014, .016], "Skin", 8)
        v = [tuple(A), tuple((A + Bq) / 2 + np.array((0, .012, .012))), tuple(Bq)]
        side = [(s * p[0], p[1], p[2]) for p in BOW[:7]]
        g.add([v[0], v[1], v[2]] + side[::-1] + [(s * .40, .12, .815)], [(9, 0, 1, 7), (1, 6, 7), (1, 5, 6), (1, 4, 5), (1, 2, 3, 4), (7, 8, 9)] if False else [(0, 1, 10), (1, 7, 10), (7, 8, 10), (8, 9, 10), (1, 6, 7), (1, 5, 6), (1, 4, 5), (1, 3, 4), (1, 2, 3)], "Glass", 80)
        # stand-offs that carry the G meter, indexer, compass and refuel lights
        for zz, x in ((1.12, .176), (1.05, .174)):
            t = (zz - .945) / .47; g.tube([(s * x, .135, zz), (s * (.205 - .04 * t), .30 - .36 * t + .012, zz + .004)], .006, "DarkSteel", 6)
        g.box((s * .174, .155, 1.119), (.058, .056, .056), "KnobBlack", .005); g.box((s * .173, .168, 1.047), (.036 if s < 0 else .05, .03, .058), "KnobBlack", .004)
    A, Bq = np.array(POST[0][0]), np.array(POST[0][1]); mm = (A + Bq) / 2 + np.array((0, .012, .012))
    g.add([(-A[0], A[1], A[2]), (A[0], A[1], A[2]), tuple(mm), (-mm[0], mm[1], mm[2]), tuple(Bq), (-Bq[0], Bq[1], Bq[2])], [(0, 1, 2, 3), (3, 2, 4, 5)], "Glass", 60)
    g.tube([(-A[0], A[1], A[2]), (A[0], A[1], A[2])], .014, "Skin", 8)


HUD_C, HUD_W, HUD_H, HUD_T = (0, .095, 1.085), .150, .180, 62.0


def hud(g):
    g.item, g.mx = 0, np.eye(4)
    g.box((0, .10, .978), (.150, .22, .040), "KnobBlack", .008); g.box((0, .11, 1.004), (.120, .15, .016), "KnobBlack", .004)
    g.lathe([(.046, 1.010), (.046, 1.016), (.040, 1.0175)], "Bezel", (0, .12, 0), 28, cap=(False, False)); g.lathe([(.040, 1.0125), (.02, 1.0145)], "Glass", (0, .12, 0), 28)
    for s in (-1, 1):                                    # arms that hold the combiner glass
        g.loft([[(s * .078, y, z) for y, z in r] + [(s * .083, y, z) for y, z in r[::-1]] for r in ([(.02, .985), (.16, .985)], [(.055, 1.05), (.115, 1.05)], [(.120, 1.17), (.142, 1.17)])], "KnobBlack", 20, flip=s < 0)
    g.mx = move(*HUD_C) @ turn((1, 0, 0), HUD_T)
    g.quad((0, 0, 0), HUD_W, HUD_H, "Combiner", (0, 0, 1, 1))
    g.mx = np.eye(4)
    g.tube([(-.08, .1375, 1.166), (.08, .1375, 1.166)], .003, "KnobBlack", 6)


def seat(g):
    """ACES II: pan, back, headrest, side boxes, straps, and the two yellow handles."""
    g.item, g.mx = 0, np.eye(4)
    B = lambda a, b, mat, bv=0.0: g.box([(a[k] + b[k]) / 2 for k in range(3)], [abs(a[k] - b[k]) for k in range(3)], mat, bv)
    B((-.232, -1.0, .03), (.232, -.43, .20), "Skin", .012)
    for s in (-1, 1):
        B((s * .205, -1.02, .17), (s * .245, -.45, .305), "Skin", .014); B((s * .20, -1.16, .20), (s * .245, -.98, .98), "Skin", .012)
    pan = []
    for y, z, w in ((-.455, .205, .17), (-.45, .245, .185), (-.47, .272, .188), (-.60, .262, .192), (-.80, .262, .192), (-.93, .285, .19)):
        pan.append([(-w, y, z - .05), (-w, y, z - .008), (-w + .03, y, z), (0, y, z - .006), (w - .03, y, z), (w, y, z - .008), (w, y, z - .05)])
    g.loft(pan, "Cloth", 50, flip=False)
    back = []
    for z, y in ((.27, -.955), (.45, -.985), (.66, -1.02), (.86, -1.055), (.93, -1.075)):
        w = .175
        back.append([(-w, y - .06, z), (-w, y - .012, z), (-w + .035, y + .004, z), (0, y - .004, z), (w - .035, y + .004, z), (w, y - .012, z), (w, y - .06, z)])
    g.loft(back, "Cloth", 50, flip=True)
    B((-.20, -1.19, .20), (.20, -1.06, 1.10), "SkinDark", .01)
    g.loft([[(-w, y, z) for w, y in ((.13, -1.18), (.13, -1.10), (.08, -1.065))] + [(w, y, z) for w, y in ((.08, -1.065), (.13, -1.10), (.13, -1.18))] for z in (.95, 1.0, 1.17, 1.20)], "Cloth", 40, flip=True)
    for s in (-1, 1):                                    # pitot tubes that spread when the seat fires
        B((s * .150, -1.17, .92), (s * .195, -1.11, 1.17), "Skin", .008); B((s * .158, -1.16, 1.17), (s * .187, -1.12, 1.25), "DarkSteel", .006); g.lathe([(.009, 1.25), (.006, 1.29)], "Steel", (s * .1725, -1.14, 0), 10)
        B((s * .055, -1.069, 1.03), (s * .062, -1.063, 1.13), "Red", .001)
    for s in (-1, 1):                                    # shoulder and lap straps
        g.tube([(s * .07, -1.045, .95), (s * .09, -1.00, .80), (s * .11, -.965, .55), (s * .15, -.90, .33)], .020, "Quilt", 8, flat=.16)
        g.tube([(s * .19, -.90, .29), (s * .10, -.80, .285), (s * .03, -.74, .285)], .019, "Quilt", 8, flat=.16); g.box((s * .03, -.735, .29), (.045, .05, .014), "Steel", .004)
    for s, nm in ((-1, "eject_l"), (1, "eject_r")):      # ejection handles
        m = move(s * .222, -.440, .295) @ turn((1, 0, 0), 30) @ np.diag([.001, .001, .001, 1])
        i = dict(id=nm, kind="pull", name="EJECTION HANDLE: pull twice to eject", start=0, pos=["IN", "PULLED"], look="eject")
        g.item = record(i, None, m, (0, 0, 0), 48, slide_out=.05, grab=[0, 0, 85])
        g.mx = m @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])     # flat loop, standing fore and aft
        loop = lambda w, lo, hi, rt, rb: [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for cx, cy, r, a0 in ((w - rt, hi - rt, rt, 0), (-w + rt, hi - rt, rt, 90), (-w + rb, lo + rb, rb, 180), (w - rb, lo + rb, rb, 270)) for a in range(a0, a0 + 91, 15)]
        g.prism(loop(43, 0, 168, 40, 20), -6.5, 6.5, "Yellow", [loop(24, 24, 146, 22, 10)], bevel=2.5, bottom=True)
        g.mx = m
        g.quad((-s * 6.6, -33.5, 84), 62, 11, "Picture", UV["eject"], up=(0, s, 0), right=(0, 0, 1))
        g.mx, g.item = np.eye(4), 0


STICK = (0, -.375, .055)


def stick(g):
    g.item, g.mx = 0, np.eye(4)
    g.lathe([(.075, 0), (.072, .012), (.052, .030), (.050, .040), (.036, .055), (.034, .066)], "Rubber", (STICK[0], STICK[1], 0), 20)
    m = move(*STICK) @ np.diag([.001, .001, .001, 1])
    i = dict(id="stick", kind="stick", name="Control stick: tilt the phone, or drag it", start=0)
    g.item = record(i, None, m, (0, 0, 0), 38, grab=[0, 40, 420])
    g.mx = m
    g.tube([(0, 0, -20), (0, 0, 60)], 17, "DarkSteel", 14)
    g.lathe([(27, 40), (28, 46), (28, 60), (25, 66)], "White", seg=20); g.lathe([(25, 66), (26, 72), (26, 84), (22, 90)], "Steel", seg=20)
    path = [(0, 0, 80), (0, -8, 140), (-1, 0, 205), (-2, 22, 262), (-2, 38, 300)]
    g.tube(path, [19, 19, 18, 17.5, 18], "Black", 14)
    g.lathe([(20, 0), (21, 5), (21, 14), (18, 18)], "Brass", (-2, 36, 292), 16)
    # grip
    grip = []
    for z, cy, rx, ry in ((308, 40, 17, 20), (322, 41, 18, 22), (345, 42, 16.5, 20), (372, 43, 16, 19), (398, 44, 17.5, 21), (420, 46, 21, 26), (438, 48, 24, 29), (452, 48, 23, 28), (459, 48, 18, 23)):
        grip.append([(-2 + rx * math.cos(a), cy + ry * math.sin(a), z) for a in [q * math.tau / 18 for q in range(18)]])
    g.loft(grip, "Black", 60)
    g.lathe([(13, 0), (13, 3), (11, 7), (6, 10), (2, 10.8)], "Bezel", (-2, 46, 457), 18, smooth=60)       # trim hat
    g.mx = m @ move(-24, 38, 446) @ turn((0, 1, 0), -38); g.lathe([(10, -6), (10, 6), (8.5, 7)], "White", seg=16); g.lathe([(7.4, 7), (7.4, 11), (5.5, 12.4)], "Red", seg=16)
    g.mx = m; g.box((-2, 67, 408), (9, 9, 26), "Red", 3)                                                   # trigger
    g.box((-2, 62, 330), (13, 16, 40), "DarkSteel", 4)                                                     # nosewheel steering paddle
    g.box((-2, 23, 404), (12, 5, 12), "KnobGrey", 2)
    R = RECORDS[-1]
    spots = (("pickle", "WEAPON RELEASE button", (-32, 38, 455), 13), ("trim_hat", "TRIM switch: tap its side", (-2, 46, 468), 13), ("trigger", "GUN TRIGGER", (-2, 70, 408), 14), ("nws", "NOSEWHEEL STEERING button", (-2, 66, 330), 14))
    for nm, lab, at_, rr in spots:
        record(dict(id=nm, kind="spot", name=lab, start=0, pos=["OFF", "ON"]), None, m, at_, rr, on="stick")
    thr = next(r for r in RECORDS if r["id"] == "thr_r"); pn = next(p for p in layout.PANELS if p["id"] == "throttle"); ti = next(i for i in pn["items"] if i["id"] == "thr_r")
    fm = frame(pn) @ move(ti["u"], -ti["v"], 0)
    for nm, lab, at_, pos in (("speedbrake", "SPEED BRAKES: IN / HOLD / OUT", (24, -38, 101), ["IN", "HOLD", "OUT"]), ("mic", "MIC switch: transmit", (24, -38, 84), ["OFF", "ON"]), ("master_ext", "MASTER EXTERIOR LIGHTS", (10, -34, 112), ["ON", "OFF"])):
        record(dict(id=nm, kind="spot", name=lab, start={"speedbrake": 0, "mic": 0, "master_ext": 1}[nm], pos=pos), None, fm, at_, 11, on="thr_r")
    pn_l = next(i for i in pn["items"] if i["id"] == "thr_l")
    record(dict(id="dispense", kind="spot", name="CHAFF and FLARE button: throws them out", start=0, pos=["OFF", "ON"]), None, frame(pn) @ move(pn_l["u"], -pn_l["v"], 0), (-24, 4, 121), 11, on="thr_l")
    g.mx = np.eye(4)


def canopy(g):
    m = move(0, -1.36, .72)
    i = dict(id="canopy_shell", kind="canopy", name="Canopy", start=0)
    g.item = record(i, None, m @ np.diag([.001, .001, .001, 1]), (0, 0, 0), 1, ax="x", deg=[0, 48])
    g.mx = np.eye(4)
    front = [(x * 1.0, y - .062, z + .004) for x, y, z in BOW]
    secs = []
    for t in (0, .2, .42, .65, .85, 1.0):
        y = -.19 - t * 1.09
        k = 1 + .045 * math.sin(math.pi * min(1, t * 1.2)) - .20 * max(0, t - .5) ** 1.5
        secs.append([(x * (1 - .06 * t), y + (yy - front[0][1]) * (1 - t), .70 + (z - .704) * k) for x, yy, z in arch(front)])
    g.loft(secs, "Glass", 80, (False, False), close=False)
    for idx, w in ((0, .040), (len(secs) - 1, .05)):
        g.tube(secs[idx], w / 2, "Skin", 8, flat=.7)
    for s in (0, -1):
        g.tube([(q[s][0] * .985, q[s][1], .728) for q in secs], .019, "Skin", 8, flat=1.2)
    for s in (-1, 1):                                    # grab handles at the front frame
        g.tube([(s * .50, -.205, 1.05), (s * .475, -.225, 1.045), (s * .40, -.215, 1.155), (s * .415, -.195, 1.175)], .008, "Skin", 8)
    # rear view mirrors: one at the top of the frame, one on each side
    for c, a in (((0, -.150, 1.386), 0), ((.468, -.166, 1.148), -56), ((-.468, -.166, 1.148), 56)):
        g.mx = move(*c) @ turn((0, 1, 0), -a) @ turn((1, 0, 0), 84)
        g.box((0, 0, 0), (.176, .056, .012), "KnobBlack", .006); g.quad((0, 0, .0062), .164, .046, "Mirror")
        g.box((0, .024, -.014), (.05, .014, .030), "DarkSteel", .002)
        g.mx = np.eye(4)
    g.item = 0


# --- baked shading ---------------------------------------------------------------------------------------------
_tree = None


def _shade(job):
    P, N, dirs, reach = job
    out = np.ones(len(P), np.float32)
    cast = _tree.ray_cast
    for k in range(len(P)):
        n = N[k]
        a = np.cross(n, (0, 0, 1.0) if abs(n[2]) < .9 else (1.0, 0, 0)); a /= np.linalg.norm(a) + 1e-12; b = np.cross(n, a)
        D = dirs[:, :1] * a + dirs[:, 1:2] * b + dirs[:, 2:] * n
        o = tuple(P[k] + n * .0006)
        occ = 0.0
        for d in D.tolist():
            h = cast(o, d, reach)[3]
            if h is not None:
                occ += 1 - (h / reach) ** .8 * .75
        out[k] = 1 - occ / len(D)
    return out


def occlusion(rows, near=False):
    global _tree
    P, N = rows[:, :3], rows[:, 3:6]
    solid = rows[:, 13] < 99
    _tree = BVHTree.FromPolygons(P.tolist(), np.arange(len(P)).reshape(-1, 3).tolist(), all_triangles=True)
    key, inv = np.unique(np.round(np.hstack([P * 1500, N * 6])), axis=0, return_inverse=True); inv = inv.reshape(-1)
    first = np.zeros(len(key), int); first[inv[::-1]] = np.arange(len(P))[::-1]
    r = np.random.default_rng(3); n = 36
    u, v = (np.arange(n) + .5) / n, (np.arange(n) * .618034) % 1
    dirs = np.stack([np.sqrt(u) * np.cos(v * math.tau), np.sqrt(u) * np.sin(v * math.tau), np.sqrt(1 - u)], 1)
    jobs = [(P[first[c]], N[first[c]], dirs, .22) for c in np.array_split(np.arange(len(key)), 64)]
    with mp.get_context("fork").Pool(4) as pool:
        ao = np.concatenate(pool.map(_shade, jobs))
    print(f"  shading baked at {len(key)} points, mean {ao.mean():.2f}")
    return ao[inv]


def main():
    os.makedirs(f"{ROOT}/models/a10", exist_ok=True)
    print("artwork"); artwork()
    atlas.im.save(f"{ROOT}/models/a10/a10_cockpit.png")
    w = UV["white"]
    g = Geo(MATS, ((w[0] + w[2]) / 2, (w[1] + w[3]) / 2))
    print("controls"); controls(g)
    n0 = g.tris; print("airframe"); shell(g); print(COUNT, n0 - sum(COUNT.values()), g.tris - n0)
    meshes = {k: np.concatenate(v) for k, v in g.out.items()}
    body = split_long(meshes["body"], .13)
    ao = occlusion(body)
    glow = np.floor(body[:, 13]) == LAMP
    kind = np.floor(body[:, 13]); soft = .30 + .70 * np.clip(ao * 1.15, 0, 1) ** .8
    body[:, 8:11] *= np.where(glow, 1, np.where(kind.astype(int) % 7 > 0, np.where(kind == SHELL, soft, .55 + .45 * soft), soft))[:, None]
    meshes["body"] = body
    write_glb(f"{ROOT}/models/a10/a10_cockpit.glb", meshes)
    ids = {}
    for n, r in enumerate(RECORDS):
        assert r["id"] not in ids, r["id"]
        ids[r["id"]] = n + 1
    json.dump(dict(eye=[0, 1.10, .66], hud=dict(c=[HUD_C[0], HUD_C[2], -HUD_C[1]], w=HUD_W, h=HUD_H, tilt=HUD_T), lights=layout.LIGHTS, items=RECORDS),
              open(f"{ROOT}/data/cockpits/a10.json", "w"), separators=(",", ":"))
    print(len(RECORDS), "moving parts,", sum(1 for r in RECORDS if r.get("pos") or r["kind"] in ("knob", "button", "wheel", "throttle")), "controls to touch")


if __name__ == "__main__":
    main()
