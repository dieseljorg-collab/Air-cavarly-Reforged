# The airman's own clips, run by tools/soldiers/build_soldiers.py with SOLDIERS_AIR=1 (its names are all in reach here).
# Seated clips: the rig's origin is the seat's (where cushion meets back, seats.py), so his hips come down to it.
#   Seat                 flying: left hand on the throttle, right on the stick, looking about
#   Seat_Side            the same with the F-16's stick, on the right console
#   Seat_Nav             the man without a stick: hands on his knees
#   Pull_X / Ride_X      both hands to the handle of seat X and up with it / held there while the rocket burns
# In the air the origin stays under his feet as in every other clip:
#   Drop (free fall)  Snatch (the canopy pulls him up)  Hang  HangDead  Brace  Roll (landing)  GetUp
SEAT_HIPS = Vector((0.0, -0.135, 0.125))
# the handles of seats.py, in this frame (x, y mirrored): where the right fist closes, how far up it comes
HANDLES = {"ACES2": (Vector((-0.231, -0.338, 0.215)), Vector((0, -0.01, 0.05)), 78.0),
           "K36": (Vector((-0.050, -0.331, 0.135)), Vector((0, 0, 0.06)), 20.0),
           "MK10": (Vector((-0.030, -0.416, 0.085)), Vector((0, 0, 0.06)), 20.0),
           "H7": (Vector((-0.030, -0.392, 0.095)), Vector((0, 0, 0.06)), 20.0)}


def mirrored(v):
    return Vector((-v.x, v.y, v.z))


HAND_WAY = {}                       # this frame's hands: side -> (knuckles' way, palm's way), for close_hands


def grip(s, fist, along, palm):
    """The closed hand's middle at `fist`, its knuckles and palm the given ways."""
    a = Vector(along).normalized()
    p = Vector(palm)
    p = (p - a * p.dot(a)).normalized()
    HAND_WAY[s] = (a, p)
    return Vector(fist) - a * HAND_A - p * HAND_P


def seated(lean=0.0, sway=0.0, tuck=0.0):
    hips(dz=SEAT_HIPS.z - 0.97, dy=SEAT_HIPS.y, rx=-8 + lean * 0.4)
    rot("spine", 3 + lean * 0.4, 0, sway * 0.4)
    rot("chest", 4 + lean * 0.3, 0, sway * 0.6)
    bpy.context.view_layer.update()
    for s, x in (("L", 1), ("R", -1)):
        foot(s, Vector((x * mix(0.15, 0.125, tuck), mix(-0.66, -0.535, tuck), mix(-0.20, -0.255, tuck))), mix(-14, 4, tuck), 6 * x)
    gun_on_back()


STICK_R = grip("R", (-0.006, -0.43, 0.285), (0.25, -0.55, 0.50), (1, 0.15, -0.1))
THROTTLE_L = grip("L", (0.265, -0.38, 0.265), (-0.10, -0.95, -0.15), (-0.45, 0, -1))
AT_CONTROLS = {"R": HAND_WAY["R"], "L": HAND_WAY["L"]}


SIDE = [grip("L", (0.262, -0.392, 0.205), (-0.10, -0.95, -0.15), (-0.45, 0, -1)), grip("R", (-0.258, -0.358, 0.250), (0.12, -0.80, 0.40), (1, 0.15, -0.1)), dict(HAND_WAY)]
NAV = [grip("L", (0.150, -0.400, 0.262), (-0.15, -0.95, -0.25), (0, 0.25, -1)), grip("R", (-0.150, -0.385, 0.262), (0.15, -0.95, -0.25), (0, 0.25, -1)), dict(HAND_WAY)]


def c_seat(t, left=THROTTLE_L, right=STICK_R, ways=AT_CONTROLS, busy=1.0):
    """Flying: small corrections on the stick, a look to each side and down at the instruments."""
    ph = t * TAU
    seated(0.5 * math.sin(ph * 2), 1.0 * math.sin(ph))
    look = keys(t, (0, 0), (0.12, 0), (0.20, 38), (0.34, 34), (0.44, 0), (0.60, 0), (0.68, -40), (0.80, -36), (0.90, 0), (1, 0))
    down = keys(t, (0, 2), (0.12, 2), (0.20, -4), (0.44, 14), (0.56, 14), (0.68, -6), (0.80, -4), (1, 2))
    rot("neck", 4 + down * 0.3, 0, look * 0.4)
    rot("head", down * 0.7, 0, look * 0.6)
    bpy.context.view_layer.update()
    HAND_WAY.update(ways)
    stir = busy * Vector((0.006 * math.sin(ph * 3), 0.006 * math.sin(ph * 4 + 1), 0))
    hands_to(left + busy * Vector((0, 0.008 * math.sin(ph * 2 + 2), 0)), right + stir)


def at_handle(seat, k, up):
    """k 0: hands on stick and throttle, 1: round the handle; up 0..1: how far it is pulled."""
    at, way, turn = HANDLES[seat]
    for s, x in (("R", -1), ("L", 1)):
        fist = (at if s == "R" else mirrored(at)) + way * up
        if seat == "ACES2":                                   # the hand comes down over the D from outside, palm inwards
            a, p = Vector((x * -0.10, -0.72, -0.62)), Vector((-x, 0.0, 0.05))
        else:                                                 # fists side by side round the loop, palms to the body
            a, p = Vector((-x * 0.45, -0.42, -0.78)), Vector((-x * 0.55, 0.85, -0.10))
        end = grip(s, fist, a, p)
        a0, p0 = AT_CONTROLS[s]
        a1, p1 = HAND_WAY[s]
        HAND_WAY[s] = (a0.lerp(a1, k).normalized(), p0.lerp(p1, k).normalized())
        begin = STICK_R if s == "R" else THROTTLE_L
        arc = Vector((x * 0.03, 0.02, 0.07)) * math.sin(math.pi * k)
        place("tgt_" + s, begin.lerp(end, k) + arc)
    IK["arm_L"].subtarget, IK["arm_R"].subtarget = "tgt_L", "tgt_R"


def pull(seat):
    def f(t):
        """Sits up straight, head back against the pad, both hands to the handle, then up with it, elbows in."""
        k, up = smooth(t / 0.55), smooth((t - 0.66) / 0.26)
        seated(-1.5 * k, 0, k)
        rot("neck", mix(4, -4, k))
        rot("head", mix(2, 0, k) + 3 * up)
        bpy.context.view_layer.update()
        at_handle(seat, k, up)
    return f


def ride(seat):
    def f(t):
        """Pressed down into the seat, shaken by the motor and the wind."""
        ph = t * TAU
        seated(-1.0 + 0.8 * math.sin(ph * 2), 1.2 * math.sin(ph), 1.0)
        rot("neck", 4 + 2.0 * math.sin(ph * 2 + 1), 1.5 * math.sin(ph))
        rot("head", 7 + 2.5 * math.sin(ph * 3), 2.0 * math.sin(ph + 2), 2 * math.sin(ph))
        bpy.context.view_layer.update()
        at_handle(seat, 1.0, 1.0 + 0.04 * math.sin(ph * 2))
    return f


def limbs(la, ra, lt, rt):
    """Arms and legs without targets: (swing, spread, twist, elbow) and (swing, spread, knee)."""
    legs_fk()
    arms_fk()
    for s, x, a, l in (("L", 1, la, lt), ("R", -1, ra, rt)):
        # an arm raised sideways by `spread` from hanging (0) over level (90) to overhead (180)
        rot("upper_arm_" + s, a[0], -x * a[1], 0)
        q = REST["forearm_" + s].to_quaternion()
        PB["forearm_" + s].rotation_quaternion = q.inverted() @ Quaternion((-1, 0, 0), math.radians(a[3])) @ Quaternion((0, 0, 1), math.radians(-x * a[2])) @ q
        rot("thigh_" + s, l[0], -x * l[1], 0)
        rot("shin_" + s, l[2])
    bpy.context.view_layer.update()


def c_drop(t):
    """Loose in the air after the seat has let go of him: arms and legs trailing, half curled up."""
    ph = t * TAU
    w, v = math.sin(ph), math.sin(ph + 1.7)
    hips(rx=14 + 5 * w, rz=4 * v)
    rot("spine", 12 + 3 * v, 3 * w, 3 * w)
    rot("chest", 8 + 3 * w)
    rot("neck", 4)
    rot("head", 10 + 5 * v, 4 * w, 6 * v)
    limbs((-34 + 12 * w, 48 + 10 * v, 10, 62 + 10 * w), (-26 - 12 * v, 54 - 10 * w, 10, 54 + 10 * v), (-52 + 10 * v, 13, 66 + 10 * w), (-36 + 10 * w, 15, 58 + 10 * v))
    gun_on_back()


# under the canopy: the risers go up from his shoulders, a hand on each
RISER = Vector((0.155, -0.02, 1.90))


def risers(tug_l=0.0, tug_r=0.0, k=1.0):
    for s, x, tug in (("L", 1, tug_l), ("R", -1, tug_r)):
        q = PB["chest"].matrix @ REST["chest"].inverted()
        at = q @ Vector((RISER.x * x, RISER.y, RISER.z - tug))
        palm = q.to_3x3() @ Vector((-x * 0.55, 0.75, 0))
        place("tgt_" + s, grip(s, at, (x * 0.10, -0.12, 1), palm))
    IK["arm_L"].subtarget, IK["arm_R"].subtarget = "tgt_L", "tgt_R"


def c_snatch(t):
    """The canopy takes the weight: he is jerked upright, legs fly forward and swing back, hands find the risers."""
    k = smooth(t / 0.30)
    swing = keys(t, (0, -30), (0.22, -72), (0.50, 12), (0.74, -22), (1, -9))
    hips(rx=keys(t, (0, 14), (0.25, -16), (0.55, 6), (0.8, -4), (1, -2)))
    rot("spine", keys(t, (0, 12), (0.25, 16), (0.55, -2), (1, 1)))
    rot("chest", keys(t, (0, 8), (0.25, 10), (0.55, 0), (1, 1)))
    rot("neck", keys(t, (0, 4), (0.25, 16), (0.55, -4), (1, 2)))
    rot("head", keys(t, (0, 10), (0.25, 26), (0.55, -6), (1, 4)))
    limbs((-34, 48, 10, 62), (-26, 54, 10, 54), (swing - 6, 8, keys(t, (0, 66), (0.25, 20), (0.5, 44), (1, 20))),
          (swing + 4, 8, keys(t, (0, 58), (0.25, 12), (0.5, 52), (1, 26))))
    loose = {s: PB["hand_" + s].matrix.translation.copy() for s in "LR"}
    way = {s: PB["forearm_" + s].matrix.to_3x3() @ Vector((0, 1, 0)) for s in "LR"}
    IK["arm_L"].influence = IK["arm_R"].influence = 1.0
    risers()
    up = smooth((t - 0.30) / 0.45)
    for s in "LR":
        goal = PB["tgt_" + s].matrix.translation.copy()
        place("tgt_" + s, loose[s].lerp(goal, up) + Vector((0, -0.16, 0)) * math.sin(math.pi * up))
        a, p = HAND_WAY[s]
        HAND_WAY[s] = (way[s].lerp(a, up).normalized(), p)
    gun_on_back()


def c_hang(t):
    """Hanging in the harness, hands on the risers, legs together and a little forward; looks down, then up at the canopy."""
    ph = t * TAU
    w = math.sin(ph)
    hips(rx=-2 + 1.0 * w, rz=1.5 * w)
    rot("spine", 1)
    rot("chest", 1 + 0.6 * math.sin(ph * 2))
    look = keys(t, (0, 0), (0.15, 0), (0.28, 26), (0.42, 22), (0.55, -18), (0.66, -14), (0.80, 0), (1, 0))
    nod = keys(t, (0, 4), (0.15, 4), (0.28, 24), (0.42, 22), (0.55, 20), (0.66, 18), (0.78, -24), (0.90, -22), (1, 4))
    rot("neck", nod * 0.4, 0, look * 0.4)
    rot("head", nod * 0.6, 0, look * 0.6)
    limbs((0, 0, 0, 0), (0, 0, 0, 0), (-15 + 2.5 * w, 1, 20 + 2 * w), (-5 + 2.5 * math.sin(ph - 0.5), 1, 26 - 2 * w))
    IK["arm_L"].influence = IK["arm_R"].influence = 1.0
    risers(0.012 * w, -0.012 * w)
    gun_on_back()


def c_hang_dead(t):
    """Nobody at home: everything hangs, the chin on the chest."""
    ph = t * TAU
    w = math.sin(ph)
    hips(rx=4 + w)
    rot("spine", 8)
    rot("chest", 8)
    rot("neck", 22 + w, 2 * w)
    rot("head", 28 + 2 * w, 4 * w, 6)
    limbs((-10 + 2 * w, 5, 0, 12), (-8 - 2 * w, 5, 0, 16), (-16 + 2 * w, 3, 26), (-10 + 2 * w, 4, 34))
    gun_on_back()


def c_brace(t):
    """The ground is near: feet and knees together, knees bent, elbows in front, eyes on the horizon."""
    k = smooth(t)
    hips(rx=mix(-2, 4, k))
    rot("spine", mix(1, 8, k))
    rot("chest", mix(1, 8, k))
    rot("neck", mix(2, 6, k))
    rot("head", mix(2, 4, k))
    limbs((0, 0, 0, 0), (0, 0, 0, 0), (mix(-15, -30, k), 1, mix(20, 42, k)), (mix(-5, -30, k), 1, mix(26, 42, k)))
    IK["arm_L"].influence = IK["arm_R"].influence = 1.0
    risers(0.10 * k, 0.10 * k)
    gun_on_back()


def body_at(pos, *turns):
    """The hips at a place in the rig's frame, turned by (axis, degrees) one after the other."""
    q = Quaternion()
    for axis, deg in turns:
        q = Quaternion(axis, math.radians(deg)) @ q
    r = REST["hips"].to_quaternion()
    PB["hips"].location = REST["hips"].to_3x3().inverted() @ (Vector(pos) - REST["hips"].translation)
    PB["hips"].rotation_quaternion = r.inverted() @ q @ r


THICK = {"head": .135, "chest": .115, "spine": .11, "hips": .115, "thigh": .085, "shin": .062, "foot": .048, "upper_arm": .035}


def settle(most=1.0):
    """Lets him down (or up) until his lowest part touches the ground."""
    bpy.context.view_layer.update()
    low = 9.0
    for b in DEFORM:
        r = THICK.get(b.replace("_L", "").replace("_R", ""))
        if r:
            pb = PB[b]
            low = min(low, pb.head.z - r * (0.6 if b == "chest" else 1.0), (pb.tail.z if b != "head" else pb.head.lerp(pb.tail, .45).z) - r)
    PB["hips"].location += REST["hips"].to_3x3().inverted() @ Vector((0, 0, (-low - .03) * most))
    bpy.context.view_layer.update()
    return -low


def c_roll(t):
    """The landing fall, drifting to his left: balls of the feet, calf, thigh, hip, the back of the shoulder, and over
    onto his other side, legs swinging across; ends on his right side, knees drawn up."""
    fall = keys(t, (0, 0), (0.10, 6), (0.34, 84), (1, 84))                     # lying over to the left
    over = keys(t, (0, 0), (0.12, 0), (0.34, -46), (0.55, -150), (0.74, -196), (1, -190))  # and rolling on over his back
    z = keys(t, (0, 0.90), (0.12, 0.66), (0.34, 0.20), (0.55, 0.16), (0.74, 0.20), (1, 0.185))
    x = keys(t, (0, 0.0), (0.12, 0.05), (0.34, 0.42), (0.55, 0.78), (0.74, 1.02), (1, 1.04))
    body_at((x, 0.02, z), ((0, 0, 1), over), ((0, 1, 0), fall))
    curl = keys(t, (0, 0.2), (0.34, 1), (0.62, 1), (1, 0.55))
    rot("spine", 8 + 20 * curl, 0, 0)
    rot("chest", 8 + 12 * curl, 0, 0)
    rot("neck", 6 + 14 * curl)
    rot("head", 4 + 16 * curl)
    th = keys(t, (0, -30), (0.12, -62), (0.34, -72), (0.55, -96), (0.74, -74), (1, -58))
    kn = keys(t, (0, 42), (0.12, 92), (0.34, 84), (0.55, 76), (0.74, 84), (1, 78))
    limbs((-62 - 20 * curl, 8, 50, 112), (-62 - 20 * curl, 8, 50, 112), (th, 1, kn), (th + 6, 1, kn + 6))
    settle(smooth(t / 0.10))
    gun_on_back()


def c_get_up(t):
    """From his right side: onto hands and knees, one foot forward, up, and a last look round."""
    fall = keys(t, (0, 84), (0.30, 0), (1, 0))
    over = keys(t, (0, -190), (0.30, -180), (1, -180))
    pitch = keys(t, (0, 0), (0.30, 78), (0.42, 70), (0.62, 22), (0.85, 10), (1, 0))
    z = keys(t, (0, 0.185), (0.16, 0.36), (0.30, 0.50), (0.42, 0.52), (0.62, 0.56), (0.85, 0.92), (1, 0.95))
    y = keys(t, (0, 0.02), (0.30, 0.10), (0.62, 0.06), (1, 0.0))
    body_at((1.04, y, z), ((1, 0, 0), pitch), ((0, 0, 1), over), ((0, 1, 0), fall))
    curl = keys(t, (0, 0.55), (0.30, 0.2), (1, 0.0))
    rot("spine", 8 * (1 - smooth(t)) + 20 * curl)
    rot("chest", 8 * (1 - smooth(t)) + 12 * curl)
    rot("neck", keys(t, (0, 14), (0.30, -18), (0.62, -8), (1, 2)))
    look = keys(t, (0, 0), (0.62, 0), (0.78, 28), (0.90, -20), (1, 0))
    rot("head", keys(t, (0, 13), (0.30, -26), (0.62, -12), (1, 0)), 0, look)
    # limbs first as they lie, then hands and feet on the ground
    limbs((-73, 8, 50, 112), (-73, 8, 50, 112), (-58, 1, 78), (-52, 1, 84))
    settle(1 - smooth(t / 0.24))
    lie = {b: PB[b].matrix.translation.copy() for b in ("hand_L", "hand_R", "foot_L", "foot_R")}
    for c in IK.values():
        c.influence = 1.0
    k = smooth(t / 0.28)
    c = Vector((1.04, 0, 0))                                     # he faces +Y now, his left is -X
    yw = Vector((0, 1, 0))
    pts = {"L": Vector((-1, 0, 0)), "R": Vector((1, 0, 0))}
    for s in "LR":
        out = pts[s]
        if s == "L":                                             # this foot steps up in front
            f = [(0.0, lie["foot_L"]), (0.28, c + out * 0.13 - yw * 0.44 + Vector((0, 0, 0.09))), (0.42, c + out * 0.13 - yw * 0.44 + Vector((0, 0, 0.09))),
                 (0.52, c + out * 0.13 + yw * 0.06 + Vector((0, 0, 0.26))), (0.60, c + out * 0.13 + yw * 0.26 + Vector((0, 0, 0.10))), (0.88, c + out * 0.13 + yw * 0.16 + Vector((0, 0, 0.10))), (1.0, c + out * 0.11 + Vector((0, 0, 0.10)) - yw * 0.01)]
            pitch_f = keys(t, (0, 0), (0.28, 62), (0.42, 62), (0.60, 0), (1, 0))
        else:
            f = [(0.0, lie["foot_R"]), (0.28, c + out * 0.13 - yw * 0.44 + Vector((0, 0, 0.09))), (0.66, c + out * 0.13 - yw * 0.40 + Vector((0, 0, 0.10))),
                 (0.84, c + out * 0.12 - yw * 0.16 + Vector((0, 0, 0.16))), (0.95, c + out * 0.11 - yw * 0.01 + Vector((0, 0, 0.10))), (1.0, c + out * 0.11 - yw * 0.01 + Vector((0, 0, 0.10)))]
            pitch_f = keys(t, (0, 0), (0.28, 62), (0.66, 48), (0.95, 0), (1, 0))
        p = track(t, f) + Vector((0, 0, 0.06)) * math.sin(math.pi * min(1, t / 0.28))
        place("ik_foot_" + s, p, pitch_f, 0, -180 * k - (1 - k) * 100)
        hand = [(0.0, lie["hand_" + s]), (0.24, c + out * 0.20 + yw * 0.44 + Vector((0, 0, 0.10))), (0.44, c + out * 0.20 + yw * 0.44 + Vector((0, 0, 0.10))),
                (0.62, c + out * 0.16 + yw * 0.34 + Vector((0, 0, 0.56))), (1.0, c + out * 0.27 + yw * 0.03 + Vector((0, 0, 0.90)))]
        place("tgt_" + s, track(t, hand))
    IK["arm_L"].subtarget, IK["arm_R"].subtarget = "tgt_L", "tgt_R"
    gun_on_back()


def track(t, pts):
    for (t0, a), (t1, b) in zip(pts, pts[1:]):
        if t <= t1:
            return a.lerp(b, smooth((t - t0) / max(t1 - t0, 1e-6)))
    return pts[-1][1]


_close_soldier = close_hands


def close_hands(clip, row):
    """Hands that hold something of his own (stick, handle, risers)."""
    if clip.startswith(("Seat", "Pull_", "Ride_")) or clip in ("Snatch", "Hang", "Brace"):
        for s in "LR":
            turn = _frame(*HAND_WAY[s]) @ _frame(*HAND_REST[s]).transposed()
            b = "hand_" + s
            at = row["forearm_" + s] @ (REST["forearm_" + s].inverted() @ REST[b].translation)
            row[b] = Matrix.Translation(at) @ (turn @ REST[b].to_3x3()).to_4x4()
    else:
        _close_soldier(clip, row)


OWN = [("Seat", 240, True, c_seat), ("Seat_Side", 240, True, lambda t: c_seat(t, *SIDE)), ("Seat_Nav", 240, True, lambda t: c_seat(t, *NAV, 0.0)), ("Drop", 60, True, c_drop), ("Snatch", 42, False, c_snatch), ("Hang", 210, True, c_hang), ("HangDead", 90, True, c_hang_dead),
       ("Brace", 18, False, c_brace), ("Roll", 44, False, c_roll), ("GetUp", 66, False, c_get_up)]
for _s in HANDLES:
    OWN += [("Pull_" + _s, 20, False, pull(_s)), ("Ride_" + _s, 16, True, ride(_s))]
CLIPS = CLIPS + OWN
if os.environ.get("ONLY_CLIPS"):
    CLIPS = [c for c in CLIPS if c[0] in os.environ["ONLY_CLIPS"].split(",")]
