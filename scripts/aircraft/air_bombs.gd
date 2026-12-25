class_name AirBombs
extends Node3D
## Free-falling bombs from an aircraft's pylons. The bombs are nodes of its model (AircraftDef.bomb_nodes): the
## one that is dropped is hidden there and falls through the world from the same spot with the aircraft's speed.
## Where it strikes it goes off through `blast` (Battlefield.blast_at).

signal dropped(at: Vector3)
signal exploded(at: Vector3)

const G := 9.81
const STEP := 1.0 / 10.0              # of the prediction
const MAX_FALL := 25.0
## Blast: m and damage (a tank has a few hundred). drag: 1/m of the speed.
const KINDS := {
	"fab250": {"blast": 28.0, "damage": 1500.0, "drag": 0.00004},
	"mk82": {"blast": 26.0, "damage": 1350.0, "drag": 0.00003},
	"gp1000": {"blast": 33.0, "damage": 1900.0, "drag": 0.00003},
	"fab500": {"blast": 34.0, "damage": 2000.0, "drag": 0.00004},
}

var heli: Helicopter
var blast: Callable                    # (at, radius, damage, from)
var left := 0
var falling: Array[Dictionary] = []    # {pos, vel, node, safe}
## The pylons to drop from (AircraftDef.bomb_stations); empty = any.
var picked: Array = []
var _nodes: Array[Node3D] = []
var _gone: Array[bool] = []


## Again after the aircraft was changed: its own bombs, or none.
func setup(h: Helicopter) -> void:
	heli = h
	top_level = true
	picked = []
	for b in falling:
		(b["node"] as Node3D).queue_free()
	falling.clear()
	_nodes.clear()
	for n in h.def.bomb_nodes:
		_nodes.append(h.model.find_child(n, true, false) as Node3D)
	rearm()
	set_physics_process(not _nodes.is_empty())


func fitted() -> bool:
	return not _nodes.is_empty()


func capacity() -> int:
	return _nodes.size()


## Their nodes in the model: they come and go one by one.
func nodes() -> Array:
	return _nodes


func rearm() -> void:
	left = _nodes.size()
	_gone.resize(_nodes.size())
	_gone.fill(false)
	for n in _nodes:
		n.visible = true


## How many still hang on a pylon.
func on_station(station: int) -> int:
	var n := 0
	for k in _nodes.size():
		if not _gone[k] and k < heli.def.bomb_stations.size() and heli.def.bomb_stations[k] == station: n += 1
	return n


func _choose() -> int:
	for k in _nodes.size():
		if not _gone[k] and (picked.is_empty() or heli.def.bomb_stations[k] in picked): return k
	return -1


func stat(what: String) -> float:
	return float(KINDS[heli.def.bomb_kind][what])


## Drops the next one from the picked pylons. `safe`: unarmed, it does not go off.
func drop(safe := false) -> bool:
	var at := _choose()
	if at < 0:
		return false
	var n := _nodes[at]
	_gone[at] = true
	left -= 1
	var node := n.duplicate() as Node3D
	add_child(node)
	node.global_transform = n.global_transform
	n.visible = false
	falling.append({"pos": n.global_position, "vel": heli.fm.vel - heli.fm.basis.y * 1.5, "node": node, "safe": safe})
	dropped.emit(n.global_position)
	return true


func _fall(p: Vector3, v: Vector3, dt: float) -> Array:
	var w := v + Vector3.DOWN * G * dt
	w *= 1.0 - stat("drag") * w.length() * dt
	return [p + (v + w) * 0.5 * dt, w]             # the mean of both: the same path for long and short steps


var falls_for := 0.0                   # seconds, by the last impact_point()


## Where the next one would strike if it went now, INF when it would fall for longer than MAX_FALL.
func impact_point() -> Vector3:
	var p := heli.fm.pos
	var v := heli.fm.vel
	var t := 0.0
	falls_for = 0.0
	while t < MAX_FALL:
		var s := _fall(p, v, STEP)
		var g := float(heli.fm.ground_height.call(s[0]))
		if s[0].y <= g:
			var above := p.y - float(heli.fm.ground_height.call(p))
			var at := p.lerp(s[0], clampf(above / maxf(above + g - s[0].y, 0.001), 0.0, 1.0))
			at.y = float(heli.fm.ground_height.call(at))
			falls_for = t
			return at
		p = s[0]
		v = s[1]
		t += STEP
	return Vector3.INF


func _physics_process(dt: float) -> void:
	for i in range(falling.size() - 1, -1, -1):
		var b := falling[i]
		var from: Vector3 = b["pos"]
		var s := _fall(from, b["vel"], dt)
		var to: Vector3 = s[0]
		var g := float(heli.fm.ground_height.call(to))
		var hit := Vector3.INF
		if HeliRockets.hit_world.is_valid() and to.y - g < 40.0:
			hit = HeliRockets.hit_world.call(from, to)
		if hit == Vector3.INF and to.y <= g:
			hit = Vector3(to.x, g, to.z)
		if hit != Vector3.INF:
			falling.remove_at(i)
			(b["node"] as Node3D).queue_free()
			if b["safe"]:
				continue
			if blast.is_valid():
				blast.call(hit, stat("blast"), stat("damage"), from)
			exploded.emit(hit)
			continue
		b["pos"] = to
		b["vel"] = s[1]
		var node: Node3D = b["node"]
		node.global_position = to
		# its fins turn it into the wind
		var nose := (s[1] as Vector3).normalized()
		var want := Basis.looking_at(nose, Vector3.UP if absf(nose.y) < 0.98 else Vector3.RIGHT)
		node.global_basis = node.global_basis.orthonormalized().slerp(want, 1.0 - exp(-dt * 1.5))
