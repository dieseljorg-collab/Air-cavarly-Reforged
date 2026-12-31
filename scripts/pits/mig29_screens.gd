class_name MiG29Screens
extends JetScreens
## The MiG-29's two displays: the head-down one (ИПВ) shows the glass's picture again or, at ТАКТ, the radar's, and
## AEKRAN writes what the aircraft has found wrong with itself.

const HDD := Rect2(0, 0, 480, 400)
const AEK := Rect2(480, 0, 160, 120)
const AMBER := Color(1.0, 0.78, 0.30)


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.003, 0.008, 0.005))
	if s == null or heli == null:
		return
	metric = true
	if s.ac and s.is_at("pw_suv", "ON") and s.knob("hdd_brt") > 0.03: _head_down()
	var words: Array[String] = s.aekran()
	for k in words.size(): centre(AEK.position + Vector2(80, 52 + 36 * k), words[k], 30, AMBER)


func _head_down() -> void:
	modulate = Color.WHITE
	if s.is_at("hdd_src", "ТАКТ"):
		var col := GREEN * Color(1, 1, 1, 0.3 + 0.7 * s.knob("hdd_brt"))
		var why := "" if s.radar_on() else ("ЭКВ" if s.radar_t >= MiG29Systems.WARM else "ПРОГРЕВ")
		if s.is_at("rdr_pwr", "ОТКЛ"): why = "РЛС ОТКЛ"
		var km: int = s.radar_km()
		draw_set_transform(Vector2(48, 4), 0.0, Vector2.ONE * 1.22)
		radar(Rect2(0, 0, 320, 320), km / 1.852, col, why)
		put(Vector2(286, 44), str(km), 22, col)
		centre(Vector2(160, 310), String(s.items["rdr_mode"]["pos"][s.at("rdr_mode")]), 22, col)
		draw_set_transform(Vector2.ZERO)
		return
	# the glass once more, with the target's box and the shells' ring
	draw_set_transform(Vector2(26, -14), 0.0, Vector2(0.84, 0.84))
	MiG29Hud.paint(self, font, heli, s.hud_modes())
	var spot: Vector2 = s.air["target_spot"]
	if spot != Vector2.INF:
		var p := Vector2(256 + spot.x * 23.3, 128 - spot.y * 23.3).clamp(Vector2(84, 130), Vector2(428, 390))
		draw_rect(Rect2(p - Vector2(20, 20), Vector2(40, 40)), GREEN, false, 4.0)
		if s.air["locked"]: draw_polyline(PackedVector2Array([p + Vector2(-20, 0), p + Vector2(0, -20), p + Vector2(20, 0), p + Vector2(0, 20), p + Vector2(-20, 0)]), GREEN, 4.0)
	draw_set_transform(Vector2.ZERO)
	var dim: float = 1.0 - (0.3 + 0.7 * s.knob("hdd_brt"))
	if dim > 0.02: draw_rect(HDD, Color(0, 0, 0, dim))
