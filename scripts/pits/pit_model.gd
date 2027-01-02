class_name PitModel
extends Node3D
## A helicopter's full cockpit as an object: the model and the table that moves its parts. The
## settings come from PitSystems (switches in `sw`, instrument readings in `val`, lamps in `lit`);
## this only turns them into needle angles, digits and lamp brightness.
##
## Model, artwork and the list of controls are built by tools/pits (models/pits/<id>.glb and .png,
## data/cockpits/full/<id>.json). A switch is worked out again only when it is moved, and the table
## goes to the graphics chip only when something in it changed.

const SHADER := "res://scripts/pits/pit_model.gdshader"
const READINGS := ["needle", "tape", "digit", "drum", "flag", "adi_ball", "sai_ball", "hsi_card", "compass", "carrier", "stick"]

var items: Array = []                     # the build script's records, in part order (part 1 = items[0])
var index := {}                           # id -> place in items
var body: ShaderMaterial
var screens: MeshInstance3D               # everything the game draws a picture on
var shown := {}                           # id -> where the part is drawn now (eases to the setting)
var circuits := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])

var _cols := 0
var _data := PackedFloat32Array()
var _img: Image
var _tex: ImageTexture
var _live: Array = []                     # rows of the instruments
var _lamps: Array = []                    # rows of the lamps and of the controls with a lamp in them
var _moving := {}                         # id -> true: controls on their way to a new setting
var _riders := {}                         # id of a carrier -> places in items of the controls that ride on it
var _was := PackedFloat32Array()          # each instrument's last reading
var _dirty := true


static func model_path(id: String) -> String:
	return A10Cockpit.MODEL if id == "a10" else "res://models/pits/%s.glb" % id


static func art_path(id: String) -> String:
	return A10Cockpit.ART if id == "a10" else "res://models/pits/%s.png" % id


static func data_path(id: String) -> String:
	return A10Cockpit.DATA if id == "a10" else "res://data/cockpits/full/%s.json" % id


## The control table alone (the systems need the switches' names and settings, not the model).
static func table(id: String) -> Array:
	if id == "a10":
		return A10PitModel.for_touch(record(id)["items"])
	var all: Array = record(id)["items"]
	var at: Array = AircraftDef.by_id(id).ejection.get("handles", [])
	for k in at.size():                    # drawn with the seat, only the touch is new
		var p: Vector3 = at[k]
		all.append({"id": "eject" if k == 0 else "eject_%d" % (k + 1), "kind": "spot", "name": "EJECTION HANDLE: pull it twice to eject", "panel": "",
			"p": [p.x, p.y, p.z], "n": [0.0, 0.866, 0.5], "up": [0.0, 0.5, -0.866], "rt": [1.0, 0.0, 0.0], "reach": 0.05,
			"pos": ["IN", "PULLED"], "start": 0, "look": "eject"})
	return all


## All the cockpit's builder wrote down.
static func record(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(data_path(id)))


func setup(id: String, scene: PackedScene, art: Texture2D) -> void:
	items = table(id)
	for k in items.size():
		var it: Dictionary = items[k]
		index[it["id"]] = k
		for key in ["p", "n", "up", "rt", "grab"]:
			if it.has(key):
				it[key] = _v(it[key])
		var ax: String = it.get("ax", "z")
		it["axis"] = it["n"] if ax == "z" else (it["rt"] if ax == "x" else it["up"])
		if it.has("start"):
			shown[it["id"]] = float(it["start"])
		if it["kind"] in READINGS:
			_live.append(k)
		if it.has("rides"):
			_riders[it["rides"]] = _riders.get(it["rides"], []) + [k]
		if it["kind"] == "lamp" or it.has("lamp"):
			_lamps.append(k)
	_was.resize(items.size())
	_was.fill(NAN)
	_cols = items.size() + 1
	_data.resize(_cols * 3 * 4)
	for i in _cols:
		_put(i, Vector3.ZERO, 0.0, Quaternion.IDENTITY, Vector3.ZERO)
	for it: Dictionary in items:
		if not it["kind"] in READINGS:
			_moving[it["id"]] = true
	_img = Image.create_from_data(_cols, 3, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	_tex = ImageTexture.create_from_image(_img)
	body = ShaderMaterial.new()
	body.shader = load(SHADER)
	body.set_shader_parameter("art", art)
	body.set_shader_parameter("parts", _tex)
	var model := scene.instantiate()
	add_child(model)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.name == "body":
			m.material_override = body
		else:
			screens = m


## Displays this model brings itself (null: PitScreens paints them).
func own_screens(_h: Helicopter, _cam: HeliCamera, _sys: PitSystems) -> Node:
	return null


## A sound of its own? Then it is played.
func play(_k: String) -> bool:
	return false


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func item(id: String) -> Dictionary:
	return items[index[id]] if index.has(id) else {}


func _put(row: int, pivot: Vector3, shift: float, q: Quaternion, move: Vector3) -> void:
	var o := row * 4
	var w := _cols * 4
	_data[o] = pivot.x; _data[o + 1] = pivot.y; _data[o + 2] = pivot.z; _data[o + 3] = shift
	o += w
	_data[o] = q.x; _data[o + 1] = q.y; _data[o + 2] = q.z; _data[o + 3] = q.w
	o += w
	_data[o] = move.x; _data[o + 1] = move.y; _data[o + 2] = move.z
	_dirty = true


func _set_lamp(row: int, x: float) -> void:
	var o := row * 4 + _cols * 8 + 3
	if _data[o] != x:
		_data[o] = x
		_dirty = true


## A value on a scale of [value, place] pairs.
static func on_scale(cal: Array, x: float) -> float:
	var lo: Array = cal[0]
	if x <= lo[0]:
		return lo[1]
	for k in range(1, cal.size()):
		var hi: Array = cal[k]
		if x <= hi[0]:
			return lerpf(lo[1], hi[1], (x - lo[0]) / (hi[0] - lo[0]))
		lo = hi
	return lo[1]


## A control was given a new setting.
func moved(id: String) -> void:
	if index.has(id):
		_moving[id] = true


## Ease the controls that were moved towards their settings (dt 0: at once).
func pose_controls(sw: Dictionary, dt: float) -> void:
	var k := 1.0 if dt <= 0.0 else 1.0 - exp(-dt * 24.0)
	for id: String in _moving.keys():
		var to: float = sw.get(id, shown.get(id, 0.0))
		var x := lerpf(shown.get(id, 0.0), to, k)
		if absf(x - to) < 0.002:
			x = to
			_moving.erase(id)
		shown[id] = x
		_control(items[index[id]], index[id] + 1, x)


## The turn of a part whose settings each have an angle, between two settings while it moves.
static func _deg(it: Dictionary, x: float) -> float:
	var d: Array = it["deg"]
	if it["kind"] == "knob":
		return lerpf(d[0], d[1], x)
	var i := clampi(int(floor(x)), 0, d.size() - 1)
	return lerpf(d[i], d[mini(i + 1, d.size() - 1)], x - i)


func _control(it: Dictionary, row: int, x: float) -> void:
	var q := Quaternion.IDENTITY
	var mv := Vector3.ZERO
	var shift := 0.0
	match it["kind"]:
		"toggle", "lever":
			q = Quaternion(it["axis"], deg_to_rad(_deg(it, x)))
		"rotary", "knob":
			q = Quaternion(it["axis"], -deg_to_rad(_deg(it, x)))
		"breaker":
			mv = it["n"] * float(it["slide_out"]) * (1.0 - x)
		"pull":
			mv = it["n"] * float(it["slide_out"]) * x
			if it.has("turns") and x > 1.0: q = Quaternion(it["n"], -deg_to_rad(float(it["turns"]) * minf((x - 1.0) * 2.0, 1.0)))
		"button":
			mv = -it["n"] * float(it["press"]) * x
		"wheel":
			shift = x * float(it["dv"])
		"throttle":                                    # slides along its slot, -0.2 = behind the stop at OFF
			mv = it["rt"] * float(it["travel"]) * x
	if it.has("rides"):                            # on a lever that is itself somewhere: its turn on top of the part's own
		var at: int = index[it["rides"]]
		var pivot: Vector3 = items[at]["p"]
		var turned := _turn_of(at + 1)
		mv = turned * (it["p"] + mv - pivot) + pivot - it["p"]
		q = turned * q
	_put(row, it["p"], shift, q, mv)


func _turn_of(row: int) -> Quaternion:
	var o := (row + _cols) * 4
	return Quaternion(_data[o], _data[o + 1], _data[o + 2], _data[o + 3])


## Lamps: how bright each one is, 0..1.
func pose_lamps(lit: Dictionary) -> void:
	for k: int in _lamps:
		var it: Dictionary = items[k]
		_set_lamp(k + 1, lit.get(it.get("lamp", it["id"]), 0.0))


## Instruments: `power` lights the displays (0 = dark).
func pose_readings(val: Dictionary) -> void:
	var disp: float = val.get("displays", 0.0)
	for k: int in _live:
		var it: Dictionary = items[k]
		var kind: String = it["kind"]
		var x: float = val.get(it.get("drive", it["id"]), 0.0) if kind != "stick" else 0.0
		match kind:
			"tape":
				var up_to := 1.0 if val.get("all_segments", 0.0) > 0.0 else on_scale(it["cal"], x)
				if up_to < 1.0 and it.has("off_from") and x >= float(it["off_from"]):
					up_to = 0.0                    # in the normal range: the warning lamps under it go out
				_set_lamp(k + 1, up_to if disp > 0.0 else 0.0)
			"digit":
				if x == _was[k]:
					continue
				_was[k] = x
				_digit(it, k + 1, x)
			"needle":
				if absf(x - _was[k]) < 0.0004:
					continue
				_was[k] = x
				if it.has("slide"):
					var s: Array = it["slide_mm"]
					_put(k + 1, it["p"], 0.0, Quaternion.IDENTITY, (it["rt"] * float(s[0]) + it["up"] * float(s[1])) * clampf(x, -1.0, 1.0))
				else:
					if it.has("wrap"):
						x = fposmod(x, float(it["wrap"]))
					elif String(it.get("drive", "")) == "alt":
						x = fposmod(x, 1000.0)
					_put(k + 1, it["p"], 0.0, Quaternion(it["n"], -deg_to_rad(on_scale(it["cal"], x))), Vector3.ZERO)
			"drum":
				if x != _was[k]:
					_was[k] = x
					_put(k + 1, it["p"], _drum(it, x), Quaternion.IDENTITY, Vector3.ZERO)
			"flag":
				if x != _was[k]:
					_was[k] = x
					_put(k + 1, it["p"], 0.0, Quaternion.IDENTITY, Vector3.ZERO if x > 0.5 else -it["n"] * 0.012)
			"adi_ball", "sai_ball":
				var own := String(it.get("drive", ""))     # "c_": an indicator with a gyro of its own
				_put(k + 1, it["p"], 0.0, Quaternion(it["n"], deg_to_rad(val.get(own + "roll", 0.0))) * Quaternion(it["rt"], deg_to_rad(val.get(own + "pitch", 0.0)))
						* Quaternion(it["up"], -deg_to_rad(val.get("ball_hdg", 0.0))), Vector3.ZERO)
			"hsi_card":
				_put(k + 1, it["p"], 0.0, Quaternion(it["n"], deg_to_rad(val.get(it.get("drive", "hsi_card"), 0.0))), Vector3.ZERO)
			"carrier":
				if absf(x - _was[k]) < 0.0004:
					continue
				_was[k] = x
				var d: Array = it["deg"]
				_put(k + 1, it["p"], 0.0, Quaternion(it["axis"], deg_to_rad(lerpf(d[0], d[1], x))), Vector3.ZERO)
				for r: int in _riders.get(it["id"], []):
					_control(items[r], r + 1, shown.get(items[r]["id"], 0.0))
			"stick":                               # leans back, and to starboard, with the pilot's hand
				var lean: Vector2 = val.get("stick", Vector2.ZERO)
				_put(k + 1, it["p"], 0.0, Quaternion(it["rt"], deg_to_rad(float(it["deg"][0]) * lean.y)) * Quaternion(it["up"], deg_to_rad(float(it["deg"][1]) * lean.x)), Vector3.ZERO)
			"compass":
				_put(k + 1, it["p"], 0.0, Quaternion(it["up"], deg_to_rad(val.get("mag_hdg", 0.0) + 180.0)), Vector3.ZERO)


## A lit digit. -1 = the display is dark, -2 = all its segments are being tested.
func _digit(it: Dictionary, row: int, x: float) -> void:
	var on := x > -1.0 or x < -1.5
	var place := int(it["place"])
	var d := 8 if x < -1.5 else int(absf(x) / pow(10.0, place)) % 10
	if d == 0 and place > 0 and x < pow(10.0, place):
		on = false
	_put(row, it["p"], d * float(it["dv"]), Quaternion.IDENTITY, Vector3.ZERO)
	_set_lamp(row, 1.0 if on else 0.0)


## A number drum: the last one rolls, the others click over as the one below passes nine.
static func _drum(it: Dictionary, x: float) -> float:
	var place := int(it["place"])
	var d := maxf(x, 0.0) / pow(10.0, place)
	var whole := floorf(d)
	var part := d - whole
	var roll := part if place == 0 else maxf(0.0, (part - (1.0 - pow(10.0, -place))) * pow(10.0, place))
	return (fposmod(whole, 10.0) + roll) * float(it["dv"])


## Send what changed to the graphics chip.
func flush() -> void:
	if not _dirty:
		return
	_dirty = false
	_img.set_data(_cols, 3, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	_tex.update(_img)


func light(flood: Vector3, backlight: Vector3) -> void:
	body.set_shader_parameter("circuits_a", Vector4(circuits[1], circuits[2], circuits[3], circuits[4]))
	body.set_shader_parameter("circuits_b", Vector2(circuits[5], circuits[6]))
	body.set_shader_parameter("flood", flood)
	body.set_shader_parameter("backlight", backlight)


## Where a control is to be touched, in this node's space, with the part as it stands now.
func grab_point(it: Dictionary) -> Vector3:
	var row: int = index[it.get("on", it["id"])] + 1
	var o := row * 4
	var w := _cols * 4
	var q := _turn_of(row)
	var pv := Vector3(_data[o], _data[o + 1], _data[o + 2])
	var mv := Vector3(_data[o + 2 * w], _data[o + 2 * w + 1], _data[o + 2 * w + 2])
	var p: Vector3 = it["p"]
	if it.has("on"):
		pass                                       # its place was measured with the part it sits on at rest
	elif it.has("grab"):
		var g: Vector3 = it["grab"] * 0.001
		p += it["rt"] * g.x + it["up"] * g.y + it["n"] * g.z
	elif it["kind"] in ["toggle", "rotary", "knob"]:
		p += it["n"] * 0.008
	return q * (p - pv) + pv + mv
