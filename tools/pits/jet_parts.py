"""What the full cockpits of several jets share: paints, the ACES II seat, a throttle, moving tape instruments, and
helpers for the housings that everything stands on. A build script calls use(D) with its drawing frame's function
(x aft, y up, s to starboard -> the kit's space) and begin(g) before it builds.
"""
import math

from PIL import ImageDraw
import art
import kit
from geo import move, turn
from kit import KINDS, LOOKS, MATS, SHELL, UV, frame, record

MATS["Pit"] = ("body", (112, 118, 121), .72, 0, SHELL)               # dark gull grey
MATS["PitDark"] = ("body", (74, 78, 80), .65, 0, SHELL)
MATS["Coaming"] = ("body", (58, 59, 60), .95, 0, SHELL)
MATS["Steel"] = ("body", (200, 198, 190), .34, .3, 0)
MATS["DarkSteel"] = ("body", (100, 100, 98), .45, .3, 0)
MATS["KnobBlack"] = ("body", (58, 58, 60), .42, 0, 0)
MATS["KnobGrey"] = ("body", (116, 118, 118), .5, 0, 0)
MATS["Black"] = ("body", (78, 78, 80), .55, 0, SHELL)
MATS["Bezel"] = ("body", (40, 40, 42), .4, 0, 0)
MATS["Cushion"] = ("body", (112, 118, 100), .95, 0, SHELL)
MATS["Orange"] = ("body", (240, 176, 30), .5, 0, SHELL)


D = None
g = None


def use(to_kit):
    global D
    D = to_kit


def begin(geo):
    global g
    g = geo


UNIT = 26.0                              # mm of scale for one step of a moving tape's reading



def scale(w, h, words, colours=()):
    """A moving tape's whole scale, ten steps long, its smallest value at the bottom. words: step -> number."""
    H = UNIT * 10 + h
    im = art.sprite(w, H, 5.0, (15, 15, 16)); d = ImageDraw.Draw(im); K = 5.0 * art.SS
    y = lambda q: (H - h / 2 - q * UNIT) * K        # noqa: E731
    for a, b, c in colours:
        d.rectangle((0, y(b), 4.5 * K, y(a)), fill=c)
    q = 0.0
    while q <= 10.001:
        big = abs(q * 2 - round(q * 2)) < 1e-6
        d.line((0, y(q), (8 if big else 5) * K, y(q)), fill=(240, 240, 232), width=int(.7 * K)); q += .1
    for q, s in words.items():
        d.text((15.5 * K, y(q)), s, font=art.font(7.4 * K), fill=(240, 240, 232), anchor="mm")
    return art.small(im)


def vtape(g, p, i, m):
    """An instrument whose scale runs past a line across its window."""
    w, h, u = i["w"], i["h"], UV[i["id"]]
    H = UNIT * 10 + h
    for s in (-1, 1):
        g.box((s * (w / 2 + 1.2), 0, 1.3), (2.4, h + 5, 2.6), "Bezel"); g.box((0, s * (h / 2 + 1.2), 1.3), (w, 2.4, 2.6), "Bezel")
    dv = (u[3] - u[1]) / H
    g.item = record(dict(i, kind="drum", place=0), p, m, (0, 0, 0), h / 2, dv=round(-UNIT * dv, 6))
    g.quad((0, 0, .4), w, h, "Pic_" + p["light"], (u[0], u[3] - h * dv, u[2], u[3]))
    g.item = 0
    g.box((0, 0, 1.6), (w, .9, .3), "White")


def throttle(g, p, i, m):
    """A fighter's throttle: a block of a grip, thumb switches on its inner end, on an arm out of a slot."""
    g.box((58, 0, .3), (178, 7, .8), "Void")
    g.item = record(i, p, m, (0, 0, 0), 42, travel=i["travel"], grab=[0, -34, 104])
    g.tube([(0, 0, -10), (0, 0, 60), (0, -10, 96)], 8, "DarkSteel", 10)
    ring = lambda y, a, b, z: [(x * a, y, z + q * b) for x, q in ((-1, -.45), (-.6, -1), (.55, -1), (1, -.5), (1, .45), (.6, 1), (-.45, 1), (-1, .55))]      # noqa: E731
    g.loft([ring(12, 14, 14, 100), ring(6, 21, 22, 102), ring(-30, 24, 25, 106), ring(-62, 24, 25, 108), ring(-76, 20, 20, 108), ring(-79, 12, 12, 108)], "Black", 50, flip=True)
    for x, z, r, mt in ((10, 116, 4.5, "KnobGrey"), (-8, 118, 4.5, "KnobGrey"), (0, 100, 6, "DarkSteel")):      # radar cursor, uncage, radio
        g.lathe([(r, -84), (r, -76)], mt, (x, 0, z), 10, axis="y", cap=(True, True))
    g.box((-22, -50, 122), (10, 16, 8), "KnobGrey", 2)                                                          # speed brake switch
    g.lathe([(7, -22), (7.6, -20), (7.6, 0), (7, 2)], "KnobGrey", (22, -34, 122), 14, axis="y", cap=(True, True))     # antenna wheel


def safety(g, p, i, m):
    """The lever that arms the ejection seat."""
    g.item = record(i, p, m, (0, -8, 0), 20, deg=[-a for a in i["swing"]], ax="z", grab=[0, 14, 10])
    g.lathe([(7, 0), (7, 5)], "DarkSteel", (0, 0, 0), 12); g.box((0, 11, 6), (8, 26, 5), "Orange", 1.5)


KINDS.update(vtape=vtape, throttle=throttle)
LOOKS.update(safety=safety)


# --- what everything stands on ----------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def cap(pts, mat, flip):
    """A flat outline that need not be convex, in the aircraft's own space."""
    from mathutils import Vector
    from mathutils.geometry import tessellate_polygon
    tri = tessellate_polygon([[Vector(p) for p in pts]])
    V = kit.np.array(pts); n = sum(kit.np.cross(V[k], V[(k + 1) % len(V)]) for k in range(len(V))) * (-1 if flip else 1)
    g.add(pts, [t if kit.np.dot(kit.np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]]), n) > 0 else (t[0], t[2], t[1]) for t in tri], mat, 0)


def slab(prof, s0, s1, mat, smooth=0):
    """A side view (drawing points x, y) drawn out from s0 to s1."""
    a = sum(prof[k][0] * prof[(k + 1) % len(prof)][1] - prof[(k + 1) % len(prof)][0] * prof[k][1] for k in range(len(prof)))
    if (a > 0) == (s1 > s0):
        prof = prof[::-1]
    r = [[D(x, y, s) for x, y in prof] for s in (s0, s1)]
    g.loft(r, mat, smooth, (False, False)); cap(r[0], mat, True); cap(r[1], mat, False)


def ring_loft(secs, mat, smooth=40):
    """Sections across the aircraft, each (x, [(s, y) ...]) with its points either way round."""
    a = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(secs[0][1], secs[0][1][1:] + secs[0][1][:1]))
    if (a > 0) != (secs[-1][0] > secs[0][0]):
        secs = [(x, pts[::-1]) for x, pts in secs]
    r = [[D(x, y, s) for s, y in pts] for x, pts in secs]
    g.loft(r, mat, smooth, (False, False)); cap(r[0], mat, True); cap(r[-1], mat, False)


def curve(pts, n):
    """More points on a smooth line through the given ones."""
    np = kit.np
    p = [np.array(q, float) for q in pts]; p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]; out = []
    for k in range(1, len(p) - 2):
        a, b, c, d = p[k - 1:k + 3]
        out += [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for t in (j / n for j in range(n))]
    return out + [p[-2]]


def soft(pts, n, r):
    """n points at even steps along a broken line whose corners are rounded over a length of about r; the ends stay."""
    np = kit.np
    p = np.array([tuple(q) for q in pts], float)
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    at = lambda a: np.array([np.interp(a, arc, p[:, k]) for k in range(3)])          # noqa: E731
    out = []
    for i in range(n):
        a = arc[-1] * i / (n - 1)
        e = min(r, a, arc[-1] - a)
        out.append(sum(at(a + e * (j / 6)) * (7 - abs(j)) for j in range(-6, 7)) / 49)
    return out


def rounded(pts, r, n=3):
    """An outline with its corners rounded off by r (always the same number of points, for lofts)."""
    np = kit.np
    q, out = [np.array(p, float) for p in pts], []
    for k, b in enumerate(q):
        a, c = q[k - 1], q[(k + 1) % len(q)]
        u, v = a - b, c - b
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        e = min(r, lu * .45, lv * .45)
        s, t = b + u / lu * e, b + v / lv * e
        out += [tuple(s * (1 - w) ** 2 + b * 2 * w * (1 - w) + t * w * w) for w in (j / n for j in range(n + 1))]
    return out


def pad(pts, r, mat="Black", n=4, seg=10):
    """A padded rail with rounded ends."""
    q = curve(pts, n)
    t0, t1 = [(a - b) / kit.np.linalg.norm(a - b) for a, b in ((q[0], q[1]), (q[-1], q[-2]))]
    ends = ((2.2, .22), (1.7, .55), (.9, .86))
    q = [q[0] + t0 * r * e for e, _ in ends] + q + [q[-1] + t1 * r * e for e, _ in ends[::-1]]
    rr = [r * k for _, k in ends] + [r] * (len(q) - 6) + [r * k for _, k in ends[::-1]]
    g.tube([tuple(p) for p in q], rr, mat, seg)


def hud_frame(at, hw, r, feet, base=-.06, mat="Black"):
    """The frame of a head-up display's glass and the two arms that carry it. at(u, q, back): a place on the glass, u from its
    middle, q from its lower edge (0) to the upper (1), `back` towards the pilot; feet: drawing points (x, y, s) from inside
    the display's box up to the arm, starboard side."""
    np = kit.np
    m = 10
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q, 0) for u, q in rim], r, mat, 10)
    for s in (-1, 1):
        rings = []
        for q, w, t in ((base, .030, .0052), (.05, .027, .0050), (.25, .021, .0046), (.45, .014, .0040), (.65, .008, .0032), (.82, .004, .0016), (.90, .001, .0006)):
            c = [(a * t, b * w * (.62 if b > 0 else .38)) for a, b in ((abs(math.cos(k)) ** .5 * math.copysign(1, math.cos(k)), abs(math.sin(k)) ** .5 * math.copysign(1, math.sin(k))) for k in (math.tau * (j + .5) / 12 for j in range(12)))]
            o = .6 * min(1, (.90 - q) / .4)          # it runs out in the middle of the thin rim
            rings.append([at(s * (hw + r * o + d * s), q, f) for d, f in c])
        g.loft(rings, mat, 50, flip=True)
        g.tube([tuple(p) for p in curve([D(x, y, s * w) for x, y, w in feet] + [at(s * (hw + r * .6), base - .02, .004), at(s * (hw + r * .6), base + .10, .004)], 4)], .0115, mat, 12)


def stuffed(at, sz, mat, tilt):
    """A stuffed seat cushion: soft corners, full in the middle. sz: length, height, width."""
    from soviet_parts import rounded
    g.mx = move(*at) @ turn((1, 0, 0), tilt)
    a, b, h = sz[2] / 2, sz[0] / 2, sz[1] / 2
    g.loft([rounded(z, 0, 0, a - i, b - i, 44, .6) for z, i in ((-h, .004), (-h * .4, 0), (h * .3, .001), (h * .3 + .014, .008), (h * .3 + .023, .022), (h * .3 + .028, .045), (h * .3 + .031, .085))], mat, 60); flat()


def seat(at=(0, 0), sides=False):
    """The ACES II: bucket, cushions, the ejection handle between the legs, belts and the head box. `at`: how much further
    aft and higher than in the F-16, whose eye is at (3.60, 1.14). `sides`: two ejection handles, one by each knee."""
    def D(x, y, s): return use_D(x + at[0], y + at[1], s)
    def slab(prof, *k): return slab_([(x + at[0], y + at[1]) for x, y in prof], *k)
    use_D, slab_ = globals()["D"], globals()["slab"]
    b = lambda x, y, s, sz, mt, r=.008, tilt=0: (setattr(g, "mx", move(*D(x, y, s)) @ turn((1, 0, 0), tilt)), g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r), flat())      # noqa: E731
    b(3.60, .30, 0, (.46, .10, .40), "PitDark", .01, 8)
    stuffed(D(3.60, .372, 0), (.42, .055, .36), "Cushion", 8)
    for s in (-1, 1):
        slab([(3.36, .31), (3.36, .42), (3.44, .455), (3.87, .49), (4.00, 1.06), (4.05, 1.06), (3.90, .28)], s * .196, s * .212, "PitDark")
    b(3.89, .70, 0, (.05, .62, .36), "Cushion", .02, -14); b(3.955, .70, 0, (.07, .78, .39), "PitDark", .01, -14)
    b(4.03, 1.13, 0, (.13, .20, .27), "Black", .02, -10); b(3.965, 1.12, 0, (.035, .15, .18), "Cushion", .015, -10)
    for s in (-1, 1):
        g.tube([D(3.955, 1.03, s * .07), D(3.900, .86, s * .085), D(3.836, .60, s * .10), D(3.796, .43, s * .125), D(3.745, .408, s * .13)], .018, "Cloth", 6, flat=.25)
        g.lathe([(.022, 0), (.022, .008), (.016, .011)], "Steel", D(3.745, .412, s * .13), 12)
    slab([(3.49, .30), (3.49, .474), (3.57, .474), (3.57, .30)], -.223, -.197, "PitDark")                  # under the safety lever
    if sides:
        for k in (-1, 1):                                # a flat yellow loop with black bands, its grip leaning in
            q = lambda x, y, d=0.0, k=k: D(x, y, k * (.200 + d))                                       # noqa: E731
            loop = [q(3.425, .42), q(3.378, .435, .004), q(3.345, .475, .007), q(3.330, .515, .009), q(3.334, .533, .008), q(3.350, .541, .006), q(3.368, .535, .004), q(3.385, .505, .002), q(3.408, .468), q(3.435, .435)]
            g.tube([tuple(p) for p in curve(loop, 3)], .0068, "Orange", 10)
            g.tube([q(3.3412, .485, .0075), q(3.3345, .503, .0084)], .0078, "Black", 10); g.tube([q(3.3725, .528, .0035), q(3.3805, .513, .0025)], .0078, "Black", 10)
            g.box(q(3.44, .43), (.022, .06, .05), "PitDark", .004)
        return
    # the handle: a yellow loop with black bands
    loop = [D(3.375, .385, -.032), D(3.355, .435, -.040), D(3.345, .470, -.028), D(3.342, .480, 0), D(3.345, .470, .028), D(3.355, .435, .040), D(3.375, .385, .032)]
    g.tube([tuple(p) for p in curve(loop, 4)], .0085, "Orange", 10); g.box(D(3.385, .375, 0), (.10, .03, .035), "PitDark", .004)
    for s in (-1, 1):
        g.tube([p * (s, 1, 1) for p in curve(loop, 4)[17:21]], .0092, "Black", 10)


def fasteners(panels, but=()):
    """Quarter turn fasteners at the corners of every console box."""
    for p in panels:
        if p["light"] == "CONSOLE" and min(p["w"], p["h"]) > 41 and p["id"] not in but:
            g.mx = frame(p)
            for u in (4, p["w"] - 4):
                for v in (4, p["h"] - 4):
                    g.lathe([(2.6, 0), (2.6, 1.1), (1.9, 1.7)], "DarkSteel", (u, -v, 0), 7)
