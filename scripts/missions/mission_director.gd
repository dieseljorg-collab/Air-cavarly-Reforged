class_name MissionDirector
extends Node3D
## Runs the chosen mission in the game world: sets the battlefield up from the mission's
## definition, feeds MissionLogic, puts a beacon on the current objective, shows the objective
## panel and, when it is over, the debrief. Free flight (no mission chosen) does nothing here.
##
## The game world is what MissionLogic asks about (see the `world` contract there); this node
## answers from the helicopter and the battlefield.

## The mission picked in the menu; "" is free flight. Static so it survives a scene change.
static var selected := ""

const END_DELAY := 3.0           # seconds between the end of a mission and the debrief

var mission: Dictionary
var logic: MissionLogic
var heli: Helicopter
var battle: Battlefield
var controls: TouchControls

var medevac_sites: Array[MedevacSite] = []   # mission Golden Hour
var _treated := {}               # group -> number treated at the aid station
var _worst_damage := 0.0
var _end_t := -1.0
var _beacon: Node3D
var _beacon_at := Vector2(INF, INF)
var _panel: ObjectivePanel
## Training: the gunnery range's target boards (lesson Gunnery only).
var range_targets: TrainingRange
var _debrief: DebriefScreen
## Reconnaissance (mission key `recon`) only.
var recon: ReconDirector
const LEARN_CLEAR := 2000.0            # m round the base and the mission's places where no ambush waits
## Night raids (mission key `raid`) only.
var raid: RaidDirector


## True when a mission (not free flight) is selected.
static func active() -> bool:
	return selected != "" and not MissionDefs.find(selected).is_empty()


## True when the selected mission is a TRAINING lesson (no enemy aircraft, fixed weather).
static func training() -> bool:
	return active() and MissionDefs.find(selected).get("training", false)


## The weather preset the selected mission is always flown in ("" = the player's WEATHER setting).
static func mission_weather() -> String:
	if not active():
		return ""
	return str(MissionDefs.find(selected).get("weather", ""))


## The time of day the selected mission is flown at ("" = the player's TIME setting).
static func mission_time() -> String:
	if not active():
		return ""
	return str(MissionDefs.find(selected).get("time", ""))


## Where the selected mission starts and ends, when that is not the base (mission key `home`), else INF.
static func home() -> Vector2:
	return MissionDefs.find(selected).get("home", Vector2.INF) if active() else Vector2.INF


## The aircraft mission `m` is flown in: the player's pick `id` if it can do the job (mission key `aircraft`),
## else the mission's stand-in.
static func aircraft_for(m: Dictionary, id: String) -> String:
	var need := str(m.get("aircraft", ""))
	if need == "":
		return id
	var d := AircraftDef.by_id(id)
	var fits := d.available() and not d.plane and id not in DefenseDirector.NOT_HERE
	if need == "sight":
		fits = fits and d.sight_eye != Vector3.INF
	elif need == "lift":
		fits = fits and d.seats.size() >= int(m.get("squad", 0))
	return id if fits else str(m["stand_in"])


## Once the map is chosen, before the world is built: the landing zones the mission adds to it.
static func prepare_map() -> void:
	if not active():
		return
	var zones: Array = MissionDefs.find(selected).get("zones", [])
	if not zones.is_empty():
		MapLayout.LANDING_ZONES = zones + MapLayout.LANDING_ZONES


## Before Battlefield.setup(): the squad aboard, which enemy positions are manned, and the
## friendly teams waiting on the ground. Free flight leaves the battlefield as it is.
static func configure_battle(b: Battlefield) -> void:
	if not active():
		return
	var m := MissionDefs.find(selected)
	b.squad_size = m.get("squad", Battlefield.SQUAD_SIZE)
	b.default_enemies = m.get("default_enemies", true)
	b.friendly_groups = m.get("friendly_groups", []).duplicate(true)


## Set by the world: REPLAY on the pause menu and the debrief.
var replay: ReplayDirector


func _replaying() -> bool:
	return replay != null and replay.playing


func setup(h: Helicopter, b: Battlefield, c: TouchControls, ui_layer: CanvasLayer) -> void:
	heli = h
	battle = b
	controls = c
	process_mode = Node.PROCESS_MODE_ALWAYS       # the debrief runs with the game paused
	_panel = ObjectivePanel.new()
	_panel.director = self
	ui_layer.add_child(_panel)
	_panel.pause_pressed.connect(_open_pause)
	if not active():
		return
	mission = MissionDefs.find(selected)
	logic = MissionLogic.new(mission)
	battle.wounded_treated.connect(func(brains: Array) -> void:
		for s: SoldierBrain in brains:
			var g: String = battle.group_of.get(s.id, "")
			_treated[g] = _treated.get(g, 0) + 1)
	_beacon = _make_beacon()
	add_child(_beacon)
	if mission.has("csar"):
		var cfg: Dictionary = mission["csar"]
		var cs := CsarSite.new()
		cs.name = "CSAR"
		cs.callsign = cfg.get("callsign", "DUSTER 2-1")
		cs.retire_on_pad = false
		add_child(cs)
		cs.setup(battle, heli, controls, cfg["at"], cfg.get("crew", 4), cfg.get("wounded", 2), cfg.get("hunters", 6),
			cfg.get("from", 700.0), cfg.get("bleed", 600.0))
		var rc := get_parent().get_node_or_null("RadioCalls") as RadioCalls
		if rc and rc.hud:
			rc.hud.sources.append(cs.hud_marks)
	if mission.has("range"):
		var rg: Dictionary = mission["range"]
		range_targets = TrainingRange.new()
		range_targets.name = "TrainingRange"
		add_child(range_targets)
		range_targets.build(rg["at"], rg.get("targets", 8), battle.ground_y)
		battle.range_targets = range_targets
	for cfg: Dictionary in mission.get("medevac", []):
		var ms := MedevacSite.new()
		ms.name = "Medevac_" + String(cfg["group"])
		ms.group = cfg["group"]
		ms.callsign = cfg.get("callsign", "WARHORSE 2-3")
		ms.hot_cfg = cfg.get("hot", {})
		add_child(ms)
		ms.setup(battle, heli, cfg.get("kind", "patrol"), cfg["at"], cfg.get("unit", 6), cfg.get("wounded", 2),
			cfg.get("urgent", 1), cfg.get("hunters", 0), cfg.get("from", 600.0))
		medevac_sites.append(ms)
		var rc2 := get_parent().get_node_or_null("RadioCalls") as RadioCalls
		if rc2 and rc2.hud:
			rc2.hud.sources.append(ms.hud_marks)
	if mission.has("home"):
		var base := ForwardBase.new()
		base.name = "ForwardBase"
		add_child(base)
		base.setup(battle, mission["home"], NightWorld.current != null and NightWorld.current.is_dark())
	if mission.has("recon"):
		_setup_recon(ui_layer)
	if mission.has("raid"):
		_setup_raid(ui_layer)
	if mission.has("recon") or mission.has("raid"):
		_setup_learning()
	if controls:
		controls.show_message(mission["name"].to_upper() + ": " + String(logic.active().get("text", "")), 6.0)


## The enemy waits on the ways the player flew in earlier missions and battles, away from what this mission is about.
func _setup_learning() -> void:
	var spots: Array = []
	for o: Dictionary in mission["objectives"]:
		if o.has("at"):
			spots.append(o["at"])
	for k in ["recon", "raid"]:
		for id in ["area", "at", "pickup"]:
			if mission.has(k) and mission[k].has(id):
				spots.append(mission[k][id])
	var learning := EnemyLearning.new()
	learning.name = "EnemyLearning"
	add_child(learning)
	learning.setup(heli, battle, [[home(), LEARN_CLEAR]])
	learning.landings = false                # the mission says where to land
	learning.limit = 1
	learning.ok = func(p: Vector2) -> bool: return spots.all(func(s: Vector2) -> bool: return p.distance_to(s) > LEARN_CLEAR)
	learning.said.connect(func(text: String, seconds: float) -> void: controls.show_message(text, seconds))


func _setup_recon(ui_layer: CanvasLayer) -> void:
	recon = ReconDirector.new()
	recon.name = "Recon"
	add_child(recon)
	recon.weather = Weather.current
	recon.night = NightWorld.current
	recon.setup(mission["recon"], heli, battle, controls)
	var hud := ReconHud.new()
	hud.watch = recon.watch
	hud.recon = recon
	hud.controls = controls
	ui_layer.add_child(hud)
	ui_layer.move_child(hud, 0)
	_add_marks(recon.hud_marks)


func _setup_raid(ui_layer: CanvasLayer) -> void:
	raid = RaidDirector.new()
	raid.name = "Raid"
	add_child(raid)
	raid.night = NightWorld.current
	raid.setup(mission["raid"], heli, battle, controls)
	heli.lights_on = false                 # blacked out, on the goggles
	if raid.night:
		raid.night.set_nvg.call_deferred(true)
	var hud := ReconHud.new()
	hud.watch = raid.watch
	hud.raid = raid
	hud.controls = controls
	ui_layer.add_child(hud)
	ui_layer.move_child(hud, 0)
	_add_marks(raid.hud_marks)


func _add_marks(source: Callable) -> void:
	var rc := get_parent().get_node_or_null("RadioCalls") as RadioCalls
	if rc and rc.hud:
		rc.hud.sources.append(source)


func _physics_process(dt: float) -> void:
	if logic == null or get_tree().paused:
		return
	_worst_damage = maxf(_worst_damage, aircraft_damage())
	logic.update(dt, self)
	for e in logic.pop_events():
		if controls:
			controls.show_message(e, 4.0)

	if logic.result != MissionLogic.Result.RUNNING and _end_t < 0.0:
		_end_t = END_DELAY
	if _end_t >= 0.0:
		_end_t -= dt
		if _end_t < 0.0:
			_show_debrief()


func _process(dt: float) -> void:
	if _beacon == null:
		return
	var o := logic.active() if logic.result == MissionLogic.Result.RUNNING else {}
	if recon and o.get("type", "") != "rtb":
		o = {}                               # (its search marks do; the column would stand in the sight)
	_beacon.visible = o.has("at")
	if o.has("at"):
		var at: Vector2 = o["at"]
		if at != _beacon_at:
			_beacon_at = at
			_beacon.global_position = Vector3(at.x, battle.ground_y(Vector3(at.x, 0, at.y)), at.y)
		# fade it out as the aircraft gets close, so it doesn't hide the LZ
		var d := Vector2(heli.global_position.x, heli.global_position.z).distance_to(at)
		_beacon.visible = d > 70.0    # right over it, it only blocks the view
		var a := clampf((d - 60.0) / 300.0, 0.15, 0.5)
		(_beacon.get_child(0) as MeshInstance3D).transparency = 1.0 - a
		_beacon.rotate_y(dt * 0.5)


func _make_beacon() -> Node3D:
	var n := Node3D.new()
	n.name = "ObjectiveBeacon"
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 3.0
	cm.bottom_radius = 6.0
	cm.height = 400.0
	cm.radial_segments = 12
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.position.y = 200.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.75, 0.2, 1.0)
	mat.no_depth_test = false
	mi.material_override = mat
	n.add_child(mi)
	return n


# --- end of a mission, pause ----------------------------------------------------------------
func _show_debrief() -> void:
	if _debrief:
		return
	_debrief = DebriefScreen.new()
	_debrief.mission = mission
	_debrief.data = logic.debrief(self)
	_debrief.can_replay = replay != null and replay.available()
	_panel.get_parent().add_child(_debrief)
	_debrief.replay.connect(func() -> void:
		if replay:
			replay.start())
	_debrief.retry.connect(_retry)
	_debrief.to_menu.connect(_to_menu)
	get_tree().paused = true


func _open_pause() -> void:
	if _debrief or get_tree().paused or _replaying():
		return
	if NetSession.session().active:
		_open_coop_menu()
		return
	var p := PauseMenu.new()
	p.in_mission = logic != null and logic.result == MissionLogic.Result.RUNNING
	p.can_replay = replay != null and replay.available()
	p.campaign = CampaignDirector.active()
	_panel.get_parent().add_child(p)
	p.map.connect(func() -> void:
		var m := CampaignMap.new()
		m.in_game = true
		m.aircraft_at = heli.global_position
		_panel.get_parent().add_child(m)
		m.open(CampaignDirector.state)
		m.closed.connect(m.queue_free))
	p.replay.connect(func() -> void:
		if replay:
			replay.start())
	p.layout.connect(_open_layout)
	get_tree().paused = true
	p.resume.connect(func() -> void:
		get_tree().paused = false
		p.queue_free())
	p.retry.connect(_retry)
	p.to_menu.connect(_to_menu)
	p.abort.connect(func() -> void:
		p.queue_free()
		logic.abort()
		_show_debrief())


## Co-op: the others keep flying, so nothing pauses; the menu only offers to leave.
func _open_coop_menu() -> void:
	if _panel.get_parent().has_node("CoopPause"):
		return
	var p := PauseMenu.new()
	p.name = "CoopPause"
	p.coop = true
	_panel.get_parent().add_child(p)
	p.resume.connect(p.queue_free)
	p.layout.connect(_open_layout)
	p.to_menu.connect(func() -> void:
		NetSession.session().leave()
		TitleScreen.start_at_menu = true
		get_tree().change_scene_to_file(TitleScreen.SCENE))


## PAUSE > BUTTON LAYOUT: the editor over the pause menu, on the page of what you fly.
func _open_layout() -> void:
	var e := LayoutEditor.new()
	e.page = controls.craft
	e.gone = controls.hidden_buttons
	e.closed.connect(e.queue_free)
	_panel.get_parent().add_child(e)


func _retry() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _to_menu() -> void:
	get_tree().paused = false
	if DefenseDirector.on:                # not one of the missions: back to the title's cards
		DefenseDirector.on = false
		TitleScreen.start_at_menu = true
		get_tree().change_scene_to_file(TitleScreen.SCENE)
		return
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE and not get_tree().paused:
		_open_pause()


## Android's back button / gesture pauses the game (the app no longer quits on back).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not get_tree().paused and not _replaying():
		if NetSession.session().active and _panel.get_parent().has_node("CoopPause"):
			_panel.get_parent().get_node("CoopPause").queue_free()
		else:
			_open_pause()


# --- what MissionLogic asks about the world -------------------------------------------------
func heli_position() -> Vector3:
	return heli.global_position


func heli_landed() -> bool:
	return heli.is_landed()


func heli_lost() -> bool:
	return heli.fm.crashed


func doors_open() -> bool:
	return heli.cabin_doors_open() > 0.85


func heli_engine_ready() -> bool:
	return heli.fm.engine_on and heli.fm.rpm >= 0.95


func heli_agl() -> float:
	return heli.fm.radar_alt_ft() / HeliFlightModel.FT


func heli_velocity() -> Vector3:
	return heli.fm.vel


## Compass heading of the nose, degrees (0 north, 90 east).
func heli_heading() -> float:
	var f := -heli.global_transform.basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


func auto_hover_on() -> bool:
	return heli.hover.engaged


func range_down() -> int:
	return range_targets.down_count() if range_targets else 0


func recon_found() -> int:
	return recon.found() if recon else 0


func recon_destroyed() -> int:
	return recon.destroyed() if recon else 0


func recon_seen() -> bool:
	return recon != null and recon.seen()


func recon_next() -> Vector2:
	return recon.next_place() if recon else Vector2.INF


func raid_go() -> void:
	if raid:
		raid.go()


func raid_progress() -> float:
	return raid.progress if raid else 0.0


func raid_note() -> String:
	return raid.note() if raid else ""


func raid_alarm() -> bool:
	return raid != null and raid.alarm


func raid_daylight() -> bool:
	return raid != null and raid.seconds_left() <= 0.0


func fit_near(group: String, at: Vector2, radius: float) -> int:
	var n := 0
	for s in _members(group):
		if s.alive() and s.on_ground() and Vector2(s.pos.x, s.pos.z).distance_to(at) <= radius:
			n += 1
	return n


func group_status(group: String) -> Dictionary:
	var st := {"fit": 0, "wounded": 0, "dead": 0, "aboard": 0, "on_ground": 0}
	for s in _members(group):
		if s.is_dead():
			st["dead"] += 1
			continue
		if s.wounded:
			st["wounded"] += 1
		else:
			st["fit"] += 1
		if s.state == SoldierBrain.State.RIDING:
			st["aboard"] += 1
		else:
			st["on_ground"] += 1
	return st


func enemies_left(site: String) -> int:
	for i in battle.site_count():
		if battle.site_name(i) == site:
			return battle._enemies_left(i)
	return 0


func flag_progress(site: String) -> float:
	for i in battle.site_count():
		if battle.site_name(i) == site:
			return battle.flag_progress(i)
	return 1.0


## Soviets out of the fight: killed, wounded or given up (the ones who ran do not count).
func enemies_killed() -> int:
	var n := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and not s.alive():
			n += 1
	return n


func treated(group: String) -> int:
	return _treated.get(group, 0)


func aircraft_damage() -> float:
	if heli.damage == null:
		return 0.0
	if heli.fm.crashed:
		return 1.0
	var parts := heli.damage.summary()
	if parts.is_empty():
		return 0.0
	var lost := 0.0
	for p in parts:
		lost += 1.0 - float(p[3])
	return maxf(_worst_damage, lost / parts.size())


func _members(group: String) -> Array:
	var out := []
	for s in battle.soldiers:
		if battle.group_of.get(s.id, "") == group:
			out.append(s)
	return out
