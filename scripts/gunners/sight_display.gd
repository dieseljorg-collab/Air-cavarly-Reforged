class_name SightDisplay
extends Node3D
## The gunner's sight picture on his own cockpit screen, as in the real aircraft: the Apache's
## TEDAC, the Viper's gunner MFD, the Mi-35M's sight monitor. The sight camera (GunnerSight, on
## the nose turret) renders into a SubViewport with its symbology drawn on top, and that picture
## is the texture of a quad laid over the screen in the cockpit model. You sit in the gunner's
## seat and look at it; DISPLAY moves your eye up to the screen so it fills the view.
##
## The Apache's fire control radar boxes the enemy vehicles and aircraft it can see; NEXT swings
## the sight onto the next one.
##
## Renders only while the gunner station is in use: the sight is active, or the player works the gun
## beside this screen (then the sight looks along the gun, see Helicopter._sight_pilot).

## Render layer of things only the sight camera sees (the laser dot).
const SIGHT_ONLY_LAYER := 1 << 18
## Render layer of the map's place-name labels: the pilot sees them, the sight camera doesn't.
const MAP_LABEL_LAYER := 1 << 17
const PIXELS_PER_METRE := 2400.0     # screen resolution: a 0.20 m screen gets 480 px across
const RADAR_RANGE := 8000.0
const RADAR_SCAN := 1.0              # seconds per sweep
const RADAR_GROUND_ARC := deg_to_rad(60.0)   # ground targets: within this either side of the nose

var heli: Helicopter
var sight: GunnerSight
var radar := false
## The radar is switched on (menu FCR RADAR).
var radar_on := true
var center := Vector3.ZERO           # model frame
var normal := Vector3.BACK
var up := Vector3.UP
var screen_size := Vector2(0.2, 0.17)
var eye := Vector3.ZERO              # the gunner's eye in his seat, model frame
var monochrome := false              # the Gazelle's television: grey picture, round reticle
var sensor := "SIGHT"                # its name on the screen: TADS, TSS, OPS-24
## True: your view is up close to the screen (DISPLAY button).
var zoomed := false
## Radar contacts this sweep: [{"pos": Vector3, "air": bool, "node": Object}]
var contacts: Array = []
## Where to get the contacts from (Battlefield.radar_contacts): func(from, range) -> Array.
var contact_source: Callable
var selected := -1                   # index in contacts the sight was last sent to (NEXT)
var flash := 0.0                     # "MISSILE AWAY" blink, set by SightControls

var viewport: SubViewport
var camera: Camera3D
var screen: MeshInstance3D
var _overlay: Symbology
var _env: Environment
var _scan := 0.0


func setup(h: Helicopter, d: Dictionary) -> void:
	heli = h
	sight = h.sight
	center = d["center"]
	normal = (d["normal"] as Vector3).normalized()
	up = (d["up"] as Vector3).normalized()
	screen_size = d["size"]
	eye = d["eye"]
	sensor = d.get("sensor", "SIGHT")
	monochrome = d.get("monochrome", false)
	radar = h.def.sight_radar
	name = "SightDisplay"

	viewport = SubViewport.new()
	viewport.size = Vector2i(int(screen_size.x * PIXELS_PER_METRE), int(screen_size.y * PIXELS_PER_METRE))
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 0
	add_child(viewport)
	camera = Camera3D.new()
	camera.far = 9000.0
	camera.near = 0.6
	camera.cull_mask = (camera.cull_mask | SIGHT_ONLY_LAYER) & ~DoorGunner.BODY_HIDDEN_LAYER & ~MAP_LABEL_LAYER
	viewport.add_child(camera)
	camera.current = true
	_overlay = Symbology.new()
	_overlay.display = self
	viewport.add_child(_overlay)

	# the picture on the screen in the cockpit, a hair proud of the model's own screen
	screen = MeshInstance3D.new()
	screen.name = "SightScreen"
	var q := QuadMesh.new()
	q.size = screen_size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = viewport.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	q.material = mat
	screen.mesh = q
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var right := up.cross(normal).normalized()
	screen.transform = Transform3D(Basis(right, normal.cross(right), normal), center + normal * 0.003)
	screen.visible = false
	h.model.add_child(screen)


func _exit_tree() -> void:
	if is_instance_valid(screen):
		screen.queue_free()


## The gunner station's on or off: the screen shows the sight only while it is in use.
func set_active(on: bool) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	screen.visible = on
	if not on:
		zoomed = false
		contacts.clear()
		selected = -1


## Where your eye is at the gunner station, t = 0 in the seat looking ahead and down at the
## screen, t = 1 right in front of the screen (it fills FILL of the view's height at `fov_deg`,
## a little left of the middle, clear of the weapon buttons on the right). `aspect` is the
## view's width over its height. World frame.
const FILL := 0.78
const ZOOM_CENTER_X := 0.45          # where the screen's middle sits across the view

func view_pose(t: float, fov_deg: float, aspect: float) -> Transform3D:
	var m := heli.model.global_transform
	var seat_eye := m * eye
	var c := m * center
	var n := (m.basis * normal).normalized()
	var u := (m.basis * up).normalized()
	var fwd := (-m.basis.z).normalized()
	var to_screen := (c - seat_eye).normalized()
	var look := to_screen.slerp(fwd, 0.4).normalized()
	var seat := Transform3D(Basis.looking_at(look, m.basis.y.normalized()), seat_eye)
	var half := tan(deg_to_rad(fov_deg) * 0.5)
	var dist := screen_size.y * 0.5 / half / FILL
	var right := u.cross(n).normalized()
	var shift := (0.5 - ZOOM_CENTER_X) * 2.0 * aspect * half * dist
	var close := Transform3D(Basis.looking_at(-n, u), c + n * dist + right * shift)
	t = smoothstep(0.0, 1.0, t)
	var q := seat.basis.get_rotation_quaternion().slerp(close.basis.get_rotation_quaternion(), t)
	return Transform3D(Basis(q), seat.origin.lerp(close.origin, t))


## The view from the sight's camera, the haze cut as on the old full-screen sight.
func _process(dt: float) -> void:
	if sight == null or not screen.visible:
		return
	flash = maxf(flash - dt, 0.0)
	camera.global_transform = sight.eye_transform()
	camera.fov = sight.fov()
	var w := get_viewport().world_3d if get_viewport() else null
	if w and w.environment:
		_env = SightDisplay.sight_environment(w.environment, _env)
		if sight.flir:
			# thermal, white hot: grey, harder contrast, and it sees as well at night
			# (the cold sky dark, the ground mid grey, the haze gone)
			_env.adjustment_saturation = 0.0
			_env.adjustment_contrast = 1.35
			_env.adjustment_brightness = 0.8
			_env.tonemap_exposure = maxf(w.environment.tonemap_exposure, 0.8)
			_env.ambient_light_energy = maxf(w.environment.ambient_light_energy, 0.6)
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = Color(0.08, 0.08, 0.08)
			_env.fog_enabled = false
		else:
			if monochrome:
				_env.adjustment_saturation = 0.0
			_env.adjustment_brightness = 1.0
			_env.background_mode = w.environment.background_mode
			_env.background_color = w.environment.background_color
		camera.environment = _env
	if radar and not radar_on:
		contacts.clear()
		selected = -1
	elif radar:
		_scan -= dt
		if _scan <= 0.0:
			_scan = RADAR_SCAN
			_sweep()
	_overlay.queue_redraw()


## One radar sweep: enemy vehicles ahead and aircraft all round within range that the hills
## don't hide.
func _sweep() -> void:
	var was: Object = contacts[selected]["node"] if selected >= 0 and selected < contacts.size() else null
	contacts.clear()
	selected = -1
	if not contact_source.is_valid():
		return
	var from := heli.global_transform * sight.eye
	var h := sight.heli_heading()
	for c in contact_source.call(from, RADAR_RANGE):
		var p: Vector3 = c["pos"]
		var rel := wrapf(atan2(-(p.x - from.x), -(p.z - from.z)) - h, -PI, PI)
		if not c["air"] and absf(rel) > RADAR_GROUND_ARC:
			continue
		if not _clear_line(from, p + Vector3(0, 1.5, 0)):
			continue
		if c["node"] == was:
			selected = contacts.size()
		contacts.append(c)


## True when no hill stands between a and b (the ground sampled every 100 m).
func _clear_line(a: Vector3, b: Vector3) -> bool:
	var dist := a.distance_to(b)
	var n := int(dist / 100.0)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if p.y < float(sight.ground_height.call(p)):
			return false
	return true


## Swing the sight onto the next radar contact, left to right across the nose. Returns false
## when there are none.
func next_target() -> bool:
	if contacts.is_empty():
		return false
	var from := heli.global_transform * sight.eye
	var h := sight.heli_heading()
	var order := range(contacts.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return _bearing(contacts[a]["pos"], from, h) > _bearing(contacts[b]["pos"], from, h))
	var at := order.find(selected)
	selected = order[(at + 1) % order.size()]
	sight.look_at_point(contacts[selected]["pos"] + Vector3(0, 1.0, 0))
	return true


func _bearing(p: Vector3, from: Vector3, h: float) -> float:
	return wrapf(atan2(-(p.x - from.x), -(p.z - from.z)) - h, -PI, PI)


## The sight camera's world: the sky and light (weather included), a tenth of the fog (a dust
## storm still hides things) and a little more contrast. Reuses `env` when given.
static func sight_environment(src: Environment, env: Environment) -> Environment:
	if env == null:
		env = src.duplicate() as Environment
	env.sky = src.sky
	env.fog_enabled = src.fog_enabled
	env.fog_light_color = src.fog_light_color
	env.fog_density = src.fog_density * 0.1
	env.fog_height = src.fog_height
	env.fog_height_density = src.fog_height_density * 0.1
	env.fog_aerial_perspective = 0.0
	env.ambient_light_energy = src.ambient_light_energy
	env.ambient_light_source = src.ambient_light_source
	env.ambient_light_color = src.ambient_light_color
	env.tonemap_exposure = src.tonemap_exposure     # night: the sight's low-light camera
	env.glow_enabled = src.glow_enabled
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.15
	env.adjustment_saturation = 1.1
	return env


## The symbology on the screen: crosshair, laser range, zoom, weapons, radar boxes.
class Symbology:
	extends Control

	var display: SightDisplay
	var _font: Font = ThemeDB.fallback_font

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Laid out like the Apache's TADS video page: heading tape along the top, sight and field
	## of view top left, the field-of-regard box (where the sight looks off the nose) low in
	## the middle, range bottom left (L = laser), weapons bottom right, FCR target icons on the
	## picture with the next to shoot (NTS) boxed.
	func _draw() -> void:
		var d := display
		var s := d.sight
		var h := d.heli
		var sz := Vector2(d.viewport.size)
		var c := sz * 0.5
		var u := sz.y / 400.0                 # 1 at 400 px tall
		var g := Color(0.75, 1.0, 0.7, 0.95) if not s.flir else Color(1, 1, 1, 0.95)
		var amber := Color(1.0, 0.75, 0.3)
		var dark := Color(0, 0, 0, 0.55)
		var fs := int(16 * u)
		var lw := 2.0 * u

		# FCR targets: tracked vehicles a box with a gun, aircraft a bow tie; the NTS boxed
		if d.monochrome:
			_viviane(d, s, h, sz, c, u)
			return
		if d.radar:
			for i in d.contacts.size():
				var p: Vector3 = d.contacts[i]["pos"] + Vector3(0, 1.0, 0)
				var nts := i == d.selected
				var col := amber if not nts else Color(1, 0.95, 0.5)
				var air: bool = d.contacts[i]["air"]
				if d.camera.is_position_behind(p):
					continue
				var sp := d.camera.unproject_position(p)
				var b := 7.0 * u
				if Rect2(Vector2.ZERO, sz).grow(-2.0 * b).has_point(sp):
					if air:
						var bow := PackedVector2Array([sp + Vector2(-b, -b), sp + Vector2(b, b), sp + Vector2(b, -b), sp + Vector2(-b, b), sp + Vector2(-b, -b)])
						draw_polyline(bow, dark, lw * 2.0)
						draw_polyline(bow, col, lw)
					else:
						draw_rect(Rect2(sp - Vector2(b, b * 0.6), Vector2(b * 2.0, b * 1.2)), dark, false, lw * 2.0)
						draw_rect(Rect2(sp - Vector2(b, b * 0.6), Vector2(b * 2.0, b * 1.2)), col, false, lw)
						draw_line(sp, sp + Vector2(b * 1.6, -b * 0.9), col, lw)
					if nts:
						var nb := b * 2.0
						draw_rect(Rect2(sp - Vector2(nb, nb), Vector2(nb, nb) * 2.0), col, false, lw)
				else:
					var dir := (sp - c).normalized()
					var e := c + dir * minf(absf((c.x - 14 * u) / dir.x) if absf(dir.x) > 1e-3 else 1e9,
						absf((c.y - 14 * u) / dir.y) if absf(dir.y) > 1e-3 else 1e9)
					var side := Vector2(-dir.y, dir.x) * 6.0 * u
					draw_colored_polygon(PackedVector2Array([e + dir * 8.0 * u, e - dir * 4.0 * u + side, e - dir * 4.0 * u - side]), col)

		# LOS reticle: four arms with a gap, a box when the laser is on a vehicle
		var gap := 9.0 * u
		var arm := sz.y * 0.11
		for v: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + v * gap, c + v * (gap + arm), dark, lw * 2.0)
			draw_line(c + v * gap, c + v * (gap + arm), g, lw)
		if s.on_vehicle:
			var bb := 20.0 * u
			draw_rect(Rect2(c - Vector2(bb, bb), Vector2(bb, bb) * 2.0), Color(1.0, 0.35, 0.25, 0.95), false, lw)

		# heading tape: ticks every 5 degrees across the field of view, numbers every 30
		var hdg := rad_to_deg(-s.yaw)
		var span := 60.0
		var ty := 20.0 * u
		var px_per_deg := sz.x * 0.6 / span
		var first := int(floor((hdg - span * 0.5) / 5.0)) * 5
		for k in range(first, int(hdg + span * 0.5) + 5, 5):
			var x := c.x + (k - hdg) * px_per_deg
			if absf(x - c.x) > sz.x * 0.3:
				continue
			var big := k % 30 == 0
			draw_line(Vector2(x, ty), Vector2(x, ty + (9.0 if big else 5.0) * u), g, lw * 0.8)
			if big:
				_center(Vector2(x, ty + 24 * u), str(int(fposmod(k, 360.0)) / 10).pad_zeros(2), int(fs * 0.8), g)
		draw_colored_polygon(PackedVector2Array([Vector2(c.x, ty + 11 * u), Vector2(c.x - 5 * u, ty + 18 * u), Vector2(c.x + 5 * u, ty + 18 * u)]), g)
		# the heading the aircraft flies: a caret on the tape
		var nose := rad_to_deg(-s.heli_heading())
		var nx := c.x + wrapf(nose - hdg, -180.0, 180.0) * px_per_deg
		if absf(nx - c.x) <= sz.x * 0.3:
			draw_rect(Rect2(nx - 3 * u, ty - 6 * u, 6 * u, 5 * u), g, true)

		# top left: the sight, picture and field of view
		_text(Vector2(14 * u, 58 * u), d.sensor, fs, g)
		_text(Vector2(14 * u, 78 * u), ("FLIR " if s.flir else "TV ") + str(s.zoom_names[s.zoom]), fs, g)
		if d.radar:
			_text(Vector2(14 * u, 98 * u), "FCR %d" % d.contacts.size(), fs, amber)
			if d.selected >= 0:
				_text(Vector2(14 * u, 118 * u), "NTS", fs, amber)

		# field of regard: the box is everything the turret can reach, the cross where it looks
		var rel := wrapf(s.yaw - s.heli_heading(), -PI, PI)
		var fr := Rect2(c.x - 34 * u, sz.y - 70 * u, 68 * u, 30 * u)
		draw_rect(fr, g, false, lw * 0.7)
		var fx := fr.position.x + fr.size.x * (0.5 - rel / (GunnerSight.MAX_REL_YAW * 2.0))
		var fy := fr.position.y + fr.size.y * (GunnerSight.MAX_PITCH - s.pitch) / (GunnerSight.MAX_PITCH - GunnerSight.MIN_PITCH)
		var nose_y := fr.position.y + fr.size.y * GunnerSight.MAX_PITCH / (GunnerSight.MAX_PITCH - GunnerSight.MIN_PITCH)
		draw_line(Vector2(fr.position.x + fr.size.x * 0.5, fr.position.y), Vector2(fr.position.x + fr.size.x * 0.5, fr.end.y), Color(g, 0.4), 1.0 * u)
		draw_line(Vector2(fr.position.x, nose_y), Vector2(fr.end.x, nose_y), Color(g, 0.4), 1.0 * u)
		draw_line(Vector2(fx - 5 * u, fy), Vector2(fx + 5 * u, fy), g, lw)
		draw_line(Vector2(fx, fy - 5 * u), Vector2(fx, fy + 5 * u), g, lw)

		# bottom left: range (L laser), what the laser is on
		var by := sz.y - 16 * u
		var rng := "L%04d" % int(s.range_m) if s.point != Vector3.INF else "L----"
		_text(Vector2(14 * u, by), rng, int(fs * 1.2), g)
		if s.on_vehicle:
			_text(Vector2(14 * u, by - 24 * u), "TRACK" if s.tracking() else "VEH", fs, Color(1.0, 0.5, 0.4))
		# bottom right: weapons
		var ms := h.missiles
		_right(Vector2(sz.x - 14 * u, by - 22 * u), "MSL %d" % ms.left, fs, amber if ms.left == 0 else g)
		if h.sight_gun:
			var ng := h.sight_gun
			var gt := "GUN %d" % ng.ammo
			var gc := g if h.sight_gun_on_target else amber
			if ng.ammo <= 0:
				gc = Color(1.0, 0.45, 0.35)
			elif not h.sight_gun_in_arc:
				gt = "GUN LIMITS"
			_right(Vector2(sz.x - 14 * u, by), gt, fs, gc)
		if d.flash > 0.0 and fmod(d.flash, 0.5) > 0.2:
			_center(Vector2(c.x, c.y + arm + 30 * u), "MISSILE AWAY", fs, Color(1, 0.9, 0.5))

	## The Gazelle's television (DCS SA 342M video): a round reticle with a long cross, range and
	## bearing off the nose at its top, missiles left, a lozenge where the sight looks.
	func _viviane(d: SightDisplay, s: GunnerSight, h: Helicopter, sz: Vector2, c: Vector2, u: float) -> void:
		var w := Color(0.95, 0.95, 0.95, 0.95)
		var lw := maxf(2.0 * u, 1.0)
		var r := sz.y * 0.44
		draw_arc(c, r, 0.0, TAU, 72, w, lw)
		for v: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + v * 4.0 * u, c + v * r, w, lw)
			var side := Vector2(-v.y, v.x) * 8.0 * u
			draw_line(c + v * r * 0.2 - side, c + v * r * 0.2 + side, w, lw)
		var tip := c + Vector2(0, r * 0.5)
		draw_line(tip, tip + Vector2(-5, -12) * u, w, lw)
		draw_line(tip, tip + Vector2(5, -12) * u, w, lw)
		var fs := int(17 * u)
		var rel := rad_to_deg(wrapf(s.yaw - s.heli_heading(), -PI, PI))
		_center(c + Vector2(0, -r * 0.60), "D---" if s.point == Vector3.INF else "D%03d" % int(s.range_m / 10.0), fs, w)
		_center(c + Vector2(0, -r * 0.60 + 19.0 * u), "%03d" % int(fposmod(-rel, 360.0)), fs, w)
		var ms := h.missiles
		_center(c + Vector2(-r * 0.62, r * 0.55), str(ms.left), fs, w)
		_text(Vector2(12, 24) * u, ("TH " if s.flir else "TV ") + str(s.zoom_names[s.zoom]), int(14 * u), w)
		var loz := c + Vector2(r * 0.5 - rel / rad_to_deg(GunnerSight.MAX_REL_YAW) * r * 0.25, r * 0.58)
		draw_colored_polygon(PackedVector2Array([loz + Vector2(-7, 1) * u, loz + Vector2(2, -7) * u, loz + Vector2(7, -1) * u, loz + Vector2(-2, 7) * u]), w)
		if s.on_vehicle:
			var b := 20.0 * u
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				draw_line(c + k * b, c + k * b - Vector2(k.x * 8.0 * u, 0), w, lw)
				draw_line(c + k * b, c + k * b - Vector2(0, k.y * 8.0 * u), w, lw)
		if d.flash > 0.0 and fmod(d.flash, 0.5) > 0.2:
			_center(c + Vector2(0, r * 0.82), "HOT", fs, w)

	func _text(at: Vector2, t: String, fs: int, col: Color) -> void:
		draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.7))
		draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _right(at: Vector2, t: String, fs: int, col: Color) -> void:
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(Vector2(at.x - w, at.y), t, fs, col)

	func _center(at: Vector2, t: String, fs: int, col: Color) -> void:
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(Vector2(at.x - w * 0.5, at.y), t, fs, col)
