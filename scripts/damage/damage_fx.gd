class_name DamageFx
extends Node3D
## Smoke and fire on the model where it is damaged: a smoke trail from each zone that is
## critical or destroyed, flames from one that is burning, and a puff of sparks on every hit.
## Engines, transmission, fuel and the tail boom smoke; the rest only spark. Placed from the
## zone centres in the damage file, so it works on any helicopter. Child of the model node.
##
## Battle damage you can see stays on the airframe (DamageMarks): bullet holes, cracked glass,
## soot from warheads and fires. Engines smoke thinly once damaged and black when critical, a
## leaking fuel cell trails a mist, and a boom torn off by a heavy round (HeliDamageModel.
## tail_separated) breaks away and falls (TailBreak). A hard crash bends the airframe and breaks bits
## off it (AirframeWreck). All of it goes again when it is repaired.

const SMOKERS := ["engine", "transmission", "fuel", "tail_boom", "main_rotor"]

var damage: HeliDamageModel
var _smoke := {}          # zone id -> FxSource
var _fire := {}
## The replay sets these (bit i = damage.zones[i] smoking / burning); -1 = read the damage model.
var forced_smoke := -1
var forced_fire := -1
var _index := {}          # zone id -> index in damage.zones
## The replay and co-op set this from the recorded/sent flags; -1 = read the damage model.
var forced_tail := -1
## Another player's aircraft or a replay ghost: its damage model isn't the real one, so marks stay
## until told otherwise.
var mirror := false
var marks: DamageMarks
var tail: TailBreak
var wreck: AirframeWreck
var _wisp := {}           # zone id -> thin smoke for a damaged (not yet critical) engine
var _mist: FxSource
var _sooted := {}         # zone id -> true once its fire has blackened the skin
var _whole := true        # nothing marked since the last repair
var _warm_cd := 30        # frames to the next DamageMarks.warm()
## Where the wreck goes when the tail comes off, how fast it was going, and the ground under it.
var world_parent: Node
var velocity: Callable = func() -> Vector3: return Vector3.ZERO
## (Torn-off parts keep it after the aircraft is gone: hand in a function that needs neither the aircraft nor this.)
var ground: Callable = func(_p: Vector3) -> float: return 0.0:
	set(g):
		ground = g
		if wreck:
			wreck.ground = g


func _init(d: HeliDamageModel) -> void:
	damage = d
	name = "DamageFx"


## The model the marks go on, and the nodes the tail cut must leave alone (main rotor).
func attach(model: Node3D, keep: Array[Node] = [], aircraft_id := "") -> void:
	marks = DamageMarks.new()
	model.add_child(marks)
	marks.setup(model, aircraft_id)
	wreck = AirframeWreck.new()
	model.add_child(wreck)
	wreck.setup(model, damage, marks)
	wreck.velocity = func() -> Vector3: return velocity.call()
	wreck.ground = ground
	var boom := _first_of("tail_boom")
	if boom:
		var cut := float(boom.p("tear_at_z", boom.center.z + boom.size.z * 0.1))
		tail = TailBreak.new(model, cut, keep)
		tail.marks = marks


func _first_of(system: String) -> HeliDamageModel.Zone:
	for z in damage.zones:
		if z.system == system and z.part_of == "":
			return z
	return null


func _ready() -> void:
	for i in damage.zones.size():
		_index[damage.zones[i].id] = i
	for z in damage.zones:
		if z.part_of != "" or not SMOKERS.has(z.system):
			continue
		var at := z.center + Vector3(0, z.size.y * 0.5 if z.shape == "box" else 0.0, 0)
		if z.system == "main_rotor":
			at = z.center
		_smoke[z.id] = _source("smoke", at)
		if z.system == "engine" or z.system == "fuel":
			_fire[z.id] = _source("fire", at)
		if z.system == "engine" or z.system == "transmission":
			_wisp[z.id] = _source("wisp", at)
	var fuel := _first_of("fuel")
	if fuel:
		# a leaking cell trails a thin vapour from underneath
		_mist = _source("mist", fuel.center - Vector3(0, fuel.size.y * 0.5, 0))


func _source(kind: String, at: Vector3) -> FxSource:
	var s := FxSource.new(kind, at)
	add_child(s)
	return s


## Sparks where a round hit (world space).
func spark(at: Vector3) -> void:
	Fx.hit_metal(at)


## Which zones smoke and burn right now, as bits (for the replay's recording).
static func zone_bits(d: HeliDamageModel) -> Vector2i:
	var smoke := 0
	var fire := 0
	for i in mini(d.zones.size(), 31):
		var z: HeliDamageModel.Zone = d.zones[i]
		if z.on_fire:
			fire |= 1 << i
		if z.status() >= HeliDamageModel.Status.CRITICAL or z.on_fire:
			smoke |= 1 << i
	return Vector2i(smoke, fire)


## A round struck at `point` going along `dir` (world space): sparks, and the hole it leaves.
## `cal`: calibre in mm (Ballistics.terminal); `heat`: a warhead that burst there.
func hit(point: Vector3, dir: Vector3, cal: float, heat := false) -> void:
	spark(point)
	if marks:
		var inv := marks.model.global_transform.affine_inverse()
		if marks.add_hit(inv * point, inv.basis * dir, cal, heat):
			_whole = false


## The airframe struck something (AirframeWreck's blow).
func strike(blow: Array, fresh := true) -> void:
	if wreck == null:
		return
	wreck.world_parent = world_parent
	wreck.strike(blow, fresh)
	_whole = false
	if fresh:
		var at := wreck.model.global_transform * (blow[0] as Vector3)
		spark(at)
		Fx.dust_cloud(at, Vector3(2.5, 0.3, 2.5), 2.6, 9, 3.0)


## The replay's stand-in: exactly these blows so far (it jumps to and fro in time).
func show_blows(list: Array) -> void:
	if wreck == null:
		return
	if list.size() < wreck.blows.size():
		if tail and tail.is_broken():
			tail.restore()             # it comes off again at once if it should be off
		wreck.restore()
		if marks:
			marks.clear()
	for i in range(wreck.blows.size(), mini(list.size(), AirframeWreck.MAX_BLOWS)):
		strike(list[i], i == list.size() - 1)


## Mended: holes, glass and soot gone, the tail back on.
func repaired() -> void:
	if marks:
		marks.clear()
	_sooted.clear()
	if tail and tail.is_broken():
		tail.restore()
	if wreck:
		wreck.restore()
	_whole = true


## Patched up in the field: flying again, with plates and tape where the holes were.
func patched() -> void:
	var list := marks.patches() if marks else []
	repaired()
	if marks:
		marks.put_on(list)


func _tail_state() -> bool:
	if forced_tail >= 0:
		return forced_tail != 0
	return damage.tail_separated


func _update_tail() -> void:
	if tail == null:
		return
	var off := _tail_state()
	if off and not tail.is_broken():
		var parent: Node = world_parent if world_parent and is_instance_valid(world_parent) else get_tree().current_scene
		if parent == null:
			parent = get_tree().root
		var d := tail.tear(parent, velocity.call(), ground)
		spark(d.global_position)
		_whole = false
	elif not off and tail.is_broken():
		tail.restore()


func _process(_dt: float) -> void:
	_update_tail()
	_warm_cd -= 1
	if marks and _warm_cd <= 0:
		_warm_cd = 4
		if marks.in_view_range():
			marks.warm()        # one mesh every few frames, before rounds start landing
	if not mirror and forced_smoke < 0 and not _whole and damage.rounds_hit == 0 and not damage.tail_separated and not damage.bent:
		# the damage model was reset (FOB repair finished, new flight)
		if damage.keep_wear:
			patched()
		else:
			repaired()
	if forced_smoke >= 0:
		for id: String in _smoke:
			(_smoke[id] as FxSource).on = forced_smoke & (1 << int(_index[id])) != 0
		for id: String in _fire:
			(_fire[id] as FxSource).on = forced_fire & (1 << int(_index[id])) != 0
		return
	for id: String in _smoke:
		var z := damage.zone(id)
		(_smoke[id] as FxSource).on = z.status() >= HeliDamageModel.Status.CRITICAL or z.on_fire
	for id: String in _fire:
		var z := damage.zone(id)
		(_fire[id] as FxSource).on = z.on_fire
		(_fire[id] as FxSource).size = 1.8 if damage.bent else 1.0
		if z.on_fire and z.fire_t > 2.0 and not _sooted.has(id) and marks:
			_sooted[id] = true
			_whole = false
			marks.add_scorch(z.center, maxf(z.size.x, z.size.z) * 1.1)
	for id: String in _wisp:
		var st := damage.zone(id).status()
		(_wisp[id] as FxSource).on = st == HeliDamageModel.Status.DAMAGED and not damage.zone(id).on_fire
	if _mist:
		_mist.on = damage.fuel_leak > 0.0 and damage.fuel > 0.0
