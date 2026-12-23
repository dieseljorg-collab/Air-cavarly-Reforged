"""The stabilised camera ball both Mils carry under the nose (GOES-342 family), from close crops of
2302 and 51 yellow: a ball that nods between the cheeks of a fork, its windows in a flat face, a
slewing collar on top and finned coolers behind."""
import math

import heli_lib as S
import mil_lib as K


def plate(name, c, u, v, n, w, h, r, depth, mat):
    """A rounded plate with its face at c, w along u, h along v, `depth` thick behind the face."""
    pts = K.round_poly([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], r, 2)
    ob = S.prism(name, [c + u * a + v * b for a, b in pts], c, c - n * depth, mat)
    S.fix_normals(ob)
    return ob


def ball(F, m, c, r, nod=-4.0):
    """Parts of the turret with its ball centred at c (model frame). Materials: ball, ball_w (the
    window frames), lens, steel_d."""
    t = math.radians(nod)
    fw0, up0, rt = F.dir(-1, 0), F.dir(0, 1), F.dir(0, 0, 1)
    fw, up = fw0 * math.cos(t) + up0 * math.sin(t), up0 * math.cos(t) - fw0 * math.sin(t)
    out = []
    A = out.append
    # the ball, cut flat in front
    cut = .76
    prof = [(r * math.sin(a), -r * math.cos(a)) for a in [math.radians(q) for q in (0, 18, 36, 54, 72, 90, 105, 120)] + [math.pi - math.acos(cut)]]
    rf = r * math.sqrt(1 - cut * cut)
    prof += [(rf * .97, r * (cut + .035)), (rf * .90, r * (cut + .035)), (rf * .87, r * cut), (0, r * cut)]
    A(K.lathe("ballb", prof, c, fw, m["ball"], 24, caps=False))
    # windows: thermal camera on top, laser and rangefinder in the middle, day camera below
    f = c + fw * r * cut
    for a, b, w, h in ((0, .33, .66, .38), (-.17, -.02, .26, .24), (.17, -.02, .26, .24), (0, -.36, .56, .36)):
        o = f + rt * (a * r) + up * (b * r)
        A(plate("ballw", o + fw * r * .055, rt, up, fw, w * r, h * r, .10 * r, .06 * r, m["ball_w"]))
        A(plate("balll", o + fw * r * .062, rt, up, fw, (w - .09) * r, (h - .09) * r, .08 * r, .01 * r, m["lens"]))
    # the fork: a round cheek either side running up into the collar
    for sd in (1, -1):
        pts = [(.78 * r * math.cos(a), .78 * r * math.sin(a)) for a in [math.radians(180 + 12 * i) for i in range(16)]]
        pts += [(.74 * r, .55 * r), (.62 * r, 1.12 * r), (-.62 * r, 1.12 * r), (-.76 * r, .55 * r)]
        ring = [c + fw0 * a + up0 * b for a, b in pts]
        s0, s1 = rt * (sd * .70 * r), rt * (sd * 1.0 * r)
        k = S.prism("cheek", [p + s0 for p in ring], s0 * 0, s1 - s0, m["ball"])
        S.fix_normals(k)
        A(k)
        hub = c + rt * (sd * 1.0 * r)
        A(K.lathe("chkh", [(.60 * r, 0), (.57 * r, .035 * r), (.30 * r, .06 * r), (0, .065 * r)], hub, rt * sd, m["ball"], 20, caps=False))
        for i in range(6):
            a = math.radians(30 + 60 * i)
            b = hub + (fw0 * math.cos(a) + up0 * math.sin(a)) * (.68 * r)
            A(K.lathe("chkb", [(.03 * r, 0), (.03 * r, .02 * r), (0, .022 * r)], b, rt * sd, m["steel_d"], 6, caps=False))
        # cooler behind each cheek, swept back
        for i in range(4):
            o = c + rt * (sd * (.20 + i * .19) * r) - fw0 * (1.10 * r) + up0 * (.72 * r)
            A(S.box("fin", o, (.05 * r, .34 * r, .62 * r), m["ball"], rot=(F.p + math.radians(-22), 0, 0)))
    A(S.box("cool", c - fw0 * (.94 * r) + up0 * (.76 * r), (1.62 * r, .12 * r, .56 * r), m["steel_d"], rot=(F.p + math.radians(-22), 0, 0)))
    # collar and its seal against the mount
    A(K.lathe("col", [(.80 * r, .98 * r), (1.0 * r, 1.02 * r), (1.03 * r, 1.08 * r), (1.03 * r, 1.26 * r), (.96 * r, 1.30 * r), (.96 * r, 1.36 * r)], c, up0, m["ball"], 26, caps=False))
    A(K.lathe("colu", [(0, 0), (.82 * r, 0)], c + up0 * (.985 * r), up0, m["steel_d"], 20, caps=False))
    return out
