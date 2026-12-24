"""Hand levers several cockpits share: the collective with its twist grips and start trigger, and the
rotor brake. Places on a collective are metres from the pilot's hand (see Collective.on)."""
import math
import kit
from geo import move
from kit import record


class Collective:
    """The lever of tools/heli/heli_ctl.py: from its pivot to the hand, rising with the clip."""

    def __init__(self, pivot, hand):
        self.pivot, self.hand = pivot, hand
        n = math.hypot(hand[1] - pivot[1], hand[2] - pivot[2])
        self.d = ((hand[1] - pivot[1]) / n, (hand[2] - pivot[2]) / n)            # along the lever, y and z
        self.tilt = math.degrees(math.atan2(self.d[1], self.d[0]))
        self.long = n

    def on(self, x, along, up):
        """x to the right, along from the hand towards the head, up off the lever's middle; metres."""
        d = self.d
        return (self.hand[0] + x, self.hand[1] + d[0] * along - d[1] * up, self.hand[2] + d[1] * along + d[0] * up)

    def carrier(self):
        """The moving part everything on the lever rides on."""
        m = move(*self.pivot) @ kit.np.diag([.001, .001, .001, 1])
        return kit.carrier("collective", "Collective", m, (0, math.degrees(.28)))


def sleeve(g, p, i, m):
    """A throttle: a ribbed sleeve round the collective that turns under the hand. span: its two ends
    along the lever and axis: the lever's middle, in the panel's own millimetres."""
    (y0, y1), (x, z), r = i["span"], i["axis"], i.get("r", 20)
    g.item = record(i, p, m, (x, (y0 + y1) / 2, z), 30, deg=list(i["swing"]), ax="y", grab=[0, 0, 20], away=True)
    cog = lambda y, q0: [(x + (q0 - (.9 if q % 2 else 0)) * math.sin(q * math.tau / 36), y, z + (q0 - (.9 if q % 2 else 0)) * math.cos(q * math.tau / 36)) for q in range(36)]      # noqa: E731
    g.loft([cog(y0, r - 3), cog(y0 + 3, r), cog(y1 - 12, r), cog(y1 - 10, r - 3)], "KnobBlack", 30)
    ring = lambda y, q0: [(x + q0 * math.sin(q * math.tau / 24), y, z + q0 * math.cos(q * math.tau / 24)) for q in range(24)]      # noqa: E731
    g.loft([ring(y1 - 10, r + 2), ring(y1 - 9, r + 3.5), ring(y1 - 1, r + 3.5), ring(y1, r + 2)], "KnobGrey", 30)
    g.box((x, y1 - 5, z + r + 3.6), (2, 8, .8), "White")          # its pointer


def brake(g, p, i, m):
    """The rotor brake: a red handled lever under the roof."""
    g.box((0, 0, 3), (30, 54, 6), "PitDark", 2)
    for s in (-1, 1):
        g.box((s * 9, 0, 14), (4, 34, 20), "DarkSteel", 1)
    g.item = record(i, p, m, (0, 0, 15), 30, deg=list(i["swing"]), ax="x", grab=[0, 0, 90])
    g.lathe([(9, -7), (9, 7)], "Steel", (0, 0, 15), seg=16, axis="x", cap=(True, True))
    g.tube([(0, 0, 15), (0, 0, 74)], 4.5, "Steel", 8)
    g.lathe([(7, 70), (9.5, 73), (9.5, 118), (7, 122), (.3, 123)], "Red", (0, 0, 0), seg=16, smooth=60)


kit.LOOKS.update(sleeve=sleeve, brake=brake)
