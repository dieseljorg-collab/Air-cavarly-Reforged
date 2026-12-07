"""Paints the UH-1B skin texture (olive drab, panel lines, rivets, grime, Army markings).

Generated from scratch (CC0). Run: python3 make_uh1_skin.py out.png
The layout matches skin_uv() in the uh_lib text block of uh1b.blend:
  right side  u=(y+8.7)/12.5,  v=z/3.6*0.32
  left side   u=(3.8-y)/12.5,  v=0.33+z/3.6*0.32
  top         u=(y+8.7)/12.5,  v=0.66+(x+1.7)/3.4*0.16
  bottom      u=(y+8.7)/12.5,  v=0.83+(x+1.7)/3.4*0.16
(Blender v=0 is the bottom row of the image.)
"""
import random
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 2048
OD = (74, 78, 50)
LINE = (38, 40, 26)
RIVET = (56, 59, 38)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def px(u, v):
    return u * S, (1 - v) * S


def side(y, z, sx):
    if sx > 0:
        return px((y + 8.7) / 12.5, z / 3.6 * 0.32)
    return px((3.8 - y) / 12.5, 0.33 + z / 3.6 * 0.32)


def top(y, x):
    return px((y + 8.7) / 12.5, 0.66 + (x + 1.7) / 3.4 * 0.16)


def bot(y, x):
    return px((y + 8.7) / 12.5, 0.83 + (x + 1.7) / 3.4 * 0.16)


def base():
    rnd = random.Random(7)
    img = Image.new("RGB", (S, S), OD)
    # large soft mottling (sun-faded patches)
    noise = Image.new("L", (64, 64))
    noise.putdata([rnd.randint(0, 255) for _ in range(64 * 64)])
    noise = noise.resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(24))
    light = Image.new("RGB", (S, S), (96, 98, 66))
    img = Image.composite(light, img, noise.point(lambda p: int(max(0, p - 120) * 0.9)))
    fine = Image.new("L", (512, 512))
    fine.putdata([rnd.randint(0, 255) for _ in range(512 * 512)])
    fine = fine.resize((S, S), Image.BILINEAR).filter(ImageFilter.GaussianBlur(1.2))
    dark = Image.new("RGB", (S, S), (60, 63, 40))
    img = Image.composite(dark, img, fine.point(lambda p: int(max(0, p - 150) * 0.8)))
    return img, rnd


def draw(out):
    img, rnd = base()
    d = ImageDraw.Draw(img, "RGBA")

    def sline(sx, pts, w=3, col=LINE, rivets=True):
        P = [side(y, z, sx) for (y, z) in pts]
        d.line(P, fill=col, width=w)
        if rivets:
            for (a, b) in zip(P, P[1:]):
                L = ((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5
                n = int(L / 9)
                for i in range(n):
                    t = (i + 0.5) / max(n, 1)
                    x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                    d.ellipse((x - 1.6 + 4, y - 1.6 + 4, x + 1.6 + 4, y + 1.6 + 4), fill=RIVET)

    def srect(sx, y0, y1, z0, z1, w=2):
        sline(sx, [(y0, z0), (y1, z0), (y1, z1), (y0, z1), (y0, z0)], w, rivets=False)
        for (y, z) in ((y0, z0), (y1, z0), (y1, z1), (y0, z1)):
            x, yy = side(y + (0.03 if y == y0 else -0.03), z + (0.03 if z == z0 else -0.03), sx)
            d.ellipse((x - 2, yy - 2, x + 2, yy + 2), fill=(30, 30, 22))

    for sx in (1, -1):
        # nose hatch and avionics door
        sline(sx, [(3.45, 1.0), (2.78, 1.0), (2.78, 0.50)])
        sline(sx, [(3.0, 1.0), (3.0, 0.52)], 2, rivets=False)
        # frames between cockpit and cabin, cabin rear frames
        for y in (1.62, 0.22, -0.35, -0.95):
            sline(sx, [(y, 0.50), (y, 2.24)])
        sline(sx, [(0.22, 1.03), (-0.35, 1.03)]); sline(sx, [(0.22, 1.55), (-0.35, 1.55)])
        sline(sx, [(0.22, 0.78), (-0.95, 0.80)])
        # cowl lower edge line running down to the boom
        sline(sx, [(0.22, 2.24), (-0.6, 2.02), (-1.5, 1.74), (-1.94, 1.56), (-2.4, 1.52)])
        sline(sx, [(-0.95, 2.06), (-0.95, 2.55)], 2, rivets=False)
        # tail boom joints and longitudinal seam
        for y, z0, z1 in ((-2.0, 0.72, 1.93), (-3.9, 1.0, 1.95), (-5.6, 1.32, 1.99), (-6.45, 1.48, 2.0)):
            sline(sx, [(y, z0 + 0.02), (y, z1 - 0.02)])
        sline(sx, [(-2.0, 1.63), (-4.0, 1.70), (-6.45, 1.83)], 2)
        # access panels (from the blueprint)
        for (y0, y1, z0, z1) in ((-0.15, -0.42, 1.88, 2.02), (-0.5, -0.72, 1.62, 1.74), (-0.5, -0.72, 1.12, 1.22),
                                 (-1.2, -1.4, 1.45, 1.6), (-0.05, -0.25, 0.95, 1.05), (2.6, 2.75, 0.62, 0.72),
                                 (-3.0, -3.3, 1.55, 1.62), (-6.6, -6.95, 1.75, 1.85), (1.95, 2.15, 0.56, 0.68)):
            srect(sx, y0, y1, z0, z1)
        # fuel filler, grime under the cabin doors, exhaust soot along the upper boom
        x, y = side(-0.62, 1.30, sx); d.ellipse((x - 9, y - 9, x + 9, y + 9), outline=LINE, width=3)
        for i in range(60):
            yy = rnd.uniform(-2.0, 1.6)
            a = side(yy, rnd.uniform(0.55, 1.1), sx)
            d.line((a, (a[0] + rnd.uniform(-2, 2), a[1] + rnd.uniform(20, 70))), fill=(40, 38, 26, 40), width=rnd.randint(2, 5))
        for i in range(90):
            yy = rnd.uniform(-6.5, -2.4); zz = rnd.uniform(1.72, 1.95)
            a = side(yy, zz, sx)
            d.line((a, (a[0] - 60 * sx, a[1] + rnd.uniform(-2, 2))), fill=(20, 20, 16, 30), width=rnd.randint(3, 8))
        # U.S. ARMY on the boom, tail number on the fin
        fo = ImageFont.truetype(FONT, 46)
        txt = "U.S. ARMY"
        x0, y0 = side(-3.15 if sx > 0 else -4.95, 1.62, sx)
        tw = d.textlength(txt, font=fo)
        x1, _ = side(-4.95 if sx > 0 else -3.15, 1.62, sx)
        d.text((x0 + ((x1 - x0) - tw) / 2, y0 - 26), txt, font=fo, fill=(18, 18, 14))
        fo2 = ImageFont.truetype(FONT, 30)
        num = "62-2023"
        xa, ya = side(-7.1 if sx > 0 else -7.95, 2.35, sx)
        xb, _ = side(-7.95 if sx > 0 else -7.1, 2.35, sx)
        d.text((xa + ((xb - xa) - d.textlength(num, font=fo2)) / 2, ya - 16), num, font=fo2, fill=(18, 18, 14))
        # stencils: NO STEP near the cowl, rotor warning on the fin
        fo3 = ImageFont.truetype(FONT, 12)
        x, y = side(-0.4, 2.12, sx); d.text((x - 20, y), "NO STEP", font=fo3, fill=(20, 20, 16))
        x, y = side(-6.7, 2.2, sx); d.text((x - 20, y), "DANGER", font=fo3, fill=(110, 20, 15))
    # top: black anti-glare panel ahead of the windscreen, walkway, cowl hinge lines
    d.polygon([top(3.45, -0.35), top(3.45, 0.35), top(2.95, 0.85), top(2.95, -0.85)], fill=(22, 22, 18))
    for x in (-0.38, 0.38):
        d.line((top(0.4, x), top(-2.3, x)), fill=LINE, width=3)
    d.line((top(-0.95, -0.5), top(-0.95, 0.5)), fill=LINE, width=3)
    for i in range(140):
        yy = rnd.uniform(-7.0, -2.3); xx = rnd.uniform(-0.3, 0.3)
        a = top(yy, xx)
        d.line((a, (a[0] - rnd.uniform(40, 140), a[1] + rnd.uniform(-3, 3))), fill=(15, 15, 12, 35), width=rnd.randint(3, 10))
    # bottom: belly panels, antenna doubler, oil streaks
    for y in (2.6, 1.6, 0.6, -0.4, -1.2):
        d.line((bot(y, -1.0), bot(y, 1.0)), fill=LINE, width=3)
    d.line((bot(2.6, 0), bot(-1.2, 0)), fill=LINE, width=2)
    for i in range(50):
        yy = rnd.uniform(-1.5, 2.5); xx = rnd.uniform(-0.8, 0.8)
        a = bot(yy, xx)
        d.line((a, (a[0] - rnd.uniform(30, 120), a[1])), fill=(25, 24, 15, 50), width=rnd.randint(2, 6))
    img.save(out)
    print("wrote", out)


if __name__ == "__main__":
    draw(sys.argv[1] if len(sys.argv) > 1 else "uh1b_skin.png")
