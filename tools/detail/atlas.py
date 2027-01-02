"""Draws textures/aircraft_details.png: heads of screws and warning stencils (python tools/detail/atlas.py)."""
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

SIZE = (1024, 512)
# name -> (x, y, w, h) in pixels; the screws are also known to aircraft_details.gd
CELLS = {"phillips": (0, 0, 128, 128), "slot": (128, 0, 128, 128), "plain": (256, 0, 128, 128), "nostep": (384, 0, 320, 64), "danger_tail": (384, 64, 448, 64),
         "danger_tail_su": (704, 0, 320, 64), "rescue": (0, 128, 448, 128), "eject": (448, 128, 256, 256), "eject_su": (704, 128, 256, 256), "danger_tail_r": (0, 384, 448, 64), "danger_tail_su_r": (0, 448, 320, 64)}
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
SANS = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
RED, WHITE, YELLOW = (186, 24, 22, 255), (238, 236, 228, 255), (232, 178, 24, 255)
K = 4


def words(d, box, s, fill, font=SANS):
    """`s` as large as it goes in the box, in the middle."""
    x, y, w, h = [v * K for v in box]
    px = 400
    while True:
        f = ImageFont.truetype(font, px)
        l, t, r, b = d.textbbox((0, 0), s, font=f)
        if r - l <= w and b - t <= h:
            break
        px -= 2
    d.text((x + (w - r - l) / 2, y + (h - b - t) / 2), s, font=f, fill=fill)


def screw(kind):
    n = 128 * K
    im = Image.new("L", (n, n), 60)                       # the gap round the head lies in shade
    d = ImageDraw.Draw(im)
    c = n / 2
    for r, v in ((.47, 88), (.44, 205), (.37, 232), (.28, 244)):
        d.ellipse((c - r * n, c - r * n, c + r * n, c + r * n), fill=v)
    w = .055 * n
    if kind == "phillips":
        d.rounded_rectangle((c - .25 * n, c - w, c + .25 * n, c + w), w * .8, fill=52)
        d.rounded_rectangle((c - w, c - .25 * n, c + w, c + .25 * n), w * .8, fill=52)
    elif kind == "slot":
        d.rectangle((c - .42 * n, c - w, c + .42 * n, c + w), fill=52)
    return im.filter(ImageFilter.GaussianBlur(K * 1.5))


def triangle(lines, font):
    im = Image.new("RGBA", (256 * K, 256 * K), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    p = lambda a, b: (a * K, b * K)                                                # noqa: E731
    d.polygon([p(4, 12), p(252, 12), p(128, 246)], fill=WHITE)
    d.polygon([p(20, 21), p(236, 21), p(128, 226)], fill=RED)
    for box, s in lines:
        words(d, box, s, WHITE, font)
    return im


def main(out):
    im = Image.new("RGBA", (SIZE[0] * K, SIZE[1] * K), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for k in ("phillips", "slot", "plain"):
        g = screw(k)
        im.paste(Image.merge("RGBA", (g, g, g, Image.new("L", g.size, 255))), (CELLS[k][0] * K, CELLS[k][1] * K))
    cell = lambda n, m=4: (CELLS[n][0] + m, CELLS[n][1] + m, CELLS[n][2] - 2 * m, CELLS[n][3] - 2 * m)         # noqa: E731
    words(d, cell("nostep"), "NO STEP", (255, 255, 255, 255))
    for name, s, f in (("danger_tail", "DANGER", SANS), ("danger_tail_su", "ОПАСНО", BOLD)):
        x, y, w, h = cell(name)                            # the arrow points at the tail rotor: left to starboard, right to port
        words(d, (x + 50, y, w - 60, h), s, RED, f)
        d.polygon([(a * K, b * K) for a, b in ((x, y + h / 2), (x + 40, y + 4), (x + 40, y + h - 4))], fill=RED)
        x, y, w, h = cell(name + "_r")
        words(d, (x + 10, y, w - 60, h), s, RED, f)
        d.polygon([(a * K, b * K) for a, b in ((x + w, y + h / 2), (x + w - 40, y + 4), (x + w - 40, y + h - 4))], fill=RED)
    x, y, w, h = cell("rescue", 6)
    d.polygon([(a * K, b * K) for a, b in ((x, y + 28), (x + w - 92, y + 28), (x + w - 92, y), (x + w, y + h / 2), (x + w - 92, y + h), (x + w - 92, y + h - 28), (x, y + h - 28))], fill=YELLOW)
    words(d, (x + 12, y + 38, w - 90, h - 76), "RESCUE", (22, 22, 20, 255))
    im.paste(triangle([((62, 30, 132, 30), "DANGER", ), ((72, 68, 112, 24), "EJECTION"), ((92, 100, 72, 24), "SEAT"), ((116, 138, 24, 50), "!")], SANS), (448 * K, 128 * K))
    im.paste(triangle([((62, 30, 132, 28), "ОПАСНО"), ((70, 66, 116, 20), "КАТАПУЛЬТА"), ((114, 100, 28, 84), "!")], BOLD), (704 * K, 128 * K))
    im = im.resize(SIZE, Image.LANCZOS)
    a = im.getchannel("A")
    fill = im.convert("RGB")                               # the colour runs on past the edge, so that no dark rim shows
    for _ in range(4):
        grown = fill.filter(ImageFilter.MaxFilter(5))
        fill = Image.composite(im.convert("RGB"), grown, a.point(lambda v: 255 if v > 200 else 0))
    fill.putalpha(ImageChops.lighter(a, a))
    fill.save(out, optimize=True)


if __name__ == "__main__":
    main(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "textures", "aircraft_details.png"))
