class_name FxSource
extends Node3D
## Something that goes on burning or smoking: an engine, a wreck, a leaking tank, a smoke grenade (Fx). Put it where
## it burns and set `on`. Standing still it makes flames and a column of smoke, moving it drags both behind it.

## flame: m high (0: none), smoke: colour (its alpha = how thick), w: m wide at first and in the end, life (s),
## rate: puffs a second standing still, up: m/s the smoke leaves at.  stands: never streams, a wreck that hops does not fly.
const KINDS := {
	"fire": {"flame": 2.2, "smoke": Color(0.06, 0.055, 0.05, 0.85), "w": Vector2(1.1, 6.0), "life": 5.0, "rate": 5.0, "up": 3.0},
	"smoke": {"flame": 0.0, "smoke": Color(0.13, 0.125, 0.12, 0.72), "w": Vector2(0.8, 4.5), "life": 4.0, "rate": 4.0, "up": 2.0},
	"wisp": {"flame": 0.0, "smoke": Color(0.55, 0.55, 0.55, 0.34), "w": Vector2(0.4, 2.4), "life": 2.2, "rate": 5.0, "up": 1.4},
	"mist": {"flame": 0.0, "smoke": Color(0.86, 0.88, 0.90, 0.34), "w": Vector2(0.2, 1.6), "life": 1.4, "rate": 9.0, "up": -2.0},
	"wreck": {"flame": 3.6, "smoke": Color(0.05, 0.047, 0.045, 0.9), "w": Vector2(2.4, 13.0), "life": 10.0, "rate": 2.6, "up": 5.0, "stands": true},
	"marker": {"flame": 0.0, "smoke": Color(1, 1, 1, 0.9), "w": Vector2(0.7, 9.0), "life": 9.0, "rate": 7.0, "up": 2.6, "stands": true},
}
## Moving faster than this (m/s) the smoke trails instead of rising.
const STREAMS := 7.0
const REACH := 3500.0

var kind: Dictionary
var on := false
## Stops by itself after so many seconds (INF: never) and dies down over the last third of them.
var left := INF
var size := 1.0
var colour := Color(0, 0, 0, 0)        # instead of the kind's own smoke
var _whole := 0.0
var _smoke_t := 0.0
var _flame_t := 0.0
var _last := Vector3.INF
var _last_t := 0.0
var _seg := 0


func _init(k: String, at := Vector3.ZERO, size_ := 1.0) -> void:
	kind = KINDS[k]
	position = at
	size = size_


func _process(dt: float) -> void:
	if not on:
		_last = Vector3.INF
		return
	var k := 1.0
	if left < INF:
		_whole = maxf(_whole, left)
		left -= dt
		if left <= 0.0:
			on = false
			return
		k = clampf(left / _whole * 3.0, 0.25, 1.0)
	var fx := Fx.me
	if fx == null or not is_visible_in_tree():
		_last = Vector3.INF
		return
	var at := global_position
	var far := fx._eye.distance_to(at)
	if far > REACH:
		_last = Vector3.INF
		return
	var share := Fx.share(at, 500.0)
	var w: Vector2 = kind["w"] * size
	var speed := 0.0
	if _last != Vector3.INF and fx.now > _last_t:
		speed = at.distance_to(_last) / (fx.now - _last_t)
	if speed > STREAMS and speed < 400.0 and not kind.has("stands"):
		_stream(fx, at, speed, k)
		return
	if _last == Vector3.INF or fx.now - _last_t > 0.1:
		_last = at
		_last_t = fx.now
	var c: Color = kind["smoke"] if colour.a == 0.0 else colour
	_smoke_t -= dt * float(kind["rate"]) * share
	if _smoke_t <= 0.0:
		_smoke_t = fx._about(1.0, 0.3)
		fx.put(fx._cloud() if w.y > 2.5 else Fx.WISP1 + fx._rng.randi() % 2, at + fx._any(0.25 * w.x) + Vector3(0, 0.3 * w.x, 0), fx._any(0.5) * size + Vector3(0, float(kind["up"]), 0) * sqrt(size),
			fx._about(float(kind["life"])), w.x, fx._about(w.y), fx._tint(c, c.a * k), 0.0, 0.5 * signf(float(kind["up"])), 0.6)
	var flame := float(kind["flame"]) * size * k
	if flame > 0.0:
		_flame_t -= dt * 11.0 * share
		if _flame_t <= 0.0:
			_flame_t = fx._about(1.0, 0.3)
			var o := fx._any(0.28 * flame) * Vector3(1, 0, 1)
			fx.put(Fx.FLAME1 + fx._rng.randi() % 2 + Fx.STANDING, at + o - Vector3(0, 0.1 * flame, 0), Vector3(0, 0.5, 0), fx._about(0.55), flame * 0.7, fx._about(flame * 1.35), Color(1, 0.86, 0.68, 0.95), 1.0, 0.0, 0.0)
			if fx._rng.randf() < 0.25:
				fx.put(fx._cloud(), at + o + Vector3(0, 0.4 * flame, 0), Vector3(0, 2.5, 0), 0.9, 0.5 * flame, 1.1 * flame, Color(0.06, 0.05, 0.05, 0.8), 1.5, 1.0)


## Flying: the fire is drawn out behind it and the smoke hangs in the air where it went.
func _stream(fx: Fx, at: Vector3, speed: float, k: float) -> void:
	var way := at - _last
	var flame := float(kind["flame"]) * size * k
	if way.length() < maxf(speed * 0.06, 0.8):
		return
	var c: Color = kind["smoke"] if colour.a == 0.0 else colour
	var w: Vector2 = kind["w"] * size
	var dt := fx.now - _last_t
	_seg += 1
	fx.trail(_last, at, _seg, float(kind["life"]), w.x * 0.7, w.y * 0.75, Color(c, c.a * k), 0.9 if flame > 0.0 else 0.0, 0.3, dt)
	if _seg % 2 == 0:
		fx.put(Fx.WISP1 + fx._rng.randi() % 2, at - way * 0.5, fx._any(0.8) + Vector3(0, 0.6, 0), float(kind["life"]) * 0.8, w.x * 0.8, fx._about(w.y * 0.95), fx._tint(c, c.a * 0.5 * k), 0.0, 0.3)
	if flame > 0.0:
		var v := way / dt
		for i in 2:
			fx.put(fx._cloud(), _last.lerp(at, fx._rng.randf()) + fx._any(0.12 * flame), v * 0.45 + fx._any(0.9), fx._about(0.38), 0.30 * flame, fx._about(0.75 * flame), Color(0.07, 0.06, 0.05, 0.9), 2.0, 0.6, 1.5)
		fx.put(Fx.JET + Fx.ALONG, at - way.normalized() * 0.5 * flame, -way.normalized(), 0.14, 0.55 * flame, 0.7 * flame, Color(1, 0.8, 0.55, 0.9), 1.0, 0.0, 0.0, -INF, 2.2)
	_last = at
	_last_t = fx.now
