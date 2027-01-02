class_name Helicopter
extends Node3D
## The flyable helicopter (Black Hawk, Huey or Mi-8, see AircraftDef): loads the model, runs the
## flight model, and maps controls, flight state and buttons onto the animations in the model.
##
## Desktop keys for testing: W/S collective, A/D pedals, arrow keys cyclic, E engine,
## 1-4 doors, 5 all doors, L lights, H auto hover, T assist, G tilt, C camera, M menu, R reset,
## Y replay.

const MODEL_PATH := "res://models/uh60.glb"
## Every aircraft in the world (BatterySaver moves them between two simulation steps).
const GROUP := "helicopters"

## Which aircraft this is. Set before adding to the tree; null = the one chosen in the menu.
var def: AircraftDef
## Menu button -> door clip, from the aircraft definition.
var DOORS := {}

## Flip any of these if a lever, needle or ball turns the wrong way on your model.
@export var cyclic_roll_sign := 1.0
@export var pedal_sign := 1.0
@export var attitude_pitch_sign := 1.0
@export var attitude_roll_sign := 1.0
## Main rotor cycles of the Rotor_Spin clip per second at 100 % RPM. The clip holds 4
## revolutions, so 1.075 is the real UH-60's 258 rpm.
@export var rotor_cycles_per_second := 1.075
@export var door_open_seconds := 1.0
## Hit zones and what they do (see HeliDamageModel). Another helicopter points at its own file.
@export var damage_definition := "res://data/damage/blackhawk.json"

## Something happened to the aircraft (see HeliDamageModel.pop_events), e.g. a passenger hit.
signal damage_event(event: Dictionary)
## A round hit the aircraft at `point` (world space).
signal hit_taken(point: Vector3, zones: Array)
## The airframe or a rotor hit the ground (see HeliFlightModel.impacts).
signal impact(event: Dictionary)
## Co-op: an enemy round crossed this aircraft while it is another player's (`remote`). In the
## aircraft's own frame, so the owner can trace it through their real damage model.
signal remote_round(local_from: Vector3, local_dir: Vector3, damage: float, round_id: String, speed: float)
## Co-op host: a homing missile was fired at this aircraft while it is another player's; their game
## gives the warning (and their AUTO flares).
signal remote_missile(from: Vector3, radar: bool)
## Co-op host: our squad logic opened or closed this (`remote`) aircraft's cabin doors; its pilot's
## game has to do it, since the doors come back in its state.
signal cabin_doors_requested(open: bool)

## Co-op: another player's aircraft. No flight model or controls run here; CoopWorld sets the
## flight state (fm.pos, basis, rpm, levers...) from the network and this node only draws it.
var remote := false
## Co-op: another player's aircraft (`remote` too) that this game's player sits in as the gunner:
## the guns, the sight and its missiles are his, the rest is his pilot's (CoopCrew).
var riding := false
const RIDER_ACTIONS := ["view", "sight", "station", "flir", "fcr", "display_zoom"]
## Remote door guns: [yaw, pitch, firing] per side, from the network.
var remote_guns := {}
## The rotor blades as the owner last reported them (broken stubs after a rotor strike).
var remote_blades_broken := Vector2i.ZERO
## Remote door guns fire their rounds into this (the replay's own tracers); null = no rounds.
var remote_bullets: Bullets
## Parked far out of sight (EnemyAirWing): neither simulated nor animated until it is needed.
var dormant := false
## Parked with everything stopped (EnemyAirWing): drawn and can be hit, but nothing in it runs.
var resting := false
## Flown by an AI pilot instead of the player (MarineDirector: the Marine rides in the back).
## Called every physics frame with dt in place of the player's controls and the flight model;
## it must set fm.pos / basis / vel / rpm / on_ground (and fm.crashed when it comes down). The
## damage model, the door guns and their AI crew work as on the player's own aircraft.
var autopilot: Callable

## Moves what hangs on the cargo hook before each step of the flight model (SlingOps), with dt.
var load_step: Callable
## What SlingOps shows of the load: where the one to hook up is (for the hover box), a line under the
## flight data, RELEASE flashing, and how far it hangs below (the chase camera backs off for it).
var hook_aid := {}
var load_line := ""
var load_alert := false
var load_drop := 0.0

var fm := HeliFlightModel.new()
## What the g does to a jet's pilot (the player's; the computer's fighters have their own).
var pilot_g := PilotG.new()
var _g_told := false
var _bent := 0.0                     # how much the airframe has been pulled past its limit
var _tips: Array[FxTrail] = []       # the vapour off the wing tips in a hard turn
var _tip := Vector3.ZERO
## Hover hold (AUTO HOVER in the menu): holds height, spot and heading until you move a control.
var hover := AutoHover.new()
var anim: HeliAnimator
var guns: DoorGuns
var damage: HeliDamageModel
var _red_msg_left := 0.0
## Autorotation coach: the phase last called out ("", "glide", "flare", "cushion").
var _auto_phase := ""
var _had_power := true
## How full the ground crew fills the tanks (MENU > FUEL LOAD); kept across aircraft swaps.
var fuel_load := 1.0
## The flight model's mass with full tanks (def.flight["mass"]); the fuel burnt comes off it.
var _full_mass := 0.0
var fx: DamageFx
var controls: TouchControls
## The ATGM sight picture is wanted (SIGHT button); AtgmSight reads it.
var model: Node3D
var lights_on := true
var spawn := Vector3.ZERO
var spawn_heading := 0.0
## Freight in the hold, kg (aeroplanes: palletised loads).
var cargo_kg := 0.0
var hold_full := false               # no room for troops: there is cargo in it (CargoOps)

var _door_target := {}       # anim name -> 0 or 1
## Retractable gear (AircraftDef.retractable_gear): 0 down, 1 up; Gear_Retract follows it.
var gear_target := 0.0
const GEAR_SECONDS := 6.0
const CANOPY_SECONDS := 6.5
const RAMP_ROLLING := 0.93           # the cargo ramp's lowest while the aeroplane rolls
## Rescue hoist: 1 = arm out and cable down to the ground (or its full length), 0 = in and stowed.
var hoist_target := 0.0
const HOIST_SWING_SECONDS := 3.0
const HOIST_CABLE_SPEED := 1.5      # m/s, about a real rescue hoist's speed with a light load
var _rotor_phase := 0.0
var _vis_collective := 0.0
var _vis_cyclic := Vector2.ZERO
var _vis_pedals := 0.0
var _was_crashed := false
var _blades: Array[Node3D] = []        # main rotor blades, then tail rotor blades
var _blur_mats: Array[StandardMaterial3D] = []
var _blur_alpha: Array[float] = []
var _blur_node: Node3D
var _prop_blur: PropBlur                # an aeroplane's spinning propellers
var _nav_mats: Array[StandardMaterial3D] = []
var _strobe_mats: Array[StandardMaterial3D] = []
var _strobe_t := 0.0
var _sweep := -1.0                    # the swinging wings, 0 forward to 1 back; -1 = not looked yet
var _keys_collective := 0.0
var _assist_before_hover := true
var _was_gunner := false
var _main_blade_count := 4
var _cannon_trigger := false
# set by the full cockpit's armament panel (FullPit): why a weapon is held back, "" = free to fire
var guns_safe := ""
var rockets_safe := ""
var missiles_safe := ""
var bombs_safe := ""
var bomb_run := [2, 0.0]              # how many bombs one press drops, and the seconds between two pairs
var bombs_dud := false                # dropped with the fuzes on SAFE
var pit_trigger := false              # the finger on the cockpit's own gun trigger
var _roll_told := false
var _bombs_due := 0
var _bombs_t := 0.0
var rocket_salvo := 1                 # pairs of rockets that one press sends off
var horn_off := false                 # the low rotor horn is switched off
var _salvo_left := 0
## The fixed gun's trigger when no player flies it (an enemy Mi-2's pilot).
var ai_cannon_trigger := false
var rockets: HeliRockets
## The pilot's fixed gun (the Gazelle's 20 mm cannon); fitted() is false on the others.
var cannon: FixedGun
## Free-fall bombs (the A-10); fitted() is false on the others.
var bombs: AirBombs
var drag_chute: DragChute             # the brake parachute of some jets
var reflex: ReflexSight            # the pilot's gunsight, on aircraft that have one
## Guided missiles (the Gazelle's HOT).
var missiles: HeliMissiles
## A jet's FIRE and WEAPON buttons.
var weapons := JetWeapons.new()
## Flare dispensers (FLARE button; AUTO with a missile warner).
var flares: Flares
## How far the nearest homing missile coming at us is (EnemyMissiles sets it), INF = none.
var incoming_missile_m := INF
## Where it is (for the warning scope), INF = none.
var incoming_missile_at := Vector3.INF
var _heard_missiles := {}             # who told (instance id) -> [metres, place, physics frame]
## Radar warning, jammers and chaff.
var radar := RadarDefence.new()
var _radar_seen_t := INF             # seconds since a radar was last on the scope
var _radar_was := -1
var _radar_said := 0.0
## Seconds the missile warning keeps the FLARE button flashing.
var _missile_alert := 0.0
## A launch call-out waiting for the crew to spot it (no missile warner): seconds, text.
var _launch_call := {}
## The gunner's sight camera (SIGHT button); null when the aircraft has none.
var sight: GunnerSight
var _was_sight := false
## The gunner's cockpit screen showing the sight (AircraftDef.sight_display), or null: then the
## sight fills the whole screen (the Gazelle).
var sight_display: SightDisplay
var _contact_source: Callable


## Where the gunner's radar (Apache FCR) finds its contacts: func(from, range) -> Array
## (Battlefield.radar_contacts). Kept across aircraft swaps.
func set_contact_source(f: Callable) -> void:
	_contact_source = f
	if sight_display:
		sight_display.contact_source = f
## The gun the sight lays (the Mi-24A's nose gun), or null. sight_gun_fire is the sight's GUN
## button; sight_gun_in_arc / sight_gun_on_target say whether the gun can reach the target point
## and is pointing at it (within about half a degree).
var sight_gun: DoorGunner
var sight_gun_fire := false
var sight_gun_in_arc := false
var sight_gun_on_target := false
## How fast the sight swings the gun, rad/s.
const SIGHT_GUN_SLEW := deg_to_rad(120.0)
## The AI pilot keeps at least this far (m, over the ground) from the laser dot while you aim:
## further from a vehicle, a little less from a spot on the ground.
const SIGHT_STANDOFF := 600.0
const SIGHT_STANDOFF_GROUND := 300.0


## The men drawn over the model's simple figures.
var crew_men: Array[CrewMan] = []
## The crew you can see in the seats: "pilot" / "copilot" -> CrewFigure.
var crew_figures := {}
## A co-op or replay aircraft: its crew's wounds as the owner's game sent them (-1: our own damage model).
var remote_crew := -1
var _crew_hp := {}
var _crew_was := 0
## The pilot took another aircraft at the base (Hangar): `def` and everything built from it
## (model, flight model, guns, rockets, damage zones) are new; the node stays the same.
signal aircraft_changed
## Back at the start after a crash or a RESET, cold.
signal was_reset
## The cockpit's ejection handle has been pulled (Ejection).
signal eject_pulled
## The crew or the missile warner called a missile launch at this aircraft (the warning tone).
signal missile_warned
## Where the last missile called was fired from, by the clock (12 = the nose).
var missile_clock := 12


func _ready() -> void:
	add_to_group(GROUP)
	if def == null:
		def = AircraftDef.by_id(GameSettings.aircraft())
	if not def.available():
		def = AircraftDef.by_id(AircraftDef.DEFAULT)
	_build()
	fm.reset(spawn, spawn_heading)
	if not anim.channels.is_empty():
		print("%s animations: " % def.display_name, ", ".join(PackedStringArray(anim.names())))


## Everything that comes from `def`.
func _build() -> void:
	DOORS = def.doors
	rotor_cycles_per_second = def.rotor_cycles_per_second
	damage_definition = def.damage_path
	_fit_flight_model()
	fm.configure(def.flight)
	_full_mass = fm.mass
	_load_model()
	_fit_attachments()
	CrewSeats.clear_plain(model, def)
	for n in def.hide_nodes:
		var h := model.find_child(n, true, false) as Node3D
		if h:
			h.visible = false
	anim = HeliAnimator.new(model)
	guns = DoorGuns.new(model, def)
	if rockets == null:
		rockets = HeliRockets.new()
		rockets.name = "Rockets"
		add_child(rockets)
	rockets.setup(self, def)
	if bombs == null:
		bombs = AirBombs.new()
		bombs.name = "Bombs"
		add_child(bombs)
	bombs.setup(self)
	if drag_chute == null:
		drag_chute = DragChute.new()
		drag_chute.name = "DragChute"
		add_child(drag_chute)
	drag_chute.setup(self)
	_bombs_due = 0
	cannon = FixedGun.new(model, def)
	cannon.catch_up = float(def.fixed_gun.get("fire_rate", 0.0)) > 30.0
	reflex = ReflexSight.new(model, def)
	if missiles == null:
		missiles = HeliMissiles.new()
		missiles.name = "Missiles"
		add_child(missiles)
	missiles.setup(self, def)
	weapons.setup(self)
	if flares == null:
		flares = Flares.new()
		flares.name = "Flares"
		add_child(flares)
	flares.setup(self, def)
	radar.setup(def.id)
	if not radar.chaff_thrown.is_connected(flares.chaff_puff):
		radar.chaff_thrown.connect(flares.chaff_puff)
	if def.sight_eye != Vector3.INF and missiles.has_missiles():
		sight = GunnerSight.new()
		sight.name = "Sight"
		add_child(sight)
		sight.setup(self, def.sight_eye)
		if not def.sight_fovs.is_empty():
			sight.zooms = def.sight_fovs
			sight.zoom_names = def.sight_fov_names
		missiles.target_point = func() -> Vector3:
			return sight.point if sight and sight.active else Vector3.INF
		if def.sight_gun != "" and guns and guns.guns.has(def.sight_gun):
			sight_gun = guns.guns[def.sight_gun]
			guns.sight_side = def.sight_gun
		if not def.sight_display.is_empty():
			sight_display = SightDisplay.new()
			add_child(sight_display)
			sight_display.setup(self, def.sight_display)
			sight.set_dot_layers(SightDisplay.SIGHT_ONLY_LAYER)
			if _contact_source.is_valid():
				sight_display.contact_source = _contact_source
	for id in DOORS:
		_door_target[DOORS[id]] = 0.0
	for a in def.doors_open_at_start:
		# a door with no button (the door-gun Gazelle's rear doors) stays locked open
		if _door_target.has(a):
			_door_target[a] = 1.0
		anim.set_value(a, 1.0)
	_find_effects()
	_prop_blur = PropBlur.fit(model, def)
	CanopyGlass.fit(model)
	for n in def.main_blades + def.tail_blades:
		var b := model.find_child(n, true, false) as Node3D
		if b:
			_blades.append(b)
	_main_blade_count = 0
	for n in def.main_blades:
		if model.find_child(n, true, false):
			_main_blade_count += 1
	damage = HeliDamageModel.from_file(damage_definition)
	damage.set_extinguishers(def.fire_bottles, def.fire_auto_first, def.fire_bottle_success)
	damage.fuel_load = fuel_load
	damage.fuel = damage.fuel_capacity * fuel_load
	_seat_crew()
	fx = DamageFx.new(damage)
	model.add_child(fx)
	for b in _blades:
		b.set_meta("rotor_blades", true)      # they snap off, they don't bend (AirframeWreck)
	fx.attach(model, _main_rotor_nodes(), def.id)
	fx.mirror = remote
	fx.world_parent = get_parent()
	fx.velocity = func() -> Vector3: return fm.vel
	var flying := fm           # not `self`: a torn-off tail is still falling after the aircraft was swapped for another
	fx.ground = func(p: Vector3) -> float: return float(flying.ground_height.call(p))
	AircraftLod.apply(model)     # small parts are not drawn far away (phones: fewer draw calls)
	AircraftDetails.fit(model, def.model_path)
	SunGlint.fit(model, def.model_path)
	crew_men = CrewMan.dress(model, def, crew_figures, guns.guns)
	crew_seats = CrewSeats.fit(model, def)      # after all that looks through the model for clips and meshes
	AircraftJoin.attach(model, def.model_path, _moving_parts(), _own_layer_parts())


## The crew as people who can be hit: a hit zone for every door gunner, and the figures in the
## seats (CrewFigure) that show who is wounded or dead.
func _seat_crew() -> void:
	crew_figures.clear()
	_crew_hp.clear()
	_crew_was = 0
	remote_crew = -1
	var to_model := model.global_transform.affine_inverse()
	for side: String in guns.guns:
		var g: DoorGunner = guns.guns[side]
		if g.skeleton == null or g.head_bone < 0:
			continue
		var x := to_model * g.skeleton.global_transform
		var head := x * g.skeleton.get_bone_global_pose(g.head_bone).origin
		var seat := x * g.skeleton.get_bone_global_pose(maxi(g.skeleton.find_bone("Pelvis"), 0)).origin
		var top := head.y + 0.2
		var low := seat.y - 0.15
		damage.add_gunner(side, Vector3((head.x + seat.x) * 0.5, (top + low) * 0.5, seat.z), Vector3(0.45, top - low, 0.5))
	if def.cockpit_hide.is_empty():
		return
	var mine: String = def.cockpit_hide[0]
	var other := mine.trim_suffix("_R") + "_L" if mine.ends_with("_R") else mine.trim_suffix("_L") + "_R"
	for item: Array in [["pilot", mine], ["copilot", other], ["copilot", "DoorGunner_L"]]:
		if damage.zone(item[0]) == null or crew_figures.has(item[0]) or item[1] == mine and item[0] != "pilot":
			continue
		var f := CrewFigure.find(model, item[1])
		if f:
			crew_figures[item[0]] = f


## Seats whose people have got out (bailed out, or the pilot on foot): nobody is drawn there.
var crew_out := {}
## A jet's ejection seats with its crew, null in the others.
var crew_seats: CrewSeats
## Two-seat jets whose models show the pilot only: the navigator gets out as well.
const BACK_SEATERS := ["tornado", "rf4", "su24"]


## The seats with somebody in them: "pilot", "copilot" (a gunship's front seat, a jet's back seat),
## "gunner_l", "gunner_r".
func people() -> Array:
	var out := ["pilot"]
	for s: String in ["copilot", "gunner_l", "gunner_r"]:
		if not _crew_nodes(s).is_empty() or s == "copilot" and (damage.zone(s) != null or def.id in BACK_SEATERS):
			out.append(s)
	return out.filter(func(s: String) -> bool: return not crew_out.has(s))


## Where the man in `seat` sits, in the aircraft's frame.
func seat_place(seat: String) -> Vector3:
	var z := damage.zone(seat)
	if z:
		return z.center
	var e := def.cockpit_eye
	return e if seat == "pilot" else e + Vector3(0, 0, 1.3)


## The people in `seats` are out of the aircraft: their seats are empty.
func set_crew_out(seats: Array) -> void:
	for s: String in seats:
		crew_out[s] = true
		for n: Node3D in _crew_nodes(s):
			n.visible = false
	if guns:
		guns.set_station("")
	_rejoin()


## Everyone is back in his seat (a new aircraft, or the pilot climbed in again).
func set_crew_back() -> void:
	if crew_out.is_empty():
		return
	for s: String in crew_out:
		for n: Node3D in _crew_nodes(s):
			n.visible = true
	crew_out.clear()
	_rejoin()


func _rejoin() -> void:
	var join := AircraftJoin.of(model)
	if join and join.joined():
		join.undo(false)


## What is drawn of the man in `seat`: body, arms and legs (the legs hang on the airframe, beside the body).
func _crew_nodes(seat: String) -> Array:
	var out := []
	if model == null:
		return out
	for side: String in guns.guns:
		var g: DoorGunner = guns.guns[side]
		if g.body and seat == gun_seat(side):
			var front: Array = crew_men.filter(func(m: CrewMan) -> bool: return m.near == g.body and m.gunner == null)
			out.append_array(front[0].figure_nodes() if front else [g.body])
	if crew_seats:
		var man := crew_seats.man(seat) if seat in ["pilot", "copilot"] else null
		return [man] if man else []
	if seat not in ["pilot", "copilot"] or def.cockpit_hide.is_empty():
		return out
	var mine: String = def.cockpit_hide[0]
	var stem := mine
	if seat == "copilot":
		if mine.ends_with("_R"):
			stem = mine.trim_suffix("_R") + "_L"
		elif mine.ends_with("_L"):
			stem = mine.trim_suffix("_L") + "_R"
		else:
			return out
	for n: Node3D in model.find_children(stem + "*", "Node3D", true, false):
		var rest := String(n.name).trim_prefix(stem)
		if rest == "" or rest.begins_with("_Arm") or rest.begins_with("_Leg"):
			out.append(n)
	return out


## Who is hurt now, from the damage model, or from the owner's game for a co-op or replay aircraft.
func crew_bits() -> int:
	return remote_crew if remote_crew >= 0 else (damage.crew_bits() if damage else 0)


## Which crew zone works the gun on `side`: the door gunner there, or a gunship's front-seater.
func gun_seat(side: String) -> String:
	var id := "gunner_" + side.to_lower()
	return id if damage.zone(id) else "copilot"


## Wounds onto the figures and the guns, before the animations are applied.
func _crew_before() -> void:
	var bits := crew_bits()
	var hands: String = damage.flying
	for i in HeliDamageModel.CREW_SEATS.size():
		var id: String = HeliDamageModel.CREW_SEATS[i]
		var state := (bits >> (i * 2)) & 3
		var f: CrewFigure = crew_figures.get(id)
		if f:
			f.state = state as CrewFigure.State
			f.flying = hands == id
			f.release(anim)
		var z := damage.zone(id)
		var hit := (bits != _crew_was and state > ((_crew_was >> (i * 2)) & 3))
		if z and remote_crew < 0:
			hit = z.hp < float(_crew_hp.get(id, z.hp)) - 0.01
			_crew_hp[id] = z.hp
		if hit and f:
			f.jolt()
		if hit and id.begins_with("gunner") and guns.guns.has(id.right(1).to_upper()):
			(guns.guns[id.right(1).to_upper()] as DoorGunner).jolt()
	_crew_was = bits
	for side: String in guns.guns:
		var g: DoorGunner = guns.guns[side]
		var seat := gun_seat(side)
		g.crew_state = (bits >> (HeliDamageModel.CREW_SEATS.find(seat) * 2)) & 3
		g.busy = seat == "copilot" and damage.flying == "copilot"


func _crew_after(dt: float) -> void:
	var up := global_transform.basis.orthonormalized().inverse() * Vector3.UP
	for f: CrewFigure in crew_figures.values():
		f.update(dt, up)
	for m: CrewMan in crew_men:
		if m.gunner == null:
			m.update(dt, up)


## The man at the gunner sight is dead, or flying because the pilot is.
func sight_unmanned() -> bool:
	return damage.zone("copilot") != null and (damage.crew_state("copilot") == 2 or damage.flying == "copilot")


## The other pilot has the controls and the player's own is dead: he looks out of that seat now
## (side by side only). The mirrored eye, or INF. A co-op gunner looks out of that seat too, in a
## gunship the front one.
func other_seat_eye() -> Vector3:
	if riding:
		if absf(def.cockpit_eye.x) > 0.2:
			return Vector3(-def.cockpit_eye.x, def.cockpit_eye.y, def.cockpit_eye.z)
		return def.sight_display.get("eye", Vector3.INF)
	if damage == null or damage.flying != "copilot" or damage.crew_state("pilot") < 2:
		return Vector3.INF
	var a := damage.zone("pilot")
	var b := damage.zone("copilot")
	if absf(a.center.x + b.center.x) > 0.1 or absf(a.center.x) < 0.2:
		return Vector3.INF
	return Vector3(-def.cockpit_eye.x, def.cockpit_eye.y, def.cockpit_eye.z)


## An aeroplane flies by another model than a helicopter; the world round it stays the same.
func _fit_flight_model() -> void:
	if not def.plane and not fm is PlaneFlightModel:
		return
	# (from one aeroplane to another too: each sets only what differs from the defaults)
	var old := fm
	fm = PlaneFlightModel.new() if def.plane else HeliFlightModel.new()
	for k in ["ground_height", "bed_height", "water_level", "obstacles", "wind", "turbulence", "assist", "agile", "pos", "basis"]:
		fm.set(k, old.get(k))


## The aeroplane's flight model, or null in a helicopter.
func wings() -> PlaneFlightModel:
	return fm as PlaneFlightModel


## Swap to another aircraft where this one stands (landed at the base): the old model, guns
## and damage go, the new one is built in its place, fully repaired, fuelled and armed, with
## the engines left as they were (the ground crew had it warmed up). Listeners re-read
## `def`, `guns`, `model` and `damage` on `aircraft_changed`.
func change_aircraft(new_def: AircraftDef) -> void:
	var at := fm.pos
	var heading := rad_to_deg(-fm.basis.get_euler().y)
	var engine := fm.engine_on
	var rpm := fm.rpm
	var bullets := guns.bullets if guns else null
	var crew := guns.crew if guns else null
	set_sight(false)
	hover.disengage()
	if sight_display:
		sight_display.free()
		sight_display = null
	if sight:
		sight.free()
		sight = null
	sight_gun = null
	sight_gun_fire = false
	_was_sight = false
	gear_target = 0.0
	hoist_target = 0.0
	cargo_kg = 0.0
	fm.gear_up = false
	model.free()
	model = null
	crew_out.clear()
	_door_target.clear()
	_blades.clear()
	_blur_mats.clear()
	_blur_alpha.clear()
	_blur_node = null
	_nav_mats.clear()
	_strobe_mats.clear()
	_was_crashed = false
	def = new_def
	# back to the flight model's own defaults before the new aircraft's numbers go on
	var fresh := HeliFlightModel.new()
	for k in fm.CONFIG_KEYS:
		fm.set(k, fresh.get(k))
	_build()
	guns.bullets = bullets
	guns.crew = crew
	cannon.bullets = bullets
	fm.reset(at, heading)
	fm.engine_on = engine
	fm.rpm = rpm
	if controls:
		controls.crash_dialog = {}
		_configure_controls()
	aircraft_changed.emit()


func attach_controls(c: TouchControls) -> void:
	controls = c
	controls.action.connect(_on_action)
	# the ASSIST mode picked last time (ON / AGILE / OFF), saved with the tilt settings
	fm.assist = controls.assist_mode != "off"
	fm.agile = controls.assist_mode == "agile"
	_assist_before_hover = fm.assist
	_configure_controls()


## Co-op: our pilot left the game. The aircraft is ours as it flies now.
func take_controls() -> void:
	set_sight(false)
	guns.set_station("")
	guns.feeds = {}
	guns.taken = {}
	riding = false
	remote = false
	remote_crew = -1
	fx.mirror = false
	fm.ang_vel = Vector3.ZERO
	controls.crew_seat = false
	controls.collective = fm.collective
	_configure_controls()
	if not fm.on_ground and not fm.crashed:
		_hover_on()


## The buttons this aircraft has (doors, fire bottles, rockets).
func _configure_controls() -> void:
	if model.has_meta("placeholder"):
		controls.show_message("%s not found: flying a placeholder" % def.model_path, 8.0)
	controls.rockets_fitted = not def.rocket_muzzles.is_empty()
	if def.fire_bottles.is_empty():
		controls.hidden_buttons["fire_ext"] = true
	else:
		controls.hidden_buttons.erase("fire_ext")
	if sight:
		controls.hidden_buttons.erase("sight")
	else:
		controls.hidden_buttons["sight"] = true
	controls.lever_name = "POWER" if def.plane else "COLL"
	controls.pedal_name = "RUDDER" if def.plane else "PEDALS"
	controls.craft = "jet" if def.plane else "heli"
	controls.arm = ""
	controls.arms_open = false
	for id in ["door_cockpit_l", "door_cockpit_r", "door_cabin_l", "door_cabin_r", "door_rear"]:
		controls.labels.erase(id)
	controls.labels.merge(def.door_labels, true)
	if def.plane:
		controls.hidden_buttons["hover"] = true
		controls.hidden_buttons.erase("flaps")
	else:
		controls.hidden_buttons.erase("hover")
		controls.hidden_buttons["flaps"] = true
	if def.plane and def.seats.is_empty():
		controls.hidden_buttons["drop"] = true       # nobody gets into a jet
	else:
		controls.hidden_buttons.erase("drop")
	if def.plane and wings().air_brake_cd > 0.0:
		controls.hidden_buttons.erase("air_brake")
	else:
		controls.hidden_buttons["air_brake"] = true
	if drag_chute and drag_chute.fitted():
		controls.hidden_buttons.erase("drag_chute")
	else:
		controls.hidden_buttons["drag_chute"] = true
	if def.retractable_gear:
		controls.hidden_buttons.erase("gear")
	else:
		controls.hidden_buttons["gear"] = true
	controls.rockets_left = rockets.left
	controls.weapon_buttons.clear()
	controls.jet_arms = []
	if weapons.fitted():
		controls.weapon_buttons["jet_fire"] = {"label": weapons.title(), "count": weapons.left()}
		_list_jet_arms()
	elif cannon.fitted():
		controls.weapon_buttons["cannon"] = {"label": "GUN", "count": cannon.ammo}
	if bombs.fitted() and not weapons.fitted():
		controls.weapon_buttons["bomb"] = {"label": "BOMBS", "count": bombs.left, "hue": Color(1.0, 0.72, 0.2)}
	if missiles.has_missiles() and not weapons.fitted():
		controls.weapon_buttons["missile"] = {"label": missiles.label(), "count": missiles.left}
	if flares.fitted():
		controls.weapon_buttons["flare"] = {"label": "FLARE", "count": flares.left}
	if flares.fitted() and def.missile_warner:
		controls.hidden_buttons.erase("flares_auto")
	else:
		controls.hidden_buttons["flares_auto"] = true
	for item: Array in [["jam_auto", radar.has_jammer], ["ir_jam", radar.has_ir]]:
		if item[1]:
			controls.hidden_buttons.erase(item[0])
		else:
			controls.hidden_buttons[item[0]] = true
	if def.hoist_deploy != "" and anim.has(def.hoist_deploy):
		controls.hidden_buttons.erase("hoist")
	else:
		controls.hidden_buttons["hoist"] = true
	if riding:                       # the pilot's weapons
		controls.rockets_fitted = false
		controls.weapon_buttons.clear()
		controls.jet_arms = []
	# door buttons this aircraft has no door for (the Mi-8 has no cockpit doors, only the Hip a rear one)
	for b in ["door_cockpit_l", "door_cockpit_r", "door_cabin_l", "door_cabin_r", "door_rear"]:
		if DOORS.has(b):
			controls.hidden_buttons.erase(b)
		else:
			controls.hidden_buttons[b] = true
	if DOORS.size() > 1: controls.hidden_buttons.erase("doors_all")
	else: controls.hidden_buttons["doors_all"] = true      # a jet's canopy has its own


func _list_jet_arms() -> void:
	controls.jet_arms = weapons.carried.map(func(k: String) -> Array: return [k, weapons.title(k), weapons.left(k)])
	controls.jet_arm = weapons.current()


func _load_model() -> void:
	if def == null:
		def = AircraftDef.new()
	if ResourceLoader.exists(def.model_path):
		var scene: PackedScene = load(def.model_path)
		model = scene.instantiate() as Node3D
	else:
		model = _placeholder()
	model.name = "Model"
	add_child(model)


## Make room for and hang the def's extra parts (the Mi-8's UPK-23 gun pods), before the guns
## look for their muzzle nodes.
func _fit_attachments() -> void:
	for node_name in def.mesh_trim:
		var mi := model.find_child(node_name, true, false) as MeshInstance3D
		if mi and mi.mesh:
			mi.mesh = _trimmed(mi.mesh, _model_xf(mi), float(def.mesh_trim[node_name].get("min_abs_x", INF)))
	for a: Dictionary in def.attachments:
		if not ResourceLoader.exists(str(a["scene"])):
			continue
		var part := (load(str(a["scene"])) as PackedScene).instantiate() as Node3D
		var prefix := str(a["name"])
		part.name = prefix
		for n in part.find_children("UPK_*", "", true, false):
			n.name = (n.name as String).replace("UPK_", prefix + "_")
		model.add_child(part)
		part.position = a["pos"]


## A node's transform relative to the model root.
func _model_xf(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != model:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## `mesh` without the triangles whose middle (in the model frame, through `xf`) lies more than
## `max_x` from the centreline.
static func _trimmed(mesh: Mesh, xf: Transform3D, max_x: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var st := SurfaceTool.new()
		st.create_from(mesh, si)
		st.index()
		var arr := st.commit_to_arrays()
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for k in range(0, idx.size(), 3):
			var c := (verts[idx[k]] + verts[idx[k + 1]] + verts[idx[k + 2]]) / 3.0
			if absf((xf * c).x) <= max_x:
				keep.append(idx[k])
				keep.append(idx[k + 1])
				keep.append(idx[k + 2])
		if keep.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(si))
	return out


## The main rotor (blades and the hub they hang from): the tail can break off, the rotor can't.
func _main_rotor_nodes() -> Array[Node]:
	var out: Array[Node] = []
	for n in def.main_blades:
		var b := model.find_child(n, true, false)
		if b == null:
			continue
		out.append(b)
		var p := b.get_parent()
		if p and p != model and p.name.to_lower().contains("rotor") and not p.name.to_lower().contains("tail"):
			out.append(p)
	var blur := model.find_child("RotorBlur", true, false)
	if blur:
		out.append(blur)
	return out


## Everything that moves, or is shown and hidden, on its own (AircraftJoin keeps it apart from
## the rest of the airframe).
func _moving_parts() -> Array:
	var out: Array = anim.moving_nodes()
	out.append_array(_blades)
	if _prop_blur:
		out.append_array(_prop_blur.blades)
	out.append(_blur_node)
	for g: DoorGunner in guns.guns.values():
		out.append_array([g, g.yaw_node, g.pitch_node, g.barrels, g.flash])
		if g.stow_in > 0.0:              # the whole mount slides in from the sill
			out.append(g.yaw_node.get_parent())
	out.append_array(missiles.rail_nodes())
	out.append_array(bombs.nodes())
	for m: Array in def.air_missiles:
		out.append(model.find_child(m[1], true, false))
	out.append_array(cannon.moving_nodes())
	out.append(reflex.glass)
	for n in def.cockpit_hide + def.full_pit_hides:
		out.append(model.find_child(n, true, false))
	out.append_array(model.find_children("*Troop*", "Node3D", true, false))
	for f: CrewFigure in crew_figures.values():
		out.append_array(f.parts())
	if def.hoist_node != "":
		out.append(model.find_child(def.hoist_node, true, false))
	return out


## Parts whose render layer is switched (a gunner hides his own body in first person).
func _own_layer_parts() -> Array:
	var out := []
	for g: DoorGunner in guns.guns.values():
		if g.body:
			out.append(g.body)
	return out


## A stand-in so the project runs before the real model is dropped into models/.
func _placeholder() -> Node3D:
	var root := Node3D.new()
	root.set_meta("placeholder", true)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 1.8, 9.0)
	body.mesh = bm
	body.position = Vector3(0, 1.4, -1.0)
	root.add_child(body)
	var boom := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.5, 0.6, 8.0)
	boom.mesh = bb
	boom.position = Vector3(0, 2.4, 6.0)
	root.add_child(boom)
	var rotor := MeshInstance3D.new()
	rotor.name = "Rotor"
	var rm := BoxMesh.new()
	rm.size = Vector3(16.0, 0.08, 0.5)
	rotor.mesh = rm
	rotor.position = Vector3(0, 3.45, 0)
	root.add_child(rotor)
	return root


## Rotor blur disc (hidden mesh in Blender) and the nav / anti-collision light materials.
func _find_effects() -> void:
	_blur_node = model.find_child("RotorBlur", true, false) as Node3D
	if _blur_node is MeshInstance3D:
		var mi := _blur_node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m is StandardMaterial3D:
				var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				d.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_blur_alpha.append(maxf(d.albedo_color.a, 0.35))
				_blur_mats.append(d)
				mi.set_surface_override_material(i, d)
		_blur_node.visible = false
	for n in ["NavLight_L", "NavLight_R"]:
		var mi := model.find_child(n, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if not m is StandardMaterial3D:
				continue
			var mat_name := String(m.resource_name)
			if mat_name.contains("Nav") or mat_name.contains("LightWhite"):
				var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				d.emission = d.albedo_color
				mi.set_surface_override_material(i, d)
				if mat_name.contains("LightWhite"):
					_strobe_mats.append(d)
				else:
					_nav_mats.append(d)


func _on_action(id: String) -> void:
	if riding and id not in RIDER_ACTIONS:
		return                       # the pilot's business
	if id.begins_with("pick_"):
		weapons.pick(id.trim_prefix("pick_"))
		return
	match id:
		"engine":
			fm.engine_on = not fm.engine_on
			if fm.engine_on and damage.fuel <= 0.0:
				controls.show_message("NO FUEL: THE ENGINES WON'T START", 2.0)
			else:
				controls.show_message("ENGINES STARTING" if fm.engine_on else "ENGINES OFF", 2.0)
		"fuel_load":
			set_fuel_load(FuelPlan.next_load(fuel_load))
			controls.show_message("FUEL LOAD %d%%: %s" % [roundi(fuel_load * 100.0),
				"THE FOB CREW FILLS TO IT" if fuel_load >= 0.99 else "LIGHTER, LIFTS MORE, FLIES LESS FAR"], 2.5)
		"doors_all":
			var any_closed := false
			for a in _door_target:
				if _door_target[a] < 0.5:
					any_closed = true
			for a in _door_target:
				_door_target[a] = 1.0 if any_closed else 0.0
		"lights":
			lights_on = not lights_on
		"hoist":
			hoist_target = 0.0 if hoist_target > 0.5 else 1.0
			controls.show_message("HOIST OUT: cable going down" if hoist_target > 0.5 else "HOIST IN: reeling the cable up", 2.0)
		"gear":
			if not def.retractable_gear:
				pass
			elif gear_target < 0.5 and fm.on_ground:
				controls.show_message("WEIGHT ON WHEELS: gear stays down", 1.5)
			else:
				gear_target = 0.0 if gear_target > 0.5 else 1.0
				if gear_target > 0.5 and _aerobatic() and not _roll_told:
					_roll_told = true
					controls.show_message("GEAR UP. Tilt all the way left or right and hold: it ROLLS", 4.0)
				else:
					controls.show_message("GEAR UP" if gear_target > 0.5 else "GEAR DOWN", 1.5)
		"flaps":
			if def.plane:
				_set_flaps()
		"drag_chute":
			_work_drag_chute()
		"air_brake":
			if def.plane:
				var w := wings()
				w.air_brake_target = 0.0 if w.air_brake_target > 0.0 else 1.0
				controls.show_message("SPEED BRAKES OUT: slower and steeper" if w.air_brake_target > 0.0 else "SPEED BRAKES IN", 1.5)
		"bomb":
			drop_bombs()
		"jet_weapon":
			weapons.next()
		"jet_fire":
			_fire_picked()
		"hover":
			if hover.engaged:
				_hover_off("AUTO HOVER OFF")
			else:
				_hover_on()
		"assist":
			if hover.engaged:
				_hover_off("")
			# ON (steady, gentle angles) -> AGILE (steeper angles, quicker) -> OFF (rate mode) -> ON
			if fm.assist and not fm.agile:
				fm.agile = true
				controls.show_message("ASSIST AGILE: rolls and loops, it stays where you put it and cannot stall" if _aerobatic()
						else "ASSIST AGILE: steeper nose-down and bank, still levels itself", 2.5)
			elif fm.assist:
				fm.assist = false
				fm.agile = false
				controls.show_message("ASSIST OFF: the stick sets the turn rate; it drifts back level slowly", 2.5)
			else:
				fm.assist = true
				controls.show_message("ASSIST ON: steady, levels itself when you centre", 2.0)
			controls.assist_mode = "off" if not fm.assist else ("agile" if fm.agile else "on")
			controls.save_settings()
		"reset":
			_reset()
		"tilt":
			controls.set_tilt(not controls.tilt_enabled)
			controls.show_message("TILT ON: centred on how you hold the phone now" if controls.tilt_enabled else "TILT OFF", 2.0)
		"crash_ok":
			_reset()
		"crash_continue":
			if controls:
				controls.crash_dialog = {}
		"view", "replay", "crash_replay":
			pass    # the camera / the replay listen for these
		"fire_ext":
			_fire_ext()
		"crew":
			if guns and guns.crew:
				guns.crew.weapons_free = not guns.crew.weapons_free
				controls.show_message("DOOR GUNNERS: WEAPONS FREE" if guns.crew.weapons_free
						else "DOOR GUNNERS: HOLD FIRE", 2.0)
		"rockets":
			var why := rockets.fire_pair() if rockets_safe == "" else rockets_safe
			if why != "":
				controls.show_message(why, 1.5)
			elif rocket_salvo > 1 and _salvo_left == 0:
				_salvo_left = rocket_salvo - 1
		"cannon":
			if guns_safe != "":
				controls.show_message(guns_safe, 1.5)
			elif cannon.ammo <= 0:
				controls.show_message("GUN EMPTY", 1.5)
		"flare":
			var why := flares.fire()
			if why != "" and why != "BUSY":
				controls.show_message(why, 1.5)
		"chaff":
			var why := radar.throw_chaff()
			if why != "" and why != "BUSY":
				controls.show_message(why, 1.5)
		"jam":
			var why := radar.press_jam()
			if why != "":
				controls.show_message(why, 1.5)
		"g_effects":
			GameSettings.g_effects = not GameSettings.g_effects
			GameSettings.save_settings()
			controls.show_message("G EFFECTS ON: hard turns can black you out" if GameSettings.g_effects else "G EFFECTS OFF", 2.0)
		"voice":
			GameSettings.voice_warnings = not GameSettings.voice_warnings
			GameSettings.save_settings()
		"jam_auto":
			radar.jam_mode = "manual" if radar.jam_mode == "auto" else "auto"
			controls.show_message("JAMMER AUTO: starts when a radar tracks you" if radar.jam_mode == "auto"
					else "JAMMER MANUAL: press JAM when a radar tracks you", 2.5)
		"ir_jam":
			radar.ir_on = not radar.ir_on
		"flares_auto":
			flares.auto = not flares.auto
			controls.show_message("FLARES AUTO: the missile warner throws them, you turn hard" if flares.auto
					else "FLARES MANUAL: press FLARE and turn hard when a missile is called", 2.5)
		"missile":
			var why := missiles.fire() if missiles_safe == "" else missiles_safe
			if why != "":
				controls.show_message(why, 1.5)
			elif sight and sight.active:
				controls.show_message("MISSILE AWAY: keep the crosshair on the target", 2.0)
			else:
				controls.show_message("%s AWAY: keep the cross on the target" % missiles.label(), 2.0)
		"sight", "station":
			if sight and controls:
				set_sight(not controls.sight_mode)
				controls.menu_open = false
		"flir":
			if sight:
				sight.flir = not sight.flir
				controls.show_message("SIGHT: " + ("FLIR, white hot" if sight.flir else "TV"), 1.2)
		"fcr":
			if sight_display:
				sight_display.radar_on = not sight_display.radar_on
				controls.show_message("FCR " + ("ON" if sight_display.radar_on else "OFF"), 1.2)
		"display_zoom":
			if sight_display:
				if not controls.sight_mode:
					set_sight(true)
				sight_display.zoomed = not sight_display.zoomed
				controls.menu_open = false
		_:
			if DOORS.get(id, "") == "Canopy_Open" and not fm.on_ground:
				controls.show_message("THE CANOPY STAYS SHUT IN THE AIR", 1.5)
			elif DOORS.has(id):
				var a: String = DOORS[id]
				_door_target[a] = 0.0 if _door_target[a] > 0.5 else 1.0


## Pull the burning engine's fire handle and fire the next bottle into it.
func _fire_ext() -> void:
	var bottle := damage.next_bottle()
	var z := damage.burning()
	var r := damage.discharge()
	if controls == null:
		return
	match r:
		"no_fire": controls.show_message("NO FIRE INDICATED", 1.5)
		"empty": controls.show_message("FIRE BOTTLES EMPTY: SHUT DOWN AND LAND", 2.5)
		"out", "still_burning":
			if z:
				controls.show_message("%s SHUT DOWN, %s BOTTLE FIRED" % [z.name, bottle], 2.0)


## FLAPS: up, half for take-off, full for landing. They stay in when it flies too fast for them.
func _set_flaps() -> void:
	var w := wings()
	var next := 0.5 if w.flap_target < 0.25 else (1.0 if w.flap_target < 0.75 else 0.0)
	if next > 0.75 and fm.airspeed_kt() > float(w.flap_limits_kt[1]):
		next = 0.0
	set_flaps(next)


## The flaps to 0, 0.5 or 1; false when it flies too fast for that.
func set_flaps(next: float) -> bool:
	var w := wings()
	var limit := float(w.flap_limits_kt[0 if next < 0.75 else 1])
	if next > w.flap_target and fm.airspeed_kt() > limit:
		controls.show_message("TOO FAST FOR FLAPS: SLOW DOWN BELOW %d KT" % int(limit), 2.0)
		return false
	w.flap_target = next
	controls.show_message(["FLAPS UP", "FLAPS HALF: for take-off", "FLAPS FULL: for landing"][roundi(next * 2.0)], 1.5)
	return true


## A jet the player flies: it rolls all the way round.
func _aerobatic() -> bool:
	return def.plane and wings().jet


func _hover_on() -> bool:
	if def.plane:
		return false
	var was := fm.assist
	var why := hover.engage(fm)
	if why != "":
		if controls:
			controls.show_message("AUTO HOVER: " + why, 2.0)
		return false
	_assist_before_hover = was
	if controls:
		controls.show_message("AUTO HOVER: holding %d ft" % int(hover.target_height * HeliFlightModel.FT), 2.0)
	return true


func _hover_off(text: String) -> void:
	hover.disengage()
	fm.assist = _assist_before_hover
	if controls and text != "":
		controls.show_message(text, 1.5)


## A jet's FIRE: the gun fires while it is held (_read_inputs), the rest goes one press at a time. Lock and launch are
## never written on the screen (the person's rule): the tone, the head-up display and the button's colour tell. A
## switch in the cockpit that holds a weapon back is named only where no head-up display shows it.
func _fire_picked() -> void:
	match weapons.current():
		"gun":
			if guns_safe != "" and def.hud_glass == "":
				controls.show_message(guns_safe, 1.5)
		"bomb":
			drop_bombs()
		_:
			var why := weapons.shoot()
			if weapons.current() == "camera":
				if why != "":
					controls.show_message(why, 1.5)
			elif missiles_safe != "" and def.hud_glass == "":
				controls.show_message(missiles_safe, 1.5)


## BOMBS: as many as the cockpit's release panel is set for, in pairs, one from each wing.
func drop_bombs() -> void:
	var why := bombs_safe
	if why == "" and fm.on_ground:
		why = "BOMBS: WEIGHT ON WHEELS"
	if why == "" and bombs.left <= 0:
		why = "NO BOMBS LEFT"
	if why != "":
		if def.hud_glass == "": controls.show_message(why, 1.5)      # else the glass and the button tell
	elif _bombs_due == 0:
		_bombs_due = int(bomb_run[0])
		_bombs_t = 0.0


func _drop_due(dt: float) -> void:
	if _bombs_due <= 0:
		return
	_bombs_t -= dt
	if _bombs_t > 0.0:
		return
	for k in mini(_bombs_due, 2):
		_bombs_due -= 1
		if fm.on_ground or not bombs.drop(bombs_dud): _bombs_due = 0
	_bombs_t = maxf(float(bomb_run[1]), 0.05)


## New blades fitted (FOB repair after a rotor strike).
func restore_blades() -> void:
	if fx and fx.wreck:
		fx.wreck.mend_blades("main")
		fx.wreck.mend_blades("tail")


## The base's mechanics have finished: new blades, the airframe straight, legs under it again.
func mended() -> void:
	restore_blades()
	fm.straighten()
	fm.gear_collapsed = false
	fm.legs_flat = false


## The blades of a rotor have hit something, `rpm` (0..1) when they did.
func _snap(main: bool, rpm: float, fresh := true) -> void:
	if fx == null or fx.wreck == null:
		return
	fx.wreck.world_parent = fx.world_parent
	var turn := -1.0 if fm.rotor_clockwise else 1.0
	if main:
		var hubs := [fm.MAIN_ROTOR_CENTER]
		if fm.TANDEM:
			hubs.append(fm.MAIN_ROTOR_CENTER_2)
		fx.wreck.snap_blades("main", _blades.slice(0, _main_blade_count), hubs, Vector3.UP, fm.MAIN_ROTOR_RADIUS, rpm * turn, fresh)
	else:
		fx.wreck.snap_blades("tail", _blades.slice(_main_blade_count), [fm.TAIL_ROTOR_CENTER], Vector3.RIGHT, fm.TAIL_ROTOR_RADIUS, rpm, fresh)


func _reset() -> void:
	hover.disengage()
	_was_crashed = false
	_auto_phase = ""
	_had_power = true
	restore_blades()
	set_crew_back()
	pilot_g.reset()
	_bent = 0.0
	if controls:
		controls.crash_dialog = {}
	fm.reset(spawn, spawn_heading)
	cargo_kg = 0.0
	damage.reset()
	guns.rearm()
	rockets.rearm()
	cannon.rearm()
	missiles.rearm()
	bombs.rearm()
	drag_chute.repack()
	weapons.rearm()
	_bombs_due = 0
	flares.rearm()
	radar.reset()
	_missile_alert = 0.0
	_launch_call = {}
	gear_target = 0.0
	hoist_target = 0.0
	if anim.has(def.gear_clip):
		anim.set_value(def.gear_clip, 0.0)
	fm.gear_up = false
	set_sight(false)
	fm.engine_on = false
	fm.rpm = 0.0
	if controls:
		controls.collective = 0.0
	was_reset.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var map := {KEY_E: "engine", KEY_1: "door_cockpit_l", KEY_2: "door_cockpit_r", KEY_3: "door_cabin_l",
		KEY_4: "door_cabin_r", KEY_5: "doors_all", KEY_V: "missile", KEY_K: "sight", KEY_L: "lights", KEY_N: "gear", KEY_J: "flaps", KEY_O: "air_brake", KEY_Z: "bomb", KEY_B: "jet_weapon", KEY_X: "jet_fire", KEY_H: "hover", KEY_T: "assist", KEY_G: "tilt", KEY_C: "view", KEY_R: "reset", KEY_Y: "replay", KEY_U: "crew"}
	if k.physical_keycode == KEY_M and controls:
		controls.menu_open = not controls.menu_open
	if map.has(k.physical_keycode) and controls:
		controls.action.emit(map[k.physical_keycode])


## Stop or restart everything in this aircraft (its own steps and all its parts').
func set_resting(on: bool) -> void:
	if on == resting:
		return
	resting = on
	global_transform = Transform3D(fm.basis, fm.pos)
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func _physics_process(dt: float) -> void:
	if dormant:
		return
	_missile_watch(dt)
	_radar_watch(dt)
	if remote:
		global_transform = Transform3D(fm.basis, fm.pos)
		if riding:
			_sight_pilot()
		return
	if autopilot.is_valid():
		_fly_autopilot(dt)
		return
	_read_inputs(dt)
	_red_msg_left -= dt
	_drop_due(dt)
	weapons.step(dt)
	if not fm.crashed:
		damage.update(dt, fm)
		damage.override_controls(fm, dt)
		var events := damage.pop_events()
		# the engines still turning but giving nothing (both shot out, flamed out, gearbox
		# seized): say so once, and let go of the hover hold before it bleeds the rotor dry
		var powered := fm.engine_on and fm.power_available > 0.0
		if _had_power and not powered and fm.engine_on and not fm.on_ground:
			events.append({"text": "ENGINE POWER LOST", "level": 2, "type": "power_lost", "zone": ""})
		_had_power = powered or not fm.engine_on
		for e: Dictionary in events:
			if e["type"] == "fuel_out":
				_flame_out()
			if e["type"] in ["power_lost", "hyd_fail", "tr_jam"] and hover.engaged:
				_hover_off("")
			# a red warning (ENGINE FIRE: what to do) stays up a moment over amber ones
			if controls and (e["level"] >= 2 or (e["level"] == 1 and _red_msg_left <= 0.0)):
				controls.show_message(_event_text(e), 3.0 if e["level"] >= 2 else 2.0)
				if e["level"] >= 2:
					_red_msg_left = 2.5
			damage_event.emit(e)
	# burnt fuel is weight gone: a long sortie ends lighter than it started
	fm.mass = fuel_mass()
	if def.plane:
		wings().thrust_offset = _thrust_offset()
		wings().stores_left = _weapon_kg(false) / maxf(_weapon_kg(true), 1.0)
	if load_step.is_valid():
		load_step.call(dt)
	fm.dangers = controls != null
	fm.speed_hold = controls != null and not hover.engaged
	fm.step(dt)
	if def.plane:
		_bear_g(dt)
	_rotor_dangers(dt)
	global_transform = Transform3D(fm.basis, fm.pos)
	for e: Dictionary in fm.pop_impacts():
		_on_impact(e)
	_take_blows()
	# wrecked: the wreck keeps moving; the player restarts with OK when they want to
	if fm.crashed and not _was_crashed:
		_was_crashed = true
		_crash_crew()
		_show_crash("CRASHED", fm.crash_reason, false)
		_post_crash_fire()
	if fm.crashed:
		# a burning wreck keeps burning (the damage model is no longer stepped)
		for z: HeliDamageModel.Zone in damage.zones:
			if z.on_fire:
				z.fire_t += dt


## Vortex ring and blade stall: a message with the way out as each one starts to bite.
## The player's jet: its pilot feels the g.
func feels_g() -> bool:
	return GameSettings.g_effects and def.plane and wings().jet and controls != null and not remote and not autopilot.is_valid() and not fm.crashed


## The g on the pilot, and on the airframe when somebody pulls it past what it is built for (only ASSIST OFF does).
func _bear_g(dt: float) -> void:
	var w := wings()
	if not feels_g():
		pilot_g.reset()
	else:
		pilot_g.step(1.0 if fm.on_ground else w.load_g, dt)
		if pilot_g.grey() > 0.5 and not _g_told:
			_g_told = true
			controls.show_message("TOO MANY G: you are blacking out, ease off the turn", 2.5)
	if not w.jet or fm.on_ground or fm.crashed or w.over_g <= 0.0:
		return
	var past := w.load_g / maxf(w.g_limit(), 1.0) - 1.1
	if past <= 0.0:
		return
	if _bent == 0.0 and controls:
		controls.show_message("OVER G: the wings are bending", 2.0)
	_bent += past * dt
	for z: HeliDamageModel.Zone in damage.zones:
		if z.id.begins_with("wing"):
			damage.damage_zone(z, z.max_hp * past * dt * 0.8)


## Thin white lines off the wing tips while it pulls hard.
func _tip_vapour() -> void:
	var w := wings()
	if not w.jet or fm.on_ground or w.load_g < 4.5 or fm.vel.length() < 110.0 or not is_visible_in_tree():
		for t in _tips:
			t.lift()
		return
	if _tips.is_empty():
		_tips = [FxTrail.new("vapour"), FxTrail.new("vapour")]
		for c: Array in def.flight["contacts"]:
			if c[1] == "fuselage" and (c[0] as Vector3).x > _tip.x:
				_tip = c[0]
	var reach := _tip
	if w.swept_span > 0.0:
		reach.x *= lerpf(1.0, w.swept_span / w.span, maxf(_sweep, 0.0))
		reach.z += _tip.x * 0.45 * maxf(_sweep, 0.0)
	_tips[0].step(global_transform * reach)
	_tips[1].step(global_transform * (reach * Vector3(-1, 1, 1)))


func _rotor_dangers(dt: float) -> void:
	_danger_said = maxf(0.0, _danger_said - dt)
	var text := ""
	if fm.in_vortex_ring:
		text = "VORTEX RING: LOWER COLLECTIVE, FLY FORWARD"
	elif fm.in_blade_stall:
		text = "BLADE STALL: SLOW DOWN, LOWER COLLECTIVE"
	if controls and text != "" and _danger_said <= 0.0 and _red_msg_left <= 0.0 and _missile_alert <= 0.0:
		controls.show_message(text, 2.0)
		_danger_said = 5.0


var _danger_said := 0.0


## The crew's look-out for missiles, whoever is flying: how long the warning stays up, and the
## call from a man who saw the smoke trail (missile_launched).
func _missile_watch(dt: float) -> void:
	_missile_alert = maxf(0.0, _missile_alert - dt)
	if incoming_missile_m != INF and _missile_alert > 0.0:
		_missile_alert = maxf(_missile_alert, 0.5)       # keep flashing while it is still coming
		if controls and def.missile_warner and not autopilot.is_valid():
			controls.show_message("MISSILE %d M%s" % [roundi(incoming_missile_m / 50.0) * 50,
				"  TURN HARD, FLARES AUTO" if flares.auto and flares.left > 0 else "  TURN HARD + FLARES!"], 0.3)
	if not _launch_call.is_empty():
		_launch_call["t"] = float(_launch_call["t"]) - dt
		if float(_launch_call["t"]) <= 0.0:
			var text := String(_launch_call["text"])
			_launch_call = {}
			if not fm.crashed:
				_call_launch(text)


## The warning receiver and the jammers. CHAFF and JAM come up beside FLARE while a radar is about.
func _radar_watch(dt: float) -> void:
	radar.ai = controls == null or autopilot.is_valid()
	radar.step(dt, remote and remote_missile.has_connections())
	if controls == null or remote:
		return
	var worst := radar.worst()
	var now := int(worst.get("level", -1))
	_radar_seen_t = 0.0 if now >= 0 else _radar_seen_t + dt
	_radar_said = maxf(0.0, _radar_said - dt)
	if now == RadarDefence.Level.LOCK and _radar_was < now and _radar_said <= 0.0 and not autopilot.is_valid():
		_radar_said = 6.0
		controls.show_message("RADAR LOCK %s: BREAK, GET LOW" % RadarDefence.clock(fm.pos, fm.basis, worst["pos"]), 2.0)
	_radar_was = now
	var about := _radar_seen_t < 8.0 or radar.jam_on
	_radar_button("chaff", radar.chaff_capacity > 0 and about,
		{"label": "CHAFF", "count": radar.chaff_left, "hue": Color(0.35, 0.72, 1.0)})
	_radar_button("jam", radar.has_jammer and about,
		{"label": "HOT" if radar.too_hot() else "JAM", "count": -1, "hue": Color(0.6, 0.6, 0.6) if radar.too_hot() else Color(0.4, 0.85, 0.4)})


func _radar_button(id: String, shown: bool, look: Dictionary) -> void:
	if shown:
		controls.weapon_buttons[id] = look
	else:
		controls.weapon_buttons.erase(id)


## The AI pilot has the controls (see `autopilot`): its damage events go out as usual (the
## pilot listens), without the cockpit warnings and the crash panel meant for a player pilot.
func _fly_autopilot(dt: float) -> void:
	if not fm.crashed:
		damage.update(dt, fm)
		for e: Dictionary in damage.pop_events():
			damage_event.emit(e)
	fm.mass = fuel_mass()
	if def.plane:
		wings().free_roll = false
	fm.still_rotor_dangers()
	fm.speed_hold = false
	autopilot.call(dt)
	global_transform = Transform3D(fm.basis, fm.pos)
	_take_blows()
	if fm.crashed and not _was_crashed:
		_was_crashed = true
		_crash_crew()
		_post_crash_fire()
	elif not fm.crashed:
		_was_crashed = false


## What the crash did to the crew (the damage model is not stepped any more: pass its events on).
func _crash_crew() -> void:
	damage.pop_events()
	damage.crash_crew(Battlefield.crash_severity(fm.worst_impact, fm.ditched, fm.main_rotor_struck))
	for e: Dictionary in damage.pop_events():
		damage_event.emit(e)


## A hard crash can split the fuel cells or lines onto the hot engines: the wreck burns. The
## crashworthy fuel system of a modern aircraft makes it rarer; water puts it out.
func _post_crash_fire() -> void:
	if fm.ditched or damage.any_fire():
		return
	var chance := smoothstep(12.0, 28.0, fm.worst_impact) * 0.75
	if fm.main_rotor_struck:
		chance += 0.1
	if damage.integrity() < 0.5:
		chance += 0.15          # already shot about
	if randf() < chance:
		set_wreck_burning()


## Set the wreck burning (an engine bay first), for the fire and smoke effects.
func set_wreck_burning() -> void:
	for z: HeliDamageModel.Zone in damage.zones:
		if z.system == "engine":
			z.on_fire = true
			return


## The aircraft's mass with the fuel it has on board now (full tanks = def.flight["mass"]).
func fuel_mass() -> float:
	if _full_mass <= 0.0 or damage == null:
		return fm.mass
	return _full_mass - maxf(0.0, damage.fuel_capacity - damage.fuel) + cargo_kg - fired_kg()


## What the bombs, missiles and rockets already gone weighed, kg.
func fired_kg() -> float:
	return _weapon_kg(true) - _weapon_kg(false)


const WEAPON_KG := {"fab250": 250.0, "mk82": 241.0, "gp1000": 454.0, "fab500": 500.0, "aim9": 86.0, "aim7": 230.0, "r27": 253.0, "r23": 223.0, "r60": 44.0,
	"agm65": 210.0, "kh29": 680.0, "hellfire": 46.0, "hot": 24.0, "tow": 19.0, "ataka": 49.0, "shturm": 46.0, "s8": 11.3, "s5": 5.1}


func _weapon_kg(full: bool) -> float:
	var kg := 0.0
	if bombs and bombs.fitted():
		kg += WEAPON_KG.get(def.bomb_kind, 230.0) * (bombs.capacity() if full else bombs.left)
	if missiles:
		kg += WEAPON_KG.get(def.missile_kind, 24.0) * (def.missile_muzzles.size() if full else missiles.left)
	if rockets:
		kg += WEAPON_KG.get(def.rocket_kind, 10.4) * (def.rockets_per_pod * def.rocket_muzzles.size() if full else rockets.left)
	if weapons and weapons.fitted():
		for m: Array in (def.air_missiles if full else weapons.missiles):
			kg += WEAPON_KG.get(m[0], 80.0)
	return kg


## The lost engines' share of the power, each times how far right of the middle it hangs, m.
func _thrust_offset() -> float:
	var out := 0.0
	for z: HeliDamageModel.Zone in damage.zones:
		if z.system == "engine" and (z.hp <= 0.0 or z.shut_down or z.flamed_out):
			out += float(z.p("power_share", 0.25)) * z.center.x
	return out


## The fuel load the ground crew fills to next time (and what a restart starts with).
func set_fuel_load(load: float) -> void:
	fuel_load = clampf(load, 0.1, 1.0)
	damage.fuel_load = fuel_load


## Tanks dry: both engines quit. The pilot has to lower the lever and autorotate; the auto hover
## lets go, as it would hold the lever up and bleed the rotor dry.
func _flame_out() -> void:
	fm.engine_on = false
	if hover.engaged:
		_hover_off("")


## The message for a damage event, with what to do about it (engine fire, engine out,
## tail rotor, hydraulics).
func _event_text(e: Dictionary) -> String:
	var t: String = e["text"]
	if def.plane:
		return _plane_event_text(e)
	var z := damage.zone(String(e.get("zone", "")))
	var sys := z.system if z else ""
	var fast := fm.airspeed_kt() > 40.0
	if e["type"] == "fuel_out":
		return "FUEL EXHAUSTED: LOWER COLLECTIVE AND AUTOROTATE"
	if e["type"] == "power_lost":
		return "NO ENGINE POWER: LOWER COLLECTIVE AND AUTOROTATE"
	if sys == "engine" and e["type"] in ["engine_out", "destroyed"]:
		if fm.power_available > 0.0:
			return t + ": SINGLE ENGINE, EASE THE COLLECTIVE"
		return t + ": LOWER COLLECTIVE AND AUTOROTATE"
	if sys == "transmission" and e["type"] == "destroyed":
		return t + ": AUTOROTATE NOW"
	if (sys == "tail_rotor" or sys == "tail_boom") and e["type"] == "destroyed":
		if fast:
			return t + ": KEEP YOUR SPEED, RUN-ON LANDING"
		return t + ": ENGINE OFF AND AUTOROTATE"
	if e["type"] == "tail_off":
		return t + ": ENGINE OFF AND AUTOROTATE"
	if e["type"] == "tr_jam":
		return t + ": STEER THE NOSE WITH COLLECTIVE, RUN-ON LANDING"
	if e["type"] == "hyd_fail":
		return "HYDRAULICS FAILED: CONTROLS HEAVY, LAND AS SOON AS YOU CAN"
	if e["type"] == "tr_oil":
		return t + ": LAND BEFORE THE TAIL ROTOR QUITS"
	if e["type"] == "fire":
		if def.fire_bottles.is_empty():
			return t + ": ENGINE OFF AND AUTOROTATE"
		if damage.bottles_left > 0 and not damage.auto_first_shot:
			return t + (": press FIRE, the switch" if controls and controls.gone("fire_ext") else ": MENU > FIRE EXT")
	return t


## The same for an aeroplane: it glides, and it flies on half of its engines.
func _plane_event_text(e: Dictionary) -> String:
	var t: String = e["text"]
	var z := damage.zone(String(e.get("zone", "")))
	match String(e["type"]):
		"fuel_out", "power_lost":
			return "NO POWER: GLIDE AT %d KT AND PICK A FIELD" % int(wings().glide_kt)
		"hyd_fail":
			return "HYDRAULICS FAILED: CONTROLS HEAVY, LAND AS SOON AS YOU CAN"
		"tail_off":
			return t
		"fire":
			if damage.bottles_left > 0:
				return t + (": press FIRE, the switch" if controls and controls.gone("fire_ext") else ": MENU > FIRE EXT")
	if z and z.system == "engine" and e["type"] in ["engine_out", "destroyed"]:
		return t + (": MORE POWER ON THE OTHER%s, KEEP ABOVE %d KT" % ["S" if damage.zone("engine_3") else "", int(wings().engine_out_kt)]
				if fm.power_available > 0.4 else ": HOLD %d KT, LAND NOW" % int(wings().glide_kt))
	return t


## What a hit on the ground does to the aircraft, and what the player is told.
func _on_impact(e: Dictionary) -> void:
	var speed: float = e["speed"]
	match e["part"]:
		"main_rotor":
			damage.damage_zone(damage.zone("main_rotor"), 9999.0)
			_snap(true, speed)
		"tail_rotor":
			damage.damage_zone(damage.zone("tail_rotor"), 9999.0)
			_snap(false, speed)
		_:
			if speed > 7.0:
				damage.damage_zone(damage.zone("fuselage"), (speed - 6.0) * 40.0)
	impact.emit(e)
	if controls == null:
		return
	if e["crash"] and not fm.crashed:
		# still in one piece enough to fly, maybe: the player chooses
		_show_crash("CRASH LANDING", e["text"], true)
	elif not e["crash"]:
		controls.show_message(e["text"], 2.0)


## Hits that bend the airframe: the wreck shows them, and a hard one breaks the tail off.
func _take_blows() -> void:
	for b: Array in fm.pop_blows():
		if fx == null or fx.wreck == null or fx.wreck.blows.size() >= AirframeWreck.MAX_BLOWS:
			return
		var at: Vector3 = b[0]
		var part: String = b[4]
		var speed: float = b[2]
		damage.bent = true
		# the blades bend down as it hits and strike the ground or the boom. (Not main_rotor_struck:
		# that is a rotor flown into something, which is worse for the people in the cabin.)
		if speed > 9.0 and fm.crashed and not blades_broken().x and not def.plane and _main_blade_count > 0:
			fm.rotor_brake = maxf(fm.rotor_brake, 1.2)
			damage.damage_zone(damage.zone("main_rotor"), 9999.0)
			_snap(true, fm.rpm)
		if part == "gear":
			# all the legs give way together
			for i in fm.GEAR_COUNT:
				var leg: Vector3 = fm.CONTACTS[i][0]
				leg.y = fm.leg_drop()
				fx.strike([leg, b[1], speed, b[3], randi() % 100000])
			continue
		fx.strike([at, b[1], speed, b[3], randi() % 100000])
		# a boom breaks where it is thinnest when the tail or the belly comes down hard
		var boom := damage.zone("tail_boom")
		if boom and not damage.tail_separated and randf() < smoothstep(8.0 if part == "tail" else 11.0, 20.0, speed):
			damage.damage_zone(boom, 9999.0)
			damage.tail_separated = true
			fm.tail_off = true


func _show_crash(title: String, text: String, can_continue: bool) -> void:
	if controls:
		controls.crash_dialog = {"title": title, "text": text, "continue": can_continue}


func _read_inputs(dt: float) -> void:
	if controls == null:
		# an AI crew (EnemyGunship) holds the fixed gun's trigger through ai_cannon_trigger
		_cannon_trigger = ai_cannon_trigger and cannon != null and cannon.fitted() and not fm.crashed
		return
	# keyboard on top of touch, for testing on a computer
	var kc := 0.0
	if Input.is_physical_key_pressed(KEY_W): kc += 1.0
	if Input.is_physical_key_pressed(KEY_S): kc -= 1.0
	if kc != 0.0:
		controls.collective = clampf(controls.collective + kc * 0.5 * dt, 0.0, 1.0)
	var kp := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var kx := float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
	var ky := float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN))
	if def.plane:
		wings().free_roll = wings().jet
	fm.collective = controls.collective
	fm.pedals = clampf(controls.pedals + kp, -1.0, 1.0)
	fm.cyclic = (controls.cyclic_input() + Vector2(kx, ky)).limit_length(1.0)
	if feels_g() and pilot_g.hands() < 1.0:
		fm.cyclic *= pilot_g.hands()
		fm.pedals *= pilot_g.hands()
	_sight_pilot()
	# going to a door gun in a slow hover: the hover hold flies while you shoot
	if controls.gunner_mode and not _was_gunner and not hover.engaged and hover.engage_problem(fm) == "":
		_hover_on()
	_was_gunner = controls.gunner_mode
	# rockets: hold the round ROCKETS button (or X) to ripple pairs; HeliRockets paces them
	if controls.rockets_fitted and not controls.gunner_mode and rockets.left > 0 \
			and (controls.rocket_trigger or Input.is_physical_key_pressed(KEY_X)):
		rockets.fire_pair()
	controls.rockets_left = rockets.left
	# fixed gun: hold GUN (or F)
	_cannon_trigger = cannon.fitted() and not controls.gunner_mode and not fm.crashed \
			and (bool(controls.weapon_trigger.get("cannon", false)) or (weapons.current() == "gun" and bool(controls.weapon_trigger.get("jet_fire", false))) or pit_trigger or Input.is_physical_key_pressed(KEY_F))
	if feels_g() and not pilot_g.awake():
		_cannon_trigger = false
	if controls.weapon_buttons.has("jet_fire"):
		var held := weapons.locked()
		_list_jet_arms()
		controls.weapon_buttons["jet_fire"].merge({"label": weapons.title(), "count": weapons.left(),
			"hue": Color(0.3, 0.9, 0.35) if held else Color(0.95, 0.3, 0.2)}, true)
	if controls.weapon_buttons.has("cannon"):
		controls.weapon_buttons["cannon"]["count"] = cannon.ammo
	if controls.weapon_buttons.has("bomb"):
		controls.weapon_buttons["bomb"]["count"] = bombs.left
	if controls.weapon_buttons.has("missile"):
		controls.weapon_buttons["missile"]["count"] = missiles.left
	if controls.weapon_buttons.has("flare"):
		controls.weapon_buttons["flare"]["count"] = flares.left
	if hover.engaged:
		if hover.pilot_override(fm.cyclic, fm.pedals, controls.collective):
			_hover_off("AUTO HOVER OFF: you have control")
		else:
			hover.step(fm, dt)
			if hover.engaged:
				controls.collective = fm.collective    # the lever is back-driven, as in the real one
			else:
				_hover_off("AUTO HOVER OFF")


## Into or out of the gunner sight. In it the AI pilot flies (a steady hover).
func set_sight(on: bool) -> void:
	if sight == null or controls == null:
		return
	on = on and not fm.crashed
	if on and sight_unmanned():
		controls.show_message("NOBODY AT THE GUNNER'S SIGHT", 2.0)
		return
	if on and guns and guns.taken.has("S"):
		controls.show_message("%s HAS THE SIGHT" % guns.taken["S"], 2.0)
		return
	if on == controls.sight_mode:
		return
	controls.sight_mode = on
	if on:
		if guns and guns.station != "":
			guns.set_station("")
		controls.menu_open = false
		sight.enter()
		if sight_display:
			controls.show_message("GUNNER: the aim stick moves the sight camera, DISPLAY zooms onto the screen", 3.0)
		else:
			controls.show_message("SIGHT: swipe to aim, ZOOM, hold the crosshair on the target and FIRE", 3.0)
	else:
		sight.leave()
	if sight_display:
		sight_display.set_active(on)
		if sight_gun and sight_gun.body and not sight_gun.first_person:
			sight_gun.body.layers = DoorGunner.BODY_HIDDEN_LAYER if on else 1
	if not on:
		hover.face_yaw = INF
		hover.drift_speed = AutoHover.MAX_DRIFT_SPEED
		controls.show_message("PILOT" if not riding else "LOOKING OUT", 1.5)


## While you look through the sight the AI pilot hovers, turns the nose to where you look and
## backs off if the laser dot is too close.
func _sight_pilot() -> void:
	if sight == null:
		return
	if controls.sight_mode and (fm.crashed or sight_unmanned()):
		set_sight(false)
	if sight.active and not controls.sight_mode:     # left from elsewhere (GUNNER button)
		sight.leave()
		if sight_display:
			sight_display.set_active(false)
			if sight_gun and sight_gun.body and not sight_gun.first_person:
				sight_gun.body.layers = 1
		hover.face_yaw = INF
		hover.drift_speed = AutoHover.MAX_DRIFT_SPEED
	var on := controls.sight_mode
	controls.lit["sight"] = on
	if on and not _was_sight and not hover.engaged and not riding:
		var was_assist := fm.assist
		var why := hover.engage_for_sight(fm)
		if why == "":
			_assist_before_hover = was_assist
			controls.show_message("SIGHT: the pilot holds a hover at %d ft" % int(hover.target_height * HeliFlightModel.FT), 2.5)
		elif why != "lift off first":
			controls.show_message("SIGHT: the pilot can't hover (%s)" % why, 2.5)
	_was_sight = on
	if not on:
		_release_sight_gun()
		_watch_sight_from_gun()
		return
	sight.update()
	_lay_sight_gun(get_physics_process_delta_time())
	if not hover.engaged:
		return
	hover.face_yaw = sight.yaw
	if sight.point != Vector3.INF:
		var away := Vector3(fm.pos.x - sight.point.x, 0.0, fm.pos.z - sight.point.z)
		var dist := away.length()
		var want := SIGHT_STANDOFF if sight.on_vehicle else SIGHT_STANDOFF_GROUND
		if dist < want - 50.0 and dist > 1.0:
			var spot := sight.point + away / dist * want
			hover.target_pos = Vector3(spot.x, hover.target_pos.y, spot.z)


## At the gun station beside the sight's screen (the Hind's nose gun): the sight looks along the gun and
## its picture is on the screen, as when the gunner uses the sight itself.
func _watch_sight_from_gun() -> void:
	if sight_display == null:
		return
	var at_gun := sight_gun != null and guns != null and guns.station == def.sight_gun and not fm.crashed
	if at_gun:
		sight.follow(sight_gun.barrel_dir())
	elif sight_display.screen.visible:
		sight._dot.visible = false
	if sight_display.screen.visible != at_gun:
		sight_display.set_active(at_gun)


## The sight lays the nose gun on the target point: the gunner holds the crosshair, the gun
## follows it, aiming above for the drop over the range and ahead for the helicopter's own
## motion. GUN (or J) fires it while the sight is up.
func _lay_sight_gun(dt: float) -> void:
	if sight_gun == null or guns == null:
		return
	var xf := sight.eye_transform()
	var from := sight_gun.muzzle_point()
	var dir := -xf.basis.z
	if sight.point != Vector3.INF:
		dir = Ballistics.aim_dir(from, sight.point, sight_gun.round_id, fm.vel, 3, sight_gun.muzzle_velocity)
	sight_gun_in_arc = sight_gun.slew_to(dir, dt, SIGHT_GUN_SLEW)
	sight_gun_on_target = sight_gun_in_arc and sight_gun.barrel_dir().dot(dir) > cos(deg_to_rad(0.5))
	var key := Input.is_physical_key_pressed(KEY_J) and controls.crash_dialog.is_empty()
	guns.sight_trigger = (sight_gun_fire or key) and not fm.crashed


func _release_sight_gun() -> void:
	sight_gun_fire = false
	sight_gun_in_arc = false
	sight_gun_on_target = false
	if guns:
		guns.sight_trigger = false


## With a simulation slower than the screen (BatterySaver.glides): between two steps the aircraft
## carries on at its speed and turn rate, so it and the view from it move every frame. `ahead` =
## seconds since the last step. unglide() puts it back before the next one: nothing that is
## worked out in a step ever sees the drawn position.
func glide(ahead: float) -> void:
	if dormant or resting or remote or fm.crashed or not can_process():
		return
	var r := fm.ang_vel * ahead
	var b := fm.basis * Basis(Vector3.RIGHT, r.x) * Basis(Vector3.UP, r.y) * Basis(Vector3.BACK, r.z)
	global_transform = Transform3D(b, fm.pos + fm.vel * ahead)
	_glided = true


func unglide() -> void:
	if _glided:
		_glided = false
		global_transform = Transform3D(fm.basis, fm.pos)


var _glided := false
var _hud_t := 0.0

func _process(dt: float) -> void:
	if dormant or (remote and not is_visible_in_tree()):
		return      # an AI or other player's aircraft that is not drawn (parked far away)
	_animate(dt)
	if def.plane:
		_tip_vapour()
	# the display is drawn about 30 times a second (TouchControls.REDRAW_EVERY): no use working
	# it out more often
	_hud_t -= dt
	if _hud_t <= 0.0:
		_hud_t = TouchControls.REDRAW_EVERY
		_update_hud()


func _animate(dt: float) -> void:
	# flight controls: the levers, blades, swashplate and pedals follow the pilot's hands
	var s := 1.0 - exp(-dt * 12.0)
	_vis_collective = lerpf(_vis_collective, fm.collective, s)
	_vis_cyclic = _vis_cyclic.lerp(fm.cyclic, s)
	_vis_pedals = lerpf(_vis_pedals, fm.pedals, s)
	anim.set_value("Collective", _vis_collective)
	anim.set_value("Cyclic_Pitch", 0.5 - 0.5 * _vis_cyclic.y)
	anim.set_value("Cyclic_Roll", 0.5 + 0.5 * _vis_cyclic.x * cyclic_roll_sign)
	anim.set_value("Pedals", 0.5 + 0.5 * _vis_pedals * pedal_sign)

	# rotors: main and tail turn together off one phase, scaled by rotor RPM
	_rotor_phase = fposmod(_rotor_phase + fm.rpm * rotor_cycles_per_second * dt, 1.0)
	anim.set_value("Rotor_Spin", _rotor_phase)
	anim.set_value("TailRotor_Spin", _rotor_phase)
	anim.set_value("Gauge_RotorRPM", fm.rpm / 1.1)
	anim.set_value("Gauge_Torque", clampf(fm.torque * 0.9, 0.0, 1.0))

	# stabilator follows airspeed, as on the real aircraft
	var stab := (fm.stabilator_deg() + 10.0) / 50.0
	anim.set_value("Stabilator_Pitch", stab)
	anim.set_value("Gauge_Stabilator", stab)

	# doors
	for a in _door_target:
		var v := anim.get_value(a)
		var to: float = _door_target[a]
		if a == "Ramp_Open" and def.plane:
			if not fm.on_ground:
				to = minf(to, def.ramp_level)      # level in the air, for drops
			elif fm.vel.length() > 1.0:
				to = minf(to, RAMP_ROLLING)        # just off the ground while it rolls
		if a == "Canopy_Open" and fm.vel.length() > 20.0:
			to = 0.0
			_door_target[a] = 0.0
		anim.set_value(a, move_toward(v, to, dt / (CANOPY_SECONDS if a == "Canopy_Open" else door_open_seconds if not def.plane or a != "Ramp_Open" else 5.0)))
	_update_hoist(dt)
	# landing gear: once any of it has left the down lock the aircraft lands on its belly
	if def.retractable_gear and anim.has(def.gear_clip):
		var gv := move_toward(anim.get_value(def.gear_clip), gear_target, dt / GEAR_SECONDS)
		anim.set_value(def.gear_clip, gv)
		fm.gear_up = gv > 0.02
		if def.plane:
			wings().gear = 1.0 - gv
	if def.plane:
		_wing_surfaces()

	# instruments, pilot and copilot (an AI aircraft's only when the camera is close enough to see
	# them: channels that keep their value cost nothing in anim.apply())
	if not remote or _camera_within(40.0):
		_gauges()

	var near := not remote or _camera_within(120.0)
	_crew_before()
	anim.apply()
	if near:
		_crew_after(dt)
	if def.gun_needs_door:
		for i in 2:
			var side: String = ["L", "R"][i]
			var a: String = def.cabin_doors[i] if i < def.cabin_doors.size() else ""
			if anim.has(a):
				guns.set_stowed(side, anim.get_value(a) < 0.9)
	if remote:
		_remote_guns(dt)
	else:
		guns.heli_basis = fm.basis
		guns.crew_allowed = not fm.crashed
		guns.sight_busy = sight != null and sight.active
		guns.update(dt, fm.vel)
		if _salvo_left > 0:                      # the rest of a salvo follows the first pair
			var before := rockets.left
			if fm.crashed or before <= 0 or rockets.fire_pair() != "": _salvo_left = 0
			elif rockets.left < before: _salvo_left -= 1
		if cannon.fitted():
			cannon.update(dt, _cannon_trigger and guns_safe == "", fm.vel)

	# rotor blur fades in as the rotor comes up to speed
	if _blur_node:
		var b := smoothstep(0.55, 0.95, fm.rpm)
		_blur_node.visible = b > 0.01
		for i in _blur_mats.size():
			_blur_mats[i].albedo_color.a = _blur_alpha[i] * b

	# nav lights steady, white anti-collision light flashing once a second
	_strobe_t = fposmod(_strobe_t + dt, 1.0)
	for m in _nav_mats:
		m.emission_enabled = lights_on
		m.emission_energy_multiplier = 3.0
	for m in _strobe_mats:
		m.emission_enabled = lights_on and _strobe_t < 0.12
		m.emission_energy_multiplier = 8.0


## The MENU's button: in the air it is armed for the touchdown, on the runway it opens at once; pressed again it goes.
func _work_drag_chute() -> void:
	var c := drag_chute
	if not c.fitted():
		return
	match c.state:
		DragChute.OUT:
			c.release()
			say_drag_chute("DRAG CHUTE LET GO")
		DragChute.GONE:
			say_drag_chute("DRAG CHUTE: used up, a new one is packed at the base")
		_:
			if not fm.on_ground:
				c.armed = not c.armed
				say_drag_chute("DRAG CHUTE ARMED: it opens once you are down, below %d KNOTS" % roundi(c.limit_kt()) if c.armed else "DRAG CHUTE: not armed")
			elif fm.airspeed_kt() < 30.0:
				say_drag_chute("DRAG CHUTE: only while you roll fast")
			else:
				c.pull()
				say_drag_chute("DRAG CHUTE OUT: press it again to let it go")


func say_drag_chute(text: String) -> void:
	if controls:
		controls.show_message(text, 3.0)


func _chute_tip() -> String:
	if not drag_chute.fitted() or drag_chute.state != DragChute.PACKED or drag_chute.armed:
		return ""
	return ", then the %s" % ("DRAG CHUTE in the cockpit" if controls.in_pit.has("drag_chute") else "DRAG CHUTE in the MENU")


## Flaps, ailerons, elevator and rudder, and the propellers' blur.
func _wing_surfaces() -> void:
	var w := wings()
	if remote:
		w.flap = move_toward(w.flap, w.flap_target, get_process_delta_time() / w.flap_seconds)
	w.ramp = anim.get_value("Ramp_Open")
	anim.set_value("Flaps_Down", w.flap)
	anim.set_value("SpeedBrake", w.air_brake)
	anim.set_value("Aileron", 0.5 + 0.5 * _vis_cyclic.x)
	anim.set_value("Elevator", 0.5 - 0.5 * _vis_cyclic.y)
	anim.set_value("Rudder", 0.5 + 0.5 * _vis_pedals)
	# wings that swing: forward to land, take off and turn slowly, back at speed
	var kt := fm.airspeed_kt()
	var back := PlaneFlightModel.sweep_wanted(kt, w.flap, w.gear, w.load_g)
	_sweep = back if _sweep < 0.0 else move_toward(_sweep, back, get_process_delta_time() / 7.0)
	anim.set_value("Wing_Sweep", _sweep)
	if _prop_blur:
		_prop_blur.show_speed(fm.rpm)


func _gauges() -> void:
	var gs := def.gauges
	anim.set_value("Gauge_Airspeed", fm.airspeed_kt() / gs["airspeed_kt"])
	anim.set_value("Gauge_Altimeter", maxf(fm.altitude_ft(), 0.0) / gs["altimeter_ft"])
	anim.set_value("Gauge_RadarAlt", fm.radar_alt_ft() / 1500.0)
	anim.set_value("Gauge_VerticalSpeed", 0.5 + fm.vertical_speed_fpm() / (2.0 * gs["vsi_fpm"]))
	anim.set_value("Gauge_Heading", fm.heading_deg() / 360.0)
	anim.set_value("Gauge_AttitudePitch", 0.5 - attitude_pitch_sign * fm.pitch_deg() / (2.0 * gs["pitch_deg"]))
	anim.set_value("Gauge_AttitudeRoll", 0.5 + attitude_roll_sign * fm.bank_deg() / (2.0 * gs["roll_deg"]))
	var t := Time.get_time_dict_from_system()
	anim.set_value("Gauge_Clock", float(t.hour % 12) + t.minute / 60.0 + t.second / 3600.0)


## Whether the current camera is within `d` metres (no camera: yes, so tests see everything).
func _camera_within(d: float) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam == null or cam.global_position.distance_squared_to(global_position) < d * d


## Another player's door guns: aim and fire as they report; the rounds themselves come over the
## network separately (CoopWorld), so these guns only animate.
func _remote_guns(dt: float) -> void:
	if riding:
		guns.feeds = remote_guns
		guns.sight_busy = sight != null and sight.active
		guns.update(dt, fm.vel)
		return
	for side in guns.guns:
		var g: DoorGunner = guns.guns[side]
		var st: Array = remote_guns.get(side, [0.0, 0.0, false])
		g.yaw = st[0]
		g.pitch = st[1]
		g.ammo = g.rounds_per_gun
		g.update(dt, st[2], fm.vel, remote_bullets)


## The doors as bits for the network: bit i set = the door for DOOR_BITS[i] is open (or opening).
const DOOR_BITS := ["door_cockpit_l", "door_cockpit_r", "door_cabin_l", "door_cabin_r", "door_rear"]
## Rides along in the door bits (co-op state, replay): the tail boom has broken off. Older games
## ignore the bit, so co-op needs no new protocol version.
const TAIL_OFF_BIT := 128
## And the landing gear up, and an aeroplane's flaps out.
const GEAR_UP_BIT := 32
const FLAPS_BIT := 64
## The brake parachute is out: a jet has no rear door, its bit is free.
const CHUTE_BIT := 16


func door_bits() -> int:
	var bits := 0
	for i in DOOR_BITS.size():
		var a: String = DOORS.get(DOOR_BITS[i], "")
		if a != "" and _door_target.get(a, 0.0) > 0.5:
			bits |= 1 << i
	if damage and (damage.tail_separated or (fx and fx.forced_tail > 0)):
		bits |= TAIL_OFF_BIT
	if gear_target > 0.5:
		bits |= GEAR_UP_BIT
	if def.plane and wings().flap_target > 0.25:
		bits |= FLAPS_BIT
	if drag_chute and drag_chute.state == DragChute.OUT:
		bits |= CHUTE_BIT
	return bits | (crew_bits() << 8)


func set_door_bits(bits: int) -> void:
	if remote:
		remote_crew = (bits >> 8) & 0xff
	if drag_chute and drag_chute.fitted():
		if remote:
			drag_chute.show_out(bits & CHUTE_BIT != 0)
		bits &= ~CHUTE_BIT
	for i in DOOR_BITS.size():
		var a: String = DOORS.get(DOOR_BITS[i], "")
		if a != "":
			_door_target[a] = 1.0 if bits & (1 << i) else 0.0
	if remote and def.retractable_gear:
		gear_target = 1.0 if bits & GEAR_UP_BIT else 0.0
	if remote and def.plane:
		wings().flap_target = 1.0 if bits & FLAPS_BIT else 0.0
	if fx and remote:
		fx.forced_tail = 1 if bits & TAIL_OFF_BIT else 0


## Main / tail rotor blades shown as broken stubs (a remote aircraft after a rotor strike).
func set_blades_broken(main: bool, tail: bool) -> void:
	var b := Vector2i(int(main), int(tail))
	if b == remote_blades_broken:
		return
	remote_blades_broken = b
	if fx == null or fx.wreck == null:
		return
	for on_main: bool in [true, false]:
		if main if on_main else tail:
			_snap(on_main, maxf(fm.rpm, 0.3))
		else:
			fx.wreck.mend_blades("main" if on_main else "tail")


func blades_broken() -> Vector2i:
	if fx == null or fx.wreck == null:
		return Vector2i.ZERO
	return Vector2i(int(fx.wreck.main_broken), int(fx.wreck.tail_broken))


## Hoist: out = swing the arm out, then pay the cable out until the hook is just above the ground
## (or the cable runs out); in = reel it in first, then swing the arm back in.
func _update_hoist(dt: float) -> void:
	if def.hoist_deploy == "" or not anim.has(def.hoist_deploy):
		return
	var swing := anim.get_value(def.hoist_deploy)
	var lower := anim.get_value(def.hoist_lower) if anim.has(def.hoist_lower) else 0.0
	var span := maxf(def.hoist_length - def.hoist_rest, 0.1)
	if hoist_target > 0.5:
		if swing < 1.0:
			anim.set_value(def.hoist_deploy, move_toward(swing, 1.0, dt / HOIST_SWING_SECONDS))
			return
		var want := 1.0
		var top := model.find_child(def.hoist_node, true, false) as Node3D if def.hoist_node != "" else null
		if top and fm.bed_height.is_valid():
			# the terrain has no collision shapes: ask the flight model's ground (terrain, roofs)
			var from := top.global_position
			var ground: float = fm.bed_height.call(from)
			# the hook (0.35 m below the cable end) stops half a metre above the ground
			want = clampf((from.y - ground - 0.85 - def.hoist_rest) / span, 0.0, 1.0)
		anim.set_value(def.hoist_lower, move_toward(lower, want, dt * HOIST_CABLE_SPEED / span))
	else:
		if lower > 0.0:
			anim.set_value(def.hoist_lower, move_toward(lower, 0.0, dt * HOIST_CABLE_SPEED / span))
			return
		anim.set_value(def.hoist_deploy, move_toward(swing, 0.0, dt / HOIST_SWING_SECONDS))


## The menu header's status line: engines, rotor, fuel left, what the pilot does.
## What an aeroplane's pilot needs to know now: how to get it rolling, off the ground and down again.
func plane_status() -> String:
	var w := wings()
	var kt := fm.airspeed_kt()
	if fm.crashed:
		return ""
	if fm.on_ground:
		if not fm.engine_on:
			return "ENGINES OFF: LOOK > START-UP" if controls and controls.gone("engine") else "ENGINES OFF: MENU > ENGINE"
		if fm.rpm < 0.95:
			return "STARTING THE ENGINES"
		if w.reversing:
			return "REVERSE AND BRAKES"
		if w.braking:
			return "BRAKES ON: raise POWER to roll, tilt steers" if fm.vel.length() < 2.0 else "BRAKING"
		if kt > w.rotate_speed() * HeliFlightModel.KT * 0.94:
			return "ROTATE: tilt back"
		if fm.collective > 0.6:
			return "TAKE-OFF ROLL: rotate at %d KT%s" % [int(w.rotate_speed() * HeliFlightModel.KT), "" if w.flap > 0.2 else ", FLAPS are up"]
		return "TAXI"
	if w.stalled:
		return "STALL: nose down, full power"
	if not fm.engine_on or fm.power_available <= 0.0:
		return "NO POWER: glide at %d KT" % int(w.glide_kt)
	if w.stall_margin < 0.45:
		return "TOO SLOW: more power"
	var low := fm.radar_alt_ft() < 600.0 and fm.vel.y < -1.0
	if low and gear_target > 0.5 and kt < w.gear_kt:
		return "GEAR IS UP"
	if gear_target < 0.5 and kt > w.gear_kt + 20.0:
		return "GEAR IS DOWN"
	if low and fm.radar_alt_ft() < 60.0:
		return "FLARE: level off, POWER back"
	return "AIRBORNE"


func _menu_status() -> String:
	var parts: Array[String] = []
	if def.plane:
		return ("ENGINES ON" if fm.engine_on else "ENGINES OFF") + "   FUEL %d%%" % int(100.0 * damage.fuel / maxf(damage.fuel_capacity, 1.0))
	parts.append(("ENG ON  NR %d%%" % int(fm.rpm * 100.0)) if fm.engine_on else "ENG OFF")
	if damage:
		parts.append("FUEL %d%%" % int(100.0 * damage.fuel / maxf(damage.fuel_capacity, 1.0)))
	if hover.engaged:
		parts.append("HOVER")
	elif fm.on_ground:
		parts.append("ON GROUND")
	return "   ".join(parts)


func _update_hud() -> void:
	if controls == null:
		return
	controls.lit.merge({
		"engine": fm.engine_on,
		"door_cockpit_l": _door_target.get(DOORS.get("door_cockpit_l", ""), 0.0) > 0.5,
		"door_cockpit_r": _door_target.get(DOORS.get("door_cockpit_r", ""), 0.0) > 0.5,
		"door_cabin_l": _door_target.get(DOORS.get("door_cabin_l", ""), 0.0) > 0.5,
		"door_cabin_r": _door_target.get(DOORS.get("door_cabin_r", ""), 0.0) > 0.5,
		"door_rear": _door_target.get(DOORS.get("door_rear", ""), 0.0) > 0.5,
		"lights": lights_on,
		"hoist": hoist_target > 0.5,
		"gear": gear_target < 0.5,
		"assist": fm.assist,
		"tilt": controls.tilt_enabled,
		"fine_aim": controls.fine_aim_enabled,
		"hover": hover.engaged,
		"station": controls.sight_mode,
		"flir": sight != null and sight.flir,
		"fcr": sight_display != null and sight_display.radar_on,
		"display_zoom": sight_display != null and sight_display.zoomed,
	}, true)
	for id in ["station", "flir"]:
		if sight_display:
			controls.hidden_buttons.erase(id)
		else:
			controls.hidden_buttons[id] = true
	if sight_display:
		controls.hidden_buttons.erase("display_zoom")
	else:
		controls.hidden_buttons["display_zoom"] = true
	if sight_display and sight_display.radar:
		controls.hidden_buttons.erase("fcr")
	else:
		controls.hidden_buttons["fcr"] = true
	controls.menu_title = def.display_name if def else ""
	controls.menu_status = _menu_status()
	if def.plane:
		controls.labels["air_brake"] = "SPEED BRAKES: OUT" if wings().air_brake_target > 0.0 else "SPEED BRAKES: IN"
		if drag_chute.fitted():
			controls.labels["drag_chute"] = "DRAG CHUTE: " + ("ARMED" if drag_chute.armed else ["PACKED", "OUT", "USED"][drag_chute.state])
		controls.labels["flaps"] = ["FLAPS: UP", "FLAPS: HALF", "FLAPS: FULL"][roundi(wings().flap_target * 2.0)]
	controls.labels["gear"] = "GEAR: UP" if gear_target > 0.5 else "GEAR: DOWN"
	controls.labels["assist"] = "ASSIST: " + ("OFF" if not fm.assist else ("AGILE" if fm.agile else "ON"))
	var crew_free := guns != null and guns.crew != null and guns.crew.weapons_free
	controls.labels["crew"] = "GUNNERS: FREE" if crew_free else "GUNNERS: HOLD"
	controls.lit["crew"] = crew_free
	if guns == null or guns.crew == null or not guns.available():
		controls.hidden_buttons["crew"] = true
	else:
		controls.hidden_buttons.erase("crew")
	# FINE AIM only matters with a weapon the pilot aims with the nose
	if rockets.has_rockets() or cannon.fitted():
		controls.hidden_buttons.erase("fine_aim")
	else:
		controls.hidden_buttons["fine_aim"] = true
	controls.labels["fuel_load"] = "FUEL LOAD %d%%" % roundi(fuel_load * 100.0)
	controls.labels["flares_auto"] = "FLARES: AUTO" if flares.auto else "FLARES: MANUAL"
	controls.lit["flares_auto"] = flares.auto
	controls.labels["jam_auto"] = "JAMMER: %s" % radar.jam_mode.to_upper()
	controls.lit["jam_auto"] = radar.jam_mode == "auto"
	controls.labels["voice"] = "VOICE WARNINGS: %s" % ("ON" if GameSettings.voice_warnings else "OFF")
	controls.lit["voice"] = GameSettings.voice_warnings
	controls.labels["g_effects"] = "G EFFECTS: %s" % ("ON" if GameSettings.g_effects else "OFF")
	controls.lit["g_effects"] = GameSettings.g_effects
	if def.plane and wings().jet:
		controls.hidden_buttons.erase("g_effects")
	else:
		controls.hidden_buttons["g_effects"] = true
	controls.lit["ir_jam"] = radar.ir_on
	controls.lit["jam"] = radar.jam_on
	# engine fire: the bottles' state on FIRE EXT, and red flashing to find it
	var fire := damage.any_fire() and not fm.crashed
	var has_ext := not damage.bottle_names.is_empty()
	controls.labels["fire_ext"] = ("FIRE EXT %d/%d" % [damage.bottles_left, damage.bottle_names.size()]) \
			if damage.bottles_left > 0 else "EXT EMPTY"
	controls.lit["fire_ext"] = false
	controls.alert = {
		"menu": fire and not controls.menu_open and not controls.gone("fire_ext" if has_ext and damage.bottles_left > 0 else "engine") and (not has_ext or damage.bottles_left > 0 or fm.engine_on),
		"fire_ext": fire and has_ext and damage.bottles_left > 0,
		"engine": fire and fm.engine_on and (not has_ext or damage.bottles_left == 0),
		"flare": _missile_alert > 0.0 and flares.left > 0,
		"chaff": radar.level() == RadarDefence.Level.LOCK and radar.chaff_left > 0,
		"jam": radar.level() >= RadarDefence.Level.TRACK and not radar.jam_on and not radar.too_hot(),
		"release": load_alert,
	}
	var status := "ON GROUND" if fm.on_ground else "AIRBORNE"
	if fm.engine_on and fm.rpm < 0.95:
		status = "SPOOLING UP"
	if hover.engaged:
		status = "AUTO HOVER %d FT" % int(hover.target_height * HeliFlightModel.FT)
	if fm.in_vortex_ring:
		status = "VORTEX RING: lower collective, push forward"
	elif fm.in_blade_stall:
		status = "BLADE STALL: slow down, lower collective"
	if def.plane:
		_plane_hud()
		return
	var coach := autorotation_cue()
	if coach != "":
		status = coach
	elif damage.pedals_jammed and not fm.on_ground:
		status = "PEDALS JAMMED: less collective swings the nose %s, more %s" % (
				["right", "left"] if fm.rotor_clockwise else ["left", "right"])
	elif damage.hydraulics_failed() and not fm.on_ground:
		status = "BOOST OFF: small, slow inputs"
	# hover box close to the ground (and whenever the hover hold is on)
	var alt := fm.radar_alt_ft()
	if not fm.crashed and not fm.tumbling and fm.rpm > 0.5 and ((not fm.on_ground and (alt < 50.0 or not hook_aid.is_empty())) or hover.engaged):
		var f := Vector3(-fm.basis.z.x, 0.0, -fm.basis.z.z).normalized()
		var r := Vector3(fm.basis.x.x, 0.0, fm.basis.x.z).normalized()
		var v := Vector3(fm.vel.x, 0.0, fm.vel.z)
		controls.landing_aid = {"alt_ft": alt, "drift": Vector2(v.dot(r), v.dot(f)),
			"vs_fpm": fm.vertical_speed_fpm(), "hover": hover.engaged}
		if not hook_aid.is_empty():
			controls.landing_aid["load"] = hook_aid
	else:
		controls.landing_aid = {}
	if riding:
		controls.landing_aid = {}
	else:
		_update_sights()
	controls.hud_lines = PackedStringArray([
		"ROTOR %3d%%   IAS %3d KT   ALT %4d FT   VS %+5d FPM   HDG %03d   WIND %s   %s" % [
			int(fm.rpm * 100.0), int(fm.airspeed_kt()), int(fm.radar_alt_ft()),
			int(fm.vertical_speed_fpm()), int(fm.heading_deg()), WeatherDef.report(fm.wind), status],
	])
	if load_line != "":
		controls.hud_lines.append(load_line)


func _plane_hud() -> void:
	var w := wings()
	controls.landing_aid = {}
	_update_sights()
	controls.hud_lines = PackedStringArray([
		"IAS %3d KT   ALT %4d FT   VS %+5d FPM   HDG %03d   FLAPS %d%%   GEAR %s   WIND %s   %s" % [
			int(fm.airspeed_kt()), int(fm.radar_alt_ft()), int(fm.vertical_speed_fpm()), int(fm.heading_deg()),
			roundi(w.flap * 100.0), "DOWN" if w.gear > 0.98 else ("UP" if w.gear < 0.02 else "MOVING"), WeatherDef.report(fm.wind), plane_status()],
	])
	if def.hud_glass != "" and not controls.in_pit.is_empty():
		var word := plane_status()           # the head-up display and the instruments have all the numbers
		controls.hud_lines = PackedStringArray([] if word == "AIRBORNE" or word == "" else [word])
	if load_line != "":
		controls.hud_lines.append(load_line)
	if fm.on_ground and not _was_down and not fm.crashed and w.touchdown_fpm > 1.0:
		controls.show_message("TOUCHDOWN %d FT/MIN: POWER all the way down for %s" % [int(w.touchdown_fpm), "reverse and brakes" if w.reverse_thrust > 0.0 else "the brakes"] + _chute_tip(), 3.0)
	_was_down = fm.on_ground


var _was_down := true


## The autorotation coach: with no engine power in the air, what to do now (lever down and
## hold the glide, flare near the ground, level and cushion with the lever), on the status
## line, and called out once as each phase starts. "" when not autorotating.
func autorotation_cue() -> String:
	var gliding := not fm.on_ground and not fm.crashed and not fm.tumbling and fm.rpm > 0.05 \
			and (not fm.engine_on or fm.power_available <= 0.0)
	if not gliding:
		_auto_phase = ""
		return ""
	var h := fm.radar_alt_ft()
	var kt := fm.airspeed_kt()
	var phase := "glide"
	if h < 25.0:
		phase = "cushion"
	elif h < 80.0 and (kt > 15.0 or fm.vertical_speed_fpm() < -600.0):
		phase = "flare"
	# phases only move on toward the ground (no flicker back while the flare balloons)
	var order := ["", "glide", "flare", "cushion"]
	if order.find(phase) < order.find(_auto_phase):
		phase = _auto_phase
	if phase != _auto_phase:
		_auto_phase = phase
		if controls and phase != "glide":
			controls.show_message("FLARE: NOSE UP" if phase == "flare" else "LEVEL AND CUSHION: PULL COLLECTIVE", 2.0)
	match phase:
		"glide":
			if fm.collective > 0.3:
				return "AUTOROTATE: COLLECTIVE DOWN!"
			if fm.rpm < 0.9:
				return "AUTOROTATE: ROTOR LOW, keep the lever down"
			if fm.rpm > 1.07:
				return "AUTOROTATE: ROTOR HIGH, raise the lever a little"
			return "AUTOROTATE: hold 60-70 KT, flare at 80 ft"
		"flare":
			return "FLARE: nose up to slow down"
	return "CUSHION: level, pull collective"


## The rounds and rockets are flown to the ground for the pilot's sight this often (each flight is up to
## a hundred look-ups of the ground); in between the spot turns with the nose.
const SIGHT_EVERY := 1.0 / 15.0
var _sight_t := 0.0
var _strike := Vector3.INF           # in the aircraft's frame; INF = out of range
var _sight_on_gun := false           # the sight is set for the fixed gun (else for the rockets)


## Which of the pilot's own weapons the sight is set for: the last one fired, or the one there is.
func _sight_weapon() -> String:
	var gun := cannon.fitted() and cannon.ammo > 0
	var rkt := rockets.has_rockets() and rockets.left > 0
	if controls.weapon_trigger.get("cannon", false) or controls.arm_now() == "cannon":
		_sight_on_gun = true
	elif controls.rocket_trigger or controls.arm_now() == "rockets":
		_sight_on_gun = false
	if gun and (_sight_on_gun or not rkt):
		return "gun"
	return "rockets" if rkt else ""


func _fly_sights(weapon: String) -> void:
	_sight_t -= get_process_delta_time()
	if _sight_t > 0.0:
		return
	_sight_t = SIGHT_EVERY
	var p: Vector3 = cannon.impact_point(fm.vel, fm.ground_height) if weapon == "gun" else rockets.impact_point(fm.vel)["point"]
	_strike = global_transform.affine_inverse() * p if p != Vector3.INF else p


## The pilot's gunsight works from his seat only: the reticle on its glass, or the rocket cursor in his
## helmet display. Aircraft with neither are aimed by eye. A guided missile's cross is
## on screen while it flies.
func _update_sights() -> void:
	controls.helmet_mark = Vector2.INF
	controls.missile_sight = Vector2.INF
	var cam := get_viewport().get_camera_3d()
	if cam == null or fm.crashed:
		return
	var weapon := _sight_weapon()
	if weapon != "" and (reflex.fitted() or def.helmet_sight != "") and ReflexSight.at_eye(cam, model, def):
		_fly_sights(weapon)
		if reflex.fitted():
			reflex.update(cam, _strike, get_process_delta_time())
		elif not fm.on_ground:
			var far := _strike == Vector3.INF
			var q := global_position - global_transform.basis.z * 2500.0 if far else global_transform * _strike
			if not cam.is_position_behind(q):
				controls.helmet_style = def.helmet_sight
				controls.helmet_mark = cam.unproject_position(q)
				controls.helmet_range = -1.0 if far else global_position.distance_to(q)
	if missiles.has_missiles() and missiles.in_flight() > 0 and not weapons.fitted():
		var s := missiles.sight()
		var q: Vector3 = s[0] + (s[1] as Vector3) * 2000.0
		if not cam.is_position_behind(q):
			controls.missile_sight = cam.unproject_position(q)


# --- troop drop (used by Battlefield) -------------------------------------------------------
## Open or close both cabin doors.
## A jet's canopy: open or shut. It stays shut in the air.
func set_canopy(open: bool) -> void:
	if _door_target.has("Canopy_Open"):
		_door_target["Canopy_Open"] = 1.0 if open and fm.on_ground else 0.0


## How far it is open now.
func canopy_at() -> float:
	return anim.channels["Canopy_Open"].value if anim.has("Canopy_Open") else 0.0


func canopy_wanted() -> bool:
	return float(_door_target.get("Canopy_Open", 0.0)) > 0.5


## The cargo ramp of a transport aeroplane: how far it is open, and the switch.
func ramp_open() -> float:
	return anim.get_value("Ramp_Open") if anim and anim.has("Ramp_Open") else 0.0


## What its switch says, open or shut, while it still moves.
func ramp_wanted() -> bool:
	return float(_door_target.get("Ramp_Open", 0.0)) > 0.5


func set_ramp(open: bool) -> void:
	if _door_target.has("Ramp_Open"):
		_door_target["Ramp_Open"] = 1.0 if open else 0.0


func set_cabin_doors(open: bool) -> void:
	if remote:
		cabin_doors_requested.emit(open)
	for a in _troop_doors():
		if _door_target.has(a):       # locked-open doors (door-gun Gazelle) stay open
			_door_target[a] = 1.0 if open else 0.0


## These doors (animation names), whatever the squad itself uses.
func set_doors(names: Array[String], open: bool) -> void:
	for a in names:
		if _door_target.has(a):
			_door_target[a] = 1.0 if open else 0.0


## How far the least open of these doors is, 0..1.
func doors_open(names: Array[String]) -> float:
	var v := 1.0
	for a in names:
		v = minf(v, anim.get_value(a) if anim.channels.has(a) else 0.0)
	return v


## The doors the squad uses: the cabin doors, or the ramp of a rear-loader.
func _troop_doors() -> Array[String]:
	return def.troop_doors if not def.troop_doors.is_empty() else def.cabin_doors


## How far both cabin doors are open, 0..1 (the less open of the two).
func cabin_doors_open() -> float:
	var v := 1.0
	for a in _troop_doors():
		v = minf(v, anim.get_value(a) if anim.channels.has(a) else float(_door_target.get(a, 0.0)))
	return v


## Sitting on the ground and not sliding: troops can get in and out.
func is_landed() -> bool:
	return fm.on_ground and not fm.crashed and fm.vel.length() < 1.0


# --- getting shot ---------------------------------------------------------------------------
## One of the missile systems that may have something in the air for this aircraft (EnemyMissiles, several at once in a
## big battle) says how near its nearest is, every step. The nearest of all of them counts.
func hear_missile(who: int, metres: float, at: Vector3) -> void:
	var now := Engine.get_physics_frames()
	_heard_missiles[who] = [metres, at, now]
	incoming_missile_m = INF
	incoming_missile_at = Vector3.INF
	for k: int in _heard_missiles.keys():
		var m: Array = _heard_missiles[k]
		if now - int(m[2]) > 12:
			_heard_missiles.erase(k)
		elif float(m[0]) < incoming_missile_m:
			incoming_missile_m = m[0]
			incoming_missile_at = m[1]
	if flares:
		flares.threat_m = incoming_missile_m


## For an AI crew: where the missile is they have to turn away from now, INF = none. Without flares a turn gains nothing.
func break_from() -> Vector3:
	if incoming_missile_m > Manpads.AI_BREAKS_AT or fm.crashed or flares == null or (flares.left <= 0 and flares.active_salvos().is_empty()):
		return Vector3.INF
	return incoming_missile_at


## A homing missile was fired at this aircraft from `from` (EnemyMissiles). With a missile
## warner the call comes at once (and AUTO throws flares); without one the crew may spot the
## smoke trail a moment later, or not at all. `radar_led`: a radar leads it, so chaff helps and flares don't.
func missile_launched(from: Vector3, radar_led := false) -> void:
	if remote_missile.has_connections():
		remote_missile.emit(from, radar_led)
		return
	var d := from - global_position
	var local := global_transform.basis.inverse() * d
	var clock := int(round(fposmod(rad_to_deg(atan2(local.x, -local.z)), 360.0) / 30.0))
	clock = 12 if clock == 0 else clock
	missile_clock = clock
	if radar_led and (def.missile_warner or radar.receiver):
		_call_launch("MISSILE LAUNCH %d O'CLOCK - CHAFF, GET LOW!" % clock, true)
	elif def.missile_warner:
		flares.on_launch_warning()
		_call_launch("MISSILE LAUNCH %d O'CLOCK%s" % [clock, " - BREAK, FLARES AUTO" if flares.auto and flares.left > 0 else " - BREAK + FLARES!"])
	elif randf() < 0.65 and _launch_call.is_empty():
		_launch_call = {"t": randf_range(0.8, 1.6), "text": "MISSILE! MISSILE! %d O'CLOCK - %s!" % [clock, "GET LOW, BREAK" if radar_led else "FLARES, BREAK"]}


func _call_launch(text: String, radar_led := false) -> void:
	if crew_out.has("pilot") and crew_seats:
		return                       # nobody in there to hear it
	_missile_alert = 4.0
	if controls:
		controls.show_message(text, 3.0)
		_red_msg_left = 2.5
		missile_warned.emit()
	if not radar_led and flares.left > 0 and (controls == null or autopilot.is_valid()):
		# an AI crew (wingman, the Marines' transport) throws flares when it gets close
		flares.on_launch_warning(true)



## Where enemies aim: the middle of the cabin, in world space.
func aim_point() -> Vector3:
	return global_transform * def.aim_point


## Where the pilot at the controls sits, in world space (what enemy snipers aim at). The aim
## point when nobody is flying or the aircraft has no crew zones.
func crew_point() -> Vector3:
	if damage:
		var z := damage.zone(damage.flying if damage.flying != "" else "pilot")
		if z:
			return global_transform * z.center
	return aim_point()


## One round coming from `from` along `dir` (world space): works out which zones it passes
## through and damages them. Returns {hit, point (world), zones}.
## `max_dist`: how far the round gets (one step of its flight); 0 damage = only find the point.
## `round_id` / `speed`: what it is and how fast it still goes (armour, HeliDamageModel).
func take_round(from: Vector3, dir: Vector3, dmg: float, max_dist: float = INF, round_id := "", speed := 0.0) -> Dictionary:
	if fm.crashed:
		return {"hit": false, "point": Vector3.ZERO, "zones": []}
	var inv := global_transform.affine_inverse()
	if remote or dmg <= 0.0:
		# the owner works out the damage on their own aircraft; here only where it struck
		var lf := inv * from
		var ld := (inv.basis * dir).normalized()
		var hits := damage.trace(lf, ld)
		if hits.is_empty() or float(hits[0][1]) > max_dist:
			return {"hit": false, "point": Vector3.ZERO, "zones": []}
		var at := global_transform * (lf + ld * float(hits[0][1]))
		if dmg > 0.0:
			remote_round.emit(lf, ld, dmg, round_id, speed)
			_mark_hit(at, dir, round_id)
		return {"hit": true, "point": at, "zones": []}
	var r := damage.apply_round(inv * from, (inv.basis * dir).normalized(), dmg, max_dist, round_id, speed)
	if r["hit"]:
		r["point"] = global_transform * (r["point"] as Vector3)
		hit_taken.emit(r["point"], r["zones"])
		_mark_hit(r["point"], dir, round_id)
	return r


## The hole a round leaves (DamageFx / DamageMarks), sized by what it was.
func _mark_hit(point: Vector3, dir: Vector3, round_id: String) -> void:
	if fx == null:
		return
	var term := Ballistics.terminal(round_id)
	fx.hit(point, dir, float(term["cal"]), String(term["kind"]) == "heat")
