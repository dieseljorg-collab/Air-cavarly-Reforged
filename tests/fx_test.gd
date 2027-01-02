extends SceneTree
## Smoke, fire and flashes (scripts/fx): safe to call when nothing is drawn, all in one ring buffer that never grows,
## sources stop by themselves.
##   godot --headless --path . --script res://tests/fx_test.gd

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _everything(at: Vector3) -> void:
	Fx.burst(at, 1.0, true)
	Fx.burst(at, 5.0)
	Fx.burst(at, 0.22)
	Fx.hit_ground(at, Fx.calibre("7.62x51"))
	Fx.hit_metal(at, 1.5)
	Fx.gun_smoke(at, Vector3.FORWARD, 30.0)
	Fx.cannon(at, Vector3.FORWARD)
	Fx.flare_pop(at, Vector3.LEFT, Vector3.ZERO)
	Fx.chaff(at, Vector3.ZERO)


func _main() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Fx.begin(world, null, null)
	_check("nothing is made when nothing is drawn", Fx.me == null)
	_everything(Vector3.ZERO)
	var t := FxTrail.new("sam")
	t.step(Vector3.ZERO)
	_check("every effect can be called all the same", true)

	var fx := Fx.new()
	world.add_child(fx)
	_check("the world's effects are found", Fx.me == fx)
	_everything(Vector3.ZERO)
	_check("they make puffs (%d)" % fx.born, fx.born > 20)
	_check("all in one MultiMesh, which shows only what is used", fx.multimesh.visible_instance_count == fx.born)
	for i in 200:
		_everything(Vector3(i % 20, 0, 0))
	_check("a big fight never takes more than MAX (%d made)" % fx.born, fx.born > Fx.MAX and fx.multimesh.visible_instance_count == Fx.MAX)

	# a trail that flies, and what it costs
	var n := fx.born
	for i in 30:
		await process_frame
		t.step(Vector3(0, 0, i * 6.0))
	_check("a missile leaves a trail (%d)" % (fx.born - n), fx.born - n >= 10 and fx.born - n < 90)

	# smoke grenade: burns, goes out, frees itself
	n = fx.born
	var m := SmokeMarker.pop(world, Vector3.ZERO, SmokeMarker.GREEN, 0.5)
	for i in 300:
		if not is_instance_valid(m):
			break
		await process_frame
	_check("coloured smoke comes out and ends", fx.born > n and not is_instance_valid(m))

	# all over: the ring starts again
	Fx.clear()
	await process_frame
	await process_frame
	_check("cleared", fx.multimesh.visible_instance_count <= 1)
	world.free()
	_check("gone with the world", Fx.me == null)
	print("fx test: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
