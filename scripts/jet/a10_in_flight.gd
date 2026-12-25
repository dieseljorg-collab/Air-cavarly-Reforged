class_name A10InFlight
extends A10Systems
## The A-10's systems in an aircraft that flies: what hangs on it, its gun and its place on the map come from the
## game (A10PitSystems fills them in), and what the switches ask for goes back there in `asks`.

const KM_TO_NM := 0.539957
## Sickels Army Airfield near Fulda stands in the middle of the map: degrees north and east.
const FULDA := Vector2(50.54, 9.64)
const M_PER_DEG := 111320.0

var asks: Array[String] = []
var bombs_on := {}                        # station -> bombs left on it
var jett: Array = []                      # stations to throw off, with the ask "jettison"
var gun_firing := false
var weapon_text := ""                     # what FIRE sends off now, and how many are left
var target_spot := Vector2.INF
var target_locked := false
var pos := Vector3.ZERO
var fixes := {}                           # place in the inertial computer -> where it is on the map


func has_store(n: int) -> bool:
	return int(bombs_on.get(n, 0)) > 0 if bombs(n) else super(n)


static func bombs(n: int) -> bool:
	return not LOAD[n].is_empty() and String(LOAD[n][0]).begins_with("MK")


# --- where it is ---------------------------------------------------------------------------------------
static func on_map(p: Vector3) -> Vector2:
	return FULDA + Vector2(-p.z / M_PER_DEG, p.x / (M_PER_DEG * cos(deg_to_rad(FULDA.x))))


static func from_map(c: Vector2) -> Vector3:
	return Vector3((c.y - FULDA.y) * M_PER_DEG * cos(deg_to_rad(FULDA.x)), 0.0, (FULDA.x - c.x) * M_PER_DEG)


## The places the computer knows when it is switched on: the base, then the landing zones.
func know(places_: Array) -> void:
	for k in mini(places_.size(), 10):
		fixes[k] = places_[k][0]
		places[k][2] = String(places_[k][1]).to_upper().left(10)
	for k in range(places_.size(), 10):
		places[k] = [0.0, 0.0, "EMPTY"]


func _put_place(n: int, c: Vector2) -> void:
	fixes[n] = from_map(c)
	super(n, c)


## [bearing, nautical miles] from here to a place on the map.
func way_to(p: Vector3) -> Array:
	var d := p - pos
	return [fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0), Vector2(d.x, d.z).length() * 0.001 * KM_TO_NM]


func find_way() -> void:
	here = on_map(pos)
	for k: int in fixes:
		var w := way_to(fixes[k])
		places[k][0] = w[0]
		places[k][1] = w[1]
	if fixes.has(0):
		station["brg"] = places[0][0]
		station["nm"] = places[0][1]


# --- weapons -------------------------------------------------------------------------------------------
func _weapons(_dt: float) -> void:
	if firing and not gun_firing:
		sound("gun_off")
	firing = gun_firing
	if not dc_ess:
		selected.clear()


## Why the bombs stay on, "" = they go.
func bombs_why() -> String:
	if not dc_ess: return "BOMBS: no electrical power"
	if at("master_arm") != 0: return "BOMBS: MASTER ARM is not at ARM"
	if not at("release") in [2, 3, 5, 6]: return "BOMBS: turn the RELEASE MODE knob to SGL, PRS or RIP"
	if from_stations().is_empty(): return "BOMBS: press the station buttons 4, 5, 7 and 8 first"
	return ""


func from_stations() -> Array:
	return selected.keys().filter(func(n: int) -> bool: return bombs(n) and has_store(n))


## [bombs for one press, seconds between them]
func bomb_plan() -> Array:
	var many := maxi(1, at("rip_qty_0") * 10 + at("rip_qty_1"))
	return [{2: 1, 3: 2, 5: many * 2, 6: many}.get(at("release"), 1), maxf(0.05, (at("rip_int_0") * 10 + at("rip_int_1")) * 0.01)]


func _release() -> void:
	asks.append("bomb")


func _jettison(which: Array) -> void:
	if not dc_ess or not (cb("stores_jett_1") or cb("stores_jett_2")):
		return
	if ground:
		say("Jettison is blocked by the weight on the wheels")
		return
	jett = which.filter(func(n: int) -> bool: return bombs(n) and has_store(n))
	if jett.is_empty():
		say("No bombs hang there. The other stations are bolted on")
		return
	asks.append("jettison")
	sound("clunk")


func press(id: String) -> void:
	match id:
		"eject_l", "eject_r":
			say("The seat is pinned: this aircraft is flown home")
		"canopy_jett":
			say("The canopy goes only together with the seat")
		"ladder":
			if ground: super(id)
		"mic":
			if at("ic_sel") == 1 and not ground: say("The crew chief's cord came out when you taxied")
			else: super(id)
		"ins_kmrk":
			super(id)
			if at("ins_mode") != 4 and at("ins_mode") != 0 and ac_ess: fixes[10 + (_marks - 1) % 6] = pos
		_:
			super(id)


# --- what the aircraft itself knows better ---------------------------------------------------------------
var spool := false                        # the engines were started from the MENU and run up by themselves
var spin := 0.0                           # how far they have come, 0..1
var lines := [true, true]                 # the hydraulic systems still hold their fluid
var real := {"flaps": 0.0, "brakes": 0.0, "canopy": 1.0}
var fires := [false, false]


func _engine(e: int, dt: float) -> void:
	if not spool:
		super(e, dt)
		return
	burning[e] = not ruined[e]
	starting[e] = burning[e]
	core[e] = 57.5 * spin if burning[e] else 0.0
	fan[e] = 24.0 * spin if burning[e] else 0.0
	itt[e] = lag(itt[e], (740.0 if spin < 0.8 else 505.0) if burning[e] else 15.0, dt, 2.5)
	flow[e] = lag(flow[e], 450.0 if burning[e] else 0.0, dt, 0.7)
	oil[e] = 59.0 * spin if burning[e] else 0.0


func _hydraulics(dt: float) -> void:
	super(dt)
	for e in 2:
		if not lines[e]: hyd[e] = 0.0
	flaps = real["flaps"]
	brakes_air = real["brakes"]


func _cabin(dt: float) -> void:
	super(dt)
	canopy = real["canopy"]
	sw["canopy_shell"] = canopy


## The bottles belong to the aircraft: A10PitSystems empties them.
func _fuel(dt: float) -> void:
	var was: float = sw["fire_disch"]
	sw["fire_disch"] = 1.0
	super(dt)
	sw["fire_disch"] = was


func _lamps() -> void:
	super()
	if not dc_ess: return
	for e in 2:
		if fires[e]: lit["FIRE_" + "LR"[e]] = 1.0 if _blink < 1.4 else 0.35
	if not ground and gear_pos > 0.98: lit["GEAR_HANDLE"] = 0.0
	if rwr_on and heard.any(func(r: Array) -> bool: return r[2] == RadarDefence.Level.LOCK): lit["RWR_LAUNCH"] = 1.0 if _blink < 1.0 else 0.0
	if aoa > 0.0 and path != Vector2.INF and not ground and gear_pos > 0.9:      # the indexer beside the glass, on the approach
		var ix := maxf(0.3, knob("refuel_lt"))
		lit["AOA_HIGH"] = ix if aoa > 20.5 else 0.0
		lit["AOA_OK"] = ix if aoa > 18.5 and aoa < 21.5 else 0.0
		lit["AOA_LOW"] = ix if aoa < 19.5 else 0.0
