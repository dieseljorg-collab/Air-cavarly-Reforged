class_name DefenseMap
extends MenuCanvas
## The Defense mode's map, over the paused game: the land between the border and Fulda from above, the roads the
## Soviets can take, the eight positions and what moves. Tap a position to choose it; the buttons beside the map send
## it what there is (DefenseDirector.order).

signal closed

const PICTURE := "res://textures/germany/ground.webp"
const WEST := Vector2(-1500, -21700)          # the corner of the land shown
const SIDE := 24000.0
const BLUE := Color(0.45, 0.72, 1.0)
const RED := Color(1.0, 0.32, 0.25)
const SHORT := {"squad": "8 MEN", "tow": "TOW MISSILES", "stinger": "STINGERS", "gun": "M102 GUN", "vulcan": "VULCAN GUN",
	"ammo": "AMMUNITION", "bradley": "M2 BRADLEY", "leopard": "LEOPARD 2", "marder": "MARDER", "gepard": "GEPARD", "m109": "M109 GUN", "c130": "C-130 DROP", "para": "12 PARATROOPERS", "cobra": "2 COBRAS", "a10": "2 A-10", "f15": "2 F-15",
	"tornado": "2 TORNADOS", "rf4": "RF-4C PHOTOS"}
const ROW := 57.0                    # of the order buttons, with the gap
const ROW_LOW := 50.0                # where there is only room for two of them side by side
const GAP := 7.0

var director: DefenseDirector
var _picture: Texture2D
var _t := 0.0


func _ready() -> void:
	super()
	dim_background = 0.93
	_picture = load(PICTURE)


func _process(dt: float) -> void:
	_t += dt
	super(dt)


func _map_rect() -> Rect2:
	var side := minf(size.y - 40.0, size.x * 0.5)
	return Rect2(size.x - side - 40.0, (size.y - side) * 0.5, side, side)


func _to_map(p: Vector2) -> Vector2:
	var r := _map_rect()
	return r.position + (p - WEST) / SIDE * r.size


func _at(p: Vector3) -> Vector2:
	return _to_map(Vector2(p.x, p.z))


func _left() -> Rect2:
	var x := 40.0
	return Rect2(x, 24.0, _map_rect().position.x - x - 28.0, size.y - 48.0)


func _layout() -> void:
	var l := _left()
	var by := l.end.y - 62.0
	if director.phase in ["prepare", "lull"]:
		buttons.append(["start", "START THE ATTACK NOW", Rect2(l.position.x, by, l.size.x * 0.48, 62.0), false])
	buttons.append(["back", "FLY", Rect2(l.position.x + l.size.x * 0.52, by, l.size.x * 0.48, 62.0), true])
	for p in director.posts:
		buttons.append(["post:%d" % p.index, "", Rect2(_at(p.center) - Vector2(38, 30), Vector2(76, 60)), false, true])
	if director.marked == null:
		return
	var n := _across()
	var row := _row()
	var w := (l.size.x - GAP * (n - 1)) / n
	var y := _orders_top()
	var i := 0
	for id: String in DefensePlan.ORDERS:
		buttons.append(["send:" + id, "", Rect2(l.position.x + (i % n) * (w + GAP), y + i / n * row, w, row - GAP), false, true])
		i += 1


func _orders_top() -> float:
	return _left().end.y - 62.0 - 12.0 - ceili(DefensePlan.ORDERS.size() / float(_across())) * _row()


func _across() -> int:
	return 3 if _left().size.x > 690.0 else 2


func _row() -> float:
	return ROW if _across() == 3 else ROW_LOW


func _on_pressed(id: String) -> void:
	if id == "back":
		closed.emit()
	elif id == "start":
		director.start_now()
		closed.emit()
	elif id.begins_with("post:"):
		director.mark(director.posts[int(id.get_slice(":", 1))])
	elif id.begins_with("send:"):
		director.order(id.get_slice(":", 1), director.marked)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		closed.emit()


func _paint() -> void:
	if size.x < 400.0:           # not laid out yet
		return
	_paint_land()
	var l := _left()
	var wave := director.phase == "wave"
	var title := "ATTACK %d OF %d" % [director.wave + 1, DefensePlan.WAVES.size()] if wave else \
		("ATTACK %d IN" % (director.wave + 2))
	text(l.position + Vector2(0, 34), title, 36, RED if wave else AMBER)
	var c := clock(maxf(director.time_left, 0.0))
	text(l.position + Vector2(l.size.x - font.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x, 34), c, 38)
	var y := l.position.y + 66.0
	var say := ""
	if wave:
		say = director.threat()
		if director.then_road != "":
			say += ". NEXT: " + director._roads_text(director.then_road, director.then_side)
	else:
		var w: Dictionary = DefensePlan.WAVES[mini(director.wave + 1, 2)]
		say = "%s: %s" % [DefensePlan.ROAD_NAMES[director.next_road], w["say"]]
		if director.side_road != "":
			say += ". ALSO THE " + String(DefensePlan.ROAD_NAMES[director.side_road])
	text(Vector2(l.position.x, y), say, fit_size(say, 22, l.size.x), RED)
	y += 28.0
	var how := "Hold the positions. If Soviet tanks reach Fulda, the battle is lost."
	var how_col := DIM
	if not wave:
		var plan := director.attack_plan(mini(director.wave + 1, 2), director.next_road)
		if plan.has("why"):
			how = "They look for weak spots: " + String(plan["why"])
			how_col = AMBER
	if not director.betrayal.is_empty():
		how = "A prisoner talked: their guns know your positions" + String(", your TOWs" if director.betrayal.get("tank", false) else "") \
			+ String(", your air defence" if director.betrayal.get("air", false) else "") + String(", your routes" if director.betrayal.get("fly", false) else "")
		how_col = RED
	text(Vector2(l.position.x, y), how, fit_size(how, 20, l.size.x), how_col)
	var p := director.marked
	if p == null:
		return
	y = _orders_top() - 72.0
	text(Vector2(l.position.x, y), p.name, 30, DIM if p.lost else BLUE)
	var road: String = DefensePlan.ROAD_NAMES[p.road]
	text(Vector2(l.end.x - font.get_string_size(road, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x, y), road, 20, DIM)
	text(Vector2(l.position.x, y + 27), p.summary(), fit_size(p.summary(), 22, l.size.x))
	var more := p.ammunition()
	if p.coming > 0:
		more += (", " if more != "" else "") + "%d ON THE WAY" % p.coming
	text(Vector2(l.position.x, y + 52), more, 20, DIM)
	for b in buttons:
		if String(b[0]).begins_with("send:"):
			_paint_order(String(b[0]).get_slice(":", 1), b[2], _down == b[0])


func _paint_order(id: String, r: Rect2, held: bool) -> void:
	var why := director.why_not(id, director.marked)
	var ok := why == ""
	box(self, r, Color(0.16, 0.19, 0.18, 0.95 if held else 0.82) if ok else Color(0.09, 0.1, 0.1, 0.8), Color(1, 1, 1, 0.3 if ok else 0.1), 2, 10)
	text(r.position + Vector2(14, 23), SHORT[id], fit_size(SHORT[id], 23, r.size.x - 66), INK if ok else Color(DIM, 0.6))
	var n := "x%d" % int(director.left[id])
	text(Vector2(r.end.x - 14 - font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x, r.position.y + 24), n, 23, AMBER if ok else Color(DIM, 0.6))
	var how := _how(id) if ok else why
	text(r.position + Vector2(14, 41), how, fit_size(how, 16, r.size.x - 24), DIM if ok else Color(1.0, 0.6, 0.5, 0.9))


## How it gets there, and how long that takes.
func _how(id: String) -> String:
	var p := director.marked
	match id:
		"bradley", "leopard", "marder", "gepard", "m109": return "BY ROAD, " + clock((DefensePlan.length(p.road) - p.along) / DefenseDirector.ROAD_SPEED + 20.0)
		"c130": return "GUN + 4 AMMUNITION, BY PARACHUTE"
		"para": return "JUMP FROM A C-130 IN %s" % clock(DefenseDirector.PARA_TIME)
		"cobra", "a10": return "ATTACK THE SOVIET COLUMN"
		"f15": return "SHOOT DOWN THEIR AIRCRAFT HERE"
		"tornado": return "BOMB THE SOVIET GUNS" if director.battery_left() > 0 else "BOMB THE SOVIET COLUMN"
		"rf4": return "FINDS OUR ARTILLERY ITS TARGETS"
	return "BY HELICOPTER, " + clock(AlliedLift.flight_time(p))


# --- the land -----------------------------------------------------------------------------------------------
func _paint_land() -> void:
	var mr := _map_rect()
	var land := (CombatMath.ground as Terrain).germany
	var px := Vector2(_picture.get_size()) / land.size
	draw_texture_rect_region(_picture, mr, Rect2((WEST - land.origin) * px, Vector2(SIDE, SIDE) * px), Color(0.72, 0.74, 0.7))
	for line in GermanyLayout.border:
		var out := PackedVector2Array()
		for q: Vector2 in line:
			var s := _to_map(q)
			if mr.has_point(s):
				out.append(s)
		if out.size() > 1:
			draw_polyline(out, Color(1.0, 0.45, 0.35, 0.9), 3.0)
	var busy := [director.next_road, director.side_road]
	var then := [director.then_road, director.then_side]
	for id: String in DefensePlan.roads:
		var hot: bool = id in busy
		var out := PackedVector2Array()
		var way: PackedVector2Array = DefensePlan.roads[id]
		for i in range(0, way.size(), 4):
			var s := _to_map(way[i])
			if mr.has_point(s):
				out.append(s)
		if out.size() > 1:
			draw_polyline(out, Color(0, 0, 0, 0.5), 5.0)
			draw_polyline(out, Color(RED, 0.7 + 0.3 * sin(_t * 4.0)) if hot else AMBER if id in then else Color(0.95, 0.88, 0.6, 0.75), 3.0 if hot or id in then else 2.0)
	var fulda := _to_map(Vector2(2700, -1000))
	draw_arc(fulda, 15.0, 0, TAU, 24, INK, 2.5, true)
	text_outlined(fulda + Vector2(-26, 34), "FULDA", 19)
	var base := _to_map(Vector2.ZERO)
	draw_rect(Rect2(base - Vector2(6, 6), Vector2(12, 12)), BLUE)
	text_outlined(base + Vector2(-20, 26), "BASE", 16, BLUE)
	text_outlined(_to_map(Vector2(19300, -11200)), "EAST", 20, Color(RED, 0.9))
	for t in director.towns:                     # the towns with a few men of ours: small squares
		var s := _at(t.center)
		draw_rect(Rect2(s - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(s - Vector2(3.5, 3.5), Vector2(7, 7)), Color(RED, 0.8) if t.lost else BLUE)
	for p in director.posts:
		var s := _at(p.center)
		var col := DIM if p.lost else (BLUE if not p.empty() else Color(0.75, 0.78, 0.82))
		if p == director.marked:
			draw_arc(s, 17.0 + 2.0 * sin(_t * 4.0), 0, TAU, 28, AMBER, 3.0, true)
		draw_circle(s, 11.0, Color(0, 0, 0, 0.6))
		draw_circle(s, 9.0, col)
		if p.lost:
			draw_line(s + Vector2(-8, -8), s + Vector2(8, 8), RED, 4.0)
			draw_line(s + Vector2(-8, 8), s + Vector2(8, -8), RED, 4.0)
		var tw := font.get_string_size(p.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var tx := clampf(s.x - tw * 0.5, mr.position.x + 4, mr.end.x - tw - 4)
		text_outlined(Vector2(tx, s.y - 16), p.name, 17, INK if not p.lost else DIM)
	for col in director.columns:
		if col.state == "gone" or col.beaten():
			continue
		_blip(_at(col.position()), RED, "%d" % col.living().size())
	for h in director.learning.told:             # what they have noticed about the player's flying
		var s := _to_map(h["at"])
		if mr.has_point(s):
			draw_arc(s, 14.0, 0, TAU, 24, AMBER, 2.5, true)
			text_outlined(s + Vector2(18, 6), "THEY KNOW THIS LANDING" if h["kind"] == "landing" else "THEY KNOW THIS WAY", 15, AMBER)
	for t in director.learning.teams:
		if t["sprung"] and not t["beaten"]:
			_blip(_at(t["at"]), RED, "AMBUSH")
	if director.battery_left() > 0:
		_blip(_to_map(DefensePlan.BATTERY[1][1]), RED, "GUNS")
	for f in director.lift.flights:
		draw_circle(_at(f.pilot.pos).clamp(mr.position, mr.end), 5.0, GOOD)
	for f in director.airlift.flights if director.airlift else []:
		draw_circle(_at(f.heli.fm.pos).clamp(mr.position, mr.end), 6.0, GOOD)
	for h: Helicopter in director.nato_air():
		draw_circle(_at(h.fm.pos).clamp(mr.position, mr.end), 4.0, BLUE)
	var towns := "TOWNS HELD: %d OF %d" % [director.towns_held(), director.towns.size()]
	var key := Vector2(mr.position.x + 14, mr.end.y - 14)
	draw_rect(Rect2(key + Vector2(0, -11), Vector2(9, 9)), BLUE)
	text_outlined(key + Vector2(17, 0), towns, 16)
	var me := _at(director.heli.fm.pos).clamp(mr.position, mr.end)
	draw_circle(me, 6.0, AMBER)
	draw_arc(me, 10.0, 0, TAU, 20, AMBER, 2.0, true)
	draw_rect(mr, Color(1, 1, 1, 0.4), false, 2.0)


func _blip(s: Vector2, col: Color, label: String) -> void:
	s = s.clamp(_map_rect().position, _map_rect().end)
	var k := 9.0 + 2.0 * sin(_t * 5.0)
	draw_colored_polygon(PackedVector2Array([s + Vector2(0, -k), s + Vector2(k, 0), s + Vector2(0, k), s + Vector2(-k, 0)]), col)
	text_outlined(s + Vector2(13, 6), label, 16, col)
