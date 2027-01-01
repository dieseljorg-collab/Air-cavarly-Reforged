"""Cast turrets: a cage of few points after photographs, rounded with Subdivision; everything on it is seated by ray."""
import math

from mathutils.bvhtree import BVHTree

from craft import bridge
from kit import *


class Casting:
    """plan: the foot's radius by degrees from ahead; rise: (height, how far in at the cheeks, how far in at the back)."""

    def __init__(self, ring, plan, rise, fall=.045, top=1.70, push=None, knife=None):
        self.ring, self.plan_, self.rise, self.fall, self.z, self.push, self.knife = ring, plan, rise, fall, top, push, knife
        self.tree = None

    def plan(self, a):
        a = abs(a)
        for (a0, r0), (a1, r1) in zip(self.plan_, self.plan_[1:]):
            if a <= a1:
                return r0 + (r1 - r0) * (a - a0) / (a1 - a0)

    def shell(self):
        n, rings = 16, []
        for z, k0, k1 in self.rise:
            ring = []
            for i in range(n):
                a = -360 * i / n
                b = abs((a + 180) % 360 - 180)
                k = k0 + (k1 - k0) * max(0.0, min(1.0, (b - 60) / 80))
                fall = self.fall * max(0.0, math.cos(math.radians(b))) * max(0.0, (z - self.z) / .40)
                ring.append(V((0, self.ring.y, z - fall)) + V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0)) * self.plan(b) * k * 1.022)
            rings.append(ring)
        s = bridge(rings).subsurf(2)
        s.apply()
        if self.push:
            self.push(s)
        return s.slice((0, 0, self.knife), (0, 0, -1)) if self.knife else s

    def ray(self, p, d):
        if not self.tree:
            s = self.shell()
            s.apply()
            self.tree = BVHTree.FromPolygons([v.co.copy() for v in s.ob.data.vertices], [tuple(p.vertices) for p in s.ob.data.polygons])
            bpy.data.objects.remove(s.ob)
        q, n, _, _ = self.tree.ray_cast(V(p), V(d))
        return q, (-n if n.dot(V(d)) > 0 else n)

    def skin(self, a, z, h=0.0):
        """The casting at angle a and height z, h out of it; and the way out."""
        d = V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
        p, n = self.ray(V((0, self.ring.y, z)) + d * 3, -d)
        return p + n * h, n

    def top(self, x, y):
        """The roof over (x, y)."""
        return self.ray((x, y, 4), (0, 0, -1))


def boot(t, ray, z, y1, r, clamp):
    """Canvas round a gun: from a frame that follows the casting, in folds to the clamp on the gun at y1."""
    n = 28
    frame = []
    for i in range(n):
        a = math.tau * i / n
        c_, s_ = math.cos(a), math.sin(a)
        k = (abs(c_) ** 4 + abs(s_) ** 4) ** -.25                       # a rectangle with very round corners
        x, h = .262 * c_ * k, .258 * s_ * k
        q, m = ray((x, 3, z + .002 + h), (0, -1, 0))
        frame.append((V((x, 0, h)), q, m))
    rings = [[q - m * .020 for _, q, m in frame], [q + m * .016 for _, q, m in frame]]
    for f, puff in ((.16, .016), (.34, -.012), (.52, .014), (.70, -.008), (.86, .008), (1, 0)):
        ring = []
        for i, (d, q, m) in enumerate(frame):
            u = V((d.x, 0, d.z))
            w = u.lerp(u.normalized() * r, f ** .85) + u.normalized() * (puff + .006 * math.sin(i * 2.7 + f * 9))
            ring.append(V((w.x, (q.y + .016) + (y1 - q.y - .016) * f, z + w.z)))
        rings.append(ring)
    b = bridge(rings).subsurf(1)
    b.apply()
    b.crumple(.030, .11, 2).decimate(.7).to(t, CANVAS)
    bridge([[q + m * o + V((d.x, 0, d.z)).normalized() * e for d, q, m in frame] for o, e in ((-.010, .020), (.010, .020), (.020, .010), (.020, -.008))]).to(t, PAINT)
    t.lathe([(r - .008, y1 - .035), (clamp, y1 - .030), (clamp, y1 - .008), (r - .008, y1 - .003)], (0, 0, z), (0, 1, 0), STEEL, 24, cap=False)
