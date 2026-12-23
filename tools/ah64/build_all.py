"""Loads the AH-64 build scripts into Blender. Usage inside Blender:

    exec(open(r"<dir>/build_all.py").read())      # defines ah64_lib, B (the build module)
    B.build_refs(); B.build_hull(B.mats()) ...

or headless:  python tools/ah64/build_all.py --export models/ah64.glb
"""
import os
import sys
import types
import bpy

_HERE = os.environ.get("AH64_SCRIPTS", "")
if not _HERE:
    try:
        _HERE = os.path.dirname(os.path.abspath(__file__))
    except NameError:
        _HERE = r"C:\Users\diesel\Documents\AirCavalryReforged\ah64_scripts"


def _load(name, extra=None):
    mod = types.ModuleType(name)
    mod.__dict__.update(extra or {})
    path = os.path.join(_HERE, name + ".py")
    code = compile(open(path, encoding="utf-8").read(), path, "exec")
    exec(code, mod.__dict__)
    return mod


ah64_lib = _load("ah64_lib")
B = _load("ah64_build", {"ah64_lib": ah64_lib})

I = None
if "--import" in sys.argv or os.environ.get("AH64_IMPORT"):
    CTL = _load("../heli/heli_ctl")
    C = _load("ah64_cockpit", {"ah64_lib": ah64_lib, "ah64_build": B, "ah64_ctl": CTL})
    I = _load("ah64_import", {"ah64_lib": ah64_lib, "ah64_build": B, "ah64_cockpit": C})
    _SRC = sys.argv[sys.argv.index("--import") + 1] if "--import" in sys.argv else os.environ["AH64_IMPORT"]
    B.build_all = lambda *a, **k: I.build_all(_SRC)

if __name__ == "__main__" and "--export" in sys.argv:
    B.build_all()
    B.export_glb(sys.argv[sys.argv.index("--export") + 1])

if __name__ == "__main__" and "--preview" in sys.argv:
    # python tools/ah64/build_all.py --preview <out dir> [view ...]
    i = sys.argv.index("--preview")
    out = sys.argv[i + 1]
    args = sys.argv[i + 2:]
    views = []
    for a in args:
        if a.startswith("-"):
            break
        views.append(a)
    views = views or ["side_left", "front34", "rear34", "top", "front"]
    if "--export" not in sys.argv:
        B.build_all()
    os.makedirs(out, exist_ok=True)
    for v in views:
        if v.startswith("draw_"):
            kind = v[5:]
            B.drawing_view(os.path.join(out, v + ".png"), {"side": B.SIDE_CROP, "top": B.TOP_CROP, "front": B.FRONT_CROP}[kind], kind)
        else:
            B.preview(os.path.join(out, v + ".png"), v)
    if "--blend" in sys.argv:
        bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--blend") + 1])
