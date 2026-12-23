class_name EnemyTroopLift
extends EnemyHeli
## An enemy UH-1B "slick" that flies insurgent fighters in to take back a position the coalition
## has captured (free flight and campaign). One sits on its own pad at each capital's heliport;
## EnemyAirWing sends it (`send`) some minutes after a capture.
##
## What the crew does (on top of EnemyHeli's states, which it reuses for rocket passes and going
## home):
##   parked     - engines off with eight fighters aboard, waiting to be sent
##   lift_start - engines spooling up, then a climb out over the pad
##   transit    - flies to the landing zone near the position (door guns on anything in reach);
##                with rockets left it first makes rocket passes at coalition troops round the
##                position (preparing the LZ), then carries on
##   approach   - comes to a hover over the LZ and sets down
##   unload     - the fighters jump out and run for the flag (Battlefield.spawn_attack)
##   lift_off   - climbs away; rocket passes at troops near the LZ while it has rockets, then home
##   rtb / landing / rearm - as EnemyHeli; fresh fighters board while it is rearmed
##   going_down / dead - as EnemyHeli

const TROOPS := 8
const TRANSIT_SPEED := 40.0
const TRANSIT_HEIGHT := 70.0
const LAND_FROM := 450.0            # starts the approach this far from the LZ
const PREP_RADIUS := 700.0          # coalition troops this close to the position get a rocket pass first
const UNLOAD_TIME := 6.0            # seconds on the ground at the LZ

var site := -1                       # the position it is taking fighters to (-1 = none)
var lz := Vector3.ZERO
var troops := TROOPS                 # fighters aboard
var dropped := 0                     # fighters put down this sortie
var _prepped := false                # made its rocket pass at the LZ already


## The alarm at its capital is for the gunships; it goes only when sent.
func scramble(_delay: float) -> void:
	pass


## Ready to go: parked with fighters aboard.
func can_go() -> bool:
	return alive() and state == "parked" and troops > 0


## Off to position `to_site` with the fighters, landing at `lz_point`.
func send(to_site: int, lz_point: Vector3) -> void:
	site = to_site
	lz = lz_point
	dropped = 0
	_prepped = false
	set_state("lift_start")


func leash_center(wing: EnemyAirWing) -> Vector3:
	return lz if site >= 0 else wing.capital_point(capital)


func think(wing: EnemyAirWing, dt: float) -> void:
	if not state in ["lift_start", "transit", "approach", "unload", "lift_off"]:
		super(wing, dt)
		_show_troops()
		return
	_t += dt
	var fm := heli.fm
	if fm.crashed:
		set_state("dead")
		_guns_off()
		return
	if fm.tail_off and not fm.on_ground:
		super(wing, dt)          # EnemyHeli spins it in
		return
	# put down hard away from home with the aircraft broken: it is finished
	if fm.on_ground and state in ["transit", "lift_off"]:
		_down_t += dt
	else:
		_down_t = 0.0
	if _down_t > 3.0 or fm.main_rotor_struck or fm.tail_rotor_struck or (fm.on_ground and not heli.damage.can_fly()):
		set_state("dead")
		_guns_off()
		return
	_gun_cd = maxf(_gun_cd - dt, 0.0)
	match state:
		"lift_start":
			if pilot.mode != "hover":
				pilot.idle()
			fm.engine_on = true
			if fm.rpm > 0.9 or pilot.mode == "hover":
				pilot.hover_at(home, 35.0, home_yaw)
				if fm.pos.y - float(fm.ground_height.call(fm.pos)) > 25.0:
					_to_lz()
		"transit":
			if not wing.lift_still_wanted(self):
				_go_home()
			elif troops > 0 and not _prepped and heli.rockets.left > 0 \
					and _flat(wing.flag_point(site) - fm.pos).length() < DETECT * 0.9:
				_prepped = true
				target = _troops_near(wing, wing.flag_point(site), PREP_RADIUS)
				if target != null:
					_engage(wing)
			elif _flat(lz - fm.pos).length() < LAND_FROM:
				pilot.land_at(lz)
				set_state("approach")
		"approach":
			if not wing.lift_still_wanted(self):
				_go_home()
			elif pilot.arrived(fm):
				set_state("unload")
		"unload":
			pilot.land_at(lz)
			if troops > 0 and _t > 1.5:
				dropped = wing.drop_troops(self)
				troops = 0
			if _t > UNLOAD_TIME:
				pilot.hover_at(lz, 40.0)
				set_state("lift_off")
		"lift_off":
			if fm.pos.y - float(fm.ground_height.call(fm.pos)) > 25.0:
				_after_attack(wing)
	_door_guns(wing, dt)
	_show_troops()
	if state in ["transit", "approach"] and _should_go_home():
		_go_home()


func _to_lz() -> void:
	pilot.fly_to(lz, TRANSIT_SPEED, TRANSIT_HEIGHT)
	set_state("transit")


## After a rocket pass (or the drop): back on its way to the LZ while fighters are aboard;
## empty, more passes at coalition troops round the LZ while rockets last; then home.
func _after_attack(wing: EnemyAirWing) -> void:
	if troops > 0 and site >= 0 and wing.lift_still_wanted(self):
		target = null
		_to_lz()
		return
	if heli.rockets.left > 0 and site >= 0:
		target = _troops_near(wing, lz, PREP_RADIUS)
		if target != null:
			_engage(wing)
			return
	site = -1
	_go_home()


## Rockets only at troops (this is a troop carrier, not a gunship).
func _rockets_for(t: Variant) -> bool:
	return heli.rockets.left > 0 and t is SoldierBrain


func _repair() -> void:
	super()
	troops = TROOPS
	site = -1


## The nearest coalition soldier on the ground within `r` of `p`, or null.
func _troops_near(wing: EnemyAirWing, p: Vector3, r: float) -> Variant:
	var best: Variant = null
	var bd := r
	for s in wing.battle.soldiers:
		if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or not s.alive():
			continue
		var d := _flat(s.pos - p).length()
		if d < bd:
			bd = d
			best = s
	return best


var _cabin_troops: Array = []
var _troops_shown := -1
const CABIN_FIGURES := 4             # soldiers drawn in the seats by the doors (of the TROOPS aboard)


## The fighters sitting in the cabin are shown while aboard: the model's own figures if it has
## them (the old Huey's UH_Troop_*), else soldiers put in the outer seats, sitting still.
func _show_troops() -> void:
	if heli == null or heli.model == null:
		return
	var on := 1 if troops > 0 else 0
	if on == _troops_shown:
		return
	_troops_shown = on
	if _cabin_troops.is_empty():
		_cabin_troops = heli.model.find_children("*Troop*", "Node3D", true, false)
		if _cabin_troops.is_empty():
			_seat_figures()
	for n in _cabin_troops:
		if is_instance_valid(n):
			(n as Node3D).visible = on == 1


func _seat_figures() -> void:
	var seats := heli.def.seats.duplicate()
	seats.sort_custom(func(a: Vector3, b: Vector3) -> bool: return absf(a.x) > absf(b.x))
	for i in mini(CABIN_FIGURES, seats.size()):
		var at: Vector3 = seats[i]
		var b := SoldierBrain.new(900 + i, SoldierBrain.ENEMY, at)
		b.set_riding()
		var figure := Soldier.new(b)
		figure.name = "Cabin_Troop_%d" % (i + 1)
		heli.add_child(figure)
		# facing out of his door
		figure.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 if at.x < 0.0 else -PI * 0.5), at)
		figure.sit_still()
		_cabin_troops.append(figure)
