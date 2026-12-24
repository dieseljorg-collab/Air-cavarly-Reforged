"""The words a cockpit's layout is written in: panels, and the switches, knobs, lamps and dials on them.

Millimetres. In a panel `u` runs to the pilot's right and `v` down (aft on a console), from its top
left corner. Everything lands in PANELS, which kit.py turns into metal, artwork and the game's table.
"""
import math

PANELS = []
_p = None


def cur():
    """The panel being filled."""
    return _p


def panel(id, w, h, at, tilt=0.0, turn=0.0, shape=None, name="", thick=4.0, base=(27, 28, 30), light="CONSOLE", lean=0.0, spin=0.0, res=None, rides=None):
    """at = the panel's top left corner in the aircraft: x right, y forward, z up, metres.
    tilt: degrees the face leans back from flat (0 = console top, 90 = upright).
    spin: degrees it is turned in its own plane. res: its artwork's pixels per mm.
    rides: the moving part (kit.carrier) that carries the whole panel."""
    global _p
    _p = dict(id=id, w=w, h=h, at=at, tilt=tilt, turn=turn, lean=lean, spin=spin, shape=shape, name=name, thick=thick, base=base,
              light=light, text=[], lines=[], items=[], dials=[], boxes=[], stripes=[], screws=None, res=res, rides=rides)
    PANELS.append(_p)
    return _p


SCALE = [1.0]                # lettering larger than life where a phone needs it


def text(u, v, s, size=2.7, col=None, rot=0, anchor="mm"):
    _p["text"].append((u, v, s, size * SCALE[0], col, rot, anchor))


def line(*pts, w=.45):
    _p["lines"].append((pts, w))


def bracket(u0, u1, v, drop=3.0, s=None, size=2.6):
    line((u0, v + drop), (u0, v), (u1, v), (u1, v + drop))
    if s:
        text((u0 + u1) / 2, v, " " + s + " ", size, "box")


def item(kind, id, u, v, name, **kw):
    d = dict(kind=kind, id=id, u=u, v=v, name=name, **kw)
    _p["items"].append(d)
    return d


def toggle(id, u, v, name, pos, start=None, lab=None, side=False, spring=None, guard=None, hide=False, tip="steel", lift=False, size=2.5, gap=9.0):
    """pos: names from top to bottom (left to right when `side`)."""
    n = len(pos)
    start = n - 1 if start is None else start
    item("toggle", id, u, v, name, pos=pos, start=start, side=side, spring=spring, guard=guard, tip=tip, lift=lift)
    if not hide:
        if side:
            text(u - gap - 2, v, pos[0], size); text(u + gap + 2, v, pos[-1], size)
        else:
            text(u, v - gap, pos[0], size); text(u, v + gap, pos[-1], size)
            if n == 3 and pos[1] not in ("", "OFF ", "NORM "):
                text(u + 6, v, pos[1], size, anchor="lm")
    if lab:
        for k, s in enumerate(reversed(lab.split("\n"))):
            text(u, v - gap - 3.4 - k * 3.2, s, size)


def rotary(id, u, v, name, pos, start=0, a0=-90, step=45, r=9, look="pointer", lab=None, rl=None, hide=False, size=2.5, degs=None, z=0):
    """degs: the angle of every setting, where they are not evenly spaced. z: stands on another knob."""
    degs = degs or [a0 + step * k for k in range(len(pos))]
    item("rotary", id, u, v, name, pos=pos, start=start, degs=degs, r=r, look=look, z=z, grab=(-r * .75, 0, 6) if look == "ring" else None)
    for k, s in enumerate(pos):
        if hide:
            break
        a = math.radians(degs[k])
        ca, sa = math.sin(a), -math.cos(a)
        line((u + ca * (r + 1.5), v + sa * (r + 1.5)), (u + ca * (r + 3.6), v + sa * (r + 3.6)))
        q = (rl or r + 5.0)
        an = "lm" if ca > .35 else "rm" if ca < -.35 else "mm"
        for j, t in enumerate(s.split("\n")):
            text(u + ca * q, v + sa * (q + 1.2) + (j - (s.count("\n")) / 2) * 2.8, t, size, None, 0, an)
    if lab:
        text(u, v - r - 9, lab, size)


def knob(id, u, v, name, start=0.0, r=6, look="round", lab=None, ends=("OFF", "BRT"), size=2.4, z=0):
    """A smooth knob, 0 to 1 over 270 degrees."""
    item("knob", id, u, v, name, start=start, r=r, look=look, z=z)
    if ends:
        text(u - r - 1, v + r + 2.2, ends[0], size); text(u + r + 1, v + r + 2.2, ends[1], size)
    if lab:
        text(u, v - r - 3.4, lab, 2.5)


def button(id, u, v, name, w=11, h=11, legend=None, lamp=None, look="square", col=(225, 222, 205), latch=False, lab=None, glow=(1, .95, .75)):
    item("button", id, u, v, name, w=w, h=h, legend=legend, lamp=lamp, look=look, col=col, latch=latch, glow=glow)
    if lab:
        text(u, v + h / 2 + 2.6, lab, 2.4)


def lamp(id, u, v, w, h, legend, glow=(1, .55, .08), name=None, size=2.6):
    item("lamp", id, u, v, name or legend.replace("\n", " "), w=w, h=h, legend=legend, glow=glow, size=size)


def drum(id, u, v, n, name, drive, w=5.0, h=7.0, wheel=False, start="", chars="0123456789"):
    """A row of number drums. wheel: thumbwheels the pilot turns, one control per digit."""
    for k in range(n):
        item("wheel" if wheel else "drum", f"{id}_{k}", u + (k - (n - 1) / 2) * (w + .8), v, name, w=w, h=h, drive=drive, place=n - 1 - k,
             start=int(start[k]) if start else 0, chars=chars)
    _p["boxes"].append((u, v, n * (w + .8) + 3, h + 3))


def window(id, u, v, places, drive, w=5.4, h=8.0):
    """Number drums in a window of their own, for the digits given (0 = units)."""
    for k, q in enumerate(places):
        item("drum", f"{id}_{q}", u + (k - (len(places) - 1) / 2) * (w + .4), v, drive.replace("_khz", " frequency").upper(), w=w, h=h, drive=drive, place=q, start=0, chars="0123456789")
    _p["boxes"].append((u, v, len(places) * (w + .4) + 3, h + 3))


def onto(p, u, v, lift=0.0):
    """The place of a point on panel p, for something mounted on top of it."""
    a = math.radians(p["tilt"])
    return (p["at"][0] + u / 1000, p["at"][1] - (v * math.cos(a) + lift * math.sin(a)) / 1000, p["at"][2] + (-v * math.sin(a) + lift * math.cos(a)) / 1000)


def dial(id, u, v, r, name, cal, labels, minor=0, major=0, title=(), arcs=(), needle="white", length=.8, drive=None, sub=None, ring=None):
    """cal: (value, degrees clockwise from the top) pairs. labels: {value: text}."""
    _p["dials"].append(dict(id=id, u=u, v=v, r=r, cal=cal, labels=labels, minor=minor, major=major, title=title, arcs=arcs, ring=ring))
    item("needle", id, u, v, name, r=r, length=length, look=needle, cal=cal, drive=drive or id)
    if sub:                      # small dial for the units
        su, sv, sr, per = sub
        _p["dials"].append(dict(id=id + "_sub", u=u + su, v=v + sv, r=sr, cal=((0, 0), (per, 360)), labels={}, minor=per / 10, major=per / 2, title=(), arcs=(), ring=None, bare=True))
        item("needle", id + "_units", u + su, v + sv, name, r=sr, length=.8, look="small", cal=((0, 0), (per, 360)), drive=(drive or id), wrap=per)


# --- lit columns and digits (instruments without needles) ---------------------------------------------
GRN, AMB, RED_ = (.25, 1, .35), (1, .72, .10), (1, .16, .08)


def tape(id, u, v, w, h, cal, bands, name, drive=None, n=30, low_off=None):
    """A column of small lamps that lights from the bottom up to the reading. low_off: from this
    value up, the lamps below it go out (the manual's "low range turnoff").
    cal: (value, share of the height) pairs. bands: (from, to, colour) over the values."""
    item("tape", id, u, v, name, w=w, h=h, cal=cal, bands=bands, drive=drive or id, n=n, low_off=low_off)


def digits(id, u, v, places, drive, w=4.2, h=6.4, col=GRN, name=None, unit=0):
    """A lit number: the digits given, highest first (0 = units); leading noughts stay dark."""
    for k, q in enumerate(places):
        item("digit", f"{id}_{q}", u + (k - (len(places) - 1) / 2) * (w + .3), v, name or drive, w=w, h=h, drive=drive, place=q + unit, glow=col, chars="0123456789 ")
    _p["boxes"].append((u, v, len(places) * (w + .3) + 3, h + 3))


def screen(id, u, v, w, h, name, region, round=False):
    """A picture the game draws: region = its place (u0, v0, u1, v1) on the aircraft's one screen sheet."""
    item("screen", id, u, v, name, w=w, h=h, r=(w / 2 if round else 3), round=round, region=region)


def breaker(id, u, v, name, amps="5", size=2.0):
    item("breaker", id, u, v, name + " circuit breaker", start=1, pos=["OUT", "IN"], amps=amps)
    text(u, v + 6.8, name.replace("/", "\n"), size)


def plane(top, bottom):
    """at + tilt for a panel whose left edge runs from `top` to `bottom` (both in the aircraft)."""
    dy, dz = top[1] - bottom[1], top[2] - bottom[2]
    return dict(at=tuple(top), tilt=math.degrees(math.atan2(dz, dy)))


def sheet_drop():
    """Forget the last panel: it was only wanted for its place."""
    PANELS.pop()


def finish():
    """Checks that everything lies on its panel, and that no two controls share a name."""
    seen, bad = {}, []
    for p in PANELS:
        for i in p["items"]:
            if i["id"] in seen:
                bad.append(f"{i['id']} twice: {seen[i['id']]}, {p['id']}")
            seen[i["id"]] = p["id"]
            if not (0 <= i["u"] <= p["w"] and 0 <= i["v"] <= p["h"]):
                bad.append(f"{i['id']} is off {p['id']}")
    assert not bad, "\n".join(bad)
    print(len(PANELS), "panels,", len(seen), "items")
