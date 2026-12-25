class_name AttackJet
extends RefCounted
## One ground attack aeroplane and its pilot's decisions: the Su-25, Su-24M, F-16C, A-10 and Tornado. The aircraft is a real Helicopter with a
## PlaneFlightModel, flown by a JetPilot through its controls, so it is hit, burns and crashes like any other.
## AirStrike owns it.
##   ingress - low over the woods to where the run begins
##   run     - at the target: bombs in a shallow dive, then rockets, then the gun
##   break   - pulls up and away with flares, flies out and comes round again, from there
##   egress  - home when it is empty, hurt or has nothing left to attack
##   dead    - shot down

const LOW := 90.0                    # m over the ground on the way in and out
const CRUISE := 185.0                # m/s, or what a slower one can keep up
const TURNING := 150.0               # m/s: slower it turns tighter
const RUN_FROM := 3600.0             # m from the target the run begins
const OUT := 4600.0                  # m it flies out before it turns back in
const RUN_HEIGHT := {"bombs": 420.0, "rockets": 380.0, "gun": 330.0}
const DIVE_AT := {"bombs": 2300.0, "rockets": 2400.0, "gun": 2100.0}
const FIRE := {"rockets": Vector2(750.0, 1900.0), "gun": Vector2(550.0, 1300.0)}
const FLOOR := 95.0                  # it never goes lower than this in a run
const HURT := 0.72

var heli: Helicopter
var pilot := JetPilot.new()
var bombs: AirBombs
var strike: AirStrike
var state := "ingress"
var target: Variant = null
var weapon := "bombs"
var order: Array[String] = ["bombs", "rockets", "gun"]      # what it uses pass by pass, as far as it has it
var _out := false                    # flying out to get room for the next run
var passes := 0
var max_passes := 3
var wing_side := 1.0                 # which way it breaks
var gone := false
var cruise := CRUISE
var _t := 0.0
var _left := 0
var pairs := 3                       # of bombs a run
var _pairs := 0                      # and in this one
var _cd := 0.0
var _last_short := false
var _flare_t := 0.0


static func cruise_of(d: AircraftDef) -> float:
	return minf(CRUISE, float(d.flight["top_speed_kt"]) * 0.5144 * 0.78)


func alive() -> bool:
	return is_instance_valid(heli) and not heli.fm.crashed and state != "dead"


func short_name() -> String:
	return heli.def.display_name.get_slice(" ", 0)


func set_state(s: String) -> void:
	state = s
	_out = false
	_t = 0.0


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func hurt() -> bool:
	var d := heli.damage
	return d.integrity() < HURT or d.any_fire() or heli.fm.power_available < 0.75 or d.fuel_leak > 3.0


## The next of `order` that it has any of left.
func _next_weapon() -> String:
	var has := {"bombs": bombs.left > 0, "rockets": heli.rockets.left > 0, "gun": heli.cannon.ammo > 0}
	for i in 3:
		var w := order[(passes + i) % 3]
		if has[w]:
			return w
	return ""


## False once it is shot down: falling or on the ground.
func _flies(fm: PlaneFlightModel) -> bool:
	if fm.crashed or (fm.on_ground and _t > 3.0):
		set_state("dead")
		return false
	if state == "falling" or not heli.damage.can_fly() or fm.tail_off:
		state = "falling"
		fm.cyclic = Vector2(0.35 * wing_side, 0.35)          # nobody holds the stick any more
		fm.collective = 0.2
		return false
	return true


func think(dt: float) -> void:
	_t += dt
	_cd = maxf(_cd - dt, 0.0)
	var fm := heli.fm as PlaneFlightModel
	heli.ai_cannon_trigger = false
	if not _flies(fm):
		return
	_flares(dt)
	if state in ["ingress", "run", "break"] and hurt():
		while bombs.drop(true):
			pass
		set_state("egress")
	match state:
		"ingress":
			if target == null or not strike.valid(target):
				target = strike.pick(self)
			weapon = _next_weapon()
			if target == null or weapon == "" or passes >= max_passes:
				set_state("egress")
				return
			var p := strike.point(target)
			var to := p - fm.pos
			var d := _flat(to)
			var off := Vector2(fm.vel.x, fm.vel.z).angle_to(Vector2(to.x, to.z))
			if _out:
				_out = d < OUT and _t < 40.0
				return _steer(fm, dt)
			if absf(off) < 0.05 and d < RUN_FROM and d > float(DIVE_AT[weapon]) * 0.8:
				set_state("run")
				_left = 12
				if weapon == "bombs":
					_left = mini(pairs, ceili(bombs.left * 0.5))
					_pairs = _left
				_last_short = false
			elif d < RUN_FROM * 0.75 and absf(off) > 0.3:
				_out = true
				var away := (-to + Vector3(fm.vel.x, 0, fm.vel.z) * 8.0)
				away.y = 0.0
				pilot.fly_to(p + away.normalized() * (OUT + 2500.0), cruise, 200.0)
			else:
				var turning := absf(off) > 0.35
				pilot.fly_to(p, minf(TURNING, cruise * 0.92) if turning else cruise, LOW if d > 6000.0 else float(RUN_HEIGHT[weapon]))
		"run":
			_run(fm)
		"break":
			if _t > 14.0:
				target = null
				set_state("ingress")
		"egress":
			target = null
			pilot.fly_to(strike.exit_point(), cruise + 25.0, LOW)
			if _flat(fm.pos - strike.focus) > strike.GONE:
				gone = true
	_steer(fm, dt)


func _steer(fm: PlaneFlightModel, dt: float) -> void:
	pilot.step(fm, dt)


func _run(fm: PlaneFlightModel) -> void:
	if not strike.valid(target):
		target = strike.pick(self)
		if target == null:
			_break(fm)
			return
	var p := strike.point(target)
	var d := _flat(p - fm.pos)
	var ahead := (p - fm.pos).dot(fm.vel) > 0.0
	if not ahead or fm.pos.y - float(fm.ground_height.call(fm.pos)) < FLOOR or _t > 40.0:
		_break(fm)
		return
	if d > float(DIVE_AT[weapon]):
		pilot.fly_to(p, cruise, float(RUN_HEIGHT[weapon]))
		return
	match weapon:
		"bombs":
			# down at a point over the target; they go when their fall would end on it
			pilot.impact = Vector3.INF
			pilot.over = 125.0
			pilot.attack(p, cruise)
			var hit := bombs.impact_point()
			if hit != Vector3.INF:
				# a stick of them, the middle one on the target
				var short := _flat(hit - fm.pos) < d - 15.0 * (_left - 1)
				var beside := absf(Vector2(hit.x - fm.pos.x, hit.z - fm.pos.z).angle_to(Vector2(p.x - fm.pos.x, p.z - fm.pos.z))) * d
				if not short and beside < 25.0 and _cd <= 0.0 and _left > 0 and (_last_short or _left < _pairs):
					bombs.drop()
					bombs.drop()                          # one from each wing
					_left -= 1
					_cd = 0.16
				_last_short = _last_short or short
			if _left <= 0 or d < 350.0:
				_break(fm)
		"rockets":
			var at := EnemyHeli.predict_impact(heli, fm.ground_height)
			pilot.impact = at
			pilot.over = 0.0
			pilot.attack(p, cruise - 15.0)
			var r: Vector2 = FIRE["rockets"]
			if at != Vector3.INF and d < r.y and _flat(at - p) < 6.0 + d * 0.006 and _left > 0 and strike.line_clear(heli):
				var before := heli.rockets.left
				heli.rockets.fire_pair()
				if heli.rockets.left < before:
					_left -= 1
			if d < r.x or _left <= 0 or heli.rockets.left <= 0:
				_break(fm)
		"gun":
			var g := heli.cannon.impact_point(fm.vel, fm.ground_height, 5.0)
			pilot.impact = g
			pilot.over = 0.0
			pilot.attack(p, cruise - 20.0)
			var r2: Vector2 = FIRE["gun"]
			if g != Vector3.INF and d < r2.y and _flat(g - p) < 10.0 + d * 0.015 and strike.line_clear(heli):
				heli.ai_cannon_trigger = true
				if _cd <= 0.0:
					_cd = 0.09
					strike.battle.shot.emit(heli.cannon.muzzle_transform().origin, "machine_gunner", strike.side)
			if d < r2.x or heli.cannon.ammo <= 0:
				_break(fm)


func _break(fm: PlaneFlightModel) -> void:
	passes += 1
	heli.ai_cannon_trigger = false
	var way := Vector3(fm.vel.x, 0, fm.vel.z).normalized()
	pilot.fly_to(fm.pos + way * 3600.0 + way.cross(Vector3.UP) * wing_side * 2200.0, cruise, 260.0)
	set_state("break")
	_flare_t = 2.4


## A few pairs while it pulls away from the target, where the missiles are.
func _flares(dt: float) -> void:
	if _flare_t > 0.0:
		_flare_t -= dt
		heli.flares.fire()
