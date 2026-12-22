"""Build one helicopter from its imported glTF (see heli_lib.py for the route).

    python -I tools/heli/build.py <id> <scene.gltf> [--export models/<id>.glb] [--preview <dir>] [--blend <file>]

<id> picks the module tools/heli/<id>.py, which has build(src_path) -> (root, info) and
previews(out_dir, info).
"""
import importlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import heli_lib as S  # noqa: E402


def main(argv):
    aid, src = argv[0], argv[1]
    opt = {}
    i = 2
    while i < len(argv):
        opt[argv[i].lstrip("-")] = argv[i + 1]
        i += 2
    mod = importlib.import_module(aid)
    root, info = mod.build(src)
    if getattr(mod, "SNAP_LOOSE", True):
        # fit pass: small pieces of the hull that float a little clear of everything go onto it
        import heli_mech as M
        names = getattr(mod, "SNAP_OBJECTS", None)
        M.snap_loose([o for o in root.children_recursive if o.type == 'MESH' and (o.name in names if names else o.name.endswith("_Body"))])
    print("BUILD", aid, json.dumps(info, default=str))
    if "blend" in opt:
        S.bpy.ops.wm.save_as_mainfile(filepath=opt["blend"])
    if "export" in opt:
        S.export(opt["export"], root)
        print("EXPORTED", opt["export"], os.path.getsize(opt["export"]) // 1024, "KB")
    if "preview" in opt:
        mod.previews(opt["preview"], info)


if __name__ == "__main__":
    a = sys.argv
    main(a[a.index("--") + 1:] if "--" in a else a[1:])
