class_name RadioCalls
extends Node3D
## Target calls from the ground: the squad leader (and, in the campaign, a garrison under
## attack) radios the most dangerous enemy they know of to the aircraft overhead, pops green
## smoke on their own position and puts red smoke on the target, like a real talk-on:
##   "LEAD: FROM OUR GREEN SMOKE, MACHINE GUN 180 M NORTH-EAST, IN THE COMPOUND. RED SMOKE ON
##    TARGET. CLEARED HOT"
## A diamond on the screen points at the target until it is down ("GOOD HITS, TARGET DOWN") or
## the call runs out. One call at a time per caller, CALL_GAP seconds apart.
## Runs where the battle runs (single player, co-op host); nothing on a co-op client.

const CALL_RANGE := 1500.0          # the aircraft has to be this close to the caller
const TARGET_RANGE := 450.0         # enemies this far from the caller can be called
const CALL_GAP := 25.0              # s between calls by the same caller
const MARK_TIME := 50.0             # s a call stays on the screen (and the smoke burns)
const CHECK_EVERY := 1.0
## Who is worth calling first.
const THREAT := {"rpg": 3.0, "machine_gunner": 2.5, "sniper": 2.0, "rifleman": 1.0, "medic": 0.6}
const VEHICLE_THREAT := 4.0

signal called(mark: Dictionary)
signal target_down(mark: Dictionary)

var battle: Battlefield
var heli: Helicopter
var controls: TouchControls
## Live calls: {caller (String key), name (who calls), target (SoldierBrain or VehicleBrain),
## at (Vector3), from (Vector3, the green smoke), what (String), t (s left), smoke: [nodes]}
var marks: Array = []
var _last_call := {}                # caller key -> time of its last call
var _check := 0.0
var _time := 0.0
var _hud: RadioMarkHud


func setup(b: Battlefield, h: Helicopter, c: TouchControls, ui_layer: CanvasLayer) -> void:
	battle = b
	heli = h
	controls = c
	if ui_layer:
		_hud = RadioMarkHud.new()
		_hud.calls = self
		ui_layer.add_child(_hud)
		ui_layer.move_child(_hud, 0)        # under the buttons


func _physics_process(dt: float) -> void:
	if battle == null or battle.mirror or heli == null:
		return
	_time += dt
	for m in marks.duplicate():
		m["t"] = float(m["t"]) - dt
		if not _target_alive(m["target"]):
			_say(m["name"], "GOOD HITS, TARGET DOWN", 4.0)
			battle._count("marked targets down")
			target_down.emit(m)
			marks.erase(m)
		elif m["t"] <= 0.0:
			marks.erase(m)
		else:
			m["at"] = _target_pos(m["target"])
	_check -= dt
	if _check > 0.0:
		return
	_check = CHECK_EVERY
	for c in callers():
		var key: String = c[0]
		if _has_mark(key) or _time - float(_last_call.get(key, -1000.0)) < CALL_GAP:
			continue
		var lead: SoldierBrain = c[2]
		if lead.pos.distance_to(heli.global_position) > CALL_RANGE:
			continue
		var t: Variant = pick_target(lead)
		if t != null:
			call_target(key, c[1], lead, t)


## Who can call: [key, name, the soldier who talks]. The local squad's leader on the ground,
## and in the campaign one soldier of each garrison while insurgents attack it.
func callers() -> Array:
	var out := []
	var lead := battle.leader_of(battle.local_squad())
	if lead and lead.alive() and lead.on_ground():
		out.append(["squad", "LEAD", lead])
	var seen := {}
	for s in battle.soldiers:
		if not s.garrison or not s.alive() or not s.on_ground():
			continue
		var g: String = battle.group_of.get(s.id, "")
		if seen.has(g):
			continue
		seen[g] = true
		var site: int = battle._site_of.get(s.id, -1)
		if site > 0 and battle.attackers_left(site) > 0:
			out.append([g, battle.site_name(site).to_upper(), s])
	return out


## The most dangerous enemy `lead`'s side knows of near them: a soldier or an armed vehicle.
func pick_target(lead: SoldierBrain) -> Variant:
	var best: Variant = null
	var best_score := 0.0
	var known := battle.contacts(lead.team)
	for k in known:
		var e: SoldierBrain = battle.soldiers[k]
		if not e.fighting() or e.fled or e.state == SoldierBrain.State.IN_VEHICLE:
			continue
		var d := lead.pos.distance_to(e.pos)
		if d > TARGET_RANGE or d < 25.0:
			continue     # too close for smoke: they are fighting hand to hand
		var score: float = THREAT.get(e.role, 1.0) * (1.0 + float(_near_count(e.pos)) * 0.3) / (1.0 + d / 200.0)
		if score > best_score:
			best_score = score
			best = e
	if battle.motor_pool:
		for v: VehicleBrain in battle.motor_pool.vehicles:
			if v.team == lead.team or v.destroyed:
				continue
			var d := lead.pos.distance_to(v.pos)
			if d > TARGET_RANGE or d < 25.0 or not _seen_by_side(v.pos, lead.team):
				continue
			var score := VEHICLE_THREAT / (1.0 + d / 200.0)
			if score > best_score:
				best_score = score
				best = v
	return best


func call_target(key: String, who: String, lead: SoldierBrain, target: Variant) -> Dictionary:
	_last_call[key] = _time
	var at := _target_pos(target)
	var d := at - lead.pos
	d.y = 0.0
	var what := _describe(target)
	var n := _near_count(at) if target is SoldierBrain else 0
	if n > 1:
		what += " AND %d MORE" % (n - 1)
	var where := " IN THE COMPOUND" if _in_buildings(at) else ""
	var text := "FROM OUR GREEN SMOKE, %s %d M %s%s. RED SMOKE ON TARGET. CLEARED HOT" % [
		what, int(round(d.length() / 10.0) * 10.0), _compass_word(d), where]
	var m := {"caller": key, "name": who, "target": target, "at": at, "from": lead.pos, "what": what,
		"t": MARK_TIME, "smoke": [SmokeMarker.pop(self, lead.pos, SmokeMarker.GREEN), SmokeMarker.pop(self, at, SmokeMarker.RED)]}
	marks.append(m)
	battle._count("targets marked")
	_say(who, text, 7.0)
	called.emit(m)
	return m


func _say(who: String, text: String, seconds: float) -> void:
	battle._say("%s: %s" % [who, text], seconds)


func _has_mark(key: String) -> bool:
	for m in marks:
		if m["caller"] == key:
			return true
	return false


func _target_alive(t: Variant) -> bool:
	if t is SoldierBrain:
		return (t as SoldierBrain).fighting() and not (t as SoldierBrain).fled
	if t is VehicleBrain:
		return not (t as VehicleBrain).destroyed
	return false


func _target_pos(t: Variant) -> Vector3:
	return t.pos


func _describe(t: Variant) -> String:
	if t is VehicleBrain:
		return (t as VehicleBrain).display_name().to_upper()
	match (t as SoldierBrain).role:
		"rpg": return "RPG TEAM"
		"machine_gunner": return "MACHINE GUN"
		"sniper": return "SNIPER"
	return "ENEMY FIGHTERS"


func _near_count(p: Vector3) -> int:
	var n := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.fighting() and not s.fled and s.pos.distance_to(p) < 25.0:
			n += 1
	return n


func _seen_by_side(p: Vector3, team: int) -> bool:
	for s in battle.soldiers:
		if s.team == team and s.alive() and s.on_ground() and s.pos.distance_to(p) < s.view_range():
			return true
	return false


func _in_buildings(p: Vector3) -> bool:
	for box in battle.obstacles:
		if box.size.y > 2.2 and box.grow(6.0).has_point(Vector3(p.x, box.get_center().y, p.z)):
			return true
	return false


static func _compass_word(d: Vector3) -> String:
	var deg := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return ["NORTH", "NORTH-EAST", "EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST"][int(round(deg / 45.0)) % 8]
