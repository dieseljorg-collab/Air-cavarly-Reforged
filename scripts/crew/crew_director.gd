class_name CrewDirector
extends Node
## The player's crew as people (CrewRoster): puts them in the seats of whatever he flies, lets
## them call out threats by the clock ("Vehicle! Nine o'clock!"), passes on how good they are,
## keeps their experience, and takes the dead off the crew for good. Back at the base the wounded
## are patched up (FobService repairs their zones) and rookies fill the empty seats.
##
## Looks at the aircraft and the battle, nothing calls into it. Not for the AI crew that flies the
## player as a Marine, and in training nobody's death counts.

const LOOK_EVERY := 0.5
const CALL_GAP := 5.0                # s between two threat calls
const SAME_GAP := 30.0               # s before the same kind of threat from the same side is called again
const SPOT_NEAR := 320.0             # m a rookie makes out a man at; an ace sees SPOT_MORE further
const SPOT_MORE := 480.0
const SORTIE_TIME := 60.0            # s in the air and
const SORTIE_AWAY := 600.0           # m from the base make a mission
const LINE_TIME := 3.0
const SEAT_NAMES := {"copilot": "CO-PILOT", "gunner_l": "LEFT DOOR GUN", "gunner_r": "RIGHT DOOR GUN"}

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var roster: CrewRoster
var voice: CrewVoice
var mission: MissionDirector
## Training: nobody is lost and nothing is saved.
var counts := true
## The game stands still while MY CREW is open (not in co-op).
var pause_in_panel := true
## What the crew said last, for CrewHud.
var line := ""
var line_left := 0.0
## Seats empty until the next stop at the base (seat -> true).
var empty := {}
## What happened to the crew in this crash, for the crash panel.
var crash_note := ""

var _layer: CanvasLayer
var _warner: VoiceWarnings           # the cockpit's own voice, where there is one
var _panel: CrewPanel
var _look_t := 0.0
var _call_t := 0.0
var _called := {}                    # threat key or "kind:clock" -> time
var _time := 0.0
var _air_t := 0.0
var _away := false
var _mission_done := false
var _dirty := false
var _save_t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(h: Helicopter, b: Battlefield, c: TouchControls, layer: CanvasLayer = null, audio: GameAudio = null) -> void:
	heli = h
	battle = b
	controls = c
	_layer = layer
	if roster == null:
		roster = CrewRoster.load_or_new()
	voice = CrewVoice.new()
	voice.name = "CrewVoice"
	add_child(voice)
	if audio:
		audio.crew_speaks = true
		voice.busy = audio.radio_busy
		_warner = audio.voice
	heli.damage_event.connect(_on_damage_event)
	heli.aircraft_changed.connect(_new_aircraft)
	heli.was_reset.connect(_new_aircraft)
	heli.missile_warned.connect(_on_missile)
	if heli.guns and heli.guns.crew:
		heli.guns.crew.scored.connect(_on_scored)
	if controls:
		controls.action.connect(func(id: String) -> void:
			if id == "roster":
				open_panel())
	if layer:
		var hud := CrewHud.new()
		hud.director = self
		layer.add_child(hud)
		layer.move_child(hud, 0)
	_new_aircraft()


func _exit_tree() -> void:
	if _dirty and counts:
		roster.save()


# --- who sits where -------------------------------------------------------------------------
## The player's own crew fly now (not the Marines' AI pilots).
func on_duty() -> bool:
	return heli != null and heli.damage != null and not heli.autopilot.is_valid() and not heli.crew_out.has("copilot") \
		and not heli.crew_out.has("gunner_l")


## The crew member in this seat, or null: no such seat here, or he was killed.
func member(seat: String) -> CrewRoster.Member:
	if heli.damage.zone(seat) == null or empty.has(seat):
		return null
	return roster.members.get(seat)


## Aboard and alive, fit or wounded.
func aboard() -> Array:
	var out := []
	for s: String in CrewRoster.SEATS:
		if member(s) and heli.damage.crew_state(s) < 2:
			out.append(member(s))
	return out


## Another aircraft or a restart: everyone is well again and the empty seats are taken.
func _new_aircraft() -> void:
	_fill_seats()
	_air_t = 0.0
	_away = false
	crash_note = ""
	_seat()


func _fill_seats() -> void:
	for s: String in empty.keys():
		if not roster.members.has(s):
			var m := roster.recruit(s)
			_dirty = true
			if controls:
				controls.show_message("%s %s JOINS YOUR CREW: %s, %s" % [m.rank(), m.last.to_upper(), SEAT_NAMES[s], m.level()], 3.5)
	empty.clear()


## Names on the hit zones (warnings and messages use them) and skills on the guns and controls.
func _seat() -> void:
	for s: String in CrewRoster.SEATS:
		var z := heli.damage.zone(s)
		var m: CrewRoster.Member = roster.members.get(s)
		if z == null or m == null:
			continue
		z.name = m.title()
		if s == "copilot":
			z.params = z.params.duplicate()
			z.params["takeover_s"] = lerpf(2.8, 1.0, m.skill())
	var g := heli.guns.crew if heli.guns else null
	if g:
		for side: String in heli.guns.guns:
			var m := member(heli.gun_seat(side))
			if m:
				g.skill[side] = m.skill()
	# people, not airframe: the player's own crew take fewer hits than the JSON's 100
	for s: String in ["pilot", "copilot"]:
		var z := heli.damage.zone(s)
		if z and z.max_hp > PILOT_HP:
			z.hp = z.hp / z.max_hp * PILOT_HP
			z.max_hp = PILOT_HP


const PILOT_HP := 60.0


# --- every step ------------------------------------------------------------------------------
func _process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	if not on_duty():
		return
	_time += dt
	line_left = maxf(0.0, line_left - dt)
	if controls:
		if aboard().is_empty() and empty.is_empty():
			controls.hidden_buttons["roster"] = true
		else:
			controls.hidden_buttons.erase("roster")
	_sortie(dt)
	if heli.fm.crashed:
		_show_note()
		return
	# the ground crew healed the seat of a man who was killed: his replacement climbs in
	for s: String in empty.keys():
		if heli.damage.crew_state(s) < 2:
			_fill_seats()
			_seat()
			break
	if mission and mission.logic and not _mission_done and mission.logic.result == MissionLogic.Result.SUCCESS:
		_mission_done = true
		_credit()
	_call_t -= dt
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = LOOK_EVERY
		if _call_t <= 0.0 and not heli.fm.on_ground:
			look_out()
	_save_t -= dt
	if _dirty and _save_t <= 0.0:
		_save_t = 15.0
		_dirty = false
		if counts:
			roster.save()


## A mission: in the air for a while, away from the base, and home again.
func _sortie(dt: float) -> void:
	var fm := heli.fm
	if fm.crashed:
		_air_t = 0.0
		_away = false
		return
	var from_base := Vector2(fm.pos.x - MapLayout.FOB.x, fm.pos.z - MapLayout.FOB.y).length()
	if not fm.on_ground:
		_air_t += dt
		_away = _away or from_base > SORTIE_AWAY
	elif _away and _air_t > SORTIE_TIME and heli.is_landed() and from_base < FobService.RADIUS + (FobService.PLANE_RADIUS if heli.def.plane else 0.0):
		_credit()
		var crew := aboard()
		if not crew.is_empty():
			var m: CrewRoster.Member = crew[_rng.randi() % crew.size()]
			_say(m, ["home"], "GOOD TO BE HOME")


## Everyone who came through gets the mission.
func _credit() -> void:
	_air_t = 0.0
	_away = false
	for m: CrewRoster.Member in aboard():
		var was := m.level()
		m.missions += 1
		if m.level() != was and controls:
			controls.show_message("%s IS NOW %s" % [m.title(), m.level()], 3.0)
	if counts:
		roster.save()
	_dirty = false
	_seat()


# --- the look-out ------------------------------------------------------------------------------
## Where `at` is by the clock, 12 = the nose.
func clock_to(at: Vector3) -> int:
	var d := heli.global_transform.basis.inverse() * (at - heli.global_position)
	var c := int(round(fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0) / 30.0)) % 12
	return 12 if c == 0 else c


## Who watches that way: the gunners their own side, the co-pilot ahead. Null = nobody.
func watcher(clock: int) -> CrewRoster.Member:
	var seat := "copilot"
	if clock >= 2 and clock <= 5:
		seat = "gunner_r"
	elif clock >= 7 and clock <= 10:
		seat = "gunner_l"
	elif clock == 6:
		seat = "gunner_l" if member("gunner_l") and heli.damage.crew_state("gunner_l") < 2 else "gunner_r"
	if heli.damage.zone(seat) == null and clock in [2, 3, 9, 10]:
		seat = "copilot"               # no door gunners here: he looks as far round as he can
	var m := member(seat)
	return m if m and heli.damage.crew_state(seat) < 2 else null


## The threats around, nearest danger first: [{key, kind, pos, d, weight}].
func threats() -> Array:
	var out := []
	var here := heli.global_position
	for b: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if b.lies_in_wait and not b.firing:
			continue
		var kind := "infantry"
		var weight := 1.0
		if b.is_vehicle_gunner():
			var closed := bool(VehicleBrain.KINDS[b.vehicle.kind].get("enclosed", false))
			kind = "armour" if closed else "vehicle"
			weight = 1.8
		elif b.manpads != "":
			kind = "missile_team"
			weight = 2.6
		elif b.role == "rpg":
			kind = "rpg"
			weight = 2.0
		out.append({"key": "s%d" % b.id, "kind": kind, "pos": b.pos + Vector3.UP * 1.4, "d": here.distance_to(b.pos),
			"weight": weight * (1.6 if b.firing else 1.0)})
	for a in battle.air_targets:
		if is_instance_valid(a) and a is Helicopter and not (a as Helicopter).fm.crashed:
			var p := (a as Helicopter).aim_point()
			out.append({"key": "a%d" % a.get_instance_id(), "kind": "aircraft", "pos": p, "d": here.distance_to(p), "weight": 4.0})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["d"] / x["weight"] < y["d"] / y["weight"])
	return out


## Look round once and call out the worst thing nobody has called yet. True if someone spoke.
func look_out() -> bool:
	if battle == null:
		return false
	var checked := 0
	for t: Dictionary in threats():
		if _called.has(t["key"]):
			continue
		var clock := clock_to(t["pos"])
		var m := watcher(clock)
		if m == null:
			continue
		var big: float = {"infantry": 1.0, "rpg": 1.0, "missile_team": 1.0, "aircraft": 4.0}.get(t["kind"], 1.7)
		if float(t["d"]) > (SPOT_NEAR + SPOT_MORE * m.skill()) * big:
			continue
		var sort := "%s:%d" % [t["kind"], clock]
		if _time - float(_called.get(sort, -INF)) < SAME_GAP:
			continue
		checked += 1
		if checked > 4:
			break                       # the walls between are costly to check
		if not CombatMath.has_los(heli.global_position, t["pos"], battle.obstacles):
			continue
		_called[t["key"]] = _time
		for near in [-1, 0, 1]:
			_called["%s:%d" % [t["kind"], posmod(clock + near - 1, 12) + 1]] = _time
		_call_t = CALL_GAP
		var words: String = {"infantry": "INFANTRY", "vehicle": "VEHICLE", "armour": "ARMOR", "rpg": "RPG TEAM",
			"aircraft": "ENEMY AIRCRAFT", "missile_team": "MISSILE TEAM"}[t["kind"]]
		_say(m, [t["kind"], "clock_%d" % clock], "%s, %d O'CLOCK, %d M" % [words, clock, int(round(float(t["d"]) / 50.0)) * 50])
		return true
	return false


func _say(m: CrewRoster.Member, keys: Array, text: String, urgent := false) -> void:
	voice.say(m.voice, keys, urgent)
	line = "%s: %s" % [m.last.to_upper(), text]
	line_left = LINE_TIME


# --- hits and losses -----------------------------------------------------------------------------
## Somebody aboard who can talk, not `but`.
func _speaker(but := "") -> CrewRoster.Member:
	for m: CrewRoster.Member in aboard():
		if m.seat != but:
			return m
	return null


func _on_missile() -> void:
	if not on_duty() or (_warner and _warner.calls_missiles()):
		return
	var m := _speaker()
	if m and _time - float(_called.get("break", -INF)) > 4.0:
		_called["break"] = _time
		voice.say(m.voice, ["break"], true)


func _on_scored(side: String) -> void:
	if not on_duty():
		return
	var m := member(heli.gun_seat(side))
	if m == null:
		return
	m.kills += 1
	_dirty = true
	if _time - float(_called.get("scored", -INF)) > 12.0:
		_called["scored"] = _time
		_say(m, ["target_down" if _rng.randf() < 0.5 else "got_one"], "TARGET DOWN")


func _on_damage_event(e: Dictionary) -> void:
	if not on_duty():
		return
	var seat := String(e.get("zone", ""))
	match String(e["type"]):
		"crew_wounded":
			var m := member(seat)
			if m:
				m.wounds += 1
				_dirty = true
				_say(m, ["hit"] if _rng.randf() < 0.5 else ["fight_on"], "I'M HIT!", true)
				_note(m.title() + " wounded")
			elif seat == "pilot":
				var o := _speaker()
				if o:
					_say(o, ["pilot_hit"], "THE PILOT IS HIT!", true)
		"crew_killed":
			var m: CrewRoster.Member = roster.members.get(seat)
			if m and not empty.has(seat) and seat in CrewRoster.SEATS:
				_lost(m)
			elif seat == "pilot":
				var o := _speaker()
				if o:
					_say(o, ["pilot_hit"], "THE PILOT IS HIT!", true)
		"takeover":
			var m := member(seat)
			if m:
				_say(m, ["controls"], "I HAVE THE CONTROLS", true)


## He got out of the wreck with the player and was killed on the ground (EvadeDirector).
func killed_on_foot(seat: String) -> void:
	var m := member(seat)
	if m:
		_lost(m, "on the ground")


func _lost(m: CrewRoster.Member, how := "") -> void:
	empty[m.seat] = true
	_note(m.title() + " killed")
	if counts:
		roster.lose(m.seat, how if how != "" else ("crash" if heli.fm.crashed else "enemy fire"))
		roster.save()
	var o := _speaker(m.seat)
	if o:
		_say(o, ["name_" + m.last.to_lower(), "is_dead"], "%s IS DEAD!" % m.last.to_upper(), true)


func _note(text: String) -> void:
	if heli.fm.crashed:
		crash_note += ("" if crash_note == "" else ", ") + text


## The crash panel says what became of them.
func _show_note() -> void:
	if controls == null or controls.crash_dialog.is_empty() or controls.crash_dialog.get("evade", false):
		return
	var note := "Crew: " + (crash_note if crash_note != "" else "everyone made it")
	if aboard().is_empty() and crash_note == "" or controls.crash_dialog.get("crew", "") == note:
		return
	var d := controls.crash_dialog.duplicate()
	d["crew"] = note
	controls.crash_dialog = d


# --- MENU > CREW > MY CREW ------------------------------------------------------------------------
func open_panel() -> void:
	if _panel or _layer == null:
		return
	_panel = CrewPanel.new()
	_panel.director = self
	_layer.add_child(_panel)
	if controls:
		controls.menu_open = false
	var hold := pause_in_panel
	if hold:
		get_tree().paused = true
	_panel.pressed.connect(func(_id: String) -> void:
		_panel.queue_free()
		_panel = null
		if hold:
			get_tree().paused = false)
