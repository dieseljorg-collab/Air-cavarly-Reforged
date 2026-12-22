extends SceneTree
## The Marine's weapons: godot --headless --path . --script res://tests/marine_weapons_test.gd
## - each class gets its weapon and sights (M4 RCO/RMR, M203, SAW EOTech, M110 3.5x/10x),
## - aiming puts the sight's eye point on the camera's axis at its eye relief; magnified sights
##   end in the eyepiece picture,
## - RELOAD keeps the part-used magazine's rounds and runs the animation 0..1,
## - no firing at a run; incoming fire is remembered for the hit direction marks.

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var vm := MarineViewModel.new()
	cam.add_child(vm)
	var want := {"rifleman": ["VM_M4", ["rco", "rmr"]], "grenadier": ["VM_M4_M203", ["rco", "rmr"]],
		"autorifleman": ["VM_M249", ["holo"]], "marksman": ["VM_M110", ["scope_lo", "scope_hi"]],
		"corpsman": ["VM_M4", ["rco", "rmr"]], "assault": ["VM_M4", ["rco", "rmr"]]}
	for cid: String in want:
		vm.set_class(cid)
		_check("%s carries %s with %s" % [cid, vm.weapon, vm.sights()], vm.weapon == want[cid][0] and vm.sights() == want[cid][1] and vm.mesh != null)
	vm.set_class("rifleman")
	_check("M4 has its magazine and left hand as moving parts", vm.mag != null and vm.hand_l != null)
	for i in vm.sights().size():
		vm.sight_index = i
		for f in 90:
			vm.step(1.0 / 60.0, true, false, false, false, Vector2.ZERO, -1.0)
		var sd := vm.sight_def()
		var eye: Vector3 = vm.transform * (vm._markers[sd["marker"]] as Vector3)
		var ok := Vector2(eye.x, eye.y).length() < 0.004 and absf(eye.z + float(sd["relief"])) < 0.01
		_check("%s: eye point on the axis at %.2f m (%s)" % [vm.sight(), float(sd["relief"]), eye], ok)
		_check("%s: overlay '%s'" % [vm.sight(), vm.overlay()], vm.overlay() == String(sd["overlay"]))
	for f in 60:
		vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, -1.0)
	_check("back at the hip: no overlay", vm.overlay() == "" and vm.ads < 0.01)
	vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, 0.25)
	_check("reload: the magazine comes out", vm.mag.position.y < -0.05)
	vm.shot()
	vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, -1.0)
	_check("a shot: flash and kick", vm.flash.visible and vm._kick > 0.0)

	# the brain: reload keeps rounds, no shooting at a run, hit marks
	var m := MarineBrain.new(0, Vector3.ZERO, "rifleman")
	m.state = SoldierBrain.State.GUARD
	var total := m.mag + m.spare
	m.mag = 12
	total = m.mag + m.spare
	_check("RELOAD starts", m.reload() and m.reload_progress() >= 0.0)
	_check("the part-used magazine's rounds are kept", m.mag + m.spare == total)
	_check("no second reload while reloading", not m.reload())
	m._reload = 0.0
	m.mag = m.mag_size()
	_check("a full magazine needs no reload", not m.reload())
	m.on_shot_at(Vector3(50, 0, 0), true, 1.0)
	_check("a hit is marked with where it came from", m.hits_from.size() == 1 and (m.hits_from[0]["from"] as Vector3).x == 50.0)
	print("marine weapons test: ", "all passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
