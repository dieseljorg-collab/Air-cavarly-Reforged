class_name A10Cockpit
extends Node3D
## The A-10A's cockpit as an object: the model, and the table that moves its parts. Positions come
## from JetSystems (switch settings in `sw`, instrument readings in `val`, lamps in `lit`); this
## only turns them into needle angles, drum numbers and lamp brightness.
##
## Model, artwork and the list of controls are built by tools/a10/build_cockpit.py.

const MODEL := "res://models/a10/a10_cockpit.glb"
const ART := "res://models/a10/a10_cockpit.png"
const DATA := "res://data/cockpits/a10.json"
const SHADER := "res://scripts/jet/a10_cockpit.gdshader"
const COLS := 700

var items: Array = []                     # the build script's records, in part order (part 1 = items[0])
var index := {}                           # id -> place in items
var eye := Vector3(0, 1.1, 0.66)
var hud := {}
var body: ShaderMaterial
var model: Node3D
var shown := {}                           # id -> where the part is drawn now (eases to the setting)
var stick := Vector2.ZERO                 # -1..1: right, pull
var pedals := 0.0
var canopy_lost := false
var stick_shown := true                   # false folds the stick away, to reach what is behind it
var circuits := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])

var _data := PackedFloat32Array()
var _img: Image
var _tex: ImageTexture
var _watch: Array = []                     # per part: switch, reading, lamp it follows and what they last were


func _ready() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	items = d["items"]
	hud = d["hud"]
	eye = _v(d["eye"])
	for k in items.size():
		var it: Dictionary = items[k]
		index[it["id"]] = k
		for key in ["p", "n", "up", "rt"]:
			it[key] = _v(it[key])
		for key in ["grab", "ahead"]:
			if it.has(key):
				it[key] = _v(it[key])
		var ax: String = it.get("ax", "z")
		it["axis"] = it["n"] if ax == "z" else (it["rt"] if ax == "x" else it["up"])
		if it.has("start"):
			shown[it["id"]] = float(it["start"])
		var always: bool = it["kind"] in ["adi_ball", "sai_ball", "hsi_card", "compass", "stick", "pedal", "canopy"]
		_watch.append(["" if always else it["id"], it.get("drive", it["id"]), it.get("lamp", it["id"]), NAN, NAN, NAN])
	_data.resize(COLS * 3 * 4)
	for i in COLS:
		_put(i, Vector3.ZERO, 0.0, Quaternion.IDENTITY, Vector3.ZERO, 0.0)
	_img = Image.create_from_data(COLS, 3, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	_tex = ImageTexture.create_from_image(_img)
	body = ShaderMaterial.new()
	body.shader = load(SHADER)
	body.set_shader_parameter("art", load(ART))
	body.set_shader_parameter("grime", _grime())
	body.set_shader_parameter("parts", _tex)
	model = (load(MODEL) as PackedScene).instantiate()
	add_child(model)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.extra_cull_margin = 2.0
		if m.name == "body":
			m.material_override = _plain() if A10Loader.plain.has("cockpit") else body
		elif m.name == "glass":
			m.visible = false
			m.material_override = _glass()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pose({}, {}, {}, 0.0)


func mesh(nm: String) -> MeshInstance3D:
	return model.find_child(nm, true, false) as MeshInstance3D


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## Worn paint: a small repeating cloud, made once.
static func _grime() -> Texture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.02
	n.fractal_octaves = 5
	var im := n.get_seamless_image(256, 256)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## The cockpit without its moving parts, for a phone that can't draw them.
func _plain() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load(ART)
	m.roughness = 0.8
	return m


## The canopy shares the moving-parts table, so it opens with its frame.
func _glass() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D parts : filter_nearest, repeat_disable;
vec3 spin(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
void vertex() {
	int id = int(UV2.x + 0.5);
	vec4 a = texelFetch(parts, ivec2(id, 0), 0); vec4 q = texelFetch(parts, ivec2(id, 1), 0); vec4 t = texelFetch(parts, ivec2(id, 2), 0);
	VERTEX = spin(q, VERTEX - a.xyz) + a.xyz + t.xyz; NORMAL = spin(q, NORMAL);
}
void fragment() {
	float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = vec3(0.55, 0.66, 0.62); ROUGHNESS = 0.06; SPECULAR = 0.5; ALPHA = 0.025 + 0.16 * f;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("parts", _tex)
	return m


func _put(row: int, pivot: Vector3, shift: float, q: Quaternion, move: Vector3, lamp: float) -> void:
	var o := row * 4
	var w := COLS * 4
	_data[o] = pivot.x; _data[o + 1] = pivot.y; _data[o + 2] = pivot.z; _data[o + 3] = shift
	o += w
	_data[o] = q.x; _data[o + 1] = q.y; _data[o + 2] = q.z; _data[o + 3] = q.w
	o += w
	_data[o] = move.x; _data[o + 1] = move.y; _data[o + 2] = move.z; _data[o + 3] = lamp


static func dial_angle(cal: Array, x: float) -> float:
	var lo: Array = cal[0]
	if x <= lo[0]:
		return lo[1]
	for k in range(1, cal.size()):
		var hi: Array = cal[k]
		if x <= hi[0]:
			return lerpf(lo[1], hi[1], (x - lo[0]) / (hi[0] - lo[0]))
		lo = hi
	return lo[1]


## The turn of a part whose settings each have an angle, between two settings when it is moving.
static func _deg(it: Dictionary, x: float) -> float:
	var d: Array = it["deg"]
	if it["kind"] == "knob":
		return lerpf(d[0], d[1], x)
	var i := clampi(int(floor(x)), 0, d.size() - 1)
	return lerpf(d[i], d[mini(i + 1, d.size() - 1)], x - i)


## Move everything to where the systems say it is.
func pose(sw: Dictionary, val: Dictionary, lit: Dictionary, dt: float) -> void:
	var ease_ := 1.0 if dt <= 0.0 else 1.0 - exp(-dt * 24.0)
	for k in items.size():
		# most parts stand still most of the time: leave those as they are
		var watch: Array = _watch[k]
		if watch[0] != "" and dt > 0.0:
			var a: float = sw.get(watch[0], 0.0)
			var b: float = val.get(watch[1], 0.0)
			var c: float = lit.get(watch[2], 0.0)
			if a == watch[3] and b == watch[4] and c == watch[5] and absf(a - shown.get(watch[0], a)) < 0.001:
				continue
			watch[3] = a; watch[4] = b; watch[5] = c
		var it: Dictionary = items[k]
		var id: String = it["id"]
		var q := Quaternion.IDENTITY
		var mv := Vector3.ZERO
		var shift := 0.0
		var lamp := 0.0
		var pivot: Vector3 = it["p"]
		if it.has("lamp"):
			lamp = lit.get(it["lamp"], 0.0)
		match it["kind"]:
			"toggle", "lever", "canopy":
				q = Quaternion(it["axis"], deg_to_rad(_deg(it, _ease(id, sw, ease_))))
			"rotary", "knob":
				if it.has("slide_out"):
					mv = it["n"] * float(it["slide_out"]) * _ease(id, sw, ease_)
				else:
					q = Quaternion(it["axis"], -deg_to_rad(_deg(it, _ease(id, sw, ease_))))
			"breaker":
				mv = it["n"] * float(it["slide_out"]) * (1.0 - _ease(id, sw, ease_))
			"pull", "knob_pull":
				mv = it["n"] * float(it["slide_out"]) * _ease(id, sw, ease_)
			"button":
				mv = -it["n"] * float(it["press"]) * _ease(id, sw, ease_)
			"lamp":
				lamp = lit.get(id, 0.0)
			"throttle":
				var t: Dictionary = it["throw"]
				var x := _ease(id, sw, ease_)
				var mm := lerpf(t["idle"], t["full"], x) if x >= 0.0 else lerpf(t["idle"], t["off"], minf(1.0, -x * 5.0))
				q = Quaternion(it["rt"], -asin(mm / (float(t["depth"]) + 40.0)))
			"hat":
				var d: int = int(sw.get(id, 0))
				if d > 0:
					var ax: Vector3 = [it["rt"], -it["up"], -it["rt"], it["up"]][d - 1]
					q = Quaternion(ax, -0.22)
			"needle":
				var x: float = val.get(it.get("drive", id), 0.0)
				if it.has("slide"):
					var s: Array = it["slide_mm"]
					mv = (it["rt"] * float(s[0]) + it["up"] * float(s[1])) * clampf(x, -1.0, 1.0)
				else:
					if it.has("wrap"):
						x = fposmod(x, float(it["wrap"]))
					elif id == "alt":
						x = fposmod(x, 1000.0)
					q = Quaternion(it["n"], -deg_to_rad(dial_angle(it["cal"], x)))
			"drum":
				shift = _drum(it, val)
			"wheel":
				shift = (_ease(id, sw, ease_)) * float(it["dv"])
			"flag":
				mv = Vector3.ZERO if val.get(it["drive"], 0.0) > 0.5 else -it["n"] * 0.012
			"adi_ball", "sai_ball":
				var pre := "sai_" if it["kind"] == "sai_ball" else ""
				var pitch := deg_to_rad(val.get(pre + "pitch", 0.0))
				var roll := deg_to_rad(val.get(pre + "roll", 0.0))
				var hdg := deg_to_rad(val.get("ball_hdg", 0.0)) if pre == "" else 0.0
				q = Quaternion(it["n"], roll) * Quaternion(it["rt"], pitch) * Quaternion(it["up"], -hdg)
			"hsi_card":
				q = Quaternion(it["n"], deg_to_rad(val.get("hsi_card", 0.0)))
			"compass":
				q = Quaternion(it["up"], deg_to_rad(val.get("mag_hdg", 0.0) + 180.0))
			"stick":
				q = Quaternion(Vector3(0, 0, 1), -stick.x * 0.16) * Quaternion(Vector3(1, 0, 0), stick.y * 0.17)
				if not stick_shown: mv = Vector3(0, -9, 0)
			"pedal":
				mv = Vector3(0, 0, (-0.045 if id == "pedal_r" else 0.045) * pedals + 0.04 * shown.get("pedal_adj", 0.0))
		if id == "canopy_shell" and canopy_lost: mv = Vector3(0, -60, 0)
		_put(k + 1, pivot, shift, q, mv, lamp)
	_img.set_data(COLS, 3, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	_tex.update(_img)
	body.set_shader_parameter("circuits_a", Vector4(circuits[1], circuits[2], circuits[3], circuits[4]))
	body.set_shader_parameter("circuits_b", Vector2(circuits[5], circuits[6]))


func _ease(id: String, sw: Dictionary, k: float) -> float:
	var x := lerpf(shown.get(id, 0.0), sw.get(id, shown.get(id, 0.0)), k)
	shown[id] = x
	return x


## A number drum: the last one rolls, the others click over as the one below passes nine.
func _drum(it: Dictionary, val: Dictionary) -> float:
	var x: float = maxf(0.0, val.get(it["drive"], 0.0))
	var place := int(it["place"])
	var d := x / pow(10.0, place)
	var whole := floorf(d)
	var part := d - whole
	var roll := part if place == 0 else maxf(0.0, (part - (1.0 - pow(10.0, -place))) * pow(10.0, place))
	return (fposmod(whole, 10.0) + roll) * float(it["dv"])


## Where a control is to be touched, in this node's space, with the part as it stands now.
func grab_point(it: Dictionary) -> Vector3:
	var row: int = index[it.get("on", it["id"])] + 1
	var o := row * 4
	var w := COLS * 4
	var q := Quaternion(_data[o + w], _data[o + w + 1], _data[o + w + 2], _data[o + w + 3])
	var pv := Vector3(_data[o], _data[o + 1], _data[o + 2])
	var mv := Vector3(_data[o + 2 * w], _data[o + 2 * w + 1], _data[o + 2 * w + 2])
	var p: Vector3 = it["p"]
	if it.has("grab"):
		var g: Vector3 = it["grab"] * 0.001
		p += it["rt"] * g.x + it["up"] * g.y + it["n"] * g.z
	elif it["kind"] in ["toggle", "rotary", "knob"]:
		p += it["n"] * 0.008
	return q * (p - pv) + pv + mv
