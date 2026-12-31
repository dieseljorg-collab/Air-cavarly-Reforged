extends SceneTree
## Records what the game's sound engine makes of a fly-by, a cockpit or a passing vehicle, to listen to and to measure:
## godot --headless --path . --script res://tools/audio/record_demo.gd --write-movie /tmp/x.avi --fixed-fps 60 -- fly f16
##   fly <aircraft>      comes from ahead, passes 60 m (jets 120 m) to the side and leaves
##   sit <aircraft>      from the pilot's seat: idle, full power, cruise, descent
##   drive <vehicle>     pulls away, passes 12 m off
##   guns                each big gun near and far

var audio: GameAudio
var t := 0.0
var mode := "fly"
var id := "uh60"
var h: Helicopter
var s: AircraftSound
var g: VehicleSounds
var v: VehicleBrain
var cam: Camera3D
var shots := []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	mode = args[0]
	id = args[1] if args.size() > 1 else ""
	audio = GameAudio.new()
	root.add_child.call_deferred(audio)
	audio.set_process(false)
	audio._make_buses()
	audio._load_streams()
	cam = Camera3D.new()
	root.add_child.call_deferred(cam)
	for i in GameAudio.VOICES:
		var p := audio._3d("Battle", 14.0)
		p.max_distance = 3000.0
		audio.add_child(p)
		audio._pool.append(p)
	if mode in ["fly", "sit"]:
		h = Helicopter.new()
		h.set_script(load("res://tests/fixtures/silent_aircraft.gd"))
		h.def = AircraftDef.by_id(id)
		h.fm = HeliFlightModel.new()
		h.fm.engine_on = true
		h.fm.rpm = 1.0
		root.add_child.call_deferred(h)
		s = AircraftSound.new()
		audio.add_child(s)
		s.setup(h, audio, mode == "sit")
	elif mode == "drive":
		v = VehicleBrain.new(0, SoldierBrain.FRIENDLY, id, Vector3(-12, 0, 45), 0.0)
		v.marching = true
		g = VehicleSounds.new()
		audio.add_child(g)
		g.setup(audio)
	else:
		var x := 0.5
		for r: String in ["125mm", "155mm", "30x165", "145x114"]:
			for d: float in [40.0, 1200.0]:
				for k in (1 if r.ends_with("mm") else 6):
					shots.append([x + k * 0.2, r, Vector3(0, 0, -d)])
				x += 6.5 if r.ends_with("mm") else 5.0


func _process(dt: float) -> bool:
	t += dt
	if not audio.is_inside_tree() or t < 0.1:
		return false
	cam.make_current()
	if mode == "sit":
		cam.position = Vector3(0, 2, -2)
	audio._time += dt
	audio._ear = Vector3.ZERO
	audio._play_due()
	match mode:
		"fly":
			var jet := h.def.plane
			var speed := 65.0 if not jet else (150.0 if id in ["c130", "a10"] else 230.0)
			var run := 5.0
			h.fm.vel = Vector3(0, 0, -speed)
			h.fm.collective = 0.62 if not jet else 1.0
			h.global_position = Vector3(-60.0 if not jet else -120.0, 45.0, speed * (run - t))
			s.step(dt, Vector3.ZERO, Vector3.ZERO, false)
			return t > 11.0
		"sit":
			var k := int(t / 4.0)
			h.fm.collective = [0.0, 1.0, 0.6, 0.25][mini(k, 3)]
			h.fm.vel = [Vector3.ZERO, Vector3(0, 0, -20), Vector3(0, 0, -60), Vector3(0, -4, -35)][mini(k, 3)] * (1.0 if not h.def.plane else 3.0)
			audio._cabin.cutoff_hz = 2200.0 if h.def.plane else 7000.0
			s.step(dt, Vector3(0, 2, -2), h.fm.vel, true)
			return t > 16.0
		"drive":
			v.speed = move_toward(v.speed, float(v.stat("max_speed")) if t > 2.0 else 0.0, float(v.stat("accel")) * dt)
			v.pos.z -= v.speed * dt
			g.step(dt, [v], Vector3.ZERO, Vector3.ZERO, null)
			return t > 14.0
		_:
			while not shots.is_empty() and shots[0][0] <= t:
				var x: Array = shots.pop_front()
				audio._big_gun(x[1], x[2], 1.0)
			return t > 48.0
	return false
