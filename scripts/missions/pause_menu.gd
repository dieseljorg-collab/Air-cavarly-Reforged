class_name PauseMenu
extends MenuCanvas
## The pause screen in a mission or free flight: resume, restart, end the mission (straight to
## the debrief), or back to the mission menu.

signal resume
signal retry
signal abort
signal to_menu
signal replay
signal map
signal layout

var in_mission := false
## Co-op: the game keeps running for everyone (nothing pauses); RESUME or LEAVE GAME only.
var coop := false
## REPLAY is offered (there is a recording to watch).
var can_replay := false
## The dynamic campaign is on: MAP shows who holds what.
var campaign := false


func _layout() -> void:
	var ids := [["resume", "RESUME", true], ["retry", "RESTART", false]]
	if coop:
		ids = [["resume", "RESUME", true], ["menu", "LEAVE GAME", false]]
	if campaign and not coop:
		ids.append(["map", "CAMPAIGN MAP", false])
	if can_replay and not coop:
		ids.append(["replay", "REPLAY", false])
	if in_mission and not coop:
		ids.append(["abort", "END MISSION", false])
	ids.append(["layout", "BUTTON LAYOUT", false])
	if not coop:
		ids.append(["menu", "MENU" if DefenseDirector.on else "MISSIONS", false])
	var w := 320.0
	var h := 64.0
	var top := size.y * 0.5 - ids.size() * (h + 14.0) * 0.5 + 30.0
	for i in ids.size():
		buttons.append([ids[i][0], ids[i][1], Rect2(size.x * 0.5 - w * 0.5, top + i * (h + 14.0), w, h), ids[i][2]])


func _paint() -> void:
	var s := "CO-OP: THE GAME GOES ON" if coop else "PAUSED"
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	box(self, Rect2((size.x - w) * 0.5 - 24.0, (buttons[0][2] as Rect2).position.y - 78.0, w + 48.0, 58.0), Color(0.05, 0.065, 0.065, 0.94))
	text(Vector2((size.x - w) * 0.5, (buttons[0][2] as Rect2).position.y - 36.0), s, 40, AMBER)


func _on_pressed(id: String) -> void:
	match id:
		"resume": resume.emit()
		"retry": retry.emit()
		"abort": abort.emit()
		"menu": to_menu.emit()
		"replay": replay.emit()
		"map": map.emit()
		"layout": layout.emit()
