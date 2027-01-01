"""What the Bundeswehr's vehicles of 1988 share: NATO camouflage, the cross, lamps, smoke dischargers, mirrors."""
from kit import *
import craft

GREEN, BROWN, BLACK = (.066, .092, .046), (.128, .070, .042), (.020, .021, .021)
CAMO = [(BROWN, 5.3, .535), (BLACK, 9.1, .575)]
SIGN = (.50, .50, .47)
LOOK = dict(Paint=("paint", GREEN, .80, 0), Gun=("dusty", (.026, .028, .027), .5, .5), Lamp=("clean", (.36, .05, .02), .3, .1), Canvas=("dusty", (.080, .088, .048), .95, 0))


def cross(d):
    """The Iron Cross as it is painted on camouflage: only its light outline, open between the arms."""
    c = 128
    for s in (-1, 1):
        for t in (-1, 1):                                                # four curved angles, one between each pair of arms
            arm_ = [(24, 24), (27, 50), (33, 82), (46, 120), (64, 120), (50, 82), (43, 50), (40, 40)]
            for swap in (0, 1):
                d.polygon([(c + s * (y if swap else x), c + t * (x if swap else y)) for x, y in arm_], fill=255)


def plate(d, text="Y-732 418"):
    from PIL import ImageFont
    import build_m1a1
    d.rectangle((0, 80, 255, 176), fill=255)
    d.text((128, 128), text, font=ImageFont.truetype(build_m1a1.FONT, 46), fill=0, anchor="mm")


def discharger(t, p, d, r=.040, L=.30, mat=PAINT):
    """A 76 mm Wegmann smoke discharger: cup, collar, foot; the muzzle closed with its rubber cap."""
    p, d = V(p), V(d).normalized()
    t.lathe([(0, -L * .5), (r * .75, -L * .5), (r, -L * .34), (r, L * .18), (r * 1.2, L * .20), (r * 1.2, L * .36), (r, L * .37)], p, d, mat, 9, cap=False)
    t.lathe([(r, L * .37), (r * 1.04, L * .50), (0, L * .515)], p, d, RUBBER, 9, cap=False)


def mirror(b, c, h=.38, s=1):
    """A rear-view mirror on its stalk; c is its foot."""
    c = V(c)
    b.pipe([c, c + V((0, .01, h * .45)), c + V((-s * .03, 0, h * .62))], .012, PAINT, 6)
    m = c + V((-s * .03, .012, h * .78))
    craft.extrude(craft.rounded(.17, .26, .04), 'y', -.016, .016).turn(Matrix.Translation(m)).bevel(.008, 1).to(b, PAINT)
    b.plate(m + V((0, -.014, 0)), .145, .235, .004, .03, GLASS, (0, -1, 0))


def lamp(b, c, r=.095, d=.11, mat=PAINT):
    """A head lamp in its pot with the black-out cover's rim, looking along +Y."""
    b.lathe([(0, -d), (r * .7, -d), (r * .98, -d * .6), (r, 0), (r * 1.06, .004), (r * 1.06, .018), (r * .93, .020), (r * .90, .002)], c, (0, 1, 0), mat, 16, cap=False)
    b.lathe([(r * .91, .004), (0, .016)], c, (0, 1, 0), GLASS, 16, cap=False)


def grouser(b, c, n, u, s=.13):
    """A snow grouser (the X-shaped ice cleat Leopards carry on the nose) lying on a plate."""
    c, n, u = V(c), V(n).normalized(), V(u).normalized()
    a = u.cross(n)
    m = Matrix((a, u, n)).transposed()
    for k in (38, -38):
        b.box(c + n * (.022 if k > 0 else .020), (.030, s * 1.32, .044), STEEL, 0, m @ rot('Z', k))
    b.box(c + n * .012, (s, .022, .024), STEEL, 0, m)


def rail(b, pts, r=.014, feet=(), n=(0, 0, 1), mat=PAINT):
    b.pipe(round_path([V(p) for p in pts], .05, 3), r, mat, 6)
    for p in feet:
        b.box(V(p), (.045, .045, .045), mat, .010)
