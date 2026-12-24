"""Builds one of our own Western helicopters: python tools/own/build.py ch47d [--export out.glb]
[--quick sheet.png view ...] [--preview dir view ...]. Same switches as tools/mil/build.py, whose kit it shares."""
import os
import runpy
import sys
_H = os.path.dirname(os.path.abspath(__file__))
for d in ("hawk", "own"):
    sys.path.insert(0, os.path.join(_H, "..", d))
runpy.run_path(os.path.join(_H, "..", "mil", "build.py"), run_name="__main__")
