class_name AtgmSight
extends Control
## The anti-tank missile sight (the Mi-24A gunner's Raduga-F, the Gazelle's APX-397): a zoomed
## picture down the missile sight line, top centre of the screen. It opens by itself while a
## missile is flying (and a moment after it hits), or with the SIGHT button. Keep the cross on
## the target until the missile arrives: HeliMissiles steers every guided missile onto it.
##
## Renders the same world through a SubViewport, so it costs a second (small) view only while shown.

const ZOOM_FOV := 6.0           # deg, about 9x against the cockpit view
const LINGER := 2.0             # s the picture stays up after the last missile is gone
const NEAR := 8.0               # m: starts ahead of the aircraft's own nose

var heli: Node3D
var controls: TouchControls
## (pos) -> ground height, for the range readout.
var ground_height: Callable

var _box: SubViewportContainer
var _view: SubViewport
var _cam: Camera3D
var _overlay: Control
var _linger := 0.0
var _font: Font
var _range := -1.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_box = SubViewportContainer.new()
	_box.stretch = true
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_view = SubViewport.new()
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_box.add_child(_view)
	_cam = Camera3D.new()
	_cam.fov = ZOOM_FOV
	_cam.near = NEAR
	_cam.far = 9000.0
	_view.add_child(_cam)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_box.add_child(_overlay)
	_box.visible = false


func _missiles() -> HeliMissiles:
	if heli == null or not is_instance_valid(heli):
		return null
	return heli.get("missiles") as HeliMissiles


## True while the picture should be up.
func shown() -> bool:
	return _box.visible


func _process(dt: float) -> void:
	var m := _missiles()
	var flying := m != null and m.in_flight() > 0
	_linger = LINGER if flying else maxf(_linger - dt, 0.0)
	# (the gunner's own sight view, GunnerSight, already looks down the sight line)
	var busy := controls != null and (controls.gunner_mode or controls.sight_mode or controls.menu_open or controls.calib_open)
	var fm = heli.get("fm") if heli else null
	var dead: bool = fm != null and bool(fm.crashed)
	var show := m != null and m.has_missiles() and not busy and not dead and (flying or _linger > 0.0)
	if show != _box.visible:
		_box.visible = show
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	if not show:
		return
	# a 16:10 window across the top middle, clear of the buttons in the corners
	var vs := get_viewport_rect().size
	var w := clampf(vs.x * 0.36, 220.0, 560.0)
	var h := w * 0.62
	_box.position = Vector2((vs.x - w) * 0.5, vs.y * 0.1)
	_box.size = Vector2(w, h)
	_overlay.size = _box.size
	var s := m.sight()
	var o: Vector3 = s[0]
	var dir: Vector3 = s[1]
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD
	_cam.global_transform = Transform3D(Basis.looking_at(dir, up), o)
	_range = _ground_range(o, dir)
	_overlay.queue_redraw()


## Where the sight line meets the ground, metres (-1 = beyond 6 km).
func _ground_range(o: Vector3, dir: Vector3) -> float:
	if not ground_height.is_valid():
		return -1.0
	var d := 20.0
	while d < 6000.0:
		var p := o + dir * d
		if p.y <= float(ground_height.call(p)):
			return d
		d += 10.0 if d < 500.0 else 25.0
	return -1.0


func _draw_overlay() -> void:
	var r := Rect2(Vector2.ZERO, _overlay.size)
	var c := r.get_center()
	var g := Color(0.55, 1.0, 0.45, 0.95)
	var dim := Color(0, 0, 0, 0.55)
	_overlay.draw_rect(r, Color(0.05, 0.08, 0.05), false, 6.0)
	_overlay.draw_rect(r, g, false, 2.0)
	# the reticle: a broken cross with a centre gap and range ticks below
	var gap := 9.0
	var arm := r.size.y * 0.34
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		_overlay.draw_line(c + d * gap, c + d * arm, dim, 4.0)
		_overlay.draw_line(c + d * gap, c + d * arm, g, 1.6)
	for k in 4:
		var y := c.y + gap + 12.0 + k * 12.0
		_overlay.draw_line(Vector2(c.x - 6.0, y), Vector2(c.x + 6.0, y), g, 1.4)
	var m := _missiles()
	var lines := [m.label() + " SIGHT  x9" if m else "SIGHT"]
	lines.append("RNG %4d M" % int(_range) if _range > 0.0 else "RNG ----")
	if m:
		lines.append("READY %d" % m.left)
		var st := m.status()
		if not st.is_empty():
			lines.append(st)
	for i in lines.size():
		_overlay.draw_string(_font, Vector2(8.0, 18.0 + i * 16.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, g)
