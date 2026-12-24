"""Builds the Black Hawk: python tools/hawk/build.py uh60l [--export out.glb] [--preview dir view ...]
Same switches as tools/mil/build.py, whose kit it shares."""
import os
import runpy
import sys
_H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _H)
runpy.run_path(os.path.join(_H, "..", "mil", "build.py"), run_name="__main__")
