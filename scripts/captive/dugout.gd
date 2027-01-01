class_name Dugout
extends SubViewportContainer
## The dugout where the prisoner is questioned, in a world of its own: the room with its light baked in
## (models/captive/dugout.glb), the officer across the table, the guard by the door, the prisoner's tied hands, and the
## map from his helicopter with his positions marked on it. Captivity moves the talk on; this plays what it says.

const ROOM := "res://models/captive/dugout.glb"
const MAP := "res://models/captive/table_map.jpg"
const MAP_WEST := Vector2(-1500, -21700)       # the land on the map (tools/captive/pictures.py)
const MAP_SIDE := 24000.0
const EYE := Vector3(0.02, 1.20, 1.60)
const LOOK := Vector2(0.75, 0.42)              # how far he can look round (rad)
const TABLE := 0.762

## The marks on the map: [place on the land, name, lost].
var marks: Array = []
var officer := CaptiveFigure.new()
var guard := CaptiveFigure.new()
var cam := Camera3D.new()
var look := Vector2.ZERO                       # yaw, pitch the player has turned his head
var wound := 1.0                               # how badly he sways

var _view := SubViewport.new()
var _root := Node3D.new()
var _room_mat: StandardMaterial3D
var _bulb: OmniLight3D
var _lamp: SpotLight3D
var _stove: OmniLight3D
var _shadows := {}
var _t := 0.0
var _shake := 0.0
var _act := ""
var _act_t := 0.0
var _rise := 0.0                               # his head comes up


static func wanted() -> Array[String]:
	return [ROOM, CaptiveFigure.PEOPLE, MAP]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_view.add_child(_root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.008, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.47, 0.34)
	env.ambient_light_energy = 0.30
	var we := WorldEnvironment.new()
	we.environment = env
	_root.add_child(we)
	var room := (load(ROOM) as PackedScene).instantiate()
	_root.add_child(room)
	var shell := room.find_child("Dugout", true, false) as MeshInstance3D
	_room_mat = (shell.get_active_material(0) as StandardMaterial3D).duplicate()
	_room_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell.material_override = _room_mat
	_lay_map(room.find_child("TableMap", true, false) as MeshInstance3D)
	_lights()
	var people := (load(CaptiveFigure.PEOPLE) as PackedScene).instantiate()
	officer.setup("Officer", people)
	_root.add_child(officer)
	guard.setup("Guard", people)
	guard.position = Vector3(0.66, 0.43, -1.42)         # (standing: his hips are as high as the officer's seat and his legs)
	guard.rotation.y = -0.16
	_root.add_child(guard)
	_arm_guard()
	_own_hands(people)
	people.free()
	cam.fov = 58.0
	cam.near = 0.03
	cam.far = 12.0
	_root.add_child(cam)
	cam.current = true
	act("wait")
	officer.settle()
	guard.settle()
	_place()


func _lights() -> void:
	_bulb = OmniLight3D.new()
	_bulb.position = Vector3(0.10, 1.80, 0.35)
	_bulb.light_color = Color(1.0, 0.84, 0.62)
	_bulb.light_energy = 1.5
	_bulb.omni_range = 5.0
	_root.add_child(_bulb)
	_lamp = SpotLight3D.new()
	var from := Vector3(-0.485, 1.205, 0.53)
	_lamp.look_at_from_position(from, Vector3(0.02, 0.95, 1.50))
	_lamp.light_color = Color(1.0, 0.90, 0.74)
	_lamp.light_energy = 1.3
	_lamp.spot_range = 3.0
	_lamp.spot_angle = 48.0
	_root.add_child(_lamp)
	_stove = OmniLight3D.new()
	_stove.position = Vector3(1.32, 0.36, 0.26)
	_stove.light_color = Color(1.0, 0.45, 0.16)
	_stove.light_energy = 0.5
	_stove.omni_range = 2.2
	_root.add_child(_stove)
	# what the desk lamp throws back from the table into his face
	var bounce := OmniLight3D.new()
	bounce.position = Vector3(-0.15, 0.95, 0.62)
	bounce.light_color = Color(1.0, 0.86, 0.66)
	bounce.light_energy = 0.35
	bounce.omni_range = 1.6
	_root.add_child(bounce)


## His map with the positions ringed, drawn once.
func _lay_map(mi: MeshInstance3D) -> void:
	var side := 1024
	var page := SubViewport.new()
	page.size = Vector2i(side, side)
	page.disable_3d = true
	page.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := Control.new()
	c.size = Vector2(side, side)
	var tex: Texture2D = load(MAP)
	var font := MenuCanvas.ui_font()
	c.draw.connect(func() -> void:
		c.draw_texture_rect(tex, Rect2(0, 0, side, side), false)
		for m: Array in marks:
			var p: Vector2 = ((m[0] as Vector2) - MAP_WEST) / MAP_SIDE * side
			var ink := Color(0.10, 0.22, 0.62) if not m[2] else Color(0.35, 0.35, 0.4)
			c.draw_arc(p, 21.0, 0, TAU, 28, ink, 5.0, true)
			c.draw_circle(p, 5.0, ink)
			var w := font.get_string_size(m[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
			c.draw_string(font, Vector2(clampf(p.x - w * 0.5, 8, side - w - 8), p.y - 30), m[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, ink)
			c.draw_arc(p + Vector2(1, -2), 36.0, 0.3, TAU + 0.1, 30, Color(0.78, 0.08, 0.06), 5.0, true))      # and his red pencil round it
	page.add_child(c)
	_root.add_child(page)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = page.get_texture()
	mat.albedo_color = Color(0.50, 0.47, 0.42)
	mat.roughness = 0.95
	mat.metallic_specular = 0.1
	mi.material_override = mat


func _arm_guard() -> void:
	var gun := WeaponModels.make_named(WeaponModels.weapon_for("rifleman", SoldierBrain.ENEMY))
	var hold := Node3D.new()
	# across the chest, the muzzle up to his left
	hold.position = Vector3(-0.10, 0.80, 0.205)
	hold.basis = Basis.looking_at(Vector3(0.80, 0.50, 0.02), Vector3(-0.5, 0.8, 0.0))
	if gun:
		hold.add_child(gun)
	guard.body.add_child(hold)
	hold.position -= CaptiveFigure.HIPS
	var along := hold.basis * Vector3.FORWARD
	guard.reach["R"] = [Vector3(-0.155, 0.775, 0.165), Vector3(0.75, 0.25, 0.55), Vector3(0.2, 0.1, -1.0)]
	guard.reach["L"] = [Vector3(-0.10, 0.80, 0.205) + along * 0.34 + Vector3(0.05, -0.075, -0.02), Vector3(-0.55, 0.55, 0.45), Vector3(-0.1, 0.75, -0.6)]


## The player's own arms on the edge of the table, tied at the wrists.
func _own_hands(people: Node) -> void:
	for s: float in [-1.0, 1.0]:
		var wrist := Vector3(0.015 + s * 0.060, TABLE + 0.036, 1.155)
		var elbow := Vector3(0.015 + s * 0.165, TABLE - 0.045, 1.155 + 0.225)
		var lo := Node3D.new()
		lo.add_child(CaptiveFigure.piece(people, "You_Lo", s > 0.0))
		lo.transform = Transform3D(CaptiveFigure._along(wrist - elbow, Vector3.DOWN), elbow)
		_root.add_child(lo)
		var hand := Node3D.new()
		hand.add_child(CaptiveFigure.piece(people, "You_Hand", s > 0.0))          # (the left hand of somebody who looks the other way)
		hand.transform = Transform3D(CaptiveFigure._along(Vector3(-s * 0.40, 0.03, -1.0), Vector3(-s * 0.25, -1.0, 0.0)), wrist)
		_root.add_child(hand)
		_shadow("you%d" % int(s), Vector2(0.17, 0.30)).position = Vector3(wrist.x, TABLE + 0.0125, 1.065)


## A soft dark patch on the table: the baked room takes no shadows.
func _shadow(key: String, size: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = size
	mi.mesh = q
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.width = 64
	g.height = 64
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0, 0, 0, 0.62))
	ramp.set_color(1, Color(0, 0, 0, 0))
	g.gradient = ramp
	var m := StandardMaterial3D.new()
	m.albedo_texture = g
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	_root.add_child(mi)
	_shadows[key] = mi
	return mi


## What the officer does: wait, ask, point (at the map), slam, lean_in, back, write, dismiss.
func act(what: String) -> void:
	_act = what
	_act_t = 0.0
	var o := officer
	o.quick = 3.5
	# the hands on the table: the wrist a little over it, palms down
	var left := [Vector3(0.20, TABLE + 0.030, 0.48), Vector3(-0.55, -0.10, 0.80), Vector3(0, -1, 0)]
	var right := [Vector3(-0.19, TABLE + 0.030, 0.47), Vector3(0.45, -0.12, 0.85), Vector3(0, -1, 0)]
	match what:
		"ask":
			o.lean = 0.14
			o.turn = 0.0
			o.nod = 0.02
			right = [Vector3(-0.14, TABLE + 0.16, 0.44), Vector3(0.15, 0.25, 0.95), Vector3(0.75, -0.6, 0.1)]
		"point":
			o.lean = 0.24
			o.turn = 0.0
			o.nod = 0.20
			right = [Vector3(-0.07, TABLE + 0.055, 0.60), Vector3(0.18, -0.24, 0.95), Vector3(0.1, -1, -0.2)]
		"slam":
			o.quick = 15.0
			o.lean = 0.30
			o.nod = -0.02
			o.turn = 0.0
			right = [Vector3(-0.16, TABLE + 0.030, 0.53), Vector3(0.25, -0.10, 0.96), Vector3(0, -1, 0)]
		"lean_in":
			o.lean = 0.27
			o.nod = 0.0
			o.turn = 0.06
		"back":
			o.quick = 2.2
			o.lean = -0.05
			o.nod = -0.05
			o.turn = -0.10
			left = [Vector3(0.17, TABLE + 0.030, 0.40), Vector3(-0.55, -0.10, 0.80), Vector3(0, -1, 0)]
			right = [Vector3(-0.19, TABLE + 0.030, 0.40), Vector3(0.45, -0.12, 0.85), Vector3(0, -1, 0)]
		"write":
			o.lean = 0.16
			o.nod = 0.34
			o.turn = 0.12
			right = [Vector3(-0.10, TABLE + 0.045, 0.46), Vector3(0.45, -0.35, 0.75), Vector3(0.55, -0.8, 0.0)]
		"dismiss":
			o.lean = 0.0
			o.turn = 0.62                       # to the guard
			o.nod = -0.04
			right = [Vector3(-0.30, TABLE + 0.26, 0.38), Vector3(-0.55, 0.35, 0.7), Vector3(0.6, -0.4, 0.5)]
		_:
			o.lean = 0.05
			o.turn = 0.0
			o.nod = 0.03
	o.reach = {"L": left, "R": right}


func shake(much: float) -> void:
	_shake = maxf(_shake, much)


func turn_head(d: Vector2) -> void:
	look = Vector2(clampf(look.x - d.x * 0.003, -LOOK.x, LOOK.x), clampf(look.y - d.y * 0.003, -LOOK.y, LOOK.y * 0.7))


func step(dt: float, mouth: float) -> void:
	_t += dt
	_act_t += dt
	_rise = minf(_rise + dt / 2.6, 1.0)
	officer.mouth = mouth
	if _act == "slam" and _act_t > 0.16 and _act_t - dt <= 0.16:
		shake(1.0)
	if mouth > 0.05 and _act in ["ask", "lean_in", "point"]:
		officer.nod += sin(_t * 5.3) * 0.0016 * mouth
	elif _act == "write":
		officer.reach["R"][0] = Vector3(-0.10 + 0.012 * sin(_t * 9.0) + 0.02 * sin(_t * 1.1), TABLE + 0.045, 0.46 + 0.006 * cos(_t * 11.0))
	officer.step(dt)
	guard.step(dt)
	for side: String in ["L", "R"]:
		if not _shadows.has(side):
			_shadow(side, Vector2(0.20, 0.30))
		var h: Node3D = officer.hands[side]
		var at := officer.transform * (officer.body.transform * (h.transform * Vector3(0, -0.02, 0)))
		var up := clampf((at.y - TABLE) / 0.2, 0.0, 1.0)
		var mi: MeshInstance3D = _shadows[side]
		mi.visible = at.z > 0.34
		mi.position = Vector3(at.x, TABLE + 0.0125, at.z + 0.01)
		mi.transparency = up
	# the bulb hangs on a field generator
	var f := 1.0 + 0.022 * sin(_t * 31.0) * sin(_t * 2.3) - (0.22 if fposmod(_t, 9.7) < 0.07 else 0.0)
	_bulb.light_energy = 1.5 * f
	_room_mat.albedo_color = Color(f, f, f)
	_stove.light_energy = 0.5 * (1.0 + 0.3 * sin(_t * 7.1) * sin(_t * 3.7))
	_shake = move_toward(_shake, 0.0, dt * 2.4)
	_place()


func _place() -> void:
	var up := smoothstep(0.0, 1.0, _rise)
	var sway := Vector3(sin(_t * 0.7) * 0.006, sin(_t * 1.25) * 0.005, 0) * (1.0 + wound)
	var jolt := Vector3(sin(_t * 71.0), sin(_t * 83.0 + 1.0), 0) * 0.012 * _shake * _shake
	cam.position = EYE + sway + jolt + Vector3(0, -0.05 * (1.0 - up), -0.02 * (1.0 - up))
	cam.rotation = Vector3(-0.155 + look.y - 0.55 * (1.0 - up) + sin(_t * 1.25) * 0.004, look.x + sin(_t * 0.5) * 0.006, sin(_t * 0.37) * 0.010 * (1.0 + wound))
