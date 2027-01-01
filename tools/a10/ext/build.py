"""Builds the A-10A's outside: python tools/a10/ext/build.py [--export out.glb] [--quick sheet.png view ...] [--preview dir view ...]"""
import os
import sys
_H = os.path.dirname(os.path.abspath(__file__))
_T = os.path.join(_H, "..", "..")
sys.path[:0] = [_H, os.path.join(_T, "mil"), os.path.join(_T, "heli"), os.path.join(_T, "jets")]
import heli_lib
heli_lib.BEVEL_SEGS = 1
import a10_ext as mod
import mil_lib
A = sys.argv[1:]


def names(flag, skip):
    out = []
    for v in A[A.index(flag) + 1 + skip:]:
        if v.startswith("-"):
            break
        out.append(v)
    return out


b = mod.build()
if "--quick" in A:
    mil_lib.sheet(b, mod.VIEWS, A[A.index("--quick") + 1], names("--quick", 1))
if "--preview" in A:
    d = A[A.index("--preview") + 1]
    os.makedirs(d, exist_ok=True)
    mod.previews(b, d, names("--preview", 1))
if "--export" in A:
    mod.export(b, A[A.index("--export") + 1])
