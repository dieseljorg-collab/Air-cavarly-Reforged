extends SceneTree
## The rotor's dangers for a player (vortex ring, retreating blade stall) and the cockpit's warning voice:
## godot --headless --path . --script res://tests/flight_dangers_test.gd

const DT := 1.0 / 60.0
const HELIS := ["uh60", "uh1b", "uh1y", "ch47", "ch53", "ah64", "ah1z", "mi8", "mi35", "gazelle", "ah6", "bo105"]

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	for id: String in HELIS:
		_vortex(id)
		_fast(id)
	_stall_side()
	_near_ground()
	_computer_pilots()
	_hover_hold()
	await _voice()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _fm(id: String, h := 2000.0, kt := 0.0) -> HeliFlightModel:
	var fm := HandlingProbe._fm(AircraftDef.by_id(id).flight, Vector3(0, h, 0))
	fm.dangers = true
	fm.vel = Vector3(0, 0, -kt / HeliFlightModel.KT)
	fm.collective = 1.0 / fm.max_thrust_ratio
	fm._thrust_frac = fm.collective
	return fm


## Sinking straight down at this rate with whatever lever it takes, for `s` seconds.
func _sink(fm: HeliFlightModel, fpm: float, s: float) -> void:
	var want := -fpm / HeliFlightModel.FT / 60.0
	for i in int(s / DT):
		fm.collective = clampf(1.0 / fm.max_thrust_ratio + (want - fm.vel.y) * 0.15, 0.0, 1.0)
		fm.step(DT)


func _vortex(id: String) -> void:
	print("== %s" % id)
	var fm := _fm(id)
	_sink(fm, 700.0, 20.0)
	_check("a normal vertical descent is safe (%d ft/min, ring %.2f)" % [int(fm.vertical_speed_fpm()), fm.vortex],
		fm.vertical_speed_fpm() < -500.0 and not fm.in_vortex_ring)
	fm = _fm(id)
	fm.vel.y = -0.65 * fm.downwash()
	fm.collective *= 0.6
	var warned := -1.0
	var t := 0.0
	while t < 15.0 and fm.vortex < 0.95:
		fm.step(DT)
		t += DT
		if warned < 0.0 and fm.in_vortex_ring:
			warned = t
	_check("sinking fast into its own wash builds a ring, with a warning first (%.1f s, full at %.1f s)" % [warned, t],
		warned > 0.0 and t < 15.0 and t - warned > 0.8)
	fm.collective = 1.0
	for i in 60 * 5:
		fm.step(DT)
	_check("pulling the lever does not stop it (%d ft/min)" % int(fm.vertical_speed_fpm()), fm.vertical_speed_fpm() < -2000.0)
	var top := fm.pos.y
	t = 0.0
	fm.collective = 0.8 / fm.max_thrust_ratio
	fm.cyclic = Vector2(0, 0.8)
	while t < 20.0 and fm.vortex > 0.05:
		fm.step(DT)
		t += DT
	fm.collective = 1.0
	fm.cyclic = Vector2(0, 0.3)
	while t < 20.0 and fm.vel.y < -1.0:
		fm.step(DT)
		t += DT
	var lost := (top - fm.pos.y) * HeliFlightModel.FT
	_check("lever down and nose forward gets out of it (%.1f s, %d ft lost)" % [t, int(lost)], t < 13.0 and lost < 1000.0)


func _fast(id: String) -> void:
	var fm := _fm(id, 2000.0)
	var integ := [0.0]
	var worst := 0.0
	for i in 60 * 60:
		fm.cyclic = Vector2(0, 1)
		HandlingProbe._hold(fm, 2000.0, integ)
		fm.step(DT)
		worst = maxf(worst, fm._blade_stall)
	_check("level flight at top speed is smooth (%d of %d kt, stall %.2f)" % [int(fm.airspeed_kt()), int(fm.top_speed_kt), worst],
		worst < 0.05 and absf(fm.airspeed_kt() - fm.top_speed_kt) < 10.0)
	fm = _fm(id, 2500.0, float(AircraftDef.by_id(id).flight["top_speed_kt"]) * 1.35)
	var seen := 0.0
	var bank := 0.0
	for i in 60 * 3:
		fm.cyclic = Vector2(0, 1)
		fm.step(DT)
		seen = maxf(seen, fm.blade_stall)
		if absf(fm.bank_deg()) > absf(bank):
			bank = fm.bank_deg()
	_check("far past it a blade stalls (%.2f, bank %d)" % [seen, int(bank)],
		seen > 0.7 and (absf(bank) < 5.0 if fm.TANDEM else signf(bank) == (1.0 if fm.rotor_clockwise else -1.0) and absf(bank) > 15.0))
	fm.collective = 0.7 / fm.max_thrust_ratio
	for i in 60 * 8:
		fm.cyclic = Vector2(0, -0.4)
		fm.step(DT)
	_check("slowing down ends it (%d kt, bank %d)" % [int(fm.airspeed_kt()), int(fm.bank_deg())], fm.blade_stall == 0.0 and absf(fm.bank_deg()) < 5.0)


## Harder work for the blades brings the stall on at a lower speed; so does a slow rotor.
func _stall_side() -> void:
	var fm := _fm("uh60")
	var easy := fm.stall_speed_now(1.0)
	_check("a hard pull stalls it sooner", fm.stall_speed_now(2.0) < easy * 0.9)
	fm.rpm = 0.85
	_check("so does a slow rotor", fm.stall_speed_now(1.0) < easy * 0.9)


func _near_ground() -> void:
	var fm := _fm("uh60", 4.0)
	fm.vel.y = -7.0
	fm.collective = 0.3
	for i in 20:
		fm.step(DT)
	_check("no ring forms in the last few metres", fm.vortex < 0.05)
	fm = _fm("uh60", 500.0)
	fm.engine_on = false
	fm.collective = 0.25
	for i in 60 * 6:
		fm.step(DT)
	_check("nor in an autorotation", not fm.in_vortex_ring and fm.vortex < 0.05)


func _computer_pilots() -> void:
	var a := _fm("uh60")
	a.dangers = false
	a.vel.y = -8.0
	a.collective *= 0.8
	for i in 60 * 5:
		a.step(DT)
	_check("the computer's pilots keep the mild version", a.vortex == 0.0 and a.blade_stall == 0.0)


## AUTO HOVER switched on in the middle of one flies out of it by itself.
func _hover_hold() -> void:
	var fm := _fm("uh60", 140.0)
	fm.vel.y = -9.0
	fm.collective = 0.35
	fm.vortex = 0.8
	var hold := AutoHover.new()
	_check("hover hold engages", hold.engage(fm) == "")
	for i in 60 * 25:
		hold.step(fm, DT)
		fm.step(DT)
	_check("and recovers (%.0f m up, %.1f m/s)" % [fm.pos.y, fm.vel.y], not fm.crashed and not fm.on_ground and fm.vortex < 0.05 and absf(fm.vel.y) < 2.5)


# --- the voice ------------------------------------------------------------------------------------
func _heli(id: String) -> Helicopter:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	root.add_child(h)
	h.set_process(false)
	h.set_physics_process(false)
	h.fm.reset(Vector3(0, 300, 0))
	h.fm.on_ground = false
	h.global_transform = Transform3D(Basis.IDENTITY, h.fm.pos)
	return h


func _speaker(h: Helicopter) -> VoiceWarnings:
	var v := VoiceWarnings.new()
	root.add_child(v)
	v.set_process(false)
	v.setup(h)
	return v


func _listen(v: VoiceWarnings, s: float) -> void:
	for i in int(s / DT):
		v.step(DT)


func _voice() -> void:
	print("== voice")
	GameSettings.voice_warnings = true
	var h := _heli("uh60")
	await process_frame
	var v := _speaker(h)
	var need := ["engine_fire", "engine_1", "engine_2", "engine_3", "engine_4", "engine_left", "engine_right", "missile", "vortex", "blade_stall", "bingo", "fuel_low"]
	for i in range(1, 13):
		need.append("clock_%d" % i)
	var length: float = (load(VoiceWarnings.SOUND) as AudioStream).get_length()
	_check("every line is in the sound file", need.all(func(k: String) -> bool: return v._index.has(k) and float(v._index[k][0]) + float(v._index[k][1]) < length))
	# fuel first, then a missile: the missile cuts in, and the fuel call isn't repeated right away
	h.damage_event.emit({"type": "fuel_low", "text": "FUEL LOW", "level": 2, "zone": ""})
	_listen(v, 0.2)
	h.missile_clock = 3
	h.missile_warned.emit()
	_listen(v, 0.05)
	_check("a missile cuts off a lesser warning", v.said == [["fuel_low"], ["missile", "clock_3"]] and v._now_level == 5)
	_check("the crew wait while it speaks, and leave the missile to it", v.speaking() and v.calls_missiles())
	_listen(v, 4.0)
	_check("then it is quiet", not v.speaking())
	v.said.clear()
	var zone: HeliDamageModel.Zone = h.damage.zones.filter(func(z: HeliDamageModel.Zone) -> bool: return z.system == "engine")[1]
	zone.on_fire = true
	h.damage_event.emit({"type": "fire", "text": zone.name + " FIRE", "level": 2, "zone": zone.id})
	_listen(v, 60.0)
	_check("a fire names the engine and is called three times while it burns %s" % str(v.said),
		v.said == [["engine_fire", "engine_2"], ["engine_fire", "engine_2"], ["engine_fire", "engine_2"]])
	zone.on_fire = false
	v.said.clear()
	h.fm.in_vortex_ring = true
	_listen(v, 1.0)
	h.fm.in_vortex_ring = false
	h.fm.in_blade_stall = true
	_listen(v, 4.0)
	h.fm.in_blade_stall = false
	_check("it calls the vortex ring and the blade stall %s" % str(v.said), v.said == [["vortex"], ["blade_stall"]])
	v.said.clear()
	GameSettings.voice_warnings = false
	h.missile_warned.emit()
	_listen(v, 3.0)
	_check("switched off it says nothing, and the crew call missiles again", v.said.is_empty() and not v.calls_missiles())
	GameSettings.voice_warnings = true
	h.autopilot = func(_dt: float) -> void: pass
	h.missile_warned.emit()
	_listen(v, 3.0)
	_check("nor for the AI crew", v.said.is_empty())
	var jet := _heli("f16")
	await process_frame
	var jv := _speaker(jet)
	jet.missile_warned.emit()
	jet.damage_event.emit({"type": "fuel_low", "text": "FUEL LOW", "level": 2, "zone": ""})
	_listen(jv, 4.0)
	_check("a jet's voice leaves missiles to the tone and the HUD %s" % str(jv.said), jv.said == [["fuel_low"]])
