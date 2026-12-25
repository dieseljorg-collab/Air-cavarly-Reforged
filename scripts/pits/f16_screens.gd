class_name F16Screens
extends JetScreens
## The F-16C's displays: two square ones with twenty keys round each (radar, horizontal situation, stores), the round
## threat warning scope, the data entry display on the panel's right shoulder and the fault list by the right knee.
## All of them green on black, as in 1988. The keys' words stand beside the keys that work.

const MFD := [Rect2(0, 0, 320, 320), Rect2(320, 0, 320, 320)]
const RWR := Vector2(80, 400)
const DED := Rect2(160, 320, 320, 100)
const PFL := Rect2(160, 420, 320, 60)
const KEYS := [43.0, 101.5, 160.0, 218.5, 277.0]     # where the five keys of a side stand beside the picture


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
	var row := {"FCR": ["CRM", "GMT" if String(s.air["weapon"]) == "bomb" else "RWS", "NORM", "", ""], "HSD": ["DEP", "", "NORM", "", ""], "SMS": []}[page] as Array
	for k in row.size(): centre(Vector2(o.x + KEYS[k], o.y + 20), row[k], 18, col)
	for k in 4:                                    # keys 15 to 12 under the picture, from the left
		var at := Vector2(o.x + KEYS[k], o.y + 312)
		var name_: String = ["SWAP", "FCR", "HSD", "SMS"][k]
		if name_ == page: draw_rect(Rect2(at.x - 23, o.y + 295, 46, 21), col)
		centre(at, name_, 18, Color(0, 0.02, 0) if name_ == page else col)
	if page != "SMS":                              # the range between keys 20 and 19
		put(o + Vector2(6, 79), str(nm), 22, col)
		for up: float in [1.0, -1.0]:
			var p := o + Vector2(17, 72 - 28 * up)
			draw_polyline(PackedVector2Array([p + Vector2(-8, 7 * up), p + Vector2(0, -7 * up), p + Vector2(8, 7 * up), p + Vector2(-8, 7 * up)]), col, 2.0)
	if page == "FCR":
		for k in 2: put(o + Vector2(6, KEYS[2 + k] + 6), ["A6", "4B"][k], 18, col)


func _radar_words() -> String:
	return "" if s.radar_on() else ("RF SILENT" if s.is_at("rf", "SILENT") else ("WARMING UP" if s.radar_t > 0.0 else "FCR OFF"))


## What hangs under the wings, and which of it FIRE lets go.
func _sms(r: Rect2, col: Color) -> void:
	var o := r.position
	if s.at("av_sms") != 0:
		centre(r.get_center(), "SMS OFF", 26, col)
		return
	var w := String(s.air["weapon"])
	put(o + Vector2(24, 24), {"aim9": "AAM", "bomb": "A-G  CCIP"}.get(w, "GUN"), 20, col)
	centre(o + Vector2(160, 24), "INV" if w != "bomb" else "", 20, col)
	var ready: String = ["RDY", "", "SIM"][s.at("master_arm")]
	put(o + Vector2(210, 24), ready, 20, col)
	centre(o + Vector2(160, 290), ready, 18, col)
	var left := {"gun": "%dGUN" % (int(s.air["gun"]) / 10), "bomb": "%dM82" % heli.bombs.left, "aim9": "%dA-9LM" % heli.weapons.left("aim9")}
	var k := 0
	for id: String in ["gun", "bomb", "aim9"]:         # beside the keys 6 to 8 on the right
		var wide := font.get_string_size(left[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var at := Vector2(r.end.x - 10.0 - wide, o.y + KEYS[k] + 7)
		if id == w: draw_rect(Rect2(at.x - 4, at.y - 20, wide + 8, 26), col)
		put(at, left[id], 20, Color(0, 0.02, 0) if id == w else col)
		k += 1
	centre(Vector2(r.end.x - 26, o.y + KEYS[4] - 12), "RP", 18, col)          # key 10: bombs for one press
	centre(Vector2(r.end.x - 26, o.y + KEYS[4] + 8), str(s.ripple * 2), 20, col)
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
