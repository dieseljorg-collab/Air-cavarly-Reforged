class_name CampaignMap
extends MenuCanvas
## The campaign map: the map in use from above, every village and outpost in the colour of
## whoever holds it (coalition blue, insurgent red), the counterattack in progress, the FOB and
## (in the game) the aircraft, with the latest news beside it.
## From the main menu: CONTINUE / NEW CAMPAIGN / BACK. In the game: BACK.

signal start_campaign(fresh: bool)
signal closed

const BLUE := Color(0.35, 0.6, 1.0)
const RED := Color(0.95, 0.3, 0.25)
const HALF := 6000.0                 # the map is 12 x 12 km round the FOB

var state: CampaignState
var in_game := false
var aircraft_at := Vector3.INF
var _confirm_new := false
var _t := 0.0


func open(s: CampaignState) -> void:
	state = s
	_confirm_new = false
	visible = true


func _process(dt: float) -> void:
	_t += dt
	super(dt)


func _map_rect() -> Rect2:
	var side := minf(size.y * 0.92, size.x * 0.58)
	return Rect2(size.x - side - size.x * 0.03, (size.y - side) * 0.5, side, side)


func _to_map(p: Vector2) -> Vector2:
	var r := _map_rect()
	return r.position + (p + Vector2(HALF, HALF)) / (HALF * 2.0) * r.size


func _layout() -> void:
	var mr := _map_rect()
	var x0 := size.x * 0.03
	var w := mr.position.x - x0 - size.x * 0.03
	var h := clampf(size.y * 0.085, 48.0, 64.0)
	var y := size.y - h - size.y * 0.04
	if in_game:
		buttons.append(["back", "BACK", Rect2(x0, y, minf(w, 240.0), h), true])
		return
	var bw := (w - 16.0) / 2.0
	buttons.append(["back", "BACK", Rect2(x0, y, bw, h), false])
	buttons.append(["new", "TAP AGAIN: RESET" if _confirm_new else "NEW CAMPAIGN", Rect2(x0 + bw + 16.0, y, bw, h), false])
	buttons.append(["go", "CONTINUE" if state and state.clock > 0.0 else "START", Rect2(x0, y - h - 14.0, w, h), true])


func _on_pressed(id: String) -> void:
	match id:
		"back":
			visible = false
			closed.emit()
		"go":
			start_campaign.emit(false)
		"new":
			if _confirm_new or state == null or state.clock <= 0.0:
				start_campaign.emit(true)
			else:
				_confirm_new = true


func _paint() -> void:
	if state == null:
		return
	var mr := _map_rect()
	draw_rect(mr, Color(0.16, 0.15, 0.11, 0.95))
	# 1 km grid
	for k in range(-6, 7):
		var a := _to_map(Vector2(k * 1000.0, -HALF))
		var b := _to_map(Vector2(k * 1000.0, HALF))
		draw_line(a, b, Color(1, 1, 1, 0.06), 1.0)
		a = _to_map(Vector2(-HALF, k * 1000.0))
		b = _to_map(Vector2(HALF, k * 1000.0))
		draw_line(a, b, Color(1, 1, 1, 0.06), 1.0)
	if MapLayout.desert():
		_paint_sea(mr)
	# roads
	for road in MapLayout.ROADS:
		var pts: Array = road["points"] if road is Dictionary else road
		for i in pts.size() - 1:
			draw_line(_to_map(pts[i]), _to_map(pts[i + 1]), Color(0.75, 0.68, 0.5, 0.35), 2.0)
	draw_rect(mr, Color(1, 1, 1, 0.4), false, 2.0)
	text(mr.position + Vector2(10, 26), "N", 22, DIM)
	# the safe zone and the FOB
	var fob := _to_map(MapLayout.FOB)
	var rpx := MapLayout.SAFE_RADIUS / (HALF * 2.0) * mr.size.x
	draw_arc(fob, rpx, 0, TAU, 48, Color(BLUE, 0.35), 1.5)
	draw_rect(Rect2(fob - Vector2(7, 7), Vector2(14, 14)), BLUE)
	text(fob + Vector2(10, 5), "FOB", 16, BLUE)
	# the counterattack
	var a: Dictionary = state.attack
	if not a.is_empty() and state.centres.has(a["target"]):
		var to := _to_map(state.centres[a["target"]])
		var from_name: String = a.get("from", "")
		var from := to + Vector2(0, -60) if from_name == "" else _to_map(state.centres[from_name])
		var pulse := 0.55 + 0.45 * sin(_t * 5.0)
		_arrow(from, to, Color(RED, pulse))
		draw_arc(to, 20.0 + 4.0 * pulse, 0, TAU, 32, Color(RED, pulse), 3.0)
	# positions
	for name in state.order:
		var p := _to_map(state.centres[name])
		var coa := state.owner(name) == "coa"
		var c := BLUE if coa else RED
		var outpost := _kind(name) == "outpost"
		if outpost:
			var tri := PackedVector2Array([p + Vector2(0, -10), p + Vector2(9, 7), p + Vector2(-9, 7)])
			draw_colored_polygon(tri, c)
		else:
			draw_circle(p, 9.0, c)
		draw_arc(p, 9.5, 0, TAU, 20, Color(0, 0, 0, 0.6), 1.5)
		var n := state.garrison(name) if coa else state.fighters(name)
		text_outlined(p + Vector2(12, -2), name, 16, INK, 4)
		text_outlined(p + Vector2(12, 15), ("%d held" if coa else "%d fighters") % n, 13, Color(c, 0.95), 4)
	# the aircraft
	if in_game and aircraft_at != Vector3.INF:
		var ap := _to_map(Vector2(aircraft_at.x, aircraft_at.z))
		draw_circle(ap, 6.0, AMBER)
		draw_arc(ap, 10.0 + 3.0 * sin(_t * 4.0), 0, TAU, 20, AMBER, 1.5)

	# the panel on the left
	var x0 := size.x * 0.03
	var w := mr.position.x - x0 - size.x * 0.03
	var y := size.y * 0.1
	text(Vector2(x0, y), "CAMPAIGN: " + MapLayout.title().to_upper(), 30, AMBER)
	y += 40.0
	text(Vector2(x0, y), "Held %d of %d positions" % [state.held(), state.total()], 22, BLUE if state.held() > 0 else INK)
	y += 28.0
	text(Vector2(x0, y), "Time in the field %s" % _hours(state.clock), 18, DIM)
	y += 26.0
	if not a.is_empty():
		var eta: float = a.get("eta", 0.0)
		var s := ("Counterattack on %s in %s" % [a["target"], MenuCanvas.clock(eta)]) if eta > 0.0 \
			else "%s is under attack!" % a["target"]
		text(Vector2(x0, y), s, 20, RED)
		y += 28.0
	if state.won:
		text(Vector2(x0, y), MapLayout.title().to_upper() + " IS SECURE", 22, GOOD)
		y += 28.0
	y += 10.0
	var bottom := (buttons[buttons.size() - 1][2] as Rect2).position.y - 12.0 if not buttons.is_empty() else size.y * 0.8
	for i in range(state.news.size() - 1, -1, -1):
		var item: Array = state.news[i]
		var y2 := paragraph(Vector2(x0, y), "%s  %s" % [_hours(item[0]), item[1]], w, 17, INK if i == state.news.size() - 1 else DIM)
		if y2 > bottom - 20.0:
			break
		y = y2 + 6.0
	if not in_game:
		text(Vector2(x0, bottom - 4.0), "Take positions by raising the coalition flag. The enemy strikes back.", 15, DIM)


## Kuwait Bay and the Gulf, in strips.
func _paint_sea(mr: Rect2) -> void:
	var n := 60
	var step := HALF * 2.0 / n
	for j in n:
		var z := -HALF + (j + 0.5) * step
		for i in range(n / 2, n):
			var x := -HALF + (i + 0.5) * step
			if GulfLayout.sea(x, z) > 0.0:
				draw_rect(Rect2(_to_map(Vector2(x, z) - Vector2(step, step) * 0.5), mr.size / n + Vector2.ONE), Color(0.12, 0.25, 0.31))


func _arrow(from: Vector2, to: Vector2, c: Color) -> void:
	var d := (to - from)
	if d.length() < 1.0:
		return
	var u := d.normalized()
	var tip := to - u * 14.0
	draw_line(from, tip, c, 4.0)
	var side := Vector2(-u.y, u.x)
	draw_colored_polygon(PackedVector2Array([tip + u * 12.0, tip - side * 8.0, tip + side * 8.0]), c)


static func _kind(name: String) -> String:
	for s in MapLayout.SITES:
		if s["name"] == name:
			return s["kind"]
	return "village"


static func _hours(seconds: float) -> String:
	var m := int(seconds) / 60
	return "%d:%02d" % [m / 60, m % 60]
