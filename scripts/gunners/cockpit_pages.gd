class_name CockpitPages
extends Node
## Live cockpit instruments, after the way DCS draws its helicopters' glass cockpits:
##
## * MFD pages. The cockpit models' display screens are quads mapped onto an atlas of pages side
##   by side (tools/ah64, tools/ah1z, tools/uh1y, heli_pit.mfd). Each atlas material is swapped for
##   a SubViewport of the same layout that draws the pages live: FLT (attitude, speed and altitude
##   tapes, heading, vertical speed, radar altitude, torque), TSD (heading-up moving map: roads,
##   landing zones, villages, enemy positions, the base, radar contacts), ENG (torque, turbine gas
##   temperature, NP/NR, fuel) and the TADS/TSS page when the sight is stowed. The Apache's are
##   green monochrome like its MPDs, the others in colour.
## * Round gauges. Dials with the heli_pit gauge face (UV centre at the middle of the disc) get a
##   needle that turns with airspeed, altitude, vertical speed, heading, rotor RPM, torque, fuel,
##   radar altitude or the clock, and a face with the painted needle taken off.
##
## Redraws ten times a second, and only while your eye is in or near the cockpit.

const LAYOUTS := {
	"AH64_ScreenMFD": {"pages": ["flt", "tsd", "tads", "eng"], "mono": true, "sensor": "TADS"},
	"AH1Z_ScreenMFD": {"pages": ["flt", "tsd", "tads"], "mono": false, "sensor": "TSS"},
	"UH1Y_ScreenPFD": {"pages": ["flt", "tsd"], "mono": false, "sensor": ""},
	"PIT_ScreenMFD": {"pages": ["flt", "tsd", "eng", "tads"], "mono": false, "sensor": "SIGHT"},
}
const PAGE_PX := 256
const RATE := 0.1                    # seconds between redraws
const NEAR := 8.0                    # metres: the camera this close draws them live
const DIAL_KINDS := ["airspeed", "altitude", "vsi", "heading", "rpm", "torque", "fuel", "radalt", "clock", "attitude"]
const NEEDLE_KINDS := ["airspeed", "altitude", "vsi", "heading", "rpm", "torque", "fuel", "radalt", "clock"]

var heli: Helicopter
var _screens: Array = []             # [{viewport, canvas}]
var _needles: Array = []             # [{arm: Node3D, kind}]
var _overlays: Array = []            # nodes this added to the model (freed on attach)
var _t := 0.0
var _clock := 0.0
var _away := false


## Find the screens and dials on the helicopter's model (again after an aircraft swap).
func attach(h: Helicopter) -> void:
	for s in _screens:
		(s["viewport"] as Node).queue_free()
	for o in _overlays:
		if is_instance_valid(o):
			o.queue_free()
	_overlays.clear()
	_screens.clear()
	_needles.clear()
	_horizon = null
	_away = false
	heli = h
	if h == null or h.model == null:
		return
	var join := AircraftJoin.of(h.model)
	if join:
		join.undo(false)             # its screens get new materials: joined again after
	var mats := {}                   # material name -> live material
	var dial_meshes: Array = []
	for mi: MeshInstance3D in h.model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var mt := mi.get_active_material(si)
			if mt == null:
				continue
			var nm := mt.resource_name
			if LAYOUTS.has(nm):
				if not mats.has(nm):
					mats[nm] = _live_material(nm)
				mi.set_surface_override_material(si, mats[nm])
			elif nm == "PIT_GaugeFace":
				mi.set_surface_override_material(si, _dial_material(mt))
				dial_meshes.append([mi, si])
	for d in dial_meshes:
		_add_needles(d[0], d[1])
	_add_overlays(h)


## Off while a full cockpit (FullPit) stands in the panel's place.
func set_shown(on: bool) -> void:
	if on == not _away:
		return
	_away = not on
	for o in _overlays:
		if is_instance_valid(o) and o is Node3D:
			(o as Node3D).visible = on


func _live_material(nm: String) -> StandardMaterial3D:
	var lay: Dictionary = LAYOUTS[nm]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _page_viewport(lay["pages"], lay["mono"], lay["sensor"])
	m.albedo_color = Color(0.9, 0.9, 0.9)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


## A SubViewport drawing `pages` side by side, PAGE_PX square each; returns its texture.
func _page_viewport(pages: Array, mono: bool, sensor: String, page_w := PAGE_PX) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(page_w * pages.size(), PAGE_PX)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var canvas := Pages.new()
	canvas.owner_pages = self
	canvas.pages = pages
	canvas.mono = mono
	canvas.sensor = sensor
	canvas.page_w = page_w
	canvas.size = Vector2(vp.size)
	vp.add_child(canvas)
	_screens.append({"viewport": vp, "canvas": canvas})
	return vp.get_texture()


## Imported cockpits whose instruments are painted on the panel texture: a live screen quad
## over each painted display, a dial face and needle over each painted gauge. Their places come
## from data/cockpits/<model file name>.json (model frame, measured by ray casts off the model):
## {"screens": [{"center", "normal", "up", "size": [w, h], "page": "flt" / "tsd" / "eng"}],
##  "dials": [{"center", "normal", "radius", "kind" (dial_angle), "scale"}]}
## A dial with a "scale" [zero, sweep, full] keeps its painted face, and its needle reads on that:
## degrees clockwise from twelve o'clock where it starts, how far it turns to `full` (dial_value).
static func overlay_data(id: String) -> Dictionary:
	var path := "res://data/cockpits/%s.json" % id
	if not FileAccess.file_exists(path):
		return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not j is Dictionary:
		return {}
	var v3 := func(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
	var out := {"screens": [], "dials": []}
	for sc in j.get("screens", []):
		out["screens"].append({"center": v3.call(sc["center"]), "normal": v3.call(sc["normal"]), "up": v3.call(sc["up"]),
			"size": Vector2(sc["size"][0], sc["size"][1]), "page": sc["page"]})
	for dl in j.get("dials", []):
		out["dials"].append({"center": v3.call(dl["center"]), "normal": v3.call(dl["normal"]), "radius": float(dl["radius"]),
			"kind": dl["kind"], "scale": dl.get("scale", [])})
	return out


func _add_overlays(h: Helicopter) -> void:
	var data := overlay_data(h.def.model_path.get_file().get_basename())
	if data.is_empty():
		return
	var screens: Array = data["screens"]
	if not screens.is_empty():
		var pages: Array = []
		for sc: Dictionary in screens:
			if not pages.has(sc["page"]):
				pages.append(sc["page"])
		# pages as wide as the screens (the painted displays are wider than they are tall)
		var sz0: Vector2 = screens[0]["size"]
		var tex := _page_viewport(pages, false, "", int(PAGE_PX * clampf(sz0.x / sz0.y, 1.0, 2.0)))
		for sc: Dictionary in screens:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_texture = tex
			m.albedo_color = Color(0.9, 0.9, 0.9)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			m.uv1_scale = Vector3(1.0 / pages.size(), 1, 1)
			m.uv1_offset = Vector3(float(pages.find(sc["page"])) / pages.size(), 0, 0)
			var q := QuadMesh.new()
			q.size = sc["size"]
			q.material = m
			var mi := MeshInstance3D.new()
			mi.name = "LiveScreen_" + String(sc["page"])
			mi.mesh = q
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var n := (sc["normal"] as Vector3).normalized()
			var right := (sc["up"] as Vector3).cross(n).normalized()
			mi.transform = Transform3D(Basis(right, n.cross(right), n), (sc["center"] as Vector3) + n * 0.002)
			h.model.add_child(mi)
			_overlays.append(mi)
	for dl: Dictionary in data["dials"]:
		var n := (dl["normal"] as Vector3).normalized()
		var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
		var right := up.cross(n).normalized()
		var xf := Transform3D(Basis(right, n.cross(right), n), (dl["center"] as Vector3) + n * 0.002)
		var r: float = dl["radius"]
		if dl["kind"] == "attitude":
			_add_horizon(h.model, xf, r)
			continue
		if not (dl["scale"] as Array).is_empty():
			_make_needle(h.model, xf, r, dl["kind"], dl["scale"])
			continue
		var face := MeshInstance3D.new()
		face.name = "LiveDial_" + String(dl["kind"])
		var q := QuadMesh.new()
		q.size = Vector2(r, r) * 2.0
		q.material = _overlay_face_mat()
		face.mesh = q
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.transform = xf
		h.model.add_child(face)
		_overlays.append(face)
		_make_needle(h.model, xf.translated_local(Vector3(0, 0, 0.001)), r, dl["kind"])


const HORIZON_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float pitch_deg = 0.0;
uniform float bank = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(2.0, -2.0);
	float r = length(p);
	if (r > 1.0) { discard; }
	vec2 q = vec2(p.x * cos(bank) - p.y * sin(bank), p.x * sin(bank) + p.y * cos(bank));
	float deg = q.y * 40.0 + pitch_deg;          // height on the ball, degrees over the horizon
	vec3 c = deg > 0.0 ? vec3(0.10, 0.28, 0.46) : vec3(0.22, 0.12, 0.05);
	float ten = abs(fract(deg / 10.0 + 0.5) - 0.5) * 10.0;
	if (abs(deg) < 0.9 || (ten < 0.6 && abs(q.x) < 0.24)) { c = vec3(0.75); }
	// the fixed aircraft: two wings and a dot
	if ((abs(p.y) < 0.045 && abs(p.x) > 0.26 && abs(p.x) < 0.62) || r < 0.06) { c = vec3(0.85, 0.42, 0.05); }
	if (r > 0.84) { c = vec3(0.03); }
	if (r > 0.95) { c = vec3(0.10); }
	ALBEDO = c * 0.8;
}
"""
static var _horizon_shader: Shader
var _horizon: ShaderMaterial          # shared by this aircraft's artificial horizons


## A moving artificial horizon over a painted one.
func _add_horizon(parent: Node3D, xf: Transform3D, r: float) -> void:
	if _horizon_shader == null:
		_horizon_shader = Shader.new()
		_horizon_shader.code = HORIZON_SHADER
	if _horizon == null:
		_horizon = ShaderMaterial.new()
		_horizon.shader = _horizon_shader
	var mi := MeshInstance3D.new()
	mi.name = "LiveDial_attitude"
	var q := QuadMesh.new()
	q.size = Vector2(r, r) * 2.0
	q.material = _horizon
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = xf
	parent.add_child(mi)
	_overlays.append(mi)


static var _overlay_mat: StandardMaterial3D

## A round gauge face with clear corners, for laying over a painted gauge.
func _overlay_face_mat() -> StandardMaterial3D:
	if _overlay_mat == null:
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for py in n:
			for px in n:
				var x := (px - n / 2.0 + 0.5) / (n / 2.0)
				var y := (py - n / 2.0 + 0.5) / (n / 2.0)
				var r := sqrt(x * x + y * y)
				var a := fposmod(rad_to_deg(atan2(y, x)), 360.0)
				var c := 0.03
				if r > 0.78 and r < 0.92 and fmod(a, 30.0) < 3.5:
					c = 0.92
				elif r > 0.84 and r < 0.92 and fmod(a, 6.0) < 1.6:
					c = 0.92
				elif r > 0.55 and r < 0.68 and fmod(a, 30.0) > 12.0 and fmod(a, 30.0) < 18.0 and int(a / 30.0) % 2 == 0:
					c = 0.75
				var col := Color(c, c, c, 1.0)
				if r > 0.94:
					col = Color(0.12, 0.12, 0.13, 1.0)       # the bezel ring
				if r > 1.0:
					col.a = 0.0
				img.set_pixel(px, py, col)
		_overlay_mat = StandardMaterial3D.new()
		_overlay_mat.albedo_texture = ImageTexture.create_from_image(img)
		_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_overlay_mat.emission_enabled = true
		_overlay_mat.emission_texture = _overlay_mat.albedo_texture
		_overlay_mat.emission_energy_multiplier = 0.25
		_overlay_mat.roughness = 0.4
	return _overlay_mat


## The gauge face again without its painted needle (the live one turns over it).
static var _face_tex: ImageTexture

func _dial_material(src: Material) -> Material:
	if _face_tex == null:
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		for py in n:
			for px in n:
				var x := (px - n / 2.0 + 0.5) / (n / 2.0)
				var y := (py - n / 2.0 + 0.5) / (n / 2.0)
				var r := sqrt(x * x + y * y)
				var a := fposmod(rad_to_deg(atan2(y, x)), 360.0)
				var c := 0.03
				if r > 0.78 and r < 0.92 and fmod(a, 30.0) < 3.5:
					c = 0.92
				elif r > 0.84 and r < 0.92 and fmod(a, 6.0) < 1.6:
					c = 0.92
				elif r > 0.55 and r < 0.68 and fmod(a, 30.0) > 12.0 and fmod(a, 30.0) < 18.0 and int(a / 30.0) % 2 == 0:
					c = 0.75
				if r > 0.97:
					c = 0.08
				img.set_pixel(px, py, Color(c, c, c))
		_face_tex = ImageTexture.create_from_image(img)
	var m := src.duplicate() as Material
	if m is StandardMaterial3D:
		(m as StandardMaterial3D).albedo_texture = _face_tex
		if (m as StandardMaterial3D).emission_texture:
			(m as StandardMaterial3D).emission_texture = _face_tex
	return m


## The dials in a mesh surface: each is a fan round a vertex mapped to the middle of the face.
func _add_needles(mi: MeshInstance3D, si: int) -> void:
	var arr := mi.mesh.surface_get_arrays(si)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	if uvs.is_empty():
		return
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx = PackedInt32Array(range(verts.size()))
	# each dial is a fan of triangles round its middle vertex: gather each fan's rim
	var fans := {}                   # rounded centre -> [centre, rim vertex indices]
	for t in range(0, idx.size() - 2, 3):
		for j in 3:
			var ci := idx[t + j]
			if uvs[ci].distance_to(Vector2(0.5, 0.5)) > 0.01:
				continue
			var key := Vector3i((verts[ci] * 2000.0).round())
			if not fans.has(key):
				fans[key] = [verts[ci], []]
			(fans[key][1] as Array).append(idx[t + (j + 1) % 3])
			(fans[key][1] as Array).append(idx[t + (j + 2) % 3])
	var centres: Array = fans.values()
	# top to bottom, left to right as you face the panel (model frame: x right, y up)
	centres.sort_custom(func(a: Array, b: Array) -> bool:
		var pa: Vector3 = a[0]
		var pb: Vector3 = b[0]
		return pa.y > pb.y + 0.04 or (absf(pa.y - pb.y) <= 0.04 and pa.x < pb.x))
	for k in centres.size():
		var c: Vector3 = centres[k][0]
		var right := Vector3.ZERO     # the face's 3 o'clock (u = 1) and 12 o'clock (v = 1 in Blender)
		var up := Vector3.ZERO
		var r := 0.0
		var best_u := -1.0
		var best_v := 2.0
		for i: int in centres[k][1]:
			var d := verts[i] - c
			if uvs[i].x > best_u:
				best_u = uvs[i].x
				right = d
				r = d.length()
			if uvs[i].y < best_v:          # glTF flips v: Blender's top is v = 0 here
				best_v = uvs[i].y
				up = d
		if r <= 0.0 or right.length() < 1e-5 or up.length() < 1e-5:
			continue
		var x := right.normalized()
		var z := x.cross(up.normalized()).normalized()
		var y := z.cross(x).normalized()
		_make_needle(mi, Transform3D(Basis(x, y, z), c + z * 0.0015), r, NEEDLE_KINDS[k % NEEDLE_KINDS.size()])


## A needle turning in the plane of `xf` (x = 3 o'clock, z out of the dial) round its origin.
func _make_needle(parent: Node3D, xf: Transform3D, r: float, kind: String, scale: Array = []) -> void:
	var pivot := Node3D.new()
	pivot.name = "Needle_" + kind
	pivot.transform = xf
	parent.add_child(pivot)
	var needle := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(r * 0.08, r * 0.82, 0.001)
	needle.mesh = bm
	needle.position = Vector3(0, r * 0.82 * 0.5 - r * 0.08, 0)
	needle.material_override = _needle_mat()
	needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var arm := Node3D.new()
	arm.name = "Arm"
	pivot.add_child(arm)
	arm.add_child(needle)
	var hub := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.09
	cm.bottom_radius = r * 0.09
	cm.height = 0.002
	cm.radial_segments = 10
	hub.mesh = cm
	hub.rotation = Vector3(PI / 2, 0, 0)
	hub.material_override = _needle_mat()
	pivot.add_child(hub)
	_needles.append({"arm": arm, "kind": kind, "scale": scale})
	_overlays.append(pivot)


static var _nmat: StandardMaterial3D

func _needle_mat() -> StandardMaterial3D:
	if _nmat == null:
		_nmat = StandardMaterial3D.new()
		_nmat.albedo_color = Color(0.95, 0.95, 0.88)
		_nmat.emission_enabled = true
		_nmat.emission = Color(0.5, 0.5, 0.45)
		_nmat.emission_energy_multiplier = 0.4
	return _nmat


## The needle's angle (radians, counter-clockwise from 3 o'clock) for a kind of dial.
func dial_angle(kind: String) -> float:
	var fm := heli.fm
	var sweep := func(v: float) -> float:          # 0..1 over 270 degrees from 7:30 clockwise
		return deg_to_rad(225.0 - 270.0 * clampf(v, 0.0, 1.0))
	match kind:
		"airspeed":
			return sweep.call(fm.airspeed_kt() / 200.0)
		"altitude":
			return deg_to_rad(90.0 - 360.0 * fposmod(fm.altitude_ft(), 1000.0) / 1000.0)
		"vsi":
			return deg_to_rad(180.0 - 160.0 * clampf(fm.vertical_speed_fpm() / 2000.0, -1.0, 1.0))
		"heading":
			return deg_to_rad(90.0 - fm.heading_deg())
		"rpm":
			return sweep.call(fm.rpm / 1.1)
		"torque":
			return sweep.call(torque())
		"fuel":
			var d := heli.damage
			return sweep.call(d.fuel / maxf(d.fuel_capacity, 1.0) if d else 0.0)
		"radalt":
			return sweep.call(fm.radar_alt_ft() / 500.0)
		"clock":
			return deg_to_rad(90.0 - 6.0 * fmod(_clock, 60.0))
	return 0.0


## A needle's angle: on its painted scale where it has one.
func needle_angle(n: Dictionary) -> float:
	var sc: Array = n["scale"]
	if sc.is_empty():
		return dial_angle(n["kind"])
	var v := dial_value(n["kind"]) / float(sc[2])
	match n["kind"]:
		"altitude", "heading", "clock":
			v = fposmod(v, 1.0)                      # round and round
		"vsi":
			v = 0.5 + 0.5 * clampf(v, -1.0, 1.0)     # zero in the middle of the scale
		_:
			v = clampf(v, 0.0, 1.0)
	return deg_to_rad(90.0 - float(sc[0]) - float(sc[1]) * v)


## What a dial with its own scale reads, in the units its "full" is given in.
func dial_value(kind: String) -> float:
	var fm := heli.fm
	match kind:
		"airspeed":
			return fm.airspeed_kt()
		"altitude":
			return fm.altitude_ft()
		"vsi":
			return fm.vertical_speed_fpm()
		"heading":
			return fm.heading_deg()
		"rpm":
			return fm.rpm
		"torque":
			return torque()
		"fuel":
			var d := heli.damage
			return d.fuel / maxf(d.fuel_capacity, 1.0) if d else 0.0
		"radalt":
			return fm.radar_alt_ft()
		"clock":
			return fmod(_clock, 60.0)
	return 0.0


## Engine torque, 0..1 (as the Black Hawk's gauge clip uses it).
func torque() -> float:
	var fm := heli.fm
	return clampf((0.15 + 0.75 * fm.collective) * fm.rpm * (fm.power_available if fm.engine_on else 0.0), 0.0, 1.0)


func _process(dt: float) -> void:
	if _away or heli == null or not is_instance_valid(heli) or heli.model == null:
		return
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(heli.global_position) > NEAR:
		return
	var s := 1.0 - exp(-dt * 10.0)
	for n in _needles:
		var arm: Node3D = n["arm"]
		var want: float = needle_angle(n) - PI / 2.0     # the needle mesh points up (12 o'clock)
		arm.rotation.z = lerp_angle(arm.rotation.z, want, s)
	if _horizon:
		var b := heli.fm.basis
		_horizon.set_shader_parameter("pitch_deg", rad_to_deg(asin(clampf(-b.z.y, -1.0, 1.0))))
		_horizon.set_shader_parameter("bank", atan2(b.x.y, b.y.y))
	_t -= dt
	if _t > 0.0:
		return
	_t = RATE
	for scr in _screens:
		(scr["canvas"] as Control).queue_redraw()
		(scr["viewport"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


## Draws the pages of one atlas side by side.
class Pages:
	extends Control

	var owner_pages: CockpitPages
	var pages: Array = []
	var mono := false
	var sensor := ""
	var page_w := PAGE_PX
	var _font: Font = ThemeDB.fallback_font

	func _draw() -> void:
		var h := owner_pages.heli
		if h == null or not is_instance_valid(h):
			return
		for i in pages.size():
			var r := Rect2(i * page_w, 0, page_w, PAGE_PX)
			draw_rect(r, Color(0.0, 0.03, 0.01) if mono else Color(0.02, 0.025, 0.03))
			match pages[i]:
				"flt":
					_flt(r, h)
				"tsd":
					_tsd(r, h)
				"eng":
					_eng(r, h)
				"tads":
					_tads(r, h)

	func _c(col: Color) -> Color:
		# the Apache's MPDs: everything in shades of green
		if not mono:
			return col
		var l := clampf(col.get_luminance() * 1.3 + 0.15, 0.0, 1.0)
		return Color(0.25 * l, 1.0 * l, 0.35 * l, col.a)

	func _text(at: Vector2, t: String, fs: int, col: Color) -> void:
		draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _c(col))

	func _center(at: Vector2, t: String, fs: int, col: Color) -> void:
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(Vector2(at.x - w * 0.5, at.y), t, fs, col)

	func _right(at: Vector2, t: String, fs: int, col: Color) -> void:
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(Vector2(at.x - w, at.y), t, fs, col)

	func _label(r: Rect2, t: String) -> void:
		_center(Vector2(r.position.x + r.size.x * 0.5, r.end.y - 6), t, 13, Color(0.8, 0.9, 1.0))

	# --- FLT: attitude, tapes, heading ---------------------------------------------------------
	func _flt(r: Rect2, h: Helicopter) -> void:
		var fm := h.fm
		var c := r.get_center() + Vector2(0, -8)
		var pitch := fm.pitch_deg()
		var bank := fm.bank_deg()
		var ppd := 3.0                          # pixels per degree of pitch
		var w := Color(1, 1, 1)
		# attitude: sky and ground split by the horizon, turned by the bank
		var ai := Rect2(c - Vector2(78, 78), Vector2(156, 156))
		draw_set_transform(c, deg_to_rad(-bank), Vector2.ONE)
		var off := pitch * ppd
		var sky := Color(0.10, 0.35, 0.70) if not mono else Color(0, 0.05, 0.02)
		var gnd := Color(0.45, 0.28, 0.12) if not mono else Color(0, 0.02, 0.01)
		draw_rect(Rect2(-120, -200 + off, 240, 200), sky)
		draw_rect(Rect2(-120, off, 240, 200), gnd)
		draw_line(Vector2(-120, off), Vector2(120, off), _c(w), 2.0)
		for k in range(-30, 40, 10):
			if k == 0:
				continue
			var y := off - k * ppd
			if absf(y) > 70:
				continue
			var hw := 18.0 if k % 20 else 28.0
			draw_line(Vector2(-hw, y), Vector2(hw, y), _c(w), 1.5)
			_text(Vector2(hw + 3, y + 4), str(absi(k)), 10, w)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# mask outside the attitude box
		var bg := Color(0.0, 0.03, 0.01) if mono else Color(0.02, 0.025, 0.03)
		draw_rect(Rect2(r.position, Vector2(r.size.x, ai.position.y - r.position.y)), bg)
		draw_rect(Rect2(Vector2(r.position.x, ai.end.y), Vector2(r.size.x, r.end.y - ai.end.y)), bg)
		draw_rect(Rect2(r.position, Vector2(ai.position.x - r.position.x, r.size.y)), bg)
		draw_rect(Rect2(Vector2(ai.end.x, r.position.y), Vector2(r.end.x - ai.end.x, r.size.y)), bg)
		# the aircraft symbol
		var y := Color(1.0, 0.85, 0.1)
		draw_line(c + Vector2(-40, 0), c + Vector2(-14, 0), _c(y), 3.0)
		draw_line(c + Vector2(14, 0), c + Vector2(40, 0), _c(y), 3.0)
		draw_circle(c, 3.0, _c(y))
		# speed (left) and altitude (right) boxes, with the tapes' ticks
		var kt := fm.airspeed_kt()
		var alt := fm.altitude_ft()
		for side in [-1, 1]:
			var x0 := r.position.x + 4.0 if side < 0 else ai.end.x + 4.0
			var tw := ai.position.x - r.position.x - 8.0
			var v := kt if side < 0 else alt / 10.0
			for k in range(-4, 5):
				var ty := c.y - k * 18.0 + fmod(v, 10.0) * 1.8
				if absf(ty - c.y) < 76:
					draw_line(Vector2(x0 + (tw - 8 if side < 0 else 0), ty), Vector2(x0 + (tw if side < 0 else 8), ty), _c(Color(0.8, 0.8, 0.8)), 1.0)
			draw_rect(Rect2(x0, c.y - 10, tw, 20), Color(0, 0, 0))
			draw_rect(Rect2(x0, c.y - 10, tw, 20), _c(w), false, 1.0)
			var t := "%d" % int(kt) if side < 0 else "%d" % int(alt)
			_center(Vector2(x0 + tw * 0.5, c.y + 5), t, 13, w)
		_center(Vector2(r.position.x + 18, ai.position.y - 4), "KTS", 10, Color(0.7, 0.8, 0.9))
		_center(Vector2(ai.end.x + 18, ai.position.y - 4), "FT", 10, Color(0.7, 0.8, 0.9))
		# heading along the top, radar altitude, vertical speed and torque underneath
		var hdg := fm.heading_deg()
		_center(Vector2(c.x, r.position.y + 16), "%03d" % (int(round(hdg)) % 360), 15, w)
		for k in range(-3, 4):
			var deg := int(floor(hdg / 10.0)) * 10 + k * 10
			var x := c.x + (deg - hdg) * 3.2
			if absf(x - c.x) < 70:
				draw_line(Vector2(x, r.position.y + 20), Vector2(x, r.position.y + 26), _c(w), 1.0)
		var by := r.end.y - 18
		_text(Vector2(r.position.x + 6, by), "R%d" % int(fm.radar_alt_ft()), 12, Color(0.6, 1.0, 0.6))
		var vs := fm.vertical_speed_fpm()
		_center(Vector2(c.x, by), "VS %+d" % int(round(vs / 10.0) * 10), 12, w)
		_right(Vector2(r.end.x - 6, by), "TQ %d%%" % int(owner_pages.torque() * 100.0), 12, Color(0.6, 1.0, 0.6))
		_label(r, "FLT")

	# --- TSD: heading-up moving map ------------------------------------------------------------
	func _tsd(r: Rect2, h: Helicopter) -> void:
		var fm := h.fm
		var own := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.66)
		var range_m := 5000.0                      # from own ship to the top edge
		var s := (own.y - r.position.y) / range_m
		var hdg := deg_to_rad(fm.heading_deg())
		var me := Vector2(fm.pos.x, fm.pos.z)
		var to_px := func(p: Vector2) -> Vector2:
			var d := (p - me).rotated(-hdg)       # heading up: north turned by the heading
			return own + d * s
		var clip := r.grow(-2)
		# roads
		for road in MapLayout.ROADS:
			var pts := PackedVector2Array()
			for p in road:
				pts.append(to_px.call(p))
			_clipped_polyline(pts, clip, Color(0.75, 0.6, 0.35, 0.8), 1.5)
		# range rings and the compass
		for k in [1, 2, 3]:
			draw_arc(own, (own.y - r.position.y) * k / 3.0, -PI, 0.0, 48, _c(Color(0.5, 0.6, 0.7, 0.5)), 1.0)
		for k in 12:
			var a := deg_to_rad(k * 30.0) - hdg - PI / 2.0
			var rr := (own.y - r.position.y) * 0.98
			var p := own + Vector2(cos(a), sin(a)) * rr
			if clip.has_point(p):
				var t: String = ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][k]
				_center(p + Vector2(0, 4), t, 11 if k % 3 else 13, Color(0.9, 0.9, 0.9) if k % 3 else Color(1, 1, 1))
		# landing zones, villages (red where the enemy holds them), the base
		var enemy := {}
		for st in MapLayout.SITES:
			enemy[st["name"]] = true
		for v in MapLayout.VILLAGES:
			var p: Vector2 = to_px.call(v["center"])
			if clip.has_point(p):
				var col := Color(1.0, 0.3, 0.25) if enemy.has(v["name"]) else Color(0.8, 0.8, 0.8)
				draw_arc(p, 4.0, 0, TAU, 12, _c(col), 1.5)
				_text(p + Vector2(6, 4), String(v["name"]).to_upper(), 9, col)
		for lz in MapLayout.LANDING_ZONES:
			var p: Vector2 = to_px.call(lz["center"])
			if clip.has_point(p):
				draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), _c(Color(1.0, 0.6, 0.15)), false, 1.2)
		var fob: Vector2 = to_px.call(MapLayout.FOB)
		if clip.has_point(fob):
			draw_rect(Rect2(fob - Vector2(5, 5), Vector2(10, 10)), _c(Color(0.3, 0.7, 1.0)), true)
			_text(fob + Vector2(7, 4), "FOB", 10, Color(0.5, 0.8, 1.0))
		# the Apache's radar contacts
		var sd := h.sight_display
		if sd and sd.radar:
			for ct in sd.contacts:
				var cp: Vector3 = ct["pos"]
				var p: Vector2 = to_px.call(Vector2(cp.x, cp.z))
				if clip.has_point(p):
					draw_rect(Rect2(p - Vector2(4, 3), Vector2(8, 6)), _c(Color(1.0, 0.75, 0.2)), false, 1.5)
		# own ship and the range
		var o := _c(Color(1, 1, 1))
		draw_line(own + Vector2(0, -10), own + Vector2(0, 8), o, 2.0)
		draw_line(own + Vector2(-8, -2), own + Vector2(8, -2), o, 2.0)
		draw_line(own + Vector2(-4, 7), own + Vector2(4, 7), o, 2.0)
		_text(r.position + Vector2(6, 16), "%d KM" % int(range_m / 1000.0), 11, Color(0.8, 0.9, 1.0))
		_right(Vector2(r.end.x - 6, r.position.y + 16), "%03d" % (int(round(fm.heading_deg())) % 360), 13, Color(1, 1, 1))
		_label(r, "TSD")

	func _clipped_polyline(pts: PackedVector2Array, clip: Rect2, col: Color, w: float) -> void:
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			if clip.has_point(a) or clip.has_point(b):
				draw_line(a.clamp(clip.position, clip.end), b.clamp(clip.position, clip.end), _c(col), w)

	# --- ENG: engines and rotor ---------------------------------------------------------------
	func _eng(r: Rect2, h: Helicopter) -> void:
		var fm := h.fm
		var tq := owner_pages.torque()
		var on := fm.engine_on
		var p := fm.power_available
		var tgt := (420.0 + 430.0 * tq) if on else 60.0
		var np := fm.rpm * 100.0 if on else 0.0
		var nr := fm.rpm * 100.0
		var bars := [["TQ", tq * 100.0 * minf(p * 2.0, 1.0), 100.0, 110.0], ["TQ", tq * 100.0 * clampf(p * 2.0 - 1.0, 0.0, 1.0) if p < 1.0 else tq * 100.0, 100.0, 110.0],
			["TGT", tgt, 870.0, 1000.0], ["NP", np, 104.0, 120.0], ["NR", nr, 104.0, 120.0]]
		var x0 := r.position.x + 18.0
		var top := r.position.y + 30.0
		var hb := 150.0
		for i in bars.size():
			var b: Array = bars[i]
			var x := x0 + i * 46.0
			var frac := clampf(float(b[1]) / float(b[3]), 0.0, 1.0)
			var lim := float(b[2]) / float(b[3])
			var col := Color(0.3, 1.0, 0.4)
			if frac > lim:
				col = Color(1.0, 0.85, 0.2)
			draw_rect(Rect2(x, top, 22, hb), _c(Color(0.6, 0.6, 0.6)), false, 1.0)
			draw_rect(Rect2(x + 3, top + hb * (1.0 - frac), 16, hb * frac), _c(col))
			draw_line(Vector2(x - 3, top + hb * (1.0 - lim)), Vector2(x + 25, top + hb * (1.0 - lim)), _c(Color(1.0, 0.3, 0.2)), 2.0)
			_center(Vector2(x + 11, top - 6), str(b[0]) + ("%d" % (1 + i) if i < 2 else ""), 11, Color(0.9, 0.9, 0.9))
			_center(Vector2(x + 11, top + hb + 14), "%d" % int(b[1]), 11, Color(1, 1, 1))
		var d := h.damage
		var fuel_kg := d.fuel if d else 0.0
		_text(Vector2(r.position.x + 10, r.end.y - 34), "FUEL %d LB" % int(fuel_kg * 2.2046), 12, Color(1, 1, 1))
		if not on:
			_right(Vector2(r.end.x - 10, r.end.y - 34), "ENG OFF", 12, Color(1.0, 0.8, 0.2))
		elif p < 0.99:
			_right(Vector2(r.end.x - 10, r.end.y - 34), "ENG OUT" if p < 0.05 else "1 ENG", 12, Color(1.0, 0.3, 0.2))
		_label(r, "ENG")

	# --- TADS/TSS page with the sight stowed ----------------------------------------------------
	func _tads(r: Rect2, h: Helicopter) -> void:
		var c := r.get_center()
		var g := Color(0.75, 0.75, 0.75)
		for k in 6:
			draw_line(Vector2(r.position.x, r.position.y + 40 + k * 32), Vector2(r.end.x, r.position.y + 52 + k * 30), _c(Color(0.25, 0.25, 0.25)), 6.0)
		draw_line(c + Vector2(-30, 0), c + Vector2(-8, 0), _c(g), 1.5)
		draw_line(c + Vector2(8, 0), c + Vector2(30, 0), _c(g), 1.5)
		draw_line(c + Vector2(0, -30), c + Vector2(0, -8), _c(g), 1.5)
		draw_line(c + Vector2(0, 8), c + Vector2(0, 30), _c(g), 1.5)
		var nm := sensor if sensor != "" else "SIGHT"
		_text(r.position + Vector2(8, 18), nm, 13, Color(1, 1, 1))
		var on := h.sight != null and h.sight.active
		_center(Vector2(c.x, r.end.y - 28), "%s %s" % [nm, "ON" if on else "STOW"], 13, Color(1.0, 0.85, 0.3) if not on else Color(0.5, 1.0, 0.5))
		_label(r, nm)
