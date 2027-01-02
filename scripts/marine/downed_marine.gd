class_name DownedMarine
extends MarineDirector
## The pilot on foot after bailing out, with everything a Marine on foot has (MarineDirector,
## `walking`): AIM through the carbine's sights, RELOAD, grenades, first aid, the RADIO (call a
## vehicle, squad follow / hold, mark a target, a gunship on it) and GET IN for the vehicles of his
## side. On top of that SMOKE for the rescue, how well hidden he is, and GIVE UP. EvadeDirector runs
## the search, the rescue and the end; this is his body, his eyes and his buttons.

var evade: EvadeDirector


## Out of the wreck at `at`, looking `yaw`.
func take_over(e: EvadeDirector, at: Vector3, yaw: float) -> void:
	evade = e
	heli = e.heli
	battle = e.battle
	controls = e.controls
	layer = e.layer
	heli_cam = e.heli_cam
	audio = e.audio
	night = e.night
	obstacle_index = e.obstacle_index
	ground = e.ground
	wingmen = e.get_parent().get_node_or_null("Wingmen") as Wingmen
	set_physics_process(false)            # EvadeDirector steps it
	free_flight = true
	walking = true
	active = true
	class_id = "aircrew"
	state = "walk"
	smokes_left = 2
	squad_follow = true                   # everyone who got out stays round him
	_said["lost"] = true
	_home = Vector3(MapLayout.FOB.x, 0.0, MapLayout.FOB.y)
	ride = VehicleRide.new()
	ride.name = "Ride"
	add_child(ride)
	ride.setup(self)
	marine = MarineBrain.new(battle.soldiers.size(), at, class_id)
	marine.facing = yaw
	marine.airman = e.airman()
	marine.view_yaw = yaw
	battle.squad_of[marine.id] = -99      # nobody's squad: PICK UP and orders leave him alone
	battle.group_of[marine.id] = "Pilot"
	battle._add(marine)
	_take_view()


## The flying view back; what he called or drove goes its own way again.
func stand_down() -> void:
	if not active:
		return
	active = false
	ride.stand_down()
	_give_back_view()


## The on-foot buttons go (the end panel is up); the camera stays where it is until stand_down.
func _on_screen(on: bool) -> void:
	if ui:
		ui.visible = on
		ui.set_process_input(on)
	if battle._label:
		battle._label.visible = not on


func aboard() -> bool:
	return false


## Nobody of ours has a door to walk up to here: the rescue boards him (EvadeDirector).
func _door_distance() -> float:
	return INF


func _check_marine() -> void:
	pass


func _on_action(_id: String) -> void:
	pass


func watches_aircraft() -> bool:
	return cam != null and cam.aircraft != null and is_instance_valid(cam.aircraft)


# --- the screen ----------------------------------------------------------------------------------
func extra_buttons() -> Array:
	var out := [["smoke", "SMOKE %d" % evade.smokes_left, Color(0.55, 0.3, 0.75, 0.75 if evade.smokes_left > 0 else 0.3)]]
	if marine.heal_left > 0.0:
		out.append(["aid", "%.0f S" % marine.heal_left, Color(0.95, 0.65, 0.15, 0.85)])
	elif marine.aid_kits > 0 and marine.aid_needed(battle):
		out.append(["aid", "AID %d" % marine.aid_kits, Color(0.75, 0.16, 0.14, 0.75)])
	return out


func extra_top() -> Array:
	return [["give_up", "GIVE UP", false]]


func extra_press(id: String) -> void:
	match id:
		"smoke":
			evade.pop_smoke()
		"aid":
			_say(marine.first_aid(battle), 2.5)
		"give_up":
			evade.give_up()


func title_line() -> String:
	return "BAILED OUT: HOLD ON AND EVADE"


func transport_line() -> String:
	return evade.rescue_line()


func objective_line() -> String:
	return ""


func squad_line() -> String:
	return evade.with_you_line()


func hidden_line() -> Array:
	var seen := evade.seen_by()
	var c := Sight.hidden(marine)
	var col := Color(1, 0.35, 0.3) if seen > 0 else (Color(0.6, 1, 0.6) if c >= 0.5 else Color(1, 0.85, 0.3))
	var txt := "SEEN BY %d" % seen if seen > 0 else ("HIDDEN" if c >= 0.5 else ("HARD TO SEE" if c >= 0.25 else "EXPOSED"))
	return [txt, col, clampf(c / 0.85, 0.0, 1.0)]


func radio_items() -> Array:
	if ride and ride.riding():
		return _ride_items()
	var out := []
	if battle.motor_pool and battle.motor_pool.vehicles.any(func(v: VehicleBrain) -> bool: return v.team == SoldierBrain.FRIENDLY):
		out.append(["call_vehicle", "CALL A VEHICLE"])
	if evade.out_there() > 0:
		out.append(["stay_here", "EVERYONE: HOLD HERE"] if squad_follow else ["follow_me", "EVERYONE: FOLLOW ME"])
	out.append(["mark", "MARK TARGET (SMOKE %d)" % smokes_left])
	if _gunship_up():
		out.append(["gunship", "GUNSHIP STRIKE ON MY AIM"])
	return out


func hud_marks() -> Array:
	var out := []
	if marine == null or not active:
		return out
	if ride and ride.called:
		out.append({"at": ride.called.pos, "label": ride.called.display_name(), "colour": Color(0.55, 0.85, 1.0)})
	if mark != Vector3.INF and time - mark_t < 90.0:
		out.append({"at": mark, "label": "MARK", "colour": SmokeMarker.RED})
	return out
