"""Loads the UH-1Y build scripts into Blender. Usage inside Blender:

    exec(open(r"<dir>/build_all.py").read())      # defines uh1y_lib, B (the build module)
    B.build_refs(); B.build_hull(B.mats()) ...

or headless:  python tools/uh1y/build_all.py --export models/uh1y.glb
"""
import os
import sys
import types
import bpy

_HERE = os.environ.get("UH1Y_SCRIPTS", "")
if not _HERE:
    try:
        _HERE = os.path.dirname(os.path.abspath(__file__))
    except NameError:
        _HERE = r"C:\Users\diesel\Documents\AirCavalryReforged\uh1y_scripts"


def _load(name, extra=None):
    mod = types.ModuleType(name)
    mod.__dict__.update(extra or {})
    path = os.path.join(_HERE, name + ".py")
    code = compile(open(path, encoding="utf-8").read(), path, "exec")
    exec(code, mod.__dict__)
    return mod


uh1y_lib = _load("uh1y_lib")
B = _load("uh1y_build", {"uh1y_lib": uh1y_lib})
B.CTL = _load("../heli/heli_ctl")
for _extra in ("uh1y_mech", "uh1y_pit", "uh1y_cabin", "uh1y_fit", "uh1y_hoist"):      # v3 detail modules: exec'd into the build namespace, replace its steps
    _p = os.path.join(_HERE, _extra + ".py")
    exec(compile(open(_p, encoding="utf-8").read(), _p, "exec"), B.__dict__)

if __name__ == "__main__" and "--export" in sys.argv:
    B.build_all()
    B.export_glb(sys.argv[sys.argv.index("--export") + 1])

if __name__ == "__main__" and "--preview" in sys.argv:
    # python tools/uh1y/build_all.py --preview <out dir> [view ...]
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
