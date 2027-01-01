"""The dugout where the prisoner is questioned: models/captive/dugout.glb with its light baked in.
    /tmp/bpyenv/bin/python tools/captive/room.py <out folder> [draft]
Blender's axes, metres. The officer sits at the origin and looks to -y, the prisoner sits at y -1.5 and looks to +y."""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit as K
import pictures

OUT = sys.argv[1]
DRAFT = "draft" in sys.argv
PIC = "/tmp/captive_pictures"
pictures.make(PIC)
K.reset()
X0, X1, Y0, Y1, H = -2.1, 2.1, -2.5, 1.75, 2.16
MID = (0, -0.4, 1.1)
bark = K.stuff("bark", (0.24, 0.165, 0.10), (0.50, 0.36, 0.22), stretch=(1, 7, 7), scale=5, detail=12, fine=0.22, rough=0.7, spots=((0.14, 0.09, 0.055), 7.0, 0.66))
plank = K.wood("plank", (0.33, 0.235, 0.145), (0.56, 0.42, 0.27))
floor = K.wood("floor", (0.19, 0.145, 0.10), (0.36, 0.28, 0.195))
table = K.wood("table", (0.35, 0.22, 0.12), (0.56, 0.38, 0.225), 4.0)
green = K.paint("green", (0.245, 0.285, 0.185))
iron = K.paint("iron", (0.13, 0.125, 0.12), (0.30, 0.17, 0.10), 0.64)
black = K.stuff("black", (0.035, 0.034, 0.033), (0.065, 0.062, 0.06), scale=9)
brass = K.stuff("brass", (0.48, 0.36, 0.14), (0.72, 0.56, 0.26), scale=20)
white = K.paint("white", (0.80, 0.79, 0.74), (0.10, 0.10, 0.14), 0.72)
glass = K.stuff("glass", (0.25, 0.30, 0.30), (0.33, 0.38, 0.38), scale=3)
blanket = K.stuff("blanket", (0.25, 0.245, 0.225), (0.36, 0.35, 0.32), scale=30, fine=0.16)
pillow = K.stuff("pillow", (0.52, 0.49, 0.43), (0.66, 0.63, 0.56), scale=12, fine=0.06)
wire = K.stuff("wire", (0.05, 0.045, 0.045), (0.08, 0.075, 0.07), scale=5)
canvas = K.stuff("canvas", (0.29, 0.285, 0.195), (0.40, 0.39, 0.28), scale=18, fine=0.14)
paperm = K.stuff("paper", (0.80, 0.765, 0.67), (0.87, 0.84, 0.75), scale=10)
ash = K.stuff("ash", (0.36, 0.35, 0.34), (0.60, 0.59, 0.57), scale=60)
earth = K.stuff("earth", (0.10, 0.075, 0.05), (0.21, 0.155, 0.10), scale=8, fine=0.2)
rnd = K.R

# --- the shell: log walls, plank floor, a roof of logs on beams
D = 0.172
DOOR = (0.95, 1.72, 1.86)                                   # x from, x to, height, in the far wall
for i in range(13):
    z = 0.08 + i * D * 0.98
    for x, s in ((X0 - 0.075, 1), (X1 + 0.075, -1)):
        K.rod((x, Y0 - 0.1, z), (x, Y1 + 0.1, z), D / 2 * rnd.uniform(0.97, 1.05), bark, sides=14, cuts=5, rough=0.004, caps=False, inside=(0, -0.4, z))
    K.rod((X0 - 0.1, Y0 - 0.075, z), (X1 + 0.1, Y0 - 0.075, z), D / 2, bark, sides=12, cuts=3, rough=0.004, caps=False, inside=(0, 0, z), dens=0.25)
    far = [(X0 - 0.1, DOOR[0]), (DOOR[1], X1 + 0.1)] if z < DOOR[2] + 0.02 else [(X0 - 0.1, X1 + 0.1)]
    for a, b in far:
        K.rod((a, Y1 + 0.075, z), (b, Y1 + 0.075, z), D / 2 * rnd.uniform(0.97, 1.05), bark, sides=14, cuts=3, rough=0.004, caps=True, inside=(0, 0, z), dens=1.25)
n = 25
for i in range(n):                                          # the roof
    y = Y0 + (Y1 - Y0) * (i + 0.5) / n
    K.rod((X0 - 0.1, y, H + 0.085), (X1 + 0.1, y, H + 0.085), (Y1 - Y0) / n / 2 * 1.02, bark, sides=12, cuts=4, rough=0.004, caps=False, inside=(0, y, 0), dens=0.7)
for y in (-1.55, 0.25):                                     # beams with a post at each end
    K.rod((X0, y, H - 0.075), (X1, y, H - 0.075), 0.085, bark, sides=16, cuts=6, rough=0.004, caps=False)
    for x in (X0 + 0.10, X1 - 0.10):
        K.rod((x, y, 0), (x, y, H - 0.14), 0.078, bark, sides=16, cuts=5, rough=0.004, caps=False)
        s = -1 if x > 0 else 1
        K.box((0.05, 0.03, 0.17), (x + s * 0.05, y - 0.085, H - 0.18), iron, rot=(0, s * 0.6, 0))
y = Y0 - 0.05
while y < Y1 + 0.02:
    w = rnd.uniform(0.135, 0.165)
    x, step = X0 - 0.05, rnd.uniform(1.2, 2.6)
    while x < X1 + 0.05:
        e = min(x + step, X1 + 0.06)
        K.box((e - x - 0.004, w - 0.006, 0.03), ((x + e) / 2, y + w / 2, -0.015 + rnd.uniform(-0.002, 0.002)), floor, bevel=0.003, dens=0.6)
        x, step = e, rnd.uniform(1.6, 2.8)
    y += w
K.box((X1 - X0 + 0.3, Y1 - Y0 + 0.3, 0.02), (0, (Y0 + Y1) / 2, -0.045), earth, dens=0.15)

# --- the door, of planks, a little open to the dark steps
xa, xb, dh = DOOR
for x in (xa - 0.035, xb + 0.035):
    K.box((0.075, 0.22, dh + 0.07), (x, Y1 + 0.05, dh / 2), plank)
K.box((xb - xa + 0.145, 0.22, 0.08), ((xa + xb) / 2, Y1 + 0.05, dh + 0.04), plank)
for k in range(5):
    w = (xb - xa) / 5
    K.box((w - 0.004, 0.032, dh - 0.02), (xa + w * (k + 0.5), Y1 + 0.02, dh / 2 + 0.005), plank, jitter=0.001)
for z in (0.32, 1.52):
    K.box((xb - xa - 0.06, 0.028, 0.10), ((xa + xb) / 2, Y1 - 0.009, z), plank)
    K.box((0.34, 0.006, 0.035), (xb - 0.17, Y1 - 0.027, z), iron, bevel=0.001)
    K.rod((xb - 0.005, Y1 - 0.02, z - 0.035), (xb - 0.005, Y1 - 0.02, z + 0.035), 0.011, iron)
K.box((0.028, 0.095 * 11, 0.028), (0.0, 0.0, -5), plank)     # (spare: never seen)
bpy.data.objects.remove(K.ALL.pop())
K.box((1.28, 0.026, 0.09), ((xa + xb) / 2, Y1 - 0.007, 0.92), plank, rot=(0, math.radians(57), 0))
K.tube([(xa + 0.07, Y1 - 0.02, 0.90), (xa + 0.07, Y1 - 0.065, 0.92), (xa + 0.07, Y1 - 0.065, 1.04), (xa + 0.07, Y1 - 0.02, 1.06)], 0.009, iron, dens=2)
K.box((0.06, 0.012, 0.20), (xa + 0.07, Y1 - 0.004, 0.98), iron, bevel=0.002)

# --- the table between them: y from -1.02 to -0.34
TX, TY, TZ = 0.0, -0.70, 0.762
for k in range(5):
    w = 0.74 / 5
    K.box((1.62, w - 0.0025, 0.034), (TX, TY - 0.37 + w * (k + 0.5), TZ - 0.017 + rnd.uniform(-0.0006, 0.0006)), table, bevel=0.0025, dens=2.6)
for x in (-0.70, 0.70):
    for y in (-0.28, 0.28):
        K.box((0.065, 0.065, TZ - 0.035), (TX + x, TY + y, (TZ - 0.035) / 2), table)
    K.box((0.032, 0.56, 0.09), (TX + x, TY, TZ - 0.085), table)
K.box((1.40, 0.028, 0.10), (TX, TY - 0.29, TZ - 0.085), table)
K.box((1.40, 0.028, 0.10), (TX, TY + 0.29, TZ - 0.085), table)
# his chair
for x in (-0.20, 0.20):
    K.box((0.036, 0.036, 0.99), (x, 0.265, 0.495), plank, rot=(-0.06, 0, 0))
    K.box((0.036, 0.036, 0.43), (x, -0.14, 0.215), plank)
K.box((0.45, 0.44, 0.026), (0, 0.045, 0.405), plank)
for z in (0.70, 0.90):
    K.box((0.40, 0.02, 0.075), (0, 0.262 + (z - 0.5) * 0.06, z), plank)


def on(x, y):
    return (x, y, TZ)


# the desk lamp, turned into your eyes
LX, LY = -0.58, -0.47
K.lathe([(0.0, 0.0), (0.088, 0.0), (0.090, 0.008), (0.078, 0.020), (0.030, 0.030), (0.012, 0.042), (0.0, 0.042)], on(LX, LY), black, 28, dens=2.2)
neck = [(LX, LY, TZ + 0.03), (LX, LY, TZ + 0.22), (LX - 0.02, LY + 0.06, TZ + 0.40), (LX + 0.03, LY + 0.03, TZ + 0.475), (LX + 0.085, LY - 0.045, TZ + 0.455)]
K.tube(neck, 0.0075, brass, 10, dens=2.5)
HEAD = np.array([LX + 0.085, LY - 0.045, TZ + 0.455])
AIM = np.array([0.02, -1.50, 1.02]) - HEAD
AIM = AIM / np.linalg.norm(AIM)
q = __import__("mathutils").Vector(AIM).to_track_quat("Z", "Y").to_euler()
shade = [(0.020, -0.035), (0.026, -0.030), (0.030, 0.015), (0.052, 0.040), (0.086, 0.085), (0.092, 0.110)]
K.lathe(shade, tuple(HEAD), green, 28, tuple(q), dens=2.4)
K.lathe([(r - 0.003, z) for r, z in shade][::-1], tuple(HEAD), white, 28, tuple(q), dens=1.6)
bulb = K.lathe([(0.0, 0.098), (0.018, 0.092), (0.028, 0.072), (0.026, 0.050), (0.013, 0.025)][::-1], tuple(HEAD), K.glow("bulb", (1.0, 0.86, 0.62), 14), 16, tuple(q), dens=1.5)
K.tube([on(LX, LY + 0.06), (LX - 0.05, LY + 0.14, TZ + 0.004), (LX - 0.16, LY + 0.13, TZ + 0.003), (LX - 0.24, LY + 0.12, TZ - 0.02), (LX - 0.26, LY + 0.14, 0.3), (LX - 0.35, LY + 0.3, 0.01)], 0.0035, wire)

# the field telephone TA-57: a bakelite case, the handset across it, the crank
PX, PY = 0.56, -0.50
K.box((0.235, 0.165, 0.085), (PX, PY, TZ + 0.0425), black, (0, 0, -0.30), bevel=0.010, dens=2.4)
c, s = math.cos(-0.30), math.sin(-0.30)


def ph(x, y, z):
    return (PX + x * c - y * s, PY + x * s + y * c, TZ + z)


for x in (-0.075, 0.075):
    K.box((0.030, 0.075, 0.018), ph(x, 0.02, 0.092), black, (0, 0, -0.30), dens=2)
K.tube([ph(-0.105, 0.02, 0.122), ph(-0.05, 0.02, 0.133), ph(0.05, 0.02, 0.133), ph(0.105, 0.02, 0.122)], 0.0135, black, 12, dens=2.5)
for x in (-0.108, 0.108):
    K.lathe([(0.0, 0.0), (0.030, 0.0), (0.033, 0.008), (0.026, 0.022), (0.014, 0.034), (0.0, 0.036)], ph(x, 0.02, 0.096), black, 20, dens=2.4)
K.rod(ph(0.117, -0.04, 0.045), ph(0.138, -0.04, 0.045), 0.006, brass, dens=2)
K.rod(ph(0.138, -0.04, 0.045), ph(0.138, -0.085, 0.060), 0.0045, brass, dens=2)
K.rod(ph(0.138, -0.085, 0.060), ph(0.168, -0.085, 0.060), 0.007, black, dens=2)
K.box((0.085, 0.003, 0.030), ph(-0.03, -0.0835, 0.045), white, (0, 0, -0.30), bevel=0.0005, dens=2)
coil = [ph(0.11 + 0.018 * math.cos(t * 1.9), 0.02 + 0.018 * math.sin(t * 1.9) + t * 0.0105, max(0.004, 0.09 - t * 0.012)) for t in range(0, 24)]
K.tube(coil, 0.003, wire, 6)
K.tube([ph(-0.10, 0.08, 0.02), ph(-0.14, 0.16, 0.004), ph(-0.02, 0.28, 0.004), ph(0.02, 0.33, -0.05), ph(0.05, 0.36, -0.5)], 0.0032, wire, 6)
# tea in a glass with its metal holder, an ashtray with what he has smoked, cigarettes, matches, a pencil
K.lathe([(0.0, 0.002), (0.030, 0.002), (0.0325, 0.006), (0.0335, 0.060), (0.0325, 0.060), (0.031, 0.010)], on(0.30, -0.42), brass, 24, dens=3)
K.lathe([(0.0305, 0.010), (0.0320, 0.100), (0.0300, 0.100), (0.0290, 0.078), (0.0, 0.078)], on(0.30, -0.42), glass, 24, dens=2)
K.lathe([(0.0285, 0.0785), (0.0, 0.0787)], on(0.30, -0.42), K.stuff("tea", (0.20, 0.07, 0.02), (0.30, 0.11, 0.03), scale=2), 20, dens=2)
K.tube([(0.333, -0.42, TZ + 0.052), (0.368, -0.42, TZ + 0.052), (0.368, -0.42, TZ + 0.014), (0.333, -0.42, TZ + 0.014)], 0.003, brass, 8, dens=2)
AX, AY = 0.245, -0.63
K.lathe([(0.0, 0.0), (0.050, 0.0), (0.060, 0.022), (0.056, 0.024), (0.046, 0.007), (0.0, 0.006)], on(AX, AY), K.paint("tin", (0.42, 0.42, 0.40)), 24, dens=2.6)
K.lathe([(0.040, 0.008), (0.022, 0.013), (0.0, 0.015)], on(AX, AY), ash, 16, dens=2.4)
for k in range(7):
    a = k * 2.4 + 0.3
    p = np.array((AX + math.cos(a) * 0.024, AY + math.sin(a) * 0.024, TZ + 0.016 + 0.002 * (k % 3)))
    w = np.array((math.cos(a + 1.1), math.sin(a + 1.1), 0.16)) * 0.013
    K.rod(tuple(p - w), tuple(p + w), 0.0038, paperm, dens=2.5)
K.box((0.056, 0.086, 0.021), on(0.145, -0.475)[:2] + (TZ + 0.0105,), K.paint("packet", (0.55, 0.16, 0.12), (0.7, 0.66, 0.55), 0.6), (0, 0, 0.35), bevel=0.002, dens=2.6)
K.box((0.050, 0.037, 0.013), on(0.10, -0.405)[:2] + (TZ + 0.0065,), plank, (0, 0, -0.5), bevel=0.001, dens=2.4)
K.rod(on(-0.055, -0.475)[:2] + (TZ + 0.0085,), on(-0.175, -0.505)[:2] + (TZ + 0.0085,), 0.0036, K.paint("pencil", (0.60, 0.08, 0.07)), sides=6, dens=2.5)
# the dossier and the record on his side; they lie so that he can read them
K.box((0.235, 0.325, 0.010), (-0.33, -0.535, TZ + 0.005), K.stuff("card", (0.56, 0.41, 0.25), (0.66, 0.49, 0.31), scale=9), (0, 0, 0.16), bevel=0.001, dens=2.2)
K.label(PIC + "/dossier.png", 0.232, 0.322, (-0.33, -0.535, TZ + 0.0106), (0, 0, math.pi + 0.16), dens=3.2)
K.label(PIC + "/sheet.png", 0.205, 0.290, (-0.07, -0.515, TZ + 0.0016), (0, 0, math.pi - 0.10), dens=3.2)
K.label(PIC + "/sheet.png", 0.205, 0.290, (-0.055, -0.505, TZ + 0.0008), (0, 0, math.pi - 0.02), dens=2.6)

# --- the far wall: the plan on its board, the flag, coats
K.box((1.24, 0.022, 1.24), (-0.66, Y1 - 0.030, 1.36), plank, bevel=0.003)
K.label(PIC + "/plan.png", 1.16, 1.16, (-0.66, Y1 - 0.043, 1.36), (math.pi / 2, 0, 0), dens=2.6, grid=8, sag=lambda u, v: 0.004 * math.sin(u * 9) * math.sin(v * 7 + 1) + 0.003)
for x in (-1.22, -0.10):
    for z in (0.80, 1.92):
        K.lathe([(0.0, 0.006), (0.008, 0.004), (0.009, 0.0)][::-1], (x, Y1 - 0.046, z), brass, 10, (math.pi / 2, 0, 0), dens=2)


def flag(u, v):
    fold = math.sin(u * 15) * 0.020 + math.sin(u * 27 + 1) * 0.008
    return (X0 + 0.055 + fold * (1.15 - 0.55 * v) + 0.02, 1.60 - u * 1.02, 1.93 - (1 - v) * 0.54 - 0.014 * math.sin(u * 3.1))


fl = K.sheet(flag, 60, 14, K.picture(PIC + "/flag.png"), dens=1.5)
g = np.array([(i / 60, j / 14, 0) for i in range(61) for j in range(15)], np.float32)
fl.data.attributes["grain"].data.foreach_set("vector", g.ravel())
K.rod((X0 + 0.07, 1.56, 1.945), (X0 + 0.07, 0.30, 1.930), 0.010, plank)

# --- left: the bunk, a shelf with the wireless R-105 and its battery
BY0, BY1 = -2.2, -0.35
for y in (BY0, BY1):
    for x in (X0 + 0.07, X0 + 0.78):
        K.rod((x, y, 0), (x, y, 0.62), 0.032, bark, dens=0.6)
K.box((0.80, BY1 - BY0, 0.045), (X0 + 0.43, (BY0 + BY1) / 2, 0.42), plank, dens=0.6)
K.sheet(lambda u, v: (X0 + 0.02 + u * 0.83, BY0 + 0.04 + v * (BY1 - BY0 - 0.1), 0.50 + 0.03 * math.sin(u * math.pi) + 0.010 * math.sin(v * 19 + u * 4) - (0.16 * max(0, (u - 0.93) / 0.07) ** 1.5)), 22, 34, blanket, dens=0.8)
K.sheet(lambda u, v: (X0 + 0.14 + u * 0.52, BY1 - 0.40 + v * 0.30, 0.545 + 0.085 * (math.sin(u * math.pi) * math.sin(v * math.pi)) ** 0.45), 18, 12, pillow, dens=1.0)
SY = 0.66
K.box((0.36, 0.80, 0.030), (X0 + 0.20, SY + 0.26, 0.84), plank)
for y in (SY - 0.10, SY + 0.62):
    K.box((0.035, 0.035, 0.84), (X0 + 0.34, y, 0.42), plank)
RX = X0 + 0.20
K.box((0.20, 0.42, 0.25), (RX, SY + 0.20, 0.855 + 0.125), green, bevel=0.010, dens=2.0)
FX = RX + 0.101                                             # its front looks into the room
K.box((0.008, 0.385, 0.215), (FX, SY + 0.20, 0.98), K.paint("panel", (0.20, 0.215, 0.16)), bevel=0.002, dens=2.4)
for y, z, r in ((0.06, 1.03, 0.026), (0.06, 0.935, 0.020), (0.335, 0.935, 0.020), (0.335, 1.03, 0.014)):
    K.lathe([(r, 0.0), (r, 0.012), (r * 0.8, 0.020), (0.0, 0.020)], (FX + 0.003, SY + y, z), black, 18, (0, math.pi / 2, 0), dens=2.4)
K.box((0.004, 0.115, 0.055), (FX + 0.004, SY + 0.20, 1.035), K.glow("dial", (1.0, 0.72, 0.32), 1.5), bevel=0.0, dens=2.0)
for k in range(9):
    K.box((0.002, 0.0016, 0.020 + 0.012 * (k % 3 == 1)), (FX + 0.007, SY + 0.155 + k * 0.0112, 1.03), black, bevel=0.0, dens=1.5)
K.lathe([(0.030, 0.0), (0.030, 0.006), (0.0, 0.006)], (FX + 0.003, SY + 0.20, 0.930), black, 20, (0, math.pi / 2, 0), dens=2.0)
for k in range(5):
    K.box((0.003, 0.046, 0.003), (FX + 0.010, SY + 0.20, 0.912 + k * 0.009), iron, bevel=0.0, dens=1.5)
K.tube([(FX + 0.01, SY + 0.335, 0.935), (FX + 0.09, SY + 0.37, 0.88), (FX + 0.05, SY + 0.42, 0.862), (FX - 0.02, SY + 0.50, 0.862)], 0.004, wire)
K.rod((RX - 0.05, SY + 0.37, 1.10), (RX - 0.05, SY + 0.37, H), 0.004, iron)
K.box((0.22, 0.16, 0.19), (RX - 0.02, SY + 0.52, 0.855 + 0.095), green, bevel=0.006, dens=1.4)
for i in range(3):                                          # ammunition boxes under the shelf and beside it
    px, py, pz, r = ((X0 + 0.24, SY + 0.28, 0.095, 1.5708), (X0 + 0.24, SY + 0.28, 0.29, 1.62), (1.66, -1.02, 0.095, 1.50))[i]
    K.box((0.50, 0.34, 0.185), (px, py, pz), green, (0, 0, r), bevel=0.004, dens=1.0)
    for e in (-1, 1):
        ox, oy = math.cos(r) * 0.21 * e, math.sin(r) * 0.21 * e
        K.box((0.035, 0.356, 0.20), (px + ox, py + oy, pz), green, (0, 0, r), bevel=0.003, dens=0.8)
    nrm = np.array((math.sin(r), -math.cos(r))) * 0.1715
    K.label(PIC + "/crate%d.png" % (1 + i % 2), 0.36, 0.1125, (px + nrm[0], py + nrm[1], pz), (math.pi / 2, 0, r), dens=1.6)

# --- right: the iron stove with its pipe, firewood
GX, GY = 1.62, -0.12
K.lathe([(0.0, 0.16), (0.185, 0.16), (0.195, 0.18), (0.195, 0.62), (0.205, 0.63), (0.205, 0.655), (0.0, 0.66)], (GX, GY, 0), iron, 28, dens=1.2)
for k in range(3):
    a = k * 2.094 + 0.5
    K.rod((GX + math.cos(a) * 0.15, GY + math.sin(a) * 0.15, 0.17), (GX + math.cos(a) * 0.20, GY + math.sin(a) * 0.20, 0), 0.014, iron)
K.rod((GX + 0.05, GY + 0.04, 0.65), (GX + 0.05, GY + 0.04, H + 0.05), 0.062, iron, sides=20, dens=0.9)
for z in (1.06, 1.55):
    K.rod((GX + 0.05, GY + 0.04, z), (GX + 0.05, GY + 0.04, z + 0.022), 0.066, iron, sides=20)
DA = math.radians(205)                                      # its door faces the table
dx, dy = math.cos(DA), math.sin(DA)
K.box((0.19, 0.016, 0.15), (GX + dx * 0.197, GY + dy * 0.197, 0.37), iron, (0, 0, DA + math.pi / 2), bevel=0.004, dens=1.6)
for k in range(4):
    K.box((0.125, 0.004, 0.011), (GX + dx * 0.2065, GY + dy * 0.2065, 0.33 + k * 0.026), K.glow("coals", (1.0, 0.42, 0.10), 0.95), (0, 0, DA + math.pi / 2), bevel=0.0, dens=1.2)
K.lathe([(0.055, 0.0), (0.095, 0.008), (0.100, 0.13), (0.075, 0.155), (0.030, 0.165), (0.0, 0.18)], (GX - 0.06, GY - 0.05, 0.66), K.paint("kettle", (0.34, 0.37, 0.36), (0.07, 0.07, 0.08), 0.60), 24, dens=1.6)
K.tube([(GX - 0.155, GY - 0.07, 0.74), (GX - 0.215, GY - 0.08, 0.76), (GX - 0.235, GY - 0.085, 0.82)], 0.013, K.MATS["kettle"], 10)
K.tube([(GX - 0.06, GY - 0.135, 0.80), (GX - 0.06, GY - 0.12, 0.91), (GX - 0.06, GY + 0.02, 0.91), (GX - 0.06, GY + 0.035, 0.80)], 0.005, iron)
for k in range(8):
    K.rod((1.42 + 0.03 * (k % 2), -0.62 + 0.115 * (k % 4), 0.055 + 0.10 * (k // 4)), (1.88, -0.60 + 0.115 * (k % 4), 0.055 + 0.10 * (k // 4)), rnd.uniform(0.045, 0.056), bark, sides=10)

# --- the light: a bulb under a tin shade over the table, the wire along the logs
BX, BYY = 0.10, -0.35
K.lathe([(0.020, 0.095), (0.030, 0.070), (0.150, 0.0), (0.152, -0.006)], (BX, BYY, 1.86), green, 28, dens=1.4)
K.lathe([(0.147, -0.005), (0.145, 0.0), (0.027, 0.066)], (BX, BYY, 1.86), white, 28, dens=1.0)
K.lathe([(0.0, -0.030), (0.020, -0.024), (0.030, -0.002), (0.024, 0.026), (0.014, 0.06)], (BX, BYY, 1.86), K.glow("lamp", (1.0, 0.80, 0.50), 24), 16, dens=1.0)
K.tube([(BX, BYY, 1.95), (BX, BYY, H - 0.02), (BX + 0.02, BYY + 0.2, H - 0.01), (0.25, 0.17, H - 0.04), (0.9, 0.16, H - 0.07), (X1 - 0.1, 0.16, H - 0.08), (X1 - 0.02, 0.46, 1.6), (X1 - 0.02, 0.44, 1.3)], 0.005, wire, round_it=False)
K.box((0.05, 0.09, 0.12), (X1 - 0.035, 0.44, 1.30), black, bevel=0.006, dens=1.5)
# by the door: a greatcoat on its nail, a fire bucket


def coat(u, v):
    a = (u - 0.5) * 2
    wide = 0.235 * min(1, 0.30 + 5.0 * (1 - v)) ** 0.5 + 0.05 * (1 - v)
    out = 0.13 * (1 - a * a) ** 0.5 + 0.018 * math.sin(a * 14 + v * 2) * (1 - v)
    return (0.47 + a * wide, Y1 - 0.02 - out * (0.45 + 0.55 * min(1, (1 - v) * 3)), 0.55 + v * 1.16)


K.sheet(coat, 40, 30, K.stuff("coat", (0.235, 0.215, 0.165), (0.32, 0.295, 0.23), scale=24, fine=0.12), dens=1.0)
K.rod((0.47, Y1 + 0.01, 1.74), (0.47, Y1 - 0.09, 1.76), 0.007, iron)

# --- light and bake
sc = bpy.context.scene
w = bpy.data.worlds.new("w")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.0, 0.0, 0.0, 1)
sc.world = w


def lamp(kind, at, energy, colour, radius, aim=None, cone=None):
    l = bpy.data.lights.new("l", kind)
    l.energy, l.color = energy, K.lin(colour)
    l.shadow_soft_size = radius
    if cone:
        l.spot_size, l.spot_blend = cone
    o = bpy.data.objects.new("l", l)
    sc.collection.objects.link(o)
    o.location = at
    if aim is not None:
        o.rotation_euler = __import__("mathutils").Vector(aim).to_track_quat("-Z", "Y").to_euler()


lamp("POINT", (BX, BYY, 1.83), 34, (1.0, 0.88, 0.72), 0.03)
lamp("SPOT", tuple(HEAD + AIM * 0.075), 46, (1.0, 0.93, 0.80), 0.03, AIM, (math.radians(95), 0.35))
lamp("POINT", (GX + dx * 0.30, GY + dy * 0.30, 0.36), 2.2, (1.0, 0.45, 0.16), 0.06)
ob = K.join("Dugout")
K.unwrap(ob, 0.0018)
import time
t = time.time()
size = 1024 if DRAFT else 2048
lit = size // 2
colour = K.bake(ob, size, "DIFFUSE", 8, ("COLOR",))
light = K.bake(ob, lit, "DIFFUSE", 24 if DRAFT else 300, ("DIRECT", "INDIRECT"))
glowing = K.bake(ob, size, "EMIT", 1)
print("baked in %.0f s, %d triangles" % (time.time() - t, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
from PIL import Image
from scipy.ndimage import median_filter
light = median_filter(light, (3, 3, 1))
up = np.stack([np.asarray(Image.fromarray(light[..., k]).resize((size, size), Image.BICUBIC)) for k in range(3)], -1)
up = np.maximum(up, 0) * 2.1 + 0.03
up = up / (1 + up * 0.45)                                  # bright spots roll off as on film
final = colour * up + np.minimum(glowing, 1.0)
os.makedirs(OUT, exist_ok=True)
K.finish(ob, "/tmp/dugout.jpg", final)
print("UV use %.2f" % (colour.sum(-1) > 0).mean())
# the map on the table is a piece of its own: the game draws the positions on it
K.ALL.clear()
g = 14
me = K.label(PIC + "/table_map.jpg", 0.50, 0.50, (0.0, -0.865, TZ + 0.002), (0, 0, 0.07), grid=g, sag=lambda u, v: 0.0035 * abs(math.sin(u * math.pi * 4)) * abs(math.sin(v * math.pi * 4)) + 0.010 * max(0, u - 0.9) * 10 * max(0, v - 0.75))
uv = me.data.uv_layers.new(name="UVMap")
for l in me.data.loops:
    a, b = divmod(l.vertex_index, g + 1)
    uv.data[l.index].uv = (a / g, b / g)
for a in ("grain", "tone", "dens"):
    me.data.attributes.remove(me.data.attributes[a])
me.name = me.data.name = "TableMap"
me.data.materials.clear()
me.data.materials.append(bpy.data.materials.new("TableMap"))
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
me.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT + "/dugout.glb", export_format="GLB", use_selection=True, export_image_format="JPEG", export_image_quality=90, export_yup=True)
import shutil
shutil.copy(PIC + "/table_map.jpg", OUT + "/table_map.jpg")
if "look" in sys.argv:
    for l in [o for o in bpy.data.objects if o.type == "LIGHT"]:
        bpy.data.objects.remove(l)
    nt = ob.data.materials[0].node_tree
    im = next(x for x in nt.nodes if x.type == "TEX_IMAGE")
    e = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(im.outputs[0], e.inputs[0])
    nt.links.new(e.outputs[0], next(x for x in nt.nodes if x.type == "OUTPUT_MATERIAL").inputs[0])
    sc.view_settings.view_transform = "Standard"
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(66)
    cam.data.clip_start = 0.02
    sc.cycles.samples = 8
    sc.render.resolution_x, sc.render.resolution_y = 1280, 640
    for i, (at, to) in enumerate((((0.02, -1.62, 1.22), (0.0, 0.0, 1.05)), ((0.02, -1.62, 1.22), (-1.2, -0.2, 0.9)), ((0.02, -1.62, 1.22), (1.3, 0.1, 0.8)), ((0.0, -1.35, 1.25), (0.0, -0.65, 0.76)))):
        cam.location = at
        cam.rotation_euler = (__import__("mathutils").Vector(to) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = "/tmp/room_%d.png" % i
        bpy.ops.render.render(write_still=True)
