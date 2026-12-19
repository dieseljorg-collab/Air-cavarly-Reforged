class_name ObstacleIndex
extends RefCounted
## Everything standing on the map that an aircraft can fly into, in 32 m cells for quick
## lookups: buildings, walls, hesco and towers (Settlements.obstacles, "solid"), and the trees of
## the map sections that are loaded ("trunk" and "foliage" boxes, added and dropped by
## Vegetation as sections come and go). The flight model asks for what is near it every step.
##
## Plain data, so it ports to another engine as-is.

const CELL := 32.0

var _cells := {}          # Vector2i -> Array of [AABB, kind, group]
var _groups := {}         # group -> Array of Vector2i cells it touches


## Add a box. `group` lets a whole batch (a map section's trees) be dropped together.
func add(box: AABB, kind: String, group: Variant = null) -> void:
	var entry := [box, kind, group]
	for cz in range(int(floor(box.position.z / CELL)), int(floor(box.end.z / CELL)) + 1):
		for cx in range(int(floor(box.position.x / CELL)), int(floor(box.end.x / CELL)) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				_cells[key] = []
			(_cells[key] as Array).append(entry)
			if group != null:
				if not _groups.has(group):
					_groups[group] = {}
				_groups[group][key] = true


func remove_group(group: Variant) -> void:
	if not _groups.has(group):
		return
	for key: Vector2i in _groups[group]:
		var keep := []
		for e: Array in _cells[key]:
			if e[2] != group:
				keep.append(e)
		_cells[key] = keep
	_groups.erase(group)


## Take one box out again (a wall knocked down: Destructibles).
func remove_box(box: AABB) -> void:
	for cz in range(int(floor(box.position.z / CELL)), int(floor(box.end.z / CELL)) + 1):
		for cx in range(int(floor(box.position.x / CELL)), int(floor(box.end.x / CELL)) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			var cell: Array = _cells[key]
			for i in cell.size():
				if cell[i][0] == box:
					cell.remove_at(i)
					break


## [[AABB, kind], ...] for every box within `radius` of `center` (horizontally, by cell, then by box).
func near(center: Vector3, radius: float) -> Array:
	var out := []
	var seen := {}
	var r2 := Rect2(center.x - radius, center.z - radius, radius * 2.0, radius * 2.0)
	for cz in range(int(floor(r2.position.y / CELL)), int(floor(r2.end.y / CELL)) + 1):
		for cx in range(int(floor(r2.position.x / CELL)), int(floor(r2.end.x / CELL)) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			for e: Array in _cells[key]:
				var b: AABB = e[0]
				if seen.has(e) or not r2.intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)):
					continue
				if b.position.y > center.y + radius or b.end.y < center.y - radius:
					continue
				seen[e] = true
				out.append([b, e[1]])
	return out


## The boxes a tree makes: a trunk up into the crown, and the crown (a little inside the drawn
## one, so a near miss stays a miss). `base` is the foot of the trunk.
static func tree_boxes(base: Vector3, crown_r: float, crown_lo: float, height: float, trunk_r: float) -> Array:
	return [
		[AABB(base - Vector3(trunk_r, 0.5, trunk_r), Vector3(trunk_r * 2.0, crown_lo + 0.5 + (height - crown_lo) * 0.4, trunk_r * 2.0)), "trunk"],
		[AABB(base + Vector3(-crown_r, crown_lo, -crown_r), Vector3(crown_r * 2.0, height - crown_lo, crown_r * 2.0)), "foliage"],
	]
