extends SceneTree
## Prints each aeroplane's performance as the flight model works it out, to hold against the real figures:
## godot --headless --path . --script res://tools/plane_probe.gd [-- id ...]

const KT := HeliFlightModel.KT


func _init() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = PackedStringArray(["f16", "f15", "mig29", "tornado", "su24", "rf4", "su17", "mig21", "mig23", "a10", "c130"])
	print("sea level: id  weight    stall kt  | top kt (Mach) MIL / full | best climb ft/min @kt | best held turn: g, deg/s @kt | hardest turn: deg/s @kt | same clean: top, held turn")
	for id in ids:
		var line := "%-8s %5.1f t " % [id, float(AircraftDef.by_id(id).flight["mass"]) / 1000.0]
		for clean: bool in [false, true]:
			var fm := PlaneFlightModel.new()
			fm.configure(AircraftDef.by_id(id).flight)
			fm.engine_on = true
			fm.rpm = 1.0
			fm.gear = 0.0
			fm.on_ground = false
			fm.stores_left = 0.0 if clean else 1.0
			var tops := []
			for lever: float in [PlaneFlightModel.MIL if fm.mil_thrust > 0.0 else 0.8, 1.0]:
				fm._thr = lever
				var v := 100.0
				while v < 480.0 and spare(fm, v, 1.0) > 0.0:
					v += 1.0
				tops.append(v)
			var climb := [0.0, 0.0]
			var held := [0.0, 0.0, 0.0]
			var hard := [0.0, 0.0]
			for v in range(50, 440, 5):
				at(fm, v)
				var up := spare(fm, v, 1.0) * v / (fm.mass * fm.G)
				if up > climb[0]: climb = [up, v]
				var most := fm._cl_max_now() * 0.92 * 0.6125 * v * v * fm.wing_area / (fm.mass * fm.G)
				var limit := lerpf(fm.max_g_clean, fm.max_g, fm.stores_left) if fm.max_g_clean > 0.0 else fm.max_g
				most = minf(most, limit)
				if most > 1.0 and turn(most, v) > hard[0]: hard = [turn(most, v), v]
				var n := 1.0
				while n + 0.05 <= most and spare(fm, v, n + 0.05) > 0.0:
					n += 0.05
				if n > 1.0 and turn(n, v) > held[1]: held = [n, turn(n, v), v]
			if not clean:
				at(fm, 60.0)
				line += "%4d | %4d / %4d (%.2f) | %6d @%d | %.1f g %4.1f @%d | %4.1f @%d" % [fm.stall_speed() * KT, tops[0] * KT, tops[1] * KT, tops[1] / 340.3, climb[0] * 196.85, climb[1] * KT, held[0], held[1], held[2] * KT, hard[0], hard[1] * KT]
			else:
				line += " | %4d, %.1f g %4.1f @%d" % [tops[1] * KT, held[0], held[1], held[2] * KT]
		print(line)
	quit()


static func turn(n: float, v: float) -> float:
	return rad_to_deg(HeliFlightModel.G * sqrt(maxf(n * n - 1.0, 0.0)) / v)


static func at(fm: PlaneFlightModel, v: float) -> void:
	fm.mach = v / 340.3
	fm.pos.y = 0.0
	fm.sweep = PlaneFlightModel.sweep_wanted(v * KT, 0.0, 0.0) if fm.swept_span > 0.0 else 0.0


## Thrust left over at `v` m/s in a turn of `n` g, N.
static func spare(fm: PlaneFlightModel, v: float, n: float) -> float:
	at(fm, v)
	var qs := 0.6125 * v * v * fm.wing_area
	var a := (n * fm.mass * fm.G / qs - fm._cl0_now()) / fm._slope()
	fm.pos.y = 1.0e-3
	fm.ground_height = func(_p: Vector3) -> float: return -1000.0
	return fm._thrust(v) * cos(a) - fm._coefficients(a).y * qs
