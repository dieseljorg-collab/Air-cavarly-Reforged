"""What moves on the outside of a jet: cuts control surfaces out of wings and fins and hangs them on their hinges. The
clips are the A-10's: Aileron, Elevator and Rudder stand in the middle at rest (frame 1 stick left, forward, left pedal;
61 right, back, right), Flaps_Down and SpeedBrake go from shut to open. `J` is the jet's parts kit (jet_lib.Jet)."""
import math

import bmesh

from jet_lib import K, S


def carve(J, o, planes, name):
    """What lies behind all of `planes` [(drawing point, drawing direction)], as a closed piece of its own."""
    me = o.data.copy()
    q = S.mesh_object(name, [], [], None, False)
    q.data = me
    q.name = name
    bm = bmesh.new()
    bm.from_mesh(me)
    for at, n in planes:
        g = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=J.D(*at), plane_no=J.F.dir(*n), clear_outer=False, clear_inner=True)
        ed = [e for e in g["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if ed:
            bmesh.ops.holes_fill(bm, edges=ed, sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.set_sharp_from_angle(angle=math.radians(40))
    return q


def hinged(J, b, name, key, p, q, clip, keys, root):
    """`key` turned by a clip about the line p-q (drawing points, q to starboard or up). Degrees: + trailing edge down, or to
    starboard. Returns its node."""
    p, q = J.D(*p), J.D(*q)
    fr = S.axis_empty(name + "_Hinge", p, q - p, root, .2)
    pv = J._pivot(name, p, fr)
    if key:
        J._joined(b, name + "_Mesh", key, pv)
    S.clip(pv, clip, [(f, math.radians(d)) for f, d in keys], index=2, interp='LINEAR')
    return pv


def strips(J, wing, name, y, cuts):
    """Cuts a wing built to starboard along flap hinges. cuts: [(key, (s, x), (s, x))] from the root outwards, the ends
    of each hinge. Returns {key: piece} and the fixed pieces."""
    out, fixed, at = {}, [], None
    for key, (s0, x0), (s1, x1) in cuts:
        d = (x1 - x0, 0, s1 - s0)
        back, ahead = (d[2], 0, -d[0]), (-d[2], 0, d[0])
        out[key] = carve(J, wing, [((x0 + .004, y, s0), back), ((x0, y, s0 + .006), (0, 0, 1)), ((x0, y, s1 - .006), (0, 0, -1))], name + key)
        fixed.append(carve(J, wing, [((x0, y, s0), ahead), ((x0, y, s0), (0, 0, 1)), ((x0, y, s1), (0, 0, -1))], name + "Fore"))
        lo = [((x0, y, s0), (0, 0, -1))] + ([((x0, y, at), (0, 0, 1))] if at is not None else [])
        if at is None or s0 - at > .02:
            fixed.append(carve(J, wing, lo, name + "In"))
        at = s1
    fixed.append(carve(J, wing, [((cuts[-1][2][1], y, at), (0, 0, 1))], name + "Out"))
    fixed = [o for o in fixed if len(o.data.polygons)]
    return out, fixed
