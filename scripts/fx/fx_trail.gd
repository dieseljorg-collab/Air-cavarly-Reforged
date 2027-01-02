class_name FxTrail
extends RefCounted
## The smoke a thing leaves behind as it flies (Fx): call step() with where it is now, every frame or physics step. It
## lays one length of trail after the other, each joined to the last, whatever its speed.

## w: metres wide at first and in the end, life (s), colour, heat (the glow right behind a motor), step: m between
## lengths at the least, every: a loose puff after so many lengths, or the trail is a smooth band.
const KINDS := {
	"sam": {"w": Vector2(0.45, 4.6), "life": 8.0, "colour": Color(0.92, 0.92, 0.91, 0.85), "heat": 1.1, "step": 4.0, "every": 3},
	"rocket": {"w": Vector2(0.28, 2.6), "life": 2.6, "colour": Color(0.80, 0.80, 0.79, 0.7), "heat": 1.1, "step": 3.0, "every": 4},
	"atgm": {"w": Vector2(0.16, 1.5), "life": 2.2, "colour": Color(0.75, 0.75, 0.74, 0.42), "heat": 0.8, "step": 4.0, "every": 0},
	"artillery": {"w": Vector2(0.8, 6.0), "life": 5.0, "colour": Color(0.86, 0.84, 0.80, 0.85), "heat": 1.3, "step": 6.0, "every": 2},
	"vapour": {"w": Vector2(0.3, 0.75), "life": 1.1, "colour": Color(1.0, 1.0, 1.0, 1.0), "heat": 0.0, "step": 3.0, "every": 0},
	"flare": {"w": Vector2(0.35, 3.0), "life": 4.0, "colour": Color(0.95, 0.95, 0.94, 0.72), "heat": 1.2, "step": 1.2, "every": 3},
	"seat": {"w": Vector2(0.5, 3.2), "life": 3.0, "colour": Color(0.93, 0.92, 0.90, 0.85), "heat": 1.2, "step": 1.0, "every": 2},
	"bit": {"w": Vector2(0.5, 3.0), "life": 3.0, "colour": Color(0.12, 0.11, 0.10, 0.55), "heat": 0.0, "step": 1.2, "every": 3},
}

var kind: Dictionary
var _last := Vector3.INF
var _last_t := 0.0
var _n := 0


func _init(k: String) -> void:
	kind = KINDS[k]


## It starts again somewhere else.
func lift() -> void:
	_last = Vector3.INF


func step(at: Vector3) -> void:
	var fx := Fx.me
	if fx == null:
		return
	if _last == Vector3.INF:
		_last = at
		_last_t = fx.now
		return
	var way := at - _last
	var far := clampf(fx._eye.distance_to(at) / 400.0, 1.0, 4.0)        # longer lengths where nobody sees the joints
	var long := way.length()
	if long < float(kind["step"]) * far or fx.now <= _last_t:
		return
	var w: Vector2 = kind["w"]
	var c: Color = kind["colour"]
	if Fx.share(at, 2500.0) > 0.0:
		fx.trail(_last, at, _n, kind["life"], w.x, w.y, c, kind["heat"], 0.12, fx.now - _last_t)
		_n += 1
		var every := int(kind["every"])
		if every > 0 and _n % every == 0 and far < 2.5 and FramePace.now() < 2:
			fx.put(Fx.WISP1 + _n % 2, at, fx._any(0.5), float(kind["life"]) * 0.8, w.x * 1.1, w.y * 1.15, Color(c, c.a * 0.5), 0.0, 0.15)
	_last = at
	_last_t = fx.now
