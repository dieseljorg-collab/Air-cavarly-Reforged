"""Works out the small details of every aircraft and writes them to data/detail_<model>.json (scripts/aircraft/aircraft_details.gd
draws them): python tools/detail/build.py [model ...]        (pip install bpy==5.3.1 pillow)

  screws   in a row round every pane (place.py), in the colour of the paint they sit on
  marks    warning stencils laid on the skin (marks.py), and static wicks on the trailing edges
  glints   places on the glass and on bare metal where the sun can flash: the way each one faces, and how much the
           skin turns there (radians to the next place), and the number of its pane

Run it again for a model whenever its .glb was rebuilt: the screws must sit on the new skin."""
import base64
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import marks
import numpy as np
from glb import Glb
from place import NOT_PANE, Skin, is_glass, round_panes

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
# what the model already has: the frames of these jets were built with their outer screws
HAVE_OUTSIDE = ("f15", "tornado", "rf4", "mig29", "su24", "su17", "f104", "mig21", "mig23")
SOVIET = ("mi8", "mi17", "mi35", "mi24v", "mi2", "mi6", "su25", "mig29", "su24", "su17", "mig21", "mig23")
MODELS = ("uh60 uh1b uh1y ch47 ch53 c130 ah64 ah1z bo105 mi8 mi17 gazelle mi35 littlebird mi2 mi6 mi24v su25 ah1f f16 a10_strike "
          "f15 tornado rf4 mig29 su24 su17 f104 mig21 mig23").split()


def b64(a, t):
    return base64.b64encode(np.ascontiguousarray(a).astype(t).tobytes()).decode()


def spread(p, n, count):
    """`count` of the points, as unlike each other in place and in direction as can be."""
    if len(p) <= count:
        return np.arange(len(p))
    q = np.concatenate([p * .35, n], 1)
    out = [int(np.argmax(p[:, 1]))]
    d = np.linalg.norm(q - q[out[0]], axis=1)
    while len(out) < count:
        k = int(np.argmax(d))
        out.append(k)
        d = np.minimum(d, np.linalg.norm(q - q[k], axis=1))
    return np.array(out)


def panes(v, t):
    """For every triangle the number of the pane it belongs to."""
    w = np.unique(np.round(v, 4), axis=0, return_inverse=True)[1].reshape(-1)
    own = list(range(w.max() + 1))

    def top(i):
        while own[i] != i:
            own[i] = own[own[i]]
            i = own[i]
        return i
    for a, b, c in w[t]:
        own[top(a)] = own[top(b)] = top(c)
    return [top(a) for a in w[t][:, 0]]


def glints(g, centre):
    gp, mp, number = [], [], {}
    for i, m, v, n, uv, t in g.parts():
        nm = g.nodes[i]["name"]
        if any(s in nm for s in NOT_PANE + ("Rotor", "Blade", "Gun", "Pilot", "Crew", "Seat", "Gear", "Wheel", "Inside", "Cabin_", "Pit")) and not is_glass(g.mats[m]["name"]):
            continue
        a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
        ar = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
        mid, nn = (a + b + c) / 3, n[t].mean(1)
        nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        if is_glass(g.mats[m]["name"]) and not any(s in nm for s in NOT_PANE):
            out = mid - np.stack([mid[:, 0] * 0, mid[:, 1] * 0 + centre[1], np.clip(mid[:, 2], centre[2], centre[2] + 9)], 1)
            nn = np.where((np.einsum("ij,ij->i", nn, out) < 0)[:, None], -nn, nn)
            gp += [(p, q, g.mover(i), number.setdefault((i, m, k), len(number))) for p, q, s, k in zip(mid, nn, ar, panes(v, t)) if s > 2e-4]
        elif g.mover(i) == -1:
            for k in np.nonzero(ar > 1.5e-3)[0]:
                _, r, me = g.sample(m, uv[t[k]].mean(0), "orm")
                if r < .42 and me > .45:
                    mp.append((mid[k], nn[k], -1, -1))
    out = []
    for pts, count in ((gp, 90), (mp, 30)):
        if not pts:
            out.append([])
            continue
        rows = []
        p, n = np.array([q[0] for q in pts]), np.array([q[1] for q in pts])
        ks = spread(p, n, count)
        p, n, mv, pane = p[ks], n[ks], [pts[k][2] for k in ks], [pts[k][3] if pts[k][3] >= 0 else 1000 + j for j, k in enumerate(ks)]
        for k in range(len(ks)):                           # how far the skin turns to the next place: nothing on a flat pane
            near = np.argsort(np.linalg.norm(p - p[k], axis=1))[1:5]
            turn = float(np.median(np.arccos(np.clip(n[near] @ n[k], -1, 1)))) if len(near) else 0.0
            rows.append((p[k], n[k], min(turn, .30), pane[k], mv[k]))
        out.append(rows)
    return out


def one(a):
    g = Glb(os.path.join(ROOT, "models", a + ".glb"))
    skin = Skin(g)
    glass = [v for i, m, v, n, uv, t in g.parts() if is_glass(g.mats[m]["name"]) and not any(s in g.nodes[i]["name"] for s in NOT_PANE)]
    v = np.concatenate(glass)
    front = v[v[:, 2] < v[:, 2].min() + 2.5]
    centre = np.array((0, front[:, 1].mean() - .25, front[:, 2].mean()))
    sc = round_panes(g, skin, centre, outside=a not in HAVE_OUTSIDE, start=-.016 if a == "f16" else .004)      # the F-16's frame is a bead over the glass's edge
    kind = 1 if a in SOVIET else 0
    parts = {}

    def part(mv):
        nm = g.nodes[mv]["name"] if mv >= 0 else "."
        return parts.setdefault(nm, {"inv": np.linalg.inv(g.world(mv)) if mv >= 0 else np.eye(4), "out": [], "in": [], "marks": [], "glass": [], "metal": []})
    for p, n, k, inner in sc:
        c = np.array(skin.colour(p, k))
        grey = c.mean()
        c = c * .55 + np.array((.47, .47, .48)) * .45 if inner else c * .90 + .012 + (.10 if grey < .15 else 0)
        q = part(g.mover(skin.tri[k][0]))
        q["in" if inner else "out"].append((q["inv"][:3, :3] @ n, q["inv"][:3] @ np.append(p, 1), np.clip(c, 0, 1)))
    for mv, arr in marks.build(a, g, skin):
        q = part(mv)
        r = q["inv"][:3, :3]
        q["marks"].append((arr[0] @ r.T + q["inv"][:3, 3], arr[1] @ r.T, *arr[2:]))
    for what, pts in zip(("glass", "metal"), glints(g, centre)):
        for p, n, turn, pane, mv in pts:
            q = part(mv)
            q[what].append(np.concatenate([q["inv"][:3] @ np.append(p, 1), q["inv"][:3, :3] @ n, [turn, pane]]))
    out = {"kind": kind, "parts": {}}
    for nm, q in parts.items():
        d = {}
        for s in ("out", "in"):
            if q[s]:
                at = np.array([x[1] for x in q[s]])
                assert abs(at).max() < 32
                d[s] = {"n": len(at), "at": b64(np.round(at * 1000), "<i2"), "way": b64(np.round(np.array([x[0] for x in q[s]]) * 127), "i1"), "col": b64(np.round(np.array([x[2] for x in q[s]]) * 255), "u1")}
        if q["marks"]:
            n0, vs, ns, us, cs, ix = 0, [], [], [], [], []
            for v, n, uv, col, t in q["marks"]:
                vs.append(v); ns.append(n); us.append(uv); cs.append(col); ix.append(t + n0)
                n0 += len(v)
            d["marks"] = {"v": b64(np.concatenate(vs), "<f4"), "n": b64(np.concatenate(ns), "<f4"), "uv": b64(np.concatenate(us), "<f4"), "col": b64(np.concatenate(cs), "<f4"), "ix": b64(np.concatenate(ix), "<i4")}
        for s in ("glass", "metal"):
            if q[s]:
                d[s] = [[round(float(x), 3) for x in r] for r in q[s]]
        if d:
            out["parts"][nm] = d
    f = os.path.join(ROOT, "data", "detail_%s.json" % a)
    open(f, "w").write(json.dumps(out, separators=(",", ":")) + "\n")
    return "%-11s screws out %4d in %4d, marks %d, glints %d + %d, %s, %d KB" % (a, sum(len(q["out"]) for q in parts.values()), sum(len(q["in"]) for q in parts.values()), sum(len(q["marks"]) for q in parts.values()),
                                                                          sum(len(q["glass"]) for q in parts.values()), sum(len(q["metal"]) for q in parts.values()), list(parts), os.path.getsize(f) >> 10)


if __name__ == "__main__":
    with ProcessPoolExecutor(4) as ex:
        for s in ex.map(one, sys.argv[1:] or MODELS):
            print(s, flush=True)
