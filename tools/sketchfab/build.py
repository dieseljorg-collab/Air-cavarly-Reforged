"""Put a Sketchfab helicopter on one of the game's aircraft (see skf_lib.py for the route).

    python -I tools/sketchfab/build.py <id> <scene.gltf> --base <old game glb> --export <out.glb> [--preview <dir>]

<id> picks the module tools/sketchfab/<id>.py, which has build(src_path) and VIEWS / PREVIEW
settings. --base is the aircraft's glb from before the remake (`git show 5bfd1e3:models/ch47.glb`):
its nodes, clips, cockpit, crew and gun mounts are kept, its outside meshes replaced.
"""
import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import skf_lib as S  # noqa: E402


def main(argv):
    aid, src = argv[0], argv[1]
    opt = {}
    i = 2
    while i < len(argv):
        opt[argv[i].lstrip("-")] = argv[i + 1]
        i += 2
    mod = importlib.import_module(aid)
    S.reset()
    S.load_game(opt["base"])
    info = mod.build(src)
    print("BUILD", aid, info)
    if "preview" in opt:
        mod.previews(opt["preview"])
    if "export" in opt:
        S.export(opt["export"])
        print("EXPORTED", opt["export"], os.path.getsize(opt["export"]) // 1024, "KB")


if __name__ == "__main__":
    a = sys.argv
    main(a[a.index("--") + 1:] if "--" in a else a[1:])
