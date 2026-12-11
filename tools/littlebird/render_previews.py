"""Render Little Bird previews (Cycles, CPU) from the .blend that build_littlebird.py saves.

    /tmp/bpyenv/bin/python tools/littlebird/render_previews.py /tmp/littlebird.blend OUTDIR [REFDIR]

REFDIR holds side.jpg / top.jpg / front.jpg crops of the blueprint sheet; with it, the side,
top and front views are also rendered orthographic at the sheet's scale and laid over it.
"""
import bpy, math, os, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
BLEND, OUTDIR = args[0], args[1]
REFDIR = args[2] if len(args) > 2 else None
ONLY = os.environ.get("LB_ONLY", "")
os.makedirs(OUTDIR, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=BLEND)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = int(os.environ.get("LB_SAMPLES", "48"))
scene.cycles.use_denoising = True
scene.render.film_transparent = False
scene.view_settings.view_transform = 'AgX'
scene.frame_set(1)

world = bpy.data.worlds.new("W")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.62, 0.70, 0.80, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
sun.data.energy = 4.0
sun.data.angle = math.radians(3)
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(140))
scene.collection.objects.link(sun)
# ground
me = bpy.data.meshes.new("Ground")
me.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
gm = bpy.data.materials.new("GroundM"); gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.38, 0.31, 1)
me.materials.append(gm)
ground = bpy.data.objects.new("Ground", me)
scene.collection.objects.link(ground)

cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam

def fit(ah6=True, mh6=False):
    for name, show in (("LB_AH6", ah6), ("LB_MH6", mh6)):
        root = bpy.data.objects[name]
        for o in [root] + list(root.children_recursive):
            o.hide_render = (not show) or "Flash" in o.name

def look(loc, target, lens=50):
    cam.data.type = 'PERSP'
    cam.data.lens = lens
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()

def render(name, w=1600, h=1000):
    if ONLY and ONLY not in name:
        return
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.filepath = os.path.join(OUTDIR, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("rendered", scene.render.filepath)

for o in scene.objects:
    if "Flash" in o.name:
        o.hide_render = True
ground.hide_render = False
fit(True, False)
look((-6.2, 6.0, 2.6), (0, -0.4, 1.2), 40); render("lb_ah6_three_quarter")
look((5.5, -7.5, 4.0), (0, -1.0, 1.3), 40); render("lb_ah6_rear")
fit(False, True)
look((6.0, 5.6, 2.4), (0, -0.4, 1.1), 40); render("lb_mh6_three_quarter")
fit(True, False)
look((-2.2, 3.1, 1.55), (0.1, 1.0, 1.15), 28); render("lb_cockpit")
look((0.0, 4.0, 1.3), (0, 0, 1.2), 50); render("lb_front")

if REFDIR:
    # orthographic views on the blueprint: the crops' mapping is in the module docstring of
    # build_littlebird.py (79 px/m on the sheet, see tools/littlebird/README.md)
    ground.hide_render = True
    scene.render.film_transparent = True
    fit(False, False)
    cam.data.type = 'ORTHO'
    # side (port side, nose left): screenshot px = (187 - 79 y) * 1.2698, (239 - 79 z) * 1.2698
    s = 79 * 1.2698
    cam.data.ortho_scale = 800 / s
    cam.location = (-20, (187 - 400 / 1.2698) / 79, (239 - 300 / 1.2698) / 79)
    cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
    render("ortho_side", 800, 600)
    # top (nose left, starboard up): sx -> y = (607.6 - (395 + sx/1.2698)) / 79,
    # sy -> x = (801 - (640 + sy/1.2698)) / 79
    cam.location = ((801 - (640 + 300 / 1.2698)) / 79, (607.6 - (395 + 400 / 1.2698)) / 79, 20)
    cam.rotation_euler = (0, 0, math.radians(-90))
    render("ortho_top", 800, 600)
    # front: scale 82 px/m * 2.3077, centre sx 360 -> x 0, ground sy 555
    s2 = 82 * 2.3077
    cam.data.ortho_scale = 800 / s2
    cam.location = ((400 - 360) / s2 * -1, 20, (555 - 300) / s2)
    cam.rotation_euler = (math.radians(90), 0, math.radians(180))
    render("ortho_front", 800, 600)
