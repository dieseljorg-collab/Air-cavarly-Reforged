class_name PitScreens
extends SubViewport
## The pictures on a full cockpit's displays, all on one small sheet that is drawn again a few
## times a second while you look at it.

const PX := 512
const EVERY := 0.2

var sheet: Control
var _t := 0.0


func setup(painter: Control) -> void:
	var wide: Vector2i = painter.call("sheet_size")
	size = wide
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	sheet = painter
	sheet.size = Vector2(wide)
	add_child(sheet)


## The glass over them.
func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return m


func refresh(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = EVERY
	sheet.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Lettering, lines and the map, shared by the cockpits' painters.
class Painter:
	extends Control
	var heli: Helicopter
	var font: Font

	func _init() -> void:
		font = MenuCanvas.ui_font()

	## The radars the warning receiver hears, on a scope of radius `r` round `c`, our nose up. A diamond:
	## it follows us (blinking: its guns are laid). `only_deadly`: not the ones that just search.
	## Returns how many it shows.
	func radars(c: Vector2, r: float, fs: int, col: Color, only_deadly := false) -> int:
		var n := 0
		for ct: Dictionary in heli.radar.contacts():
			var level := int(ct["level"])
			if only_deadly and level == RadarDefence.Level.SEARCH: continue
			n += 1
			var p := c + RadarDefence.on_scope(heli.fm.pos, heli.fm.basis, ct["pos"]) * r
			centre(p + Vector2(0, fs * 0.36), ct["tag"], fs, col)
			if level == RadarDefence.Level.TRACK or (level == RadarDefence.Level.LOCK and Time.get_ticks_msec() % 800 < 500):
				var d := fs * 0.85
				draw_polyline(PackedVector2Array([p + Vector2(0, -d), p + Vector2(d, 0), p + Vector2(0, d), p + Vector2(-d, 0), p + Vector2(0, -d)]), col, 2.0)
		return n

	## The sheet's size, for a cockpit that needs more than the usual one.
	static func sheet_size() -> Vector2i:
		return Vector2i(PX, PX)

	func put(at: Vector2, s: String, fs: int, col: Color) -> void:
		draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func centre(at: Vector2, s: String, fs: int, col: Color) -> void:
		draw_string(font, at - Vector2(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	## Heading-up map with roads, villages, landing zones and the base.
	func map(r: Rect2, km: float, dim: float, steer_to: Vector3) -> void:
		var fm := heli.fm
		var own := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.68)
		var s := (own.y - r.position.y) / (km * 1000.0)
		var hdg := deg_to_rad(fm.heading_deg())
		var me := Vector2(fm.pos.x, fm.pos.z)
		draw_rect(r, Color(0.05, 0.09, 0.06) * dim)
		var clip := r.grow(-2.0)
		var to_px := func(p: Vector2) -> Vector2: return own + (p - me).rotated(-hdg) * s
		for road: Array in MapLayout.ROADS:
			for k in range(1, road.size()):
				var a: Vector2 = to_px.call(road[k - 1])
				var b: Vector2 = to_px.call(road[k])
				var hit := clip_line(a, b, clip)
				if hit.size() == 2: draw_line(hit[0], hit[1], Color(0.75, 0.62, 0.38) * dim, 1.5)
		var enemy := {}
		for st in MapLayout.SITES: enemy[st["name"]] = true
		for v in MapLayout.VILLAGES:
			var p: Vector2 = to_px.call(v["center"])
			if clip.has_point(p):
				var col := (Color(1.0, 0.35, 0.3) if enemy.has(v["name"]) else Color(0.8, 0.85, 0.8)) * dim
				draw_arc(p, 4.0, 0, TAU, 12, col, 1.5)
				put(p + Vector2(6, 4), String(v["name"]).to_upper(), 10, col)
		for lz in MapLayout.LANDING_ZONES:
			var p: Vector2 = to_px.call(lz["center"])
			if clip.has_point(p): draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.65, 0.2) * dim, false, 1.5)
		var fob: Vector2 = to_px.call(MapLayout.FOB)
		if clip.has_point(fob):
			draw_rect(Rect2(fob - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.75, 1.0) * dim)
			put(fob + Vector2(7, 4), "FOB", 11, Color(0.5, 0.85, 1.0) * dim)
		var goal: Vector2 = to_px.call(Vector2(steer_to.x, steer_to.z))
		var leg := clip_line(own, goal, clip)
		if leg.size() == 2: draw_line(leg[0], leg[1], Color(1.0, 0.4, 1.0) * dim, 1.5)
		var w := Color(1, 1, 1) * dim
		draw_line(own + Vector2(0, -9), own + Vector2(0, 7), w, 2.0)
		draw_line(own + Vector2(-7, -2), own + Vector2(7, -2), w, 2.0)
		put(r.position + Vector2(5, 14), "%s KM" % String.num(km, 2).trim_suffix("0").trim_suffix(".0"), 12, Color(0.8, 0.95, 1.0) * dim)
		centre(Vector2(own.x, r.position.y + 14), "%03d" % (roundi(fm.heading_deg()) % 360), 14, w)

	## The part of a line inside a rectangle: two points, or none.
	static func clip_line(a: Vector2, b: Vector2, r: Rect2) -> PackedVector2Array:
		var d := b - a
		var t0 := 0.0
		var t1 := 1.0
		for e: Array in [[-d.x, a.x - r.position.x], [d.x, r.end.x - a.x], [-d.y, a.y - r.position.y], [d.y, r.end.y - a.y]]:
			var p: float = e[0]
			var q: float = e[1]
			if absf(p) < 1e-6:
				if q < 0.0: return PackedVector2Array()
			elif p < 0.0: t0 = maxf(t0, q / p)
			else: t1 = minf(t1, q / p)
		return PackedVector2Array() if t0 > t1 else PackedVector2Array([a + d * t0, a + d * t1])
