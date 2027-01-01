class_name MiG23Hud
## What the MiG-23M's sight (АСП-23Д) puts on its glass. The aircraft has no radar scope: the radar's picture stands here,
## drawn by the same lamp as the aiming marks. While it searches: a frame with the distance up its left side and the angle
## off the nose along its foot, a short dash for every aircraft, with a dot over or under it for one that flies higher or
## lower. Once the missile has its target the frame makes way for the ring that closes as it comes nearer. An artificial
## horizon lies behind all of it. No words and no numbers, as in the real one; the target's box is drawn by GlassHud.

const G := GlassHud.GREEN
const LINE := 4.0
const FRAME := Rect2(-125, -62, 250, 186)    # round the middle, above the block's edge
const WIDE := [20.0, 28.0, 42.0]      # the gun mark's half width for the target's size on the БАЗА knob
const PITCH := 5.0                    # px for a degree


static func paint(c: CanvasItem, middle: Vector2, aim: Vector2, m: Dictionary) -> void:
	var o := middle + Vector2(0, (float(m["drop"]) - 0.5) * 120.0)
	var net := Color(G, 0.35 + 0.65 * float(m["net"]))
	if m["level"]: _horizon(c, middle, float(m["pitch"]), float(m["bank"]))
	if float(m["net"]) > 0.03:                                   # the fixed cross
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]:
			c.draw_line(o + d * 9.0, o + d * 34.0, net, 3.0)
		c.draw_circle(o, 3.5, net)
	if m["gun"]:
		if m["aims"]: _gun(c, aim if aim != Vector2.INF and absf(aim.x - 256.0) < 170.0 and aim.y > 90.0 and aim.y < 440.0 else o, m)
	elif m["locked"]: _ring(c, o, m)
	elif m["radar"]: _radar(c, Rect2(middle + FRAME.position, FRAME.size), m)


## The horizon goes the way the real one does; short ticks at its ends point to the ground.
static func _horizon(c: CanvasItem, middle: Vector2, pitch: float, bank: float) -> void:
	var at := middle + Vector2(0, clampf(pitch * PITCH, -80.0, 130.0))
	var turn := Transform2D(deg_to_rad(-bank), at)
	for s: float in [-1.0, 1.0]:
		c.draw_line(turn * Vector2(s * 62, 0), turn * Vector2(s * 124, 0), Color(G, 0.8), 3.0)
		c.draw_line(turn * Vector2(s * 124, 0), turn * Vector2(s * 124, 10), Color(G, 0.8), 3.0)


static func _radar(c: CanvasItem, frame: Rect2, m: Dictionary) -> void:
	var low := frame.end.y
	c.draw_line(Vector2(frame.position.x, frame.position.y), Vector2(frame.position.x, low), G, 3.0)
	c.draw_line(Vector2(frame.position.x, low), Vector2(frame.end.x, low), G, 3.0)
	for k in 7:                                                  # 10 km, or 5, from tick to tick
		var y := low - frame.size.y * k / 6.0
		c.draw_line(Vector2(frame.position.x, y), Vector2(frame.position.x + (16.0 if k % 3 == 0 else 9.0), y), G, 3.0)
	for k in 7:
		var x := frame.position.x + frame.size.x * k / 6.0
		c.draw_line(Vector2(x, low), Vector2(x, low - (16.0 if k == 3 else 9.0)), G, 3.0)
	# the beam's place runs along the foot
	var at := Vector2(frame.get_center().x + float(m["beam"]) * frame.size.x * 0.5, low + 10.0)
	c.draw_line(at, at + Vector2(0, 10), G, LINE)
	for b: Array in m["blips"]:                                  # [across -1..1, far 0..1, higher, fresh 0..1]
		var p := Vector2(frame.get_center().x + float(b[0]) * frame.size.x * 0.5, low - frame.size.y * float(b[1]))
		var col := Color(G, 0.35 + 0.65 * float(b[3]))
		c.draw_line(p - Vector2(13, 0), p + Vector2(13, 0), col, 6.0)
		if absf(float(b[2])) > 500.0: c.draw_circle(p + Vector2(0, -11.0 * signf(float(b[2]))), 3.5, col)


## The ring of the missile: whole at its greatest reach, closing to nothing. A bar across it stands where it gets too near.
static func _ring(c: CanvasItem, o: Vector2, m: Dictionary) -> void:
	var share := clampf(float(m["km"]) / maxf(float(m["reach"]), 0.1), 0.0, 1.0)
	c.draw_arc(o, 62.0, -PI * 0.5, -PI * 0.5 + TAU * share, 48, G, LINE)
	for a: float in [0.0, clampf(float(m["near"]) / maxf(float(m["reach"]), 0.1), 0.0, 1.0)]:
		var d := Vector2.from_angle(-PI * 0.5 + TAU * a)
		c.draw_line(o + d * 54.0, o + d * 72.0, G, LINE)


## The gyro's mark: a dot in a ring of eight diamonds as wide as the target's wings.
static func _gun(c: CanvasItem, at: Vector2, m: Dictionary) -> void:
	var wide: float = WIDE[int(m["base"])]
	var km: float = m["km"]
	if km > 0.0: wide = clampf(wide * 1.1 / maxf(km, 0.3), 14.0, 74.0)
	for k in 8:
		var d := Vector2.from_angle(k * TAU / 8.0 + TAU / 16.0)
		var p := at + d * (wide + 7.0)
		c.draw_colored_polygon(PackedVector2Array([p - d * 8.0, p + d.orthogonal() * 4.5, p + d * 8.0, p - d.orthogonal() * 4.5]), G)
	c.draw_circle(at, 4.5, G)
