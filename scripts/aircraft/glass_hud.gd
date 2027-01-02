class_name GlassHud
extends Node
## The head-up display of an aircraft that has the plain cockpit (the F-16C): green symbols on its combiner glass
## (AircraftDef.hud_glass), nothing on the screen itself. The glass looks the picture up by the direction you see
## through it, so the symbols lie on the world outside: the flight path marker is where the aircraft goes, the ring
## where the shells strike, the cross where the next bomb would. The A-10's own is in scripts/jet/a10_screens.gd.

const PX := 512                       # what the symbols are drawn in
const VIEW_PX := 384                  # what the picture has: near what it takes up on a phone, or thin lines break up
const LINE := 5.0
const FOV := 22.0                     # degrees across the picture
const TILT := -5.5                    # its middle, degrees over the nose line
const RATE := 0.05                    # seconds between redraws
## Where the numbers stand, inside the frame of the glass all round (tests/a10_field_test.gd -- f16 measures it).
const SIDE := 140.0                   # the boxes' middle, right and left of the picture's
const BOX := Vector2(52, 22)          # half of one
const TAPE := 84.0                    # the headings', as far as they go from the middle
const EDGE := 60.0                    # a mark is not drawn nearer to the picture's side than this
const GREEN := Color(0, 1, 0)

var cam: HeliCamera
var heli: Helicopter
var glass: MeshInstance3D
var sys: PitSystems                   # a full cockpit's switches (F16Systems.hud_light, hud_modes); null = it just works
# what the marks were drawn at, degrees right and up of the nose; INF = none
var path := Vector2.INF
var gun_spot := Vector2.INF
var bomb_spot := Vector2.INF
var _view: SubViewport
var _sheet: Control
var _mat: ShaderMaterial
var _to_glass := Transform3D.IDENTITY
var _modes := {}
var _odd := false
var _t := 0.0
var _font: Font = ThemeDB.fallback_font


## The glass on this aircraft's model (again after a swap).
func attach(h: Helicopter) -> void:
	heli = h
	glass = null
	if h == null or h.model == null or h.def.hud_glass == "":
		set_process(false)
		return
	glass = h.model.find_child(h.def.hud_glass, true, false) as MeshInstance3D
	set_process(glass != null)
	if glass == null:
		return
	if _view == null:
		_build()
	glass.material_override = _mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_to_glass = (h.model.global_transform.affine_inverse() * glass.global_transform).affine_inverse()
	_mat.set_shader_parameter("eye", _to_glass * h.def.cockpit_eye)


func _build() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(VIEW_PX, VIEW_PX)
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	_sheet = Control.new()
	_sheet.size = Vector2(PX, PX)
	_sheet.scale = Vector2.ONE * VIEW_PX / PX
	_sheet.draw.connect(_paint)
	_view.add_child(_sheet)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_disabled, shadows_disabled;
uniform sampler2D pic : source_color, filter_linear, repeat_disable;
uniform float tilt;
uniform float half_fov;
uniform vec3 eye;
uniform float lit = 1.0;
uniform vec3 ink = vec3(0.10, 1.0, 0.22);
varying vec3 ray;
void vertex() { ray = VERTEX - eye; }
void fragment() {
	float x = atan(ray.x, -ray.z);
	float y = atan(ray.y, length(ray.xz)) - tilt;
	vec2 q = vec2(0.5 + x / (2.0 * half_fov), 0.5 - y / (2.0 * half_fov));
	float g = 0.0;
	if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) g = texture(pic, q).g * lit;
	ALBEDO = mix(vec3(0.20, 0.32, 0.27), ink, g);
	ALPHA = mix(0.07, 0.95, g);
}"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("tilt", deg_to_rad(TILT))
	_mat.set_shader_parameter("half_fov", deg_to_rad(FOV * 0.5))
	_mat.set_shader_parameter("pic", _view.get_texture())


func _process(dt: float) -> void:
	if not is_instance_valid(heli) or cam == null:
		return
	var on := cam.pilot_view()
	_mat.set_shader_parameter("lit", (float(sys.call("hud_light")) if sys else 1.0) if on else 0.0)       # from outside the glass is clear
	if on and sys: _mat.set_shader_parameter("eye", _to_glass * (heli.def.cockpit_eye + cam.lean))      # the head moves, the marks stay on the world
	_t -= dt
	if not on or _t > 0.0:
		return
	_t = RATE
	_sense()
	_sheet.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where the aircraft goes and its shells and bombs would strike. The two take turns, for the way down is worked out
## step by step.
func _sense() -> void:
	var fm := heli.fm
	var v := fm.basis.inverse() * fm.vel
	path = Vector2(rad_to_deg(atan2(v.x, -v.z)), rad_to_deg(atan2(v.y, Vector2(v.x, v.z).length()))) if v.length() > 15.0 else Vector2(0.0, -fm.pitch_deg())
	_odd = not _odd
	if fm.on_ground or fm.crashed:
		gun_spot = Vector2.INF
		bomb_spot = Vector2.INF
	elif _odd:
		gun_spot = seen_from_seat(heli.weapons.gun_mark()) if heli.cannon.ammo > 0 and heli.weapons.current() == "gun" else Vector2.INF
	else:
		bomb_spot = seen_from_seat(heli.bombs.impact_point()) if heli.weapons.current() == "bomb" and heli.bombs.left > 0 else Vector2.INF


## A place in the world as the pilot sees it: degrees right and up of the nose line.
func seen_from_seat(at: Vector3) -> Vector2:
	if at == Vector3.INF:
		return Vector2.INF
	var d := heli.fm.basis.inverse() * (at - heli.fm.pos) - heli.def.cockpit_eye
	return Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())))


func _spot(right: float, up: float) -> Vector2:
	return Vector2(0.5 + right / FOV, 0.5 - (up - TILT) / FOV) * PX


func _txt(at: Vector2, t: String, fs: int) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_sheet.draw_string(_font, at + Vector2(-w * 0.5, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREEN)


func _paint() -> void:
	var c := _sheet
	c.draw_rect(Rect2(0, 0, PX, PX), Color.BLACK)
	_modes = sys.call("hud_modes") if sys else {}
	_mat.set_shader_parameter("ink", _modes.get("ink", Vector3(0.10, 1.0, 0.22)))
	if not is_instance_valid(heli) or not heli.fm.engine_on and sys == null:
		return
	var fm := heli.fm
	var g := GREEN
	if bool(_modes.get("eagle", false)):
		_paint_eagle()
		return
	if bool(_modes.get("fulcrum", false)):
		MiG29Hud.paint(_sheet, _font, heli, _modes)
		_paint_aim(_spot(0, 0))
		return
	if bool(_modes.get("fitter", false)):
		Su17Hud.paint(_sheet, _spot(0, 0), _spot(gun_spot.x, gun_spot.y) if gun_spot != Vector2.INF else Vector2.INF, gun_spot, heli, _modes)
		if _modes["aims"]: _paint_aim(_spot(0, 0))
		return
	if bool(_modes.get("starfighter", false)):
		F104Hud.paint(_sheet, self, _modes)
		return
	if bool(_modes.get("fishbed", false)):
		MiG21Hud.paint(_sheet, _spot(0, 0), _spot(gun_spot.x, gun_spot.y) if gun_spot != Vector2.INF else Vector2.INF, _modes)
		_paint_aim(_spot(0, 0))
		return
	if bool(_modes.get("flogger", false)):
		MiG23Hud.paint(_sheet, _spot(0, 0), _spot(gun_spot.x, gun_spot.y) if gun_spot != Vector2.INF else Vector2.INF, _modes)
		_paint_aim(_spot(0, 0))
		return
	if bool(_modes.get("fencer", false)):
		Su24Hud.paint(_sheet, _font, heli, _modes)
		if not _modes["test"] and not _modes["grid"]: _paint_aim(_spot(0, 0))
		return
	if bool(_modes.get("tornado", false)):
		TornadoHud.paint(_sheet, _font, heli, _modes, path)
		if not _modes["test"]: _paint_aim(TornadoHud.marker(path, _modes))
		return
	if bool(_modes.get("scales_move", false)):
		_paint_viper()
		return
	# the pitch ladder hangs on the horizon and turns with the wings; dashed below it
	var middle := _spot(0, 0)
	var turn := Transform2D(deg_to_rad(-fm.bank_deg()), middle)
	for deg in range(-90, 100, 10):
		if not _shows("ladder"): break
		var y := (_spot(0, float(deg) - fm.pitch_deg()) - middle).y
		var at := turn * Vector2(0, y)
		if at.y < 100.0 or at.y > 420.0:
			continue
		for side: float in [-1.0, 1.0]:
			var a := turn * Vector2(side * 26.0, y)
			var b := turn * Vector2(side * (82.0 if deg == 0 else 54.0), y)
			if deg < 0:
				c.draw_dashed_line(a, b, g, LINE, 11.0)
			else:
				c.draw_line(a, b, g, LINE)
			if deg != 0:
				c.draw_line(b, turn * Vector2(side * 54.0, y + (10.0 if deg > 0 else -10.0)), g, LINE)
				var n := turn * Vector2(side * 72.0, y)
				if absf(n.x - 256.0) < SIDE - BOX.x - 14.0 or n.y < 180.0 or n.y > 325.0:      # not over the numbers beside it
					_txt(n, str(absi(deg)), 26)
	# the gun cross, straight ahead
	c.draw_line(middle - Vector2(10, 0), middle + Vector2(10, 0), g, LINE)
	c.draw_line(middle - Vector2(0, 10), middle + Vector2(0, 10), g, LINE)
	# flight path marker
	var fp := _spot(clampf(path.x, -4.5, 4.5), clampf(path.y, TILT - 7.5, TILT + 8.5))
	if _shows("fpm"):
		c.draw_arc(fp, 10.0, 0, TAU, 24, g, LINE)
		for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
			c.draw_line(fp + d * 10.0, fp + d * 24.0, g, LINE)
	# speed left, altitude right (height over the ground below it), heading at the top
	if _shows("scales"):
		_box(Vector2(256 - SIDE, 214), str(roundi(_speed())))
		var low: bool = _modes.get("radar_alt", false)
		_box(Vector2(256 + SIDE, 214), str(roundi((fm.radar_alt_ft() if low else fm.altitude_ft()) / 10.0) * 10))
		if _shows("ralt"): _txt(Vector2(256 + SIDE, 260), "R %d" % (roundi(fm.radar_alt_ft() / 10.0) * 10), 34)
	_txt(Vector2(256 - SIDE, 260), "%.1f G" % heli.wings().load_g, 34)
	if sys: _paint_modes()
	var hdg := fm.heading_deg()
	for k in range(-1, 2):
		if not _shows("heading"): break
		var mark := roundf(hdg / 10.0) * 10.0 + k * 10.0
		var x := 256.0 + (mark - hdg) * 8.0
		if absf(x - 256.0) > TAPE:
			continue
		c.draw_line(Vector2(x, 82), Vector2(x, 94), g, LINE)
		_txt(Vector2(x, 60), "%02d" % (int(fposmod(mark, 360.0)) / 10), 32)
	if _shows("heading"): c.draw_line(Vector2(256, 98), Vector2(256, 110), g, LINE)
	_paint_aim(fp)


## A mark the cockpit's switches have not taken away.
func _shows(what: String) -> bool:
	return bool(_modes.get(what, true))


## CAS, TAS or over the ground, as the VELOCITY switch says.
func _speed() -> float:
	var fm := heli.fm
	match int(_modes.get("speed", 0)):
		1: return fm.airspeed_kt() * (1.0 + 0.02 * fm.altitude_ft() / 1000.0)
		2: return Vector2(fm.vel.x, fm.vel.z).length() * 1.944
	return fm.airspeed_kt()


## What a full cockpit's glass shows besides: master arm, way to the steerpoint, climb scale, spare reticle, WARN.
func _paint_modes() -> void:
	_txt(Vector2(256 - SIDE, 336), String(_modes.get("arm", "")), 30)
	_txt(Vector2(256 + SIDE, 336), String(_modes.get("stpt", "")), 30)
	if _modes.get("vv", false): _climb(256.0 + SIDE - BOX.x - 12.0)
	_reticle_and_warn()


func _climb(x: float) -> void:
	var y := clampf(heli.fm.vertical_speed_fpm() / 1000.0, -3.0, 3.0) * 16.0
	_sheet.draw_line(Vector2(x, 214), Vector2(x, 214.0 - y), GREEN, LINE)
	_sheet.draw_line(Vector2(x - 5, 214), Vector2(x + 5, 214), GREEN, 3.0)


func _reticle_and_warn() -> void:
	if _modes.get("reticle", false):
		var p := _spot(0, -9.0 * float(_modes["drop"]))
		_sheet.draw_arc(p, 36.0, 0, TAU, 40, GREEN, 3.0)
		_sheet.draw_circle(p, 4.0, GREEN)
	if _modes.get("warn", false) and Time.get_ticks_msec() % 600 < 400:
		_txt(Vector2(256, 180), "WARN", 46)


# --- the F-16C's own picture ---------------------------------------------------------------------------------
const TAPE_X := 126.0                 # the moving scales' lines, right and left of the middle
const TAPE_H := 78.0                  # half their height
const LISTS := 330.0                  # the first line under them

## Moving scales for speed and altitude, a heading scale under the middle (over it with bombs), the words of the
## master mode on the left, height and steerpoint on the right. After the real one's picture in the flight manual.
func _paint_viper() -> void:
	var c := _sheet
	var fm := heli.fm
	var middle := _spot(0, 0)
	var caged: bool = _modes["caged"]                     # DRIFT C/O: no sideways drift
	var fp := _spot(0.0 if caged else clampf(path.x, -5.0, 5.0), clampf(path.y, TILT - 7.5, TILT + 8.5))
	var bombs := String(_modes["mode"]) == "CCIP"
	if _shows("ladder"): _bars(fp.x, 425.0 if bombs else 335.0)
	c.draw_line(middle - Vector2(10, 0), middle + Vector2(10, 0), GREEN, LINE)
	c.draw_line(middle - Vector2(0, 10), middle + Vector2(0, 10), GREEN, LINE)
	if _shows("fpm"):
		c.draw_arc(fp, 10.0, 0, TAU, 24, GREEN, LINE)
		for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
			c.draw_line(fp + d * 10.0, fp + d * 24.0, GREEN, LINE)
		if _shows("heading"):                               # the steering cue: fly the marker onto it
			var off := wrapf(float(_modes["bearing"]) - fm.heading_deg(), -180.0, 180.0)
			var at := Vector2(clampf(middle.x + off * PX / FOV, 256 - 90.0, 256 + 90.0), fp.y)
			c.draw_arc(at, 6.0, 0, TAU, 16, GREEN, 3.0)
			var way := Vector2.from_angle(deg_to_rad(off) - PI * 0.5)
			c.draw_line(at + way * 6.0, at + way * 20.0, GREEN, 3.0)
	var speed := _speed()
	var ft := fm.radar_alt_ft() if bool(_modes["radar_alt"]) else fm.altitude_ft()
	if _shows("scales"):
		_scale(-1.0, speed, 10.0, 50.0, 1.0, "%02d")
		_scale(1.0, ft, 100.0, 500.0, 0.1, "%03d")
		_txt(Vector2(256 - TAPE_X + 14, 214 - TAPE_H - 6), ["C", "T", "G"][int(_modes["speed"])], 24)
	_box(Vector2(256 - TAPE_X - 53, 214), str(roundi(speed) if speed >= 60.0 else 0), 40, Vector2(38, 19))
	_box(Vector2(256 + TAPE_X + 57, 214), str(roundi(ft / 10.0) * 10), 36, Vector2(42, 19))
	if _modes["vv"]: _climb(256.0 + TAPE_X - 20.0)
	_txt(Vector2(256 - TAPE_X - 44, 104), "%.1f" % heli.wings().load_g, 30)
	var lines := [String(_modes["arm"]), "%.2f" % (fm.vel.length() / 338.0), String(_modes["mode"]), String(_modes["fuel"])]
	for k in lines.size(): _txt(Vector2(256 - TAPE_X - 40, LISTS + k * 27), lines[k], 27)
	var up := roundi(fm.radar_alt_ft() / 10.0) * 10
	var low := float(_modes["alow"]) > fm.radar_alt_ft() and not fm.on_ground and Time.get_ticks_msec() % 600 < 300
	var target := heli.weapons.distance() / 1852.0
	lines = ["R %d" % up if _shows("ralt") else "", "" if low else "AL %d" % int(_modes["alow"]), "F%05.1f" % target if target > 0.0 else String(_modes["time"]), String(_modes["stpt"])]
	for k in lines.size(): _txt(Vector2(256 + TAPE_X + 42, LISTS + k * 27), lines[k], 27)
	if _shows("heading"): _headings(66.0 if bombs else 352.0, fm.heading_deg())
	if not bombs and _shows("fpm"): _roll()
	_reticle_and_warn()
	_paint_aim(fp)


## The F-15C's: heading scale along the top, moving scales for speed and altitude with their numbers in boxes, Mach and
## g on the lower left, weapon and way to the target or steerpoint below. After the real one's picture in the manual.
func _paint_eagle() -> void:
	var c := _sheet
	var fm := heli.fm
	var middle := _spot(0, 0)
	var fp := _spot(clampf(path.x, -5.0, 5.0), clampf(path.y, TILT - 7.5, TILT + 8.5))
	if _shows("ladder"): _bars(fp.x, 345.0, 118.0)
	c.draw_line(middle - Vector2(10, 0), middle + Vector2(10, 0), GREEN, LINE)
	c.draw_line(middle - Vector2(0, 10), middle + Vector2(0, 10), GREEN, LINE)
	if _shows("fpm"):
		c.draw_arc(fp, 10.0, 0, TAU, 24, GREEN, LINE)
		for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
			c.draw_line(fp + d * 10.0, fp + d * 24.0, GREEN, LINE)
	var speed := _speed()
	var ft := fm.altitude_ft()
	if _shows("scales"):
		_scale(-1.0, speed, 10.0, 50.0, 1.0, "%02d")
		_scale(1.0, ft, 100.0, 500.0, 0.1, "%03d")
	_box(Vector2(256 - TAPE_X - 53, 214), str(roundi(speed) if speed >= 45.0 else 0), 40, Vector2(38, 19))
	_box(Vector2(256 + TAPE_X + 57, 214), str(roundi(ft / 10.0) * 10), 36, Vector2(42, 19))
	if _modes["vv"]: _climb(256.0 + TAPE_X - 20.0)
	if _shows("heading"): _headings(44.0, fm.heading_deg())
	var w := heli.weapons
	var m := w.distance() / 1852.0
	var left := ["%.2f" % (fm.vel.length() / 338.0), "%.1f G" % heli.wings().load_g, String(_modes["mode"]), String(_modes["arm"])]
	var right := ["R %.1f" % m if m > 0.0 else String(_modes["stpt"]), String(_modes["time"]), "%s" % (str(w.left()) if w.current() != "" else ""), ""]
	for k in 4:
		_txt(Vector2(256 - TAPE_X - 40, LISTS + k * 27), left[k], 27)
		_txt(Vector2(256 + TAPE_X + 42, LISTS + k * 27), right[k], 27)
	_reticle_and_warn()
	_paint_aim(fp)


## The bars of the pitch ladder every five degrees, on the flight path marker's line, from `top_y` down to `floor_y`.
func _bars(x: float, floor_y: float, top_y := 60.0) -> void:
	var c := _sheet
	var pitch := heli.fm.pitch_deg()
	var turn := Transform2D(deg_to_rad(-heli.fm.bank_deg()), Vector2(x, _spot(0, 0).y))
	for deg in range(-90, 95, 5):
		var y := (_spot(0, float(deg) - pitch) - _spot(0, 0)).y
		var at := turn * Vector2(0, y)
		if at.y < top_y or at.y > floor_y:
			continue
		for side: float in [-1.0, 1.0]:
			var a := turn * Vector2(side * 28.0, y)
			var b := turn * Vector2(side * (104.0 if deg == 0 else 66.0), y)
			if deg < 0: c.draw_dashed_line(a, b, GREEN, LINE, 9.0)
			else: c.draw_line(a, b, GREEN, LINE)
			if deg != 0:
				c.draw_line(b, turn * Vector2(side * 66.0, y + (10.0 if deg > 0 else -10.0)), GREEN, LINE)
				_txt(turn * Vector2(side * 82.0, y), str(absi(deg)), 24)


## A scale that moves past its box: `small` and `big` between two marks, `px` for one of its units.
func _scale(side: float, now: float, small: float, big: float, px: float, words: String) -> void:
	var x := 256.0 + side * TAPE_X
	for k in range(ceili((now - TAPE_H / px) / small), floori((now + TAPE_H / px) / small) + 1):
		var at := k * small
		if at < 0.0: continue
		var y := 214.0 - (at - now) * px
		var major := is_zero_approx(fposmod(at + 0.01, big) - 0.01)
		_sheet.draw_line(Vector2(x, y), Vector2(x + side * (13.0 if major else 7.0), y), GREEN, 3.0)
		if major and absf(y - 214.0) > 28.0:
			var n := int(at / (10.0 if big == 50.0 else 100.0))
			_txt(Vector2(x + side * 36.0, y), words % n if big == 50.0 else "%02d,%d" % [n / 10, n % 10], 25)


## Ten degrees between the numbers, the heading in a box under the scale.
func _headings(y: float, hdg: float) -> void:
	for k in range(-3, 4):
		var mark := roundf(hdg / 5.0) * 5.0 + k * 5.0
		var x := 256.0 + (mark - hdg) * 6.2
		if absf(x - 256.0) > TAPE: continue
		var big := is_zero_approx(fposmod(mark, 10.0))
		_sheet.draw_line(Vector2(x, y), Vector2(x, y + (11.0 if big else 6.0)), GREEN, 3.0)
		if big and absf(x - 256.0) > 43.0: _txt(Vector2(x, y + 24.0), "%02d" % (int(fposmod(mark, 360.0)) / 10), 25)
	_sheet.draw_line(Vector2(256, y - 4), Vector2(256, y - 15), GREEN, 3.0)
	_box(Vector2(256, y + 26), "%03d" % (roundi(hdg) % 360), 27, Vector2(27, 14))


## The bank under it all: marks at 0, 10, 20, 30 and 45 degrees and a pointer.
func _roll() -> void:
	var o := Vector2(256, 318)
	for a: int in [-45, -30, -20, -10, 0, 10, 20, 30, 45]:
		var d := Vector2.from_angle(deg_to_rad(90.0 - a))
		_sheet.draw_line(o + d * 92.0, o + d * (106.0 if a % 30 == 0 or absi(a) == 45 else 100.0), GREEN, 3.0)
	var p := Vector2.from_angle(deg_to_rad(90.0 + clampf(heli.fm.bank_deg(), -48.0, 48.0)))
	var tip := o + p * 90.0
	var foot := o + p * 78.0
	var w := p.orthogonal() * 6.0
	_sheet.draw_polyline(PackedVector2Array([tip, foot + w, foot - w, tip]), GREEN, 3.0)


func _box(at: Vector2, t: String, fs := 46, half := BOX) -> void:
	_txt(at, t, fs)
	_sheet.draw_rect(Rect2(at - half, half * 2.0), GREEN, false, 4.0 if half == BOX else 3.0)


## The ring with its dot lies where the shells strike, the cross at the end of the fall line where the next bomb
## would. Too far below for the glass the line is dashed: dive steeper until the cross comes up.
func _paint_aim(fp: Vector2) -> void:
	var c := _sheet
	var w := heli.weapons
	var own := bool(_modes.get("scales_move", false)) or bool(_modes.get("eagle", false)) or bool(_modes.get("fulcrum", false)) or bool(_modes.get("tornado", false)) or bool(_modes.get("fencer", false)) or bool(_modes.get("fitter", false)) or bool(_modes.get("fishbed", false)) or bool(_modes.get("flogger", false))
	if not own: _txt(Vector2(256 - SIDE, 300), "%s %d" % [{"bomb": "BOMB", "agm65": "MAV"}.get(w.current(), w.title()), w.left()], 30)
	var at := w.target_spot()
	if at != Vector2.INF:
		# the seeker's target: a box, held at the glass's edge while it is outside, a diamond in it once locked
		var p := _spot(at.x, at.y).clamp(Vector2(EDGE + 24, 130), Vector2(PX - EDGE - 24, 390))
		if _modes.get("flogger", false): p = p.clamp(Vector2(EDGE + 38, 130), Vector2(PX - EDGE - 38, 272))     # the sight's block hides the glass's foot
		c.draw_rect(Rect2(p - Vector2(22, 22), Vector2(44, 44)), GREEN, false, LINE)
		if w.locked():
			c.draw_polyline(PackedVector2Array([p + Vector2(-22, 0), p + Vector2(0, -22), p + Vector2(22, 0), p + Vector2(0, 22), p + Vector2(-22, 0)]), GREEN, LINE)
		if w.in_zone() and Time.get_ticks_msec() % 400 < 260:        # close enough: a mark under it blinks
			c.draw_polyline(PackedVector2Array([p + Vector2(-12, 40), p + Vector2(0, 28), p + Vector2(12, 40)]), GREEN, LINE)
		if not own: _txt(Vector2(256, 372), "%.1f KM" % (w.distance() / 1000.0), 30)
	if gun_spot != Vector2.INF and not _modes.get("fishbed", false) and not _modes.get("flogger", false):            # these have their own mark there
		var p := _spot(gun_spot.x, gun_spot.y)
		var foe := w.gun_box()
		if absf(p.x - 256.0) < 256.0 - EDGE and p.y > EDGE:
			c.draw_arc(p, 26.0, 0, TAU, 40, GREEN, LINE)
			c.draw_circle(p, 5.0, GREEN)
			if foe != Vector3.INF:        # how far he is still, unwinding as you close
				c.draw_arc(p, 20.0, -PI * 0.5, -PI * 0.5 + TAU * foe.z, 32, GREEN, 5.0)
		if foe != Vector3.INF:            # a box round the aircraft the gun is laid on: it is small and painted to be missed
			var q := _spot(foe.x, foe.y).clamp(Vector2(EDGE + 18, 130), Vector2(PX - EDGE - 18, 390))
			c.draw_rect(Rect2(q - Vector2(16, 16), Vector2(32, 32)), GREEN, false, LINE)
	if bomb_spot == Vector2.INF:
		return
	var b := _spot(bomb_spot.x, bomb_spot.y)
	var from := fp + (b - fp).normalized() * 10.0
	b.x = clampf(b.x, EDGE, PX - EDGE)
	if b.y > 410.0:
		b = from.lerp(b, clampf((410.0 - from.y) / maxf(b.y - from.y, 1.0), 0.0, 1.0))
		c.draw_dashed_line(from, b, GREEN, LINE, 14.0)
	else:
		c.draw_line(from, b, GREEN, LINE)
		for d: Vector2 in [Vector2(12, 12), Vector2(-12, 12)]:
			c.draw_line(b - d, b + d, GREEN, LINE)
	if not own: _txt(Vector2(256 + SIDE, 300), "%d S" % roundi(heli.bombs.falls_for), 34)
