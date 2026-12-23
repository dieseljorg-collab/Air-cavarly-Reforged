"""Builds one of the Mil helicopters: python tools/mil/build.py mi17|mi35 [--export out.glb] [--preview dir view ...]"""
import importlib
import os
import sys
_H = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [_H, os.path.join(_H, "..", "heli")]
import heli_lib
heli_lib.BEVEL_SEGS = 1         # small boxes: a plain chamfer is enough on a phone
A = sys.argv[1:]
mod = importlib.import_module(A[0])
b = mod.build()
if "--preview" in A:
    i = A.index("--preview")
    os.makedirs(A[i + 1], exist_ok=True)
    vs = []
    for v in A[i + 2:]:
        if v.startswith("-"):
            break
        vs.append(v)
    if "--open" in A:
        import bpy
        bpy.context.scene.frame_set(61)
    mod.previews(b, A[i + 1], vs)
if "--quick" in A:                  # --quick sheet.png view ...: a contact sheet of fast views
    import mil_lib
    i = A.index("--quick")
    vs = []
    for v in A[i + 2:]:
        if v.startswith("-"):
            break
        vs.append(v)
    mil_lib.sheet(b, mod.VIEWS, A[i + 1], vs)
if "--blend" in A:
    import bpy
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(A[A.index("--blend") + 1]))
if "--export" in A:
    mod.export(b, A[A.index("--export") + 1])
