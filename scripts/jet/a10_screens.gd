class_name A10Screens
extends Node
## The A-10's four displays: head-up display, radar warning scope, TV monitor (the Maverick's own
## picture) and the inertial navigation window. Each is a small picture redrawn only a few times
## a second. The head-up display is drawn at infinity: it stays on the horizon when you move.

const HUD_PX := 640
const HUD_FOV := 20.0                     # degrees across the whole HUD picture
const GREEN := Color(0.35, 1.0, 0.45)

var s: A10Systems
var pit: A10Cockpit
## Where the eye is in the cockpit's own frame. The picture hangs on the aircraft, so it is looked up from here.
var eye := Vector3.INF
var hud_view: SubViewport
var tv_view: SubViewport
var tv_cam: Camera3D
var _views := {}                          # name -> [viewport, canvas, seconds between pictures, time left]
var _mats := {}
var _tilt := 0.0                          # degrees from level to the middle of the HUD glass
var _font: Font


## A canvas that asks its owner to draw it.
class Sheet extends Node2D:
	var paint: Callable
	func _draw() -> void:
		paint.call(self)


func setup(systems: A10Systems, cockpit: A10Cockpit) -> void:
	s = systems
	if pit: return
	pit = cockpit
	_font = MenuCanvas.ui_font()
	var c: Array = pit.hud["c"]
	_tilt = rad_to_deg(atan2(c[1] - pit.eye.y, pit.eye.z - c[2]))
	pit.mesh("hud").visible = false


func build_tubes() -> void:
	_view("rwr", Vector2i(256, 256), 0.12, _paint_rwr)
	_view("ins", Vector2i(320, 248), 0.3, _paint_ins)
	tv_view = SubViewport.new()
	tv_view.size = Vector2i(224, 208)
	tv_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tv_view.msaa_3d = Viewport.MSAA_DISABLED
	tv_view.positional_shadow_atlas_size = 0
	add_child(tv_view)
	tv_cam = Camera3D.new()
	tv_cam.fov = 5.0
	tv_cam.near = 1.0
	tv_cam.far = 9000.0
	tv_view.add_child(tv_cam)
	_views["tvm"] = [tv_view, null, 0.14, 0.05]
	for n: String in ["rwr", "ins", "tvm"]:
		pit.mesh("scr_" + n).material_override = _tube(n)


## The head-up display, on its own because it is the most unusual of them.
func build_hud() -> void:
	_view("hud", Vector2i(HUD_PX, HUD_PX), 0.05, _paint_hud)
	hud_view = _views["hud"][0]
	pit.mesh("hud").material_override = _hud_glass()
	pit.mesh("hud").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit.mesh("hud").visible = true


func _view(id: String, size: Vector2i, every: float, paint: Callable) -> void:
	var v := SubViewport.new()
	v.size = size
	v.disable_3d = true
	v.transparent_bg = false
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(v)
	var sheet := Sheet.new()
	sheet.paint = paint
	v.add_child(sheet)
	_views[id] = [v, sheet, every, 0.0]


## The combiner: clear glass that adds the symbols, looked up by the direction you look through it.
func _hud_glass() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled;
uniform sampler2D pic : source_color, filter_linear, repeat_disable;
uniform float tilt;
uniform float half_fov;
uniform vec3 eye;                  // handed over: far from the middle of a map it is too coarse in world numbers
varying vec3 ray;
void vertex() { ray = VERTEX - eye; }
void fragment() {
	float x = atan(ray.x, -ray.z);
	float y = atan(ray.y, length(ray.xz)) - tilt;
	vec2 q = vec2(0.5 + x / (2.0 * half_fov), 0.5 - y / (2.0 * half_fov));
	float g = 0.0;
	if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) g = texture(pic, q).g;
	float rim = smoothstep(0.47, 0.5, max(abs(UV.x - 0.5), abs(UV.y - 0.5)));
	ALBEDO = vec3(0.30, 1.0, 0.36) * g * 1.5 + vec3(0.10, 0.16, 0.13) * (0.10 + 0.5 * rim);
	ALPHA = 1.0;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tilt", deg_to_rad(_tilt))
	m.set_shader_parameter("half_fov", deg_to_rad(HUD_FOV * 0.5))
	m.set_shader_parameter("pic", _views["hud"][0].get_texture())
	_mats["hud"] = m
	return m


func _tube(id: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D pic : source_color, filter_linear, repeat_disable;
uniform float power = 0.0;
uniform bool grey = false;
uniform bool cross_hair = false;
uniform bool bars = false;
uniform float contrast = 1.0;
void fragment() {
	vec3 c = texture(pic, UV).rgb;
	if (grey) {
		float g = dot(c, vec3(0.3, 0.6, 0.1));
		if (bars) g = floor(UV.x * 8.0) / 7.0;
		g = clamp((smoothstep(0.12, 0.9, g) - 0.5) * contrast + 0.5, 0.0, 1.0) * (0.86 + 0.14 * sin(UV.y * 700.0));
		vec2 d = abs(UV - 0.5);
		if (cross_hair && min(d.x, d.y) < 0.004 && max(d.x, d.y) > 0.05) g = 1.0 - step(0.5, g);
		c = vec3(0.80, 1.0, 0.86) * g;
	}
	ALBEDO = vec3(0.012, 0.018, 0.015);
	EMISSION = c * power;
	ROUGHNESS = 0.12;
	SPECULAR = 0.35;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("pic", _views[id][0].get_texture())
	m.set_shader_parameter("grey", id == "tvm")
	_mats[id] = m
	return m


## Redraw what is due. One picture a frame at most, so the cost is spread out.
func step(dt: float) -> void:
	if _mats.has("hud"): _mats["hud"].set_shader_parameter("eye", eye if eye != Vector3.INF else pit.eye)
	if not _mats.has("tvm"): return
	_mats["rwr"].set_shader_parameter("power", (0.3 + 1.3 * s.knob("rwr_int")) if s.rwr > 0.0 else 0.0)
	_mats["ins"].set_shader_parameter("power", 0.15 + 1.5 * s.knob("ins_brt") if s.at("ins_mode") > 0 and s.ac_ess else 0.0)
	var tv := tv_live()
	var bars: bool = s.val.get("tv_bars", 0.0) > 0.5 and s.ac
	_mats["tvm"].set_shader_parameter("power", (1.0 if tv or bars else (0.05 if s.eo > 3.0 else 0.0)) * s.val.get("tv_bright", 1.0))
	_mats["tvm"].set_shader_parameter("contrast", s.val.get("tv_contrast", 1.0))
	_mats["tvm"].set_shader_parameter("bars", bars)
	_mats["tvm"].set_shader_parameter("cross_hair", tv and not bars)
	var due: Array = []                       # the one that has waited longest for its turn
	for id: String in _views:
		var v: Array = _views[id]
		v[3] -= dt
		if v[3] <= 0.0 and (id != "tvm" or tv) and (due.is_empty() or v[3] / v[2] < due[3] / due[2]):
			due = v
	if not due.is_empty():
		due[3] = due[2]
		if due[1]: due[1].queue_redraw()
		due[0].render_target_update_mode = SubViewport.UPDATE_ONCE


## A Maverick shows its picture when it is warmed up and its station is picked.
func tv_live() -> bool:
	if s.eo < A10Systems.SETTLE["eo"]: return false
	for n: int in [3, 9]:
		if s.selected.has(n) and s.has_store(n): return true
	return false


func _txt(c: CanvasItem, at: Vector2, t: String, fs: int, col := GREEN, middle := true) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	c.draw_string(_font, at + Vector2(-w * 0.5 if middle else 0.0, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


# --- head-up display ---------------------------------------------------------------------------------------
## Where a direction (degrees right, degrees up from level flight) falls on the HUD picture.
func _spot(right: float, up: float) -> Vector2:
	var k := HUD_PX / HUD_FOV
	return Vector2(HUD_PX * 0.5 + right * k, HUD_PX * 0.5 - (up - _tilt) * k)


func _paint_hud(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0, 0, HUD_PX, HUD_PX), Color.BLACK)
	if s.hud_t < A10Systems.SETTLE["hud"] or not s.ac:
		return
	var mode := s.at("hud_mode")
	var bright := s.knob("hud_inten") * (0.45 if s.at("hud_disp") == 2 else 1.0)
	var g := Color(0, clampf(bright, 0.0, 1.0), 0)
	var wide := 3.0
	var gun := _spot(0.0, s.gun_line)
	if mode == 6:                             # standby reticle: rings only, own brightness
		var h := Color(0, s.knob("hud_test"), 0)
		var p := _spot(0.0, s.gun_line - s.knob("hud_depr") * 7.0)
		c.draw_arc(p, 25.0, 0, TAU, 40, h, wide)
		c.draw_arc(p, 50.0, 0, TAU, 60, h, wide)
		c.draw_circle(p, 3.5, h)
		return
	if mode == 1:                             # test pattern
		for k in range(-4, 5):
			c.draw_line(_spot(k * 1.6, _tilt - 6.0), _spot(k * 1.6, _tilt + 6.0), g, 2.0)
			c.draw_line(_spot(-6.4, _tilt + k * 1.5), _spot(6.4, _tilt + k * 1.5), g, 2.0)
		_txt(c, _spot(0, _tilt + 0.7), "TEST  8888", 40, g)
		return
	# pitch lines, turned with the wings
	var level := s.pitch
	for deg in range(-90, 95, 5):
		var up := float(deg) - level
		if s.path == Vector2.INF:
			if up - _tilt > 5.6 or up - _tilt < -3.6: continue
		elif absf(up - _tilt) > 5.6: continue
		var turn := Transform2D(deg_to_rad(-s.roll), _spot(0, 0))
		var y := (_spot(0, up) - _spot(0, 0)).y
		var half := 150.0 if deg == 0 else 92.0 if s.path == Vector2.INF else 72.0
		for side: float in [-1.0, 1.0]:
			c.draw_line(turn * Vector2(side * 42.0, y), turn * Vector2(side * half, y), g, wide)
			if deg != 0:
				c.draw_line(turn * Vector2(side * half, y), turn * Vector2(side * half, y + (12.0 if deg > 0 else -12.0)), g, wide)
				_txt(c, turn * Vector2(side * (half + 18.0), y), str(absi(deg)), 24, g)
	# gun cross
	c.draw_line(gun - Vector2(13, 0), gun + Vector2(13, 0), g, wide)
	c.draw_line(gun - Vector2(0, 13), gun + Vector2(0, 13), g, wide)
	# flight path marker: on the horizon while parked
	var fp := _spot(0.0, -level)
	if s.path != Vector2.INF:
		fp = _spot(clampf(s.path.x, -4.5, 4.5), clampf(s.path.y, _tilt - 5.0, _tilt + 5.5))
	c.draw_arc(fp, 11.0, 0, TAU, 24, g, wide)
	for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
		c.draw_line(fp + d * 11.0, fp + d * 26.0, g, wide)
	# speed left, altitude right
	var mid := _tilt + 0.9
	_txt(c, _spot(-3.9, mid), str(roundi(s.ias)), 38, g)
	var alt := s.alt_ft
	if s.at("hud_disp") == 6:                 # height over the ground instead
		_txt(c, _spot(3.9, mid), "%d R" % roundi(maxf(0.0, s.agl if s.path != Vector2.INF else alt - s.field_elev)), 38, g)
	else:
		_txt(c, _spot(3.9, mid), str(roundi(alt / 10.0) * 10), 38, g)
	if s.at("hud_disp") == 5:                 # altitude tape
		for k in range(-3, 4):
			var y := mid + k * 0.9
			c.draw_line(_spot(6.0, y), _spot(6.3 + (0.25 if k % 2 == 0 else 0.0), y), g, 2.0)
	if s.at("hud_disp") == 1:
		_txt(c, _spot(-3.9, mid - 1.1), "GS %d" % roundi(s.ias), 26, g)
	# heading tape at the bottom
	var hdg: float = s.val.get("hsi_card", 0.0)
	var base := _tilt - 4.9
	for k in range(-15, 16, 5):
		var mark := roundf(hdg / 5.0) * 5.0 + k
		var x := (mark - hdg) * 0.21
		if absf(x) > 3.0: continue
		var ten := int(mark) % 10 == 0
		c.draw_line(_spot(x, base), _spot(x, base - (0.42 if ten else 0.25)), g, wide)
		if ten: _txt(c, _spot(x, base + 0.5), "%02d" % (int(fposmod(mark, 360.0)) / 10), 25, g)
	c.draw_colored_polygon(PackedVector2Array([_spot(0, base - 0.45), _spot(-0.17, base - 0.8), _spot(0.17, base - 0.8)]), g)
	# steering and mode
	var miles: float = s.val.get("dme", 0.0) / 10.0
	if miles > 0.0:
		var off := wrapf(s.val.get("hsi_brg", 0.0), -180.0, 180.0)
		var sx := clampf(off * 0.21, -3.2, 3.2)
		c.draw_line(_spot(sx, base - 0.5), _spot(sx, base - 1.0), g, 6.0)
		_txt(c, _spot(3.7, mid - 1.9), "%.1f %s" % ([miles * 1.852, "KM"] if s.at("hud_disp") == 4 else [miles, "NM"]), 27, g)
	_txt(c, _spot(-4.2, mid - 1.9), ["", "", "NAV", "CCIP", "CCRP", "EXP", ""][mode], 24, g)
	if s.gun_ready(): _txt(c, _spot(-4.2, mid - 2.7), "GUN %d" % int(s.rounds), 24, g)
	elif s.at("master_arm") == 0: _txt(c, _spot(-3.9, mid - 2.7), "ARM", 28, g)
	if s.tisl >= A10Systems.SETTLE["tisl"]:  # the laser seeker's search box
		var look: Vector2 = [Vector2.ZERO, Vector2(0, -0.6), Vector2(0, -5.0), Vector2(0, -2.6), Vector2(0, -2.6)][s.at("tisl_mode")]
		var half: float = [0.0, 0.5, 0.6, 0.6, 1.6][s.at("tisl_mode")]
		var p := _spot(look.x, look.y - [0.0, 0.4, 0.8][s.at("tisl_rng")])
		var k := half * HUD_PX / HUD_FOV
		c.draw_polyline(PackedVector2Array([p + Vector2(-k, 0), p + Vector2(0, -k), p + Vector2(k, 0), p + Vector2(0, k), p + Vector2(-k, 0)]), g, wide)
	if s.path != Vector2.INF:
		if mode in [3, 4, 5]: _paint_aim(c, g, fp)
		_paint_target(c, g)
	elif mode in [3, 4, 5]:                   # aiming reticle, set down by the DEPR knob
		var aim := _spot(0.0, -0.6 - s.knob("hud_depr") * 7.0)
		c.draw_arc(aim, 40.0, 0, TAU, 48, g, wide)
		c.draw_circle(aim, 3.5, g)
		if mode == 3: c.draw_line(aim - Vector2(0, 40), fp + Vector2(0, 11), g, 2.0)
		if mode == 4:
			c.draw_line(_spot(0, _tilt + 5.0), _spot(0, _tilt - 4.0), g, 2.0)
			c.draw_line(_spot(-0.6, _tilt + 2.5), _spot(0.6, _tilt + 2.5), g, wide)
		if mode == 5: c.draw_arc(aim, 80.0, 0, TAU, 64, g, wide)


## Flying: the ring with its dot lies where the shells strike now, the cross at the end of the fall line where the
## next bomb would. Too far below for the glass, the line runs off it: dive steeper until the cross comes up.
func _paint_aim(c: CanvasItem, g: Color, fp: Vector2) -> void:
	if s.gun_spot != Vector2.INF:
		var p := _spot(s.gun_spot.x, s.gun_spot.y)
		c.draw_arc(p, 30.0, 0, TAU, 40, g, 3.0)
		c.draw_circle(p, 3.5, g)
	if s.bomb_spot == Vector2.INF:
		return
	var b := _spot(s.bomb_spot.x, s.bomb_spot.y)
	var low := _spot(0.0, _tilt - 4.6).y
	var from := fp + (b - fp).normalized() * 11.0
	if b.y > low:
		b = from.lerp(b, clampf((low - from.y) / maxf(b.y - from.y, 1.0), 0.0, 1.0))
		for k in range(0, 10, 2):             # broken: it goes on below
			c.draw_line(from.lerp(b, k / 10.0), from.lerp(b, (k + 1) / 10.0), g, 3.0)
	else:
		c.draw_line(from, b, g, 3.0)
		for d: Vector2 in [Vector2(14, 14), Vector2(-14, 14)]:
			c.draw_line(b - d, b + d, g, 3.5)
	_txt(c, _spot(3.7, _tilt - 1.8), "%d S" % roundi(s.bomb_time), 27, g)


## A box round what the missile's seeker looks at, with a diamond in it once it is locked, and the weapon's name.
func _paint_target(c: CanvasItem, g: Color) -> void:
	if not "target_spot" in s: return
	_txt(c, _spot(-3.7, _tilt - 2.7), s.get("weapon_text"), 24, g)
	var at: Vector2 = s.get("target_spot")
	if at == Vector2.INF: return
	var p := _spot(clampf(at.x, -4.0, 4.0), clampf(at.y, _tilt - 3.8, _tilt + 4.4))
	c.draw_rect(Rect2(p - Vector2(22, 22), Vector2(44, 44)), g, false, 3.0)
	if s.get("target_locked"):
		c.draw_polyline(PackedVector2Array([p + Vector2(-22, 0), p + Vector2(0, -22), p + Vector2(22, 0), p + Vector2(0, 22), p + Vector2(-22, 0)]), g, 3.0)


# --- radar warning scope --------------------------------------------------------------------------------
func _paint_rwr(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0, 0, 256, 256), Color(0.0, 0.02, 0.005))
	var o := Vector2(128, 128)
	if s.rwr < A10Systems.SETTLE["rwr"]:
		if s.rwr > 0.8:
			_txt(c, o + Vector2(0, -20), "SELF TEST", 30)
			_txt(c, o + Vector2(0, 24), "%d" % ceili(A10Systems.SETTLE["rwr"] - s.rwr), 40)
		return
	c.draw_line(o - Vector2(9, 0), o + Vector2(9, 0), GREEN, 2.5)
	c.draw_line(o - Vector2(0, 9), o + Vector2(0, 9), GREEN, 2.5)
	for k in 12:
		var d := Vector2.from_angle(TAU * k / 12.0)
		c.draw_line(o + d * 112.0, o + d * (121.0 if k % 3 else 100.0), GREEN * 0.7, 2.5)
	var pulse := 1.0 if fposmod(s.t, 1.0) < 0.5 else -1.0
	c.draw_line(o + Vector2(-14, 0), o + Vector2(-14, -8.0 * pulse), GREEN, 2.0)
	if s.path != Vector2.INF and not s.held("rwr_test"):
		for r: Array in s.heard:
			if r[2] == RadarDefence.Level.SEARCH and not s.rwr_set.get("search", false): continue
			var at: Vector2 = o + (r[0] as Vector2) * 100.0
			_txt(c, at, r[1], 34)
			if r[2] == RadarDefence.Level.TRACK or r[2] == RadarDefence.Level.LOCK and fposmod(s.t, 0.4) < 0.25:
				c.draw_polyline(PackedVector2Array([at + Vector2(-22, 0), at + Vector2(0, -22), at + Vector2(22, 0), at + Vector2(0, 22), at + Vector2(-22, 0)]), GREEN, 2.5)
		return
	# radars on the air: bearing, how far out on the scope, letter, group
	var seen: Array = [[236.0, 92.0, "A", "own"], [12.0, 84.0, "S", "search"], [341.0, 72.0, "6", "threat"], [349.0, 74.0, "3", "threat"], [62.0, 90.0, "U", "unknown"]]
	if s.held("rwr_test"):
		seen = [[0.0, 40.0, "2", "t"], [60.0, 70.0, "3", "t"], [120.0, 40.0, "6", "t"], [180.0, 70.0, "8", "t"], [240.0, 40.0, "A", "t"], [300.0, 70.0, "S", "t"]]
	elif s.held("rwr_launch"):
		seen = [[341.0, 40.0, "6", "launch"]]
	for r: Array in seen:
		if r[3] == "search" and not s.rwr_set.get("search", false): continue
		if r[3] == "unknown" and not s.rwr_set.get("unknown", false): continue
		if s.rwr_set.get("mode", false) and r[3] in ["search", "own"]: continue
		var b: float = r[0] - s.heading
		if s.rwr_set.get("sep", false) and r[2] == "3": b += 16.0
		if s.held("rwr_test"): b = r[0]
		var far: float = r[1] - (18.0 if s.rwr_set.get("alt", false) and r[3] == "threat" else 0.0)
		var p := o + Vector2(sin(deg_to_rad(b)), -cos(deg_to_rad(b))) * far
		_txt(c, p, r[2], 34)
		if r[2] == "6" and (s.rwr_set.get("handoff", false) or r[3] == "launch"):
			c.draw_polyline(PackedVector2Array([p + Vector2(-22, 0), p + Vector2(0, -22), p + Vector2(22, 0), p + Vector2(0, 22), p + Vector2(-22, 0)]), GREEN, 2.5)
		if r[3] == "launch" and fposmod(s.t, 0.4) < 0.2:
			c.draw_arc(p, 26.0, 0, TAU, 28, GREEN, 3.0)


# --- inertial navigation window ------------------------------------------------------------------------
## Degrees as the computer writes them: N28 56.4
static func _deg_min(x: float, sides: String, digits: int) -> String:
	var m := roundf(absf(x) * 600.0) / 10.0
	return "%s%0*d %04.1f" % [sides[0 if x >= 0.0 else 1], digits, int(m / 60.0), fmod(m, 60.0)]


## Seven lines of the chosen page, and the line you type in.
func ins_lines() -> Array[String]:
	var m := s.at("ins_mode")
	var state: String = ["", "FAST", "NORM", "NAV", "UPDT", "ATTD", "CAL", "TEST"][m]
	var l: Array[String] = ["", "", "", "", "", "", ""]
	if m == 7:
		for k in 7: l[k] = "ABCDEFGHJKLMNPQRSTU" if k % 2 == 0 else "0123456789+-./*0123"
		return l + ["DISPLAY TEST"] as Array[String]
	var status := "ALIGNED, TURN TO NAV" if m in [1, 2] and s.ins_ready() else ("ALIGN %3d SEC" % ceili(s.ins_need - s.ins) if m in [1, 2] else ("ATTITUDE ONLY" if m == 5 else ("MAINTENANCE ONLY" if m == 6 else "")))
	var unit := 1.852 if s.ins_km else 1.0
	var u := "KM" if s.ins_km else "NM"
	match s.at("ins_disp"):
		0:
			l[0] = "POS            %4s" % state
			l[2] = _deg_min(s.here.x, "NS", 2); l[4] = _deg_min(s.here.y, "EW", 3)
			l[5] = "HDG %03d   GS %3d" % [roundi(s.heading), roundi(s.ias)]
		1:
			l[0] = "INS            %4s" % state
			l[2] = "PITCH %+5.1f" % s.pitch; l[3] = "ROLL  %+5.1f" % s.roll
			l[4] = "HDG   %05.1f" % s.heading; l[5] = "WIND  315/08"
		2:
			var p := s.place_at(s.ins_dest)
			l[0] = "DEST %s %12s" % ["0123456789ABCDEF"[s.ins_dest], s.places[s.ins_dest][2]]
			l[2] = _deg_min(p.x, "NS", 2); l[4] = _deg_min(p.y, "EW", 3)
			l[5] = "%03d / %.1f %s" % [roundi(s.places[s.ins_dest][0]), s.places[s.ins_dest][1] * unit, u]
		3:
			var to: Array = s.places[s.ins_str]
			var turn := wrapf(to[0] - s.heading, -180.0, 180.0)
			l[0] = "STR %s %13s" % ["0123456789ABCDEF"[s.ins_str], to[2]]
			l[2] = "BRG %03d" % roundi(to[0]); l[3] = "RNG %.1f %s" % [to[1] * unit, u]
			l[4] = "TURN %s %d" % ["R" if turn >= 0.0 else "L", roundi(absf(turn))]
			l[5] = "TIME --:--" if s.ias < 40.0 else "TIME %02d:%02d" % [int(to[1] / s.ias * 60.0), int(to[1] / s.ias * 3600.0) % 60]
		4:
			l[0] = "MSN            %4s" % state
			l[1] = "*UNITS " + u; l[3] = "MARKS USED %d" % mini(s._marks, 6); l[4] = "MAG VAR E 2.5"
	if s.ins_fault != "": l[6] = s.ins_fault
	elif status != "": l[6] = status
	l.append(("(L)" if s.ins_letters else "") + "[%s]" % s.ins_entry)
	return l


func _paint_ins(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0, 0, 320, 248), Color(0.004, 0.02, 0.008))
	var l := ins_lines()
	for k in l.size():
		var y := 17.0 + k * 30.5
		for q in mini(l[k].length(), 20):         # every character has its own place, as on the real tube
			if l[k][q] != " ": _txt(c, Vector2(16.0 + q * 15.2, y), l[k][q], 23, GREEN)


## Called each frame by the cockpit that flies (FullPit).
func refresh(dt: float) -> void:
	step(dt)
