class_name TankTrack
extends MultiMeshInstance3D
## One track of the M1A1: 78 shoes following the line under the road wheels, round the idler, back
## over the return rollers and round the sprocket. The bottom run lies still on the ground while
## the tank drives over it. The line is the same one as in tools/abrams/exterior.py (track_path).

const LINKS := 78
const HALF_PITCH := 0.097
const SHOE := 0.045                  # half the thickness of a shoe
## Circles the track runs round, in order: (forward, up, radius).
const ROUND := [Vector3(-2.545, 0.42, 0.3175), Vector3(2.052, 0.42, 0.3175), Vector3(3.17, 0.90, 0.3175),
	Vector3(1.62, 1.13, 0.09), Vector3(-1.50, 1.13, 0.09), Vector3(-3.218, 0.87, 0.315)]

static var _path := PackedVector2Array()
static var _at := PackedFloat32Array()   # length of the line up to each point

var _x := 0.0
var _run := INF


func _init(link: Mesh, x: float) -> void:
	_x = x
	if _path.is_empty():
		_build()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = link
	multimesh.instance_count = LINKS
	custom_aabb = AABB(Vector3(x - 0.4, -0.05, -3.7), Vector3(0.8, 1.5, 7.4))
	run(0.0)


static func _build() -> void:
	var n := ROUND.size()
	for i in n:
		var a: Vector3 = ROUND[(i + n - 1) % n]
		var b: Vector3 = ROUND[i]
		var c: Vector3 = ROUND[(i + 1) % n]
		var a0 := _leave(a, b)
		var a1 := a0 + wrapf(_leave(b, c) - a0, -PI, PI)
		var m := maxi(1, int(absf(a1 - a0) / 0.12))
		for k in m + 1:
			var q := lerpf(a0, a1, float(k) / m)
			_path.append(Vector2(b.x + cos(q) * (b.z + SHOE), b.y + sin(q) * (b.z + SHOE)))
	_path.append(_path[0])
	_at.append(0.0)
	for i in range(1, _path.size()):
		_at.append(_at[i - 1] + _path[i].distance_to(_path[i - 1]))


## The angle at which a belt from circle a to circle b touches both.
static func _leave(a: Vector3, b: Vector3) -> float:
	var d := Vector2(b.x - a.x, b.y - a.y)
	return d.angle() - PI / 2.0 - asin(clampf((b.z - a.z) / d.length(), -1.0, 1.0))


static func length() -> float:
	return _at[_at.size() - 1]


static func point(d: float) -> Vector2:
	d = fposmod(d, length())
	var i := clampi(_at.bsearch(d), 1, _at.size() - 1)
	var span := _at[i] - _at[i - 1]
	return _path[i - 1].lerp(_path[i], (d - _at[i - 1]) / span if span > 0.0 else 0.0)


## The track after the tank has driven `metres` on it.
func run(metres: float) -> void:
	if absf(metres - _run) < 0.0005:
		return
	_run = metres
	var gap := length() / LINKS
	for k in LINKS:
		var d := k * gap - metres
		var a := point(d - HALF_PITCH)
		var b := point(d + HALF_PITCH)
		var mid := (a + b) * 0.5
		multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.RIGHT, (b - a).angle()), Vector3(_x, mid.y, -mid.x)))
