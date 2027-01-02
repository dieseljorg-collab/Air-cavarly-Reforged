extends SceneTree
## Winter camouflage in the game's own light, on the map (writes /tmp/shots/winter_camo_*.png):
## xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1600x900 --script res://tools/winter_camo_shot.gd

func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	GameSettings.weather_id = "winter"
	GameSettings.time_id = "day"
	var w: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	for i in 8:
		await process_frame
	for l in w.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	var battle: Battlefield = w.find_children("*", "Battlefield", true, false)[0]
	var c := _field((w.get_node("BlackHawk") as Node3D).global_position)
	var x := -9.0
	for kind: String in ["t80bv", "bmp2"]:
		var at := Vector3(c.x + x, 0, c.z - 6.0)
		at.y = CombatMath.ground_y(at.x, at.z)
		var v := battle.motor_pool.post(kind, at, 0.5)
		v.drill = true
		x += 12.0
	var clips := ["Idle", "Walk", "Idle", "Walk", "Idle", "Idle"]
	for i in 6:
		var at := Vector3(c.x + (i - 2.5) * 1.5, 0, c.z + 4.5 + 0.8 * (i % 2))
		at.y = CombatMath.ground_y(at.x, at.z)
		var b := SoldierBrain.new(i % 2, SoldierBrain.FRIENDLY if i < 3 else SoldierBrain.ENEMY, at)
		b.set_role(["rifleman", "machine_gunner", "rifleman", "rifleman", "rpg", "sniper"][i])
		var s := Soldier.new(b)
		w.add_child(s)
		s.set_process(false)
		s.position = at
		s.rotation.y = PI - 0.3
		s._play(clips[i], 0.0)
		s._anim.seek(0.3 * i, true)
		if s._marker:
			s._marker.visible = false
	var cam := Camera3D.new()
	cam.far = 9000.0
	w.add_child(cam)
	cam.current = true
	for shot: Array in [["near", Vector3(4, 2.4, 14), 50.0], ["far", Vector3(20, 9, 90), 30.0]]:
		cam.fov = shot[2]
		cam.global_position = Vector3(c.x, CombatMath.ground_y(c.x, c.z), c.z) + (shot[1] as Vector3)
		cam.look_at(Vector3(c.x, CombatMath.ground_y(c.x, c.z) + 1.0, c.z - 4.0))
		w.settle_map(cam.global_position)
		for i in 10:
			await process_frame
		root.get_texture().get_image().save_png("/tmp/shots/winter_camo_%s.png" % shot[0])
	quit()


## Level open ground near `p`.
func _field(p: Vector3) -> Vector3:
	var g: GermanyData = (CombatMath.ground as Terrain).germany
	for r in range(200, 3000, 40):
		for a in 24:
			var q := p + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * a / 24.0)
			var ok := true
			for d: Vector2 in [Vector2(0, 0), Vector2(25, 0), Vector2(-25, 0), Vector2(0, 30), Vector2(0, -30), Vector2(20, 90), Vector2(10, 50)]:
				ok = ok and g.cover_at(q.x + d.x, q.z + d.y) == GermanyData.Cover.OPEN and absf(CombatMath.ground_y(q.x + d.x, q.z + d.y) - CombatMath.ground_y(q.x, q.z)) < 2.5
			if ok:
				return q
	return p
