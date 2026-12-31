"""The words Soviet jets' cockpit layouts add to sheet.py: planes at any angle, black name plates, round lamps, pointers
beside a scale, the pale push buttons."""
import math

import numpy as np
from sheet import button, cur, item, line, panel, text  # noqa: F401


def pose(r, u):
    """tilt / turn / spin of a panel with r to its right and u up it."""
    n = np.cross(r, u)
    tilt = math.acos(max(-1, min(1, n[2])))
    return dict(tilt=math.degrees(tilt), turn=math.degrees(math.atan2(n[0], -n[1])), spin=math.degrees(math.atan2(r[2], u[2])))


class Face:
    """A plane in the cockpit. o: its upper left corner; turn: degrees its right edge swings forward (a panel on the
    left that looks at the pilot turns by plus something, one on the right by minus); lean: degrees it leans back."""

    def __init__(self, o, turn, lean):
        t, q = math.radians(turn), math.radians(lean)
        self.o = np.array(o, float)
        self.r = np.array((math.cos(t), math.sin(t), 0)); n0 = np.array((math.sin(t), -math.cos(t), 0)); z = np.array((0, 0, 1.0))
        self.u, self.n = math.cos(q) * z - math.sin(q) * n0, math.cos(q) * n0 + math.sin(q) * z

    def at(self, u, v, lift=0.0):
        """Millimetres along it, metres out of it, to a place in the aircraft."""
        return self.o + self.r * u / 1000 - self.u * v / 1000 + self.n * lift

    def board(self, id, u, v, w, h, name="", lift=.003, base=None, light="CONSOLE", shape=None, thick=None, **kw):
        """A panel with its corner at u, v on this plane; what follows is given in its own millimetres."""
        p = panel(id, w, h, at=tuple(self.at(u, v, lift)), name=name, base=base, light=light, shape=shape, thick=thick or min(lift * 1000, 20), **kw)
        p.update(pose(self.r, self.u))
        if sum(base) > 270:
            p["ink"] = (26, 27, 30)
        return p


def TG(u, v, s, size=2.3, **kw):
    """A word on its black name plate."""
    text(u, v, s, size, "plate", **kw)


def fill(u, v, w, h, col):
    cur().setdefault("fills", []).append((u, v, w, h, col))


def frame_line(*pts, w=.7):
    """The white line round a group of switches."""
    line(*pts, w=w)


def dot(id, u, v, r, glow, name, legend="", bg=None):
    """A round signal lamp."""
    item("dot", id, u, v, name, r=r, glow=glow, legend=legend, bg=bg)


def mark(id, u, v, reach, name, cal, side=1, size=4.0, drive=None, look="mark"):
    """A small pointer that slides up and down beside a scale. cal: reading at the bottom and at the top of it."""
    item("mark", id, u, v, name, reach=reach, cal=cal, side=side, size=size, drive=drive or id)


def nut(id, u, v, name, d=8, col=(222, 220, 206), **kw):
    """The usual push button here: a pale round one in a steel nut."""
    button(id, u, v, name, d, d, None, None, "round", col, **kw)


def bolts(*pts):
    """The big grey turn-lock heads that hold the boxes down."""
    cur().setdefault("bolts", []).extend(pts)


def fits(*pts):
    """The pale round heads all over these panels: small lights that shine on the panel, nothing to press."""
    cur().setdefault("fits", []).extend(pts)
