"""UH-1Y v3: fit pass. Exec'd into the build namespace after the other detail modules.

Small parts (antennas, sensors, latches, louvres, lights, keys) are placed from drawing numbers, so
some end up a few millimetres to a few centimetres off the surface they belong on and read as
floating. After everything is built, every loose piece of the listed objects that touches nothing
is moved straight onto the nearest surface and sunk a few millimetres into it.

Also: the skid boarding steps get brackets down to the skid, and the wipers get pivots on the skin.
"""
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# objects whose loose pieces may be snapped (big structure is never moved)
SNAP_OBJECTS = ("UH1Y_Det", "UH1Y_Light_NavR", "UH1Y_Light_NavL", "UH1Y_Light_Beacon", "UH1Y_Cowl",
                "UH1Y_Pit", "UH1Y_PitPanel", "UH1Y_CabinDetail", "UH1Y_Frame", "UH1Y_TailDrive", "UH1Y_Flir")
SNAP_MAX_VERTS = 400          # pieces bigger than this are structure, left alone
SNAP_MAX_GAP = 0.12           # further than this off anything is a deliberate stand-off (or a bug to fix by hand)
SNAP_SINK = 0.004


def _islands(bm):
    """Loose parts of a bmesh as lists of vertex indices."""
    bm.verts.ensure_lookup_table()
    seen = set()
    out = []
    for v in bm.verts:
        if v.index in seen:
            continue
        comp = []
        st = [v]
        seen.add(v.index)
        while st:
            a = st.pop()
            comp.append(a.index)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen:
                    seen.add(b.index)
                    st.append(b)
        out.append(comp)
    return out


def _world_tris(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.verts.ensure_lookup_table()
    return bm


def snap_floating(log=True):
    bpy.context.view_layer.update()
    obs = [o for o in L.collection(COL).all_objects if o.type == 'MESH' and len(o.data.vertices)]
    # every triangle in the scene, tagged with (object, island) so a piece can ignore itself
    verts, tris, owner = [], [], []
    island_of = {}
    for o in obs:
        bm = _world_tris(o)
        isl = _islands(bm)
        lookup = {}
        for k, comp in enumerate(isl):
            for i in comp:
                lookup[i] = k
        island_of[o.name] = (bm, isl)
        for f in bm.faces:
            b = len(verts)
            verts += [f.verts[0].co.copy(), f.verts[1].co.copy(), f.verts[2].co.copy()]
            tris.append((b, b + 1, b + 2))
            owner.append((o.name, lookup[f.verts[0].index]))
    world = BVHTree.FromPolygons(verts, tris)
    moved = 0
    for name in SNAP_OBJECTS:
        ob = bpy.data.objects.get(name)
        if ob is None or name not in island_of:
            continue
        bm, isl = island_of[name]
        inv = ob.matrix_world.inverted()
        for k, comp in enumerate(isl):
            if len(comp) > SNAP_MAX_VERTS:
                continue
            me = (name, k)
            pts = [bm.verts[i].co for i in comp]
            fl = [f for f in bm.faces if f.verts[0].index in set(comp)]
            lv = [p.copy() for f in fl for p in (f.verts[0].co, f.verts[1].co, f.verts[2].co)]
            mine = BVHTree.FromPolygons(lv, [(3 * j, 3 * j + 1, 3 * j + 2) for j in range(len(fl))])
            if any(owner[j] != me for (_, j) in mine.overlap(world)):
                continue                      # it already touches something
            best = None
            for p in pts:
                for (loc, nrm, j, d) in world.find_nearest_range(p, SNAP_MAX_GAP):
                    if owner[j] != me and (best is None or d < best[0]):
                        best = (d, loc - p)
            if best is None or best[0] < 0.002:
                continue
            d, vec = best
            shift = vec.normalized() * (d + SNAP_SINK)
            local = inv.to_3x3() @ shift
            for i in comp:
                ob.data.vertices[i].co += local
            moved += 1
            if log:
                c = sum(pts, Vector()) / len(pts)
                print("fit: %s piece at %s moved %.3f m" % (name, tuple(round(x, 2) for x in c), d + SNAP_SINK))
    print("fit: %d loose pieces snapped onto their surfaces" % moved)


def _skid_steps(m):
    """The boarding steps stand on brackets bolted to the skid tube (were hanging in the air)."""
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        step = bpy.data.objects.get("UH1Y_Step_" + sfx)
        if step is None:
            continue
        x = CROSS_X[0] + 0.45
        gy = L.ground_y(x)
        s = side * L.SKID_TRACK
        parts = [step]
        for dx in (-0.17, 0.17):
            top = D(x + dx, gy + 0.30 - 0.015, side * 1.22)
            foot = D(x + dx, gy + 0.05, s)
            parts.append(tube("UH1Y_StepBracket", [foot, top], 0.016, 8, m["steel"]))
        L.join("UH1Y_Step_" + sfx, parts)


def _wipers(m):
    """Wiper arms lying on the windscreen with a pivot boss on the frame below it."""
    L.clear(["UH1Y_Frame_Wiper"])
    hull = bpy.data.objects["UH1Y_Hull"]
    glass = bpy.data.objects.get("UH1Y_Glass_Windscreen")
    bpy.context.view_layer.update()
    tgt = glass or hull
    bm = _world_tris(tgt)
    bvh = BVHTree.FromBMesh(bm)
    out = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        pts = []
        for (x, y) in ((1.0, 1.93), (1.12, 2.11), (1.25, 2.30)):
            p = D(x, y, side * 0.45)
            loc, nrm, _, _ = bvh.find_nearest(p)
            if nrm.dot(D(0, 0, 0) - p) > 0:
                nrm = -nrm
            pts.append((loc, nrm))
        arm = [loc + nrm * 0.012 for loc, nrm in pts]
        out.append(tube("UH1Y_Frame_Wiper" + sfx, arm, 0.009, 6, m["dark"]))
        base, nrm = pts[0]
        out.append(cyl("UH1Y_Frame_WiperHub" + sfx, base - nrm * 0.01, base + nrm * 0.03, 0.022, segs=12, mat=m["dark"]))
    return out


def _elevator_tips():
    """Sit the elevator end plates on the tips (they hung under them): centre each on the tip
    section's chord, half above and half below it, just outboard of the tip."""
    elev = bpy.data.objects.get("UH1Y_Elevator")
    if elev is None:
        return
    bpy.context.view_layer.update()
    vs = [elev.matrix_world @ v.co for v in elev.data.vertices]
    span = max(abs(v.x) for v in vs)
    for k, sd in enumerate((1, -1)):
        pl = bpy.data.objects.get("UH1Y_ElevatorTip%d" % k)
        if pl is None:
            continue
        tip = [v for v in vs if v.x * sd > span - 0.01]
        c = sum(tip, Vector()) / len(tip)
        pc = pl.matrix_world.translation
        pl.location += Vector((sd * (span + 0.008) - pc.x, c.y - pc.y, c.z - pc.z))
    bpy.context.view_layer.update()


# skin joints round the fuselage (drawing x): nose cone, aft cabin bulkhead, transition, boom splice
PANEL_LINES = (0.78, 5.52, 6.72, 7.62)


def _panel_lines(m):
    """Skin joints: thin dark beads laid round the fuselage section at the frame stations, sunk
    into the skin so only a hairline shows."""
    m.setdefault("panel_line", L.material("UH1Y_PanelLine", (0.16, 0.17, 0.18), 0.7))
    parts = []
    for k, x in enumerate(PANEL_LINES):
        if not (hull_loft.x0 < x < hull_loft.x1):
            continue
        yb, yc, yt, W, nt, nb = hull_loft.sec(x)
        ring = hull_loft.ring(x, 24)
        pts = []
        for (y, sv) in ring + ring[:1]:
            # push 2 mm out along the section's own radius so the bead half shows
            dy, ds = y - yc, sv
            ln = max((dy * dy + ds * ds) ** 0.5, 1e-6)
            pts.append(D(x, y + 0.002 * dy / ln, sv + 0.002 * ds / ln))
        parts.append(tube("UH1Y_PanelLine%d" % k, pts, 0.004, 5, m["panel_line"], cap=False))
    return L.join("UH1Y_PanelLines", parts) if parts else None


def _skid_shoes(m):
    """Wear shoes under each skid tube where it touches the ground."""
    parts = []
    for side in (1, -1):
        s = side * L.SKID_TRACK
        for x0 in (SKID_X[0] + 0.35, (SKID_X[0] + SKID_X[1]) / 2 - 0.30, SKID_X[1] - 0.95):
            x1 = x0 + 0.60
            parts.append(tube("UH1Y_SkidShoe", [D(x, L.ground_y(x) + 0.004, s) for x in (x0, (x0 + x1) / 2, x1)], 0.03, 8, m["steel"], radii=[0.026, 0.03, 0.026]))
    return L.join("UH1Y_SkidShoes", parts)


_build_details_v2 = build_details


def build_details(m):
    out = _build_details_v2(m)
    _skid_steps(m)
    _elevator_tips()
    out += _wipers(m)
    pl = _panel_lines(m)
    if pl:
        out.append(pl)
    out.append(_skid_shoes(m))
    snap_floating()
    return out
