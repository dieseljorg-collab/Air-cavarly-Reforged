class_name MedevacSite
extends Node3D
## Medevac: friendly casualties somewhere on the map who need flying to the aid station on the
## pad at the base before they bleed out. Their unit radios a 9-line request (where, how many,
## how urgent, is the enemy about, how they mark the LZ), pops green smoke when the aircraft
## comes in, and once it is down close by their buddies carry the wounded to the cabin and go
## back to their posts. Each casualty has their own clock: URGENT ones a few minutes, PRIORITY
## ones longer. On the ground it runs at full speed; aboard, the crew chief keeps them going and
## it runs at ABOARD_BLEED. Landing on the pad treats them (Battlefield._treat_wounded); they are
## then taken off to the hospital (retired by the barracks).
##
## Three kinds of call:
##   "patrol"   a patrol ambushed in the open, maybe still in contact (insurgents closing in)
##   "convoy"   a truck hit by a roadside bomb on one of the roads: the wreck, its crew, hurt
##   "garrison" (campaign) wounded of a garrison holding a captured position, already on the map
##   "hot"      troops in contact: the enemy line, a sniper and an RPG team are round the LZ and
##              shoot at the aircraft while it sits there (HotLz, set `hot_cfg` before setup)
## Used by MedevacDirector (random calls in free flight and the campaign) and by the mission
## "Golden Hour" (MissionDefs key `medevac`).

signal finished(saved: int, lost: int)

const SMOKE_RANGE := 1000.0          # they pop smoke when the aircraft is this close
const SMOKE_GAP := 45.0
const LOAD_RANGE := 220.0            # landed this close to them: they bring the wounded over
const LOAD_RETRY := 2.0
const CLEARING := 55.0               # metres kept free of trees round them, room to land
const ABOARD_BLEED := 0.4            # the clock aboard runs at this rate
const URGENT := Vector2(300.0, 420.0)     # seconds: urgent surgical
const PRIORITY := Vector2(600.0, 900.0)
const ESCORT_ROLES := ["rifleman", "machine_gunner", "medic", "rifleman", "rpg", "rifleman"]
const HUNTER_ROLES := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper"]

var battle: Battlefield
var heli: Helicopter
var kind := "patrol"
var at := Vector3.ZERO
var callsign := "WARHORSE 2-3"
var group := "Medevac"
var casualties: Array[SoldierBrain] = []
var escorts: Array[SoldierBrain] = []
var hunters: Array[SoldierBrain] = []
var urgent := {}                     # casualty id -> true when URGENT
var done := false
var saved := 0
var lost := 0
## Missions leave the treated aboard for a moment (the objectives count them through
## Battlefield.wounded_treated either way).
var retire_on_pad := true
## Kind "hot": the enemy round the LZ (HotLz) and its settings (see HotLz.setup).
var hot: HotLz
var hot_cfg := {}

var _rng := RandomNumberGenerator.new()
var _smoke_t := 0.0
var _seen := false
var _load_t := 0.0
var _loaded_said := false
var _bearers := {}                   # escort id -> [post, was garrison]
var _counted := {}                   # casualty id -> "saved" / "lost"
var _dead_aboard: Array[SoldierBrain] = []


func _ready() -> void:
	_rng.randomize()


## A new call: put the unit, its casualties (and for a convoy the wreck, for a patrol in contact
## the insurgents) on the map at `p_at` and radio the 9-line.
func setup(b: Battlefield, h: Helicopter, p_kind: String, p_at: Vector2, unit := 6, wounded := 3,
		n_urgent := 1, hunter_n := 0, hunters_from := 600.0) -> void:
	battle = b
	heli = h
	kind = p_kind
	at = Vector3(p_at.x, 0, p_at.y)
	at = CombatMath.push_out(at, battle.all_obstacles, 6.0)
	at.y = battle.ground_y(at)
	position = at
	Vegetation.clear_spot(battle, at, CLEARING)
	if kind == "convoy":
		_build_truck_wreck()
	var roles := []
	for i in unit:
		roles.append(ESCORT_ROLES[i % ESCORT_ROLES.size()])
	battle._spawn_friendly_group({"name": group, "center": Vector2(at.x + 7.0, at.z + 5.0),
		"roles": roles, "wounded": wounded, "bleed": 600.0})
	if kind == "hot":
		hot = HotLz.new()
		hot.setup(battle, self, hot_cfg)
	var hurt: Array[SoldierBrain] = []
	var fit: Array[SoldierBrain] = []
	for s in battle.soldiers:
		if battle.group_of.get(s.id, "") == group:
			s.callsign = "%s %d" % [callsign, hurt.size() + fit.size() + 1]
			(hurt if s.wounded else fit).append(s)
	if hunter_n > 0:
		var away := at - Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
		away.y = 0.0
		away = away.normalized() if away.length() > 1.0 else Vector3.FORWARD
		away = away.rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
		var from := at + away * hunters_from
		from.y = battle.ground_y(from)
		var hr := []
		for i in hunter_n:
			hr.append(HUNTER_ROLES[i % HUNTER_ROLES.size()])
		hunters = battle.spawn_hunters(at, hr, from, "Ambusher")
	_take(hurt, fit, n_urgent)


## A call for soldiers already on the map (a garrison's wounded): `hurt` lying wounded, `fit`
## their buddies who will carry them.
func setup_existing(b: Battlefield, h: Helicopter, p_kind: String, hurt: Array[SoldierBrain],
		fit: Array[SoldierBrain], n_urgent := 1) -> void:
	battle = b
	heli = h
	kind = p_kind
	var c := Vector3.ZERO
	for s in hurt:
		c += s.pos
	at = c / maxf(1.0, float(hurt.size()))
	at.y = battle.ground_y(at)
	position = at
	_take(hurt, fit, n_urgent)


func _take(hurt: Array[SoldierBrain], fit: Array[SoldierBrain], n_urgent: int) -> void:
	casualties = hurt
	escorts = fit
	var k := 0
	for s in casualties:
		var u := k < n_urgent
		k += 1
		if u:
			urgent[s.id] = true
		var span := URGENT if u else PRIORITY
		# their medic has stabilised them as far as he can: at least the category's time
		s.bleed = maxf(s.bleed if kind == "garrison" else 0.0, _rng.randf_range(span.x, span.y))
		# casualties can be picked up by anyone (a garrison's men normally can't)
		s.garrison = false
	_say(nine_line(), 9.0)


## The request, short enough for the screen: who, where, how many and how bad, the enemy, the
## marking.
func nine_line() -> String:
	var u := 0
	for s in casualties:
		if urgent.has(s.id):
			u += 1
	var what := {"patrol": "PATROL AMBUSHED", "convoy": "IED STRIKE ON CONVOY", "garrison": "GARRISON TAKING CASUALTIES",
		"hot": "TROOPS IN CONTACT"}
	var security := "ENEMY IN THE AREA, HOT LZ" if not hunters.is_empty() or kind == "garrison" else "NO ENEMY SEEN"
	if hot:
		security = "ENEMY %s, %d M, LZ HOT, ARMED ESCORT REQUIRED" % [RadioCalls._compass_word(hot.sector), int(at.distance_to(hot.enemy_at))]
	return "DUSTOFF, %s: 9-LINE MEDEVAC. %s %s. %d URGENT, %d PRIORITY. %s. MARKING GREEN SMOKE" % [
		callsign, what.get(kind, "CASUALTIES"), _where(), u, casualties.size() - u, security]


func _where() -> String:
	var d := at - Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
	d.y = 0.0
	return "%.1f KM %s OF THE BASE" % [d.length() / 1000.0, RadioCalls._compass_word(d)]


func _physics_process(dt: float) -> void:
	if done or battle == null or not is_inside_tree() or get_tree().paused:
		return
	step(dt)


## One tick (tests call it directly).
func step(dt: float) -> void:
	if done:
		return
	_new_casualties()
	var on_ground := 0
	var aboard := 0
	for s in casualties:
		if _counted.has(s.id):
			continue
		if s.is_dead():
			_lose(s)
			continue
		if not s.wounded:
			# treated at the aid station (or patched up in the field)
			_save(s)
			continue
		if s.state == SoldierBrain.State.RIDING:
			aboard += 1
			s.bleed -= dt * ABOARD_BLEED
			if s.bleed <= 0.0:
				s._die()
				_dead_aboard.append(s)
				_lose(s)
				_say("%s: WE LOST ONE IN THE CABIN" % _chief(), 4.0)
				aboard -= 1
		else:
			on_ground += 1
	_carry_bodies()
	_tend_bearers()
	if hot:
		hot.step(dt, heli, on_ground)
	if on_ground + aboard == 0:
		_finish()
		return
	var hp := heli.global_position
	var d := Vector2(hp.x - at.x, hp.z - at.z).length()
	# green smoke when they hear the aircraft coming
	_smoke_t -= dt
	if on_ground > 0 and d < SMOKE_RANGE and _smoke_t <= 0.0:
		_smoke_t = SMOKE_GAP
		var thrower := _fit_one()
		if thrower:
			SmokeMarker.pop(get_parent(), thrower.pos, SmokeMarker.GREEN, 40.0)
			if not _seen:
				_seen = true
				_say("%s: DUSTOFF, WE HEAR YOU. GREEN SMOKE OUT" % callsign, 4.0)
	# down close by: the buddies carry them over
	_load_t -= dt
	if on_ground > 0 and heli.is_landed() and d < LOAD_RANGE and _load_t <= 0.0:
		_load_t = LOAD_RETRY
		_start_loading()
	if on_ground == 0 and aboard > 0 and not _loaded_said:
		_loaded_said = true
		_say("%s: %d PATIENTS LOADED. GO, GO" % [callsign, aboard], 4.0)


## Buddies hit while waiting (the fight goes on round them) join the casualties as URGENT.
func _new_casualties() -> void:
	for e in escorts.duplicate():
		if e.state != SoldierBrain.State.WOUNDED or _bearers.has(e.id):
			continue
		escorts.erase(e)
		casualties.append(e)
		urgent[e.id] = true
		e.bleed = maxf(e.bleed, URGENT.x)
		e.garrison = false
		_say("%s: ANOTHER MAN HIT, ONE MORE URGENT" % callsign, 3.0)


## The ones still to be carried over, and buddies to carry them.
func _start_loading() -> void:
	var waiting: Array = []
	for s in casualties:
		if s.state == SoldierBrain.State.WOUNDED and s.carried_by == null and not _claimed(s):
			waiting.append(s)
	if waiting.is_empty():
		return
	var free: Array = []
	for e in escorts:
		if e.alive() and not e.wounded and e.on_ground() and e.state != SoldierBrain.State.BOARD:
			free.append(e)
	if free.is_empty():
		_say("%s: NOBODY LEFT TO CARRY THEM, BRING YOUR SQUAD" % callsign, 3.0)
		return
	var c := at
	free.sort_custom(func(a: SoldierBrain, b: SoldierBrain) -> bool: return a.pos.distance_to(c) < b.pos.distance_to(c))
	var bearers := free.slice(0, mini(free.size(), waiting.size()))
	for b: SoldierBrain in bearers:
		if not _bearers.has(b.id):
			_bearers[b.id] = [b.guard_post if b.holds_post and b.guard_post != Vector3.ZERO else b.pos, b.garrison]
		b.garrison = false
	var n := battle.call_aboard(bearers + waiting)
	if n > 0:
		_say("%s: LITTERS COMING TO YOU" % callsign, 3.0)


func _claimed(w: SoldierBrain) -> bool:
	for s in battle.soldiers:
		if s.state == SoldierBrain.State.BOARD and s.carrying == w:
			return true
	return false


## Bearers who brought someone aboard get out again and go back to their posts; so do those the
## aircraft left behind.
func _tend_bearers() -> void:
	for id in _bearers.keys():
		var b: SoldierBrain = battle.soldiers[id]
		if b.is_dead():
			_bearers.erase(id)
			continue
		if b.state == SoldierBrain.State.BOARD:
			continue
		var post: Vector3 = _bearers[id][0]
		if b.state == SoldierBrain.State.RIDING:
			var side := 1.0 if b.id % 2 == 0 else -1.0
			var door := heli.global_transform * Vector3(side * 3.0, 0, 0)
			door.y = battle.ground_y(door)
			battle._put_down(b, CombatMath.push_out(door, battle.obstacles, 0.8))
		b.holds_post = true
		b.guard_post = post
		battle.squad_of.erase(b.id)
		b.garrison = _bearers[id][1]
		if b.state != SoldierBrain.State.WOUNDED:
			b.state = SoldierBrain.State.GUARD
			b._go(post, SoldierBrain.WALK)
		_bearers.erase(id)


## Those who died aboard stay in the cabin until the pad, then are carried off.
func _carry_bodies() -> void:
	for s in _dead_aboard.duplicate():
		if heli.is_landed() and _near_pad():
			s.pos = battle.barracks + Vector3(8.0, 0, 6.0 + 1.2 * _dead_aboard.find(s))
			s.pos.y = battle.ground_y(s.pos)
			_dead_aboard.erase(s)
		else:
			s.pos = heli.global_transform * Vector3(0, 0.7, 0)


func _near_pad() -> bool:
	var hp := heli.global_position
	return Vector2(hp.x - MapLayout.FOB.x, hp.z - MapLayout.FOB.y).length() <= Battlefield.AID_STATION_RADIUS + 5.0


func _save(s: SoldierBrain) -> void:
	_counted[s.id] = "saved"
	saved += 1
	if retire_on_pad and s.state == SoldierBrain.State.RIDING:
		# off to the hospital
		battle._site_of.erase(s.id)
		battle.retire(s, battle.barracks + Vector3(-10.0 + 1.6 * saved, 0, -4.0))


func _lose(s: SoldierBrain) -> void:
	_counted[s.id] = "lost"
	lost += 1


func _finish() -> void:
	done = true
	if hot:
		hot.release()
	if saved > 0:
		battle._count("medevac saved", saved)
		if hot:
			battle._count("hot lz dust-offs")
		_say("DUSTOFF: %d PATIENTS AT THE AID STATION%s. GOOD FLYING" % [saved, "" if lost == 0 else ", %d LOST" % lost], 6.0)
	else:
		_say("%s: ALL OUR WOUNDED ARE GONE. NOBODY MADE IT" % callsign, 6.0)
	_carry_bodies()
	finished.emit(saved, lost)


func _fit_one() -> SoldierBrain:
	for s in escorts:
		if s.alive() and s.on_ground():
			return s
	for s in casualties:
		if not s.is_dead() and s.on_ground():
			return s
	return null


func _chief() -> String:
	return "CREW CHIEF"


func _say(text: String, seconds: float) -> void:
	battle._say(text, seconds)


## Seconds the worst-off casualty still waiting has left (INF when there is none).
func time_left() -> float:
	var t := INF
	for s in casualties:
		if not _counted.has(s.id) and s.wounded and not s.is_dead():
			t = minf(t, s.bleed / (ABOARD_BLEED if s.state == SoldierBrain.State.RIDING else 1.0))
	return t


## Casualties still to be delivered: [on the ground, aboard].
func waiting() -> Array:
	var g := 0
	var a := 0
	for s in casualties:
		if _counted.has(s.id) or s.is_dead() or not s.wounded:
			continue
		if s.state == SoldierBrain.State.RIDING:
			a += 1
		else:
			g += 1
	return [g, a]


static func clock(t: float) -> String:
	if t == INF:
		return ""
	var s := maxi(0, int(t))
	return "%d:%02d" % [s / 60, s % 60]


## Marks for the HUD (RadioMarkHud.sources): the pickup point with how many and the clock, then
## the aid station once they are all aboard.
func hud_marks() -> Array:
	if done:
		return []
	var w := waiting()
	var t := clock(time_left())
	if w[0] > 0:
		var u := 0
		for s in casualties:
			if urgent.has(s.id) and s.wounded and not s.is_dead() and s.state != SoldierBrain.State.RIDING and not _counted.has(s.id):
				u += 1
		var what := "%d URGENT" % u if u > 0 else "%d PRIORITY" % w[0]
		var mark := {"at": at, "label": "%s %s %s" % ["HOT LZ" if hot else "MEDEVAC", what, t], "colour": SmokeMarker.GREEN}
		return [mark] + (hot.hud_marks() if hot else [])
	if w[1] > 0:
		return [{"at": Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y), "label": "AID STATION %s" % t, "colour": SmokeMarker.GREEN}]
	return []


# --- the wreck ------------------------------------------------------------------------------
func _build_truck_wreck() -> void:
	var paint := _mat(Color(0.33, 0.3, 0.22))
	var burnt := _mat(Color(0.07, 0.07, 0.06))
	var w := Node3D.new()
	w.name = "Wreck"
	w.rotation = Vector3(0.05, _rng.randf() * TAU, 0.22)     # blown half onto its side
	add_child(w)
	_box(w, Vector3(2.3, 1.6, 2.2), Vector3(0, 1.3, -1.9), burnt)     # cab, burnt out
	_box(w, Vector3(2.4, 0.9, 4.2), Vector3(0, 1.1, 1.4), paint)      # cargo bed
	_box(w, Vector3(2.4, 0.15, 4.2), Vector3(0, 1.6, 1.4), paint, Vector3(0, 0, 0.3))
	for i in 4:
		var wheel := _box(w, Vector3(0.35, 1.0, 1.0), Vector3((-1.25 if i % 2 == 0 else 1.25), 0.5, -1.9 if i < 2 else 1.9), burnt)
		wheel.visible = i != 0                                          # one blown off
	# the crater
	var crater := _box(self, Vector3(4.5, 0.12, 4.5), Vector3(-3.0, 0.02, -2.5), burnt)
	crater.rotation.y = 0.6
	SmokeMarker.pop(self, Vector3.ZERO, Color(0.16, 0.16, 0.15), 1e9).position = Vector3(0, 2.0, -1.9)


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
