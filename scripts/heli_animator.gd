class_name HeliAnimator
extends RefCounted
## Drives every animation baked into the Black Hawk model (blackhawk.blend -> blackhawk.glb).
##
## Each Blender animation (NLA track) becomes a "channel" with a normalised value: 0 is the
## first frame and 1 the last. Several channels can move the same part at once (the cyclic's
## pitch and roll both tilt the stick and the swashplate), so instead of letting an
## AnimationPlayer play one clip at a time, this samples every clip and adds up how far each
## one moves each part from its own reference pose.
##
## Channels whose middle frame is the neutral pose (cyclic, pedals, attitude, VSI) take their
## reference at 0.5; the rest at 0. "Wrapping" channels (clock, heading, altimeter) accept
## values past 1 and keep turning; spin channels (main and tail rotor) take a phase in turns.

const CENTERED := ["Cyclic_Pitch", "Cyclic_Roll", "Pedals", "Gauge_AttitudePitch", "Gauge_AttitudeRoll", "Gauge_VerticalSpeed"]
const WRAPPING := ["Gauge_Clock", "Gauge_Heading", "Gauge_Altimeter"]
const SPINS := ["Rotor_Spin", "TailRotor_Spin"]

class Channel:
	var name: String
	var anim: Animation
	var ref_t := 0.0
	var value := 0.0
	var start := 0.0       # time of the clip's first key (Blender's frame 1 lands a frame in)
	var span := 1.0

	func time_at(v: float) -> float:
		return start + v * span
	var wrap := false
	var spin := false

class Entry:
	var ch: Channel
	var type: int
	var idx: int
	var ref_rot := Quaternion.IDENTITY
	var full_rot := Quaternion.IDENTITY    # rotation from the reference to the last frame
	var ref_pos := Vector3.ZERO
	var spin_axis := Vector3.UP
	var spin_turns := 1.0                  # rotor revolutions per animation cycle

class Part:
	var node: Node3D
	var base_rot := Quaternion.IDENTITY
	var base_pos := Vector3.ZERO
	var has_rot := false
	var has_pos := false
	var entries: Array[Entry] = []

var channels := {}      # name -> Channel
var _parts := {}        # Node3D -> Part
var missing_tracks := 0


func _init(model: Node) -> void:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	for p in players:
		_load_player(p as AnimationPlayer)


func _load_player(player: AnimationPlayer) -> void:
	player.stop()
	player.active = false        # we pose the parts ourselves
	var root := player.get_node_or_null(player.root_node)
	if root == null:
		root = player.get_parent()
	for full_name in player.get_animation_list():
		var anim := player.get_animation(full_name)
		var short := String(full_name).get_slice("/", String(full_name).get_slice_count("/") - 1)
		if short.begins_with("DoorGun"):
			continue    # the door guns are aimed and fired from code (door_guns.gd)
		var ch := Channel.new()
		ch.name = short
		ch.anim = anim
		ch.ref_t = 0.5 if short in CENTERED else 0.0
		ch.value = ch.ref_t
		ch.wrap = short in WRAPPING
		ch.spin = short in SPINS
		channels[short] = ch
		var first_key := INF
		for i in anim.get_track_count():
			if anim.track_get_key_count(i) > 1:
				first_key = minf(first_key, anim.track_get_key_time(i, 0))
		ch.start = 0.0 if first_key == INF else first_key
		ch.span = maxf(anim.length - ch.start, 0.0001)
		for i in anim.get_track_count():
			var type := anim.track_get_type(i)
			if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
				continue
			if _is_static(anim, i):
				continue    # the importer pads every clip with the rest pose of every part
			var path := anim.track_get_path(i)
			var node := root.get_node_or_null(NodePath(String(path.get_concatenated_names())))
			if not node is Node3D:
				missing_tracks += 1
				continue
			_add_entry(node as Node3D, ch, type, i)


func _is_static(anim: Animation, i: int) -> bool:
	var n := anim.track_get_key_count(i)
	if n <= 1:
		return true
	var first = anim.track_get_key_value(i, 0)
	for k in range(1, n):
		var v = anim.track_get_key_value(i, k)
		if first is Quaternion:
			if absf((first as Quaternion).dot(v)) < 0.999999:
				return false
		elif (first as Vector3).distance_to(v) > 0.00001:
			return false
	return true


func _add_entry(node: Node3D, ch: Channel, type: int, idx: int) -> void:
	var part: Part = _parts.get(node)
	if part == null:
		part = Part.new()
		part.node = node
		part.base_rot = node.quaternion
		part.base_pos = node.position
		_parts[node] = part
	var e := Entry.new()
	e.ch = ch
	e.type = type
	e.idx = idx
	if type == Animation.TYPE_ROTATION_3D:
		e.ref_rot = ch.anim.rotation_track_interpolate(idx, ch.time_at(ch.ref_t))
		e.full_rot = e.ref_rot.inverse() * ch.anim.rotation_track_interpolate(idx, ch.time_at(1.0))
		if not part.has_rot:
			part.base_rot = e.ref_rot
			part.has_rot = true
		elif not ch.spin:
			for first in part.entries:
				if first.type == Animation.TYPE_ROTATION_3D:
					part.base_rot = part.base_rot * _foreign_correction(first, e)
					break
		if ch.spin:
			_measure_spin(e, node)
	else:
		e.ref_pos = ch.anim.position_track_interpolate(idx, ch.time_at(ch.ref_t))
		if not part.has_pos:
			part.base_pos = e.ref_pos
			part.has_pos = true
		else:
			pass    # no part in this model has two clips moving it along the same path
	part.entries.append(e)


## Blender bakes each clip with the part's other clips frozen at whatever frame the scene was
## on (so the cyclic's pitch clip can hold the stick at full roll). The one pose both clips
## share is where each sits at the other's frozen value; find it, then move the second clip's
## frozen value to its own reference so the base pose is truly neutral.
func _foreign_correction(a: Entry, b: Entry) -> Quaternion:
	if a.type != Animation.TYPE_ROTATION_3D or a.ch.spin:
		return Quaternion.IDENTITY
	var best := INF
	var fb := b.ch.ref_t
	var steps := 40
	for i in steps + 1:
		var qa := a.ch.anim.rotation_track_interpolate(a.idx, a.ch.time_at(float(i) / steps))
		for j in steps + 1:
			var qb := b.ch.anim.rotation_track_interpolate(b.idx, b.ch.time_at(float(j) / steps))
			var d := qa.angle_to(qb)
			if d < best:
				best = d
				fb = float(j) / steps
	var at_frozen := b.ch.anim.rotation_track_interpolate(b.idx, b.ch.time_at(fb))
	return at_frozen.inverse() * b.ref_rot


## The turn between a spinning rotor's first two keys gives its axis and speed. If the keys were thinned out on export, fall back to the model's known values.
func _measure_spin(e: Entry, node: Node3D) -> void:
	var anim := e.ch.anim
	var keys := anim.track_get_key_count(e.idx)
	if keys >= 2:
		var q0: Quaternion = anim.track_get_key_value(e.idx, 0)
		var q1: Quaternion = anim.track_get_key_value(e.idx, 1)
		var dt := anim.track_get_key_time(e.idx, 1) - anim.track_get_key_time(e.idx, 0)
		var d := q0.inverse() * q1
		if d.w < 0.0:
			d = -d
		var a := d.get_angle()
		if a > 0.001 and dt > 0.0:
			e.spin_axis = d.get_axis()
			e.spin_turns = a / dt * e.ch.span / TAU
			return
	if node.name.begins_with("Tail"):
		e.spin_axis = Vector3.RIGHT
		e.spin_turns = 18.0
	else:
		e.spin_axis = Vector3.UP
		e.spin_turns = 4.0


func has(channel: String) -> bool:
	return channels.has(channel)

func names() -> Array:
	return channels.keys()

func set_value(channel: String, v: float) -> void:
	var ch: Channel = channels.get(channel)
	if ch == null:
		return
	ch.value = v if (ch.wrap or ch.spin) else clampf(v, 0.0, 1.0)

func get_value(channel: String) -> float:
	var ch: Channel = channels.get(channel)
	return ch.value if ch else 0.0


## Pose every animated part from the current channel values. Call once per frame.
func apply() -> void:
	for part: Part in _parts.values():
		var q := part.base_rot
		var p := part.base_pos
		for e in part.entries:
			var ch := e.ch
			if e.type == Animation.TYPE_ROTATION_3D:
				if ch.spin:
					q = q * Quaternion(e.spin_axis, fposmod(ch.value, 1.0) * e.spin_turns * TAU)
					continue
				var whole := 0
				var frac := ch.value
				if ch.wrap and frac > 1.0:
					whole = mini(int(floor(frac)), 64)
					frac -= float(whole)
				var d := e.ref_rot.inverse() * ch.anim.rotation_track_interpolate(e.idx, ch.time_at(frac))
				for _i in whole:
					d = e.full_rot * d
				q = q * d
			else:
				p += ch.anim.position_track_interpolate(e.idx, ch.time_at(ch.value)) - e.ref_pos
		if part.has_rot:
			part.node.quaternion = q.normalized()
		if part.has_pos:
			part.node.position = p
