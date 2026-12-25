"""Turn the downloaded data (fetch.py) into the game's Fulda Gap map. usage: build_map.py <folder>
See README.md. Runs in a few minutes; the result is always the same."""
import collections, glob, json, math, os, struct, sys, time
import numpy as np
import pyarrow.parquet as pq
import scipy.ndimage as ndi
import scipy.sparse as sp
import shapely
import zstandard
from PIL import Image, ImageDraw
from shapely.ops import linemerge, substring

SRC = sys.argv[1]
ROOT = os.path.abspath(os.path.dirname(__file__) + "/../..")
KX = 111320 * math.cos(math.radians(50.62))
KZ = 111250.0
LON0 = 9.637 + 430 / KX              # the airfield's main pad
LAT0 = 50.5475 - 760 / KZ
X0, Z0, SIZE = -6144.0, -27648.0, 36864.0
CELL = 12.0
N = int(SIZE / CELL) + 1             # height grid points along an edge
SEC = 64
NS = (N - 1) // SEC
COARSE, MARGIN = 96.0, 6144.0        # the far ground, with land past the edge
PX = 6.0                             # ground picture, metres per pixel
NP = int(SIZE / PX)
BOX = shapely.box(X0 - 400, Z0 - 400, X0 + SIZE + 400, Z0 + SIZE + 400)
rng = np.random.default_rng(1988)
T0 = time.time()

# the highway strip: 1.6 km of the A7 north of Fulda, the straightest and flattest stretch with no
# bridge over it (moved onto the median's middle in main())
STRIP = [np.array([2323.0, -9629.0]), np.array([2777.0, -8105.0])]
CARRIAGE = 14.0                      # middle of a carriageway from the median's middle
# ground of Sickels Army Airfield: the housing built there from 1996 on goes
SICKELS_OLD = shapely.Polygon([(-330, -380), (-60, -420), (560, -380), (690, -60), (800, 60), (600, 330), (150, 420),
                               (-60, 400), (-420, 200), (-440, -40)])
PAD_LEVEL_IN, PAD_LEVEL_OUT = 60.0, 330.0


def beside(centre, yaw, *rects):
    """Rectangles (u0, u1, v0, v1): u metres along a runway from its centre, v to the right of it."""
    c, s = math.cos(yaw), -math.sin(yaw)
    return [shapely.Polygon([(centre[0] + u * c - v * s, centre[1] + u * s + v * c) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))])
            for u0, u1, v0, v1 in rects]


def rounded(*shapes):
    return shapely.union_all(shapes).buffer(60).buffer(-100).buffer(40).simplify(1.0)


# The airfields: their ground, its height, and the runway (centre, yaw, length) as in GermanyLayout.AIRFIELDS.
# Sickels has its runway lengthened westwards over the fields; the Soviet field near Oechsen is invented.
SICKELS_RW = ((-350.0, 145.3), 0.079, 1800.0)
OECHSEN_RW = ((28746.0, -23920.0), 1.1519, 2000.0)
AIRFIELDS = [
    (rounded(SICKELS_OLD, *beside(*SICKELS_RW[:2], (-990, 600, -200, 75))), 0.0, SICKELS_RW),
    (rounded(*beside(*OECHSEN_RW[:2], (-1090, 1090, -85, 80), (-1000, 60, -230, 0), (-860, -60, -440, 0))), 76.0, OECHSEN_RW)]
FIELDS_ALL = shapely.union_all([f[0] for f in AIRFIELDS])
APPROACH = 1100.0                    # no woods under the last stretch before a runway

# road classes: id, width drawn, half width flattened, has markings
ROAD = {"motorway": (0, 11.5), "trunk": (1, 9.0), "primary": (2, 7.5), "secondary": (3, 6.8), "tertiary": (4, 6.0),
        "unclassified": (5, 5.0), "residential": (6, 5.5), "living_street": (6, 5.0), "service": (7, 3.6), "track": (8, 2.8)}
MWLINK = 9
RAIL = 10


def log(*a):
    print("%5.0fs" % (time.time() - T0), *a, flush=True)


def to_xz(a):
    return np.c_[(a[:, 0] - LON0) * KX, (LAT0 - a[:, 1]) * KZ]


def load(name, cols):
    rows = pq.read_table(f"{SRC}/{name}.parquet", columns=cols + ["geometry"]).to_pylist()
    geo = shapely.transform(shapely.from_wkb(np.array([r["geometry"] for r in rows], dtype=object)), to_xz)
    keep = shapely.intersects(geo, BOX)
    return [(r, g) for r, g, k in zip(rows, geo, keep) if k]


def polys(g):
    return [q for q in getattr(g, "geoms", [g]) if q.geom_type == "Polygon"]


def lines(g):
    return [q for q in getattr(g, "geoms", [g]) if q.geom_type == "LineString"]


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- the ground ---------------------------------------------------------------------------
def load_dem():
    tiles = [tuple(map(int, os.path.basename(p)[:-4].split("_"))) for p in glob.glob(SRC + "/dem/*.png")]
    tx0, ty0 = min(t[0] for t in tiles), min(t[1] for t in tiles)
    tx1, ty1 = max(t[0] for t in tiles), max(t[1] for t in tiles)
    m = np.zeros(((ty1 - ty0 + 1) * 256, (tx1 - tx0 + 1) * 256), np.float32)
    for x, y in tiles:
        a = np.asarray(Image.open(f"{SRC}/dem/{x}_{y}.png").convert("RGB")).astype(np.float32)
        m[(y - ty0) * 256:(y - ty0) * 256 + 256, (x - tx0) * 256:(x - tx0) * 256 + 256] = \
            a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
    m = ndi.gaussian_filter(m, 1.5)      # the source is about 30 m: take its noise and steps out

    def sample(x, z):
        lon, lat = x / KX + LON0, LAT0 - z / KZ
        n = 2 ** 13
        px = ((lon + 180) / 360 * n - tx0) * 256 - 0.5
        py = ((1 - np.arcsinh(np.tan(np.radians(lat))) / np.pi) / 2 * n - ty0) * 256 - 0.5
        return ndi.map_coordinates(m, [py, px], order=1, mode="mirror")
    return sample


class Grid:
    """Bilinear lookup in the 12 m height grid."""
    def __init__(self, h):
        self.h = h

    def at(self, x, z):
        return ndi.map_coordinates(self.h, [(np.asarray(z) - Z0) / CELL, (np.asarray(x) - X0) / CELL], order=1, mode="nearest")


def stamp(points, height, half, soft, weight, acc):
    """Add road samples to the accumulators: full weight within `half`, fading over `soft`."""
    r = int(math.ceil((half.max() + soft) / CELL)) + 1
    gx = np.round((points[:, 0] - X0) / CELL).astype(int)
    gz = np.round((points[:, 1] - Z0) / CELL).astype(int)
    for dz in range(-r, r + 1):
        for dx in range(-r, r + 1):
            ix, iz = gx + dx, gz + dz
            ok = (ix >= 0) & (iz >= 0) & (ix < N) & (iz < N)
            d = np.hypot(X0 + ix * CELL - points[:, 0], Z0 + iz * CELL - points[:, 1])
            w = 1 - smoothstep(half, half + soft, d)
            ok &= w > 0
            k = iz[ok] * N + ix[ok]
            ww = w[ok] ** 3 * weight[ok]
            np.add.at(acc[0], k, ww)
            np.add.at(acc[1], k, ww * height[ok])
            np.maximum.at(acc[2], k, w[ok])


def apply_stamp(h, acc):
    k = acc[0] > 0
    f = h.ravel()
    f[k] += (acc[1][k] / acc[0][k] - f[k]) * acc[2][k]


def new_acc():
    return [np.zeros(N * N), np.zeros(N * N), np.zeros(N * N, np.float32)]


# --- roads --------------------------------------------------------------------------------
def flags_of(r, name):
    out = []
    for f in r["road_flags"] or []:
        if name in f["values"]:
            out.append(f["between"] or [0.0, 1.0])
    return out


def load_roads(border):
    keep = []
    cut = border.buffer(48)
    for r, g in load("segment", ["class", "subtype", "names", "routes", "road_flags", "rail_flags"]):
        c = r["class"]
        if g.geom_type != "LineString":
            continue
        if r["subtype"] == "rail":
            fl = [f for f in r["rail_flags"] or []]
            tun = [f["between"] or [0, 1] for f in fl if "is_tunnel" in f["values"]]
            if any(b[1] - b[0] > 0.98 for b in tun) or c != "standard_gauge":
                continue
            name = ((r["names"] or {}).get("primary") or "")
            if "Schnellfahr" in name or "Hannover–Würzburg" in name or "Hannover-Würzburg" in name:
                continue
            br = [f["between"] or [0, 1] for f in fl if "is_bridge" in f["values"]]
            keep.append(dict(cls=RAIL, w=3.4, g=g, bridge=br, tunnel=tun, name=name, ref=""))
            continue
        if c not in ROAD:
            continue
        if flags_of(r, "is_tunnel") and any(b[1] - b[0] > 0.9 for b in flags_of(r, "is_tunnel")):
            continue
        if flags_of(r, "is_under_construction") or flags_of(r, "is_abandoned") or flags_of(r, "is_indoor"):
            continue
        refs = [q["ref"] or "" for q in r["routes"] or []]
        link = bool(flags_of(r, "is_link"))
        if c == "motorway" and not link:
            if "E 45" not in refs and g.centroid.y > 6000 and g.centroid.x < 5600:
                continue                 # the A66: not there in 1988
        if c == "service" and (g.length < 45):
            continue
        cid, w = ROAD[c]
        if link:
            cid, w = MWLINK, 5.5
        if SICKELS_OLD.buffer(-15).intersects(g) and cid >= 5:
            g = g.difference(SICKELS_OLD)
            if g.is_empty:
                continue
        for part in lines(g):
            br = flags_of(r, "is_bridge") if part is g or part.equals(g) else []
            pieces = [part]
            if part.intersects(cut) and cid != 8:
                pieces = lines(part.difference(cut))     # closed at the border
            elif part.intersects(cut):
                pieces = lines(part.difference(cut))
            whole = len(pieces) == 1 and pieces[0].length > part.length - 0.5
            for q in pieces:
                if q.length < 4:
                    continue
                keep.append(dict(cls=cid, w=w, g=q, bridge=br if whole else [], tunnel=flags_of(r, "is_tunnel"),
                                 name=((r["names"] or {}).get("primary") or ""), ref=" ".join(x for x in refs if x)))
    return keep


def round_airfields(roads):
    """Roads end at an airfield's fence; the through roads among them are led round it."""
    out = roads
    for area, _, _ in AIRFIELDS:
        old, out, ends = out, [], []
        ring = area.exterior
        inner = area.buffer(-15)
        for r in old:
            if not r["g"].intersects(inner):
                out.append(r)
                continue
            for q in lines(r["g"].difference(area)):
                if q.length > 4:
                    out.append(dict(r, g=q, bridge=[], tunnel=[]))
                    if r["cls"] in (1, 2, 3, 4):
                        ends += [ring.project(shapely.Point(c)) for c in (q.coords[0], q.coords[-1]) if ring.distance(shapely.Point(c)) < 0.5]
        ends = sorted(set(round(e, 2) for e in ends))
        if len(ends) > 1:                    # all the way round but for the longest stretch without a road
            gaps = [(ends[(i + 1) % len(ends)] - e) % ring.length for i, e in enumerate(ends)]
            k = int(np.argmax(gaps))
            for i, e in enumerate(ends):
                if i != k and gaps[i] > 1:
                    f = e + gaps[i]
                    c = list(substring(ring, e, min(f, ring.length)).coords) + (list(substring(ring, 0, f - ring.length).coords)[1:] if f > ring.length else [])
                    out.append(dict(cls=3, w=6.8, g=shapely.LineString(c), bridge=[], tunnel=[], name="", ref=""))
            log("road round an airfield", round(sum(gaps) - gaps[k]), "m")
    return out


def approaches():
    """The ground under the last APPROACH metres before each runway end, wider further out."""
    out = []
    for _, _, (c, yaw, length) in AIRFIELDS:
        a = np.array([math.cos(yaw), -math.sin(yaw)]); n = np.array([-a[1], a[0]])
        for sgn in (-1, 1):
            e = np.array(c) + a * sgn * length / 2
            f = e + a * sgn * APPROACH
            out.append(shapely.Polygon([e + n * 60, f + n * 110, f - n * 110, e - n * 60]))
    return out


def straighten_strip(roads):
    a, b = STRIP
    d = (b - a) / np.linalg.norm(b - a)
    nrm = np.array([-d[1], d[0]])
    mid = local_mid(np.zeros(1), np.zeros(1), np.linalg.norm(b - a), roads, a, d, nrm, True)
    STRIP[0], STRIP[1] = a + nrm * mid, b + nrm * mid
    del local_mid.f
    log("strip", STRIP, "moved", round(mid, 1))
    a, b = STRIP
    L = np.linalg.norm(b - a)
    d = (b - a) / L
    nrm = np.array([-d[1], d[0]])
    for r in roads:
        if r["cls"] != 0:
            continue
        g = shapely.segmentize(r["g"], 12.0)
        p = np.array(g.coords)
        s = (p - a) @ d
        o = (p - a) @ nrm
        near = (s > -700) & (s < L + 700) & (np.abs(o) < 150)
        if not near.any():
            continue
        k = np.where(s < 0, 1 - smoothstep(0, 600, -s), np.where(s > L, 1 - smoothstep(0, 600, s - L), 1.0)) * near
        side = 1.0 if o[near].mean() > local_mid(s, o, L, roads, a, d, nrm) else -1.0
        tgt = a + np.outer(s, d) + nrm * side * CARRIAGE
        r["g"] = shapely.LineString(p + (tgt - p) * k[:, None])
        if r["bridge"]:
            r["bridge"] = []             # solid ground under the strip


def local_mid(s, o, L, roads, a, d, nrm, mean=False):
    if not hasattr(local_mid, "f"):
        ss, oo = [], []
        for q in roads:
            if q["cls"] == 0:
                p = np.array(shapely.segmentize(q["g"], 6.0).coords)
                s1, o1 = (p - a) @ d, (p - a) @ nrm
                k = (s1 > -700) & (s1 < L + 700) & (np.abs(o1) < 150)
                ss.append(s1[k]); oo.append(o1[k])
        ss, oo = np.concatenate(ss), np.concatenate(oo)
        bins = np.arange(-700, L + 701, 50)
        mid = [np.nan] * (len(bins) - 1)
        for i in range(len(bins) - 1):
            k = (ss >= bins[i]) & (ss < bins[i + 1])
            if k.any():
                mid[i] = (oo[k].min() + oo[k].max()) / 2
        mid = np.array(mid)
        c = (bins[:-1] + bins[1:]) / 2
        ok = ~np.isnan(mid)
        local_mid.f = lambda x: np.interp(x, c[ok], mid[ok])
    if mean:
        return float(local_mid.f(np.linspace(0, L, 40)).mean())
    k = (s > -700) & (s < L + 700) & (np.abs(o) < 150)
    return float((o[k]).mean() - (o[k] - local_mid.f(s[k])).mean())


def road_heights(roads, grid):
    """One height for every road sample: the ground smoothed along the network, lifted onto
    bridges, with ramps of at most 6 % up to them."""
    node = {}
    pts, edges = [], []
    for r in roads:
        g = shapely.segmentize(r["g"], 14.0)
        p = np.array(g.coords)
        cum = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        t = cum / cum[-1]
        ids = []
        for i, q in enumerate(p):
            if i in (0, len(p) - 1):
                key = (round(q[0] * 2), round(q[1] * 2))
                if key not in node:
                    node[key] = len(pts); pts.append(q)
                ids.append(node[key])
            else:
                key = (round(q[0] * 2), round(q[1] * 2), "m")
                if key not in node:
                    node[key] = len(pts); pts.append(q)
                ids.append(node[key])
        r["ids"] = np.array(ids)
        r["p"] = p
        r["on_bridge"] = np.zeros(len(p), bool)
        for a, b in r["bridge"]:
            r["on_bridge"] |= (t >= a - 1e-6) & (t <= b + 1e-6)
        r["in_tunnel"] = np.zeros(len(p), bool)
        for a, b in r["tunnel"]:
            r["in_tunnel"] |= (t >= a) & (t <= b)
        edges.append(np.c_[r["ids"][:-1], r["ids"][1:]])
    # connectors in the middle of a segment: join samples of other roads that share the spot
    ends = {k: v for k, v in node.items() if len(k) == 2}
    mids = {k[:2]: v for k, v in node.items() if len(k) == 3}
    pts = np.array(pts)
    edges = np.concatenate(edges)
    same = np.array([(v, mids[k]) for k, v in ends.items() if k in mids] or [(0, 0)])
    n = len(pts)
    par = np.arange(n)
    par[same[:, 1]] = same[:, 0]
    e = par[edges]
    e = e[e[:, 0] != e[:, 1]]
    ln = np.hypot(*(pts[e[:, 0]] - pts[e[:, 1]]).T).clip(1)
    A = sp.coo_matrix((np.r_[1 / ln, 1 / ln], (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), shape=(n, n)).tocsr()
    deg = np.asarray(A.sum(1)).ravel()
    h0 = grid.at(pts[:, 0], pts[:, 1])
    minor = np.ones(n) * 0.22
    for r in roads:                              # big roads ride smoother than lanes
        k = {0: 0.012, 1: 0.03, 2: 0.06, 3: 0.08, RAIL: 0.015, 8: 0.9}.get(r["cls"], 0.22)
        np.minimum.at(minor, par[r["ids"]], k)
    bridge = np.zeros(n, bool)
    for r in roads:
        i = par[r["ids"]]
        bridge[i[r["on_bridge"]]] = True
    keep = np.where(bridge, 0.0004, minor)       # a deck hangs between its ends
    h = h0.copy()
    D = 1 / np.maximum(deg, 1e-9)
    for _ in range(260):
        h = np.where(deg > 0, keep * h0 + (1 - keep) * (A @ h) * D, h0)
    # clearance: a deck stays 5.6 m over the road or rail under it
    tree_g, tree_h = [], []
    for r in roads:
        if r["cls"] in (8,):
            continue
        p, i = r["p"], par[r["ids"]]
        for a in range(len(p) - 1):
            if not (r["on_bridge"][a] and r["on_bridge"][a + 1]):
                tree_g.append(p[a:a + 2]); tree_h.append((h[i[a]] + h[i[a + 1]]) / 2)
    tg = shapely.linestrings(np.array(tree_g))
    tree = shapely.STRtree(tg)
    lift = np.full(n, -1e9)
    n_lift = 0
    for r in roads:
        if not r["on_bridge"].any():
            continue
        p, i = r["p"], par[r["ids"]]
        for a in range(len(p) - 1):
            if r["on_bridge"][a] and r["on_bridge"][a + 1]:
                seg = shapely.LineString(p[a:a + 2])
                hit = tree.query(seg, predicate="crosses")
                for q in hit:
                    lift[i[a]] = max(lift[i[a]], tree_h[q] + 6.2)
                    lift[i[a + 1]] = max(lift[i[a + 1]], tree_h[q] + 6.2)
                    n_lift += 1
    up = lift > h
    h[up] = lift[up]
    for _ in range(60):                          # ramps up to the decks
        m = h.copy()
        np.maximum.at(m, e[:, 0], h[e[:, 1]] - 0.055 * ln)
        np.maximum.at(m, e[:, 1], h[e[:, 0]] - 0.055 * ln)
        if np.abs(m - h).max() < 0.01:
            break
        h = m
    log("road samples", n, "decks over roads", n_lift)
    for r in roads:
        r["h"] = h[par[r["ids"]]]
    a, b = STRIP
    d = (b - a) / np.linalg.norm(b - a)
    L = np.linalg.norm(b - a)
    both = [r for r in roads if r["cls"] == 0]
    # the strip lies on one even grade
    s = np.concatenate([(r["p"] - a) @ d for r in both]); hh = np.concatenate([r["h"] for r in both])
    o = np.concatenate([np.abs((r["p"] - a) @ np.array([-d[1], d[0]])) for r in both])
    k = (s > 0) & (s < L) & (o < 40)
    fit = np.polyfit(s[k], hh[k], 1)
    log("strip grade %.2f %%, worst fill/cut %.1f m" % (fit[0] * 100, np.abs(np.polyval(fit, s[k]) - hh[k]).max()))
    for r in both:
        s1, o1 = (r["p"] - a) @ d, np.abs((r["p"] - a) @ np.array([-d[1], d[0]]))
        w = np.where(s1 < 0, 1 - smoothstep(0, 600, -s1), np.where(s1 > L, 1 - smoothstep(0, 600, s1 - L), 1.0)) * (o1 < 150)
        r["h"] = r["h"] + (np.polyval(fit, s1) - r["h"]) * w
    return fit


# --- water --------------------------------------------------------------------------------
def rivers_and_lakes(grid):
    rows = load("water", ["class", "subtype", "names"])
    riv, streams, lakes = [], [], []
    for r, g in rows:
        c = r["class"]
        if c == "river":
            riv += lines(g)
        elif c in ("stream", "canal"):
            streams += lines(g)
        for q in polys(g):
            if c in ("river", "stream", "canal") or q.area < 600 or c in ("swimming_pool", "sewage", "wastewater"):
                continue
            lakes.append(q)
    m = linemerge(riv)
    out = []
    for l in lines(m):
        l = l.intersection(shapely.box(X0 + 5, Z0 + 5, X0 + SIZE - 5, Z0 + SIZE - 5))
        for q in lines(l):
            if q.length < 60:
                continue
            q = shapely.segmentize(q.simplify(1.0), 14.0)
            p = np.array(q.coords)
            h = ndi.uniform_filter1d(grid.at(p[:, 0], p[:, 1]), 9, mode="nearest")
            if h[-1] > h[0]:
                p, h = p[::-1], h[::-1]
            h = np.minimum.accumulate(h)
            h = ndi.gaussian_filter1d(h, 6, mode="nearest") - 1.6
            out.append((p, h))
    log("river pieces", len(out), "km", round(sum(len(p) for p, _ in out) * 14 / 1000), "lakes", len(lakes))
    return out, streams, lakes


RIVER_W = 15.0


# --- pictures -----------------------------------------------------------------------------
class Paint:
    def __init__(self, px, mode, fill):
        self.px, self.n = px, int(SIZE / px)
        self.im = Image.new(mode, (self.n, self.n), fill)
        self.d = ImageDraw.Draw(self.im)

    def pt(self, a):
        return [tuple(q) for q in (np.asarray(a) - [X0, Z0]) / self.px]

    def poly(self, q, c):
        self.d.polygon(self.pt(q.exterior.coords), fill=c)

    def line(self, p, w, c):
        self.d.line(self.pt(p), fill=c, width=max(1, int(round(w / self.px))), joint="curve")


FIELDS = [((88, 112, 50), 5), ((103, 124, 58), 4), ((76, 104, 44), 4), ((151, 138, 80), 3), ((166, 150, 92), 2),
          ((117, 98, 66), 3), ((128, 108, 74), 2), ((118, 130, 62), 2), ((95, 101, 48), 1)]
MEADOWS = [((92, 118, 54), 5), ((101, 126, 60), 4), ((84, 108, 50), 4), ((112, 128, 66), 2)]
F_C = np.concatenate([[i] * w for i, (_, w) in enumerate(FIELDS)])
M_C = np.concatenate([[i] * w for i, (_, w) in enumerate(MEADOWS)])
OPEN, CONIFER, BROAD, SCRUB, TOWN, WATER, ORCHARD, BARE = range(8)


def jitter(c, amt=6):
    j = rng.integers(-amt, amt + 1)
    return tuple(int(np.clip(v + j + rng.integers(-2, 3), 0, 255)) for v in c)


def land_pictures(roads, river, streams, lakes, border_east, fence_corridor, B):
    col = Paint(PX, "RGB", (96, 118, 56))
    cov = Paint(PX, "L", OPEN)                         # what grows where
    # open land with no field drawn on the source map gets strips of its own
    a = 230.0
    for iz in range(int(SIZE / a) + 1):
        for ix in range(int(SIZE / a) + 1):
            cx, cz = X0 + ix * a, Z0 + iz * a
            ang = 0.5 * math.sin(cx / 2100.0) + 0.7 * math.cos(cz / 1700.0)
            c, s = math.cos(ang), math.sin(ang)
            for k in range(3):
                x, z, w, l = (k - 1) * 82.0, 0.0, 41.0, 125.0
                q = [(cx + (x + dx) * c - dz * s, cz + (x + dx) * s + dz * c) for dx, dz in ((-w, -l), (w, -l), (w, l), (-w, l))]
                col.d.polygon(col.pt(q), fill=jitter(FIELDS[rng.choice(F_C)][0]))
    lu = load("land_use", ["class", "subtype", "names"])
    order = {"meadow": 0, "farmland": 0, "residential": 2, "industrial": 3, "commercial": 3, "retail": 3, "orchard": 2,
             "allotments": 3, "farmyard": 3, "cemetery": 4, "quarry": 4, "grass": 3, "park": 3, "pitch": 5, "railway": 3}
    for r, g in sorted((q for q in lu if q[0]["class"] in order), key=lambda q: (order[q[0]["class"]], -q[1].area)):
        c = r["class"]
        for q in polys(g):
            if c in ("meadow", "farmland"):
                f = MEADOWS[rng.choice(M_C)][0] if c == "meadow" else FIELDS[rng.choice(F_C)][0]
                col.poly(q, jitter(f)); cov.poly(q, OPEN)
            elif c == "residential":
                col.poly(q, jitter((104, 112, 74), 3)); cov.poly(q, TOWN)
            elif c in ("industrial", "commercial", "retail", "railway"):
                col.poly(q, jitter((124, 122, 112), 4)); cov.poly(q, BARE)
            elif c == "farmyard":
                col.poly(q, jitter((122, 114, 92), 4)); cov.poly(q, TOWN)
            elif c in ("orchard", "allotments"):
                col.poly(q, jitter((94, 112, 58), 4)); cov.poly(q, ORCHARD)
            elif c == "cemetery":
                col.poly(q, (84, 104, 60)); cov.poly(q, TOWN)
            elif c == "quarry":
                col.poly(q, jitter((150, 140, 122))); cov.poly(q, BARE)
            elif c in ("grass", "park", "pitch"):
                col.poly(q, jitter((98, 126, 60), 4)); cov.poly(q, OPEN if c != "park" else TOWN)
    n_f = 0
    for r, g in sorted(load("land", ["class", "subtype", "source_tags"]), key=lambda q: -q[1].area):
        s = r["subtype"]
        if s not in ("forest", "shrub", "wetland", "grass"):
            continue
        tags = dict(r["source_tags"] or [])
        for q in polys(g):
            if q.area < 150:
                continue
            if s == "forest":
                leaf = tags.get("leaf_type", "")
                n_f += leaf != ""
                kind = {"needleleaved": CONIFER, "broadleaved": BROAD}.get(leaf)
                if kind is None:
                    kind = CONIFER if rng.random() < 0.5 else BROAD
                    if leaf == "mixed" or q.area > 60000:
                        kind = 200                    # mixed: patches, see below
                col.poly(q, (46, 66, 38)); cov.poly(q, kind)
                for ring in q.interiors:
                    hole = shapely.Polygon(ring)
                    if hole.area > 300:
                        col.poly(hole, jitter(MEADOWS[rng.choice(M_C)][0])); cov.poly(hole, OPEN)
            elif s == "shrub":
                col.poly(q, (84, 98, 52)); cov.poly(q, SCRUB)
            elif s == "wetland":
                col.poly(q, (92, 104, 58))
    log("forests with a known leaf type", n_f)
    c = np.asarray(col.im).copy()
    k = np.asarray(cov.im).copy()
    # mixed woods: spruce and beech in blobs of a few hundred metres
    noise = ndi.zoom(ndi.gaussian_filter(rng.standard_normal((NP // 8, NP // 8)), 3.2), 8, order=1)
    noise /= noise.std()
    fine = ndi.gaussian_filter(rng.standard_normal((NP, NP)).astype(np.float32), 1.0); fine /= fine.std()
    mix = k == 200
    k[mix] = np.where(noise[mix] + fine[mix] * 0.5 > -0.1, CONIFER, BROAD)
    woods = (k == CONIFER) | (k == BROAD)
    con = np.array([40, 58, 36]); bro = np.array([60, 76, 38]); aut = np.array([98, 86, 42])
    f = np.where((k == CONIFER)[woods][:, None], con, bro + (aut - bro) * np.clip(fine[woods] * 0.16 + noise[woods] * -0.1, 0, 0.5)[:, None])
    c[woods] = np.clip(f + fine[woods][:, None] * 5.0, 0, 255)
    # a dark rim where the wood stands over the field
    edge = woods & ~ndi.binary_erosion(woods, iterations=1)
    c[edge] = (c[edge] * 0.82).astype(np.uint8)
    open_ = ~woods
    c[open_] = np.clip(c[open_] + (fine[open_] * 2.6 + noise[open_] * 2.0)[:, None], 0, 255)
    col.im = Image.fromarray(c); col.d = ImageDraw.Draw(col.im)
    cov.im = Image.fromarray(k); cov.d = ImageDraw.Draw(cov.im)
    # water, streams with their trees
    for q in lakes:
        col.poly(q, (44, 62, 66)); cov.poly(q, WATER)
    for l in streams:
        col.line(l.coords, 5, (74, 92, 46))
    for p, h in river:
        col.line(p, RIVER_W + 12, (84, 104, 50)); col.line(p, RIVER_W, (44, 62, 64)); cov.line(p, RIVER_W + 8, WATER)
    # roofs, so a far-off town is red before its houses are drawn
    reds = [(126, 66, 48), (116, 60, 44), (134, 78, 56), (98, 62, 50), (92, 86, 82)]
    for x, z, l, w, yaw, h, t in B:
        c, s = math.cos(yaw) * 0.5, math.sin(yaw) * 0.5
        q = [(x + a * l * c + b * w * s, z - a * l * s + b * w * c) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        col.d.polygon(col.pt(q), fill=(120, 118, 112) if t == HALL else reds[int(rng.choice(5, p=(0.32, 0.26, 0.2, 0.12, 0.1)))])
    # the border strip: no trees, mown grass, the raked strip
    for q in polys(fence_corridor):
        m = Paint(PX, "L", 0); m.poly(q, 1)
        for ring in q.interiors:
            m.poly(shapely.Polygon(ring), 0)
        mk = np.asarray(m.im) == 1
        cc = np.asarray(col.im).copy(); kk = np.asarray(cov.im).copy()
        cc[mk] = np.clip(np.array([112, 118, 66]) + fine[mk][:, None] * 4, 0, 255); kk[mk] = BARE
        col.im = Image.fromarray(cc); col.d = ImageDraw.Draw(col.im)
        cov.im = Image.fromarray(kk); cov.d = ImageDraw.Draw(cov.im)
    for l in border_east["raked"]:
        col.line(l.coords, 7, (142, 122, 92))
    for l in border_east["patrol"]:
        col.line(l.coords, 5, (150, 148, 138))
    # roads, small ones first
    shade = {0: (92, 92, 92), 1: (88, 88, 88), 2: (90, 90, 90), 3: (94, 94, 92), 4: (98, 98, 94), 5: (108, 106, 98), 6: (112, 110, 104),
             7: (122, 118, 108), 8: (146, 134, 106), 9: (92, 92, 92), RAIL: (104, 96, 88)}
    for r in sorted(roads, key=lambda r: -r["cls"] if r["cls"] < 9 else -0.5):
        col.line(r["p"], max(r["w"], 6 if r["cls"] != 8 else 5), shade[r["cls"]])
        if r["cls"] != 8 or True:
            cov.line(r["p"], r["w"] + (9 if r["cls"] else 26), BARE) if r["cls"] < 7 or r["cls"] >= 9 else cov.line(r["p"], 7, BARE)
    a, b = STRIP
    d = (b - a) / np.linalg.norm(b - a)
    col.line([a, b], 38, (128, 127, 122)); cov.line([a - d * 60, b + d * 60], 90, BARE)
    for end, sgn in ((a, 1), (b, -1)):
        q = end + d * sgn * 110
        col.line([q - d * 90, q + d * 90], 150, (124, 123, 118)); cov.line([q - d * 130, q + d * 130], 200, BARE)
    # the outpost stands in the open
    al = shapely.Point((9.9322 - LON0) * KX, (LAT0 - 50.7236) * KZ).buffer(135)
    col.poly(al, (98, 116, 60)); cov.poly(al, OPEN)
    # the airfields, and meadow in place of the woods under their approaches
    k = np.asarray(cov.im).copy(); cc = np.asarray(col.im).copy()
    m = Paint(PX, "L", 0)
    for q in approaches():
        m.poly(q, 1)
    mk = (np.asarray(m.im) == 1) & np.isin(k, (CONIFER, BROAD, SCRUB, ORCHARD))
    k[mk] = OPEN; cc[mk] = np.clip(np.array([104, 122, 62]) + fine[mk][:, None] * 4, 0, 255)
    col.im = Image.fromarray(cc); col.d = ImageDraw.Draw(col.im)
    cov.im = Image.fromarray(k); cov.d = ImageDraw.Draw(cov.im)
    for area, _, _ in AIRFIELDS:
        q = area.buffer(-5)
        col.poly(q, (104, 120, 62)); cov.poly(q, BARE)
    return col.im, np.asarray(cov.im)


# --- buildings ----------------------------------------------------------------------------
HOUSE, SHED, BARN, HALL, CHURCH, BLOCK = range(6)


def buildings(lu, strip_keepout, corridor):
    rows = load("building", ["class", "subtype", "height", "num_floors", "roof_shape", "is_underground"])
    g = np.array([q[1] for q in rows], dtype=object)
    area = shapely.area(g)
    cen = shapely.centroid(g)
    ok = area >= 14
    ok &= ~np.array([bool(q[0]["is_underground"]) for q in rows])
    # the memorial at Point Alpha was built after 1990
    ok &= shapely.distance(cen, shapely.Point((9.9322 - LON0) * KX, (LAT0 - 50.7236) * KZ)) > 260
    ok &= ~shapely.contains(FIELDS_ALL.buffer(25), cen) & ~shapely.intersects(strip_keepout, g) & ~shapely.contains(corridor, cen)
    inside = shapely.box(X0 + 20, Z0 + 20, X0 + SIZE - 20, Z0 + SIZE - 20)
    ok &= shapely.contains(inside, cen)
    ind = shapely.union_all([q for r, h in lu if r["class"] in ("industrial", "commercial", "retail") for q in polys(h)])
    shapely.prepare(ind)
    farm = shapely.union_all([q for r, h in lu if r["class"] == "farmyard" for q in polys(h)])
    shapely.prepare(farm)
    in_ind, in_farm = shapely.contains(ind, cen), shapely.contains(farm, cen)
    rect = shapely.minimum_rotated_rectangle(g)
    out = []
    for i in np.nonzero(ok)[0]:
        if rect[i].geom_type != "Polygon":
            continue
        q = np.array(rect[i].exterior.coords)[:4]
        e0, e1 = q[1] - q[0], q[2] - q[1]
        l0, l1 = np.hypot(*e0), np.hypot(*e1)
        if l0 < l1:
            e0, l0, l1 = e1, l1, l0
        c = q.mean(0)
        r = rows[i][0]
        a = area[i]
        fill = a / max(l0 * l1, 1)
        if fill < 0.75:                       # L and U shapes: keep the footprint's area
            s = math.sqrt(max(fill, 0.35) / 0.8)
            l0, l1 = l0 * s, l1 * s
        cl = r["class"] or ""
        if cl in ("church", "chapel", "cathedral", "monastery"):
            t, h = CHURCH, 9.0
        elif a < 45 or cl in ("garage", "garages", "shed", "carport"):
            t, h = SHED, 2.6
        elif in_farm[i] or cl in ("barn", "farm_auxiliary", "stable", "cowshed", "sty"):
            t, h = BARN, 4.6
        elif in_ind[i] or a > 900 or cl in ("industrial", "warehouse", "retail", "commercial", "school", "hospital"):
            t, h = HALL, 6.5 + min(a / 1500, 3)
        elif a > 330 or cl == "apartments":
            t, h = BLOCK, 9.5
        else:
            t, h = HOUSE, 5.6 if a > 85 else 4.4
        if r["num_floors"] and t != CHURCH:
            h = max(h, min(r["num_floors"], 14) * 3.0)
        elif r["height"] and t in (HALL, BLOCK):
            h = min(max(3.5, r["height"] * 0.85), 45)
        yaw = math.atan2(-e0[1], e0[0]) % math.pi
        out.append((c[0], c[1], l0, l1, yaw, h, t))
    log("buildings", len(out), collections.Counter(o[6] for o in out))
    return np.array(out)


# --- the inner German border ---------------------------------------------------------------
def border_lines():
    b = [g for r, g in load("division_boundary", ["subtype"]) if r["subtype"] == "region"]
    box = shapely.box(X0 + 30, Z0 + 30, X0 + SIZE - 30, Z0 + SIZE - 30)
    # Hesse / Thuringia and Bavaria / Thuringia; the third one, Hesse / Bavaria, was no border
    te = [linemerge([q for q in lines(g)]) if g.geom_type != "LineString" else g for g in b]
    east = shapely.Point(23500, -22500)              # Buttlar, in the East
    te = [g for g in te if g.length > 0]
    te.sort(key=lambda g: g.distance(east))
    hb = min(te, key=lambda g: g.bounds[0] + (1e9 if g is te[0] else 0))
    use = [g for g in te if g is not hb]
    m = linemerge([q for g in use for q in lines(g)])
    m = m if m.geom_type == "LineString" else max(m.geoms, key=lambda q: q.intersection(box).length)
    inside = m.intersection(box)
    log("border", inside.geom_type, round(inside.length), [round(v) for v in inside.bounds])
    return m, box


def border_works(m, box):
    line = m.simplify(12)
    big = shapely.box(X0 - 9000, Z0 - 9000, X0 + SIZE + 9000, Z0 + SIZE + 9000)
    east_pt = shapely.Point(23500, -22500)
    halves = shapely.ops.split(shapely.box(*line.bounds).buffer(1).intersection(big), line)
    ddr = max((q for q in polys(shapely.GeometryCollection(halves.geoms)) if q.buffer(5).contains(east_pt)), key=lambda q: q.area)

    def inland(dist, smooth):
        core = ddr.buffer(-dist - smooth).buffer(smooth)      # rounds off the sharp corners
        edge = core.boundary.intersection(line.buffer(dist + smooth * 2.5 + 150)).intersection(box)
        e = [q for q in lines(linemerge([q for q in lines(edge)]) if edge.geom_type != "LineString" else edge) if q.length > 200]
        lim = shapely.box(*line.bounds).buffer(-60).boundary
        return [q for q in e if lim.distance(q.centroid) > 1 or True]
    ring = shapely.box(*line.bounds).boundary.buffer(dist_edge)
    works = {}
    for name, d, s in (("fence", 34.0, 60.0), ("raked", 41.0, 60.0), ("ditch", 48.0, 60.0), ("patrol", 56.0, 60.0), ("signal", 420.0, 200.0)):
        works[name] = [q for l in inland(d, s) for q in lines(l.difference(ring)) if q.length > 150]
        log("  ", name, round(sum(q.length for q in works[name])))
    corridor = shapely.union_all([l.buffer(46) for l in works["raked"]] + [l.buffer(9) for l in works["signal"]]).intersection(ddr)
    return works, corridor, ddr


dist_edge = 80.0


# --- sections -----------------------------------------------------------------------------
def pack_roads(roads, river, grid, sec):
    for r in roads:
        g = r["g"]
        p, h, br = r["p"], r["h"], r["on_bridge"]
        if r["in_tunnel"].any():
            continue
        walk(sec, p, h, br, r["cls"], r["w"])
    for p, h in river:
        walk(sec, p, h, np.zeros(len(p), bool), 20, RIVER_W)


def walk(sec, p, h, br, cls, w):
    """Cut a polyline into runs, one per section (by each piece's middle)."""
    mid = (p[:-1] + p[1:]) / 2
    sx = np.floor((mid[:, 0] - X0) / (SEC * CELL)).astype(int)
    sz = np.floor((mid[:, 1] - Z0) / (SEC * CELL)).astype(int)
    a = 0
    for i in range(1, len(mid) + 1):
        if i == len(mid) or sx[i] != sx[a] or sz[i] != sz[a]:
            if 0 <= sx[a] < NS and 0 <= sz[a] < NS:
                # one sample before and after, so the strips' ends turn the same way in both sections
                i0, i1 = max(a - 1, 0), min(i + 1, len(p) - 1)
                q = p[i0:i1 + 1]
                sec[sz[a] * NS + sx[a]]["roads"].append((cls, w, a - i0, i1 - i, q, h[i0:i1 + 1], br[i0:i1 + 1]))
            a = i


def main():
    dem = load_dem()
    base = float(dem(np.array([0.0]), np.array([0.0]))[0])
    ax = X0 + np.arange(N) * CELL
    az = Z0 + np.arange(N) * CELL
    gx, gz = np.meshgrid(ax, az)
    H = dem(gx, gz) - base
    log("ground from %.0f to %.0f m, pad %.0f m above the sea" % (H.min(), H.max(), base))
    grid = Grid(H)
    m, box = border_lines()
    works, corridor, ddr = border_works(m, box)
    river, streams, lakes = rivers_and_lakes(grid)
    # lakes lie flat
    for q in lakes:
        b = q.bounds
        i0, j0 = max(int((b[0] - X0) / CELL), 0), max(int((b[1] - Z0) / CELL), 0)
        i1, j1 = min(int((b[2] - X0) / CELL) + 2, N), min(int((b[3] - Z0) / CELL) + 2, N)
        if i1 <= i0 or j1 <= j0:
            continue
        inside = shapely.contains_xy(q.buffer(8), gx[j0:j1, i0:i1], gz[j0:j1, i0:i1])
        if inside.any():
            sub = H[j0:j1, i0:i1]
            sub[inside] = np.percentile(sub[inside], 15) - 0.5
    acc = new_acc()
    P = np.concatenate([p for p, _ in river]); HH = np.concatenate([h for _, h in river])
    stamp(P, HH - 1.0, np.full(len(P), RIVER_W / 2 + 3.0), 26.0, np.ones(len(P)), acc)
    apply_stamp(H, acc)
    bline = m.intersection(BOX)
    roads = load_roads(bline)
    straighten_strip(roads)
    roads = round_airfields(roads)
    log("roads", len(roads), collections.Counter(r["cls"] for r in roads))
    fit = road_heights(roads, grid)
    for group in (lambda c: c in (3, 4, 5, 6, 7), lambda c: c in (1, 2, 9, RAIL), lambda c: c == 0):
        acc = new_acc()
        pp, hh, ww = [], [], []
        for r in roads:
            if not group(r["cls"]):
                continue
            p, h, br = r["p"], r["h"], r["on_bridge"] | r["in_tunnel"]
            q = np.concatenate([p[:-1], (p[:-1] + p[1:]) / 2, p[-1:]])
            k = np.concatenate([h[:-1], (h[:-1] + h[1:]) / 2, h[-1:]])
            f = np.concatenate([br[:-1], br[:-1] | br[1:], br[-1:]])
            pp.append(q[~f]); hh.append(k[~f] - 0.15); ww.append(np.full((~f).sum(), r["w"] / 2 + 8.0))
        pp, hh, ww = map(np.concatenate, (pp, hh, ww))
        stamp(pp, hh, ww, 16.0, np.ones(len(pp)), acc)
        apply_stamp(H, acc)
    # the highway strip, its median and the aircraft parking at both ends
    a, b = STRIP
    L = np.linalg.norm(b - a); d = (b - a) / L; nr = np.array([-d[1], d[0]])
    s = (gx - a[0]) * d[0] + (gz - a[1]) * d[1]
    o = np.abs((gx - a[0]) * nr[0] + (gz - a[1]) * nr[1])
    half = np.where((s < 260) | (s > L - 260), 95.0, 34.0)
    out = np.maximum(o - half, np.maximum(-s, s - L))
    k = 1 - smoothstep(0, 60, out)
    near = k > 0
    H[near] += (np.polyval(fit, np.clip(s[near], -300, L + 300)) - 0.15 - H[near]) * k[near]
    # the airfields are level
    for area, level, _ in AIRFIELDS:
        x0, z0, x1, z1 = area.buffer(PAD_LEVEL_OUT).bounds
        i0, i1 = int((x0 - X0) / CELL), min(int((x1 - X0) / CELL) + 2, N)
        j0, j1 = int((z0 - Z0) / CELL), min(int((z1 - Z0) / CELL) + 2, N)
        dd = shapely.distance(area.buffer(-40), shapely.points(gx[j0:j1, i0:i1], gz[j0:j1, i0:i1]))
        sub = H[j0:j1, i0:i1]
        log("airfield ground before levelling", np.round(np.percentile(sub[dd <= 0], [0, 25, 50, 75, 100]), 1), "to", level)
        sub += (level - sub) * (1 - smoothstep(PAD_LEVEL_IN, PAD_LEVEL_OUT, dd))
    near = FIELDS_ALL.buffer(PAD_LEVEL_OUT)
    shapely.prepare(near)
    for r in roads:                               # roads near them follow the levelled ground
        c = r["p"]
        k = shapely.contains_xy(near, c[:, 0], c[:, 1]) & ~r["on_bridge"]
        if k.any():
            r["h"] = np.where(k, grid.at(c[:, 0], c[:, 1]) + 0.15, r["h"])
        if r["cls"] == 8:
            r["h"] = np.where(r["on_bridge"], r["h"], grid.at(c[:, 0], c[:, 1]) + 0.1)
    log("ground done", H.min(), H.max())
    lu = load("land_use", ["class"])
    keepout = shapely.LineString([a - d * 80, b + d * 80]).buffer(110)
    B = buildings(lu, keepout, corridor)
    im, cover = land_pictures(roads, river, streams, lakes, works, corridor, B)
    os.makedirs(ROOT + "/textures/germany", exist_ok=True)
    os.makedirs(ROOT + "/data/germany", exist_ok=True)
    im.save(ROOT + "/textures/germany/ground.webp", quality=88, method=4)
    log("ground picture", os.path.getsize(ROOT + "/textures/germany/ground.webp") // 1024, "kB")
    sec = [dict(roads=[], b=[], t=[]) for _ in range(NS * NS)]
    W = SEC * CELL
    for q in B:
        sec[int((q[1] - Z0) // W) * NS + int((q[0] - X0) // W)]["b"].append(q)
    pack_roads(roads, river, grid, sec)
    for name, cls in (("fence", 30), ("signal", 31), ("patrol", 32), ("raked", 33)):
        for l in works[name]:
            p = np.array(shapely.segmentize(l.simplify(0.5), 12.0).coords)
            walk(sec, p, grid.at(p[:, 0], p[:, 1]), np.zeros(len(p), bool), cls, {32: 3.0, 33: 6.0}.get(cls, 0.1))
    for area, level, _ in AIRFIELDS:              # a mesh fence round each airfield, inside the road
        p = np.array(shapely.segmentize(area.buffer(-9).exterior, 12.0).coords)
        walk(sec, p, grid.at(p[:, 0], p[:, 1]), np.zeros(len(p), bool), 31, 0.1)
    # single trees: mapped ones, tree rows, and the banks of the streams and rivers
    tr = []
    for r, g in load("land", ["class", "subtype"]):
        if r["class"] == "tree" and g.geom_type == "Point":
            tr.append((g.x, g.y, 0))
        elif r["class"] == "tree_row":
            for l in lines(g):
                for t in np.arange(0, l.length, 11.0):
                    q = l.interpolate(t); tr.append((q.x, q.y, 0))
    for l in streams:
        for t in np.arange(rng.random() * 20, l.length, 13.0):
            if rng.random() < 0.62:
                q = l.interpolate(t); o2 = rng.normal(0, 1, 2) * 3 + 2
                tr.append((q.x + o2[0], q.y + o2[1], 1))
    for p, h in river:
        for q0, q1 in zip(p[:-1], p[1:]):
            e = (q1 - q0) / max(np.hypot(*(q1 - q0)), 1e-3)
            for sgn in (-1, 1):
                if rng.random() < 0.75:
                    q = q0 + np.array([-e[1], e[0]]) * sgn * (RIVER_W / 2 + 4 + rng.random() * 5) + e * rng.random() * 12
                    tr.append((q[0], q[1], 1))
    for r in roads:                               # avenues: some country roads are lined with trees
        if r["cls"] in (3, 4, 5) and len(r["p"]) > 8 and rng.random() < 0.22:
            l = shapely.LineString(r["p"])
            for t in np.arange(6, l.length - 6, 14.0):
                q0, q1 = l.interpolate(t), l.interpolate(t + 1)
                e = np.array([q1.x - q0.x, q1.y - q0.y])
                sgn = 1 if rng.random() < 0.5 else -1
                q = np.array([q0.x, q0.y]) + np.array([-e[1], e[0]]) * sgn * (r["w"] / 2 + 3.5)
                tr.append((q[0], q[1], 0))
    tr = np.array(tr)
    k = (tr[:, 0] > X0) & (tr[:, 0] < X0 + SIZE) & (tr[:, 1] > Z0) & (tr[:, 1] < Z0 + SIZE)
    tr = tr[k]
    c = cover[((tr[:, 1] - Z0) / PX).astype(int), ((tr[:, 0] - X0) / PX).astype(int)]
    tr = tr[(c == OPEN) | (c == TOWN) | (c == SCRUB) | ((c == WATER) & (tr[:, 2] == 1) & (rng.random(len(tr)) < 0.5))]
    log("single trees", len(tr))
    for q in tr:
        sec[int((q[1] - Z0) // W) * NS + int((q[0] - X0) // W)]["t"].append(q)
    write(H, cover, sec, dem, base)
    places(roads, works, bline, grid, fit, cover, H, B)


def write(H, cover, sec, dem, base):
    zc = zstandard.ZstdCompressor(level=19)
    HQ = np.round(H * 16).astype(np.int32)
    W = SEC * CELL
    blobs, raw_len = [], []
    cov12 = cover[1::2, 1::2]                   # one byte per 12 m cell
    for sz in range(NS):
        for sx in range(NS):
            s = sec[sz * NS + sx]
            h = HQ[sz * SEC:sz * SEC + SEC + 1, sx * SEC:sx * SEC + SEC + 1]
            d = np.diff(h, axis=1, prepend=0)
            d[1:, 0] = np.diff(h[:, 0])
            x0, z0 = X0 + sx * W, Z0 + sz * W
            out = [d.astype("<i2").tobytes(), cov12[sz * SEC:(sz + 1) * SEC, sx * SEC:(sx + 1) * SEC].tobytes()]
            rb = [struct.pack("<H", len(s["roads"]))]
            for cls, w, skip0, skip1, p, hh, br in sorted(s["roads"], key=lambda r: r[0]):
                rb.append(struct.pack("<BBBBH", cls, int(round(w * 10)), skip0, skip1, len(p)))
                q = np.c_[np.round((p[:, 0] - x0) * 16), np.round((p[:, 1] - z0) * 16), np.round(hh * 16)].clip(-32768, 32767).astype("<i2")
                rb.append(q.tobytes()); rb.append(br.astype(np.uint8).tobytes())
            out += rb
            b = np.array(s["b"]).reshape(-1, 7)
            out.append(struct.pack("<H", len(b)))
            if len(b):
                out.append(np.c_[np.round((b[:, 0] - x0) * 32), np.round((b[:, 1] - z0) * 32)].astype("<u2").tobytes())
                out.append(np.c_[np.clip(np.round(b[:, 2] * 2), 1, 255), np.clip(np.round(b[:, 3] * 2), 1, 255),
                                 np.round(b[:, 4] / math.pi * 256) % 256, np.clip(np.round(b[:, 5] * 4), 1, 255), b[:, 6]].astype(np.uint8).tobytes())
            t = np.array(s["t"]).reshape(-1, 3)
            out.append(struct.pack("<H", len(t)))
            if len(t):
                out.append(np.c_[((t[:, 0] - x0) / 3).astype(int), ((t[:, 1] - z0) / 3).astype(int), t[:, 2]].clip(0, 255).astype(np.uint8).tobytes())
            raw = b"".join(out)
            raw_len.append(len(raw)); blobs.append(zc.compress(raw))
    # the far ground: 96 m apart, on past the edge of the map
    nc = int((SIZE + 2 * MARGIN) / COARSE) + 1
    cx = X0 - MARGIN + np.arange(nc) * COARSE
    cz = Z0 - MARGIN + np.arange(nc) * COARSE
    gx, gz = np.meshgrid(cx, cz)
    far = dem(gx, gz) - base
    k = int(MARGIN / COARSE)
    st = int(COARSE / CELL)
    far[k:k + (N - 1) // st + 1, k:k + (N - 1) // st + 1] = H[::st, ::st]
    woods = ((cover == CONIFER) | (cover == BROAD)).astype(np.float32)
    f = ndi.uniform_filter(woods, 16)
    wood = np.zeros((nc, nc), np.uint8)
    ix = np.clip(((cx - X0) / PX).astype(int), 0, NP - 1)
    iz = np.clip(((cz - Z0) / PX).astype(int), 0, NP - 1)
    wood[:] = np.round(f[np.ix_(iz, ix)] * 255)
    far_raw = np.round(far * 16).astype("<i2").tobytes() + wood.tobytes()
    farz = zc.compress(far_raw)
    head = struct.pack("<4sIffffIIII", b"FGM1", NS, X0, Z0, SIZE, MARGIN, nc, len(far_raw), len(farz), 0)
    off, table = 0, []
    for r, b in zip(raw_len, blobs):
        table.append(struct.pack("<III", off, len(b), r)); off += len(b)
    path = ROOT + "/data/germany/fulda.bin"
    with open(path, "wb") as fh:
        fh.write(head); fh.write(b"".join(table)); fh.write(farz); fh.write(b"".join(blobs))
    log("map file", os.path.getsize(path) // 1024, "kB; far part", len(farz) // 1024, "kB")


def open_spot(x, z, reach, cover, H, B, west_of=None):
    """The flattest open field within `reach` of (x, z): somewhere to land."""
    best = None
    near = B[(np.abs(B[:, 0] - x) < reach + 200) & (np.abs(B[:, 1] - z) < reach + 200)]
    for dz in range(-reach, reach + 1, 24):
        for dx in range(-reach, reach + 1, 24):
            px, pz = x + dx, z + dz
            i, j = int((px - X0) / PX), int((pz - Z0) / PX)
            if i < 20 or j < 20 or i > NP - 20 or j > NP - 20 or math.hypot(dx, dz) > reach:
                continue
            if (cover[j - 9:j + 10, i - 9:i + 10] != OPEN).any():
                continue
            if len(near) and np.hypot(near[:, 0] - px, near[:, 1] - pz).min() < 70:
                continue
            gi, gj = int((px - X0) / CELL), int((pz - Z0) / CELL)
            slope = np.ptp(H[gj - 3:gj + 4, gi - 3:gi + 4])
            score = slope + math.hypot(dx, dz) * 0.004
            if best is None or score < best[0]:
                best = (score, px, pz, slope)
    return best


def places(roads, works, bline, grid, fit, cover, H, B_):
    div = []
    for r, g in load("division", ["subtype", "class", "names", "population"]):
        if r["subtype"] in ("locality", "neighborhood", "macrohood", "microhood") and g.geom_type == "Point":
            n = r["names"]["primary"]
            if X0 + 200 < g.x < X0 + SIZE - 200 and Z0 + 200 < g.y < Z0 + SIZE - 200:
                div.append({"name": n, "x": round(g.x), "z": round(g.y), "pop": r["population"] or 0, "kind": r["class"] or r["subtype"]})
    div.sort(key=lambda d: -d["pop"])
    main_roads = []
    by = collections.defaultdict(list)
    for r in roads:
        if r["cls"] in (0, 1, 2):
            by[r["cls"]].append(r["g"])
    for c, gs in by.items():
        for l in lines(linemerge(gs)):
            if l.length > 700:
                main_roads.append({"cls": c, "points": [[round(x), round(z)] for x, z in l.simplify(12).coords]})
    B = {k: [[[round(x, 1), round(z, 1)] for x, z in shapely.segmentize(l.simplify(1.5), 40.0).coords] for l in v] for k, v in works.items()}
    B["line"] = [[[round(x, 1), round(z, 1)] for x, z in l.simplify(6).coords] for l in lines(bline)]
    alpha = ((9.9322 - LON0) * KX, (LAT0 - 50.7236) * KZ)       # Observation Post Alpha
    lzs = []
    for n, x, z, reach in (("OP ALPHA", *alpha, 420), ("AUTOBAHN STRIP", *(STRIP[0] * 0.5 + STRIP[1] * 0.5), 0), ("HUNFELD", None, None, 1500),
                           ("RASDORF", None, None, 1100), ("GEISA", None, None, 1500), ("TANN", None, None, 1500),
                           ("PETERSBERG", None, None, 1800), ("WASSERKUPPE", (9.9455 - LON0) * KX, (LAT0 - 50.4985) * KZ, 900)):
        if x is None:
            key = {"HUNFELD": "Hünfeld", "TANN": "Tann (Rhön)"}.get(n, n.title())
            q = next(d for d in div if d["name"] == key)
            x, z = q["x"], q["z"]
        if reach:
            _, x, z, sl = open_spot(x, z, reach, cover, H, B_)
            log("LZ", n, x, z, "slope over 72 m: %.1f m" % sl)
        lzs.append({"name": n, "x": round(float(x)), "z": round(float(z))})
    posts = []                                  # watchtowers along the patrol road
    for l in works["patrol"]:
        for k, t in enumerate(np.arange(300, l.length, 1300.0)):
            q = l.interpolate(t); posts.append([round(q.x), round(q.y), k % 3, round(float(grid.at(np.array([q.x]), np.array([q.y]))[0]), 1)])
    towers = [{"x": round(g.centroid.x), "z": round(g.centroid.y), "h": r["height"] or 0, "class": r["class"], "name": ((r["names"] or {}).get("primary") or "")}
              for r, g in load("infrastructure", ["class", "names", "height"]) if r["class"] in ("communication_tower",)]
    a, b = STRIP
    data = {"alpha": [round(v) for v in alpha], "lzs": lzs, "watchtowers": posts, "places": div, "roads": main_roads, "border": B["line"], "towers": towers,
            "strip": {"a": a.tolist(), "b": b.tolist(), "grade": float(fit[0]), "h0": float(fit[1])}}
    path = ROOT + "/data/germany/fulda.json"
    json.dump(data, open(path, "w"), separators=(",", ":"), ensure_ascii=False)
    log("places", len(div), "main roads", len(main_roads), "json", os.path.getsize(path) // 1024, "kB")


main()
