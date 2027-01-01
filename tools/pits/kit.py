"""The cockpit builder: turns a layout (sheet.py) into metal, one picture and the game's table.

Every aircraft with a full cockpit has a layout and a small build script; this holds what they share.
In the game one shader moves every switch, needle and drum, so a whole cockpit draws in a handful of
calls: each moving part has a number, and its place is looked up from a small table.

    kit.start(LIGHTS); kit.artwork(...); g = kit.geo(); kit.controls(g); ...; kit.write(g, ...)
"""
import json
import math
import multiprocessing as mp
import os
import bpy  # noqa: F401  (brings mathutils)
import numpy as np
from mathutils.bvhtree import BVHTree
import art
import sheet
from geo import Geo, circle, move, split_long, turn, write_glb

LAMP, SHELL, TAPE = 7, 8, 9
GREY, DARK = (124, 130, 132), (50, 51, 52)
# name: surface, colour, roughness, metal, class
MATS = dict(
    Skin=("body", GREY, .62, 0, SHELL), SkinDark=("body", (62, 67, 72), .7, 0, SHELL), Black=("body", (42, 42, 43), .55, 0, SHELL), Coaming=("body", (19, 19, 20), .95, 0, SHELL),
    Floor=("body", (104, 112, 118), .6, .2, SHELL), Quilt=("body", (158, 158, 146), .95, 0, SHELL), Cloth=("body", (78, 80, 66), .97, 0, SHELL), Frame=("body", (74, 84, 80), .6, 0, SHELL), Void=("body", (6, 6, 7), .95, 0, 0),
    Plate=("body", DARK, .55, 0, 0), Steel=("body", (176, 172, 160), .34, .85, 0), DarkSteel=("body", (84, 82, 78), .42, .8, 0), KnobGrey=("body", (150, 162, 172), .5, 0, 0), KnobBlack=("body", (38, 38, 38), .42, 0, 0),
    White=("body", (232, 230, 218), .5, 0, 0), Red=("body", (176, 26, 22), .42, 0, 0), Green=("body", (40, 120, 60), .45, 0, 0), Yellow=("body", (250, 206, 24), .5, 0, SHELL), Bezel=("body", (22, 22, 23), .38, .2, 0), Bezel2=("body", (150, 156, 160), .42, .5, 0),
    Rubber=("body", (20, 20, 21), .9, 0, 0), Picture=("body", (255, 255, 255), .6, 0, 0), Lit=("body", (255, 255, 255), .35, 0, LAMP), Clear=("body", (196, 200, 196), .18, 0, 0), Mirror=("body", (205, 214, 222), .05, 1.0, 0), Ivory=("body", (206, 200, 178), .4, 0, 0), Brass=("body", (150, 120, 70), .4, .8, 0),
    Glass=("glass", (190, 215, 205), .05, 0, 0), Combiner=("hud", (120, 200, 150), .03, 0, 0), Screen=("screen", (255, 255, 255), .2, 0, 0), Rwr=("scr_rwr", (255, 255, 255), .2, 0, 0), Tvm=("scr_tvm", (255, 255, 255), .2, 0, 0), Ins=("scr_ins", (255, 255, 255), .2, 0, 0))

atlas = None
LIGHTS = []
UV = {}
LOOKS = {}                      # look -> the same for levers of a shape of their own
KINDS = {}                      # kind -> builder(g, p, i, m) for parts one aircraft alone has


def start(lights, height=art.SIZE):
    """lights: the lighting circuits, the first one unlit (six at most). height: of the picture."""
    global atlas
    atlas = art.Atlas(height)
    LIGHTS[:] = lights
    MATS["Pic_"] = ("body", (255, 255, 255), .55, 0, 0)                      # a panel without lighting
    for n, s in enumerate(lights):
        if s:
            MATS["Pic_" + s] = ("body", (255, 255, 255), .55, 0, n)      # artwork that glows with its lighting circuit
            MATS["Ink_" + s] = ("body", (236, 236, 226), .5, 0, n)       # needles


def picture(key, im, pad=4):
    atlas.later(im, lambda r, k=key: UV.__setitem__(k, r), pad)


def artwork(extra=None):
    """extra: adds the pictures only this aircraft needs."""
    for p in sheet.PANELS:
        picture("panel:" + p["id"], art.draw_panel(p))
        for i in p["items"]:
            k = i["kind"]
            if k == "lamp":
                picture("sprite:" + i["id"], art.legend(i["w"], i["h"], i["legend"] or "", i.get("size"), i.get("bg", (16, 16, 16))))
            elif k == "button" and i["legend"]:
                dark = sum(i["col"]) < 200
                picture("sprite:" + i["id"], art.legend(i["w"], i["h"], i["legend"], None, i["col"] if dark else (178, 176, 162), (232, 232, 222) if dark else (24, 24, 24)))
            elif k == "flag":
                picture("sprite:" + i["id"], art.tag(i["w"], i["h"], [i["legend"]], (214, 70, 24), (20, 20, 20)))
            elif k in ("drum", "wheel", "digit"):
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
    if extra:
        extra()
    atlas.pack()


# --- controls -----------------------------------------------------------------------------------------
RECORDS, COUNT = [], {}


CARRIERS = {}                   # name -> number: moving parts that carry others (a collective with its switches)


def carrier(id, name, m, deg, ax="x", drive=None):
    """A lever that whole panels ride on: panel(..., rides=id). deg: its turn at 0 and at 1."""
    CARRIERS[id] = record(dict(id=id, kind="carrier", name=name, drive=drive or id), None, m, deg=list(deg), ax=ax)
    return CARRIERS[id]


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
    if p and p.get("rides"):
        d["rides"] = p["rides"]
    d.update(kw)
    RECORDS.append(d)
    return len(RECORDS)


def controls(g):
    for p in sheet.PANELS:
        fm = frame(p)
        pic = "Pic_" + p["light"]; ink = "Ink_" + p["light"]
        w, h, u4 = p["w"], p["h"], UV["panel:" + p["id"]]
        uvf = lambda x, y, u4=u4, w=w, h=h: (u4[0] + (u4[2] - u4[0]) * x / w, u4[1] + (u4[3] - u4[1]) * -y / h)
        g.item, g.mx = 0, fm
        g.home = CARRIERS[p["rides"]] if p.get("rides") else 0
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
    g.home = 0


def one(g, p, i, m, pic, ink, k, sp):
    if i.get("z"):                                       # stands on top of another knob
        m = m @ move(0, 0, i["z"])
    g.mx, g.item = m, 0
    if k == "toggle":
        side, tip = i["side"], i["tip"]
        n = len(i["pos"])
        ang = [-24, 24] if n == 2 else [-24, 0, 24]
        if i.get("thin"):                               # a plain tapered lever, for cockpits with very many of them
            g.lathe([(4.2, 0), (4.2, 1.8), (2.8, 2.4), (2.6, 4.0)], "DarkSteel", seg=6, smooth=20)
            g.item = record(i, p, m, (0, 0, 2.5), 9.5, deg=ang, ax="y" if side else "x")
            g.lathe([(1.5, 2), (2.2, 15.4), (1.2, 17)], {"red": "Red", "white": "White"}.get(tip, "Steel"), seg=8, smooth=70)
            return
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
            top = {"red": "Red", "guard": "Red", "green": "Green", "white": "White"}.get(tip, "Steel")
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
        for s in (-1, 1) if not i.get("bare") else ():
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
    elif k == "digit":
        chars = i["chars"]; s = UV[f"strip:{i['w']}:{i['h']}:{chars}"]; dv = (s[3] - s[1]) / (len(chars) + 2)
        g.item = record(i, p, m, (0, 0, 0), 4, dv=round(dv, 6))
        g.quad((0, 0, .3), i["w"], i["h"], lit(i["glow"], .02), (s[0], s[1] + dv, s[2], s[1] + 2 * dv))
    elif k == "tape":
        n, w, h, cal = i["n"], i["w"], i["h"], i["cal"]
        at = lambda f: art.at([(b, a) for a, b in cal], f)
        g.item = record(i, p, m, (0, 0, 0), 5)
        above, below = g.item, None
        if i["low_off"] is not None:                     # the lamps under the normal range go out once it is reached
            below = record(dict(i, id=i["id"] + "_low"), p, m, (0, 0, 0), 5, off_from=i["low_off"])
        for q in range(n):
            f = (q + .5) / n; x = at(f)
            g.item = below if below and x < i["low_off"] else above
            col = next((c for lo, hi, c in i["bands"] if lo <= x <= hi), i["bands"][-1][2])
            g.quad((0, (f - .5) * h, .3), w, h / n * .72, lit(col, f))
    elif k == "flag":
        g.item = record(i, p, m, (0, 0, 0), 4)
        g.quad((0, 0, 3.4), i["w"], i["h"], "Picture", UV[sp])
    elif k == "screen":
        w, h, mt = i["w"], i["h"], "Screen" if i.get("region") else i["id"].capitalize()
        R = i.get("region") or (0, 0, 1, 1)
        spot = lambda x, y: (R[0] + (R[2] - R[0]) * (.5 + x / w), R[1] + (R[3] - R[1]) * (.5 - y / h))
        if i["round"]:
            r = i["r"]
            pts = circle(0, 0, r, 48); g.disc((0, 0, .5), r, mt, spot, 48)
            g.lathe([(r + 3, 0), (r + 3, 3), (r + 2, 4), (r, 4), (r - .6, .5)], "Bezel", seg=48, cap=(False, False))
        else:
            r, seg = i["r"], 5
            pts = [(sx * (w / 2 - r) + r * math.cos(a), sy * (h / 2 - r) + r * math.sin(a)) for sx, sy, b in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)) for a in [(b + q / seg) * math.pi / 2 for q in range(seg + 1)]]
            g.prism(pts, 0, .5, "Bezel", uvf=spot, top=mt)
            big = [(x * (1 + 5 / w), y * (1 + 5 / h)) for x, y in pts]
            g.loft([[(*q, 0) for q in big], [(*q, 2.6) for q in big], [(*q, 2.6) for q in pts], [(*q, .5) for q in pts]], "Bezel", 30, (False, False))
        record(i, p, m, (0, 0, 0), min(w, h) / 2)
    elif k == "adi_ball" and i.get("ratio"):
        dome(g, p, i, m, pic)
    elif k in ("adi_ball", "sai_ball"):
        r = i["r"]; R = r * 1.12; z = -math.sqrt(R * R - r * r * .90) - 2.0
        g.lathe([(r + 3.4, 0), (r + 3.4, 2.6), (r + 2, 3.8), (r, 3.8), (r, -8), (r * .985, -8)], "Bezel", seg=40, cap=(False, False))
        g.item = record(i, p, m, (0, 0, z), r * .8)
        b = UV["ball"]; rows, cols = i.get("mesh", (24, 48)); v, uv, f = [], [], []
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
        if i.get("plain"):                               # needles only, and a mark at the top
            g.add([(-2.5, r + 1, 3.2), (2.5, r + 1, 3.2), (0, r - 4.5, 3.2)], [(0, 2, 1)], "White", 0)
            return
        g.box((0, 0, 1.4), (1.2, 13, .5), "White"); g.box((0, 1.5, 1.4), (14, 1.2, .5), "White"); g.box((0, -5, 1.4), (6, 1, .5), "White")
        g.add([(-2.5, r + 1, 3.2), (2.5, r + 1, 3.2), (0, r - 4.5, 3.2)], [(0, 2, 1)], "White", 0)
    elif k == "compass":
        r = i["r"]; b = UV["band"]
        g.lathe([(r + 3, 0), (r + 3, 12), (r + 1, 14), (r - 2, 14), (r - 2, 1)], "Bezel", seg=28, cap=(False, False)); g.disc((0, 0, 1), r - 2, "Void")
        n, R = 36, min(r - 4.5, 16)
        z = 12 - R                                       # a round card about its own axis, so it stays behind the line on every heading
        g.item = record(i, p, m, (0, 0, z), r)
        v = [(R * math.sin(a), y, z + R * math.cos(a)) for y in (-7, 7) for a in [math.pi + q * math.tau / n for q in range(n + 1)]]        # begins at its seam, at the back
        uv = [(b[0] + (b[2] - b[0]) * (1 - q / n), b[t]) for t in (3, 1) for q in range(n + 1)]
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
    elif k in KINDS:                                     # something only this aircraft has
        KINDS[k](g, p, i, m)
    else:
        raise ValueError(k)


def dome(g, p, i, m, pic):
    """An attitude ball seen through a window: only the slice of a large ball that can come into view."""
    r = i["r"]; R = r * i["ratio"]; b = UV["ball"]
    z = -math.sqrt(R * R - r * r) - 5.6; top = z + R
    g.lathe([(r + 3.4, 0), (r + 3.4, top + 1), (r + 2, top + 2.4), (r, top + 2.4), (r, -5.8)], "Bezel", seg=48, cap=(False, False))
    g.item = record(i, p, m, (0, 0, z), r * .8)
    rows, cols = 26, 8; wide = 1.25 * math.asin(r / R) + .12
    v, uv = [], []
    for a in range(rows + 1):
        for c in range(cols + 1):
            la, lo = math.pi / 2 - a / rows * math.pi, (c / cols * 2 - 1) * wide
            v.append((R * math.cos(la) * math.sin(lo), R * math.sin(la), z + R * math.cos(la) * math.cos(lo)))
            uv.append((b[0] + (b[2] - b[0]) * (.25 + lo / math.tau), b[1] + (b[3] - b[1]) * a / rows))
    g.add(v, [(a * (cols + 1) + c, (a + 1) * (cols + 1) + c, (a + 1) * (cols + 1) + c + 1, a * (cols + 1) + c + 1) for a in range(rows) for c in range(cols)], pic, 60, uv)
    g.item = 0
    if i.get("bare"):                                    # its little aeroplane is a part of its own
        return
    for s in (-1, 1):
        g.box((s * r * .46, 0, top + .8), (r * .34, r * .04, .6), "Yellow"); g.box((s * r * .30, -r * .05, top + .8), (r * .04, r * .12, .6), "Yellow")
    g.box((0, 0, top + .8), (r * .05, r * .05, .6), "Yellow")


def needle(g, p, i, m, ink):
    r, look = i["r"], i["look"]
    L = r * i["length"]
    kw = {}
    if i.get("slide"):
        kw = dict(slide_mm=[c * r * .8 / 1000 for c in i["slide"]])
    up = {"bar_h": 4.4, "bar_v": 4.9, "ball": 2.2, "bug": 1.9, "course": 1.0}.get(look, -1.9)
    if i["id"] == "adi_bank":
        up = 4.0
    up = i.get("up") or up
    if i["id"] in ("hsi_brg",):
        up = 3.2
    if look == "small" and not i.get("bare"):
        up = -2.7
    g.item = record(i, p, m, (0, 0, 0), max(4, r * .8), **kw)
    if look == "bar_h":
        g.box((0, 0, up), (L * 2, 1.1, .4), i.get("col", ink))
    elif look == "bar_v":
        g.box((0, 0, up), (1.1, L * 2, .4), i.get("col", ink))
    elif look == "ball":
        g.lathe([(3.2, up - .5), (3.2, up + .6), (2, up + 1.4)], "KnobBlack", seg=14)
    elif look == "tick":
        g.add([(-2.6, r - 7, up), (2.6, r - 7, up), (0, r - .5, up)], [(0, 1, 2)], ink, 0)
    elif look in ("single", "double", "double_s"):       # the needles of a radio compass: one bar or two
        x = 0 if look == "single" else r * (.055 if look == "double" else .10)
        for q in ((0,) if not x else (-x, x)):
            g.box((q, 0, up), (max(.9, r * .035), L * 1.62 if look != "double_s" else L * 1.1, .4), ink)
        g.add([(-r * .11, L * .78, up + .2), (r * .11, L * .78, up + .2), (0, L, up + .2)], [(0, 1, 2)], ink, 0)
        g.lathe([(r * .09, up), (r * .09, up + 1.0), (r * .06, up + 1.4)], "KnobBlack", seg=14)
    elif look == "bug":
        g.box((-2.6, r - 2.5, up + .5), (2.6, 4.5, 1), "Yellow"); g.box((2.6, r - 2.5, up + .5), (2.6, 4.5, 1), "Yellow")
    elif look == "course":
        g.box((0, r * .62, up), (1.6, r * .5, .4), ink); g.add([(-4, r * .72, up + .2), (4, r * .72, up + .2), (0, r * .98, up + .2)], [(0, 1, 2)], ink, 0); g.box((0, -r * .7, up), (1.6, r * .45, .4), ink)
    else:
        w = max(.7, r * (.045 if look != "small" else .06))
        g.prism([(-w * .9, -L * .22), (w * .9, -L * .22), (w * 1.25, L * .55), (w * .9, L * .72), (0, L), (-w * .9, L * .72), (-w * 1.25, L * .55)], up, up + .5, ink)
        g.lathe([(w * 2.4, up), (w * 2.4, up + 1.0), (w * 1.6, up + 1.4)], "KnobBlack", seg=14)


def lit(col, at):
    """A lamp that lights once its part's brightness reaches `at` (0..1)."""
    nm = "Lit%d_%d_%d_%d" % (*(round(c * 255) for c in col), round(at * 1000))
    MATS.setdefault(nm, ("body", tuple(round(c * 255) for c in col), .4, at, TAPE))
    return nm


def lever(g, p, i, m):
    look, sw = i["look"], list(i["swing"])
    if look in LOOKS:
        return LOOKS[look](g, p, i, m)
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
    if look in LOOKS:
        return LOOKS[look](g, p, i, m)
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
        if i.get("across"):                              # lying from side to side; a fire handle glows
            g.box((0, 0, 24 * s), (66 * s, 14 * s, 14 * s), "KnobBlack", 4 * s)
            if i.get("lamp"):
                g.mats["FireLit"] = ("body", (255, 26, 12), .3, 0, LAMP); g.box((0, 0, 31 * s), (50 * s, 9 * s, 1.2), "FireLit")
            return
        g.box((0, 0, 24 * s), (13 * s, 60 * s, 13 * s), "KnobGrey", 4 * s)
    elif look == "bar":                                  # emergency brake: a flat striped bar lying in its slot
        g.box((0, 0, .5), (12, 100, 1), "Void")
        g.item = record(i, p, m, (0, 0, 0), 30, slide_out=i["travel"])
        left = i["id"] == "emer_brake"; g.box((0, 0, 9), (15, 92, 12), "Black", 2); g.quad((0, 0, 15.05), 90, 13, "Picture", UV["bar_tag" if left else "jett_tag"], up=(-1 if left else 1, 0, 0), right=(0, 1 if left else -1, 0))
        g.box((0, -30, -14), (6, 10, 34), "Steel"); g.box((0, 30, -14), (6, 10, 34), "Steel")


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


def geo():
    w = UV["white"]
    return Geo(MATS, ((w[0] + w[2]) / 2, (w[1] + w[3]) / 2))


SOFTEN = 1.0                  # below 1 the baked shade is lighter (the colours are squared in the shader)


GODOT = dict(glb=("scene", "PackedScene", """meshes/ensure_tangents=false
meshes/generate_lods=false
meshes/create_shadow_meshes=false
meshes/force_disable_compression=true
animation/import=false
gltf/naming_version=2"""), png=("texture", "CompressedTexture2D", """compress/mode=2
mipmaps/generate=true
detect_3d/compress_to=0"""))


def import_settings(path):
    """A new cockpit's files: tell Godot how to take them in (small textures, part numbers kept exactly)."""
    if not os.path.exists(path + ".import"):
        a, b, c = GODOT[path.rsplit(".", 1)[1]]
        with open(path + ".import", "w") as f:
            f.write(f'[remap]\n\nimporter="{a}"\ntype="{b}"\n\n[deps]\n\nsource_file=""\n\n[params]\n\n{c}\n')


def write(g, model, data, cell=.13, **about):
    """Bakes the shading in and writes <model>.glb, <model>.png and the table `data`."""
    atlas.im.save(model + ".png")
    meshes = {k: np.concatenate(v) for k, v in g.out.items()}
    body = split_long(meshes["body"], cell)
    ao = occlusion(body)
    kind = np.floor(body[:, 13])
    glow = (kind == LAMP) | (kind == TAPE)
    soft = .30 + .70 * np.clip(ao * 1.15, 0, 1) ** .8
    if SOFTEN != 1.0:
        soft = soft ** SOFTEN
    lit = (kind > 0) & (kind < LAMP)
    body[:, 8:11] *= np.where(glow, 1, np.where((kind == SHELL) | ~lit, soft, .55 + .45 * soft))[:, None]
    meshes["body"] = body
    write_glb(model + ".glb", meshes)
    import_settings(model + ".glb"); import_settings(model + ".png")
    ids = {}
    for n, r in enumerate(RECORDS):
        assert r["id"] not in ids, r["id"]
        ids[r["id"]] = n + 1
    with open(data, "w") as f:
        json.dump(dict(**about, lights=LIGHTS, items=RECORDS), f, separators=(",", ":"))
    print(len(RECORDS), "moving parts,", sum(1 for r in RECORDS if r.get("pos") or r["kind"] in ("knob", "button", "wheel", "throttle")), "controls to touch")
