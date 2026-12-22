"""UH-1Y v3: rescue hoist and fast-rope hooks. Exec'd into the build namespace after uh1y_fit.

Rescue hoist (left side, where the person marked it): mounted outside at the top front corner of
the left doorway, on a bracket from the skin and a clamp on the upper door rail. Its arm lies along
the rail, pointing aft, when stowed and swings 90 deg out; the hoist head on its end pays the
cable out.

  UH1Y_Hoist        fixed: skin doubler + bracket, rail clamp and strap, pivot post
  UH1Y_HoistBoom    the arm + hoist head; origin on the pivot, turns about the vertical
  UH1Y_HoistCable   child of the boom; 1 m long downward from the head's sheave, scaled in Z
  UH1Y_HoistHook    child of the boom; hook, swivel and weight, moves down with the cable end

Clips: Hoist_Deploy (arm swings out), Hoist_Lower (cable 0.25 m -> HOIST_CABLE m).

Fast-rope hooks: a floor bar with two padeyes on each door sill, where the ropes are clipped.
"""
import math
from mathutils import Vector

HOIST_PIVOT = (3.55, 2.47, None)      # drawing (x, y): top front corner of the left doorway, outside on the door rail
HOIST_ARM = 0.70                      # pivot to the hoist head's sheave
HOIST_CABLE = 30.0                    # cable length paid out at the end of Hoist_Lower (m)
HOIST_REST = 0.22                     # cable hanging below the sheave when reeled in
ROPE_BAR = (3.62, 4.02)               # fast-rope floor bar, x from-to, on each sill


def _hook_parts(top, m):
    """Rescue hook block: swivel, weighted body (orange ball), hook with a latch, all below `top`."""
    dn = Vector((0, 0, -1))
    parts = [cyl("UH1Y_HookSwivel", top, top + dn * 0.05, 0.016, segs=10, mat=m["steel"])]
    parts.append(sphere("UH1Y_HookBall", top + dn * 0.11, 0.06, 16, 10, m["hook_orange"]))
    parts.append(cyl("UH1Y_HookShank", top + dn * 0.16, top + dn * 0.24, 0.014, segs=8, mat=m["steel"]))
    # the hook: a 3/4 ring in the X-Z plane under the shank, its open side up on one side
    c = top + dn * 0.29
    pts = []
    for k in range(13):
        a = math.radians(90 + 22.5 * k)          # from the top round to the tip, 270 deg
        pts.append(c + Vector((0.05 * math.cos(a), 0, 0.05 * math.sin(a))))
    parts.append(tube("UH1Y_HookBow", pts, 0.012, 8, m["steel"]))
    parts.append(tube("UH1Y_HookLatch", [c + Vector((0.0, 0, 0.05)), c + Vector((0.048, 0, 0.012))], 0.005, 5, m["steel"]))
    return parts


def build_hoist(m):
    m.setdefault("hook_orange", L.material("UH1Y_HookOrange", (0.85, 0.32, 0.05), 0.5))
    m.setdefault("cable", L.material("UH1Y_Cable", (0.55, 0.55, 0.56), 0.35, 0.8))
    L.clear(["UH1Y_Hoist", "UH1Y_RopeBar"])
    x, y, _ = HOIST_PIVOT
    up = Vector((0, 0, 1))
    aft = L.D_dir(1, 0).normalized()
    # outside the skin, on the upper door rail: the pivot stands just outboard of the rail
    rail_y = 2.36
    skin_s = hull_loft.half_width(x, y)
    rail_s = hull_loft.half_width(x, rail_y) + 0.02
    piv = D(x, y, -(skin_s + 0.13))
    skin = D(x, y, -(skin_s - 0.005))
    rail = D(x, rail_y, -rail_s)
    out_dir = Vector((-1, 0, 0))                   # left side: outboard is -X
    fixed = []
    # doubler plate on the skin above the rail, bolted, and the arm from it to the pivot housing
    fixed.append(obox("UH1Y_HoistPlate", skin + up * 0.02, aft, up, (0.30, 0.20, 0.02), m["frame"]))
    for dx, dz in ((-0.11, -0.06), (0.11, -0.06), (-0.11, 0.09), (0.11, 0.09)):
        bp = skin + aft * dx + up * (0.02 + dz) + out_dir * 0.012
        fixed.append(cyl("UH1Y_HoistPlateBolt", bp, bp + out_dir * 0.01, 0.011, segs=6, mat=m["steel"]))
    fixed.append(obox("UH1Y_HoistBracket", (skin + piv) / 2 + up * 0.02, out_dir, up, ((piv - skin).length, 0.08, 0.10), m["frame"]))
    # saddle clamp round the door rail, strapped up to the pivot housing
    fixed.append(cyl("UH1Y_HoistRailClamp", rail - aft * 0.07, rail + aft * 0.07, 0.03, segs=14, mat=m["frame"]))
    fixed.append(tube("UH1Y_HoistRailStrap", [rail + out_dir * 0.025, piv - up * 0.09 + out_dir * 0.0], 0.016, 8, m["frame"]))
    # pivot post with its upper and lower bearing housings
    fixed.append(cyl("UH1Y_HoistPost", piv + up * 0.12, piv - up * 0.11, 0.032, segs=16, mat=m["steel"]))
    fixed.append(cyl("UH1Y_HoistBearingTop", piv + up * 0.10, piv + up * 0.03, 0.05, segs=20, mat=m["frame"]))
    fixed.append(cyl("UH1Y_HoistBearingBot", piv - up * 0.03, piv - up * 0.10, 0.05, segs=20, mat=m["frame"]))
    fixed.append(cyl("UH1Y_HoistPostCap", piv + up * 0.12, piv + up * 0.135, 0.036, segs=16, mat=m["dark"]))
    hoist = L.join("UH1Y_Hoist", fixed)
    # --- the arm, built stowed (pointing aft); origin on the pivot ------------------------------------
    arm = []
    head = piv + aft * (HOIST_ARM - 0.12)
    arm.append(cyl("UH1Y_HoistCollar", piv + up * 0.028, piv - up * 0.028, 0.05, segs=20, mat=m["steel"]))
    arm.append(obox("UH1Y_HoistArm", (piv + head) / 2 + up * 0.0, aft, up, ((head - piv).length, 0.06, 0.07), m["frame"]))
    arm.append(obox("UH1Y_HoistArmWeb", (piv + head) / 2 - up * 0.045, aft, up, ((head - piv).length * 0.8, 0.03, 0.03), m["frame"]))
    # hoist head: motor + drum housing across the arm end, sheave guard and cable guide below it
    side_v = aft        # motor + drum lie along the arm, so stowed it clears the skin
    arm.append(cyl("UH1Y_HoistMotor", head + side_v * 0.16, head - side_v * 0.16, 0.085, segs=24, mat=m["frame"]))
    for k in (1, -1):
        arm.append(cyl("UH1Y_HoistEndCap%d" % k, head + side_v * k * 0.16, head + side_v * k * 0.18, 0.07, segs=20, mat=m["dark"]))
    arm.append(_ring("UH1Y_HoistDrumBand", head, 0.087, 0.006, m["steel"], n=24, axis=_axis_to(side_v)))
    sheave = head - up * 0.12
    arm.append(box("UH1Y_HoistSheaveGuard", sheave + up * 0.02, (0.06, 0.09, 0.08), m["dark"]))
    arm.append(cyl("UH1Y_HoistGuide", sheave - up * 0.02, sheave - up * 0.05, 0.022, segs=12, mat=m["steel"]))
    boom = L.join("UH1Y_HoistBoom", arm)
    L.set_origin(boom, piv)
    bpy.context.view_layer.update()
    # cable: 1 m from the guide down, origin on the guide so scaling Z pays it out
    guide = sheave - up * 0.05
    cable = cyl("UH1Y_HoistCable", guide, guide - up * 1.0, 0.0045, segs=6, mat=m["cable"])
    L.set_origin(cable, guide)
    cable.scale = (1, 1, HOIST_REST)
    hook = L.join("UH1Y_HoistHook", _hook_parts(guide - up * 1.0 * 0, m))
    L.set_origin(hook, guide)
    hook.location = guide - up * HOIST_REST
    bpy.context.view_layer.update()
    L.parent_keep(cable, boom)
    L.parent_keep(hook, boom)
    out = [hoist, boom, cable, hook]
    # --- fast-rope hooks: floor bar with padeyes on each door sill ----------------------------------
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        sill_s = side * (hull_loft.half_width(ROPE_BAR[0], CABIN_FLOOR + 0.05) - 0.10)
        parts = []
        x0, x1 = ROPE_BAR
        a = D(x0, CABIN_FLOOR + 0.07, sill_s)
        b = D(x1, CABIN_FLOOR + 0.07, sill_s)
        parts.append(cyl("UH1Y_RopeBarTube", a, b, 0.022, segs=12, mat=m["steel"]))
        for xx in (x0 + 0.03, x1 - 0.03):
            parts.append(obox("UH1Y_RopeBarFoot", D(xx, CABIN_FLOOR + 0.035, sill_s), STB, AFT, (0.08, 0.05, 0.07), m["steel"]))
            parts.append(obox("UH1Y_RopeBarBase", D(xx, CABIN_FLOOR + 0.004, sill_s), STB, AFT, (0.12, 0.10, 0.008), m["steel"]))
        for xx in (x0 + 0.13, x1 - 0.13):
            c = D(xx, CABIN_FLOOR + 0.07, sill_s)
            parts.append(_ring("UH1Y_RopeBarRing", c + Vector((side * 0.035, 0, -0.02)), 0.03, 0.007, m["steel"], n=14, axis=_axis_to(L.D_dir(1, 0))))
        out.append(L.join("UH1Y_RopeBar_" + sfx, parts))
        mid = D((x0 + x1) / 2, CABIN_FLOOR + 0.07, sill_s + side * 0.06)
        print("ROPE ANCHOR %s godot (%.2f, %.2f, %.2f)" % (sfx, mid.x, mid.z, -mid.y))
    g = guide
    print("HOIST guide stowed godot (%.2f, %.2f, %.2f)" % (g.x, g.z, -g.y))
    return out


_build_details_fit = build_details


def build_details(m):
    out = _build_details_fit(m)
    out += build_hoist(m)
    return out


_build_clips_v2 = build_clips


def build_clips():
    _build_clips_v2()
    boom = bpy.data.objects["UH1Y_HoistBoom"]
    # left side: stowed pointing aft (-Y), out = -X: turn -90 deg about Z
    _clip(boom, "Hoist_Deploy", [(1, 0.0), (61, -math.radians(90))], index=2, interp='BEZIER')
    cab = bpy.data.objects["UH1Y_HoistCable"]
    hook = bpy.data.objects["UH1Y_HoistHook"]
    z0 = hook.location.z
    _clip(cab, "Hoist_Lower", [(1, (1, 1, HOIST_REST)), (61, (1, 1, HOIST_CABLE))], path="scale")
    _clip(hook, "Hoist_Lower", [(1, z0), (61, z0 - (HOIST_CABLE - HOIST_REST))], path="location", index=2)
    bpy.context.scene.frame_set(1)
