"""Warning stencils laid on the skin, and the static wicks on the trailing edges. Each is (mover, (points, normals, uvs,
colours, triangles)) in the model's frame. The stencils are felt onto the metal with rays; one that would run over an
edge, or from one moving part onto another, is moved a little or left away."""
import numpy as np

from atlas import CELLS, SIZE

GREY, DARK, LIGHT = (.30, .31, .32), (.10, .10, .10), (.80, .80, .74)
# the pilot's eyes, nose to -z: where the ejection seat's triangle goes, under the sill; "rescue" stands ahead of it. The A-10 has
# its triangles painted already; "shift" keeps clear of the big numbers; `wide` keeps off the intakes
JETS = {
    "f16": dict(eye=(2.76, -4.3), tri="eject", rescue=True, step=GREY), "f15": dict(eye=(3.45, -6.08), tri="eject", rescue=True, step=GREY),
    "a10_strike": dict(eye=(3.3, -4.61), rescue=True, step=DARK), "rf4": dict(wide=.66, eye=(3.08, -5.55), tri="eject", rescue=True, step=DARK, second=1.45),
    "tornado": dict(eye=(3.18, -4.95), tri="eject", step=DARK, second=1.45), "f104": dict(eye=(2.27, -5.5), tri="eject", rescue=True, step=DARK),
    "mig29": dict(eye=(3.02, -4.58), tri="eject_su"), "su24": dict(wide=1.5, shift=.52, eye=(3.42, -7.58), tri="eject_su"), "su17": dict(eye=(3.1, -5.18), tri="eject_su"),
    "su25": dict(eye=(2.57, -4.18), tri="eject_su"), "mig21": dict(eye=(2.47, -3.1), tri="eject_su"), "mig23": dict(shift=-.62, eye=(2.66, -4.48), tri="eject_su")}
# the tail rotor's middle (y, z)
TAILS = {"uh60": (3.69, 9.97), "uh1b": (3.21, 8.63), "uh1y": (2.98, 8.8), "ch53": (5.22, 13.44), "ah64": (2.88, 9.14), "ah1z": (3.13, 9.05), "bo105": (3.01, 5.99), "littlebird": (1.55, 5.05),
         "ah1f": (2.8, 8.01), "mi8": (3.52, 12.72), "mi17": (3.52, 12.72), "mi35": (3.32, 10.63), "mi24v": (3.32, 10.63), "mi2": (3.03, 8.89), "mi6": (6.98, 20.91)}
SU = ("mi8", "mi17", "mi35", "mi24v", "mi2", "mi6")
WICKS = ("mig29", "su24", "su25", "su17", "a10_strike")


def uv(cell, a, b):
    x, y, w, h = CELLS[cell]
    return (x + .5 + a * (w - 1)) / SIZE[0], (y + .5 + b * (h - 1)) / SIZE[1]


def lay(g, skin, cell, at, look, right, size, col=(.66, .66, .66), wide=99.):
    """A stencil `size` wide with its middle where a ray from `at` along `look` meets the skin; `right` is its reading way."""
    w = size
    h = size * CELLS[cell][3] / CELLS[cell][2]
    look, right = np.array(look, float), np.array(right, float)
    first = skin.hit(np.array(at, float), look, 12)
    if first is None or abs(first[0][0]) > wide:
        return None
    n = first[1]
    right = right - n * (right @ n); right /= np.linalg.norm(right)
    down = np.cross(right, n) * -1
    if down[1] > 0 and abs(n[1]) < .8:
        down = -down
    nx, ny = max(2, int(w / .05)), max(2, int(h / .05))
    vs, ns, us, mv = [], [], [], set()
    for j in range(ny + 1):
        for i in range(nx + 1):
            p = first[0] + right * (i / nx - .5) * w + down * (j / ny - .5) * h
            q = skin.hit(p + n * .06, -n, .12)
            if q is None or q[1] @ n < .80:
                return None
            vs.append(q[0] + q[1] * .0022); ns.append(q[1]); us.append(uv(cell, i / nx, j / ny)); mv.add(g.mover(skin.tri[q[2]][0]))
    vs = np.array(vs)
    if len(mv) != 1:
        return None
    gr = vs.reshape(ny + 1, nx + 1, 3)                     # no step in the metal under it
    for a in (np.diff(gr, 2, axis=0), np.diff(gr, 2, axis=1)):
        if a.size and np.linalg.norm(a, axis=-1).max() > .010:
            return None
    t = []
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            t += [(a, a + 1, a + nx + 2), (a, a + nx + 2, a + nx + 1)]
    t = np.array(t)
    f = np.cross(vs[t[0][1]] - vs[t[0][0]], vs[t[0][2]] - vs[t[0][0]])
    if f @ n > 0:                                          # Godot draws clockwise faces; glTF is turned on import, this is not
        t = t[:, ::-1]
    return mv.pop(), (vs, np.array(ns), np.array(us), np.tile(np.array((*col, 1.)), (len(vs), 1)), t)


def first_of(tries):
    for t in tries:
        if t is not None:
            return t
    return None


def wick(skin, g, x):
    """A static wick at the rearmost edge at x."""
    best = None
    lo, hi = skin.v[:, 1].min(), skin.v[:, 1].max()
    far = skin.v[:, 2].max() + 1
    for y in np.arange(lo, hi, .012):
        q = skin.hit(np.array((x, y, far)), np.array((0, 0, -1.)), 40)
        if q is not None and (best is None or q[0][2] > best[0][2]):
            best = q
    if best is None:
        return None
    p = best[0]
    vs, ns, us, t = [], [], [], []
    for z, r in ((-.03, .0045), (.03, .0045), (.031, .0022), (.17, .0016)):
        for k in range(4):
            a = np.pi / 4 + k * np.pi / 2
            vs.append(p + (np.cos(a) * r, np.sin(a) * r, z)); ns.append((np.cos(a), np.sin(a), 0)); us.append(uv("plain", .5, .5))
    for s in range(3):
        for k in range(4):
            a, b = s * 4 + k, s * 4 + (k + 1) % 4
            t += [(a, a + 4, b + 4), (a, b + 4, b)]
    return g.mover(skin.tri[best[2]][0]), (np.array(vs), np.array(ns), np.array(us), np.tile(np.array((.10, .10, .10, 1.)), (len(vs), 1)), np.array(t))


def build(a, g, skin):
    out, told = [], []

    def add(what, r):
        told.append(what + ("" if r else " LEFT AWAY"))
        if r:
            out.append(r)
    wide = np.abs(skin.v[:, 0]).max()
    if a in JETS:
        q = JETS[a]
        y, z = q["eye"]
        for s in (-1, 1):
            look, right = (-s, 0, 0), (0, 0, -s)           # seen from starboard (+x) the nose lies to the right
            under = [y - .62 - .04 * k for k in range(14)]
            for dz in (0,) + ((q["second"],) if "second" in q else ()) if "tri" in q else ():
                add("seat", first_of(lay(g, skin, q["tri"], (s * 6, v, z + q.get("shift", 0) + dz + e), look, right, .17, wide=q.get("wide", .90)) for v in under for e in (0, .12, -.12, .24, -.24, .36, -.36)))
            if q.get("rescue"):
                # the arrow points at the canopy: from ahead of it to port, from behind it to starboard
                add("rescue", first_of(lay(g, skin, "rescue", (s * 6, v, z + e * s), look, right, .34, (.52, .52, .52), q.get("wide", .90)) for v in under for e in (.55, .7, .85, 1.0, 1.2)))
        if "step" in q:
            for s in (-1, 1):
                for f in (.45, .66):
                    add("step", first_of(lay(g, skin, "nostep", (s * wide * (f + df), 9, zz), (0, -1, 0), (1, 0, 0), .30, q["step"]) for df in (0, .03, -.03) for zz in step_rows(skin, s * wide * (f + df))))
    if a in TAILS:
        y, z = TAILS[a]
        for s in (-1, 1):
            cell = "danger_tail" + ("_su" if a in SU else "") + ("_r" if s < 0 else "")
            add("tail", first_of(lay(g, skin, cell, (s * 5, yy, z - dz), (-s, 0, 0), (0, 0, -s), w * (.62 if a in ("mi6", "ch53", "mi8", "mi17") else .46))
                                 for w in (1, .75) for dz in (1.5, 1.8, 2.1, 2.5, 2.9, 3.4) for yy in boom(skin, s, z - dz)))
    if a in WICKS:
        tail = np.abs(skin.v[skin.v[:, 2] > skin.v[:, 2].max() - 1.2][:, 0]).max()
        for s in (-1, 1):
            for f in (.55, .74, .90):
                add("wick", wick(skin, g, s * tail * f))
            for f in (.80, .88, .95):
                if wide * f > tail + .05:
                    add("wick", wick(skin, g, s * wide * f))
    if told and any("LEFT" in x for x in told):
        print(a, told)
    return out


def step_rows(skin, x):
    """Places along the wing at x, from the trailing edge forward."""
    z = [q for q in np.arange(9, -9, -.05) if (lambda h: h is not None and abs(h[1][1]) > .9)(skin.hit(np.array((x, 9., q)), np.array((0, -1., 0)), 18))]
    return [z[0] - d for d in (.45, .55, .7, .85, 1.0) if z and z[0] - d > z[-1]] if z else []


def boom(skin, s, z):
    """Heights on the tail boom at z, its middle first."""
    y = [q for q in np.arange(.5, 7, .04) if skin.hit(np.array((s * 5., q, z)), np.array((-s, 0, 0.)), 5) is not None]
    return [float(np.median(y)) + d for d in (0, .06, -.06, .12, -.12)] if y else []
