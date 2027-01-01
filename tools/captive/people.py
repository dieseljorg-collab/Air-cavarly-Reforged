"""The interrogating officer, his guard and the prisoner's own hands, out of soft shapes (sdf.py).
Every piece has its joint at its origin, so that scripts/captive/captive_figure.gd can bend it: body (hips on the
floor's origin), head (the neck joint), eyes and lids (the middle of the eye), upper arm (shoulder, hanging down), fore arm
(elbow) and hand (wrist, fingers down, palm to the front). Left is +x."""
import numpy as np

from sdf import Shape, noise

KHAKI = (0.335, 0.325, 0.195)            # the officer's wool tunic
COTTON = (0.47, 0.425, 0.27)             # the conscript's
SAGE = (0.33, 0.37, 0.27)                # a flight suit
SKIN = (0.74, 0.545, 0.43)
SKIN2 = (0.78, 0.60, 0.48)
RED = (0.62, 0.07, 0.06)
GOLD = (0.78, 0.60, 0.22)
STRAP = (0.25, 0.15, 0.08)
BLACK = (0.055, 0.052, 0.05)
STEEL = (0.235, 0.265, 0.19)

NECK = np.array([0, 0.005, 1.155])       # the neck joint, seated
SHOULDER = np.array([0.185, 0.015, 1.035])
UPPER, FORE = 0.285, 0.255


def rx(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ry(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rz(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def head(kind):
    """The origin is the neck joint; the head's middle lies 13 cm over it. kind: officer, guard."""
    s = Shape()
    o = np.array([0, -0.015, 0.135])
    old = kind == "officer"
    skin = np.array(SKIN if old else SKIN2)
    rosy = skin * (1.0, 0.86, 0.82)
    hair = np.array((0.23, 0.20, 0.17) if old else (0.36, 0.26, 0.15))

    def P(x, y, z):
        return o + (x, y, z)
    w = 1.0 if old else 0.95
    s.ball(P(0, 0.012, 0.045), (0.075, 0.094, 0.083), skin)
    s.ball(P(0, -0.030, -0.012), (0.060 * w, 0.060, 0.080), skin, 0.03)
    s.ball(P(0, -0.050, 0.055), (0.058, 0.036, 0.040), skin, 0.02)
    for x in (-1, 1):
        s.rod(P(x * 0.056 * w, 0.008, -0.045), P(x * 0.018, -0.072, -0.088), 0.017, 0.016, skin, 0.03)
        s.ball(P(x * 0.043, -0.062, -0.008), (0.021, 0.018, 0.016), rosy if old else skin, 0.022)
        s.ball(P(x * 0.036, -0.056, -0.045), (0.022, 0.024, 0.026), skin, 0.025)
    s.ball(P(0, -0.080, -0.090), (0.019, 0.014, 0.014), skin, 0.018)
    s.rod(P(0, 0.018, -0.145), P(0, 0.012, -0.040), 0.056 if old else 0.053, 0.053, skin, 0.03)
    s.ball(P(0, -0.040, -0.118), (0.012, 0.012, 0.014), skin, 0.02)
    # eye sockets, then the lids' rims
    for x in (-1, 1):
        s.ball(P(x * 0.0315, -0.098, 0.013), (0.019, 0.016, 0.0125), None, 0.014, cut=True)
    for x in (-1, 1):
        s.rod(P(x * 0.012, -0.0915, 0.029), P(x * 0.030, -0.0905, 0.0345), 0.0075, 0.0085, skin, 0.012)
        s.rod(P(x * 0.030, -0.0905, 0.0345), P(x * 0.050, -0.074, 0.028), 0.0085, 0.006, skin, 0.012)
        e = P(x * 0.0315, -0.0765, 0.0125)
        s.ball(e, 0.0152, skin * 0.95, 0.011)
        s.ball(e + (0, -0.012, -0.0005), (0.0128, 0.016, 0.0056), (0.35, 0.16, 0.13), 0.0015, cut=True)
        s.rod(e + (-0.010, -0.010, -0.015), e + (0.010, -0.010, -0.015), 0.005, 0.005, skin * 0.86, 0.010)
    # nose
    s.rod(P(0, -0.090, 0.022), P(0, -0.110, -0.014), 0.0075, 0.0095, skin, 0.011)
    s.ball(P(0, -0.1125, -0.0175), (0.0105, 0.0105, 0.0095), rosy, 0.008)
    for x in (-1, 1):
        s.ball(P(x * 0.0115, -0.0995, -0.0205), (0.0075, 0.0105, 0.0075), rosy, 0.006)
        s.ball(P(x * 0.0065, -0.106, -0.0285), (0.0035, 0.005, 0.0035), (0.25, 0.10, 0.08), 0.002, cut=True)
    # mouth
    s.ball(P(0, -0.082, -0.046), (0.026, 0.017, 0.022), skin, 0.014)
    lip = skin * (0.84, 0.62, 0.60)
    s.rod(P(-0.017, -0.0925, -0.0440), P(0, -0.0985, -0.0420), 0.0035, 0.0050, lip, 0.005)
    s.rod(P(0.017, -0.0925, -0.0440), P(0, -0.0985, -0.0420), 0.0035, 0.0050, lip, 0.005)
    s.rod(P(-0.012, -0.0930, -0.0545), P(0.012, -0.0930, -0.0545), 0.0058, 0.0058, lip, 0.005)
    s.ball(P(0, -0.094, -0.0492), (0.0225, 0.022, 0.0016), (0.16, 0.05, 0.045), 0.0012, cut=True)
    for x in (-1, 1):
        # ears
        s.ball(P(x * 0.0775, 0.012, 0.000), (0.0075, 0.0175, 0.030), rosy, 0.007, rot=rz(x * 0.35) @ rx(-0.15))
        s.ball(P(x * 0.0855, 0.006, 0.003), (0.006, 0.0095, 0.018), rosy * 0.78, 0.004, rot=rz(x * 0.35) @ rx(-0.15), cut=True)
        # brows
        s.rod(P(x * 0.014, -0.0985, 0.0335), P(x * 0.034, -0.0975, 0.0405), 0.0036, 0.0040, hair, 0.003)
        s.rod(P(x * 0.034, -0.0975, 0.0405), P(x * 0.051, -0.081, 0.035), 0.0040, 0.0022, hair, 0.003)
        if old:                          # the lines from the nose to the mouth
            s.rod(P(x * 0.017, -0.1015, -0.022), P(x * 0.031, -0.0885, -0.050), 0.0016, 0.0012, None, 0.006, cut=True)
    if old:
        for x in (-1, 1):
            s.rod(P(x * 0.002, -0.1035, -0.0345), P(x * 0.026, -0.0925, -0.0425), 0.0062, 0.0030, hair, 0.003)
        s.rod(P(-0.004, -0.098, 0.030), P(-0.004, -0.098, 0.043), 0.0011, 0.0011, None, 0.004, cut=True)
        s.rod(P(0.004, -0.098, 0.030), P(0.004, -0.098, 0.043), 0.0011, 0.0011, None, 0.004, cut=True)

    # short hair round the back and the sides
    def scalp(p):
        q = p - o
        r = np.linalg.norm((q - (0, 0.014, 0.045)) / (0.0775, 0.0965, 0.0855), axis=-1)
        d = (r - 1) * 0.085 + 0.0008 * noise(p * 130, 3)
        line = np.maximum(-(q[..., 1] + 0.012 - 0.9 * np.maximum(q[..., 2] - 0.03, 0)), -(q[..., 2] + 0.035 - 0.25 * (q[..., 1] - 0.0)))
        return np.maximum(d, line * 0.8)
    s.func(scalp, P(-0.09, -0.09, -0.07), P(0.09, 0.12, 0.14), hair, 0.002)
    if old:                              # a shadow of beard
        pass
    if kind == "officer":
        cap(s, o)
    else:
        helmet(s, o)
    return s


def cap(s, o):
    """The officer's peaked cap in khaki, black peak, the star in front."""
    c = o + (0, 0.008, 0.0)
    tilt = rx(-0.10)

    def tube(r, lo, hi, thick, bulge=0.0):
        def f(p):
            q = (p - c) @ tilt
            a = np.sqrt((q[..., 0] / 0.083) ** 2 + (q[..., 1] / 0.102) ** 2)
            h = (q[..., 2] - lo) / (hi - lo)
            d = (a - r - bulge * np.clip(h, 0, 1)) * 0.09
            return np.maximum(np.maximum(d, -(d + thick)), np.maximum(lo - q[..., 2], q[..., 2] - hi))
        return f
    s.func(tube(1.0, 0.052, 0.094, 0.006), c - 0.15, c + 0.2, KHAKI, 0.001)
    s.func(tube(1.012, 0.0895, 0.0925, 0.006), c - 0.15, c + 0.2, RED, 0.001)

    def crown(p):                        # wide and flat, higher in front
        q = (p - c) @ tilt
        x, y, z = q[..., 0] / 0.083, q[..., 1] / 0.102, q[..., 2]
        a = np.sqrt(x * x + y * y)
        top = 0.135 - 0.020 * y - 0.010 * a * a + 0.0015 * noise(p * 26, 5)
        wide = 1.0 + 0.50 * np.clip((z - 0.092) / 0.032, 0, 1) ** 0.75
        d = (a - wide) * 0.085
        return np.maximum(np.maximum(d, z - top), 0.0915 - z) + 0.0
    s.func(crown, c - 0.2, c + 0.2, KHAKI, 0.004)

    def seam(p):                         # the red piping round its edge
        q = (p - c) @ tilt
        x, y = q[..., 0] / 0.083, q[..., 1] / 0.102
        a = np.sqrt(x * x + y * y)
        return np.maximum(np.abs(q[..., 2] - 0.1235) - 0.0026, 1.33 - a)
    s.func(seam, c - 0.2, c + 0.2, RED, 0.001, paint=True)

    def peak(p):
        q = (p - c) @ tilt
        x, y = q[..., 0] / 0.080, q[..., 1]
        out = (np.sqrt(x * x + ((y + 0.070) / 0.083) ** 2) - 1) * 0.07
        mid = 0.060 - 0.42 * np.maximum(-(y + 0.085), 0) - 0.012 * x * x - 0.30 * np.maximum(-(y + 0.085), 0) * 0
        d = np.abs(q[..., 2] - mid) - 0.0016
        return np.maximum(np.maximum(out, d * 0.9), y + 0.070)
    s.func(peak, c - 0.25, c + 0.2, BLACK, 0.001)

    def strap(p):
        q = (p - c) @ tilt
        a = np.sqrt((q[..., 0] / 0.083) ** 2 + (q[..., 1] / 0.102) ** 2)
        r = np.sqrt(((a - 1.02) * 0.09) ** 2 + ((q[..., 2] - 0.0625) * 0.55) ** 2)
        return np.maximum(r - 0.0032, q[..., 1] + 0.045)
    s.func(strap, c - 0.15, c + 0.2, GOLD, 0.001)
    b = c + tilt @ np.array([0, -0.1045, 0.078])
    m = tilt

    def star(p):
        q = (p - b) @ m
        x, z = q[..., 0], q[..., 2]
        a = np.arctan2(x, z)
        k = np.abs(((a / (2 * np.pi / 5) + 0.5) % 1) - 0.5) * 2
        r = np.hypot(x, z) - (0.0105 - 0.0062 * k)
        return np.maximum(r * 0.7, np.abs(q[..., 1]) - 0.0035)
    s.ball(b + (0, 0.001, 0), (0.0155, 0.0035, 0.0125), GOLD, 0.001, rot=m)
    s.func(star, b - 0.02, b + 0.02, RED, 0.0005)


def helmet(s, o):
    """The steel SSh-68, with its chin strap."""
    c = o + (0, 0.006, 0.030)

    def shell(p):
        q = p - c
        a = np.linalg.norm(q / (0.1075, 0.131, 0.118), axis=-1)
        flare = 0.012 * np.clip((0.045 - q[..., 2]) / 0.06, 0, 1) ** 2
        d = (a - 1) * 0.115 - flare
        rim = 0.004 - 0.16 * (q[..., 1] + 0.0) * (q[..., 1] > 0) - 0.05 * np.maximum(-q[..., 1] - 0.06, 0)
        return np.maximum(np.maximum(d, -(d + 0.0035)), rim - q[..., 2])
    s.func(shell, c - 0.16, c + 0.16, STEEL, 0.001)
    for x in (-1, 1):
        s.rod(c + (x * 0.088, 0.005, 0.010), o + (x * 0.060, -0.030, -0.070), 0.0042, 0.0042, STRAP, 0.001)
        s.rod(o + (x * 0.060, -0.030, -0.070), o + (x * 0.012, -0.078, -0.109), 0.0042, 0.0042, STRAP, 0.001)
    s.rod(o + (-0.012, -0.078, -0.109), o + (0.012, -0.078, -0.109), 0.0042, 0.0042, STRAP, 0.001)


def eye():
    """Looks to -y from its own middle."""
    s = Shape()
    s.ball((0, 0, 0), 0.0137, (0.83, 0.79, 0.75), 0.001)
    return s


def eye_colours(v):
    a = np.hypot(v[:, 0], v[:, 2])
    c = np.tile(np.array([0.80, 0.76, 0.72]), (len(v), 1))
    c[(a < 0.0064) & (v[:, 1] < 0)] = (0.27, 0.33, 0.36)
    c[(a < 0.0068) & (a > 0.0056) & (v[:, 1] < 0)] = (0.10, 0.12, 0.14)
    c[(a < 0.0027) & (v[:, 1] < 0)] = (0.015, 0.015, 0.015)
    return c


def cloth(amount, seed, places):
    """Folds that gather round `places` [(x, y, z), reach, along]: ridges running across `along`."""
    def f(p):
        d = 0.0006 * noise(p * 34, seed)
        for c, reach, along, n in places:
            q = p - np.asarray(c, np.float32)
            w = np.exp(-(np.linalg.norm(q, axis=-1) / reach) ** 2)
            t = q @ np.asarray(along, np.float32) + 0.018 * noise(p * 9, seed + 1)
            d = d + amount * w * np.sin(t * n)
        return d
    return f


def body(kind):
    """Seated (officer) or standing (guard: the same from the hips up, on legs)."""
    s = Shape()
    wool = KHAKI if kind == "officer" else COTTON
    s.ball((0, 0.0, 0.54), (0.172, 0.135, 0.12), wool)
    s.ball((0, -0.012, 0.70), (0.160, 0.122, 0.16), wool, 0.05)
    s.ball((0, -0.005, 0.90), (0.178, 0.125, 0.18), wool, 0.06)
    for x in (-1, 1):
        s.rod((x * 0.06, 0.02, 1.075), (x * 0.165, 0.016, 1.045), 0.062, 0.064, wool, 0.05)
        s.ball((x * 0.085, -0.075, 0.93), (0.075, 0.05, 0.08), wool, 0.05)
        if kind == "officer":
            s.rod((x * 0.085, -0.04, 0.52), (x * 0.115, -0.44, 0.52), 0.092, 0.072, wool, 0.03)
            s.rod((x * 0.115, -0.44, 0.50), (x * 0.115, -0.40, 0.12), 0.066, 0.052, BLACK, 0.01)
            s.rod((x * 0.115, -0.41, 0.045), (x * 0.125, -0.56, 0.040), 0.046, 0.042, BLACK, 0.02)
        else:
            s.rod((x * 0.085, 0.0, 0.46), (x * 0.105, -0.012, 0.05), 0.095, 0.070, wool, 0.03)
            s.rod((x * 0.105, -0.012, 0.02), (x * 0.108, 0.01, -0.34), 0.072, 0.058, BLACK, 0.01)
            s.rod((x * 0.108, 0.0, -0.385), (x * 0.125, -0.15, -0.395), 0.046, 0.040, BLACK, 0.02)
    # the tunic's collar, closed
    def collar(p):
        q = p - np.array((0, 0.004, 1.112))
        lean = q[..., 1] - 0.25 * (q[..., 2])
        a = np.sqrt((q[..., 0] / 0.064) ** 2 + (lean / 0.066) ** 2)
        d = np.abs(a - 1.0 - 0.9 * np.maximum(-q[..., 2], 0)) * 0.062 - 0.0045
        return np.maximum(d, np.abs(q[..., 2] + 0.10 * lean) - 0.031)
    s.func(collar, (-0.1, -0.1, 1.05), (0.1, 0.1, 1.18), wool, 0.006)
    s.rod((0, -0.060, 1.085), (0, -0.131, 0.93), 0.004, 0.004, wool, 0.006)
    s.rod((0, -0.131, 0.93), (0, -0.135, 0.56), 0.004, 0.004, wool, 0.006)
    # the front edge over the buttons
    def front(p):
        x = p[..., 0] - 0.016
        y = -0.1335 + 0.0 * p[..., 2] + 0.55 * np.maximum(p[..., 2] - 0.945, 0) * 0.85
        return np.maximum(np.maximum(np.abs(x) - 0.021, np.abs(p[..., 1] - y) - 0.0035), np.abs(p[..., 2] - 0.80) - 0.24)
    s.func(front, (-0.04, -0.16, 0.5), (0.06, 0.0, 1.08), wool, 0.012)
    for z in (0.60, 0.69, 0.86, 0.95, 1.02):
        y = -0.1385 + 0.47 * max(z - 0.945, 0)
        s.ball((0.016, y, z), (0.0085, 0.0045, 0.0085), GOLD if kind == "officer" else np.array(STEEL) * 1.1, 0.001)
    for x in (-1, 1):
        s.box((x * 0.088, -0.121, 0.895), (0.046, 0.0085, 0.052), 0.007, wool, 0.004, rot=rz(x * 0.33) @ rx(0.05))
        s.box((x * 0.089, -0.1275, 0.933), (0.048, 0.0055, 0.016), 0.004, wool, 0.001, rot=rz(x * 0.33) @ rx(0.05))
        s.ball((x * 0.0865, -0.136, 0.924), (0.006, 0.004, 0.006), GOLD if kind == "officer" else STEEL, 0.001)
        # collar tabs, shoulder boards
        s.box((x * 0.033, -0.0615, 1.1105), (0.0095, 0.0035, 0.019), 0.002, RED, 0.001, rot=rz(x * 0.45) @ ry(x * 0.28))
        r = ry(x * 0.27)
        s.box((x * 0.135, 0.016, 1.1215), (0.064, 0.026, 0.0042), 0.003, np.array(KHAKI) * 0.95 if kind == "officer" else RED, 0.001, rot=r)
        if kind == "officer":
            for dy in (-0.0125, 0.0125):
                s.box((x * 0.135, 0.016 + dy, 1.1245), (0.0635, 0.0022, 0.0035), 0.001, RED, 0.0005, rot=r)
            for dx, dy in ((0.040, -0.0), (0.016, 0.0)):       # two stars of a lieutenant colonel
                q = np.array((x * (0.135 + dx), 0.016, 1.1265 - dx * 0.27))
                s.ball(q, (0.0075, 0.0075, 0.0035), GOLD, 0.0005, rot=r)
    # belt, and an officer's cross strap; the conscript's has the brass buckle
    def belt(p):
        a = np.sqrt((p[..., 0] / 0.1665) ** 2 + ((p[..., 1] + 0.008) / 0.131) ** 2)
        d = np.abs(a - 1.0) * 0.145 - 0.0045
        return np.maximum(d, np.abs(p[..., 2] - 0.755) - 0.023)
    s.func(belt, (-0.2, -0.2, 0.7), (0.2, 0.2, 0.8), STRAP, 0.002)
    if kind == "officer":
        for k in (-1, 1):
            s.box((0.0, -0.1425, 0.755 + k * 0.016), (0.022, 0.0035, 0.0035), 0.002, GOLD, 0.0005)
            s.box((k * 0.019, -0.1425, 0.755), (0.0035, 0.0035, 0.018), 0.002, GOLD, 0.0005)

        def cross(p):                    # over the right shoulder to the left hip
            n = np.array((0.62, 0.0, 0.785))
            d = np.abs((p - np.array((-0.095, 0, 1.06))) @ n + 0.0) - 0.0125
            skin = s_cloth(p)
            return np.maximum(np.maximum(d, np.abs(skin - 0.002) - 0.0032), np.maximum(0.765 - p[..., 2], -1.0))
        base = Shape()
        base.parts = list(s.parts)
        s_cloth = base.eval
        s.func(cross, (-0.2, -0.2, 0.74), (0.2, 0.2, 1.13), STRAP, 0.001)
        s.box((-0.172, -0.035, 0.66), (0.020, 0.045, 0.085), 0.012, STRAP, 0.004, rot=rz(0.2))      # the holster
        s.box((-0.188, -0.035, 0.705), (0.012, 0.048, 0.045), 0.008, np.array(STRAP) * 0.85, 0.002, rot=rz(0.2))
    else:
        s.box((0.0, -0.1425, 0.755), (0.029, 0.0045, 0.024), 0.004, GOLD, 0.0005)
        s.ball((0.0, -0.1475, 0.755), (0.012, 0.003, 0.012), np.array(GOLD) * 0.8, 0.002)
        for x in (-1, 1):                # a magazine pouch and the flask
            s.box((x * 0.115, -0.112, 0.685), (0.050, 0.026, 0.078), 0.010, np.array(COTTON) * 0.82 if x > 0 else np.array(STEEL) * 1.05, 0.004, rot=rz(x * 0.55))
    s.warp = cloth(0.0022, 11, [((0, -0.12, 0.66), 0.12, (0.25, 0, 1), 130), ((0.15, -0.06, 0.93), 0.07, (1, 0, 0.9), 120), ((-0.15, -0.06, 0.93), 0.07, (-1, 0, 0.9), 120),
        ((0.13, -0.03, 0.80), 0.08, (0.4, 0, 1), 150), ((-0.13, -0.03, 0.80), 0.08, (-0.4, 0, 1), 150)])
    return s


def upper_arm(colour, seed):
    s = Shape()
    s.ball((0, 0, -0.005), (0.062, 0.064, 0.066), colour)
    s.rod((0, 0, -0.03), (0, 0, -UPPER), 0.058, 0.050, colour, 0.03)
    s.warp = cloth(0.0028, seed, [((0, 0, -0.25), 0.07, (0.3, 0.1, 1), 135), ((0, 0, -0.07), 0.06, (0.5, -0.3, 1), 105)])
    return s


def fore_arm(colour, seed, strap=None):
    s = Shape()
    s.ball((0, 0, 0), 0.0505, colour)
    s.rod((0, 0, 0), (0, 0, -FORE + 0.02), 0.049, 0.037, colour, 0.02)

    def cuff(p):
        d = np.abs(np.hypot(p[..., 0], p[..., 1] * 1.08) - 0.0385) - 0.0036
        return np.maximum(d, np.abs(p[..., 2] + FORE - 0.030) - 0.029)
    s.func(cuff, (-0.05, -0.05, -FORE - 0.01), (0.05, 0.05, -FORE + 0.07), np.array(colour) * 0.96, 0.003)
    s.warp = cloth(0.0028, seed, [((0, 0, -0.03), 0.06, (0.2, -0.3, 1), 135), ((0, 0, -0.15), 0.05, (0.4, 0.2, 1), 115)])
    return s


def hand(curl, skin=SKIN, rope=False):
    """A left hand: wrist at the origin, fingers down, palm to -y, thumb towards -x. curl: per finger, index first."""
    s = Shape()
    skin = np.array(skin)
    tip = skin * (1.01, 0.95, 0.94)
    nail = skin * (1.08, 0.98, 0.95)
    s.rod((0, 0, 0.018 if rope else 0.055), (0, 0, -0.01), 0.0285, 0.0265, skin)
    s.box((0.001, 0.001, -0.048), (0.040, 0.0145, 0.044), 0.013, skin, 0.022)
    s.ball((-0.026, -0.010, -0.040), (0.017, 0.016, 0.030), skin, 0.014, rot=ry(-0.35))
    s.ball((0.026, -0.008, -0.045), (0.013, 0.012, 0.030), skin, 0.014)
    size = [0.92, 1.0, 0.94, 0.76]
    for i in range(4):
        x = -0.029 + i * 0.0192
        p = np.array((x, 0.001, -0.086 + (0.004 if i in (1, 2) else 0) * -1 + (0.008 if i == 3 else 0)))
        s.ball(p + (0, 0.009, 0.0), (0.0085, 0.0075, 0.010), tip, 0.006)
        fan = (i - 1.4) * 0.055
        a = 0.0
        r = 0.0092 * (0.9 + 0.1 * size[i])
        for j, l in enumerate((0.045, 0.028, 0.021)):
            a += curl[i] * (0.9, 1.15, 0.7)[j]
            way = np.array((np.sin(fan), -np.sin(a), -np.cos(a) * np.cos(fan)))
            q = p + way * l * size[i]
            s.rod(p, q, r, r * 0.90, tip if j == 2 else skin, 0.0025 if j else 0.007)
            if j == 2:
                back = np.array((0, np.cos(a), -np.sin(a)))
                s.ball(q + back * r * 0.45 - way * 0.001, (0.0054, 0.0048, 0.0070), nail, 0.0008, rot=rx(a) if True else None)
            p, r = q, r * 0.90
    p = np.array((-0.028, -0.006, -0.022))
    for j, (way, l, r) in enumerate((((-0.55, -0.35, -0.75), 0.042, 0.0135), ((-0.25, -0.38, -0.89), 0.033, 0.0112), ((0.05, -0.34, -0.94), 0.024, 0.0100))):
        way = np.array(way) / np.linalg.norm(way)
        q = p + way * l
        s.rod(p, q, r, r * 0.9, tip if j == 2 else skin, 0.006)
        p = q
    s.ball(p + (-0.0065, 0.0035, 0.001), (0.0062, 0.0058, 0.0080), nail, 0.0008)
    if rope:                             # four turns of cord round the wrist
        for k in range(4):
            def turn(q, z=0.022 - 0.0078 * k, k=k):
                rr = np.hypot(q[..., 0], q[..., 1])
                return np.hypot(rr - 0.0315, q[..., 2] - z - 0.08 * q[..., 0] * (-1) ** k) - 0.0041 + 0.0007 * np.sin(np.arctan2(q[..., 0], q[..., 1]) * 26 + q[..., 2] * 900)
            s.func(turn, (-0.04, -0.04, -0.02), (0.04, 0.04, 0.04), (0.60, 0.50, 0.33), 0.0005)
    return s
