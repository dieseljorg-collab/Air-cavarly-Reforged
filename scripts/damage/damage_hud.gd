class_name DamageHud
extends Control
## Caution panel and damage diagram for a HeliDamageModel, drawn in code.
## Top centre: a lit annunciator for everything wrong right now (amber caution, flashing red
## warning). Left: a top-down outline of the aircraft drawn from its hit zones, each zone coloured
## by its state, with the fuel state underneath. A red flash at the screen edge on every hit.

var heli: Helicopter
var _font: Font
var _flash := 0.0
var _t := 0.0

const COLORS := [Color(0.3, 0.85, 0.35, 0.55), Color(0.95, 0.8, 0.2, 0.75), Color(1.0, 0.45, 0.1, 0.85), Color(0.9, 0.1, 0.1, 0.9)]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()
	if heli:
		heli.hit_taken.connect(func(_p: Vector3, _z: Array) -> void: _flash = 0.35)


func _process(dt: float) -> void:
	_t += dt
	_flash = maxf(0.0, _flash - dt)
	_redraw_t -= dt
	if _redraw_t <= 0.0:
		_redraw_t = 1.0 / 16.0
		queue_redraw()


var _redraw_t := 0.0


func _draw() -> void:
	if heli == null or heli.damage == null:
		return
	var d := heli.damage
	# hit flash
	if _flash > 0.0:
		var a := _flash / 0.35 * 0.35
		var w := 26.0
		var c := Color(0.9, 0.05, 0.05, a)
		draw_rect(Rect2(0, 0, size.x, w), c)
		draw_rect(Rect2(0, size.y - w, size.x, w), c)
		draw_rect(Rect2(0, 0, w, size.y), c)
		draw_rect(Rect2(size.x - w, 0, w, size.y), c)

	# caution panel
	var warns := d.warnings(heli.fm)
	var fs := 15
	var bw := 220.0
	var bh := 24.0
	var cols := 3
	var x0 := size.x * 0.5 - (bw * cols + 6.0 * (cols - 1)) * 0.5
	var y0 := 140.0      # below the mission status lines top left
	for i in warns.size():
		var text: String = warns[i][0]
		var level: int = warns[i][1]
		var r := Rect2(x0 + (i % cols) * (bw + 6.0), y0 + (i / cols) * (bh + 4.0), bw, bh)
		var on := level < 2 or fmod(_t, 0.8) < 0.55
		var bg := Color(0.9, 0.65, 0.1, 0.85) if level < 2 else Color(0.85, 0.1, 0.1, 0.9 if on else 0.45)
		draw_rect(r, bg)
		draw_rect(r, Color(0, 0, 0, 0.6), false, 1.5)
		var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_font, r.position + Vector2((bw - tw) * 0.5, bh * 0.5 + fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK if level < 2 else Color.WHITE)

	# damage diagram: top view, nose up
	var page := "jet" if heli.def.plane else "heli"
	if HudLayout.hidden(page, "damage"):
		return
	var panel := HudLayout.place(page, "damage", size)
	var scale := panel.size.x / 19.0
	var at := scale               # an aeroplane is drawn smaller: its wings must fit
	if d.plane:
		at *= 0.45
	var origin := panel.position + Vector2(9.5, 6.5) * scale
	draw_rect(panel, Color(0, 0, 0, 0.4))
	for z in d.zones:
		if z.part_of != "" or z.system == "cabin":
			continue
		var col: Color = COLORS[z.status()]
		if z.on_fire and fmod(_t, 0.4) < 0.2:
			col = Color(1, 0.3, 0, 1)
		if z.shape == "box":
			var p := origin + Vector2(z.center.x - z.size.x * 0.5, z.center.z - z.size.z * 0.5) * at
			var rect := Rect2(p, Vector2(z.size.x, z.size.z) * at)
			if z.system == "structure" or z.system == "tail_boom":
				draw_rect(rect, Color(col.r, col.g, col.b, col.a * 0.45))
				draw_rect(rect, col, false, 2.0)
			else:
				draw_rect(rect, col)
		elif absf(z.axis.y) > 0.7:
			draw_arc(origin + Vector2(z.center.x, z.center.z) * scale, z.radius * scale, 0, TAU, 48, col, 2.0)
		else:
			var c := origin + Vector2(z.center.x, z.center.z) * scale
			draw_line(c - Vector2(0, z.radius * scale), c + Vector2(0, z.radius * scale), col, 4.0)
	var fy := _draw_fuel(d, Rect2(panel.position.x, panel.end.y + 5.0, panel.size.x, 12.0))
	var tag := ""
	if not d.bottle_names.is_empty():
		tag += "EXT %d/%d   " % [d.bottles_left, d.bottle_names.size()]
	if d.flying != "":
		var who := d.zone(d.flying)
		tag += (who.name if who else "") + " FLYING"
	draw_string_outline(_font, Vector2(panel.position.x + 4, fy + 17.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, Vector2(panel.position.x + 4, fy + 17.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


## The fuel gauge under the diagram: a bar (amber tick = bingo, red tick = FUEL LOW), how much is
## left and how long it lasts at the burn of the moment. Returns the y under the readout.
func _draw_fuel(d: HeliDamageModel, bar: Rect2) -> float:
	var frac := clampf(d.fuel / maxf(d.fuel_capacity, 1.0), 0.0, 1.0)
	var low := d.fuel < d.fuel_capacity * HeliDamageModel.LOW_FUEL
	var bingo := d.bingo > 0.0 and d.fuel < d.bingo
	var col := Color(0.3, 0.85, 0.35, 0.9)
	if d.fuel <= 0.0 or low:
		col = Color(0.95, 0.15, 0.1, 0.95 if fmod(_t, 0.8) < 0.55 else 0.5)
	elif bingo:
		col = Color(0.95, 0.7, 0.15, 0.95)
	draw_rect(bar, Color(0, 0, 0, 0.5))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), col)
	# what the crew fills to, when less than full tanks
	if d.fuel_load < 0.99:
		var lx := bar.position.x + bar.size.x * d.fuel_load
		draw_line(Vector2(lx, bar.position.y - 3.0), Vector2(lx, bar.end.y + 3.0), Color(0.6, 0.8, 1.0, 0.9), 2.0)
	var marks := [[HeliDamageModel.LOW_FUEL, Color(1, 0.25, 0.2)]]
	if d.bingo > 0.0:
		marks.append([d.bingo / maxf(d.fuel_capacity, 1.0), Color(1, 0.8, 0.2)])
	for m in marks:
		var x: float = bar.position.x + bar.size.x * clampf(m[0], 0.0, 1.0)
		draw_line(Vector2(x, bar.position.y - 3.0), Vector2(x, bar.end.y + 3.0), m[1], 2.0)
	draw_rect(bar, Color(1, 1, 1, 0.5), false, 1.0)
	var text := "FUEL %d%%" % int(frac * 100.0)
	if d.fuel <= 0.0:
		text += "   EMPTY"
	elif d.burn_now > 0.0 or d.fuel_leak > 0.0:
		text += "   " + FuelPlan.clock(FuelPlan.endurance_s(d.fuel, d.burn_now + d.fuel_leak)) + " LEFT"
	if bingo and not low and d.fuel > 0.0:
		text += "   BINGO"
	var y := bar.end.y + 18.0
	draw_string_outline(_font, Vector2(bar.position.x + 2, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0, 0, 0, 0.85))
	draw_string(_font, Vector2(bar.position.x + 2, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			col if (bingo or low) else Color.WHITE)
	return y
