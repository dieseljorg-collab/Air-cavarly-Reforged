class_name AircraftSound
extends Node3D
## The noise of one aircraft, put together from the parts that make it (SoundTable):
##   helicopter  rotor wash, blade slap, tail rotor, turbines with their gearbox
##   jet         the whine out of the intake, the roar behind it, the afterburner
##   C-130       propellers and turbines
## and played as it reaches the ear: from where the aircraft was when the sound left it (a jet is long past before you
## hear it), with the pitch falling as it goes by, duller and without its high notes from far off, and different from
## in front, from the side and from behind. In the pilot's seat the "Airframe" bus keeps out what the cabin keeps out.
## Reads the aircraft only. GameAudio makes one for the player and one for every other aircraft.

const SOUND_SPEED := 343.0
const STEP := 0.05                 # s between two entries of the trail
const TRAIL := 300                 # entries: 15 s, 5 km
const NEAR := 60.0                 # closer than this the delay can't be heard

var heli: Helicopter
var audio: GameAudio
var own := false                   # the player's aircraft
var layers := {}                   # name -> AudioStreamPlayer3D
var heard_from := Vector3.ZERO     # where the sound that arrives now was made
var doppler := 1.0
var state := {}                    # what the engines were doing then (_now)
var detail := 2                    # 2 every part, 1 the loudest only, 0 silent: GameAudio gives it out by distance
var slap := 0.0                    # how hard the blades slap, 0..1

var built_for := ""

var _table := {}
var _jet := false
var _prop := false
var _pos := PackedVector3Array()   # the trail, a ring
var _states: Array[Dictionary] = []
var _at := PackedFloat64Array()
var _head := -1
var _count := 0
var _t := 0.0
var _power := 0.0                  # the engines behind the levers
var _burner := 0.0
var _torque := 0.0                 # what the rotor takes of its gearbox's limit: how hard the blades and turbines work
var _vel := Vector3.ZERO
var _climb := 0.0
var _last_vel := Vector3.ZERO
var _g := 1.0
var _rng := RandomNumberGenerator.new()


func setup(h: Helicopter, a: GameAudio, players: bool) -> void:
	heli = h
	audio = a
	own = players
	name = "AircraftSound_" + h.name if not own else "OwnAircraftSound"
	_pos.resize(TRAIL)
	_at.resize(TRAIL)
	_states.resize(TRAIL)
	build()


## The parts for the aircraft it is now (again after a swap at the base).
func build() -> void:
	for p: AudioStreamPlayer3D in layers.values():
		p.queue_free()
	layers.clear()
	_count = 0
	_head = -1
	var d := heli.def if heli.def else AircraftDef.new()
	built_for = d.id
	_jet = d.plane and SoundTable.JETS.has(d.id)
	_prop = d.plane and not _jet
	if _jet:
		_table = SoundTable.JETS[d.id]
		_layer("rotor", "jet_roar", 85.0)
		_layer("turbine", "whine_" + str(_table["whine"]), 40.0)
		if _table["burner"]:
			_layer("burner", "jet_burner", 120.0)
	elif _prop:
		_table = {"reach": 45.0}
		_layer("rotor", "prop_c130", 65.0)
		_layer("turbine", "turbine_t56", 22.0)
	else:
		_table = SoundTable.heli(d.id)
		var who := SoundTable.heli_id(d.id)
		var reach: float = _table["reach"]
		_layer("rotor", "rotor_" + who, reach)
		_layer("slap", "slap_" + who, reach * 1.5)       # it carries for miles
		if not _table.has("no_tail"):
			_layer("tail", "tail_" + who, reach * 0.55)
		_layer("turbine", "turbine_" + who, reach * 0.5)
	var gun := str(_table.get("gun", ""))
	if gun != "" and audio.has_sound(gun):
		_layer("gun", gun, 50.0, "Weapons")


func _layer(part: String, key: String, reach: float, bus := "") -> void:
	var fallback := {"rotor": "rotor_loop", "turbine": "turbine_loop"}
	if not audio.has_sound(key):
		key = fallback.get(part, "")
		if key == "":
			return
	var p := audio.make_3d(("Airframe" if own else "Aircraft") if bus == "" else bus, reach)
	p.stream = audio.looped(key)
	p.set_meta("reach", reach)
	p.max_distance = 6000.0
	p.max_db = 0.0
	p.volume_db = -80.0
	p.attenuation_filter_db = -36.0
	add_child(p)
	layers[part] = p


# --- the trail ------------------------------------------------------------------------------------------------------
## What it is doing now, as far as it can be heard.
func _now(dt: float) -> Dictionary:
	var fm := heli.fm
	var lever := clampf(fm.collective, 0.0, 1.0)
	var alive := fm.engine_on and not fm.crashed
	# with an afterburner the engine is flat out at MIL, and the lever past that only feeds the burner
	var dry := lever
	var lit := 0.0
	if _jet and _table["burner"]:
		dry = minf(lever / PlaneFlightModel.MIL, 1.0)
		if alive and lever > PlaneFlightModel.MIL + 0.01 and _power > 0.8:
			lit = lerpf(0.6, 1.0, (lever - PlaneFlightModel.MIL) / (1.0 - PlaneFlightModel.MIL))
	_power = lerpf(_power, dry if alive else 0.0, 1.0 - exp(-dt * 1.3))
	_burner = lerpf(_burner, lit, 1.0 - exp(-dt * 4.0))
	if not _jet and not _prop:
		var takes := fm.torque
		if takes <= 0.0 and alive and not fm.on_ground:
			takes = fm.steady_torque()       # one that is shown, not flown here
		_torque = lerpf(_torque, clampf(takes, 0.0, 1.3), 1.0 - exp(-dt * 6.0))
	var acc := (fm.vel - _last_vel) / maxf(dt, 0.001)
	_last_vel = fm.vel
	_g = lerpf(_g, clampf((acc + Vector3.UP * 9.81).length() / 9.81, 0.0, 4.0), 1.0 - exp(-dt * 3.0))
	return {"rpm": fm.rpm, "power": _power, "burner": _burner, "torque": _torque, "slap": 0.0 if _jet or _prop else _slapping(fm), "speed": fm.vel.length(),
		"fwd": -heli.global_basis.z, "vel": fm.vel, "on": alive, "fire": layers.has("gun") and heli.cannon != null and heli.cannon.firing,
		"hot": fm.power_available if alive else 0.0}


## Blades slap when they meet the vortex the one before left: sinking at 40 to 90 knots, and in a hard turn or flare,
## when the disc flies through its own wake. Two-bladed rotors also do it flat out, as the tip nears the speed of sound.
func _slapping(fm: HeliFlightModel) -> float:
	if fm.rpm < 0.5:
		return 0.0
	var v := Vector2(fm.vel.x, fm.vel.z).length()
	var sink := -fm.vel.y
	var fast := smoothstep(12.0, 24.0, v) * (1.0 - smoothstep(48.0, 62.0, v))
	var x := fast * smoothstep(0.8, 3.0, sink) * (1.0 - smoothstep(8.0, 13.0, sink))
	x = maxf(x, smoothstep(1.25, 1.9, _g) * smoothstep(12.0, 25.0, v))
	x = maxf(x, fm.vortex * 0.8)
	x = maxf(x, fm.blade_stall * 0.9)
	var always := float(_table.get("always", 0.0))
	if always > 0.25:
		x = maxf(x, smoothstep(42.0, 60.0, v) * 0.8)
	return clampf(maxf(x * float(_table["slap"]), always * (0.5 + 0.5 * minf(_torque, 1.0))), 0.0, 1.0)


func _record(dt: float) -> void:
	state = _now(dt)
	if _count == 0 or _t - _at[_head] >= STEP:
		_head = (_head + 1) % TRAIL
		_count = mini(_count + 1, TRAIL)
		_at[_head] = _t
		_pos[_head] = heli.global_position
		_states[_head] = state


## Finds the entry whose sound arrives at `ear` now, and what was going on then. True if there is one.
func _arriving(ear: Vector3) -> bool:
	if ear.distance_to(heli.global_position) < NEAR:
		heard_from = heli.global_position
		return true
	# newest to oldest: the first that has had the time to get here (halving, since the trail is in order)
	var lo := 0
	var hi := _count - 1
	if _at[_index(hi)] + _pos[_index(hi)].distance_to(ear) / SOUND_SPEED > _t:
		return false                         # its first sound is still on the way
	while lo < hi:
		var mid := (lo + hi) / 2
		var i := _index(mid)
		if _at[i] + _pos[i].distance_to(ear) / SOUND_SPEED <= _t:
			hi = mid
		else:
			lo = mid + 1
	var i := _index(lo)
	var from := _pos[i]
	state = _states[i]
	if lo > 0:                               # between two entries, so that it does not go in steps
		var j := _index(lo - 1)
		var a := _at[i] + from.distance_to(ear) / SOUND_SPEED
		var b := _at[j] + _pos[j].distance_to(ear) / SOUND_SPEED
		from = from.lerp(_pos[j], clampf((_t - a) / maxf(b - a, 0.0001), 0.0, 1.0))
	heard_from = from
	return true


func _index(back: int) -> int:
	return posmod(_head - back, TRAIL)


# --- every frame -----------------------------------------------------------------------------------------------------
## `ear`: where the camera is, `ear_vel` how it moves, `inside`: it is in this aircraft's cockpit or cabin.
func step(dt: float, ear: Vector3, ear_vel: Vector3, inside: bool) -> void:
	_t += dt
	_record(dt)
	var there := _arriving(ear) and heli.is_inside_tree() and (own or heli.visible)
	if not there or detail == 0:
		_hush()
		return
	var fwd: Vector3 = state["fwd"]
	var line := ear - heard_from
	var dist := maxf(line.length(), 0.1)
	var to_ear := line / dist
	# what comes at you is higher, what leaves is lower; both what makes the noise and the ear may move
	var bend := 1.0
	if not inside and (not own or dist > NEAR):
		var c := SOUND_SPEED
		bend = (c - clampf(ear_vel.dot(to_ear), -0.8 * c, 0.8 * c)) / (c - clampf((state["vel"] as Vector3).dot(to_ear), -0.95 * c, 0.75 * c))
	# (your own chase camera swings about: that is not heard)
	doppler = lerpf(doppler, clampf(bend, 0.5, 3.0), 1.0 - exp(-dt * 25.0))
	global_position = heard_from
	var ahead := fwd.dot(to_ear)              # 1 you stand in front of it, -1 behind
	for p: AudioStreamPlayer3D in layers.values():
		p.attenuation_filter_cutoff_hz = SoundTable.air_corner(dist)
		p.unit_size = minf(p.get_meta("reach"), dist)      # close by it is as loud as it is, not louder still
	if _jet:
		_play_jet(dist, ahead, inside)
	elif _prop:
		_play_prop(ahead, inside)
	else:
		_play_heli(dist, ahead, to_ear, inside)
	if layers.has("gun"):
		_part("gun", state["fire"], (-3.0 if inside else 2.0), 1.0 * doppler)


func _play_heli(dist: float, ahead: float, to_ear: Vector3, inside: bool) -> void:
	var rpm: float = state["rpm"]
	var work: float = state["torque"]
	var level := clampf(rpm * 1.3, 0.0, 1.0)
	var load := 0.55 + 0.45 * work + 0.25 * clampf(float(state["speed"]) / 70.0, 0.0, 1.0)
	var tune := maxf(rpm, 0.05) * doppler
	var mix: Array = _table["mix"]
	_part("rotor", rpm > 0.02, _db(level * level * load) + float(mix[0]) + (-3.0 if inside else 0.0), tune)
	# the slap goes out ahead of it and below: under an approaching helicopter it is loudest
	slap = state["slap"]
	var beam := lerpf(-8.0, 1.0, clampf(0.5 + 0.5 * ahead, 0.0, 1.0)) - 3.0 * clampf(to_ear.y, 0.0, 1.0)
	_part("slap", slap > 0.03 and rpm > 0.3 and (detail > 1 or float(_table.get("always", 0.0)) > 0.25), _db(slap * level) + beam + (-5.0 if inside else 0.0), tune)
	if layers.has("tail"):
		_part("tail", rpm > 0.05 and (detail > 1), _db(level * level) + float(mix[1]) - 3.0 - 3.0 * absf(ahead) + (-9.0 if inside else 0.0), tune)
	# gas turbines: they follow the power, loudest from behind; near by they drown the rotor out
	var on: bool = state["on"]
	var spool := rpm if on else rpm * 0.6
	var n1 := 0.6 + 0.4 * clampf(0.35 + 0.65 * work, 0.0, 1.0)
	var turb := clampf(spool * (0.5 + 0.5 * float(state["hot"])), 0.0, 1.0)
	if own and audio._start and audio._start.playing:
		turb *= smoothstep(0.6, 1.0, rpm)
	_part("turbine", turb > 0.01 and (detail > 1 or dist < 250.0), _db(turb) + float(mix[2]) - 4.0 - 5.0 * clampf(ahead, 0.0, 1.0) + (4.0 if inside else 0.0),
		(0.35 + 0.65 * spool) * (0.9 + 0.1 * (n1 - 0.6) / 0.4) * doppler)


func _play_prop(ahead: float, inside: bool) -> void:
	var rpm: float = state["rpm"]
	var bite := 0.45 + 0.55 * float(state["power"])
	# the propellers' noise lies in their own plane: abeam
	_part("rotor", rpm > 0.02, _db(clampf(rpm * 1.2, 0.0, 1.0) * bite) - 5.0 * ahead * ahead, maxf(rpm, 0.05) * doppler)
	_part("turbine", rpm > 0.02, _db(rpm) - 5.0 + 2.0 * ahead + (-4.0 if inside else 0.0), (0.4 + 0.6 * rpm) * doppler)


func _play_jet(dist: float, ahead: float, inside: bool) -> void:
	var rpm: float = state["rpm"]
	var power: float = state["power"]
	var loud: float = _table["loud"]
	# the fan's speed: idle at about two thirds, and the thrust with it
	var fan := rpm * (0.62 + 0.38 * power)
	var push := rpm * (0.10 + 0.90 * power * power)
	# the roar leaves in a cone to the rear, 40 degrees off the exhaust; dead behind it is a little less, in front far less
	var rear := lerpf(-11.0, 0.0, smoothstep(-0.55, 0.65, -ahead)) - 3.5 * smoothstep(0.88, 1.0, -ahead)
	var speedy := clampf(float(state["speed"]) / 250.0, 0.0, 1.0)
	_part("rotor", rpm > 0.05, _db(push) + loud + rear + 3.0 * speedy, float(_table["deep"]) * (0.8 + 0.2 * power) * doppler)
	var front := lerpf(-9.0, 1.0, smoothstep(-0.5, 0.6, ahead))
	_part("turbine", rpm > 0.03 and (detail > 1 or dist < 900.0), _db(clampf(fan, 0.0, 1.0) ** 2) + float(_table.get("whine_db", 0.0)) + front + (2.0 if inside else 0.0), maxf(fan, 0.08) * doppler)
	if layers.has("burner"):
		var lit: float = state["burner"]
		_part("burner", lit > 0.02, _db(lit) + loud + 2.0 + rear + (-1.0 if inside else 0.0), float(_table["deep"]) * doppler)


func _db(x: float) -> float:
	return linear_to_db(maxf(x, 0.0001))


func _part(part: String, on: bool, db: float, pitch: float) -> void:
	var p: AudioStreamPlayer3D = layers.get(part)
	if p == null:
		return
	if on and not p.playing:
		p.play(_rng.randf() * 1.5)
	elif not on and p.playing:
		p.stop()
	p.volume_db = clampf(db, -80.0, 12.0)
	p.pitch_scale = clampf(pitch, 0.05, 4.0)


func _hush() -> void:
	for p: AudioStreamPlayer3D in layers.values():
		if p.playing:
			p.stop()
