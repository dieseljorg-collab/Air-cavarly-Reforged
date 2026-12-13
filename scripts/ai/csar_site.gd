class_name CsarSite
extends Node3D
## Combat search and rescue: a friendly helicopter down at `at`, its crew (some hurt) holding
## by the wreck, and insurgents on their way to get them. The crew radio a MAYDAY, pop violet
## smoke when they see the rescue aircraft come in, and get picked up with PICK UP like anyone
## else. The rescue is complete when every living crew member is aboard the aircraft landed on
## the pad at the base; it fails if they all die.
## Used by the CSAR mission (MissionDefs "csar") and by CsarDirector's random events in free
## flight and the campaign.

signal finished(rescued: int, lost: int)

const SMOKE_RANGE := 900.0           # the crew pop smoke when the aircraft is this close
const SMOKE_GAP := 50.0              # s between smoke grenades
const CALL_RANGE := 250.0            # the crew run for the aircraft landed this close
const PAD_RADIUS := 25.0
const CREW_ROLES := ["rifleman", "rifleman", "rifleman", "medic"]
const HUNTER_ROLES := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper", "rifleman", "machine_gunner"]

var battle: Battlefield
var heli: Helicopter
var controls: TouchControls
var at := Vector3.ZERO
var callsign := "DUSTER 2-1"
var group := "Crew"
var crew: Array[SoldierBrain] = []
var hunters: Array[SoldierBrain] = []
var done := false
var rescued := 0
var _smoke_t := 0.0
var _seen := false                   # the crew have seen the rescue aircraft (first smoke)
var _aboard_said := false
var _hunters_said := false
## Free flight: take the crew off the aircraft once home. A mission leaves them aboard and
## its objectives decide.
var retire_on_pad := true


## Put the wreck, the crew and the hunters on the map. `hunters_from`: metres out the
## insurgents start (they come from the far side, away from the base).
func setup(b: Battlefield, h: Helicopter, c: TouchControls, p_at: Vector2, crew_n := 4, wounded := 2,
		hunter_n := 6, hunters_from := 700.0, bleed := 600.0) -> void:
	battle = b
	heli = h
	controls = c
	at = Vector3(p_at.x, 0, p_at.y)
	at = CombatMath.push_out(at, battle.all_obstacles, 6.0)
	at.y = battle.ground_y(at)
	position = at
	Vegetation.clear_spot(battle, at, 55.0)     # room to land next to the wreck
	_build_wreck()
	battle._spawn_friendly_group({"name": group, "center": Vector2(at.x + 9.0, at.z + 4.0),
		"roles": CREW_ROLES.slice(0, crew_n), "wounded": wounded, "bleed": bleed})
	for s in battle.soldiers:
		if battle.group_of.get(s.id, "") == group and not s in crew:
			crew.append(s)
			s.callsign = "%s crew %d" % [callsign, crew.size()]
	# the insurgents come from the side away from the base
	var away := at - Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
	away.y = 0.0
	away = away.normalized() if away.length() > 1.0 else Vector3.FORWARD
	away = away.rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var from := at + away * hunters_from
	from.y = battle.ground_y(from)
	var roles := []
	for i in hunter_n:
		roles.append(HUNTER_ROLES[i % HUNTER_ROLES.size()])
	hunters = battle.spawn_hunters(at, roles, from, "Hunter")
	var hurt := 0
	for s in crew:
		if s.wounded:
			hurt += 1
	_say("%s: MAYDAY MAYDAY, CREW DOWN %s. %d CREW, %d WOUNDED. NEED PICKUP" % [callsign,
		_where(), crew.size(), hurt], 8.0)


func _where() -> String:
	var d := at - Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
	d.y = 0.0
	return "%.1f KM %s OF THE BASE" % [d.length() / 1000.0, RadioCalls._compass_word(d)]


func _physics_process(dt: float) -> void:
	if done or battle == null or get_tree().paused:
		return
	var alive := 0
	var aboard := 0
	for s in crew:
		if s.is_dead():
			continue
		alive += 1
		if s.state == SoldierBrain.State.RIDING:
			aboard += 1
	if alive == 0:
		_finish(0, crew.size())
		_say("%s: CREW LOST. NOBODY MADE IT" % callsign, 6.0)
		return
	# the insurgents closing in
	if not _hunters_said:
		for e in hunters:
			if e.fighting() and e.pos.distance_to(at) < 250.0:
				_hunters_said = true
				_say("%s: ENEMY CLOSING ON THE CRASH SITE, HURRY" % callsign, 5.0)
				break
	# smoke when the rescue aircraft comes in sight
	var hp := heli.global_position
	var d := Vector2(hp.x - at.x, hp.z - at.z).length()
	_smoke_t -= dt
	if aboard < alive and d < SMOKE_RANGE and _smoke_t <= 0.0:
		_smoke_t = SMOKE_GAP
		var thrower := _fit_on_ground()
		if thrower:
			SmokeMarker.pop(get_parent(), thrower.pos, SmokeMarker.VIOLET, 40.0)
			if not _seen:
				_seen = true
				_say("%s: WE SEE YOU! POPPING SMOKE, VIOLET SMOKE" % callsign, 5.0)
	# the aircraft is down close by: they run for it, carrying their wounded
	if heli.is_landed() and d < CALL_RANGE and aboard < alive:
		var waiting: Array = []
		for s in crew:
			if s.on_ground() and not s.is_dead() and s.state != SoldierBrain.State.BOARD and s.carried_by == null:
				waiting.append(s)
		if not waiting.is_empty() and battle.call_aboard(waiting) > 0:
			_say("%s: COMING TO YOU" % callsign, 3.0)
	if aboard == alive and not _aboard_said:
		_aboard_said = true
		_say("%s: CREW ABOARD. GET US OUT OF HERE" % callsign, 5.0)
	# home: everyone living aboard, landed on the pad
	var on_pad := heli.is_landed() and Vector2(hp.x - MapLayout.FOB.x, hp.z - MapLayout.FOB.y).length() <= PAD_RADIUS
	if on_pad and aboard == alive and retire_on_pad:
		var k := 0
		for s in crew:
			if s.state == SoldierBrain.State.RIDING:
				battle.retire(s, battle.barracks + Vector3(-6.0 + 1.6 * k, 0, 4.0))
				k += 1
		battle._count("crew rescued", aboard)
		_say("%s RESCUED: %d CREW HOME%s" % [callsign, aboard, "" if aboard == crew.size() else ", %d LOST" % (crew.size() - aboard)], 6.0)
		_finish(aboard, crew.size() - aboard)


func _fit_on_ground() -> SoldierBrain:
	for s in crew:
		if s.alive() and s.on_ground():
			return s
	return null


func _finish(saved: int, lost: int) -> void:
	done = true
	rescued = saved
	finished.emit(saved, lost)


func _say(text: String, seconds: float) -> void:
	battle._say(text, seconds)


## Marks for the HUD (RadioMarkHud.sources): the crash site until the crew are all aboard.
func hud_marks() -> Array:
	if done:
		return []
	for s in crew:
		if not s.is_dead() and s.state != SoldierBrain.State.RIDING:
			return [{"at": at, "label": "DOWNED CREW", "colour": SmokeMarker.VIOLET}]
	return []


# --- the wreck ------------------------------------------------------------------------------
func _build_wreck() -> void:
	var body := _mat(Color(0.2, 0.22, 0.18))
	var burnt := _mat(Color(0.08, 0.08, 0.07))
	var w := Node3D.new()
	w.name = "Wreck"
	w.rotation = Vector3(0.12, randf() * TAU, 0.35)     # on its side, nose down a little
	add_child(w)
	_box(w, Vector3(2.3, 2.0, 6.5), Vector3(0, 1.0, 0), body)          # cabin
	_box(w, Vector3(1.9, 1.5, 2.0), Vector3(0, 0.9, -4.0), burnt)      # crushed nose
	_box(w, Vector3(0.7, 0.8, 5.5), Vector3(0.2, 1.4, 5.6), body, Vector3(0, 0.25, 0))   # tail boom, bent
	_box(w, Vector3(0.3, 1.8, 1.2), Vector3(0.5, 2.2, 8.2), body)      # fin
	for i in 3:
		# broken rotor blades thrown about
		var blade := _box(self, Vector3(0.5, 0.08, 4.0 + i), Vector3(randf_range(-9, 9), 0.1, randf_range(-9, 9)), burnt)
		blade.rotation.y = randf() * TAU
	# still smoking
	SmokeMarker.pop(self, Vector3(0, 1.0, 0) + Vector3.ZERO, Color(0.18, 0.18, 0.18), 1e9).position = Vector3(0, 1.5, 0)


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m
