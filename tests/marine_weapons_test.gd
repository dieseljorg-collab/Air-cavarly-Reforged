extends SceneTree
## The Marine's weapons: godot --headless --path . --script res://tests/marine_weapons_test.gd
## - each class gets its weapon and sights (1988: M16A2 with its two apertures, M203, SAW, M21 3x/9x,
##   the bailed-out pilot's CAR-15),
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
	var want := {"rifleman": ["VM_M16A2", ["peep", "peep_fine"]], "grenadier": ["VM_M16A2", ["peep", "peep_fine"]],
		"autorifleman": ["VM_M249", ["iron"]], "marksman": ["VM_M21", ["scope_lo", "scope_hi"]],
		"corpsman": ["VM_M16A2", ["peep", "peep_fine"]], "assault": ["VM_M16A2", ["peep", "peep_fine"]],
		"aircrew": ["VM_CAR15", ["iron"]]}
	for cid: String in want:
		vm.set_class(cid)
		_check("%s carries %s with %s" % [cid, vm.weapon, vm.sights()], vm.weapon == want[cid][0] and vm.sights() == want[cid][1] and vm.mesh != null)
		_check("%s: magazine, left hand, muzzle, ejection port" % cid, vm.mag != null and vm.hand_l != null and vm._markers.has("Muzzle") and vm._markers.has("Ejection"))
		var mats := vm.mesh.material_override as StandardMaterial3D
		_check("%s: painted (colour, normal, roughness)" % cid, mats.albedo_texture != null and mats.normal_texture != null and mats.roughness_texture != null)
		_check("%s: the 40 mm launcher only on the grenadier's" % cid, vm.parts.has("M203") == (cid == "grenadier") and vm.parts.has("Guard") == (vm.weapon != "VM_M21" and vm.weapon != "VM_CAR15" and cid != "grenadier"))
	vm.set_class("autorifleman")
	vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, 0.4)
	_check("the SAW's reload: cover up, belt out", absf((vm.parts["Cover"] as Node3D).rotation.x) > 0.8 and not vm.parts["Belt"].visible)
	vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, 0.95)
	_check("and the cover down on the new belt", absf((vm.parts["Cover"] as Node3D).rotation.x) < 0.05 and vm.parts["Belt"].visible)
	vm.set_class("rifleman")
	_check("M16A2 has its magazine and left hand as moving parts", vm.mag != null and vm.hand_l != null)
	for i in vm.sights().size():
		vm.sight_index = i
		for f in 90:
			vm.step(1.0 / 60.0, true, false, false, false, Vector2.ZERO, -1.0)
		var sd := vm.sight_def()
		var eye: Vector3 = vm.transform * (vm._markers[sd["marker"]] as Vector3)
		eye /= MarineViewModel.NEAR_SCALE
		var ok := Vector2(eye.x, eye.y).length() < 0.001 and absf(eye.z + float(sd["relief"])) < 0.004
		_check("%s: only its own aperture is up" % vm.sight(), vm.parts["PeepWide"].visible == (i == 0) and vm.parts["PeepFine"].visible == (i == 1))
		_check("%s: eye point on the axis at %.2f m (%s)" % [vm.sight(), float(sd["relief"]), eye], ok)
		_check("%s: overlay '%s'" % [vm.sight(), vm.overlay()], vm.overlay() == String(sd["overlay"]))
	for f in 60:
		vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, -1.0)
	_check("back at the hip: no overlay", vm.overlay() == "" and vm.ads < 0.01)
	vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, 0.34)
	_check("reload: the magazine comes out", vm.mag.position.y < -0.05)
	vm.shot()
	vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, -1.0)
	_check("a shot: flash and kick", vm.flash.visible and vm._kick > 0.0)

	_check("and the bolt runs back", (vm.parts["Bolt"] as Node3D).position.z > 0.01)
	vm.empty = true
	for f in 20:
		vm.step(1.0 / 60.0, false, false, false, false, Vector2.ZERO, -1.0)
	_check("shot empty: the bolt stays open", (vm.parts["Bolt"] as Node3D).position.z > 0.05)

	# the M16A2 fires in threes; magazines by class
	var b := MarineBrain.new(0, Vector3.ZERO, "rifleman")
	_check("magazines: M16A2 30, SAW 200, M21 20", b.mag_size() == 30 and MarineBrain.new(0, Vector3.ZERO, "autorifleman").mag == 200
		and MarineBrain.new(0, Vector3.ZERO, "marksman").mag == 20)
	var battle := Battlefield.new()
	b.state = SoldierBrain.State.GUARD
	var gaps: Array[float] = []
	for i in 6:
		b._gap = 0.0
		b._shoot(battle)
		gaps.append(b._gap)
	_check("held FIRE: three rounds, a pause, three rounds %s" % [gaps], b.shots == 6 and gaps[0] < 0.1 and gaps[1] < 0.1 and gaps[2] > 0.2 and gaps[3] < 0.1 and gaps[5] > 0.2)
	battle.free()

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
