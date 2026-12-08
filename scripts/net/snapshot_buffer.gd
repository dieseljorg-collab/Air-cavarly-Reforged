class_name SnapshotBuffer
extends RefCounted
## The last few states of one remote object (another player's aircraft), each stamped with the
## sender's clock. sample() plays them back a little in the past (`delay`), interpolating between
## the two around that moment, so motion stays smooth through network jitter and the odd lost
## packet. If the next state is late it carries on along the last velocity for a short while.
##
## Plain logic, no scene nodes (ports to Unity). States are Dictionaries; "pos" is interpolated
## with its "vel" (Hermite, so curves stay round), Quaternions slerp, floats and Vector2/3 lerp,
## anything else (flags, bits) is taken from the older state.

## Seconds behind the newest state that we draw. Two to three send intervals at 20 Hz.
var delay := 0.12
## How far past the newest state we keep extrapolating before freezing.
var max_extrapolate := 0.35

var _times := PackedFloat64Array()
var _states: Array[Dictionary] = []
var _offset := INF               # our clock minus the sender's, smallest seen (least delayed)

const KEEP := 32


func size() -> int:
	return _states.size()


func clear() -> void:
	_times.clear()
	_states.clear()
	_offset = INF


## A state sent at `sent` (sender's clock, seconds) arrived at `now` (our clock).
func push(sent: float, now: float, state: Dictionary) -> void:
	if not _times.is_empty() and sent <= _times[_times.size() - 1]:
		return                   # late or duplicate: a newer one is already here
	var o := now - sent
	if _offset == INF or o < _offset:
		_offset = o              # a faster packet: the link is at least this quick
	else:
		_offset += (o - _offset) * 0.01      # follow slow clock drift and a slower link
	_times.append(sent)
	_states.append(state)
	if _states.size() > KEEP:
		_times.remove_at(0)
		_states.remove_at(0)


## Seconds since the newest state arrived, on our clock (INF if none yet).
func age(now: float) -> float:
	if _times.is_empty():
		return INF
	return now - (_times[_times.size() - 1] + _offset)


## The state to draw at `now` (our clock). Empty until the first state arrives.
func sample(now: float) -> Dictionary:
	var n := _states.size()
	if n == 0:
		return {}
	var t := now - _offset - delay
	if n == 1 or t <= _times[0]:
		return _states[0] if t <= _times[0] else _extrapolate(n - 1, t)
	if t >= _times[n - 1]:
		return _extrapolate(n - 1, t)
	var i := n - 2
	while i > 0 and _times[i] > t:
		i -= 1
	var t0 := _times[i]
	var t1 := _times[i + 1]
	var u := clampf((t - t0) / maxf(t1 - t0, 1e-4), 0.0, 1.0)
	return blend(_states[i], _states[i + 1], u, t1 - t0)


func _extrapolate(i: int, t: float) -> Dictionary:
	var s := _states[i].duplicate()
	var dt := clampf(t - _times[i], 0.0, max_extrapolate)
	if s.has("pos") and s.has("vel"):
		s["pos"] = (s["pos"] as Vector3) + (s["vel"] as Vector3) * dt
	return s


## Between states `a` and `b`, `u` of the way (0..1), `span` seconds apart.
static func blend(a: Dictionary, b: Dictionary, u: float, span: float) -> Dictionary:
	var out := {}
	for k in a:
		var va: Variant = a[k]
		var vb: Variant = b.get(k, va)
		if k == "pos" and a.has("vel") and b.has("vel"):
			out[k] = hermite(va, a["vel"], vb, b["vel"], u, span)
		elif va is Quaternion:
			out[k] = (va as Quaternion).slerp(vb, u)
		elif va is float and vb is float:
			out[k] = lerpf(va, vb, u)
		elif (va is Vector3 and vb is Vector3) or (va is Vector2 and vb is Vector2):
			out[k] = va.lerp(vb, u)
		else:
			out[k] = va
	return out


## Cubic Hermite between p0 (velocity v0) and p1 (v1), `span` seconds apart.
static func hermite(p0: Vector3, v0: Vector3, p1: Vector3, v1: Vector3, u: float, span: float) -> Vector3:
	var u2 := u * u
	var u3 := u2 * u
	return p0 * (2.0 * u3 - 3.0 * u2 + 1.0) + v0 * span * (u3 - 2.0 * u2 + u) \
		+ p1 * (-2.0 * u3 + 3.0 * u2) + v1 * span * (u3 - u2)
