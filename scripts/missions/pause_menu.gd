class_name PauseMenu
extends MenuCanvas
## The pause screen in a mission or free flight: resume, restart, end the mission (straight to
## the debrief), or back to the mission menu.

signal resume
signal retry
signal abort
signal to_menu

var in_mission := false


func _layout() -> void:
	var ids := [["resume", "RESUME", true], ["retry", "RESTART", false]]
	if in_mission:
		ids.append(["abort", "END MISSION", false])
	ids.append(["menu", "MISSIONS", false])
	var w := 320.0
	var h := 64.0
	var top := size.y * 0.5 - ids.size() * (h + 14.0) * 0.5 + 30.0
	for i in ids.size():
		buttons.append([ids[i][0], ids[i][1], Rect2(size.x * 0.5 - w * 0.5, top + i * (h + 14.0), w, h), ids[i][2]])


func _paint() -> void:
	var s := "PAUSED"
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	text(Vector2((size.x - w) * 0.5, (buttons[0][2] as Rect2).position.y - 36.0), s, 40, AMBER)


func _on_pressed(id: String) -> void:
	match id:
		"resume": resume.emit()
		"retry": retry.emit()
		"abort": abort.emit()
		"menu": to_menu.emit()
