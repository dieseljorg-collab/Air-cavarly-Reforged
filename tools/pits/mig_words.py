"""The words the MiG-21's and MiG-23's layouts add to sheet.py and soviet_words.py: turquoise boards, slim toggles between
wire loops, jewel lamps, the little turquoise lights beside the dials. (The parts are in mig_parts.py.)"""
import math

import sheet
from sheet import AMB, GRN, RED_, button, cur, item, text
from sheet import toggle as _toggle
from soviet_words import TG

TEAL, BLK, IVORY, WHT = (42, 92, 98), (31, 32, 33), (222, 220, 206), (1, .95, .80)
YEL, G_ARC, R_ARC, B_ARC = (230, 196, 52), (60, 160, 84), (206, 44, 34), (60, 120, 206)
ON = ["ON", "OFF"]


def toggle(id, u, v, name, pos=None, start=1, plate=None, tip="ivory", loop=False, size=1.7, ends=False, drop=17, side=False, **kw):
    """A slim lever with its name on a black plate above it. loop: a wire loop stands at its right (2: at both sides).
    ends: the settings' own names stand above and below too."""
    pos = pos or ON
    _toggle(id, u, v, name, pos, start, side=side, hide=True, tip=tip, **kw)
    cur()["items"][-1]["thin"] = tip not in ("guard", "wide")
    if plate:
        TG(u, v - drop - (4 if ends and not side else 0), plate, size)
    if ends and side:
        TG(u - 13, v, pos[0], size); TG(u + 13, v, pos[-1], size)
    elif ends:
        TG(u, v - 12, pos[0], size); TG(u, v + 12, pos[-1], size)
    if loop:
        hoop(u + 9, v)
    if loop == 2:
        hoop(u - 9, v)


def hoop(*pts):
    """The wire loops that keep a sleeve from catching a switch: u, v pairs."""
    cur().setdefault("hoops", []).extend(zip(pts[::2], pts[1::2]))


def lights(*pts):
    """The turquoise caps of the little lights that shine on the panel: points u, v."""
    cur().setdefault("lights", []).extend(pts)


def jewel(id, u, v, glow, name, r=4.6):
    """A signal lamp under a coloured glass, in a ribbed collar."""
    item("domelamp", id, u, v, name, r=r, glow=glow)
    cur().setdefault("collars", []).append((u, v, r))


def capbut(id, u, v, name, r=6, col=TEAL, **kw):
    """A round push button, turquoise, brown or red."""
    button(id, u, v, name, r * 2, r * 2, None, None, "round", col, **kw)


def lampset(ids, u, v, w, h, cols, du, dv, size=2.6, bg=(30, 31, 31)):
    """A block of signal lamps, row by row: (id, words, colour, name)."""
    for k, (i, s, c, n) in enumerate(ids):
        sheet.lamp(i, u + du * (k % cols), v + dv * (k // cols), w, h, s, c, n, size); cur()["items"][-1]["bg"] = bg


def rivets(*pts, r=3.0):
    cur().setdefault("rivets", []).extend((u, v, r) for u, v in pts)


def ring(n, r, u, v, a0=0.0):
    """n points round a circle."""
    return [(u + r * math.cos(a0 + k * math.tau / n), v + r * math.sin(a0 + k * math.tau / n)) for k in range(n)]
