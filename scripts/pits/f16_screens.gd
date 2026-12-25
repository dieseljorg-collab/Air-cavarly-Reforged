class_name F16Screens
extends JetScreens
## The F-16C's displays: two square ones with twenty keys round each (radar, horizontal situation, stores), the round
## threat warning scope, the data entry display on the panel's right shoulder and the fault list by the right knee.
## All of them green on black, as in 1988. The keys' words stand beside the keys that work.

const MFD := [Rect2(0, 0, 320, 320), Rect2(320, 0, 320, 320)]
const RWR := Vector2(80, 400)
const DED := Rect2(160, 320, 320, 100)
const PFL := Rect2(160, 420, 320, 60)


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.003, 0.008, 0.005))
	if s == null or heli == null:
		return
	for d in 2:
		if s.mfd_on(): _mfd(MFD[d], s.pages[d], _nm(d), GREEN * Color(1, 1, 1, s.bright[d]))
		elif s.mfd_t > 0.0: centre(MFD[d].get_center(), "BIT", 26, GREEN * Color(1, 1, 1, 0.6))
	if s.rwr_t > 0.0:
		threats(RWR, 62.0, 24, GREEN, not s.rwr_on, s.held("tw_mode") or not s.held("ta_search") and heli.radar.contacts().size() > 5)
	_lines(DED, s.ded_lines(), 28)
	_lines(PFL, s.fault_lines(), 24)


func _nm(d: int) -> int:
	return F16Systems.RANGES[s.scale[d]]


func _lines(r: Rect2, all: Array[String], fs: int) -> void:
	for k in all.size():
		draw_string(font, r.position + Vector2(12, fs + k * (fs + 3)), all[k], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, fs, GREEN)


func _mfd(r: Rect2, page: String, nm: int, col: Color) -> void:
	var o := r.position
	match page:
		"FCR": radar(r, nm, col, _radar_words(), String(s.air["weapon"]) == "bomb")
		"HSD": situation(r, nm, col)
		"SMS": _sms(r, col)
	for k in 3:                                    # keys 12 to 14 are under the picture, from the right
		var x: float = o.x + 215.0 - 55.0 * k
		var name_: String = ["SMS", "HSD", "FCR"][k]
		if name_ == page:
			draw_rect(Rect2(x - 23, o.y + 294, 46, 22), col)
			centre(Vector2(x, o.y + 312), name_, 19, Color(0, 0.02, 0))
		else: centre(Vector2(x, o.y + 312), name_, 19, col)
	centre(Vector2(o.x + 270, o.y + 312), "SWAP", 17, col)
	if page != "SMS":
		put(o + Vector2(6, 108), str(nm), 24, col)
		for up: float in [1.0, -1.0]:
			var p := o + Vector2(18, 98 - 34 * up)
			draw_polyline(PackedVector2Array([p + Vector2(-8, 7 * up), p + Vector2(0, -7 * up), p + Vector2(8, 7 * up), p + Vector2(-8, 7 * up)]), col, 2.0)


func _radar_words() -> String:
	return "" if s.radar_on() else ("RF SILENT" if s.is_at("rf", "SILENT") else ("WARMING UP" if s.radar_t > 0.0 else "FCR OFF"))


## What hangs under the wings, and which of it FIRE lets go.
func _sms(r: Rect2, col: Color) -> void:
	var o := r.position
	if s.at("av_sms") != 0:
		centre(r.get_center(), "SMS OFF", 26, col)
		return
	var w := String(s.air["weapon"])
	put(o + Vector2(44, 24), {"aim9": "AAM", "bomb": "CCIP"}.get(w, "GUN"), 22, col)
	centre(o + Vector2(160, 24), "INV", 20, col)
	var arm: String = ["ARM", "SAFE", "SIM"][s.at("master_arm")]
	put(o + Vector2(226, 24), arm, 22, col)
	var left := {"gun": "%d GUN" % int(s.air["gun"]), "bomb": "%d MK82" % heli.bombs.left, "aim9": "%d AIM9L" % heli.weapons.left("aim9")}
	var k := 0
	for id: String in ["gun", "bomb", "aim9"]:         # beside the keys 6 to 8 on the right
		var at := o + Vector2(208, 76 + k * 53)
		var wide := font.get_string_size(left[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var x := r.end.x - 10.0 - wide
		if id == w:
			draw_rect(Rect2(x - 4, at.y - 19, wide + 8, 26), col)
			put(Vector2(x, at.y + 1), left[id], 20, Color(0, 0.02, 0))
		else: put(Vector2(x, at.y + 1), left[id], 20, col)
		k += 1
	put(o + Vector2(6, 78), "RP %d" % (s.ripple * 2), 20, col)       # beside key 20
	# the aircraft from behind: a wing, and what is still on it
	var y := o.y + 218.0
	draw_line(Vector2(o.x + 28, y), Vector2(o.x + 292, y), col, 2.0)
	draw_arc(Vector2(o.x + 160, y), 15.0, 0, TAU, 20, col, 2.0)
	var all := heli.def.bomb_nodes.size()
	for n in all:
		var side := -1.0 if n % 2 == 0 else 1.0
		var p := Vector2(o.x + 160 + side * (42.0 + 17.0 * floorf(n / 2.0)), y + 16)
		if n >= all - heli.bombs.left: draw_circle(p, 6.0, col)
		else: draw_arc(p, 6.0, 0, TAU, 12, col * Color(1, 1, 1, 0.5), 1.0)
	for m in 4:
		var side := -1.0 if m % 2 == 0 else 1.0
		var p := Vector2(o.x + 160 + side * (110.0 + 22.0 * floorf(m / 2.0)), y + 16)
		if m < heli.weapons.left("aim9"): draw_line(p - Vector2(0, 9), p + Vector2(0, 9), col, 5.0)
	centre(o + Vector2(160, 272), "PRESS 6, 7 OR 8 TO PICK", 16, col * Color(1, 1, 1, 0.7))
