extends SceneTree
## A full cockpit on its own, seated in its aircraft in daylight, with every instrument given a
## reading: for checking the model against photographs. Writes /tmp/shots/<id>_<view>.png.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/pit_model_shots.gd -- uh60 [view ...]

## view: eye, target, fov (the aircraft's own frame: x right, y up, -z forward)
const VIEWS := {
	"uh60": {
		"photo": [Vector3(-0.02, 1.62, -2.05), Vector3(0.0, 1.27, -3.6), 62.0],
		"pilot": [Vector3(0.58, 1.86, -2.89), Vector3(0.45, 1.3, -3.6), 85.0],
		"right": [Vector3(0.45, 1.55, -3.05), Vector3(0.45, 1.30, -3.6), 52.0],
		"centre": [Vector3(0.0, 1.55, -3.0), Vector3(0.0, 1.29, -3.6), 48.0],
		"console": [Vector3(0.12, 1.75, -2.95), Vector3(0.0, 1.05, -3.15), 62.0],
		"console2": [Vector3(0.12, 1.7, -2.5), Vector3(0.0, 1.0, -2.85), 55.0],
		"over": [Vector3(0.05, 1.62, -2.80), Vector3(0.0, 2.19, -2.86), 60.0],
		"quad": [Vector3(0.30, 1.86, -2.75), Vector3(0.0, 2.1, -3.05), 50.0],
	},
}
var id := "uh60"


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := Array(OS.get_cmdline_user_args())
	if not args.is_empty():
		id = args.pop_front()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var def := AircraftDef.by_id(id)
	var heli := (load(def.model_path) as PackedScene).instantiate() as Node3D
	root.add_child(heli)
	for n in ["UH60_PitPanel", "UH60_Pilot_R", "UH60_Glass"]:
		var h := heli.find_child(n, true, false) as Node3D
		if h: h.visible = false
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup(id, load(PitModel.model_path(id)), load("res://models/pits/%s.png" % id))
	var val := {"displays": 1.0, "ias": 104.0, "ralt": 260.0, "alt": 1480.0, "vvi": 1.0, "pitch": 4.0, "roll": -8.0, "hsi_card": 40.0, "stab": 12.0,
		"nr": 100.0, "np1": 100.0, "np2": 99.0, "tq1": 62.0, "tq2": 60.0, "fuel1": 1100.0, "fuel2": 1080.0, "xm_t": 70.0, "xm_p": 50.0, "ot1": 80.0, "ot2": 84.0,
		"op1": 60.0, "op2": 58.0, "tgt1": 640.0, "tgt2": 652.0, "ng1": 91.0, "ng2": 92.0, "fuel_total": 2180.0, "clock_h": 14.0, "clock_m": 25.0, "ralt_dig": 260.0, "dme10": 63.0,
		"flares_left": 30.0, "chaff_left": 30.0, "baro": 2992.0, "aux_zero": 0.0, "brg1": 330.0, "p_hdg_bug": 20.0, "c_hdg_bug": 20.0, "p_course": 330.0, "c_course": 330.0}
	pit.pose_controls({"batt": 1.0, "gen1": 2.0, "gen2": 2.0, "pcl1": 1.0, "pcl2": 2.0}, 0.0)
	pit.pose_readings(val)
	var lit := {}
	for k in ["C_APU_ON", "C_1_GEN", "C_BATT_LOW_CHARGE", "p_MC", "SAS1", "SAS2", "FPS", "TRIM", "BOOST", "C_PARKING_BRAKE_ON"]: lit[k] = 1.0
	pit.pose_lamps(lit)
	pit.light(Vector3.ZERO, Vector3(0.62, 1.0, 0.72))
	pit.flush()
	if pit.screens:
		pit.screens.material_override = StandardMaterial3D.new()
		(pit.screens.material_override as StandardMaterial3D).albedo_color = Color(0.02, 0.05, 0.03)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	root.add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.6, 0.72, 0.85)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.86, 0.95)
	we.environment.ambient_light_energy = 0.9
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(we)
	var cam := Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)
	cam.current = true
	for v: String in VIEWS[id]:
		if not args.is_empty() and not v in args:
			continue
		var s: Array = VIEWS[id][v]
		cam.position = s[0]
		var up := Vector3.UP if absf((s[1] - s[0]).normalized().y) < 0.93 else Vector3(0, 0, 1)
		cam.look_at(s[1], up)
		cam.fov = s[2]
		for i in 3:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [id, v])
	quit()
