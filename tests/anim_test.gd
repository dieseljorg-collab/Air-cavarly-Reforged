extends SceneTree
## Checks HeliAnimator against a model file: godot --headless --path . --script res://tests/anim_test.gd [-- res://models/blackhawk.glb]

func _init() -> void:
	var path := "res://tests/fixtures/anim_fixture.gltf"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		path = args[0]
	var scene: PackedScene = load(path)
	var model := scene.instantiate()
	root.add_child(model)
	var a := HeliAnimator.new(model)
	print("channels: ", a.names(), "  unresolved tracks: ", a.missing_tracks)
	for ch_name in a.names():
		var ch = a.channels[ch_name]
		print("  %s: %d tracks, length %.2f" % [ch_name, ch.anim.get_track_count(), ch.anim.length])
	a.apply()
	var swash := model.find_child("Swashplate", true, false) as Node3D
	var cyc := model.find_child("Cyclic_C", true, false) as Node3D
	var rotor := model.find_child("Rotor", true, false) as Node3D
	var clk := model.find_child("Needle_CLKH_C", true, false) as Node3D
	if cyc: print("cyclic neutral: ", cyc.rotation_degrees)
	for n in ["Cyclic_Pitch", "Cyclic_Roll"]:
		a.set_value(n, 0.0); a.apply()
		var q0 := cyc.quaternion
		a.set_value(n, 1.0); a.apply()
		print("%s full travel on the stick: %.1f deg" % [n, rad_to_deg(q0.angle_to(cyc.quaternion))])
		a.set_value(n, 0.5)
	a.apply()
	print("cyclic centred again: ", cyc.rotation_degrees, "  swashplate centred: ", swash.rotation_degrees if swash else null)
	a.set_value("Cyclic_Pitch", 1.0); a.set_value("Cyclic_Roll", 1.0); a.set_value("Collective", 1.0)
	a.apply()
	if cyc: print("cyclic full pitch + roll: ", cyc.rotation_degrees)
	if swash: print("swashplate pos/rot: ", swash.position, swash.rotation_degrees)
	a.set_value("Rotor_Spin", 0.125)
	a.apply()
	if rotor: print("rotor at phase 0.125 (expect 180 deg about Y): ", rotor.rotation_degrees)
	a.set_value("Gauge_Clock", 3.5)
	a.apply()
	if clk:
		var q330 := clk.quaternion
		a.set_value("Gauge_Clock", 0.0); a.apply()
		print("hour needle 0:00 -> 3:30 turns %.1f deg (expect 105)" % rad_to_deg(clk.quaternion.angle_to(q330)))
	quit()
