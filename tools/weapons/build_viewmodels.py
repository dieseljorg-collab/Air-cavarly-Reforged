"""The Marine's first-person weapons (MarineViewModel): models/marine_viewmodels.glb.

Built from the same parts as the soldiers' weapons (build_infantry_weapons.py), with what the
player sees up close added: Marine optics (TA31 RCO 4x with an RMR on top, EOTech EXPS3 on the
SAW, the M110's Leupold), the M203 for the grenadier, the magazine as its own child mesh ("Mag",
pulled out on a reload) and gloved hands with MARPAT sleeves (the right hand on the grip in the
weapon mesh, the left hand the child "HandL" so it can fetch the new magazine).

Same convention as the soldiers' weapons: origin at the top of the pistol grip, barrel along +Y in
Blender (-Z in the game). Markers: Muzzle, Ejection, and one per sight where the eye goes:
SightRCO, SightRMR, SightHolo, SightScope.

    /tmp/bpyenv/bin/python -I tools/weapons/build_viewmodels.py [out.glb]
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_infantry_weapons as W   # noqa: E402
import bpy                           # noqa: E402

GLOVE = (0.33, 0.28, 0.21)          # coyote flight gloves
KNUCKLE = (0.27, 0.23, 0.17)
SLEEVE = (0.55, 0.48, 0.36)         # MARPAT desert, rolled down
SLEEVE_DARK = (0.41, 0.34, 0.24)


def right_hand(w):
    """Right hand round the pistol grip, finger on the trigger guard, thumb over the selector."""
    w.plate([(-0.062, -0.012), (-0.016, 0.002), (0.006, -0.03), (-0.016, -0.1), (-0.07, -0.096), (-0.078, -0.045)],
            0.048, GLOVE, bevel=0.006)
    for z, y in ((-0.047, 0.005), (-0.067, -0.003), (-0.087, -0.011)):
        w.cyl((-0.026, y, z), (0.026, y, z), 0.0095, KNUCKLE, seg=8)
    w.cyl((0.018, -0.006, -0.012), (0.019, 0.028, -0.014), 0.0078, GLOVE, seg=8)          # index along the guard
    w.cyl((0.019, 0.028, -0.014), (0.016, 0.04, -0.022), 0.0072, GLOVE, seg=8)
    w.cyl((-0.021, -0.038, -0.022), (-0.019, -0.002, 0.012), 0.0088, GLOVE, seg=8)        # thumb
    w.cyl((0.004, -0.062, -0.064), (0.02, -0.105, -0.092), 0.027, GLOVE, seg=12)          # cuff
    w.cyl((0.02, -0.105, -0.092), (0.03, -0.13, -0.108), 0.033, SLEEVE_DARK, seg=12)
    w.cyl((0.03, -0.13, -0.108), (0.1, -0.44, -0.27), 0.036, SLEEVE, seg=12, r1=0.05)


def left_hand(name, yh, zh):
    """Left hand cupping the handguard (or the M203) from below at (yh, zh = its underside)."""
    h = W.Weapon(name)
    h.box((0.003, yh, zh - 0.013), (0.052, 0.078, 0.022), GLOVE, bevel=0.006)
    for i in range(4):
        y = yh - 0.027 + i * 0.019
        h.cyl((0.026, y, zh - 0.012), (0.034, y, zh + 0.018), 0.0085, KNUCKLE, seg=8)
    h.cyl((-0.026, yh - 0.03, zh - 0.008), (-0.03, yh + 0.028, zh + 0.016), 0.009, GLOVE, seg=8)   # thumb
    h.cyl((-0.004, yh - 0.04, zh - 0.02), (-0.03, yh - 0.085, zh - 0.048), 0.026, GLOVE, seg=12)    # cuff
    h.cyl((-0.03, yh - 0.085, zh - 0.048), (-0.042, yh - 0.11, zh - 0.062), 0.033, SLEEVE_DARK, seg=12)
    h.cyl((-0.042, yh - 0.11, zh - 0.062), (-0.17, yh - 0.4, zh - 0.25), 0.036, SLEEVE, seg=12, r1=0.05)
    return h


def vm_m4(name, m203):
    w = W.m4a1(name, optic="rco", m203=m203, vfg=False, mag_child=True)
    right_hand(w)
    bore = 0.058
    if m203:
        w.children.append(left_hand(name + "_HandL", 0.31, bore - 0.062 - 0.0235))
    else:
        w.children.append(left_hand(name + "_HandL", 0.215, bore - 0.045))
    w.marker("Ejection", (0.016, 0.02, 0.058))
    w.marker("SightRCO", (0, -0.0585, W.RCO_AXIS))
    w.marker("SightRMR", (0, 0.03, W.RMR_AXIS))
    return w


def vm_m249():
    w = W.m249("VM_M249", optic="eotech")
    right_hand(w)
    w.children.append(left_hand("VM_M249_HandL", 0.27, 0.004))
    w.marker("Ejection", (0.03, 0.06, 0.05))
    w.marker("SightHolo", (0, 0.093, 0.127 + W.EOTECH_AXIS))
    return w


def vm_m110():
    w = W.m110("VM_M110", mag_child=True)
    right_hand(w)
    w.children.append(left_hand("VM_M110_HandL", 0.26, 0.06 - 0.04))
    w.marker("Ejection", (0.016, 0.03, 0.06))
    w.marker("SightScope", (0, -0.1155, 0.14))
    return w


BUILDERS = [lambda: vm_m4("VM_M4", False), lambda: vm_m4("VM_M4_M203", True), vm_m249, vm_m110]


def build(out_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    coll = bpy.context.scene.collection
    mat = W.make_material()
    objs = []
    for fn in BUILDERS:
        w = fn()
        tris = w.tri_count() + sum(c.tri_count() for c in w.children)
        ob = w.build_mesh(coll, mat)
        objs.append(ob)
        print("%-12s %5d tris" % (ob.name, tris))
    bpy.ops.export_scene.gltf(filepath=out_path, export_format='GLB', export_vertex_color='ACTIVE',
                              export_apply=True, export_yup=True, export_cameras=False, export_lights=False)
    print("wrote", out_path)
    return objs


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = args[0] if args else os.path.join(HERE, "..", "..", "models", "marine_viewmodels.glb")
    build(os.path.abspath(out))
