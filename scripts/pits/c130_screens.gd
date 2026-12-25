class_name C130Screens
extends PitScreens.Painter
## The Hercules' radar scope on the hood: a green picture of the ground ahead, the aeroplane in the middle and
## its nose up. The beam goes round once in five seconds and leaves towns, roads and airfields behind it, bright
## at first and fading until it comes again.

const TURN_S := 5.0
const R := 124.0
const GREEN := Color(0.35, 1.0, 0.45)

var s: C130Systems
var _hdg := 0.0


static func sheet_size() -> Vector2i:
	return Vector2i(256, 256)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 256, 256), Color(0.004, 0.010, 0.006))
	if s == null or heli == null or not s.radar_on():
		return
	var mid := Vector2(128, 128)
	var km := s.radar_km()
	_hdg = deg_to_rad(heli.fm.heading_deg())
	var beam := fposmod(s.t / TURN_S, 1.0) * TAU
	for k in 4:                               # the picture's afterglow behind the beam
		draw_line(mid, mid + Vector2.from_angle(beam - PI * 0.5 - k * 0.05) * R, GREEN * Color(1, 1, 1, 0.75 - 0.18 * k), 2.0)
	for k in [1, 2]:
		draw_arc(mid, R * k * 0.5 - (2.0 if k == 2 else 0.0), 0, TAU, 40, GREEN * Color(1, 1, 1, 0.28), 1.0)
	draw_line(mid, mid + Vector2(0, -R), GREEN * Color(1, 1, 1, 0.35), 1.0)
	var pos := heli.fm.pos
	var me := Vector2(pos.x, pos.z)
	var scale_px := R / (km * 1000.0)
	for road: Array in MapLayout.ROADS:
		for k in range(1, road.size()):
			var a := _px(road[k - 1], me, scale_px)
			var b := _px(road[k], me, scale_px)
			if a.length() < R and b.length() < R:
				draw_line(mid + a, mid + b, _glow(a, beam, 0.45), 1.0)
	for v in MapLayout.VILLAGES:
		var p := _px(v["center"], me, scale_px)
		if p.length() < R - 6.0:
			var g := _glow(p, beam, 1.0)
			for k in 7:                       # houses: a handful of hard echoes
				draw_circle(mid + p + Vector2.from_angle(k * 2.4) * (1.2 + k * 0.55), 1.7, g)
	var base := _px(MapLayout.FOB, me, scale_px)
	if base.length() < R - 6.0:
		draw_rect(Rect2(mid + base - Vector2(5, 5), Vector2(10, 10)), _glow(base, beam, 1.0), false, 2.0)
	for lz in MapLayout.LANDING_ZONES:
		var p := _px(lz["center"], me, scale_px)
		if p.length() < R - 6.0:
			draw_arc(mid + p, 5.0, 0, TAU, 12, _glow(p, beam, 0.9), 1.5)
	if s.nav_up():                            # a cross on the place picked on the navigation computer
		var goal := s.goal()
		var p := _px(Vector2(goal.x, goal.z), me, scale_px).limit_length(R - 7.0)
		for d: Vector2 in [Vector2(6, 0), Vector2(0, 6)]:
			draw_line(mid + p - d, mid + p + d, GREEN, 1.5)
	centre(Vector2(128, 250), "%d KM" % roundi(km), 12, GREEN * Color(1, 1, 1, 0.8))


func _px(at: Vector2, me: Vector2, scale_px: float) -> Vector2:
	return (at - me).rotated(-_hdg) * scale_px


## How bright an echo still is, by how long ago the beam passed it.
func _glow(p: Vector2, beam: float, full: float) -> Color:
	var ago := fposmod(beam - (p.angle() + PI * 0.5), TAU) / TAU
	return GREEN * Color(1, 1, 1, full * lerpf(1.0, 0.30, ago))
