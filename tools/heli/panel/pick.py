"""pick.py <glb> <eye x y z> <yaw> <pitch> <fov> <spec.json>
spec: {"screens": [[page, [tl], [tr], [bl], [br]], ...], "dials": [[kind, [c], [rim]], ...]} pixels.
Prints GDScript dictionaries in the Godot model frame (x, z, -y)."""
import sys, math, json, subprocess
a = sys.argv[1:]
spec = json.load(open(a[7]))
pts = []
for s in spec.get("screens", []):
    pts += s[1:]
for d in spec.get("dials", []):
    pts += d[1:]
args = ["/tmp/bpyenv/bin/python", "-I", __import__("os").path.join(__import__("os").path.dirname(__import__("os").path.abspath(__file__)), "probe.py"), "--"] + a[:7] + ["/tmp/v5/_x.png"] + ["%s,%s" % tuple(p) for p in pts]
out = subprocess.run(args, capture_output=True, text=True).stdout
hits = []
for line in out.splitlines():
    if line.startswith("HIT"):
        hits.append(line)
import re
def parse(l):
    m = re.findall(r"\(([-0-9., ]+)\)", l)
    if len(m) < 2:
        raise SystemExit("MISS " + l)
    p = [float(v) for v in m[0].split(",")]
    n = [float(v) for v in m[1].split(",")]
    return p, n, l.split()[-2:]
print("#hits", len(hits), len(pts)) if len(hits) != len(pts) else None
P = [parse(h) for h in hits]
def g(v):   # blender -> godot model frame
    return (v[0], v[2], -v[1])
def vec(v):
    return "Vector3(%.4f, %.4f, %.4f)" % g(v)
def sub(a, b): return [a[i] - b[i] for i in range(3)]
def add(a, b): return [a[i] + b[i] for i in range(3)]
def mul(a, k): return [x * k for x in a]
def ln(a): return math.sqrt(sum(x * x for x in a))
def nz(a): return mul(a, 1 / ln(a))
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
import json as _j
RF = float(spec.get("radius_scale", 0.88))
outj = {"screens": [], "dials": []}
def G(v): return [round(x, 4) for x in g(v)]
k = 0
for s in spec.get("screens", []):
    tl, tr, bl, br = [P[k + i][0] for i in range(4)]
    k += 4
    c = mul(add(add(tl, tr), add(bl, br)), 0.25)
    right = nz(sub(add(tr, br), add(tl, bl)))
    upv = sub(add(tl, tr), add(bl, br))
    n = nz(cross(right, upv))
    up = nz(cross(n, right))
    w = (ln(sub(tr, tl)) + ln(sub(br, bl))) / 2
    h = (ln(sub(tl, bl)) + ln(sub(tr, br))) / 2
    outj["screens"].append({"center": G(c), "normal": G(n), "up": G(up), "size": [round(w, 3), round(h, 3)], "page": s[0]})
for d in spec.get("dials", []):
    c, n, info = P[k]
    rim = P[k + 1][0]
    k += 2
    outj["dials"].append({"center": G(c), "normal": G(n), "radius": round(ln(sub(rim, c)) * RF, 4), "kind": d[0]})
print("{\n \"screens\": [" + ",\n  ".join(_j.dumps(x) for x in outj["screens"]) + "],\n \"dials\": [\n  " + ",\n  ".join(_j.dumps(x) for x in outj["dials"]) + "]\n}")
