"""Loads the CH-47 build scripts into Blender. Usage inside Blender:

    exec(open(r"<dir>/build_all.py").read())      # defines ch47_lib, B (the build module)
    B.build_refs(); B.build_hull(B.mats()) ...

or headless:  python tools/ch47/build_all.py --export models/ch47.glb
"""
import os
import sys
import types
import bpy

_HERE = os.environ.get("CH47_SCRIPTS", "")
if not _HERE:
    try:
        _HERE = os.path.dirname(os.path.abspath(__file__))
    except NameError:
        _HERE = r"C:\Users\diesel\Documents\AirCavalryReforged\ch47_scripts"


def _load(name, extra=None):
    mod = types.ModuleType(name)
    mod.__dict__.update(extra or {})
    path = os.path.join(_HERE, name + ".py")
    code = compile(open(path, encoding="utf-8").read(), path, "exec")
    exec(code, mod.__dict__)
    return mod


ch47_lib = _load("ch47_lib")
B = _load("ch47_build", {"ch47_lib": ch47_lib})

if __name__ == "__main__" and "--export" in sys.argv:
    B.build_all()
    B.export_glb(sys.argv[sys.argv.index("--export") + 1])

if __name__ == "__main__" and "--preview" in sys.argv:
    # python tools/ch47/build_all.py --preview <out dir> [view ...]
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
