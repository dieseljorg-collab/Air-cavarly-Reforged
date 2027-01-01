class_name TitleScreen
extends MenuCanvas
## The game's first screen, over the TitleBackdrop: the logo and TAP TO START, then the main
## menu (missions, training, free flight, tilt setup, settings, credits). Android's back button steps
## back one screen; on the title it closes the app.

const SCENE := "res://scenes/title.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const MISSIONS_SCENE := "res://scenes/menu.tscn"
const LOGO_PATH := "res://assets/ui/logo.png"

## The game modes, as cards: id, name, what it is. The first is the big amber one.
const MODES := [
	["defense", "DEFENSE", "Fulda Gap 1988: hold the line against the Soviet Army"],
	["campaign", "CAMPAIGN", "Take the map back, town by town"],
	["missions", "MISSIONS", "Reconnaissance and night raids"],
	["marine", "MARINE", "Ride in the back and fight on foot"],
	["free", "FREE FLIGHT", "The whole map, no orders"],
	["coop", "CO-OP", "Fly with friends, Wi-Fi or online"],
	["training", "TRAINING", "Learn to fly in five lessons"],
]
## Along the top right.
const TOOLS := [["jet", "A-10 COCKPIT"], ["tilt", "TILT SETUP"], ["settings", "SETTINGS"], ["credits", "CREDITS"]]

const CREDITS := [
	["AERIAL ASSAULT", "An original helicopter game for Android."],
	["ENGINE", "Made with the Godot Engine (godotengine.org), MIT licence. Godot Engine contributors and Juan Linietsky, Ariel Manzur."],
	["TYPE", "Saira Condensed by Omnibus-Type, and Russo One by Jovanny Lemonad, both SIL Open Font Licence 1.1."],
	["SOUND", "Every sound is synthesised for this game; see audio/LICENSE.md."],
	["AH-64 MODEL", "Based on \"Boeing AH-64D Apache Combat Helicopter\" by Muhamad Mirza Arrafi (sketchfab.com/nazidefenseforceofficial), CC BY 4.0. Scaled and split into moving parts for the game."],
	["GAZELLE MODEL", "Based on \"SA.342M Gazelle\" by Jeyhun1985 (sketchfab.com/Jeyhun1985), CC BY 4.0. Rotors, doors and cockpit reworked for the game."],
	["LITTLE BIRD MODEL", "Based on \"MH-6 Little Bird [Low Poly]\" by Muhamad Mirza Arrafi (sketchfab.com/MirzaArrafiERV_45), CC BY 4.0. Rebuilt for the game: rotors split and animated, the model's own cockpit with new pilots, AH-6 weapons and MH-6 benches added."],
	["T-72 MODEL", "Based on \"T-72M1\" by ballbusta (sketchfab.com/ballbusta), CC BY 4.0. Reduced for phones, painted, turret, gun and wheels split off."],
	["SCUD MODEL", "Based on \"Textured Scud Launcher\" by Stellarstro (sketchfab.com/stellarstro), CC BY 4.0. Reduced for phones, repainted, wheels and missile cradle split off."],
	["MI-2 MODEL", "Based on \"Mil Mi 2 Hopelite\" by helijah, Emmanuel Barangeur (sketchfab.com/helijah), Sketchfab Standard licence. Armed as the Mi-2URN for the game. The model may not be extracted from the game or reused on its own."],
	["FULDA GAP MAP", "Roads, towns, rivers and woods: © OpenStreetMap contributors (openstreetmap.org/copyright), Open Database Licence, by way of the Overture Maps Foundation. Land cover: © ESA WorldCover project, CC BY 4.0. Heights: Terrain Tiles on AWS (Mapzen, Tilezen; EU-DEM produced using Copernicus data and information funded by the European Union; SRTM courtesy of the U.S. Geological Survey). Changed for the game to look like 1988."],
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
var _bar_drag := ""            # the volume bar under the finger
var _campaign_line := ""       # how the saved campaign stands, on its card
var coop: CoopMenu
var picker: AircraftPicker
var wing_picker: WingmanPicker
var campaign_map: CampaignMap
var marine_menu: MarineMenu
var practice: PracticePanel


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
	_read_campaign()
	CrashPanel.show_if_needed(self)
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
	picker.airframes = true
	picker.live = backdrop != null
	picker.pressed.connect(func(id: String) -> void:
		if id != "close" and not id.begins_with("pick:"):
			return                                   # he is still looking round
		if id.begins_with("pick:"):
			GameSettings.set_aircraft(id.substr(5))
		picker.visible = false
		screen = "main"
		if id.begins_with("pick:") and AirframeLog.current().summary(id.substr(5)) != "":
			var look := AirframePanel.show_over(self, id.substr(5))
			look.only_look = true
			look.pressed.connect(func(b: String) -> void:
				if b == "other":
					_pick_aircraft()))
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
	practice = PracticePanel.new()
	practice.visible = false
	practice.pressed.connect(func(id: String) -> void:
		if id == "close":
			practice.visible = false
			screen = "main")
	add_child(practice)
	if open_coop or NetSession.session().active:
		open_coop = false
		screen = "coop"
		_anim = 1.0
		coop.open.call_deferred()


## How the saved campaign stands, for its card.
func _read_campaign() -> void:
	_campaign_line = "Take the towns round Fulda back, one by one"
	var saved := CampaignState.load_or_null(GermanyBattle.SITES)
	if saved and saved.clock > 0.0:
		_campaign_line = "Won: the towns round Fulda are free" if saved.won \
			else "Round Fulda: %d of %d positions held" % [saved.held(), saved.total()]


func _process(dt: float) -> void:
	AirframeLog.current().tick()
	_t += dt
	_anim = move_toward(_anim, 0.0 if screen == "title" else 1.0, dt * 2.5)
	if backdrop:
		backdrop.focus = 0.0 if screen == "title" else 1.0
		# while he chooses, the one he is looking at
		backdrop.show_aircraft(picker.looking if screen == "aircraft" else GameSettings.aircraft())
		picker.loading = not backdrop.is_showing(picker.looking)
	super(dt)


func _input(event: InputEvent) -> void:
	if screen == "tilt" or screen == "coop" or screen == "aircraft" or screen == "campaign" or screen == "wingmen" or screen == "marine" or screen == "layout" or screen == "practice":
		return    # the tilt setup / co-op / helicopter panel has the screen
	var d := event as InputEventScreenDrag
	if d and _bar_drag != "" and screen == "settings":
		_set_bar(d.position.x)
		get_viewport().set_input_as_handled()
		return
	var t := event as InputEventScreenTouch
	if t and not t.pressed:
		_bar_drag = ""
	if screen == "settings" and t and t.pressed:
		for id in _bar_rects:
			if (_bar_rects[id] as Rect2).grow(14.0).has_point(t.position):
				_bar_drag = id
				_set_bar(t.position.x)
				get_viewport().set_input_as_handled()
				return
	super(event)


## The finger on a volume bar, at screen x: 0 % at the left end, 100 % at the right.
func _set_bar(x: float) -> void:
	var r: Rect2 = _bar_rects[_bar_drag]
	GameSettings.set_volume(_bar_drag, clampf((x - r.position.x) / r.size.x, 0.0, 1.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## Android back: one screen back; from the title, leave the game.
func go_back() -> void:
	if AirframePanel.is_over(self):
		return                       # it closes itself
	match screen:
		"tilt": setup.open_calibration(false)
		"coop": coop.go_back()
		"aircraft": picker.visible = false; screen = "main"
		"wingmen": _wing_back()
		"campaign": campaign_map.visible = false; screen = "main"
		"marine": marine_menu.visible = false; screen = "main"
		"practice": practice.visible = false; screen = "main"
		"settings", "credits": _close_settings(); screen = "main"
		"main": screen = "title"
		"title": get_tree().quit()


## BACK on the wingmen panel: from a wingman's aircraft list to the wingmen, then to SETTINGS.
func _wing_back() -> void:
	if wing_picker.back():
		wing_picker.visible = false
		screen = "settings"


func _pick_aircraft() -> void:
	screen = "aircraft"
	picker.open()


## The aircraft is worn or still in the workshop: asks first, then `go`. False: just go.
func _ask_first(go: Callable) -> bool:
	return AirframePanel.ask(self, GameSettings.aircraft(), go, _pick_aircraft)


## CONTINUE / START / NEW CAMPAIGN on the campaign map.
func _start_campaign(fresh: bool, asked := false) -> void:
	if not asked:
		campaign_map.visible = false
		screen = "main"
		if _ask_first(_start_campaign.bind(fresh, true)):
			return
	if fresh:
		CampaignState.erase_save()
		CampaignDirector.state = CampaignState.fresh(GermanyBattle.SITES)
		CampaignDirector.state.save()
	MissionDirector.selected = ""
	MarineDirector.on = false
	DefenseDirector.on = false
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
			MarineDirector.insert_mode = {"land": "rope", "rope": "para", "para": "land"}[MarineDirector.insert_mode]
		"close":
			marine_menu.visible = false
			screen = "main"
		"start":
			MissionDirector.selected = ""
			CampaignDirector.on = false
			DefenseDirector.on = false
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
func _margin() -> float:
	return maxf(size.x * 0.035, 44.0)      # clear of rounded corners and the camera hole


func _logo_rect() -> Rect2:
	if _logo == null:
		return Rect2()
	var aspect := float(_logo.get_height()) / _logo.get_width()
	# title: big and centred in the upper part; menu: top left, over the cards
	var w_title := minf(size.x * 0.66, size.y * 0.46 / aspect)
	var r_title := Rect2((size.x - w_title) * 0.5, size.y * 0.05, w_title, w_title * aspect)
	var w_menu := 430.0
	var r_menu := Rect2(_margin() - 14.0, 14.0, w_menu, w_menu * aspect)
	var k := smoothstep(0.0, 1.0, _anim)
	return Rect2(r_title.position.lerp(r_menu.position, k), r_title.size.lerp(r_menu.size, k))


## The mode cards' area, under the logo on the left.
func _cards_rect() -> Rect2:
	var top := 160.0
	var h := minf(size.y - top - 32.0, 640.0)
	return Rect2(_margin(), top + (size.y - top - 32.0 - h) * 0.5, clampf(size.x * 0.46, 620.0, 860.0), h)


func _layout() -> void:
	match screen:
		"title":
			buttons.append(["start", "", Rect2(Vector2.ZERO, size), false, true])
		"main":
			_layout_main()
		"settings":
			_layout_settings()
		"credits":
			_layout_credits()


## Cards and cells are drawn by _paint_main; here only their tap areas (hidden buttons).
func _layout_main() -> void:
	var gap := 14.0
	var c := _cards_rect()
	var cw := (c.size.x - gap) * 0.5
	var ch := (c.size.y - gap * 3.0) / 4.0
	buttons.append([MODES[0][0], "", Rect2(c.position, Vector2(c.size.x, ch)), true, true])
	for i in range(1, MODES.size()):
		var row := (i + 1) / 2
		buttons.append([MODES[i][0], "", Rect2(c.position.x + ((i + 1) % 2) * (cw + gap), c.position.y + row * (ch + gap), cw, ch), false, true])
	# the flight you are setting up, under the helicopter: aircraft, weather, time
	var x := c.end.x + 36.0
	var w := size.x - _margin() - x
	var h := 92.0
	var y := c.end.y - h
	var side := (w - gap * 2.0) * 0.26
	# who is out there in free flight, in its own row over them
	buttons.append(["enemies", "", Rect2(x, y - h - gap, w, h), false, true])
	buttons.append(["aircraft", "", Rect2(x, y, w - (side + gap) * 2.0, h), false, true])
	buttons.append(["weather", "", Rect2(x + w - side * 2.0 - gap, y, side, h), false, true])
	buttons.append(["time", "", Rect2(x + w - side, y, side, h), false, true])
	var tx := size.x - _margin()
	for i in range(TOOLS.size() - 1, -1, -1):
		var tw := 178.0
		tx -= tw
		buttons.append([TOOLS[i][0], "", Rect2(tx, 28.0, tw, 58.0), false, true])
		tx -= gap


func _panel_rect() -> Rect2:
	var w := clampf(size.x * 0.6, 640.0, 980.0)
	var h := size.y * 0.88
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


## Settings rows: 0 title and BACK, 1-4 volumes, 5 vibration, 6 fuel use, 7 AI wingmen,
## 8 graphics, 9 battery saver, 10 button layout.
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
	var lr := _settings_row(10)
	buttons.append(["layout", "EDIT",
		Rect2(lr.position.x + lr.size.x * 0.36, lr.position.y + (lr.size.y - bh) * 0.5, 200.0, bh), false])
	_back_button()


## BACK, in the same place on every panel: its top right corner.
func _back_button() -> void:
	var p := _panel_rect()
	buttons.append(["back", "BACK", Rect2(p.end.x - 180.0 - 24.0, p.position.y + 20.0, 180.0, 58.0), false])


func _layout_credits() -> void:
	_back_button()
	var p := _panel_rect()
	list_rect = Rect2(p.position.x + 28.0, p.position.y + 96.0, p.size.x - 56.0, p.size.y - 96.0 - 24.0)
	list_height = 0.0
	for c in CREDITS:
		list_height += _credit_h(c[1])


func _credit_h(s: String) -> float:
	return 52.0 + font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, list_rect.size.x - 24.0, 22).y


func _paint_list(ci: Control) -> void:
	var y := list_top()
	for c in CREDITS:
		var h := _credit_h(c[1])
		if y + h > list_rect.position.y and y < list_rect.end.y:
			ci.draw_string(font, Vector2(list_rect.position.x, y + 20.0), c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, AMBER)
			ci.draw_multiline_string(font, Vector2(list_rect.position.x, y + 46.0), c[1], HORIZONTAL_ALIGNMENT_LEFT, list_rect.size.x - 24.0, 22, -1, INK)
		y += h


# --- actions ---------------------------------------------------------------------------------
func _on_pressed(id: String, asked := false) -> void:
	if _loading:
		return
	match id:
		"start":
			screen = "main"
		"marine":
			if MapLayout.peaceful():
				return
			screen = "marine"
			marine_menu.open()
		"missions", "training":
			MarineDirector.on = false
			DefenseDirector.on = false
			MissionMenu.training = id == "training"
			get_tree().change_scene_to_file(MISSIONS_SCENE)
		"campaign":
			if MapLayout.peaceful():
				return
			CampaignDirector.state = CampaignDirector.load_or_new()
			screen = "campaign"
			campaign_map.open(CampaignDirector.state)
		"free", "defense":
			var stand_in: bool = id == "defense" and GameSettings.aircraft() in DefenseDirector.NOT_HERE
			if not asked and not stand_in and _ask_first(_on_pressed.bind(id, true)):
				return
			MissionDirector.selected = ""
			DefenseDirector.on = id == "defense"
			CampaignDirector.on = false
			MarineDirector.on = false
			_loading = true
			await get_tree().process_frame    # show LOADING before the map is built
			await get_tree().process_frame
			get_tree().change_scene_to_file(GAME_SCENE)
		"jet":
			_loading = true
			A10Loader.press()
			await get_tree().process_frame    # show LOADING first
			await get_tree().process_frame
			get_tree().change_scene_to_file(A10Scene.SCENE)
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
			scroll = 0.0
			screen = "credits"
		"coop":
			MarineDirector.on = false
			DefenseDirector.on = false
			screen = "coop"
			coop.open()
		"aircraft":
			_pick_aircraft()
		"enemies":
			screen = "practice"
			practice.open()
		"weather":
			GameSettings.set_weather(WeatherDef.next(GameSettings.weather()))
		"time":
			GameSettings.set_time_of_day(TimeOfDay.next(GameSettings.time_of_day()))
		"back":
			_close_settings()
			screen = "main"
		"layout":
			var e := LayoutEditor.new()
			e.closed.connect(func() -> void:
				e.queue_free()
				screen = "settings")
			add_child(e)
			screen = "layout"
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
		var solid := _cards_rect().end.x
		var edge := solid + size.x * 0.24
		draw_rect(Rect2(0, 0, solid, size.y), Color(shade, 0.6 * k))
		_gradient(Rect2(solid, 0, edge - solid, size.y), Color(shade, 0.6 * k), Color(shade, 0.0), true)
	if k < 1.0:
		_gradient(Rect2(0, size.y * 0.72, size.x, size.y * 0.28), Color(shade, 0.0), Color(shade, 0.6 * (1.0 - k)), false)

	if screen != "settings" and screen != "credits" and screen != "tilt" and screen != "coop" and screen != "aircraft" and screen != "campaign" and screen != "wingmen" and screen != "marine" and screen != "layout" and screen != "practice" and _logo:
		draw_texture_rect(_logo, _logo_rect(), false)

	match screen:
		"title":
			var a := 0.7 + 0.3 * sin(_t * 3.0)
			text_centered(size.x * 0.5, size.y * 0.92, "TAP TO START", 40, Color(INK, a), 8)
		"main":
			_paint_main(k)
		"settings":
			_paint_settings()
		"credits":
			_paint_credits()


func _paint_main(k: float) -> void:
	for b in buttons:
		var id: String = b[0]
		var r: Rect2 = b[2]
		var held := _down == id
		for m in MODES:
			if m[0] == id:
				_paint_card(m, r, b[3], held, k)
		for t in TOOLS:
			if t[0] == id:
				box(self, r, Color(0.05, 0.065, 0.065, 0.9 if held else 0.66), Color(1, 1, 1, 0.5 if held else 0.22), 2, 12)
				icon(id, Vector2(r.position.x + 31.0, r.get_center().y), 25.0, AMBER)
				var fs := fit_size(t[1], 23, r.size.x - 66.0)
				text(Vector2(r.position.x + 56.0, r.get_center().y + fs * 0.35), t[1], fs)
		match id:
			"aircraft": _paint_cell(r, _aircraft_line(), AircraftDef.display_name_of(GameSettings.aircraft()), held, true)
			"enemies": _paint_cell(r, "FREE FLIGHT: ENEMIES", _enemies_line(), held, true)
			"weather": _paint_cell(r, "WEATHER", WeatherDef.display_name(GameSettings.weather()), held, false)
			"time": _paint_cell(r, "TIME", TimeOfDay.display_name(GameSettings.time_of_day()), held, false)


func _enemies_line() -> String:
	var out := "ROUND THE MAP" if GameSettings.enemies() else ""
	if not GameSettings.practice.is_empty():
		out += (" + " if out != "" else "") + PracticeDefs.names(GameSettings.practice)
	return out if out != "" else "NONE"


## What stands over the helicopter's name: also how the last flight left it.
func _aircraft_line() -> String:
	var how := AirframeLog.current().summary(GameSettings.aircraft())
	return ("YOUR AIRCRAFT" if AircraftDef.by_id(GameSettings.aircraft()).plane else "YOUR HELICOPTER") + (": " + how if how != "" else "")


## A mode card: icon, name, one line about it. The primary one is amber.
func _paint_card(m: Array, r: Rect2, primary: bool, held: bool, k: float) -> void:
	r.position.x -= (1.0 - k) * 60.0      # they slide in from the title
	var ink := Color(0.09, 0.07, 0.04) if primary else INK
	var bg := Color(0.98, 0.72, 0.24, 0.97) if primary else Color(0.06, 0.075, 0.075, 0.8)
	box(self, r, bg.lightened(0.18) if held else bg, Color(1.0, 0.9, 0.6) if primary else Color(1, 1, 1, 0.5 if held else 0.2), 2, 16)
	var s := clampf(r.size.y * 0.27, 32.0, 52.0)
	icon(m[0], Vector2(r.end.x - 20.0 - s * 0.5, r.position.y + 14.0 + s * 0.5), s, ink if primary else AMBER)
	var line: String = m[2]
	if m[0] == "campaign" and _campaign_line != "":
		line = _campaign_line
	var loading: bool = _loading and m[0] == ("defense" if DefenseDirector.on else "marine" if MarineDirector.on else ("campaign" if CampaignDirector.on else "free"))
	var fs := int(clampf(r.size.y * 0.24, 32.0, 46.0))
	text(Vector2(r.position.x + 24.0, r.end.y - 50.0), "LOADING..." if loading else m[1], fs, ink)
	text(Vector2(r.position.x + 24.0, r.end.y - 22.0), line, fit_size(line, 21, r.size.x - 44.0), Color(ink, 0.8) if primary else DIM)


## A setting under the helicopter: small name over its value. Tap to change it.
func _paint_cell(r: Rect2, what: String, value: String, held: bool, opens: bool) -> void:
	box(self, r, Color(0.05, 0.065, 0.065, 0.92 if held else 0.76), Color(1, 1, 1, 0.5 if held else 0.22), 2, 14)
	text(r.position + Vector2(20.0, 32.0), what, fit_size(what, 19, r.size.x - 32.0), AMBER)
	var fs := fit_size(value, 32, r.size.x - (74.0 if opens else 36.0))
	text(r.position + Vector2(20.0, 72.0), value, fs)
	if opens:
		var c := Vector2(r.end.x - 28.0, r.get_center().y)
		draw_polyline(PackedVector2Array([c + Vector2(-6, -11), c + Vector2(5, 0), c + Vector2(-6, 11)]), AMBER, 4.0, true)


## A rect filled with a gradient from `a` to `b`, left to right or top to bottom.
func _gradient(r: Rect2, a: Color, b: Color, horizontal: bool) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var cols := PackedColorArray([a, b, b, a]) if horizontal else PackedColorArray([a, a, b, b])
	draw_polygon(pts, cols)


func _paint_panel(title: String) -> Rect2:
	var p := _panel_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.04, 0.55))
	panel(p, title)
	return p


func _paint_settings() -> void:
	_paint_panel("SETTINGS")
	for i in GameSettings.VOLUMES.size():
		var v: Array = GameSettings.VOLUMES[i]
		var row := _settings_row(1 + i)
		text(Vector2(row.position.x, row.get_center().y + 9.0), v[1], 26)
		var r: Rect2 = _bar_rects[v[0]]
		var lin: float = GameSettings.volume[v[0]]
		var track := Rect2(r.position.x, r.get_center().y - 5.0, r.size.x, 10.0)
		box(self, track, Color(1, 1, 1, 0.16), Color(0, 0, 0, 0), 0, 5)
		if lin > 0.01:
			box(self, Rect2(track.position, Vector2(maxf(10.0, r.size.x * lin), 10.0)), AMBER, Color(0, 0, 0, 0), 0, 5)
		var knob := Vector2(r.position.x + r.size.x * lin, r.get_center().y)
		draw_circle(knob, 15.0, Color(0, 0, 0, 0.4), true, -1.0, true)
		draw_circle(knob, 13.0, INK, true, -1.0, true)
		text(Vector2(row.end.x - 58.0, row.get_center().y + 9.0), "OFF" if lin <= 0.001 else "%d%%" % roundi(lin * 100.0), 24,
			DIM if lin <= 0.001 else INK)
	var vr := _settings_row(5)
	text(Vector2(vr.position.x, vr.get_center().y + 9.0), "VIBRATION", 26)
	# or why the phone may stay silent
	var buzz := "landings, guns, hits" if _phone_status == "" else _phone_status
	var bx := vr.position.x + vr.size.x * 0.36 + 336.0
	text(Vector2(bx, vr.get_center().y + 8.0), buzz, fit_size(buzz, 21, vr.end.x - bx), DIM if _phone_status == "" else AMBER)
	var fr := _settings_row(6)
	text(Vector2(fr.position.x, fr.get_center().y + 9.0), "FUEL USE", 26)
	var fuel_hint := {"game": "tanks last 10-25 minutes", "realistic": "real burn rate, hours", "off": "tanks never run dry"}
	text(Vector2(fr.position.x + fr.size.x * 0.36 + 236.0, fr.get_center().y + 8.0), fuel_hint[GameSettings.fuel()], 21, DIM)
	var wr := _settings_row(7)
	text(Vector2(wr.position.x, wr.get_center().y + 9.0), "AI WINGMEN", 26)
	text(Vector2(wr.position.x + wr.size.x * 0.36 + 392.0, wr.get_center().y + 8.0), "pick their helicopters", 21, DIM)
	var gr := _settings_row(8)
	text(Vector2(gr.position.x, gr.get_center().y + 9.0), "GRAPHICS", 26)
	text(Vector2(gr.position.x + gr.size.x * 0.36 + 382.0, gr.get_center().y + 8.0), GraphicsQuality.HINTS[GameSettings.graphics()]
			+ (", lowered to keep up" if FramePace.level > 0 and GameSettings.graphics() != "high" else ""), 21, DIM)
	var sr := _settings_row(9)
	text(Vector2(sr.position.x, sr.get_center().y + 9.0), "BATTERY SAVER", 26)
	var hint: String = BatterySaver.HINTS[GameSettings.battery()]
	if GameSettings.battery() == "auto":
		hint += " (now ON)" if BatterySaver.phone_saver else " (now OFF)"
	text(Vector2(sr.position.x + sr.size.x * 0.36 + 216.0, sr.get_center().y + 8.0), hint, 21, DIM)
	var lr := _settings_row(10)
	text(Vector2(lr.position.x, lr.get_center().y + 9.0), "BUTTON LAYOUT", 26)
	text(Vector2(lr.position.x + lr.size.x * 0.36 + 216.0, lr.get_center().y + 8.0), "move, resize or hide the flight buttons", 21, DIM)


func _paint_credits() -> void:
	_paint_panel("CREDITS")

