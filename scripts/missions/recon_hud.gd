class_name ReconHud
extends Control
## Reconnaissance and raids: a bar at the top that shows how close the enemy is to noticing the aircraft, and under
## the sight's crosshair how far the identification has got.

## The ReconWatch, and (reconnaissance only) the director with `looking` and `hint`.
var watch: ReconWatch
var recon: ReconDirector
## The raid with its `clock` and `alarm`.
var raid: RaidDirector
var controls: TouchControls
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	queue_redraw()


func _draw() -> void:
	if watch == null or (controls and (controls.menu_open or not controls.crash_dialog.is_empty())):
		return
	var w := 230.0
	var x := size.x * 0.5 - w * 0.5
	var y := size.y - 58.0
	var c := MenuCanvas.GOOD.lerp(MenuCanvas.BAD, watch.level) if not watch.seen else MenuCanvas.BAD
	var word := "SEEN" if watch.seen else ("THEY ARE LOOKING: GET DOWN" if watch.watched else "UNSEEN")
	if raid:
		if raid.alarm:
			word = "ALARM"
			c = MenuCanvas.BAD
		elif raid.watch.watched:
			word = "THEY CAN HEAR US: GET AWAY"
		word += "     " + raid.clock()
	_mid(Vector2(size.x * 0.5, y - 8.0), word, 19, c)
	draw_rect(Rect2(x, y, w, 9), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(x, y, w * (1.0 if watch.seen else watch.level), 9), c)
	draw_rect(Rect2(x, y, w, 9), Color(1, 1, 1, 0.35), false, 1.0)
	if recon == null or recon.hint == "":
		return
	var m := size * 0.5 + Vector2(0, size.y * 0.2)
	_mid(m, recon.hint, 22, ReconDirector.AMBER)
	if recon.looking > 0.0:
		draw_rect(Rect2(m.x - 90, m.y + 8, 180, 8), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(m.x - 90, m.y + 8, 180 * recon.looking, 8), ReconDirector.AMBER)


func _mid(at: Vector2, t: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	at.x -= w * 0.5
	draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.8))
	draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
