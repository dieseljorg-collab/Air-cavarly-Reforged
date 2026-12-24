"""What the US Army vehicles of 1988 share: the NATO three-colour paint, markings and fittings."""
from kit import *

GREEN, BROWN, BLACK = (.082, .108, .052), (.150, .092, .052), (.022, .023, .022)
CAMO = [(BROWN, 3.1, .515), (BLACK, 11.7, .605)]
SIGN = (.012, .012, .012)
LOOK = dict(Paint=("paint", GREEN, .80, 0), Gun=("dusty", (.030, .031, .031), .5, .5), Lamp=("clean", (.36, .16, .03), .3, .1), Canvas=("dusty", (.105, .110, .062), .95, 0))


def star(d):
    d.polygon([(128 + math.sin(math.pi * k / 5) * (120 if k % 2 == 0 else 46), 134 - math.cos(math.pi * k / 5) * (120 if k % 2 == 0 else 46)) for k in range(10)], fill=255)


def antenna(b, c, h=1.6):
    c = V(c)
    b.lathe([(.055, 0), (.055, .03), (.035, .04), (.035, .10), (.022, .12), (.026, .15), (.018, .17), (.022, .20), (.012, .24), (.006, .26)], c, (0, 0, 1), DARK, 8)
    b.cyl(c + V((0, 0, .25)), c + V((0, -.03, h)), .006, DARK, 4)


def eye(b, c, deg=0, mat=PAINT):
    """A cast lifting eye."""
    c, r = V(c), rot('Z', deg)
    b.box(c + V((0, 0, .01)), (.17, .07, .03), mat, .010, r)
    b.pipe([c + r @ V((-.055, 0, .01)), c + r @ V((-.05, 0, .07)), c + r @ V((0, 0, .095)), c + r @ V((.05, 0, .07)), c + r @ V((.055, 0, .01))], .018, mat, 5)


def shackle(b, c, mat=PAINT):
    """A tow lug with its shackle hanging from it; `c` is on the plate, facing +Y."""
    c = V(c)
    b.box(c + V((0, .04, 0)), (.05, .10, .13), mat, .012)
    b.pipe([c + V((-.055, .055, .01)), c + V((-.07, .075, -.10)), c + V((-.04, .085, -.17)), c + V((.04, .085, -.17)), c + V((.07, .075, -.10)), c + V((.055, .055, .01))], .018, mat, 5)
    b.cyl(c + V((-.08, .055, .01)), c + V((.08, .055, .01)), .018, STEEL, 6)


def smoke(t, c, side, tubes=4):
    """An M257 cluster: a bracket box with four stubby dischargers pointing out and up."""
    c = V(c)
    t.box(c, (.22, .16, .16), PAINT, .015, rot('Z', -side * 28))
    for k in range(tubes):
        d = V((side * (.30 + .28 * (k % 2)), .78, .38)).normalized()
        p = c + V((side * (.02 + .10 * (k % 2)), .10, -.055 + .11 * (k // 2)))
        t.lathe([(0, -.06), (.036, -.06), (.036, .12), (.030, .12), (.029, .05), (0, .05)], p, d, DARK, 8, cap=False)


def tools(b, a, c, out):
    """Pioneer tools strapped side by side along a -> c on a plate whose outward way is `out`."""
    a, c, n = V(a), V(c), V(out).normalized()
    d = (c - a).normalized()
    u = n.cross(d)
    L = (c - a).length
    b.cyl(a + n * .02, a + n * .02 + d * L * .62, .017, WOOD, 6)                                     # shovel
    b.loft([[a + n * .012 + d * (L * k) + u * (w * s) + n * (h * abs(s)) for s in (-1, 0, 1)] + [a + n * .004 + d * (L * k) + u * (w * s) for s in (1, 0, -1)] for k, w, h in ((.60, .03, .02), (.66, .085, .02), (.82, .080, .01), (.90, .02, .0))], STEEL)
    p = a + u * .20 + n * .02
    b.cyl(p, p + d * L * .86, .017, WOOD, 6)                                                          # axe
    b.box(p + d * L * .82, (.03, .10, .17), STEEL, 0, Matrix((n, d, u)).transposed())
    for k in (.16, .5):
        b.box(a + d * L * k + u * .10 + n * .03, (.025, .035, .27), DARK, 0, Matrix((n, d, u)).transposed())


def m2hb(g, c, belt=True, mat=GUN, left=True):
    """The .50 calibre M2HB pointing along +Y; `c` is where it sits on its cradle's pin."""
    c = V(c)
    x, z = c.x, c.z + .075
    g.span((x - .055, c.y - .42, z - .06), (x + .055, c.y + .18, z + .065), mat, .010)
    g.span((x - .062, c.y - .34, z + .060), (x + .062, c.y + .14, z + .080), mat)
    g.lathe([(.055, .18), (.055, .22), (.043, .23), (.043, .47), (.036, .48), (.021, .482)], (x, c.y, z), (0, 1, 0), mat, 10, cap=False)
    for y in (.27, .33, .39, .45):
        g.lathe([(.0445, y - .012), (.0445, y + .012)], (x, c.y, z), (0, 1, 0), DARK, 10, cap=False)
    g.lathe([(.024, .46), (.021, 1.06), (.030, 1.065), (.030, 1.10), (.010, 1.10), (.009, 1.0), (0, .99)], (x, c.y, z), (0, 1, 0), mat, 10, cap=False)
    for s in (-1, 1):                                          # spade grips
        g.pipe([(x + s * .05, c.y - .42, z + .045), (x + s * .055, c.y - .53, z + .045), (x + s * .055, c.y - .53, z - .06), (x + s * .05, c.y - .42, z - .045)], .013, mat, 6)
    g.cyl((x - .075, c.y - .05, z + .02), (x - .12, c.y - .05, z + .02), .012, STEEL, 6)
    g.box((x, c.y + .02, z - .085), (.06, .34, .05), STEEL, .008)
    if belt:                                                   # ammunition box on the left with its belt
        s = -1 if left else 1
        g.box((x + s * .165, c.y + .02, z - .03), (.16, .30, .19), PAINT, .012)
        g.box((x + s * .165, c.y + .02, z + .07), (.165, .305, .015), PAINT)
        g.pipe([(x + s * .15, c.y + .04, z + .07), (x + s * .12, c.y + .04, z + .085), (x + s * .05, c.y + .04, z + .045)], .022, STEEL, 5)


def merge(t, other, mx):
    """Put the finished part `other` into `t`, moved by the matrix `mx`."""
    bm = other.bm
    bm.transform(mx)
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    for p in me.polygons:
        t.add([me.vertices[i].co for i in p.vertices], [tuple(range(len(p.vertices)))], other.mats[p.material_index], False)
    bpy.data.meshes.remove(me)


def wheel(t, s, x, y, z, r, w, rim=.54, lugs=16, dish=-.03, nuts=6):
    """A tyre that belongs to part `t`, on the right (s 1) or the left (s -1)."""
    p = tyre("w", x, y, z, r, w, rim, 22, lugs, dish, .14, nuts)
    merge(t, p, Matrix.Identity(4) if s > 0 else Matrix.Translation((0, 2 * y, 0)) @ Matrix.Rotation(math.pi, 4, 'Z'))


def hand_wheel(t, c, r, axis=(1, 0, 0), stalk=.16):
    c, a = V(c), V(axis).normalized()
    t.lathe([(r - .012, -.011), (r + .010, -.011), (r + .010, .011), (r - .012, .011), (r - .012, -.011)], c, a, STEEL, 14, cap=False)
    u = V((0, 0, 1)) if abs(a.z) < .9 else V((0, 1, 0))
    w = a.cross(u)
    for d in (u, w):
        t.pipe([c - d * r, c + d * r], .009, STEEL, 4)
    t.cyl(c, c + a * stalk, .016, STEEL, 6)
    t.cyl(c + u * r - a * .07, c + u * r, .014, DARK, 6)


def panoramic(t, c):
    """A panoramic telescope on its mount."""
    c = V(c)
    t.box(c + V((0, 0, .05)), (.09, .13, .10), GUN, .012)
    t.cyl(c + V((0, 0, .08)), c + V((0, 0, .28)), .024, GUN, 8)
    t.box(c + V((0, .01, .33)), (.075, .11, .11), GUN, .012)
    t.lathe([(.026, 0), (.022, .012), (0, .016)], c + V((0, .065, .33)), (0, 1, 0), GLASS, 10, cap=False)
    t.cyl(c + V((0, -.04, .14)), c + V((0, -.16, .16)), .018, GUN, 8)
