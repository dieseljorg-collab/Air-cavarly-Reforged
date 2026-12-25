class_name A10PitModel
extends PitModel
## The A-10's cockpit (A10Cockpit, with its displays and sounds) in the aircraft that flies, behind the same doors
## as the helicopters' cockpits, so FullPit and PitTouch need not know the difference.

## The middle of the cockpit model in the aircraft's own frame (AircraftDef.cockpit_eye less the model's eye).
const PLACE := Vector3(0.0, 2.2, -5.265)
const EVERY := 1.0 / 30.0

var cockpit: A10Cockpit
var sound: A10Sound
var _heli: Helicopter
var _sys: A10PitSystems
var _t := 0.0
var _dt := 0.0


## The controls as PitTouch works them: a few kinds under other names.
static func for_touch(table_: Array) -> Array:
	for it: Dictionary in table_:
		if it.get("spring") != null:
			it["spring"] = (it["spring"] as Array).filter(func(x: Variant) -> bool: return int(x) != 1)
		match String(it["kind"]):
			"knob_pull": it["kind"] = "pull"
			"pedal": it["kind"] = "button"
			"stick":
				it["kind"] = "button"
				it["latch"] = true
				it["name"] = "Control stick: tap to fold it away"
				it["n"] = [0.0, 0.7071, 0.7071]
		match String(it["id"]):
			"speedbrake", "master_ext": it["kind"] = "toggle"
			"trim_hat", "trim_emer":
				it["kind"] = "hat"
				it["spring"] = [1, 2, 3, 4]
	return table_


func setup(id: String, _scene: PackedScene, _art: Texture2D) -> void:
	items = table(id)
	for k in items.size():
		var it: Dictionary = items[k]
		index[it["id"]] = k
		for key in ["p", "n", "up", "rt", "grab"]:
			if it.has(key): it[key] = _v(it[key])
		it["p"] += PLACE
	cockpit = A10Cockpit.new()
	cockpit.name = "Cockpit"
	cockpit.position = PLACE
	add_child(cockpit)                             # it opens the model FullPit has already loaded
	for m: MeshInstance3D in cockpit.model.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cockpit.mesh("glass").visible = not A10Loader.plain.has("glass")
	body = cockpit.body
	circuits = cockpit.circuits
	sound = A10Sound.new()
	add_child(sound)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): sound.step({}, false, 1.0))


func own_screens(h: Helicopter, camera: HeliCamera, sys: PitSystems) -> Node:
	_heli = h
	_sys = sys
	var s := A10PitScreens.new()
	s.sys = sys
	s.cam = camera
	s.setup(_sys.jet, cockpit)
	s.build_hud()
	s.build_tubes()
	return s


func play(k: String) -> bool:
	if not A10Sound.SHOTS.has(k): return false
	sound.play(k)
	return true


func pose_controls(_sw: Dictionary, dt: float) -> void:
	_dt = dt
	_t += dt


func pose_lamps(_lit: Dictionary) -> void:
	pass


func pose_readings(_val: Dictionary) -> void:
	pass


func flush() -> void:
	if _t < EVERY or _sys == null:
		return
	cockpit.circuits = circuits
	cockpit.stick = Vector2(_heli._vis_cyclic.x, _heli._vis_cyclic.y)
	cockpit.pedals = _heli._vis_pedals
	cockpit.stick_shown = _sys.knob("stick") < 0.5
	cockpit.pose(_sys.sw, _sys.val, _sys.lit, _t)
	sound.step(_sys.hum().merged({"apu": 0.0}, true), false, 1.0 - _sys.jet.canopy)
	_t = 0.0


func light(flood: Vector3, backlight: Vector3) -> void:
	body.set_shader_parameter("flood", flood)
	body.set_shader_parameter("backlight", backlight)


func grab_point(it: Dictionary) -> Vector3:
	if it["id"] == "stick" and not cockpit.stick_shown:
		return it["p"]                             # folded away: its foot brings it back
	return cockpit.grab_point(cockpit.items[index[it["id"]]]) + PLACE
