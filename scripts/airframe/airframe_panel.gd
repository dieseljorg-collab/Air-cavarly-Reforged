class_name AirframePanel
extends MenuCanvas
## Before a flight with an aircraft that has been shot about: how it is, and the choice between a
## proper repair in the workshop (minutes, during which something else has to do) and flying it
## damaged once more. Also shown for one that is still in the workshop. Emits pressed("fly"),
## pressed("other": choose another aircraft) and pressed("back").

var id := ""
var airframes: AirframeLog
## Opened from the aircraft list: there is no flight to start yet.
var only_look := false
var _worn: Array = []
var _seconds := 0.0


## Asks over `on` if `aircraft` isn't simply fit to fly. `go` is called for a flight, `other` when the
## player wants to pick another aircraft. False: nothing to ask, nothing shown.
static func ask(on: Control, aircraft: String, go: Callable, other: Callable) -> bool:
	var l := AirframeLog.current()
	if l.hangar.is_ready(aircraft) and not l.worth_asking(aircraft):
		return false
	var p := show_over(on, aircraft)
	p.pressed.connect(func(b: String) -> void:
		if b == "fly":
			go.call()
		elif b == "other":
			other.call())
	return true


static func show_over(on: Control, aircraft: String) -> AirframePanel:
	var p := AirframePanel.new()
	p.id = aircraft
	p.airframes = AirframeLog.current()
	on.add_child(p)
	return p


static func is_over(on: Node) -> bool:
	return on.get_children().any(func(c: Node) -> bool: return c is AirframePanel)


func _ready() -> void:
	super()
	dim_background = 0.75
	_look()


func _look() -> void:
	_worn = airframes.model_of(id).worn_parts()
	_seconds = airframes.repair_seconds(id)


func in_shop() -> bool:
	return not airframes.hangar.is_ready(id)


func _process(dt: float) -> void:
	airframes.tick()
	super(dt)


func _rect() -> Rect2:
	var w := clampf(size.x * 0.72, 760.0, 1080.0)
	var h := clampf(size.y * 0.86, 480.0, 640.0)
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


func _layout() -> void:
	var r := _rect()
	var y := r.end.y - 28.0 - 72.0
	var x := r.position.x + 28.0
	var gap := 16.0
	var rest := r.size.x - 56.0 - 150.0 - gap
	buttons.append(["back", "BACK", Rect2(x, y, 150.0, 72.0), false])
	x += 150.0 + gap
	var half := (rest - gap) * 0.5
	if in_shop():
		buttons.append(["other", "TAKE ANOTHER AIRCRAFT", Rect2(x, y, rest, 72.0), true])
	elif airframes.frame(id).is_new():
		buttons.append(["fly", "OK" if only_look else "FLY", Rect2(x, y, rest, 72.0), true])
	else:
		buttons.append(["repair", "REPAIR PROPERLY  " + clock(_seconds), Rect2(x, y, half, 72.0), false])
		buttons.append(["fly", "KEEP IT AS IT IS" if only_look else "FLY IT ONCE MORE", Rect2(x + half + gap, y, half, 72.0), true])


func _on_pressed(b: String) -> void:
	if b == "repair":
		airframes.repair(id)
		airframes.save()
	elif b in ["fly", "other", "back"]:
		queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		pressed.emit("back")
		queue_free()


func _paint() -> void:
	var r := _rect()
	panel(r)
	var x := r.position.x + 32.0
	var y := r.position.y + 58.0
	text(Vector2(x, y), AircraftDef.display_name_of(id).to_upper(), 40, INK)
	if in_shop():
		text(Vector2(x, y + 44.0), "IN THE WORKSHOP", 26, AMBER)
		text_centered(r.get_center().x, r.get_center().y + 20.0, clock(airframes.hangar.seconds_left(id)), 96, INK)
		text_centered(r.get_center().x, r.get_center().y + 64.0, "until it is as good as new. The work goes on while you fly or close the game.", 21, DIM)
		return
	var f := airframes.frame(id)
	if f.is_new():
		text(Vector2(x, y + 44.0), "AS GOOD AS NEW", 26, GOOD)
		return
	text(Vector2(x, y + 44.0), "PATCHED UP AFTER THE LAST FLIGHT", 26, AMBER)
	var top := y + 88.0
	var split := r.position.x + r.size.x * 0.56
	text(Vector2(x, top), "WORN PARTS", 18, DIM)
	var row := top + 34.0
	for w: Array in _worn.slice(0, 7):
		var k: float = w[2] / HeliDamageModel.MAX_WEAR
		text(Vector2(x, row), w[1], fit_size(w[1], 22, 240.0))
		var bar := Rect2(x + 255.0, row - 14.0, split - x - 255.0 - 40.0, 12.0)
		draw_rect(bar, Color(1, 1, 1, 0.14))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(k, 0.05, 1.0), bar.size.y)), BAD if k > 0.66 else AMBER)
		row += 34.0
	if _worn.is_empty():
		text(Vector2(x, row), "None", 22, DIM)
	elif _worn.size() > 7:
		text(Vector2(x, row), "and %d more" % (_worn.size() - 7), 20, DIM)
	text(Vector2(split, top), "SINCE THE LAST PROPER REPAIR", 18, DIM)
	row = top + 34.0
	for n: Array in [["Flights", f.flights], ["Hits taken", f.hits], ["Patches on the skin", f.patches.size()]]:
		text(Vector2(split, row), n[0], 22)
		var v := str(n[1])
		text(Vector2(r.end.x - 32.0 - font.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, row), v, 22, AMBER)
		row += 34.0
	if not _worn.is_empty():
		paragraph(Vector2(split, row + 14.0), "Worn parts take fewer hits, lift and pull a little less, and a field repair can give way in the air.",
			r.end.x - 32.0 - split, 20, DIM)
