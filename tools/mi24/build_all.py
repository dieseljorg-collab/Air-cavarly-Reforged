"""Loads the Mi-24A build scripts into Blender. Usage inside Blender:

    exec(open(r"<dir>/build_all.py").read())      # defines mi24_lib, B (the build module)
    B.build_refs(); B.build_hull(B.mats()) ...

or headless:  python tools/mi24/build_all.py --export models/mi24a.glb
"""
import os
import sys
import types

_HERE = os.environ.get("MI24_SCRIPTS", "")
if not _HERE:
    try:
        _HERE = os.path.dirname(os.path.abspath(__file__))
    except NameError:
        _HERE = r"C:\Users\diesel\Documents\AirCavalryReforged\mi24a_scripts"


def _load(name, extra=None):
    mod = types.ModuleType(name)
    mod.__dict__.update(extra or {})
    path = os.path.join(_HERE, name + ".py")
    code = compile(open(path, encoding="utf-8").read(), path, "exec")
    exec(code, mod.__dict__)
    return mod


mi24_lib = _load("mi24_lib")
B = _load("mi24_build", {"mi24_lib": mi24_lib})

if __name__ == "__main__" and "--export" in sys.argv:
    B.build_all()
    B.export_glb(sys.argv[sys.argv.index("--export") + 1])
