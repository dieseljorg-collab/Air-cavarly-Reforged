"""The command post from outside: models/captive/camp.glb (Tent, Dugout, Mast, Stores), colour with contact shade baked.
    /tmp/bpyenv/bin/python tools/captive/camp.py <out folder> [look]
Blender's axes, metres; the fronts look to -y."""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit as K
import pictures

OUT = sys.argv[1]
PIC = "/tmp/captive_pictures"
pictures.make(PIC)
K.reset()
bark = K.stuff("bark", (0.24, 0.165, 0.10), (0.50, 0.36, 0.22), stretch=(1, 7, 7), scale=5, detail=12, fine=0.22, rough=0.7, spots=((0.14, 0.09, 0.055), 7.0, 0.66))
plank = K.wood("plank", (0.31, 0.25, 0.18), (0.52, 0.43, 0.31))
green = K.paint("green", (0.245, 0.285, 0.185))
iron = K.paint("iron", (0.17, 0.165, 0.155), (0.30, 0.17, 0.10), 0.64)
canvas = K.stuff("canvas", (0.30, 0.30, 0.195), (0.40, 0.395, 0.27), scale=2.2, fine=0.10, spots=((0.25, 0.235, 0.16), 1.3, 0.66))
dark = K.stuff("dark", (0.02, 0.018, 0.015), (0.045, 0.04, 0.032), scale=4)
rope = K.stuff("rope", (0.44, 0.38, 0.27), (0.56, 0.50, 0.37), scale=30)
earth = K.stuff("earth", (0.20, 0.155, 0.10), (0.36, 0.285, 0.19), scale=3.0, fine=0.25, spots=((0.24, 0.30, 0.13), 2.0, 0.55))
grass = K.stuff("grass", (0.17, 0.215, 0.09), (0.33, 0.37, 0.17), scale=5.0, fine=0.35, spots=((0.27, 0.21, 0.13), 1.2, 0.63))
sack = K.stuff("sack", (0.40, 0.36, 0.25), (0.53, 0.48, 0.345), scale=14, fine=0.15)
rnd = K.R
DONE = []


def group(name, at):
    DONE.append((name, list(K.ALL), at))
    K.ALL.clear()


# --- the big lined tent, 7.0 x 5.0 m, its wall 1.7 and its ridge 3.0 high; the door in the gable
L, W, EAVE, TOP = 7.0, 5.0, 1.70, 3.05


def sagged(t, s):
    return -0.10 * math.sin(t * math.pi) * (0.55 + 0.45 * abs(math.sin(s * math.pi * 3.5)))


for s in (-1, 1):
    K.sheet(lambda u, v: (s * (v * (W / 2 + 0.22)), -L / 2 - 0.12 + u * (L + 0.24), TOP - v * (TOP - EAVE + 0.10) + sagged(v, u) - 0.03 * (abs(u - 0.5) < 0.49)), 44, 14, canvas, thick=0.012, dens=0.9)
    K.sheet(lambda u, v: (s * (W / 2 + 0.05 * math.sin(u * 40) * v + 0.06 * v * v), -L / 2 + u * L, (EAVE + 0.02) * (1 - v)), 60, 8, canvas, dens=0.9)
    K.sheet(lambda u, v: (s * (W / 2 + 0.235), -L / 2 - 0.12 + u * (L + 0.24), EAVE - 0.09 - v * (0.13 + 0.05 * abs(math.sin(u * 44)))), 88, 2, canvas, dens=0.7)
    for k in range(4):
        y = -L / 2 + 1.05 + k * (L - 2.1) / 3             # windows, rolled flaps over them
        K.box((0.012, 0.52, 0.42), (s * (W / 2 + 0.035), y, 1.12), dark, bevel=0.0, dens=0.5)
        K.rod((s * (W / 2 + 0.07), y - 0.30, 1.375), (s * (W / 2 + 0.07), y + 0.30, 1.375), 0.038, canvas, sides=10)
        for q in (-0.13, 0.13):
            K.box((0.010, 0.022, 0.42), (s * (W / 2 + 0.045), y + q, 1.12), canvas, bevel=0.0, dens=0.5)
        K.box((0.010, 0.52, 0.022), (s * (W / 2 + 0.045), y, 1.12), canvas, bevel=0.0, dens=0.5)
    for k in range(6):                                     # guy lines and their pegs
        y = -L / 2 + k * L / 5
        K.rod((s * (W / 2 + 0.2), y, EAVE - 0.08), (s * (W / 2 + 1.75), y * 1.05, 0.06), 0.007, rope, sides=5, dens=0.6)
        K.rod((s * (W / 2 + 1.80), y * 1.05, -0.1), (s * (W / 2 + 1.72), y * 1.05, 0.16), 0.02, bark, sides=7, dens=0.6)
for s in (-1, 1):                                           # the gables; the front one has the doorway
    def gable(u, v, s=s):
        x = (u - 0.5) * W
        top = TOP - abs(x) / (W / 2) * (TOP - EAVE) - 0.05
        return (x, s * L / 2 + s * 0.03 * math.sin(u * 30) * (1 - v), v * top)
    K.sheet(gable, 40, 10, canvas, dens=0.9)
K.box((1.00, 0.02, 1.92), (0, -L / 2 - 0.045, 0.96), dark, bevel=0.0, dens=0.4)
for s in (-1, 1):                                           # the door's flaps, tied back
    K.sheet(lambda u, v: (s * (0.50 + 0.17 * u * (1 - 0.55 * math.sin(v * math.pi)) + 0.02), -L / 2 - 0.07 - 0.05 * abs(math.sin(u * 9 + v)), 1.98 * v), 10, 14, canvas, thick=0.012, dens=0.9)
K.rod((-0.56, -L / 2 - 0.09, 2.03), (0.56, -L / 2 - 0.09, 2.03), 0.05, canvas, sides=10)
for y in (-L / 2 - 0.02, L / 2 + 0.02):
    K.rod((0, y, 0), (0, y, TOP + 0.10), 0.035, bark, sides=10)
    f = -1 if y < 0 else 1
    K.rod((0, y, TOP + 0.02), (0, y + f * 2.5, 0.05), 0.007, rope, sides=5)
K.rod((1.35, 1.9, 1.9), (1.35, 1.9, 3.35), 0.065, iron, sides=14)     # the stove pipe with its hat
K.lathe([(0.15, 0.0), (0.0, 0.10)], (1.35, 1.9, 3.40), iron, 14)
for s in (-1, 1):                                           # earth heaped against the foot
    K.sheet(lambda u, v: (s * (W / 2 - 0.05 + v * 0.55), -L / 2 - 0.1 + u * (L + 0.2), 0.17 * (1 - v) ** 1.5 + 0.025 * math.sin(u * 37 + v * 5) * (1 - v) - 0.03 * v), 50, 5, earth, dens=0.6)
group("Tent", 0)

# --- the dugout: a mound of turf over the log roof, a passage between log walls to the door, all at ground level
MW, ML = 4.0, 4.9


def mound(u, v):
    a, b = (u - 0.5) * 2, (v - 0.5) * 2
    r = max(0.0, 1 - (abs(a) ** 2.6 + abs(b) ** 2.6)) ** 0.62
    x, y = a * MW, b * ML + 3.4
    z = 2.50 * r + 0.07 * math.sin(x * 5) * math.cos(y * 4.3) * min(1, r * 2)
    if abs(x) < 0.80 and y < 1.75:
        z = -0.12
    elif abs(x) < 1.15 and y < 1.75:
        z = min(z, 2.05 * min(1, max(0, (y + 1.3) / 1.9)))
    return (x, y, z - 0.10)


K.sheet(mound, 66, 78, grass, dens=0.6)
for s in (-1, 1):                                           # the walls of the passage, lower towards the front
    for i in range(12):
        z = 0.06 + i * 0.168
        K.rod((s * 0.80, -1.30 + 0.17 * i, z), (s * 0.80, 1.80, z), 0.086, bark, sides=10, cuts=3, rough=0.004)
    K.rod((s * 0.70, 1.56, -0.1), (s * 0.70, 1.56, 2.06), 0.085, bark, sides=12)
    K.rod((s * 0.70, 0.20, -0.1), (s * 0.70, 0.20, 1.42), 0.075, bark, sides=12)
for i in range(6):                                          # a duckboard
    K.box((1.20, 0.30, 0.035), (0, -1.15 + i * 0.46, 0.03 + rnd.uniform(-0.004, 0.004)), plank, rot=(0, 0, rnd.uniform(-0.02, 0.02)), dens=0.9)
for i in range(3):
    K.rod((-1.45, 1.47 + 0.17 * i, 2.14), (1.45, 1.47 + 0.17 * i, 2.14), 0.09, bark, sides=12, cuts=4, rough=0.004)
K.box((1.44, 0.06, 2.10), (0, 1.76, 1.02), dark, bevel=0.0, dens=0.5)
for k in range(6):
    K.box((0.208, 0.045, 1.98), (-0.53 + k * 0.212, 1.70, 1.00), plank, dens=0.9)
for z in (0.38, 1.58):
    K.box((1.20, 0.04, 0.11), (0, 1.66, z), plank)
K.tube([(0.50, 1.67, 0.92), (0.50, 1.60, 0.94), (0.50, 1.60, 1.09), (0.50, 1.67, 1.11)], 0.011, iron)
for row in range(3):                                        # sandbags round the top
    for s in (-1, 1):
        for k in range(4):
            x = s * (0.98 + 0.44 * k + 0.20 * (row % 2))
            K.lathe([(0.0, -0.085), (0.10, -0.075), (0.125, 0.0), (0.10, 0.075), (0.0, 0.085)], (x, 1.62 + 0.05 * k, 2.26 - 0.07 * k + row * 0.15), sack, 12, (rnd.uniform(-0.06, 0.06), rnd.uniform(-0.05, 0.05), 0.0))
            K.ALL[-1].scale = (1.85, 1.05, 1.0)
K.rod((1.2, 4.0, 2.0), (1.2, 4.0, 3.15), 0.06, iron, sides=14)
K.lathe([(0.13, 0.0), (0.0, 0.09)], (1.2, 4.0, 3.2), iron, 14)
K.rod((-1.62, -0.9, 1.45), (-1.62, -0.9, -0.1), 0.025, bark)     # the sign
K.box((0.62, 0.02, 0.24), (-1.62, -0.935, 1.30), K.paint("white", (0.78, 0.76, 0.70)), dens=1.2)
K.label(PIC + "/sign.png", 0.62, 0.24, (-1.62, -0.9465, 1.30), (math.pi / 2, 0, 0), dens=1.6)
group("Dugout", 1)

# --- the aerial: three pipes, guyed, four rods out at the top
for i in range(3):
    K.rod((0, 0, i * 3.6), (0, 0, (i + 1) * 3.6), 0.045 - i * 0.008, green, sides=10)
    K.rod((0, 0, (i + 1) * 3.6 - 0.08), (0, 0, (i + 1) * 3.6 + 0.08), 0.058 - i * 0.008, iron, sides=10)
for k in range(4):
    a = k * math.pi / 2 + 0.4
    K.rod((0, 0, 10.8), (math.cos(a) * 1.5, math.sin(a) * 1.5, 11.5), 0.014, iron, sides=6)
    for h in (7.2, 10.6):
        K.rod((0, 0, h), (math.cos(a) * h * 0.5, math.sin(a) * h * 0.5, 0.04), 0.006, iron, sides=4, dens=0.4)
    K.rod((math.cos(a) * 3.62, math.sin(a) * 3.62, -0.1), (math.cos(a) * 3.58, math.sin(a) * 3.58, 0.18), 0.022, iron, sides=6)
K.box((0.5, 0.5, 0.05), (0, 0, 0.02), plank)
group("Mast", 2)

# --- ammunition boxes, fuel drums, a table
n = 0
for z in range(3):
    for x in range(3 - z):
        r = rnd.uniform(-0.05, 0.05)
        px, py, pz = (x - 1 + z * 0.5) * 0.98, 0.0, 0.10 + z * 0.215
        K.box((0.90, 0.42, 0.195), (px, py, pz), green, (0, 0, r), bevel=0.004)
        for e in (-1, 1):
            K.box((0.045, 0.44, 0.210), (px + 0.33 * e, py, pz), green, (0, 0, r), bevel=0.003)
        K.label(PIC + "/crate%d.png" % (1 + n % 2), 0.44, 0.1375, (px, py - 0.2125, pz), (math.pi / 2, 0, r), dens=1.3)
        n += 1
for k, (x, y) in enumerate(((2.2, 0.1), (2.85, 0.15), (2.5, 0.72))):
    K.lathe([(0.0, 0.0), (0.285, 0.0), (0.292, 0.012), (0.285, 0.024), (0.285, 0.29), (0.297, 0.305), (0.285, 0.32), (0.285, 0.57), (0.297, 0.585), (0.285, 0.60), (0.285, 0.85), (0.292, 0.865), (0.285, 0.875), (0.27, 0.86), (0.0, 0.86)],
        (x, y, 0), green, 24, dens=0.9)
    K.lathe([(0.035, 0.0), (0.035, 0.012), (0.0, 0.012)], (x + 0.17, y, 0.86), iron, 12)
group("Stores", 3)

# --- bake them all in one picture, then apart again
for name, obs, i in DONE:
    for o in obs:
        o.location.x += i * 20                            # (no shade from one on the other)
        K.ALL.append(o)
bpy.context.view_layer.update()
K.box((70, 30, 0.02), (30, 0, -1.2), dark, dens=0.0)
K.ALL.pop()
w = bpy.data.worlds.new("w")
bpy.context.scene.world = w
w.light_settings.distance = 1.6
ob = K.join("Camp")
K.unwrap(ob, 0.0015)
colour = K.bake(ob, 2048, "DIFFUSE", 8, ("COLOR",))
ao = K.bake(ob, 2048, "AO", 32)
from scipy.ndimage import median_filter
ao = np.clip(median_filter(ao, (3, 3, 1)), 0, 1)
K.finish(ob, "/tmp/camp.jpg", colour * (0.30 + 0.70 * ao))
import bmesh
made = []
for name, _, i in DONE:
    o = ob.copy()
    o.data = ob.data.copy()
    o.name = o.data.name = name
    bpy.context.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if abs(v.co.x - i * 20) > 10], context="VERTS")
    for v in bm.verts:
        v.co.x -= i * 20
    bm.to_mesh(o.data)
    made.append(o)
    print(name, sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles")
bpy.data.objects.remove(ob)
bpy.ops.object.select_all(action="DESELECT")
for o in made:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT + "/camp.glb", export_format="GLB", use_selection=True, export_image_format="JPEG", export_image_quality=88, export_yup=True)
