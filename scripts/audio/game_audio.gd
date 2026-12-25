class_name GameAudio
extends Node
## Every sound in the game: the helicopter (rotor, turbines, wind), the door guns, the ground
## fight (rifles, machine guns, snipers, RPGs, explosions), hits on the airframe, cockpit
## warnings and radio chatter from the squad.
##
## It only listens: other scripts never call it. It reads the helicopter's state each frame and
## connects to signals on the Helicopter and the Battlefield, so it can be left out (or ported)
## without touching gameplay code. Sounds are in res://audio/, made by tools/audio/make_sounds.py.
##
## Buses (made here at start, all into Master): Aircraft, Weapons, Battle, Radio. Turn one down
## with AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Radio"), -6.0).

const DIR := "res://audio/"
const SPEED_OF_SOUND := 343.0
const VOICES := 14                  # pooled 3D players for one-shot battle sounds
const BLADE_HZ_IN_LOOP := 16.0      # rotor_loop.ogg has 32 slaps in 2 s
const BLADE_HZ_REAL := 17.2         # UH-60: 4 blades at 258 rpm

## Squad message (part of the on-screen text) -> radio line.
const SAY_TO_RADIO := {
	"TROOPS OUT": "radio_troops_out",
	"ROPES OUT": "radio_ropes_out",
	"SQUAD MOVING OUT": "radio_moving_out",
	"SECURE": "radio_area_secure",
	"PICKUP:": "radio_pickup",
	"DOORS CLOSING": "radio_boarding",
	"LEFT BEHIND": "radio_left_behind",
	"HOVER LOST": "radio_hover_lost",
	"WOUNDED TREATED": "radio_wounded",
	"CLEARED HOT": "radio_smoke_target",
	"TARGET DOWN": "radio_target_down",
	"CREW DOWN": "radio_mayday_crew",
	"WE SEE YOU": "radio_csar_smoke",
	"CREW ABOARD": "radio_csar_aboard",
	"9-LINE MEDEVAC": "radio_medevac_request",
	"GREEN SMOKE OUT": "radio_medevac_smoke",
	"PATIENTS LOADED": "radio_medevac_loaded",
	"AT THE AID STATION": "radio_medevac_delivered",
}

var heli: Helicopter
var battle: Battlefield

var _streams := {}
var _rotor: AudioStreamPlayer3D
var _turbine: AudioStreamPlayer3D
var _start: AudioStreamPlayer3D
var _wind: AudioStreamPlayer
var _guns := {}                     # "L"/"R" -> {loop, spin, was_firing, was_shooting}
var _cannon: AudioStreamPlayer3D     # the Gazelle's 20 mm burst loop
var _pool: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _delayed := []                  # [due_time, stream, position, volume_db, pitch]
var _radio: AudioStreamPlayer
## The crew have voices of their own (CrewDirector): the co-pilot says himself that he has the controls.
var crew_speaks := false
## The warning voice: fires, missiles, the rotor's dangers and fuel.
var voice: VoiceWarnings
var _radio_queue: Array[String] = []
var _alarm: AudioStreamPlayer
var _alarm_left := 0.0
var _time := 0.0
var _cooldown := {}                 # key -> time it may play again
var _engine_was_on := false
var _red_warnings := {}
var _growl: AudioStreamPlayer
var _low_rotor: AudioStreamPlayer       # steady horn while the rotor is slow in the air
var _warn_poll := 0.0
var _radar_tones := {}                # radar warning: rwr_track, rwr_lock -> player
var _friendlies_up := -1
var _rng := RandomNumberGenerator.new()
var _blade_hz_loop := BLADE_HZ_IN_LOOP
var _blade_hz_real := BLADE_HZ_REAL
var _turbine_idle := 0.55
var _remotes: Array[Dictionary] = []   # co-op: other players' aircraft


func setup(h: Helicopter, b: Battlefield) -> void:
	heli = h
	battle = b
	_make_buses()
	_load_streams()

	_aircraft_sounds()
	_wind = AudioStreamPlayer.new()
	_wind.stream = _looped("wind_loop")
	_wind.bus = "Aircraft"
	_wind.volume_db = -80.0
	add_child(_wind)

	if heli.missiles:
		heli.missiles.fired.connect(func(at: Vector3) -> void:
			var key := str(heli.def.sounds.get("missile", "")) if heli.def else ""
			play_at(key, at, 0.0, _rng.randf_range(0.97, 1.03), false))

	if heli.flares:
		heli.flares.dispensed.connect(func(at: Vector3) -> void:
			play_at("flare_pop", at, -2.0, _rng.randf_range(0.92, 1.08), false))
	heli.missile_warned.connect(func() -> void: play_ui("missile_warning", -3.0))

	for i in VOICES:
		var p := _3d("Battle", 14.0)
		p.max_distance = 3000.0
		add_child(p)
		_pool.append(p)

	_radio = AudioStreamPlayer.new()
	_radio.bus = "Radio"
	_radio.finished.connect(_next_radio)
	add_child(_radio)
	voice = VoiceWarnings.new()
	voice.name = "VoiceWarnings"
	add_child(voice)
	voice.setup(heli)
	_alarm = AudioStreamPlayer.new()
	_alarm.bus = "Aircraft"
	_alarm.stream = _looped("warning_loop")
	_alarm.volume_db = -10.0
	add_child(_alarm)
	if _streams.has("low_rotor_horn"):
		_low_rotor = AudioStreamPlayer.new()
		_low_rotor.bus = "Aircraft"
		_low_rotor.stream = _looped("low_rotor_horn")
		_low_rotor.volume_db = -12.0
		add_child(_low_rotor)

	for key: String in ["rwr_track", "rwr_lock"]:
		if _streams.has(key):
			var p := AudioStreamPlayer.new()
			p.bus = "Aircraft"
			p.stream = _looped(key)
			p.volume_db = -14.0 if key == "rwr_track" else -11.0
			add_child(p)
			_radar_tones[key] = p
	heli.radar.new_radar.connect(func() -> void:
		if not heli.autopilot.is_valid():
			play_ui("rwr_new", -10.0))
	heli.hit_taken.connect(_on_hit_taken)
	heli.damage_event.connect(_on_damage_event)
	if battle:
		battle.shot.connect(_on_shot)
		battle.rocket.connect(_on_rocket)
		battle.blast.connect(_on_blast)
		battle.collapsed.connect(_on_collapse)
		battle.said.connect(_on_said)
	heli.aircraft_changed.connect(_aircraft_sounds)
	if heli.rockets:
		heli.rockets.fired.connect(func(at: Vector3) -> void:
			var keys: Array = heli.def.sounds.get("rocket", []) if heli.def else []
			if not keys.is_empty():
				play_at(keys[_rng.randi() % keys.size()], at, 0.0, _rng.randf_range(0.95, 1.05), false))


## The engine, rotor and door-gun sounds of the aircraft flown now (again after a swap at the base).
func _aircraft_sounds() -> void:
	for p in [_rotor, _turbine, _start, _cannon]:
		if is_instance_valid(p):
			p.queue_free()
	_guns.clear()      # their players hung on the old guns, gone with the old model
	var d := heli.def if heli.def else AircraftDef.new()
	_eye_reach = d.cockpit_eye.length() + 1.0 if d.plane else 6.0
	_blade_hz_loop = d.blade_hz_in_loop if _streams.has(d.sounds["rotor"]) else BLADE_HZ_IN_LOOP
	_blade_hz_real = d.blade_hz_real
	_turbine_idle = d.turbine_pitch_idle if _streams.has(d.sounds["turbine"]) else 0.55
	_rotor = _loop_player(_key("rotor", "rotor_loop"), "Aircraft", 30.0, d.rotor_sound_at)
	_turbine = _loop_player(_key("turbine", "turbine_loop"), "Aircraft", 12.0, d.engine_sound_at)
	_start = _3d("Aircraft", 12.0)
	_start.stream = _streams[_key("start", "turbine_start")]
	_start.position = d.engine_sound_at
	heli.add_child(_start)
	if heli.guns and heli.guns.available():
		for side: String in heli.guns.guns:
			var g: DoorGunner = heli.guns.guns[side]
			var loop := _3d("Weapons", 18.0)
			loop.stream = _looped(_key("gun_loop", "minigun_loop"))
			var spin := _3d("Weapons", 8.0)
			g.pitch_node.add_child(loop)
			g.pitch_node.add_child(spin)
			_guns[side] = {"loop": loop, "spin": spin, "was_firing": false, "was_shooting": false}
	# the pilot's fixed cannon (Gazelle) burst loop
	_cannon = null
	if heli.cannon and heli.cannon.fitted() and _streams.has(str(d.sounds.get("cannon_loop", ""))):
		_cannon = _3d("Weapons", 22.0)
		_cannon.stream = _looped(d.sounds["cannon_loop"])
		_cannon.position = d.fixed_gun.get("muzzle", Vector3.ZERO)
		heli.add_child(_cannon)


# --- setup helpers ---------------------------------------------------------------------------
## The aircraft's own sound for `slot` if it is in audio/, else the Black Hawk's `fallback`.
## `allow_none`: an aircraft that names no sound for the slot (an M60 has no spin-up) gets "".
func _key(slot: String, fallback: String, allow_none: bool = false) -> String:
	var k: String = heli.def.sounds.get(slot, fallback) if heli and heli.def else fallback
	if k == "" and allow_none:
		return ""
	return k if _streams.has(k) else fallback
func _make_buses() -> void:
	for bus_name in ["Aircraft", "Weapons", "Battle", "Radio"]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	# the battle is loud and busy: keep it from swamping the aircraft and the radio
	var battle_bus := AudioServer.get_bus_index("Battle")
	if AudioServer.get_bus_effect_count(battle_bus) == 0:
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 4.0
		AudioServer.add_bus_effect(battle_bus, comp)
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(master, lim)
	GameSettings.apply_audio()    # the player's volumes from SETTINGS


func _load_streams() -> void:
	var dir := DirAccess.open(DIR)
	if dir == null:
		push_warning("GameAudio: no %s folder, playing silent" % DIR)
		return
	for f in dir.get_files():
		# exported builds list the .import files, not the .ogg
		var file := f.trim_suffix(".import").trim_suffix(".remap")
		if file.get_extension() == "ogg":
			var key := file.get_basename()
			if not _streams.has(key):
				_streams[key] = load(DIR + file)


func _looped(key: String) -> AudioStream:
	var s: AudioStreamOggVorbis = (_streams[key] as AudioStreamOggVorbis).duplicate()
	s.loop = true
	return s


func _3d(bus: String, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = bus
	p.unit_size = unit
	p.max_db = 3.0
	p.attenuation_filter_cutoff_hz = 6000.0
	p.attenuation_filter_db = -18.0
	p.panning_strength = 0.8
	return p


func _loop_player(key: String, bus: String, unit: float, at: Vector3) -> AudioStreamPlayer3D:
	var p := _3d(bus, unit)
	p.stream = _looped(key)
	p.position = at
	p.max_distance = 4000.0
	p.volume_db = -80.0
	heli.add_child(p)
	return p


# --- other players' aircraft (co-op) -----------------------------------------------------------
## Rotor and turbine sound for another player's helicopter.
func add_remote_aircraft(h: Helicopter) -> void:
	if _streams.is_empty():
		return
	var d := h.def if h.def else AircraftDef.new()
	var rk: String = d.sounds.get("rotor", "rotor_loop")
	var tk: String = d.sounds.get("turbine", "turbine_loop")
	var has_rotor := _streams.has(rk)
	var has_turb := _streams.has(tk)
	var rotor := _3d("Aircraft", 30.0)
	rotor.stream = _looped(rk if has_rotor else "rotor_loop")
	rotor.position = d.rotor_sound_at
	rotor.max_distance = 4000.0
	rotor.volume_db = -80.0
	h.add_child(rotor)
	var turb := _3d("Aircraft", 12.0)
	turb.stream = _looped(tk if has_turb else "turbine_loop")
	turb.position = d.engine_sound_at
	turb.max_distance = 1500.0
	turb.volume_db = -80.0
	h.add_child(turb)
	if h.flares:
		h.flares.dispensed.connect(func(at: Vector3) -> void:
			play_at("flare_pop", at, -2.0, _rng.randf_range(0.92, 1.08), false))
	_remotes.append({"heli": h, "rotor": rotor, "turbine": turb,
		"hz_loop": d.blade_hz_in_loop if has_rotor else BLADE_HZ_IN_LOOP, "hz_real": d.blade_hz_real,
		"idle": d.turbine_pitch_idle if has_turb else 0.55})


func _remote_aircraft() -> void:
	var i := 0
	while i < _remotes.size():
		var r: Dictionary = _remotes[i]
		var h: Helicopter = r["heli"] if is_instance_valid(r["heli"]) else null
		if h == null:
			_remotes.remove_at(i)
			continue
		var fm := h.fm
		var load := clampf(0.55 + 0.45 * fm.collective + 0.25 * clampf(fm.vel.length() / 70.0, 0.0, 1.0), 0.0, 1.2)
		_set_loop(r["rotor"], h.visible and fm.rpm > 0.02, linear_to_db(clampf(fm.rpm * 1.3, 0.0, 1.0) * load),
			maxf(fm.rpm, 0.05) * float(r["hz_real"]) / float(r["hz_loop"]))
		var spool := fm.rpm if fm.engine_on else fm.rpm * 0.6
		var lvl := clampf(spool, 0.0, 1.0)
		var idle: float = r["idle"]
		_set_loop(r["turbine"], h.visible and lvl > 0.01, linear_to_db(lvl) - 4.0, idle + (1.0 - idle) * spool)
		i += 1


# --- every frame -----------------------------------------------------------------------------
func _process(dt: float) -> void:
	if heli == null or _streams.is_empty():
		return
	_time += dt
	_remote_aircraft()
	_aircraft(dt)
	_door_guns()
	if _cannon:
		var on := heli.cannon.firing
		if on and not _cannon.playing:
			_cannon.play(_rng.randf() * 1.5)
		elif not on and _cannon.playing:
			_cannon.stop()
	_play_due()
	_warnings(dt)
	_squad_losses()


## How far the pilot's eye sits from the aircraft's origin, and a bit: a camera closer than that is inside.
var _eye_reach := 6.0


func _aircraft(dt: float) -> void:
	var fm := heli.fm
	var rpm := fm.rpm
	# rotor: blade rate follows rotor RPM; the slap gets heavier with blade loading
	var load := clampf(0.55 + 0.45 * fm.collective + 0.25 * clampf(fm.vel.length() / 70.0, 0.0, 1.0), 0.0, 1.2)
	_set_loop(_rotor, rpm > 0.02, linear_to_db(clampf(rpm * 1.3, 0.0, 1.0) * load), maxf(rpm, 0.05) * _blade_hz_real / _blade_hz_loop)

	# turbines: the start sequence plays once, then the loop takes over as the rotor comes up
	if fm.engine_on and not _engine_was_on and rpm < 0.5 and not fm.crashed:
		_start.play()
	if not fm.engine_on and _start.playing:
		_start.stop()
	_engine_was_on = fm.engine_on
	var power := fm.power_available if fm.engine_on else 0.0
	var spool := rpm if fm.engine_on else rpm * 0.6
	var turb_level := clampf(spool * (0.4 + 0.6 * power), 0.0, 1.0)
	if _start.playing:
		turb_level *= smoothstep(0.6, 1.0, rpm)
	_set_loop(_turbine, turb_level > 0.01, linear_to_db(turb_level) - 4.0, _turbine_idle + (1.0 - _turbine_idle) * spool)

	# wind past the airframe, only worth hearing from inside (cockpit or door gun)
	var cam := get_viewport().get_camera_3d()
	var inside := cam != null and cam.global_position.distance_to(heli.global_position) < maxf(6.0, _eye_reach)
	# (the airspeed, so a strong wind howls round a hovering aircraft too)
	var wind := clampf(((fm.vel - fm.wind_now()).length() - 5.0) / 60.0, 0.0, 1.0) * (1.0 if inside else 0.4)
	_set_2d_loop(_wind, wind > 0.01, linear_to_db(wind) - 6.0, 0.8 + 0.4 * wind)


func _set_loop(p: AudioStreamPlayer3D, on: bool, db: float, pitch: float) -> void:
	if on and not p.playing:
		p.play(_rng.randf() * 1.5)
	elif not on and p.playing:
		p.stop()
	p.volume_db = db
	p.pitch_scale = clampf(pitch, 0.05, 4.0)


func _set_2d_loop(p: AudioStreamPlayer, on: bool, db: float, pitch: float) -> void:
	if on and not p.playing:
		p.play()
	elif not on and p.playing:
		p.stop()
	p.volume_db = db
	p.pitch_scale = pitch


func _door_guns() -> void:
	for side: String in _guns:
		var g: DoorGunner = heli.guns.guns[side]
		var s: Dictionary = _guns[side]
		var loop: AudioStreamPlayer3D = s["loop"]
		var spin: AudioStreamPlayer3D = s["spin"]
		var shooting := g.firing and g.spin > 0.98
		var up := _key("gun_spinup", "minigun_spinup", true)
		var down := _key("gun_spindown", "minigun_spindown", true)
		if g.firing and not s["was_firing"] and up != "":
			spin.stream = _streams[up]
			spin.play()
		elif not g.firing and s["was_firing"] and down != "":
			spin.stream = _streams[down]
			spin.play()
		if shooting and not loop.playing:
			loop.play(_rng.randf() * 0.9)
		elif not shooting and loop.playing:
			loop.stop()
		s["was_firing"] = g.firing
		s["was_shooting"] = shooting


# --- battle one-shots --------------------------------------------------------------------------
## Play `key` at world position `at`, after the time sound takes to reach the listener.
func play_at(key: String, at: Vector3, db: float = 0.0, pitch: float = 1.0, delayed: bool = true) -> void:
	if not _streams.has(key):
		return
	var wait := 0.0
	var cam := get_viewport().get_camera_3d()
	if delayed and cam:
		wait = cam.global_position.distance_to(at) / SPEED_OF_SOUND
	_delayed.append([_time + wait, _streams[key], at, db, pitch])


func _play_due() -> void:
	var i := 0
	while i < _delayed.size():
		var d: Array = _delayed[i]
		if d[0] <= _time:
			_voice(d[1], d[2], d[3], d[4])
			_delayed.remove_at(i)
		else:
			i += 1


func _voice(stream: AudioStream, at: Vector3, db: float, pitch: float) -> void:
	# take a free player, or steal the oldest one in the ring
	var p: AudioStreamPlayer3D = null
	for k in VOICES:
		var c := _pool[(_next_voice + k) % VOICES]
		if not c.playing:
			p = c
			break
	if p == null:
		p = _pool[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	p.stream = stream
	p.global_position = at
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func _on_shot(at: Vector3, role: String, team: int) -> void:
	var pitch := _rng.randf_range(0.93, 1.07)
	match role:
		"machine_gunner": play_at("mg_shot", at, 0.0, pitch)
		"sniper": play_at("sniper_shot", at, 2.0, pitch)
		"cannon": play_at("explosion_%d" % _rng.randi_range(0, 1), at, 3.0, pitch * 1.35)      # a tank gun
		"grad": play_at("rpg_launch", at, 6.0, pitch * 0.72)
		_: play_at("rifle_%d" % _rng.randi_range(0, 2), at, -2.0, pitch)
	if team == SoldierBrain.ENEMY:
		_contact(at)
		# rounds aimed at the aircraft snap past it now and then
		if not heli.fm.on_ground and at.distance_to(heli.global_position) < 700.0 and _rng.randf() < 0.2:
			var near := heli.global_position + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-3, 3), _rng.randf_range(-6, 6))
			play_at("bullet_crack", near, -4.0, _rng.randf_range(0.9, 1.1), false)


func _on_rocket(at: Vector3, team: int) -> void:
	play_at("rpg_launch", at, 2.0, _rng.randf_range(0.95, 1.05))
	if team == SoldierBrain.ENEMY and at.distance_to(heli.global_position) < 900.0:
		_say_radio("radio_rpg", "rpg", 30.0)


func _on_blast(at: Vector3) -> void:
	play_at("explosion_%d" % _rng.randi_range(0, 1), at, 4.0, _rng.randf_range(0.9, 1.1))


## A wall or building coming down: the blast sound slowed down to a long rumble.
func _on_collapse(at: Vector3, big: bool) -> void:
	if _ready_for("collapse", 0.25):
		play_at("explosion_%d" % _rng.randi_range(0, 1), at, 1.0 if big else -3.0, _rng.randf_range(0.42, 0.5) if big else _rng.randf_range(0.55, 0.65))


func _on_hit_taken(point: Vector3, _zones: Array) -> void:
	play_at("hit_metal_%d" % _rng.randi_range(0, 2), point, -2.0, _rng.randf_range(0.9, 1.15), false)
	_say_radio("radio_taking_hits", "hits", 25.0)


func _contact(at: Vector3) -> void:
	if battle == null:
		return
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.alive() and s.on_ground() and s.pos.distance_to(at) < 500.0:
			_say_radio("radio_contact", "contact", 90.0)
			return


# --- cockpit warnings ------------------------------------------------------------------------
func _on_damage_event(e: Dictionary) -> void:
	var level: int = e["level"]
	var type: String = e["type"]
	if level >= 1 and _ready_for("chime", 1.0):
		play_ui("caution_chime", -6.0)
	match type:
		"fire":
			if not voice.on_duty():
				_say_radio("radio_engine_fire", "fire", 10.0)
		"fire_bottle": play_ui("fire_bottle", -4.0)
		"takeover":
			if not crew_speaks:
				_say_radio("radio_copilot_controls", "takeover", 10.0)
		"uncontrolled", "fuel_out": _say_radio("radio_going_down", "down", 30.0)
		"engine_out", "power_lost": _say_radio("radio_engine_out", "engine_out", 15.0)
		"hyd_fail": _say_radio("radio_hydraulics", "hydraulics", 30.0)
		"tr_jam": _say_radio("radio_tail_jam", "tail_jam", 30.0)
		"bingo":
			if not voice.on_duty():
				_say_radio("radio_bingo", "bingo", 60.0)
		"fuel_low":
			if not voice.on_duty():
				_say_radio("radio_fuel_low", "fuel_low", 60.0)
		"destroyed":
			if String(e["text"]).contains("TAIL ROTOR"):
				_say_radio("radio_tail_rotor", "tail_rotor", 30.0)
			elif String(e["text"]).contains("ROTOR") or String(e["text"]).contains("SEIZED"):
				_say_radio("radio_going_down", "down", 30.0)


## Red warnings sound the warble for two seconds when a new one comes on.
func _warnings(dt: float) -> void:
	var radar := -1 if heli.fm.crashed or heli.autopilot.is_valid() else heli.radar.level()
	for key: String in _radar_tones:
		var p: AudioStreamPlayer = _radar_tones[key]
		var on := radar == (RadarDefence.Level.LOCK if key == "rwr_lock" else RadarDefence.Level.TRACK)
		if on != p.playing:
			p.playing = on
	# the seeker of a jet's missile: a low growl when it sees something, loud when it has it
	if _streams.has("a10_growl"):
		if _growl == null:
			_growl = AudioStreamPlayer.new()
			_growl.bus = "Aircraft"
			_growl.stream = _looped("a10_growl")
			add_child(_growl)
		var tone := heli.weapons.tone() if not heli.fm.crashed and not heli.autopilot.is_valid() else 0.0
		if (tone > 0.0) != _growl.playing:
			_growl.playing = tone > 0.0
		if tone > 0.0:
			_growl.volume_db = lerpf(-24.0, -9.0, tone)
			_growl.pitch_scale = lerpf(0.8, 1.15, tone)
	if _low_rotor:
		var fm := heli.fm
		var low := not fm.on_ground and not fm.crashed and fm.rpm > 0.05 and fm.rpm < 0.9 and not heli.horn_off
		if low and not _low_rotor.playing:
			_low_rotor.play()
		elif not low and _low_rotor.playing:
			_low_rotor.stop()
	_alarm_left -= dt
	if _alarm.playing and (_alarm_left <= 0.0 or heli.fm.crashed):
		_alarm.stop()
	_warn_poll -= dt
	if _warn_poll > 0.0 or heli.damage == null:
		return
	_warn_poll = 0.5
	var now := {}
	for w: Array in heli.damage.warnings(heli.fm):
		if int(w[1]) >= 2:
			var key := String(w[0]).get_slice("  ", 0)      # drop the oil-pressure countdown
			now[key] = true
	for k in now:
		if not _red_warnings.has(k) and not heli.fm.crashed:
			_alarm_left = 2.0
			if not _alarm.playing:
				_alarm.play()
	_red_warnings = now


func play_ui(key: String, db: float = 0.0) -> void:
	if not _streams.has(key):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _streams[key]
	p.bus = "Aircraft"
	p.volume_db = db
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()


# --- radio chatter ---------------------------------------------------------------------------
func _on_said(text: String) -> void:
	for k: String in SAY_TO_RADIO:
		if text.contains(k):
			_say_radio(SAY_TO_RADIO[k], SAY_TO_RADIO[k], 6.0)
			return


func _squad_losses() -> void:
	if battle == null:
		return
	var up := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.alive():
			up += 1
	if _friendlies_up >= 0 and up < _friendlies_up:
		_say_radio("radio_man_down", "man_down", 20.0)
	_friendlies_up = up


func _ready_for(key: String, cooldown: float) -> bool:
	if _time < float(_cooldown.get(key, -1.0)):
		return false
	_cooldown[key] = _time + cooldown
	return true


func _say_radio(line: String, key: String, cooldown: float) -> void:
	if not _streams.has(line) or not _ready_for(key, cooldown):
		return
	if _radio_queue.has(line) or _radio_queue.size() >= 3:
		return
	_radio_queue.append(line)
	if not _radio.playing:
		_next_radio()


## The squad, the base or the warning voice is speaking (CrewVoice waits).
func radio_busy() -> bool:
	return (_radio != null and _radio.playing) or (voice != null and voice.speaking())


func _next_radio() -> void:
	if _radio_queue.is_empty():
		return
	_radio.stream = _streams[_radio_queue.pop_front()]
	_radio.play()
