class_name TitleScreen
extends MenuCanvas
## The game's first screen, over the TitleBackdrop: the logo and TAP TO START, then the main
## menu (missions, training, free flight, tilt setup, settings, credits). Android's back button steps
## back one screen; on the title it closes the app.

const SCENE := "res://scenes/title.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const MISSIONS_SCENE := "res://scenes/menu.tscn"
const LOGO_PATH := "res://assets/ui/logo.png"

const MAIN_ITEMS := [
	["campaign", "CAMPAIGN", true],
	["marine", "MARINE", false],
	["missions", "MISSIONS", false],
	["training", "TRAINING", false],
	["free", "FREE FLIGHT", false],
	["coop", "CO-OP", false],
	["aircraft", "HELICOPTER", false],
	["weather", "WEATHER", false],
	["time", "TIME", false],
	["tilt", "TILT SETUP", false],
	["settings", "SETTINGS", false],
	["credits", "CREDITS", false],
]

const CREDITS := [
	["AERIAL ASSAULT", "An original helicopter game for Android."],
	["ENGINE", "Made with the Godot Engine (godotengine.org), MIT licence. Godot Engine contributors and Juan Linietsky, Ariel Manzur."],
	["TYPE", "Saira Condensed by Omnibus-Type, and Russo One by Jovanny Lemonad, both SIL Open Font Licence 1.1."],
	["SOUND", "Every sound is synthesised for this game; see audio/LICENSE.md."],
	["AH-64 MODEL", "Based on \"Boeing AH-64D Apache Combat Helicopter\" by Muhamad Mirza Arrafi (sketchfab.com/nazidefenseforceofficial), CC BY 4.0. Scaled and split into moving parts for the game."],
	["CH-47 MODEL", "Based on \"Boeing CH-47 Chinook Military Transport Aircraft\" by Muhamad Mirza Arrafi (sketchfab.com/nazidefenseforceofficial), CC BY 4.0. Rebuilt for the game: rotors, ramp, crew door and window split out and animated, pilots and door-gun stations added."],
	["MI-35M MODEL", "Based on \"Russian Mil Mi-35M\" by 42manako (sketchfab.com/42manako), CC BY 4.0. Rebuilt for the game: moving rotors, gun, cabin doors and missiles, new cockpits."],
	["MI-8 MODEL", "Based on \"Mi-8\" by tiunov.se (sketchfab.com/tiunov.se), CC BY 4.0. Rebuilt for the game: moving rotors, sliding door, gun hatch and rear doors, pilots, troop benches."],
	["MI-17 MODEL", "Based on \"Mil Mi-17\" by 42manako (sketchfab.com/42manako), CC BY 4.0. Rebuilt for the game: moving rotors, new sliding doors and rear doors, pilots, door guns."],
	["UH-1Y MODEL", "Based on \"USMC UH-1Y Venom\" by 42manako (sketchfab.com/42manako), CC BY 4.0. Rebuilt for the game: rotors split and animated, sliding cabin doors, pilots, door guns and rocket pods added."],
	["GAZELLE MODEL", "Based on \"SA.342M Gazelle\" by Jeyhun1985 (sketchfab.com/Jeyhun1985), CC BY 4.0. Rotors, doors and cockpit reworked for the game."],
	["UH-60 MODEL", "Based on \"Sikorsky UH-60M Blackhawk\" by Muhamad Mirza Arrafi (sketchfab.com/nazidefenseforceofficial), CC BY 4.0. Rebuilt for the game: moving rotors, sliding cabin doors and cockpit doors cut from the skin, M134 door guns, troop benches."],
	["LITTLE BIRD MODEL", "Based on \"MH-6 Little Bird [Low Poly]\" by Muhamad Mirza Arrafi (sketchfab.com/MirzaArrafiERV_45), CC BY 4.0. Rebuilt for the game: rotors split and animated, the model's own cockpit with new pilots, AH-6 weapons and MH-6 benches added."],
	["HUEY MODEL", "Based on \"Bell UH-1D HUEY Vietnam 1st Cavalry\" by eiji-kun (cgtrader.com/designers/eiji-kun), royalty free. Rebuilt for the game: rotors split and animated, the model's own sliding cabin doors and pilot doors made to move, new pilots, M60 door guns and XM-3 rocket pods. The model may not be extracted from the game or reused on its own."],
	["MI-2 MODEL", "Based on \"Mil Mi 2 Hopelite\" by helijah, Emmanuel Barangeur (sketchfab.com/helijah), Sketchfab Standard licence. Armed as the Mi-2URN for the game. The model may not be extracted from the game or reused on its own."],
	["LOGO", "Original artwork for this game. It is not the insignia of any real military unit, and the game is not affiliated with any armed force or aircraft maker."],
]

## Set before changing to this scene to skip the title and land on the main menu (BACK from
## the mission list).
static var start_at_menu := false
## Set with start_at_menu to open CO-OP straight away (back from a co-op game).
static var open_coop := false

var screen := "title"          # title, main, settings, credits, tilt, coop, aircraft
var backdrop: TitleBackdrop
var setup: TouchControls
var _logo: Texture2D
var _t := 0.0
var _anim := 0.0               # 0 title layout .. 1 menu layout
var _loading := false
var _haptics := true
var _phone_status := ""
var _bar_rects := {}           # volume id -> Rect2 of its bar
var coop: CoopMenu
var picker: AircraftPicker
var wing_picker: WingmanPicker
var campaign_map: CampaignMap
var marine_menu: MarineMenu


func _ready() -> void:
	super()
	dim_background = 0.0
	GameSettings.apply_audio()
	_haptics = GameSettings.haptics_enabled()
	if ResourceLoader.exists(LOGO_PATH):
		_logo = load(LOGO_PATH)
	backdrop = get_node_or_null("../..") as TitleBackdrop
	if start_at_menu:
		start_at_menu = false
		screen = "main"
		_anim = 1.0
	setup = TouchControls.new()
	setup.setup_only = true
	setup.visible = false
	setup.setup_closed.connect(func() -> void:
		setup.visible = false
		screen = "main")
	add_child(setup)
	coop = CoopMenu.new()
	coop.visible = false
	coop.closed.connect(func() -> void: screen = "main")
	add_child(coop)
	picker = AircraftPicker.new()
	picker.visible = false
	picker.pressed.connect(func(id: String) -> void:
		if id.begins_with("pick:"):
			GameSettings.set_aircraft(id.substr(5))
		picker.visible = false
		screen = "main")
	add_child(picker)
	wing_picker = WingmanPicker.new()
	wing_picker.visible = false
	wing_picker.pressed.connect(func(id: String) -> void:
		if id == "close":
			_wing_back())
	add_child(wing_picker)
	campaign_map = CampaignMap.new()
	campaign_map.visible = false
	campaign_map.closed.connect(func() -> void: screen = "main")
	campaign_map.start_campaign.connect(_start_campaign)
	add_child(campaign_map)
	marine_menu = MarineMenu.new()
	marine_menu.visible = false
	marine_menu.pressed.connect(_on_marine_menu)
	add_child(marine_menu)
	if open_coop or NetSession.session().active:
		open_coop = false
		screen = "coop"
		_anim = 1.0
		coop.open.call_deferred()


func _process(dt: float) -> void:
	_t += dt
	_anim = move_toward(_anim, 0.0 if screen == "title" else 1.0, dt * 2.5)
	if backdrop:
		backdrop.focus = 0.0 if screen == "title" else 1.0
	super(dt)


func _input(event: InputEvent) -> void:
	if screen == "tilt" or screen == "coop" or screen == "aircraft" or screen == "campaign" or screen == "wingmen" or screen == "marine":
		return    # the tilt setup / co-op / helicopter panel has the screen
	var t := event as InputEventScreenTouch
	if screen == "settings" and t and t.pressed:
		for id in _bar_rects:
			if (_bar_rects[id] as Rect2).grow(14.0).has_point(t.position):
				var r: Rect2 = _bar_rects[id]
				GameSettings.set_volume(id, (t.position.x - r.position.x) / r.size.x)
				get_viewport().set_input_as_handled()
				return
	super(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## Android back: one screen back; from the title, leave the game.
func go_back() -> void:
	match screen:
		"tilt": setup.open_calibration(false)
		"coop": coop.go_back()
		"aircraft": picker.visible = false; screen = "main"
		"wingmen": _wing_back()
		"campaign": campaign_map.visible = false; screen = "main"
		"marine": marine_menu.visible = false; screen = "main"
		"settings", "credits": _close_settings(); screen = "main"
		"main": screen = "title"
		"title": get_tree().quit()


## BACK on the wingmen panel: from a wingman's aircraft list to the wingmen, then to SETTINGS.
func _wing_back() -> void:
	if wing_picker.back():
		wing_picker.visible = false
		screen = "settings"


## CONTINUE / START / NEW CAMPAIGN on the campaign map.
func _start_campaign(fresh: bool) -> void:
	if fresh:
		CampaignState.erase_save()
		CampaignDirector.state = CampaignState.fresh(MapLayout.SITES)
		CampaignDirector.state.save()
	MissionDirector.selected = ""
	MarineDirector.on = false
	CampaignDirector.on = true
	campaign_map.visible = false
	_loading = true
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GAME_SCENE)


## The MARINE screen's buttons.
func _on_marine_menu(id: String) -> void:
	if id.begins_with("pick:"):
		MarineDirector.class_id = id.substr(5)
	match id:
		"transport":
			MarineDirector.transport_id = MarineMenu.next_transport(MarineDirector.transport_id)
		"insert":
			MarineDirector.insert_mode = "land" if MarineDirector.insert_mode == "rope" else "rope"
		"close":
			marine_menu.visible = false
			screen = "main"
		"start":
			MissionDirector.selected = ""
			CampaignDirector.on = false
			MarineDirector.on = true
			marine_menu.visible = false
			screen = "main"
			_loading = true
			await get_tree().process_frame
			await get_tree().process_frame
			get_tree().change_scene_to_file(GAME_SCENE)


func _close_settings() -> void:
	if screen == "settings":
		GameSettings.save_settings()


# --- layout ----------------------------------------------------------------------------------
func _menu_column() -> Rect2:
	var w := clampf(size.x * 0.27, 300.0, 440.0)
	return Rect2(size.x * 0.045, 0.0, w, size.y)


func _logo_rect() -> Rect2:
	if _logo == null:
		return Rect2()
	var aspect := float(_logo.get_height()) / _logo.get_width()
	# title: big and centred in the upper part; menu: above the button column
	var w_title := minf(size.x * 0.62, size.y * 0.62 / aspect)
	var r_title := Rect2((size.x - w_title) * 0.5, size.y * 0.06, w_title, w_title * aspect)
	var col := _menu_column()
	var w_menu := col.size.x * 1.08
	var r_menu := Rect2(col.position.x - col.size.x * 0.04, size.y * 0.035, w_menu, w_menu * aspect)
	var k := smoothstep(0.0, 1.0, _anim)
	return Rect2(r_title.position.lerp(r_menu.position, k), r_title.size.lerp(r_menu.size, k))


func _layout() -> void:
	match screen:
		"title":
			buttons.append(["start", "", Rect2(Vector2.ZERO, size), false, true])
		"main":
			var col := _menu_column()
			var lr := _logo_rect()
			var h := clampf(size.y * 0.085, 52.0, 70.0)
			# all items fit between the logo and the bottom edge
			var room := size.y * 0.97 - (lr.end.y + size.y * 0.04)
			h = minf(h, room / (MAIN_ITEMS.size() * 1.2 - 0.2))
			var gap := h * 0.2
			var block := MAIN_ITEMS.size() * (h + gap) - gap
			var top := maxf(lr.end.y + size.y * 0.04, lerpf(lr.end.y, size.y, 0.5) - block * 0.5)
			for i in MAIN_ITEMS.size():
				var it: Array = MAIN_ITEMS[i]
				var label: String = it[1]
				if _loading and it[0] == ("marine" if MarineDirector.on else ("campaign" if CampaignDirector.on else "free")):
					label = "LOADING..."
				elif it[0] == "aircraft":
					label = AircraftDef.display_name_of(GameSettings.aircraft())
				elif it[0] == "weather":
					label = "WEATHER: " + WeatherDef.display_name(GameSettings.weather())
				elif it[0] == "time":
					label = "TIME: " + TimeOfDay.display_name(GameSettings.time_of_day())
				buttons.append([it[0], label,
					Rect2(col.position.x, top + i * (h + gap), col.size.x, h), it[2]])
		"settings":
			_layout_settings()
		"credits":
			var p := _panel_rect()
			buttons.append(["back", "BACK", Rect2(p.end.x - 200.0 - 28.0, p.position.y + 30.0, 200.0, 60.0), true])


func _panel_rect() -> Rect2:
	var w := clampf(size.x * 0.6, 640.0, 980.0)
	var h := size.y * 0.88
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


## Settings rows: 0 title, 1-4 volumes, 5 vibration, 6 fuel use, 7 AI wingmen, 8 graphics,
## 9 battery saver, 10 back.
func _settings_row(i: int) -> Rect2:
	var p := _panel_rect()
	var pad := 28.0
	var rh := (p.size.y - pad * 2.0) / 11.0
	return Rect2(p.position.x + pad, p.position.y + pad + rh * i, p.size.x - pad * 2.0, rh)


func _layout_settings() -> void:
	_bar_rects.clear()
	var bh := minf(clampf(size.y * 0.08, 48.0, 62.0), _settings_row(1).size.y * 0.84)
	for i in GameSettings.VOLUMES.size():
		var id: String = GameSettings.VOLUMES[i][0]
		var row := _settings_row(1 + i)
		var y := row.position.y + (row.size.y - bh) * 0.5
		var x0 := row.position.x + row.size.x * 0.36
		var x1 := row.end.x - bh - 70.0
		buttons.append(["down_" + id, "-", Rect2(x0, y, bh, bh), false])
		buttons.append(["up_" + id, "+", Rect2(x1, y, bh, bh), false])
		_bar_rects[id] = Rect2(x0 + bh + 16.0, y + bh * 0.3, x1 - x0 - bh - 32.0, bh * 0.4)
	var vr := _settings_row(5)
	buttons.append(["haptics", "ON" if _haptics else "OFF",
		Rect2(vr.position.x + vr.size.x * 0.36, vr.position.y + (vr.size.y - bh) * 0.5, 160.0, bh), _haptics])
	buttons.append(["haptics_test", "TEST",
		Rect2(vr.position.x + vr.size.x * 0.36 + 176.0, vr.position.y + (vr.size.y - bh) * 0.5, 140.0, bh), false])
	var fr := _settings_row(6)
	buttons.append(["fuel", FuelPlan.NAMES[GameSettings.fuel()],
		Rect2(fr.position.x + fr.size.x * 0.36, fr.position.y + (fr.size.y - bh) * 0.5, 220.0, bh), GameSettings.fuel() != "off"])
	var wr := _settings_row(7)
	buttons.append(["wingmen", "NONE" if GameSettings.wingmen == 0 else str(GameSettings.wingmen),
		Rect2(wr.position.x + wr.size.x * 0.36, wr.position.y + (wr.size.y - bh) * 0.5, 160.0, bh), GameSettings.wingmen > 0])
	buttons.append(["wing_aircraft", "AIRCRAFT",
		Rect2(wr.position.x + wr.size.x * 0.36 + 176.0, wr.position.y + (wr.size.y - bh) * 0.5, 200.0, bh), false])
	var gr := _settings_row(8)
	buttons.append(["graphics", GraphicsQuality.NAMES[GameSettings.graphics()],
		Rect2(gr.position.x + gr.size.x * 0.36, gr.position.y + (gr.size.y - bh) * 0.5, 200.0, bh), true])
	buttons.append(["fps", "FPS " + ("ON" if GameSettings.show_fps else "OFF"),
		Rect2(gr.position.x + gr.size.x * 0.36 + 216.0, gr.position.y + (gr.size.y - bh) * 0.5, 150.0, bh), GameSettings.show_fps])
	var sr := _settings_row(9)
	buttons.append(["battery", BatterySaver.NAMES[GameSettings.battery()],
		Rect2(sr.position.x + sr.size.x * 0.36, sr.position.y + (sr.size.y - bh) * 0.5, 200.0, bh), GameSettings.battery() != "off"])
	var br := _settings_row(10)
	var back_h := minf(64.0, br.size.y * 0.9)
	buttons.append(["back", "BACK", Rect2(br.end.x - 240.0, br.position.y + (br.size.y - back_h) * 0.5, 240.0, back_h), true])


# --- actions ---------------------------------------------------------------------------------
func _on_pressed(id: String) -> void:
	if _loading:
		return
	match id:
		"start":
			screen = "main"
		"marine":
			screen = "marine"
			marine_menu.open()
		"missions", "training":
			MarineDirector.on = false
			MissionMenu.training = id == "training"
			get_tree().change_scene_to_file(MISSIONS_SCENE)
		"campaign":
			CampaignDirector.state = CampaignDirector.load_or_new()
			screen = "campaign"
			campaign_map.open(CampaignDirector.state)
		"free":
			MissionDirector.selected = ""
			CampaignDirector.on = false
			MarineDirector.on = false
			_loading = true
			await get_tree().process_frame    # show LOADING before the valley is built
			await get_tree().process_frame
			get_tree().change_scene_to_file(GAME_SCENE)
		"tilt":
			screen = "tilt"
			setup.visible = true
			setup.open_calibration(true)
			if not setup.tilt_enabled:
				setup.set_tilt(true)
			setup.recentre()
		"settings":
			GameSettings.ensure_loaded()
			_haptics = GameSettings.haptics_enabled()
			_phone_status = Haptics.phone_status()
			screen = "settings"
		"credits":
			screen = "credits"
		"coop":
			MarineDirector.on = false
			screen = "coop"
			coop.open()
		"aircraft":
			screen = "aircraft"
			picker.open()
		"weather":
			GameSettings.set_weather(WeatherDef.next(GameSettings.weather()))
		"time":
			GameSettings.set_time_of_day(TimeOfDay.next(GameSettings.time_of_day()))
		"back":
			_close_settings()
			screen = "main"
		"haptics":
			_haptics = not _haptics
			GameSettings.set_haptics(_haptics)
			setup.haptics_enabled = _haptics
			if _haptics:
				Haptics.buzz(250, 1.0)
		"fuel":
			var i := FuelPlan.ORDER.find(GameSettings.fuel())
			GameSettings.set_fuel(FuelPlan.ORDER[(i + 1) % FuelPlan.ORDER.size()])
		"wingmen":
			GameSettings.wingmen = (GameSettings.wingmen + 1) % 4
		"wing_aircraft":
			screen = "wingmen"
			wing_picker.open()
		"graphics":
			GameSettings.set_graphics(GraphicsQuality.next(GameSettings.graphics()))
		"fps":
			GameSettings.show_fps = not GameSettings.show_fps
		"battery":
			var bi := BatterySaver.ORDER.find(GameSettings.battery())
			GameSettings.set_battery(BatterySaver.ORDER[(bi + 1) % BatterySaver.ORDER.size()])
		"haptics_test":
			Haptics.buzz(400, 1.0)
			_phone_status = Haptics.phone_status()
			if _phone_status == "" and OS.has_feature("android"):
				# say which way it went, so a still phone can be reported precisely
				_phone_status = "test sent as media vibration" if Haptics.route == "media" \
					else "test sent the old way (Godot vibrate)"
		_:
			if id.begins_with("down_") or id.begins_with("up_"):
				var vid := id.get_slice("_", 1)
				var step := 0.1 if id.begins_with("up_") else -0.1
				GameSettings.set_volume(vid, GameSettings.volume[vid] + step)


# --- drawing ---------------------------------------------------------------------------------
func _paint() -> void:
	# darken the left side under the menu, and the bottom edge, so text reads over the sky
	var k := smoothstep(0.0, 1.0, _anim)
	var shade := Color(0.02, 0.03, 0.04)
	if k > 0.0:
		var solid := _menu_column().end.x + size.x * 0.02
		var edge := solid + size.x * 0.12
		draw_rect(Rect2(0, 0, solid, size.y), Color(shade, 0.72 * k))
		_gradient(Rect2(solid, 0, edge - solid, size.y), Color(shade, 0.72 * k), Color(shade, 0.0), true)
	if k < 1.0:
		_gradient(Rect2(0, size.y * 0.72, size.x, size.y * 0.28), Color(shade, 0.0), Color(shade, 0.6 * (1.0 - k)), false)

	if screen != "settings" and screen != "credits" and screen != "tilt" and screen != "coop" and screen != "aircraft" and screen != "campaign" and screen != "wingmen" and screen != "marine" and _logo:
		draw_texture_rect(_logo, _logo_rect(), false)

	match screen:
		"title":
			var a := 0.55 + 0.45 * sin(_t * 3.0)
			text_centered(size.x * 0.5, size.y * 0.9, "TAP TO START", 34, Color(AMBER, a), 6)
		"settings":
			_paint_settings()
		"credits":
			_paint_credits()


## A rect filled with a gradient from `a` to `b`, left to right or top to bottom.
func _gradient(r: Rect2, a: Color, b: Color, horizontal: bool) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var cols := PackedColorArray([a, b, b, a]) if horizontal else PackedColorArray([a, a, b, b])
	draw_polygon(pts, cols)


func _paint_panel(title: String) -> Rect2:
	var p := _panel_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.04, 0.55))
	draw_rect(p, Color(0.06, 0.08, 0.07, 0.94))
	draw_rect(p, Color(AMBER, 0.6), false, 2.0)
	draw_rect(Rect2(p.position, Vector2(p.size.x, 6.0)), AMBER)
	text(p.position + Vector2(28.0, 62.0), title, 40, AMBER)
	return p


func _paint_settings() -> void:
	_paint_panel("SETTINGS")
	for i in GameSettings.VOLUMES.size():
		var v: Array = GameSettings.VOLUMES[i]
		var row := _settings_row(1 + i)
		text(Vector2(row.position.x, row.get_center().y + 9.0), v[1], 26)
		var r: Rect2 = _bar_rects[v[0]]
		var lin: float = GameSettings.volume[v[0]]
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(r.position, Vector2(r.size.x * lin, r.size.y)), Color(AMBER, 0.85))
		for q in range(1, 10):
			var x := r.position.x + r.size.x * q / 10.0
			draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + r.size.y * 0.3), Color(1, 1, 1, 0.25), 1.0)
		draw_rect(r, Color(1, 1, 1, 0.4), false, 1.5)
		text(Vector2(row.end.x - 58.0, row.get_center().y + 9.0), "OFF" if lin <= 0.001 else "%d%%" % roundi(lin * 100.0), 24,
			DIM if lin <= 0.001 else INK)
	var vr := _settings_row(5)
	text(Vector2(vr.position.x, vr.get_center().y + 9.0), "VIBRATION", 26)
	text(Vector2(vr.position.x + vr.size.x * 0.36 + 336.0, vr.get_center().y + 8.0), "landings, guns, hits", 21, DIM)
	var fr := _settings_row(6)
	text(Vector2(fr.position.x, fr.get_center().y + 9.0), "FUEL USE", 26)
	var fuel_hint := {"game": "tanks last 10-25 minutes", "realistic": "real burn rate, hours", "off": "tanks never run dry"}
	text(Vector2(fr.position.x + fr.size.x * 0.36 + 236.0, fr.get_center().y + 8.0), fuel_hint[GameSettings.fuel()], 21, DIM)
	var wr := _settings_row(7)
	text(Vector2(wr.position.x, wr.get_center().y + 9.0), "AI WINGMEN", 26)
	text(Vector2(wr.position.x + wr.size.x * 0.36 + 392.0, wr.get_center().y + 8.0), "pick their helicopters", 21, DIM)
	var gr := _settings_row(8)
	text(Vector2(gr.position.x, gr.get_center().y + 9.0), "GRAPHICS", 26)
	text(Vector2(gr.position.x + gr.size.x * 0.36 + 382.0, gr.get_center().y + 8.0), GraphicsQuality.HINTS[GameSettings.graphics()], 21, DIM)
	var sr := _settings_row(9)
	text(Vector2(sr.position.x, sr.get_center().y + 9.0), "BATTERY SAVER", 26)
	var hint: String = BatterySaver.HINTS[GameSettings.battery()]
	if GameSettings.battery() == "auto":
		hint += " (now ON)" if BatterySaver.phone_saver else " (now OFF)"
	text(Vector2(sr.position.x + sr.size.x * 0.36 + 216.0, sr.get_center().y + 8.0), hint, 21, DIM)
	if _phone_status != "":    # why the phone may stay silent, under the switch, clear of BACK
		var br := _settings_row(10)
		text(Vector2(vr.position.x, br.position.y + 22.0), _phone_status.to_upper(), 21, AMBER)


func _paint_credits() -> void:
	var p := _paint_panel("CREDITS")
	var y := p.position.y + 96.0
	var w := p.size.x - 56.0
	for c in CREDITS:
		text(Vector2(p.position.x + 28.0, y + 20.0), c[0], 19, AMBER)
		y = paragraph(Vector2(p.position.x + 28.0, y + 46.0), c[1], w, 21) + 2.0

