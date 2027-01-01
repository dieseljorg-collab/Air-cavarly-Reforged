"""models/captive/people.glb: /tmp/bpyenv/bin/python tools/captive/build_people.py <out.glb> [piece ...]
(pip install bpy==5.3.1 scikit-image). The vertex colours are sRGB with the contact shade worked in."""
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import people as P
from sdf import noise

# piece: (shape, grid m, triangles)
A, B = 0.18, 0.42
PIECES = {
    "Officer_Head": (lambda: P.head("officer"), 0.0016, 26000),
    "Officer_Body": (lambda: P.body("officer"), 0.0030, 64000),
    "Officer_Up": (lambda: P.upper_arm(P.KHAKI, 21), 0.003, 3600),
    "Officer_Lo": (lambda: P.fore_arm(P.KHAKI, 31), 0.003, 3600),
    "Officer_HandL": (lambda: P.hand((0.22, 0.25, 0.28, 0.32)), 0.0015, 6000),
    "Officer_HandR": (lambda: P.hand((0.10, 0.62, 0.72, 0.80)), 0.0015, 6000),
    "Guard_Head": (lambda: P.head("guard"), 0.002, 15000),
    "Guard_Body": (lambda: P.body("guard"), 0.0036, 30000),
    "Guard_Up": (lambda: P.upper_arm(P.COTTON, 41), 0.0035, 2400),
    "Guard_Lo": (lambda: P.fore_arm(P.COTTON, 51), 0.0035, 2400),
    "Guard_Hand": (lambda: P.hand((0.85, 0.9, 0.92, 0.95), P.SKIN2), 0.0018, 4000),
    "You_Lo": (lambda: P.fore_arm(P.SAGE, 61), 0.0028, 5000),
    "You_Hand": (lambda: P.hand((0.30, 0.34, 0.40, 0.46), P.SKIN2, True), 0.0015, 11000),
    "Eye": (P.eye, 0.0012, 1400),
}
JAW = np.array([0, -0.005, 0.135 - 0.020])


def drop_jaw(v):
    """The head's corners with the mouth open: what lies under the lips turns about the jaw's joint."""
    q = v - np.array([0, -0.015, 0.135])
    low = np.clip((-0.0490 - q[:, 2]) / 0.0012, 0, 1) * np.clip((-q[:, 1] - 0.005) / 0.05, 0, 1)
    low *= np.clip((q[:, 2] + 0.128) / 0.022, 0, 1) * np.clip((0.050 - np.abs(q[:, 0])) / 0.022, 0, 1)
    a = 0.12 * low
    y, z = v[:, 1] - JAW[1], v[:, 2] - JAW[2]
    out = v.copy()
    out[:, 1] = JAW[1] + y * np.cos(a) - z * np.sin(a)
    out[:, 2] = JAW[2] + y * np.sin(a) + z * np.cos(a)
    return out


def make(name):
    shape, step, tris = PIECES[name]
    shape = shape()
    v, t = shape.mesh(step)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], t.tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    sm = ob.modifiers.new("s", "SMOOTH")
    sm.factor, sm.iterations = 0.5, 1
    dec = ob.modifiers.new("d", "DECIMATE")
    dec.ratio = min(1.0, tris / len(t))
    for m in ("s", "d"):
        bpy.ops.object.modifier_apply(modifier=m)
    me = ob.data
    n = len(me.vertices)
    p = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    tri = np.empty(len(me.polygons) * 3, np.int32)
    me.polygons.foreach_get("vertices", tri)
    if name == "Eye":
        col = P.eye_colours(p)[tri]
    else:
        col, shade = shape.colours(p)
        shade = 0.45 + 0.55 * shade
        shade *= 1 + 0.035 * noise(p * 160, 9) + 0.045 * noise(p * 22, 8)
        t = tri.reshape(-1, 3)
        col = col[t]
        # a triangle on the edge of two stuffs is of one of them: the leather must not run into the wool
        edge = (np.ptp(col, axis=1).sum(-1) > 0.16).nonzero()[0]
        if len(edge):
            col[edge] = shape.colours(p[t[edge]].mean(1))[0][:, None]
        col = (col * shade[t][..., None]).reshape(-1, 3)
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    a.data.foreach_set("color", np.concatenate([np.clip(col, 0, 1), np.ones((len(col), 1))], 1).astype(np.float32).ravel())
    me.shade_smooth()
    if name.endswith("Head"):
        ob.shape_key_add(name="Basis")
        k = ob.shape_key_add(name="Jaw")
        k.data.foreach_set("co", drop_jaw(p).ravel())
        k.value = 0.0
    print(name, len(me.polygons), "triangles", flush=True)
    return ob


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if sys.argv[2:] and sys.argv[2].endswith(".blend"):      # pieces made side by side, put together
        for f in sys.argv[2:]:
            with bpy.data.libraries.load(f) as (src, dst):
                dst.objects = src.objects
            for o in dst.objects:
                o.data.materials.clear()
                bpy.context.collection.objects.link(o)
    else:
        for piece in sys.argv[2:] or PIECES:
            make(piece)
    m = bpy.data.materials.new("people")
    for o in bpy.data.objects:
        o.data.materials.append(m)
    bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=True,
        export_morph=True, export_morph_normal=True, export_animations=False, export_yup=True)
    if os.environ.get("BLEND"):
        bpy.ops.wm.save_as_mainfile(filepath=os.environ["BLEND"])
