class_name FullPit
extends Node
## The player's own helicopter gets a full cockpit: every switch works, and the engines can be
## started by hand. Only World makes one, for the aircraft the player flies; AI, wingmen, parked and
## other players' aircraft keep the plain panel.
##
## To stay cheap: the switches' logic runs a few times a second and has no nodes; the model is
## opened in the background the first time you look out of the cockpit, is drawn only then (in the
## place of the plain panel) and goes when you change to an aircraft with another cockpit.

const SYSTEMS := {"uh60": "res://scripts/pits/uh60_systems.gd", "uh1b": "res://scripts/pits/uh1b_systems.gd",
	"uh1y": "res://scripts/pits/uh1y_systems.gd", "ch47": "res://scripts/pits/ch47_systems.gd", "ah64": "res://scripts/pits/ah64_systems.gd",
	"mi8": "res://scripts/pits/mi8_systems.gd", "bo105": "res://scripts/pits/bo105_systems.gd",
	"ch53": "res://scripts/pits/ch53_systems.gd", "c130": "res://scripts/pits/c130_systems.gd",
	"a10": "res://scripts/pits/a10_pit_systems.gd", "f16": "res://scripts/pits/f16_systems.gd",
	"f15": "res://scripts/pits/f15_systems.gd",
	"mig29": "res://scripts/pits/mig29_systems.gd", "tornado": "res://scripts/pits/tornado_systems.gd",
	"su24": "res://scripts/pits/su24_systems.gd",
	"rf4": "res://scripts/pits/rf4_systems.gd",
	"su17": "res://scripts/pits/su17_systems.gd", "mig21": "res://scripts/pits/mig21_systems.gd",
	"f104": "res://scripts/pits/f104_systems.gd", "mig23": "res://scripts/pits/mig23_systems.gd"}
const SCREENS := {"uh60": "res://scripts/pits/uh60_screens.gd", "uh1y": "res://scripts/pits/uh1y_screens.gd",
	"ch47": "res://scripts/pits/ch47_screens.gd", "ah64": "res://scripts/pits/ah64_screens.gd",
	"c130": "res://scripts/pits/c130_screens.gd", "f16": "res://scripts/pits/f16_screens.gd",
	"f15": "res://scripts/pits/f15_screens.gd",
	"mig29": "res://scripts/pits/mig29_screens.gd", "tornado": "res://scripts/pits/tornado_screens.gd",
	"su24": "res://scripts/pits/su24_screens.gd",
	"rf4": "res://scripts/pits/rf4_screens.gd",
	"su17": "res://scripts/pits/su17_screens.gd", "mig21": "res://scripts/pits/mig21_screens.gd",
	"f104": "res://scripts/pits/f104_screens.gd"}
const ENGINES := ["engine_1", "engine_2", "engine_3", "engine_4"]
const BUSY := 1.0 / 30.0                  # seconds between steps while you sit in it
const IDLE := 1.0 / 12.0                  # and while you look from outside

var heli: Helicopter
var cam: HeliCamera
var controls: TouchControls
var night: NightWorld
var touch: PitTouch
var id := ""
var sys: PitSystems
var steps: PitChecklist
var pit: PitModel
var screens: Node                         # PitScreens, or the displays the model brings itself
var shown := false

var _hides: Array[Node3D] = []
var _loading := false
var _acc := 0.0
var _wrote := false                       # what these systems last made of fm.engine_on
var _lights := true
var _landing := false
var _flares := false
var _ir := true                      # the jammers' switches as both sides last had them
var _jam := "auto"
var _was_ok := [true, true, true, true]
var _shut := [false, false, false, false]
var _shaky := false
var _odd := false
var _players := {}
var _loops := {}


## Has this aircraft a full cockpit in the game's files?
static func fitted(def: AircraftDef) -> bool:
	return def.full_pit != "" and SYSTEMS.has(def.full_pit) and ResourceLoader.exists(PitModel.model_path(def.full_pit))


func setup(h: Helicopter, camera: HeliCamera, c: TouchControls, n: NightWorld, layer: Node) -> void:
	heli = h
	cam = camera
	controls = c
	night = n
	touch = PitTouch.new()
	touch.name = "PitTouch"
	touch.full = self
	layer.add_child(touch)
	layer.move_child(touch, controls.get_index())   # under the flight controls
	controls.pit = touch
	heli.aircraft_changed.connect(_build)
	heli.was_reset.connect(func() -> void:
		if sys: _start_over())
	_build()


func _build() -> void:
	_show(false)
	_hides.clear()
	for name_ in heli.def.full_pit_hides:
		var node := heli.model.find_child(name_, true, false) as Node3D
		if node: _hides.append(node)
	if not fitted(heli.def):
		id = ""
		sys = null
		steps = null
		_drop()
		heli.fm.governor = 1.0
		_weapons("", "", "", 1, false)
		_bombs("", [2, 0.0], false, [])
		heli.pit_trigger = false
		cam.hud_from(null)
		return
	if heli.def.full_pit != id:
		_drop()
		id = heli.def.full_pit
		sys = (load(SYSTEMS[id]) as GDScript).new()
		sys.setup(PitModel.table(id))
		steps = PitChecklist.new(sys)
	cam.hud_from(sys)
	_start_over()


func _drop() -> void:
	if pit:
		pit.queue_free()
		pit = null
	if screens:
		screens.queue_free()
		screens = null
	_loading = false


## Cold and dark, or running when the aircraft is.
func _start_over() -> void:
	_sense()
	sys.cold()
	steps.restart()
	_wrote = false
	_was_ok = [true, true, true, true]
	_shut = [false, false, false, false]
	_shaky = false
	_acc = 0.0
	_lights = heli.lights_on
	_landing = night != null and night.landing_light_on
	_flares = heli.flares.auto
	if sys.items.has("ircm"):
		_ir = false                       # cold and dark: off until its switch is on
		heli.radar.ir_on = false
	if sys.jammer():
		_jam = "off"
		heli.radar.jam_mode = "off"
	if _lights: sys.set_lights(true, false)
	if _flares: sys.arm_flares(true)


## What the armament panel lets through.
func _weapons(no_guns: String, no_rockets: String, no_missiles: String, salvo: int, horn_off: bool) -> void:
	heli.guns_safe = no_guns
	heli.rockets_safe = no_rockets
	heli.missiles_safe = no_missiles
	heli.rocket_salvo = salvo
	heli.horn_off = horn_off


func _bombs(why: String, run: Array, dud: bool, from: Array) -> void:
	heli.bombs_safe = why
	heli.bomb_run = run
	heli.bombs_dud = dud
	heli.bombs.picked = from


# --- the aircraft and its switches ---------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if sys == null or heli.remote or heli.autopilot.is_valid() or heli.resting or heli.dormant:
		return
	var fm := heli.fm
	# something else than the switches changed the aircraft: the MENU, a hit, a mission
	if fm.engine_on != _wrote:
		if fm.engine_on:
			sys.quick_start(fm.rpm)
			steps.finish()
		elif heli.damage.fuel > 0.0 and not fm.crashed:
			sys.quick_stop()
		_wrote = fm.engine_on
		_acc = 1.0
	if heli.lights_on != _lights:
		_lights = heli.lights_on
		sys.set_lights(_lights, _dark())
	if night and night.landing_light_on != _landing:
		_landing = night.landing_light_on
		sys.set_landing(_landing)
	if heli.flares.auto != _flares:
		_flares = heli.flares.auto
		sys.arm_flares(_flares)
	if sys.items.has("ircm") and heli.radar.ir_on != _ir:
		_ir = heli.radar.ir_on
		sys.set_ir_jam(_ir)
	if sys.jammer() and heli.radar.jam_mode != _jam:
		_jam = heli.radar.jam_mode
		sys.set_radar_jam(_jam)
	_handles()
	_acc += dt
	if _acc < (BUSY if shown else IDLE):
		return
	var step := minf(_acc, 0.2)
	_acc = 0.0
	_sense()
	sys.step(step)
	_act()
	if steps.update() and shown:
		Haptics.buzz(30, 0.5)
		play("tone")


func _dark() -> bool:
	return night != null and night.is_dark()


## The fire handles and the damage model's shut-down engines go together, whoever moved first.
func _handles() -> void:
	for e in sys.share.size():
		var z := heli.damage.zone(ENGINES[e])
		if z == null:
			continue
		var handle := sys.fire_handle(e)
		if not sys.items.has(handle):
			pass                                  # no fire handle in this cockpit
		elif z.shut_down != _shut[e]:
			sys.put(handle, 1.0 if z.shut_down else 0.0)
		elif (sys.at(handle) == 1) != z.shut_down:
			z.shut_down = sys.at(handle) == 1
		_shut[e] = z.shut_down
		# mended at the base with its lever still forward: it runs again
		var ok := z.status() != HeliDamageModel.Status.DESTROYED and not z.flamed_out
		if ok and not _was_ok[e] and heli.fm.engine_on:
			sys.quick_start(heli.fm.rpm)
		_was_ok[e] = ok


func _sense() -> void:
	var fm := heli.fm
	var d := heli.damage
	var a := sys.air
	var tilt := fm.basis.inverse() * Vector3.DOWN
	a["on_ground"] = fm.on_ground
	a["at_base"] = Vector2(fm.pos.x, fm.pos.z).distance_to(Vector2(heli.spawn.x, heli.spawn.z)) < 120.0
	a["crashed"] = fm.crashed
	a["rpm"] = fm.rpm
	a["collective"] = fm.collective
	a["pull"] = clampf((fm.torque - 0.12) / 0.78, -0.15, 1.5)      # the lever that used to stand for this torque
	a["ias"] = fm.airspeed_kt()
	a["alt"] = fm.altitude_ft()
	a["agl"] = fm.radar_alt_ft()
	a["fpm"] = fm.vertical_speed_fpm() if not fm.on_ground else 0.0
	a["pitch"] = fm.pitch_deg()
	a["bank"] = fm.bank_deg()
	a["hdg"] = fm.heading_deg()
	a["stab"] = fm.stabilator_deg()
	a["slip"] = lerpf(a["slip"], clampf(tilt.x * 1.6 + fm.ang_vel.y * maxf(-(fm.basis.inverse() * fm.vel).z, 0.0) / HeliFlightModel.G, -1.0, 1.0), 0.2)
	a["yaw_rate"] = -rad_to_deg((fm.basis * fm.ang_vel).y)
	a["pos"] = fm.pos
	a["vel"] = fm.vel
	a["base"] = Vector3(MapLayout.FOB.x, 0.0, MapLayout.FOB.y)
	a["night"] = _dark()
	a["fuel_kg"] = d.fuel
	a["fuel_full"] = d.fuel_capacity
	a["flares"] = heli.flares.left
	a["chaff"] = heli.radar.chaff_left
	a["radars"] = heli.radar.contacts()
	a["jam_hot"] = heli.radar.too_hot()
	a["rockets"] = heli.rockets.left if heli.rockets else 0
	a["gun"] = heli.cannon.ammo if heli.cannon and heli.cannon.fitted() else 0
	a["hover"] = heli.hover.engaged
	a["missile"] = heli.incoming_missile_m != INF
	a["bottles"] = d.bottles_left
	a["doors"] = heli.door_bits() & 0xff != 0
	a["ramp"] = heli.door_bits() & (1 << Helicopter.DOOR_BITS.find("door_rear")) != 0
	a["hook_kg"] = fm.ext_force.length() / HeliFlightModel.G
	if heli.def.plane: _sense_plane(a)
	for e in sys.share.size():
		var z := d.zone(ENGINES[e])
		a["engine_ok"][e] = z == null or (z.status() != HeliDamageModel.Status.DESTROYED and not z.flamed_out and (not z.shut_down or sys.items.has(sys.fire_handle(0))))
		a["engine_hurt"][e] = z != null and z.status() >= HeliDamageModel.Status.DAMAGED
		a["fire"][e] = z != null and z.on_fire
	var n := 0
	for k: String in ["hyd_1", "hyd_2", "hyd_backup"]:
		var z := d.zone(k)
		if z == null and n == 0: z = d.zone("hyd")     # an aircraft with a single system
		if z == null and n == 0: z = d.zone("hyd_main")
		a["hyd"][n] = z == null or not z.depressurised
		n += 1
	var tx := d._first("transmission")
	a["xmsn"] = tx.fraction() if tx else 1.0
	a["xmsn_dry"] = d.oil_time > 0.0 or d.seized
	var tr := d._first("tail_rotor")
	a["tail"] = tr.fraction() if tr else 1.0
	a["tail_leak"] = tr != null and tr.leak_t > 0.0
	var now := Time.get_time_dict_from_system()
	a["hour"] = now.hour
	a["minute"] = now.minute


func _sense_plane(a: Dictionary) -> void:
	var w := heli.wings()
	a["flap"] = w.flap
	a["flap_to"] = w.flap_target
	a["gear"] = w.gear
	a["gear_up"] = heli.gear_target > 0.5
	a["ramp"] = heli.ramp_wanted()
	a["doors"] = heli.door_bits() & 0xff & ~(1 << Helicopter.DOOR_BITS.find("door_rear")) != 0
	a["cargo_kg"] = heli.cargo_kg
	a["g"] = w.load_g
	a["air_brake"] = w.air_brake
	a["air_brake_to"] = w.air_brake_target
	a["chute"] = heli.drag_chute.state
	a["canopy"] = heli.canopy_at()
	a["canopy_to"] = heli.canopy_wanted()
	a["cyclic"] = heli._vis_cyclic
	a["sweep"] = maxf(heli._sweep, 0.0)
	if heli.weapons.fitted(): _sense_aim(a)
	var cargo := _cargo()
	a["dz"] = Vector3(cargo.zone["center"].x, 0.0, cargo.zone["center"].y) if cargo and not cargo.zone.is_empty() else null


## Where shells and bombs would strike, as directions from the pilot's eye: degrees right and up of the nose.
## The two take turns, for the way down is worked out step by step.
func _sense_aim(a: Dictionary) -> void:
	var fm := heli.fm
	a["firing"] = heli.cannon.firing
	var on := {}
	for n in heli.def.bomb_stations: on[n] = heli.bombs.on_station(n)
	for n: Node3D in heli.bombs.nodes() + heli.missiles.rail_nodes() + heli.weapons.missiles.map(func(m: Array) -> Node3D: return m[1]):
		if n: on[String(n.name)] = n.visible
	a["stations"] = on
	a["weapon"] = heli.weapons.current()
	a["weapon_text"] = "%s %d" % [heli.weapons.title(), heli.weapons.left()]
	a["locked"] = heli.weapons.locked()
	a["target_km"] = heli.weapons.distance() / 1000.0
	if id == "mig23": a["aloft"] = heli.weapons.echoes()          # its sight draws the radar's picture
	a["target_spot"] = heli.weapons.target_spot()
	a["missile_nodes"] = heli.missiles.rail_nodes().map(func(n: Variant) -> bool: return n != null and (n as Node3D).visible)
	for id_: String in heli.weapons.carried: a[id_ + "_left"] = heli.weapons.left(id_)
	a["aim9_left"] = heli.weapons.left("aim9")
	a["bombs_left"] = heli.bombs.left
	var v := fm.basis.inverse() * fm.vel
	a["path"] = Vector2(rad_to_deg(atan2(v.x, -v.z)), rad_to_deg(atan2(v.y, Vector2(v.x, v.z).length()))) if v.length() > 15.0 else Vector2(0.0, -fm.pitch_deg())
	a["alpha"] = -a["path"].y if v.length() > 15.0 else 0.0
	_odd = not _odd
	if not shown or fm.on_ground:
		a["gun_spot"] = Vector2.INF
		a["bomb_spot"] = Vector2.INF
	elif _odd:
		a["gun_spot"] = _seen_from_seat(heli.cannon.impact_point(fm.vel, fm.ground_height, 5.0))
	else:
		a["bomb_spot"] = _seen_from_seat(heli.bombs.impact_point()) if heli.bombs.left > 0 else Vector2.INF
		a["bomb_time"] = heli.bombs.falls_for


func _seen_from_seat(at: Vector3) -> Vector2:
	if at == Vector3.INF: return Vector2.INF
	var d := heli.fm.basis.inverse() * (at - heli.fm.pos) - cam.cockpit_eye
	return Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())))


func _cargo() -> CargoOps:
	return heli.get_parent().get_node_or_null("CargoOps") as CargoOps


func _para() -> ParaDrop:
	return heli.get_parent().get_node_or_null("ParaDrop") as ParaDrop if heli.def.para_doors else null


func _act() -> void:
	var fm := heli.fm
	if not fm.crashed:
		fm.engine_on = sys.running and heli.damage.fuel > 0.0
		_wrote = fm.engine_on
	fm.governor = sys.governor if sys.running else 1.0
	if heli.def.plane:
		heli.wings().park_brake = sys.brakes_set() and not sys.air["crashed"]
		heli.wings().toe_brakes = sys.toe_brakes
	if heli.bombs.fitted(): _bombs(sys.no_bombs, sys.bomb_run, sys.bombs_dud, sys.bombs_from)
	heli.pit_trigger = sys.trigger and shown
	if sys.power_lever >= 0.0:
		controls.collective = sys.power_lever
		sys.power_lever = -1.0
	for e in sys.share.size():
		heli.damage.throttles[ENGINES[e]] = sys.share[e]
	heli.damage.pit_boost = sys.boost if not fm.on_ground else 1.0
	# no stability system at all: the aircraft answers the bare stick, as with ASSIST OFF
	var shaky := not sys.stab_ok and not fm.on_ground and not fm.crashed
	if shaky:
		if not _shaky and heli.hover.engaged: heli._hover_off("")
		if not _shaky: touch.say(sys.unsteady())
		fm.assist = false
	elif _shaky:
		fm.assist = controls.assist_mode != "off"
	_shaky = shaky
	_weapons(sys.no_guns, sys.no_rockets, sys.no_missiles, sys.salvo, sys.horn_off)
	if sys.nav_lights != _lights:
		_lights = sys.nav_lights
		heli.lights_on = _lights
	if night and night.is_dark() and sys.landing_light != _landing:
		_landing = sys.landing_light
		night._on_action("landing_light")
	if sys.dc and sys.flares_auto != _flares and heli.flares.fitted() and heli.def.missile_warner:
		_flares = sys.flares_auto
		heli.flares.auto = _flares
	heli.radar.powered = sys.rwr_on
	if sys.items.has("ircm"):
		_ir = sys.ir_jam
		heli.radar.ir_on = _ir
		heli.radar.ir_warm = sys.ir_warm
	if sys.jammer():
		_jam = sys.radar_jam
		heli.radar.jam_mode = _jam
	for ask in sys.asks:
		if ask.begins_with("pick_"):              # a weapon's name in JetWeapons
			heli.weapons.pick(ask.trim_prefix("pick_"))
			continue
		match ask:
			"flare":
				var why := heli.flares.fire()
				if why != "" and why != "BUSY": touch.say(why)
			"chaff":
				heli.radar.throw_chaff()
			"bottle":
				if heli.damage.any_fire(): heli._fire_ext()
				else: touch.say("FIRE EXTGH: nothing is burning, the bottle stays full")
			"hover":
				if heli.hover.engaged: heli._hover_off("AUTO HOVER OFF")
				else: heli._hover_on()
			"release", "door_rear", "gear", "bomb", "air_brake":
				controls.action.emit(ask)             # the same as the MENU's button
			"chute_pull":
				heli.drag_chute.pull()
				touch.say("DRAG CHUTE OUT: pull the handle again to let it go")
			"chute_drop":
				heli.drag_chute.release()
				touch.say("DRAG CHUTE LET GO")
			"flaps_0", "flaps_1", "flaps_2":
				heli.set_flaps(int(ask.right(1)) * 0.5)
			"canopy_open", "canopy_shut":
				heli.set_canopy(ask == "canopy_open")
			"eject":
				heli.eject_pulled.emit()
			"jettison":
				heli.bombs.picked = sys.bombs_from
				while heli.bombs.drop(true): pass
			"drop", "drop_stop":
				var cargo := _cargo()
				var para := _para()
				# the same light for the men in the doors and for what stands in the hold
				if para and (para.phase != "" or (not para.men.is_empty() and (cargo == null or cargo.hold.is_empty()))):
					para.jump_light(ask == "drop")
				elif cargo:
					cargo.jump_light(ask == "drop")
	sys.asks.clear()
	for w in sys.says: touch.say(w)
	sys.says.clear()
	for k in sys.sounds: play(k)
	sys.sounds.clear()


# --- the model --------------------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if sys == null:
		return
	var want := cam.pilot_view() and not heli.remote and heli.model != null and heli.is_visible_in_tree()
	if want and pit == null:
		_open()
	_show(want and pit != null)
	_hear(want)
	if not shown:
		return
	if not sys.changed.is_empty():
		for k in sys.changed: pit.moved(k)
		sys.changed.clear()
	pit.pose_controls(sys.sw, dt)
	pit.pose_lamps(sys.lit)
	sys.val["collective"] = heli._vis_collective      # a lever in the pilot's hand moves with that hand
	pit.pose_readings(sys.val)
	var c := sys.circuits()
	var glow := false
	for k in range(1, 7):
		glow = glow or absf(pit.circuits[k] - float(c[k])) > 0.004
		pit.circuits[k] = c[k]
	var fl := sys.flood()
	if glow or fl != _flood:
		_flood = fl
		pit.light(fl, sys.lamp_tint())
	pit.flush()
	if screens:
		screens.refresh(dt)

var _flood := Vector3(-1, 0, 0)


func _open() -> void:
	var paths := [PitModel.model_path(id), PitModel.art_path(id)]
	if not _loading:
		_loading = true
		for p: String in paths:
			ResourceLoader.load_threaded_request(p)
		return
	for p: String in paths:
		if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	_loading = false
	var scene := ResourceLoader.load_threaded_get(paths[0]) as PackedScene
	var art := ResourceLoader.load_threaded_get(paths[1]) as Texture2D
	if scene == null or art == null:
		push_warning("full cockpit %s did not load" % id)
		sys = null
		return
	pit = A10PitModel.new() if id == "a10" else PitModel.new()
	pit.name = "FullPitModel"
	pit.visible = false
	heli.add_child(pit)
	pit.setup(id, scene, art)
	_flood = Vector3(-1, 0, 0)
	screens = pit.own_screens(heli, cam, sys)
	if screens:
		add_child(screens)
	elif pit.screens and SCREENS.has(id):
		screens = PitScreens.new()
		var paint: PitScreens.Painter = (load(SCREENS[id]) as GDScript).new()
		paint.heli = heli
		paint.set("s", sys)
		screens.setup(paint)
		add_child(screens)
		pit.screens.material_override = screens.material()


func _show(on: bool) -> void:
	if on == shown:
		return
	shown = on
	cam.full_pit = on
	if is_instance_valid(pit): pit.visible = on
	for n in _hides:
		if is_instance_valid(n): n.visible = not on
	if cam._pages: cam._pages.set_shown(not on)
	controls.in_pit = PitSwitches.of(id) if on else {}
	touch.on_shown(on)


# --- sounds ------------------------------------------------------------------------------------------------
const SHOTS := {"click": "a10_click", "relay": "a10_relay", "light": "a10_light", "tone": "a10_tone"}

func play(k: String) -> void:
	if not shown or (pit and pit.play(k)) or not SHOTS.has(k):
		return
	var p: AudioStreamPlayer = _players.get(k)
	if p == null:
		p = _player(SHOTS[k], false)
		_players[k] = p
	p.play()


func _player(file: String, loop: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var st: AudioStream = load("res://audio/%s.ogg" % file)
	if loop:
		st = st.duplicate()
		st.set("loop", true)
	p.stream = st
	p.bus = "Aircraft" if AudioServer.get_bus_index("Aircraft") != -1 else "Master"
	add_child(p)
	return p


## The auxiliary power unit whines behind the cabin roof.
func _hear(inside: bool) -> void:
	var x: float = sys.call("hum").get("apu", 0.0) if sys.has_method("hum") else 0.0
	var p: AudioStreamPlayer = _loops.get("apu")
	if x < 0.03:
		if p and p.playing: p.stop()
		return
	if p == null:
		p = _player("a10_apu_loop", true)
		_loops["apu"] = p
	p.pitch_scale = 0.35 + 0.65 * x
	p.volume_db = (-15.0 if inside else -11.0) + linear_to_db(clampf(x * x, 0.001, 1.0))
	if not p.playing: p.play()
