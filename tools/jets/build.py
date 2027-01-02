"""Builds one of the jets: python tools/jets/build.py su25|f16 [--quick sheet.png view ...] [--sheet dir side ...] [--preview dir view ...] [--export out.glb]"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import jet_lib as J          # noqa: E402

J.S.BEVEL_SEGS = 1
A = sys.argv[1:]
mod = importlib.import_module(A[0])
b = mod.build()


def args(flag):
    out = []
    for v in A[A.index(flag) + 1:]:
        if v.startswith("-"):
            break
        out.append(v)
    return out


if "--quick" in A:
    o, *vs = args("--quick")
    J.K.sheet(b, mod.VIEWS, o, vs)
if "--sheet" in A:                  # laid over the drawing
    o, *vs = args("--sheet")
    for v in vs:
        J.K.overlay(mod.J.F, mod.SHEETS[v][0], os.path.join(o, "o_%s_%s.png" % (A[0], v)), *mod.SHEETS[v][1:])
if "--preview" in A:
    o, *vs = args("--preview")
    os.makedirs(o, exist_ok=True)
    for v in vs:
        q = mod.VIEWS[v](b)
        J.bpy.context.scene.frame_set(q[3] if len(q) > 3 else 1)
        J.K.beauty(os.path.join(o, "%s_%s.png" % (A[0], v)), *q[:3], samples=16)
if "--export" in A:
    J.bpy.context.scene.frame_set(1)
    J.S.export(args("--export")[0], b.root)
    from level import level
    level(args("--export")[0])
    if getattr(mod, "SHADE", None):
        from shade import shade
        shade(args("--export")[0], mod.SHADE)
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dragchute"))
    import tail_doors            # the brake parachute's doors, a node of their own
    tail_doors.cut(args("--export")[0])
    J.K.stats(b.root)
    mod.report(b)
