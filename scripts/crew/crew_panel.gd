class_name CrewPanel
extends MenuCanvas
## MENU > CREW > MY CREW: who flies with you, how they are and how good they have become, and the
## ones who did not come back.

const ROW := 96.0

var director: CrewDirector


func _ready() -> void:
	super()
	dim_background = 0.92


func _layout() -> void:
	buttons.append(["close", "CLOSE", Rect2(size.x - 260.0, 40.0, 210.0, 66.0), true])
	list_rect = Rect2(60.0, _fallen_y() + 24.0, size.x - 120.0, maxf(size.y - _fallen_y() - 54.0, 40.0))
	list_height = maxi(director.roster.fallen.size(), 1) * 40.0 + 6.0


func _fallen_y() -> float:
	return 150.0 + CrewRoster.SEATS.size() * (ROW + 12.0) + 26.0


func _paint() -> void:
	text(Vector2(60, 86), "MY CREW", 42, AMBER)
	var y := 130.0
	for s: String in CrewRoster.SEATS:
		var r := Rect2(60.0, y, size.x - 120.0, ROW)
		draw_rect(r, Color(1, 1, 1, 0.06))
		var m: CrewRoster.Member = director.roster.members.get(s)
		text(r.position + Vector2(18, 32), director.SEAT_NAMES[s], 18, DIM)
		if m == null or director.empty.has(s):
			text(r.position + Vector2(18, 70), "EMPTY SEAT: A REPLACEMENT WAITS AT THE BASE", 26, BAD)
			y += ROW + 12.0
			continue
		text(r.position + Vector2(18, 72), "%s %s %s" % [m.rank(), m.first.to_upper(), m.last.to_upper()], 30, INK)
		var x := r.position.x + r.size.x * 0.42
		text(Vector2(x, y + 36), m.level(), 24, AMBER)
		_bar(Rect2(x, y + 54, r.size.x * 0.2, 12), m.xp())
		text(Vector2(x + r.size.x * 0.25, y + 36), "%d MISSION%s" % [m.missions, "" if m.missions == 1 else "S"], 20, INK)
		text(Vector2(x + r.size.x * 0.25, y + 68), "%d HITS%s" % [m.kills, "   WOUNDED %d TIMES" % m.wounds if m.wounds > 1 else ("   WOUNDED ONCE" if m.wounds == 1 else "")], 20, DIM)
		var st := ["FIT", GOOD]
		if director.heli.damage.zone(s) == null:
			st = ["NOT ABOARD", DIM]
		elif director.heli.damage.crew_state(s) == 1:
			st = ["WOUNDED", BAD]
		var w := font.get_string_size(st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		text(Vector2(r.end.x - w - 20.0, y + 56), st[0], 24, st[1])
		y += ROW + 12.0
	text(Vector2(60, _fallen_y() + 8.0), "FALLEN", 24, BAD)


## How far along to the next level.
func _bar(r: Rect2, xp: float) -> void:
	var from := 0.0
	var to := 0.0
	for l: Array in CrewRoster.LEVELS:
		if xp >= float(l[0]):
			from = l[0]
		elif to == 0.0:
			to = l[0]
	var k := 1.0 if to == 0.0 else (xp - from) / (to - from)
	draw_rect(r, Color(1, 1, 1, 0.14))
	draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), AMBER)


func _paint_list(ci: Control) -> void:
	var y := list_top() + 28.0
	if director.roster.fallen.is_empty():
		ci.draw_string(font, Vector2(list_rect.position.x, y), "Nobody. Keep it that way.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, DIM)
	for f: Dictionary in director.roster.fallen:
		var s := "%s %s %s,  %s,  %d MISSIONS,  KILLED BY %s  %s" % [f.get("rank", ""), String(f.get("first", "")).to_upper(),
			String(f.get("last", "")).to_upper(), director.SEAT_NAMES.get(f.get("seat", ""), ""), int(f.get("missions", 0)),
			"ENEMY FIRE" if f.get("how", "") != "crash" else "THE CRASH", f.get("date", "")]
		ci.draw_string(font, Vector2(list_rect.position.x, y), s, HORIZONTAL_ALIGNMENT_LEFT, list_rect.size.x - 20.0, 20, INK)
		y += 40.0
