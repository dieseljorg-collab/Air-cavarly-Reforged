class_name MiG21Hud
## What the MiG-21SM's sight (АСП-ПФ) puts on its glass: no numbers. A fixed net, which is a cross with ticks and a
## ring, and the moving mark of eight diamonds round a dot that closes round the target as it comes nearer. The
## target's box is drawn by GlassHud, as on every jet.

const G := GlassHud.GREEN
const WIDE := [20.0, 28.0, 42.0]      # the ring's half width for the target's size on the БАЗА knob


static func paint(c: CanvasItem, middle: Vector2, aim: Vector2, m: Dictionary) -> void:
	var o := middle + Vector2(0, (float(m["drop"]) - 0.5) * 120.0)
	var net := Color(G, 0.35 + 0.65 * float(m["net"]))
	if float(m["net"]) > 0.03:
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]:
			c.draw_line(o + d * 10.0, o + d * (112.0 if d.y > 0.0 else 84.0), net, 3.0)
			for k in [28, 56, 84]: c.draw_line(o + d * k - d.orthogonal() * 7.0, o + d * k + d.orthogonal() * 7.0, net, 3.0)
		c.draw_circle(o, 3.5, net)
		for k in 8: c.draw_arc(o, 96.0, deg_to_rad(k * 45 + 8), deg_to_rad(k * 45 + 37), 8, net, 3.0)
	# the gyro's mark: where the shells go, or beside the cross while nothing is aimed
	if not m["aims"]: return
	var at := aim if aim != Vector2.INF and absf(aim.x - 256.0) < 170.0 and aim.y > 90.0 and aim.y < 440.0 else o
	var wide: float = WIDE[int(m["base"])]
	var km: float = m["km"]
	if km > 0.0: wide = clampf(wide * 1.1 / maxf(km, 0.3), 14.0, 74.0)
	for k in 8:
		var d := Vector2.from_angle(k * TAU / 8.0 + TAU / 16.0)
		var p := at + d * (wide + 7.0)
		c.draw_colored_polygon(PackedVector2Array([p - d * 8.0, p + d.orthogonal() * 4.5, p + d * 8.0, p - d.orthogonal() * 4.5]), G)
	c.draw_circle(at, 4.5, G)
