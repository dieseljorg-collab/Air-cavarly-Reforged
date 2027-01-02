extends SceneTree
## Headless check of the player's crew as people: names, experience and losses, hits on them, the
## poses of the wounded and dead, the co-pilot taking over, and their calls:
## godot --headless --path . --script res://tests/crew_test.gd

const SAVE := "user://crew_test.json"

var _fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(text: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + text)
	if not ok:
		_fails += 1


func _main() -> void:
	CrewRoster.save_path = SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	_roster()
	_voices()
	await _aircraft()
	await _losses()
	await _gunships()
	await _men()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("ALL OK" if _fails == 0 else "%d FAILED" % _fails)
	quit(1 if _fails else 0)


func _roster() -> void:
	var r := CrewRoster.new(5)
	var names := {}
	var voices := {}
	for m: CrewRoster.Member in r.members.values():
		names[m.last] = true
		voices[m.voice] = true
	_check("three men, three names, three voices", names.size() == 3 and voices.size() == 3)
	var g: CrewRoster.Member = r.members["gunner_l"]
	_check("a new man is a rookie with no skill", g.level() == "ROOKIE" and g.skill() == 0.0)
	var last := 0.0
	var grows := true
	for i in 30:
		g.missions += 1
		grows = grows and g.skill() > last
		last = g.skill()
	_check("every mission makes him better, up to ACE (%.2f)" % last, grows and g.level() == "ACE" and last < 1.0)
	var gone := g.last
	r.lose("gunner_l", "enemy fire")
	_check("killed: off the crew, on the list of the fallen", not r.members.has("gunner_l") and r.fallen[0]["last"] == gone and r.fallen[0]["missions"] == 30)
	r.save()
	var again := CrewRoster.load_or_new()
	_check("the save keeps the crew and the fallen; a rookie has the empty seat",
		again.members["copilot"].last == r.members["copilot"].last and again.fallen[0]["last"] == gone
		and again.members["gunner_l"].missions == 0 and again.members["gunner_l"].last != gone)
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	_check("a broken save gives a new crew", CrewRoster.load_or_new().members.size() == 3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _voices() -> void:
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/crew/voices.json"))
	var names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crew/names.json"))
	var need := ["infantry", "vehicle", "armour", "rpg", "aircraft", "missile_team", "break", "hit", "fight_on",
		"controls", "pilot_hit", "is_dead", "got_one", "target_down", "home"]
	for i in range(1, 13):
		need.append("clock_%d" % i)
	for n: String in names["names"]:
		need.append("name_" + n.to_lower())
	var missing := []
	for v in CrewRoster.VOICES:
		var of: Dictionary = index[v] if index is Array else index[str(v)]
		var length: float = (load("res://audio/crew_voice_%d.ogg" % v) as AudioStream).get_length()
		for k: String in need:
			if not of.has(k) or float(of[k][0]) + float(of[k][1]) > length + 0.05:
				missing.append("%d %s" % [v, k])
	_check("every voice has every line %s" % [missing.slice(0, 5)], missing.is_empty())


func _heli(id: String, at := Vector3(4000, 60, 4000)) -> Helicopter:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	root.add_child(h)
	h.set_process(false)
	h.set_physics_process(false)
	h.fm.reset(at, 0.0)
	h.fm.pos = at
	h.global_transform = Transform3D(h.fm.basis, at)
	return h


func _director(h: Helicopter) -> CrewDirector:
	var c := CrewDirector.new()
	root.add_child(c)
	c.set_process(false)
	var b := Battlefield.new()
	b.default_enemies = false
	c.setup(h, b, null)
	h.add_child(b)
	b.set_process(false)
	b.set_physics_process(false)
	b.soldiers.clear()
	return c


func _hurt(h: Helicopter, seat: String, share: float) -> void:
	var z := h.damage.zone(seat)
	h.damage.damage_zone(z, z.max_hp * share)
	for e: Dictionary in h.damage.pop_events():
		h.damage_event.emit(e)


func _pose(h: Helicopter, seconds: float) -> void:
	for i in int(seconds * 30.0):
		h._crew_before()
		h.anim.apply()
		h._crew_after(1.0 / 30.0)


func _aircraft() -> void:
	var h := _heli("uh60")
	await process_frame
	var gl := h.damage.zone("gunner_l")
	_check("both door gunners can be hit", gl != null and h.damage.zone("gunner_r") != null)
	_check("the left one sits on the left, inside the aircraft %s" % gl.center, gl.center.x < -0.3 and gl.center.x > -1.6)
	var ids := []
	for t in h.damage.trace(gl.center + Vector3(-10, 0, 0), Vector3.RIGHT):
		ids.append((t[0] as HeliDamageModel.Zone).id)
	_check("a round from the left meets him %s" % [ids], ids.has("gunner_l"))
	var rounds := 0
	while h.damage.crew_state("gunner_l") < 2 and rounds < 400:
		h.damage.apply_round(gl.center + Vector3(-10, 0, 0), Vector3.RIGHT, 12.0)
		rounds += 1
	_check("rifle rounds at him kill him (%d)" % rounds, rounds >= 2 and rounds < 60)
	h.damage.pop_events()
	h.damage.reset()
	_check("a reset patches everyone up", h.damage.crew_bits() == 0)

	# poses: the pilot's figure
	for id: String in ["pilot", "copilot"]:
		var f: CrewFigure = h.crew_figures.get(id)
		_check("%s has a figure with two arms" % id, f != null and f._arms.size() == 2)
		var rest := f.body.transform
		var arms := []
		for a: Dictionary in f._arms:
			arms.append((a["up"] as Node3D).transform)
		var len0: float = f._arms[0]["lo"].position.length()
		_pose(h, 0.5)
		_check("%s fit: sits as the aircraft has him" % id, f.body.transform.is_equal_approx(rest) and not f.bent())
		_hurt(h, id, 0.5)
		_pose(h, 4.0)
		var hurt := f.body.transform.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion())
		_check("%s wounded: hunched (%.2f rad)" % [id, hurt], hurt > 0.1 and hurt < 0.6)
		_pose(h, 20.0)
		var drift := absf(f._arms[0]["lo"].position.length() - len0)
		var reach: float = (f._arms[0]["up"] as Node3D).position.distance_to((arms[0] as Transform3D).origin)
		_check("%s: his arms stay on their shoulders (%.2f m)" % [id, reach], drift < 0.001 and reach < 0.35)
		_hurt(h, id, 1.0)
		_pose(h, 5.0)
		var dead := f.body.transform.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion())
		_check("%s dead: slumped much further (%.2f rad)" % [id, dead], dead > hurt + 0.15)
		h.damage.reset()
		_pose(h, 6.0)
		_check("%s back at the base: sits straight again" % id, not f.bent() and f.body.transform.is_equal_approx(rest))

	# a door gunner
	var g: DoorGunner = h.guns.guns["L"]
	var bullets := Bullets.new()
	root.add_child(bullets)
	_hurt(h, "gunner_l", 0.5)
	_pose(h, 0.1)
	_check("wounded he still works the gun", g.crew_state == 1 and g.manned())
	g.update(0.02, true, Vector3.ZERO, bullets)
	_check("and fires", g.firing)
	_hurt(h, "gunner_l", 1.0)
	_pose(h, 0.1)
	for i in 60:
		g.update(0.03, true, Vector3.ZERO, bullets)
	_check("dead he doesn't", not g.manned() and not g.firing)
	_check("co-op and replays get it in two bits a seat", h.crew_bits() == 2 << 4)
	h.remote_crew = 1 | 2 << 6
	_pose(h, 0.2)
	_check("another phone's bits set the figures", h.crew_figures["pilot"].state == CrewFigure.State.WOUNDED and (h.guns.guns["R"] as DoorGunner).crew_state == 2)
	h.remote_crew = -1

	# the co-pilot takes over
	h.damage.reset()
	_hurt(h, "pilot", 0.7)
	_check("a badly hurt pilot hands over to the co-pilot", h.damage.flying == "copilot" and h.damage.takeover_left > 0.0)
	h.damage.reset()
	_hurt(h, "copilot", 2.0)
	_hurt(h, "pilot", 0.7)
	_check("with nobody to take it he flies on", h.damage.flying == "pilot")
	_hurt(h, "pilot", 2.0)
	_check("both dead: nobody flies, no gunner takes the stick", h.damage.flying == "")
	bullets.queue_free()
	h.queue_free()
	await process_frame


func _losses() -> void:
	var h := _heli("uh60")
	await process_frame
	var c := _director(h)
	var r := c.roster
	var left: CrewRoster.Member = r.members["gunner_l"]
	var right: CrewRoster.Member = r.members["gunner_r"]
	var co: CrewRoster.Member = r.members["copilot"]
	_check("their names are on the hit zones", h.damage.zone("gunner_l").name == left.title())

	# threats by the clock, called by the one who looks that way
	_check("the clock", c.clock_to(h.global_position + Vector3(0, 0, -100)) == 12 and c.clock_to(h.global_position + Vector3(100, 0, 0)) == 3
		and c.clock_to(h.global_position + Vector3(-100, 0, 0)) == 9 and c.clock_to(h.global_position + Vector3(0, 0, 100)) == 6)
	c._time = 100.0
	var e := SoldierBrain.new(900, SoldierBrain.ENEMY, h.global_position + Vector3(-200, -60, 0))
	c.battle.soldiers.append(e)
	var spoke := c.look_out()
	_check("the left gunner calls a man at nine o'clock: %s" % c.line, spoke and c.line.begins_with(left.last.to_upper()) and "9 O'CLOCK" in c.line)
	_check("and not twice", not c.look_out())
	c.battle.soldiers.append(SoldierBrain.new(901, SoldierBrain.ENEMY, h.global_position + Vector3(700, -60, 0)))
	_check("a rookie doesn't see a man 700 m off", not c.look_out())
	right.missions = 40
	_check("an ace does: %s" % c.line, c.look_out() and c.line.begins_with(right.last.to_upper()))

	# killed
	_hurt(h, "gunner_l", 2.0)
	_check("the left gunner is dead: gone from the roster", not r.members.has("gunner_l") and r.fallen.size() == 1 and r.fallen[0]["last"] == left.last)
	_check("another man says so: %s" % c.line, left.last.to_upper() in c.line and "DEAD" in c.line)
	c.battle.soldiers.append(SoldierBrain.new(902, SoldierBrain.ENEMY, h.global_position + Vector3(-150, -60, 0)))
	c._time += 60.0
	_check("nobody watches the left now", not c.look_out())
	c.step(0.1)
	_check("the seat stays empty in the air", c.member("gunner_l") == null and not r.members.has("gunner_l"))
	h.damage.zone("gunner_l").hp = h.damage.zone("gunner_l").max_hp     # the ground crew was here
	c.step(0.1)
	_check("back at the base a rookie climbs in", c.member("gunner_l") != null and r.members["gunner_l"].missions == 0
		and h.damage.zone("gunner_l").name == r.members["gunner_l"].title())

	# a mission home
	var before := co.missions
	c._credit()
	_check("a mission home counts for everyone aboard", co.missions == before + 1 and r.members["gunner_l"].missions == 1)

	# crashes
	h.fm.crashed = true
	h.fm.worst_impact = 40.0
	for i in 40:
		h._crash_crew()
	_check("a bad enough crash kills: %s" % c.crash_note, not c.empty.is_empty() and "killed" in c.crash_note)
	_check("all of the fallen are remembered as lost in a crash", r.fallen[0]["how"] == "crash")
	h.fm.crashed = false
	h.damage.reset()
	h.was_reset.emit()
	_check("after the restart the crew is complete", r.members.size() == 3 and c.empty.is_empty() and c.crash_note == "")

	# training
	c.counts = false
	var n := r.fallen.size()
	_hurt(h, "copilot", 2.0)
	_check("in training nobody is lost for good", r.fallen.size() == n and r.members.has("copilot"))
	c.free()
	h.queue_free()
	await process_frame

	# soft landings hurt nobody, hard crashes often kill
	var soft := Battlefield.crash_severity(3.0, false, false)
	var hard := Battlefield.crash_severity(30.0, false, false)
	print("crash odds (killed, hurt): 3 m/s %s, 12 m/s %s, 30 m/s %s" % [soft, Battlefield.crash_severity(12.0, false, false), hard])
	_check("a soft crash kills few, a hard one many", soft.x < 0.1 and hard.x > 0.4)


func _gunships() -> void:
	for id: String in ["ah64", "mi35", "ah1z", "uh1b", "ch47", "mi8", "bo105", "ch53", "gazelle", "ah6", "uh1y", "mi17"]:
		var h := _heli(id)
		await process_frame
		var has := []
		for s: String in HeliDamageModel.CREW_SEATS:
			if h.damage.zone(s):
				has.append(s)
				_hurt(h, s, 2.0)
		_pose(h, 2.0)
		var ok := true
		for f: CrewFigure in h.crew_figures.values():
			ok = ok and f.bent()
		_check("%s: seats %s, figures %s all slump" % [id, has, h.crew_figures.keys()], ok and h.crew_figures.has("pilot") == h.damage.zones.any(func(z: HeliDamageModel.Zone) -> bool: return z.id == "pilot"))
		h.queue_free()
		await process_frame


## The men drawn over the simple figures (CrewMan): one in every seat, fists on the controls and boots on the pedals
## through the whole travel, hidden and shown with their figure, arms and legs left in the first-person view.
func _men() -> void:
	for id: String in ["uh60", "uh1b", "uh1y", "ch47", "ch53", "c130", "ah64", "ah1z", "bo105", "mi8", "mi17", "gazelle_dg", "mi35", "ah6", "mi24v", "mi2", "mi6", "ah1f", "su25"]:
		var h := _heli(id)
		await process_frame
		var pilots := 0
		var gunners := 0
		var hand := 0.0
		var foot := 0.0
		for v: float in [0.5, 0.0, 1.0]:
			for c: String in ["Collective", "Cyclic_Pitch", "Cyclic_Roll", "Pedals"]:
				h.anim.set_value(c, v)
			h.anim.apply()
			pilots = 0
			gunners = 0
			for m: CrewMan in h.crew_men:
				m.update(0.1, Vector3.UP, true)
				if m.still:
					pilots += 1
					continue
				if m.gunner:
					gunners += 1
					for s: String in ["L", "R"]:
						var grip := m.gunner.pitch_node.global_transform * (DoorGunner.GRIP_L if s == "L" else DoorGunner.GRIP_R)
						hand = maxf(hand, _fist(m, s).distance_to(grip))
					continue
				pilots += 1
				for s: String in ["L", "R"]:
					var a: Dictionary = m._arms[s]
					hand = maxf(hand, _fist(m, s).distance_to((a["lo"] as Node3D).global_transform * (a["end"] as Vector3)))
					var l: Dictionary = m._legs[s]
					foot = maxf(foot, _joint(m, "foot_" + s).distance_to((l["lo"] as Node3D).global_transform * (l["end"] as Vector3)))
		_check("%s: %d pilots, %d gunners, fists within %.3f m, boots within %.3f m" % [id, pilots, gunners, hand, foot],
			(pilots > 0 or id == "su25") and gunners == (2 if id in ["uh60", "uh1b", "uh1y", "ch47", "mi8", "mi17", "gazelle_dg"] else 0) and hand < 0.05 and foot < 0.06)
		if pilots and not h.crew_men[0].still:
			var me: CrewMan = h.crew_men.filter(func(m: CrewMan) -> bool: return m._body and m._body.name == h.def.cockpit_hide[0])[0]
			me._body.visible = false
			var inside := not me.near.visible and me.limbs.visible
			me._body.visible = true
			_check("%s: in his seat you see your arms and legs only" % id, inside and me.near.visible and not me.limbs.visible and me._body.layers == 0)
			h.set_crew_out(["pilot"])
			_check("%s: bailed out the seat is empty" % id, not me.near.visible and not me.limbs.visible)
			h.set_crew_back()
			_check("%s: and taken again" % id, me.near.visible)
		h.queue_free()
		await process_frame


func _joint(m: CrewMan, bone: String) -> Vector3:
	return m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(bone)).origin


## The middle of his closed hand.
func _fist(m: CrewMan, s: String) -> Vector3:
	var i := m.skel.find_bone("hand_" + s)
	var side := 1.0 if s == "L" else -1.0
	var turn := m.skel.get_bone_global_pose(i).basis * m.skel.get_bone_global_rest(i).basis.inverse()
	return _joint(m, "hand_" + s) + m.skel.global_transform.basis * (turn * (Vector3(0.055 * side, -0.992, 0.110) * CrewMan.FIST.x + Vector3(-0.998 * side, -0.054, 0.012) * CrewMan.FIST.y))
