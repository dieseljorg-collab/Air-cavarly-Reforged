class_name TankShells
extends Node3D
## The Abrams's 120 mm rounds in flight, and those of any other gun the player fires (VehicleRide). They fly by Ballistics like every other round, but there
## are only ever one or two in the air and what they do on arrival is their own:
##   SABOT (120x570): the rod meets the armour of the vehicle it strikes, and is wasted on
##     anything else but the wall or man right there.
##   HEAT (120heat): a shaped charge with a big burst: vehicles, walls, men in the open.

const MAX_LIFE := 6.0
const ROD_DAMAGE := 1100.0
const JET_DAMAGE := 800.0
const HEAT_RADIUS := 8.0
const HEAT_DAMAGE := 260.0
const ROD_RADIUS := 1.2              # what the rod smashes round the hole in a wall
const ROD_WALL_DAMAGE := 90.0

signal landed(at: Vector3, id: String, vehicle: VehicleBrain)

var battle: Battlefield
var tank: VehicleBrain
var ground_height: Callable
var shells: Array[Dictionary] = []


func fire(at: Vector3, dir: Vector3, carrier: Vector3, id: String) -> void:
	var trail := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.16, 0.16, 9.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Ballistics.round_data(id)["colour"]
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 6.0
	m.material = mat
	trail.mesh = m
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.visible = false
	add_child(trail)
	shells.append({"pos": at, "vel": dir * Ballistics.velocity(id) + carrier, "id": id, "life": 0.0, "from": at, "trail": trail})


func step(dt: float) -> void:
	for i in range(shells.size() - 1, -1, -1):
		var s := shells[i]
		s["life"] += dt
		if _fly(s, dt) or s["life"] > MAX_LIFE:
			(s["trail"] as Node3D).queue_free()
			shells.remove_at(i)


## One step; true when it struck something.
func _fly(s: Dictionary, dt: float) -> bool:
	var a: Vector3 = s["pos"]
	var v := Ballistics.step_velocity(s["vel"], Ballistics.drag(s["id"]), dt)
	var b := a + v * dt
	# the ground first (in short steps: it covers 26 m a frame), then anything standing in the way
	var struck := false
	var n := maxi(1, ceili(a.distance_to(b) / 4.0))
	for k in range(1, n + 1):
		var p := a.lerp(b, float(k) / n)
		var h := float(ground_height.call(p))
		if p.y <= h:
			b = Vector3(p.x, h, p.z)
			struck = true
			break
	battle.motor_pool.firing = tank
	var hit := battle.sight_ray(a, b)
	Bullets.step_round = s["id"]
	Bullets.step_speed = v.length()
	var air: bool = not battle.air_targets.is_empty() and battle._air_step(a, b, s["from"])
	battle.motor_pool.firing = null
	var target: VehicleBrain = null
	if hit[0] != Vector3.INF:
		b = hit[0]
		target = hit[2] as VehicleBrain
		struck = true
	if struck or air:
		_burst(s, b, v, target)
		return true
	s["pos"] = b
	s["vel"] = v
	var t: MeshInstance3D = s["trail"]
	t.visible = s["life"] > 0.03
	t.global_transform = Transform3D(Basis.looking_at(v.normalized(), Vector3.UP), b - v.normalized() * 4.5)
	return false


func _burst(s: Dictionary, at: Vector3, v: Vector3, target: VehicleBrain) -> void:
	if Ballistics.terminal(s["id"])["kind"] == "heat":
		if target:       # the jet itself, wherever on the vehicle it struck; the burst comes on top
			battle.motor_pool.round_hit(target, s["id"], v.length(), v, JET_DAMAGE)
		battle.blast_at(at, HEAT_RADIUS, HEAT_DAMAGE, s["from"], "tank")
	else:
		if target:
			battle.motor_pool.round_hit(target, s["id"], v.length(), v, ROD_DAMAGE)
		battle.small_blast(at, ROD_RADIUS, ROD_WALL_DAMAGE, s["from"])
		battle.round_impact(at)
	landed.emit(at, s["id"], target)
