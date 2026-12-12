class_name FlightRecorder
extends RefCounted
## The last minute of one aircraft's flight, for the replay: a ring of states sampled RATE times
## a second (position, velocity, attitude, rotor RPM, levers, door guns, doors, lights, broken
## blades, smoking / burning zones) plus a short list of events (hits, rocket pairs, the crash).
##
## Plain logic, no scene nodes (ports to Unity). Kept in packed arrays: one minute at 30 Hz is
## about 230 KB. States use the same keys as the co-op aircraft state (CoopWorld), plus
## "smoke" / "fire" (bit i = damage zone i) and "seg" (a new number after a teleport, such as a
## restart, so playback cuts instead of sliding across the map).

const RATE := 30.0
const SECONDS := 60.0
const FLOATS := 20          # pos 3, vel 3, rot 4, rpm, collective, cyclic 2, pedals, gun_l 2, gun_r 2
const INTS := 5             # flags, doors, smoke, fire, seg
## Further than this between two samples is a teleport (a restart), not flight.
const CUT_DISTANCE := 60.0

var capacity := int(RATE * SECONDS)
var _t := PackedFloat64Array()
var _f := PackedFloat32Array()
var _i := PackedInt64Array()
var _head := 0              # oldest sample
var _count := 0
var _seg := 0
var _force_cut := false
var _last_pos := Vector3.INF
## [time, type, data]: "hit" (point in the aircraft's frame), "rockets", "crash".
var events: Array = []


func _init(seconds := SECONDS) -> void:
	capacity = maxi(int(RATE * seconds), 2)
	_t.resize(capacity)
	_f.resize(capacity * FLOATS)
	_i.resize(capacity * INTS)


func clear() -> void:
	_head = 0
	_count = 0
	_last_pos = Vector3.INF
	events.clear()


func size() -> int:
	return _count


func start_time() -> float:
	return _t[_head] if _count > 0 else 0.0


func end_time() -> float:
	return _t[(_head + _count - 1) % capacity] if _count > 0 else 0.0


func duration() -> float:
	return end_time() - start_time()


func time_at(k: int) -> float:
	return _t[(_head + k) % capacity]


## The next sample starts a new segment (the recording paused, e.g. while a co-op replay played).
func cut() -> void:
	_force_cut = true


## Store the aircraft's state at time `t` (seconds, rising).
func record(t: float, s: Dictionary) -> void:
	if _count > 0 and t <= end_time():
		return
	var pos: Vector3 = s["pos"]
	if _force_cut or (_last_pos != Vector3.INF and pos.distance_to(_last_pos) > CUT_DISTANCE):
		_seg += 1
	_force_cut = false
	_last_pos = pos
	var k: int
	if _count < capacity:
		k = (_head + _count) % capacity
		_count += 1
	else:
		k = _head
		_head = (_head + 1) % capacity
	_t[k] = t
	var vel: Vector3 = s.get("vel", Vector3.ZERO)
	var q: Quaternion = s.get("rot", Quaternion.IDENTITY)
	var cyc: Vector2 = s.get("cyclic", Vector2.ZERO)
	var gl: Vector2 = s.get("gun_l", Vector2.ZERO)
	var gr: Vector2 = s.get("gun_r", Vector2.ZERO)
	var vals := [pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, q.x, q.y, q.z, q.w,
		s.get("rpm", 0.0), s.get("collective", 0.0), cyc.x, cyc.y, s.get("pedals", 0.0), gl.x, gl.y, gr.x, gr.y, 0.0]
	var o := k * FLOATS
	for j in FLOATS:
		_f[o + j] = float(vals[j])
	o = k * INTS
	_i[o] = int(s.get("flags", 0))
	_i[o + 1] = int(s.get("doors", 0))
	_i[o + 2] = int(s.get("smoke", 0))
	_i[o + 3] = int(s.get("fire", 0))
	_i[o + 4] = _seg
	# events older than the oldest sample are gone with it
	var oldest := start_time()
	while not events.is_empty() and float(events[0][0]) < oldest:
		events.pop_front()


func add_event(t: float, type: String, data: Variant = null) -> void:
	events.append([t, type, data])


## Events with lo < time <= hi, oldest first.
func events_between(lo: float, hi: float) -> Array:
	var out := []
	for e in events:
		var et: float = e[0]
		if et > lo and et <= hi:
			out.append(e)
	return out


## The k-th stored state, oldest first.
func state(k: int) -> Dictionary:
	var idx := (_head + k) % capacity
	var o := idx * FLOATS
	var f := _f
	var n := idx * INTS
	return {
		"t": _t[idx],
		"pos": Vector3(f[o], f[o + 1], f[o + 2]),
		"vel": Vector3(f[o + 3], f[o + 4], f[o + 5]),
		"rot": Quaternion(f[o + 6], f[o + 7], f[o + 8], f[o + 9]).normalized(),
		"rpm": f[o + 10], "collective": f[o + 11], "cyclic": Vector2(f[o + 12], f[o + 13]),
		"pedals": f[o + 14], "gun_l": Vector2(f[o + 15], f[o + 16]), "gun_r": Vector2(f[o + 17], f[o + 18]),
		"flags": _i[n], "doors": _i[n + 1], "smoke": _i[n + 2], "fire": _i[n + 3], "seg": _i[n + 4],
	}


## Index of the last sample at or before `t` (0 if t is before the first).
func index_at(t: float) -> int:
	var lo := 0
	var hi := _count - 1
	if hi < 0 or t <= time_at(0):
		return 0
	if t >= time_at(hi):
		return hi
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if time_at(mid) <= t:
			lo = mid
		else:
			hi = mid
	return lo


## The state at time `t`, between the two samples around it (no blending across a cut).
func sample(t: float) -> Dictionary:
	if _count == 0:
		return {}
	var k := index_at(t)
	var a := state(k)
	if k >= _count - 1 or t <= float(a["t"]):
		return a
	var b := state(k + 1)
	if a["seg"] != b["seg"]:
		return a
	var span := float(b["t"]) - float(a["t"])
	var u := clampf((t - float(a["t"])) / maxf(span, 1e-4), 0.0, 1.0)
	return SnapshotBuffer.blend(a, b, u, span)


## Times where a new segment starts (for ticks on the replay's time bar).
func cut_times() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for k in range(1, _count):
		if _i[((_head + k) % capacity) * INTS + 4] != _i[((_head + k - 1) % capacity) * INTS + 4]:
			out.append(time_at(k))
	return out
