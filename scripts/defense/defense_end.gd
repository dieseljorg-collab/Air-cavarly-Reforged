class_name DefenseEnd
extends MenuCanvas
## The end of a Defense battle: held or lost, what stands, what both sides lost. No points.

signal again
signal to_menu

var director: DefenseDirector
var won := false


func _ready() -> void:
	super()
	dim_background = 0.92


func _layout() -> void:
	var y := size.y - 110.0
	buttons.append(["menu", "MENU", Rect2(size.x * 0.5 - 290, y, 270, 70), false])
	buttons.append(["again", "PLAY AGAIN", Rect2(size.x * 0.5 + 20, y, 270, 70), true])


func _on_pressed(id: String) -> void:
	if id == "again":
		again.emit()
	else:
		to_menu.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		to_menu.emit()


func _paint() -> void:
	var x := size.x * 0.5 - 560.0
	text(Vector2(x, 70), "DEFENSE  /  FULDA GAP 1988", 22, DIM)
	text(Vector2(x, 122), "FULDA HOLDS" if won else "FULDA HAS FALLEN", 46, GOOD if won else BAD)
	text(Vector2(x, 156), "The Soviet attack is broken." if won else "Soviet tanks are in the town.", 21)
	var y := 212.0
	text(Vector2(x, y), "POSITIONS", 18, DIM)
	for p in director.posts:
		y += 34.0
		text(Vector2(x, y), p.name, 22, BAD if p.lost else GOOD)
		var s := p.summary()
		text(Vector2(x + 170, y), s, fit_size(s, 20, 470.0), DIM)
	var rx := size.x * 0.5 + 120.0
	var ry := 212.0
	text(Vector2(rx, ry), "THE BATTLE", 18, DIM)
	var st := director.stats
	for r: Array in [["Time", clock(director.time)], ["Attacks met", "%d of %d" % [director.wave + 1, DefensePlan.WAVES.size()]],
			["Positions held", "%d of %d" % [director.positions_held(), director.posts.size()]], ["Towns held", "%d of %d" % [director.towns_held(), director.towns.size()]],
			["Soviet vehicles destroyed", str(st["vehicles"])], ["Soviet aircraft shot down", str(st["aircraft"])],
			["Ambushes met, beaten", "%d, %d" % [director.learning.stats["met"], director.learning.stats["beaten"]]],
			["Sent from the map", str(st["sent"])], ["Brought by you", str(st["brought"])]]:
		ry += 36.0
		text(Vector2(rx, ry), r[0], 22)
		text(Vector2(rx + 420 - font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, ry), r[1], 22, AMBER)
