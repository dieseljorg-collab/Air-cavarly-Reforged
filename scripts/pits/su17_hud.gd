class_name Su17Hud
## What the Su-17M4R's sight (АСП-17) puts on its glass: no numbers, only a fixed cross with ticks and two slanting
## arms below, broken arcs round it, and the moving mark whose ring closes round a target as it comes nearer. The
## moving mark itself (ring and dot, the target's box) is drawn by GlassHud, as on every jet.

const G := GlassHud.GREEN
const LINE := 4.0
const FAR := 2400.0                   # metres for the whole ring


static func paint(c: CanvasItem, middle: Vector2, aim: Vector2, spot: Vector2, heli: Helicopter, m: Dictionary) -> void:
	var o := middle + Vector2(0, (float(m["drop"]) - 0.5) * 120.0)
	o.x += (float(m["side"]) - 0.5) * 60.0
	if m["cross"] or m["test"]:
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]:
			c.draw_line(o + d * 8.0, o + d * 46.0, G, LINE)
			for k in [2, 3]: c.draw_line(o + d * 14.0 * k - d.orthogonal() * 6.0, o + d * 14.0 * k + d.orthogonal() * 6.0, G, 3.0)
		c.draw_circle(o, 3.5, G)
		for s: float in [-1.0, 1.0]:                          # the slanting arms: wings of a target far below
			c.draw_line(o + Vector2(s * 42, 42), o + Vector2(s * 88, 88), G, LINE)
			for k in [56, 72]: c.draw_line(o + Vector2(s * (k - 5), k + 5), o + Vector2(s * (k + 5), k - 5), G, 3.0)
		for k in 12: c.draw_arc(o, 104.0, deg_to_rad(k * 30 + 6), deg_to_rad(k * 30 + 24), 6, G, 3.0)
		for k in range(1, 4): c.draw_line(o + Vector2(-9, 104 + 18 * k), o + Vector2(9, 104 + 18 * k), G, 3.0)
	if m["test"]:                                             # КОНТРОЛЬ: the moving mark stands beside the cross
		c.draw_arc(o + Vector2(60, -34), 26.0, 0, TAU, 40, G, 5.0)
		c.draw_circle(o + Vector2(60, -34), 5.0, G)
		return
	if aim == Vector2.INF or not m["aims"]: return
	# round the moving mark: how far it is, a ring that closes from FAR to nothing, and the target's wings
	if absf(aim.x - 256.0) > 190.0 or aim.y < 70.0: return
	var down := sin(deg_to_rad(-spot.y - heli.fm.pitch_deg()))
	var share := clampf(heli.fm.radar_alt_ft() / 3.281 / maxf(down, 0.01) / FAR, 0.0, 1.0)
	c.draw_arc(aim, 40.0, -PI * 0.5, -PI * 0.5 + TAU * share, 40, G, 3.0)
	for s: float in [-1.0, 1.0]: c.draw_line(aim + Vector2(s * 40, 0), aim + Vector2(s * (48 + 8 * int(m["base"])), 0), G, LINE)
