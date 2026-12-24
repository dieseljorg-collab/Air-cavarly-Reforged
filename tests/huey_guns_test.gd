extends SceneTree
## The Huey gunship's pilot weapons: godot --headless --path . --script res://tests/huey_guns_test.gd
## Two M134s beside the rocket pods fire ahead in turn, spin and flash; the XM60 sight's reticle
## stands on the spot where the rounds land.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id("uh1b")
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.fm.basis = Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	_check("miniguns fitted, 6400 rounds", h.cannon.fitted() and h.cannon.ammo == 6400)
	_check("door guns and rockets still there", h.guns.available() and h.rockets.has_rockets())
	var names := ["UH1H_Gun_Muzzle_L", "UH1H_Gun_Muzzle_R", "UH1H_M134_L", "UH1H_M134_R", "UH1H_M134_Barrels_L", "UH1H_M134_Barrels_R", "UH1H_Sight", "UH1H_Sight_Glass"]
	for n in names:
		_check(n + " in the model", h.model.find_child(n, true, false) != null)
	var flash := h.model.find_child("UH1H_Gun_Flash_R", true, false) as Node3D
	_check("flash hidden at rest", not flash.visible)
	var a := h.cannon.muzzle_transform().origin
	h.cannon._gun_i += 1
	var b := h.cannon.muzzle_transform().origin
	_check("the guns fire in turn, one a side (%.1f m apart)" % a.distance_to(b), absf(a.distance_to(b) - 4.17) < 0.05)
	var flashed := false
	for i in 60:
		h.cannon.update(1.0 / 60.0, true, Vector3.ZERO)
		flashed = flashed or flash.visible
	_check("they wind up and fire (%d rounds in the first second)" % h.cannon.shots, h.cannon.shots >= 35 and h.cannon.shots < 60)
	h.cannon.update(0.2, false, Vector3.ZERO)
	_check("flash shows while firing and hides after", flashed and not flash.visible)
	# the sight
	_check("reflex sight fitted", h.reflex.fitted())
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_transform = h.global_transform * Transform3D(Basis.IDENTITY, h.def.cockpit_eye)
	var strike := h.global_transform.affine_inverse() * h.cannon.impact_point(Vector3.ZERO, h.fm.ground_height)
	var seen := false
	for i in 120:
		seen = h.reflex.update(cam, strike, 1.0 / 60.0)
	_check("the reticle is in the glass from the pilot's eye", seen)
	var to := strike - h.def.cockpit_eye
	_check("and on the strike (%.0f mils down)" % -h.reflex.knob, absf(h.reflex.knob - to.y / -to.z * 1000.0) < 1.0)
	for i in 120:
		h.reflex.update(cam, h.def.cockpit_eye + Vector3(0, -40, -60), 0.1)
	_check("the whole reticle stays on the glass at its lowest setting (%.0f mils)" % h.reflex.knob, h.reflex.inside() == 1.0)
	cam.global_position += Vector3(0, 3, 15)
	_check("not used from outside", not h.reflex.update(cam, strike, 0.1))
	_check("other aircraft have none", not ReflexSight.new(h.model, AircraftDef.by_id("uh60")).fitted())
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
