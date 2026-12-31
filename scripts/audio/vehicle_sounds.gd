class_name VehicleSounds
extends Node3D
## Engines, tracks and tyres of the ground vehicles nearest to the camera (SoundTable.VEHICLES): the one the player rides
## in or drives as well as the computer's. Only SLOTS of them sound at a time. Each engine turns as fast as its gear and
## its speed ask for, so you hear it pull away, change up, and fall back to its idle.

const SLOTS := 5
const REACH := 1400.0
const LOOK := 0.3                  # s between two looks round for who is nearest

var audio: GameAudio
var slots: Array[Dictionary] = []
var _look := 0.0


func setup(a: GameAudio) -> void:
	audio = a
	for i in SLOTS:
		var s := {"v": null, "rpm": 0.0, "pull": 0.0, "gear": 0, "last": 0.0, "doppler": 1.0, "shift": 0.0}
		for part: String in ["engine", "run"]:
			var p := audio.make_3d("Aircraft", 9.0)
			p.max_distance = REACH * 1.2
			p.attenuation_filter_db = -36.0
			p.volume_db = -80.0
			add_child(p)
			s[part] = p
		slots.append(s)


static func runs(v: VehicleBrain) -> bool:
	return not v.destroyed and not v.slung and not v.is_static() and SoundTable.VEHICLES.has(v.kind) \
		and (v.player or absf(v.speed) > 0.2 or v.driver() != null or v.marching or v.posted)


func step(dt: float, vehicles: Array, ear: Vector3, ear_vel: Vector3, inside: VehicleBrain) -> void:
	_look -= dt
	if _look <= 0.0:
		_look = LOOK
		_hand_out(vehicles, ear)
	for s in slots:
		if s["v"] != null:
			_run(s, dt, ear, ear_vel, s["v"] == inside)


func _hand_out(vehicles: Array, ear: Vector3) -> void:
	var near := []
	for v: VehicleBrain in vehicles:
		var d := v.pos.distance_squared_to(ear)
		if (d < REACH * REACH or v.player) and runs(v):
			near.append([-1.0 if v.player else d, v])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), SLOTS))
	var want := near.map(func(a: Array) -> VehicleBrain: return a[1])
	for s in slots:
		if s["v"] != null and not want.has(s["v"]):
			(s["engine"] as AudioStreamPlayer3D).stop()
			(s["run"] as AudioStreamPlayer3D).stop()
			s["v"] = null
	for v: VehicleBrain in want:
		if slots.any(func(s: Dictionary) -> bool: return s["v"] == v):
			continue
		for s in slots:
			if s["v"] == null:
				_take(s, v)
				break


func _take(s: Dictionary, v: VehicleBrain) -> void:
	var t: Array = SoundTable.VEHICLES[v.kind]
	s["v"] = v
	s["rpm"] = SoundTable.ENGINES[t[0]][1]
	s["last"] = v.speed
	s["gear"] = 0
	s["pull"] = 0.0
	s["doppler"] = 1.0
	for part: Array in [["engine", "engine_" + str(t[0]), "truck_engine_loop"], ["run", t[1], "track_clatter_loop"]]:
		var p: AudioStreamPlayer3D = s[part[0]]
		p.stream = audio.looped(part[1] if audio.has_sound(part[1]) else part[2])
		p.volume_db = -80.0
		p.play(randf() * 2.0)


func _run(s: Dictionary, dt: float, ear: Vector3, ear_vel: Vector3, inside: bool) -> void:
	var v: VehicleBrain = s["v"]
	var t: Array = SoundTable.VEHICLES[v.kind]
	var e: Array = SoundTable.ENGINES[t[0]]
	var top: float = maxf(float(v.stat("max_speed")), 1.0)
	var speed := absf(v.speed)
	var acc := (speed - float(s["last"])) / maxf(dt, 0.001)
	s["last"] = speed
	# how hard it pulls: the player's foot, else what the driver must be asking for
	var asked := clampf(0.25 * speed / top + acc / maxf(float(v.stat("accel")), 0.5) * 0.8, 0.0, 1.0)
	if v.by_hand:
		asked = maxf(asked, absf(v.hand.y))
	elif v is TankBrain:
		asked = maxf(asked, absf((v as TankBrain).throttle))
	s["pull"] = lerpf(s["pull"], asked, 1.0 - exp(-dt * 4.0))
	var gears: int = e[3]
	var at := speed / top * gears                   # each gear takes its share of the speed
	var gear: int = s["gear"]
	s["shift"] = maxf(float(s["shift"]) - dt, 0.0)
	if at > gear + 1.0 and gear < gears - 1:
		s["gear"] = gear + 1
		s["shift"] = 0.35                            # the foot comes off while it changes
	elif at < gear - 0.25 and gear > 0:
		s["gear"] = gear - 1
	gear = s["gear"]
	var idle: float = e[1]
	var full: float = e[2]
	var rpm := lerpf(idle, full, clampf(at / (gear + 1.0), 0.0, 1.0)) if speed > 0.3 else idle + (full - idle) * 0.35 * float(s["pull"])
	rpm = maxf(rpm, idle + (full - idle) * 0.30 * float(s["pull"]))
	var pull: float = float(s["pull"]) * (1.0 if s["shift"] <= 0.0 else 0.45)
	s["rpm"] = lerpf(s["rpm"], rpm, 1.0 - exp(-dt * (5.0 if gears > 1 else 1.5)))
	var line := ear - v.pos
	var dist := maxf(line.length(), 0.1)
	var c := AircraftSound.SOUND_SPEED
	var bend := 1.0 if inside else (c - clampf(ear_vel.dot(line / dist), -100.0, 100.0)) / (c - (v.forward() * v.speed).dot(line / dist))
	s["doppler"] = lerpf(s["doppler"], bend, 1.0 - exp(-dt * 12.0))
	var eng: AudioStreamPlayer3D = s["engine"]
	var run: AudioStreamPlayer3D = s["run"]
	eng.global_position = v.pos + Vector3.UP
	run.global_position = v.pos
	for p: AudioStreamPlayer3D in [eng, run]:
		p.attenuation_filter_cutoff_hz = minf(SoundTable.air_corner(dist), 1800.0 if inside and v.enclosed() else 20500.0)
	var turns: float = float(s["rpm"]) / float(e[0])
	eng.pitch_scale = clampf(turns * float(s["doppler"]), 0.1, 3.0)
	eng.volume_db = float(t[2]) - 9.0 + 8.0 * pull + 4.0 * clampf((float(s["rpm"]) - idle) / (full - idle), 0.0, 1.0) - (4.0 if inside else 0.0)
	run.pitch_scale = clampf((0.35 + 0.65 * speed / 8.0) * float(s["doppler"]), 0.2, 2.5)
	run.volume_db = -80.0 if speed < 0.15 else float(t[2]) - 7.0 + linear_to_db(clampf(speed / 8.0, 0.02, 1.6)) - (5.0 if t[1] == "tyres" else 0.0)
