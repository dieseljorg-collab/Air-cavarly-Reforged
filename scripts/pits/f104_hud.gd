class_name F104Hud
## What the F-104G's optical sight puts on its glass: a red ring with a dot, nothing else. Uncaged, in NORM, it lies
## where shells or the next bomb would strike, and on the target the Sidewinders look at; the ring is as wide as a
## target of the chosen wing span at that distance. Caged, or in MAN, it stands still at the depression set by hand.

const INK := GlassHud.GREEN               # only how bright it is: the glass makes it red
const USUAL := 33.0                       # pixels: 25 mils
const EDGE := 168.0                       # the ring stays on the glass
const LOW := 405.0
## The outermost places of the ring, for the test: it must lie on the glass whole.
const CORNERS: Array[Vector2] = [Vector2(EDGE - USUAL, 110), Vector2(EDGE, 110 - USUAL), Vector2(512 - EDGE + USUAL, 110), Vector2(512 - EDGE, 110 - USUAL),
	Vector2(EDGE - USUAL, LOW), Vector2(EDGE, LOW + USUAL), Vector2(512 - EDGE + USUAL, LOW), Vector2(512 - EDGE, LOW + USUAL)]


static func paint(c: CanvasItem, hud: GlassHud, m: Dictionary) -> void:
	var at := hud._spot(0.0, -float(m["drop"]))
	var r := USUAL
	var far := false                          # where it belongs is not on the glass
	if m["test"]:
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]: c.draw_line(at + d * 6.0, at + d * 52.0, INK, 3.0)
	elif m["moves"]:
		var w := hud.heli.weapons
		var spot := Vector2.INF
		match w.current():
			"gun": spot = hud.gun_spot
			"bomb": spot = hud.bomb_spot
			"aim9":
				spot = w.target_spot()
				if w.distance() > 0.0: r = clampf(rad_to_deg(atan(float(m["span"]) * 0.5 / w.distance())) / GlassHud.FOV * GlassHud.PX, 15.0, 60.0)
		if spot != Vector2.INF:
			var to := hud._spot(spot.x, spot.y)
			at = to.clamp(Vector2(EDGE, 110.0), Vector2(GlassHud.PX - EDGE, LOW))
			far = at.distance_to(to) > 1.0
	at.y = minf(at.y, LOW)
	if far:
		for k in 12: c.draw_arc(at, r, k * TAU / 12.0, (k + 0.45) * TAU / 12.0, 5, INK, 4.0)
	else: c.draw_arc(at, r, 0, TAU, 48, INK, 5.0)
	c.draw_circle(at, 4.5, INK)
