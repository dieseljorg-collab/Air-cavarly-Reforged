class_name MapStreamer
extends Node
## Streams the 12 x 12 km map in 768 m sections so a phone only holds what is near the camera:
## ground heights, terrain meshes in three levels of detail, roads and trees. The work runs on
## one background thread, nearest first; this node installs the results a few per frame and
## frees what the camera has left behind. Everything that is not near yet still has a coarse
## horizon mesh, made at start for the whole map (it is cheap).
##
## The Germany map is 9 times as big, so there only what is near the camera is looked at at all:
## sections (with their houses, Job.TOWN) in the 3 km blocks round it, and one mesh per block (Job.BLOCK)
## from there to as far as the camera sees. Far sections' heights are dropped again.
##
## Heights are kept once made (4 MB for the whole map) and keep being made in the background
## after the near work is done, so far-off soldiers and trucks find their ground ready.

## Full detail within this distance of a section's centre, half detail within the next.
const LOD_RANGE := [1150.0, 2300.0]
const LOD_HYSTERESIS := 250.0
## Trees within this distance (far stand-ins show to 3.2 km; near ones to 600 m).
const VEG_RANGE := 3300.0
const VEG_DROP := 3900.0
const MAX_PENDING := 4
const INSTALL_BUDGET_USEC := 4000
const PLAN_EVERY := 0.25
## Germany: blocks with their middle nearer than this are drawn section by section, the rest whole.
const BLOCK_NEAR := 5200.0
const BLOCK_FAR := 11200.0
const GERMAN_VEG_RANGE := 2900.0
const GERMAN_VEG_DROP := 3400.0
const HEIGHTS_DROP := 5500.0

enum Job { LOD0, LOD1, LOD2, VEG, HEIGHTS, TOWN, BLOCK }

var terrain: Terrain
var view: TerrainView
var veg: Vegetation                 # optional
var towns: GermanyTowns             # the Germany map's houses (set before setup())
## Where to stream round: the current camera if there is one, else `center`.
var center := Vector3.ZERO
## Background thread; false does the work on the main thread within a per-frame budget.
var threaded := true

var _thread: Thread
var _sem := Semaphore.new()
var _mutex := Mutex.new()
var _quit := false
var _pending: Array = []            # [Vector3i(sx, sz, job), payload], guarded by _mutex
var _done: Array = []               # [Vector3i, result], guarded by _mutex
var _queued := {}                   # Vector3i -> true (main thread only)
var _plan_t := 0.0
var _focus := Vector3.ZERO


func setup(t: Terrain, v: TerrainView, vg: Vegetation, at: Vector3) -> void:
	terrain = t
	view = v
	veg = vg
	center = at
	_focus = at
	load_now(at)
	if threaded and OS.get_processor_count() > 1:
		_thread = Thread.new()
		_thread.start(_worker, Thread.PRIORITY_LOW)
	else:
		threaded = false


func _exit_tree() -> void:
	if _thread:
		_mutex.lock()
		_quit = true
		_pending.clear()
		_mutex.unlock()
		_sem.post()
		_thread.wait_to_finish()
		_thread = null


## Make what the view at `at` needs right now, on this thread: near heights, full-detail
## ground, the horizon for the whole map and the nearest trees. The rest streams in.
func load_now(at: Vector3) -> void:
	_focus = at
	var c := Vector2(at.x, at.z)
	if terrain.germany:
		_load_germany(c)
		return
	terrain.build_near(c, LOD_RANGE[0] + 900.0)
	var store := terrain.snapshot()
	for sz in terrain.sections:
		for sx in terrain.sections:
			var s := Vector2i(sx, sz)
			var d := terrain.section_center(s).distance_to(c)
			if d < LOD_RANGE[0]:
				view.install(Vector3i(sx, sz, 0), view.chunk_arrays(store, s, 0))
			view.install(Vector3i(sx, sz, 2), view.chunk_arrays(store, s, 2))
			if veg and d < 1300.0:
				veg.install(s, veg.section_buffers(store, s))
	_update_visible()


## Do everything the current view wants, now (screenshots, tests, after a teleport).
func settle(at: Variant = null) -> void:
	if at != null:
		_focus = at
	else:
		_focus = _focus_now()
	_flush_worker()
	for guard in 2000:
		var jobs := _wanted(_focus, false)
		if jobs.is_empty():
			break
		var key: Vector3i = jobs[0][1]
		_install(key, _run(key, _payload(key)))
	_update_visible()


## Jobs still to do for the current view (0 when it is all there).
func work_left() -> int:
	return _wanted(_focus, false).size()


func _process(dt: float) -> void:
	if terrain == null:
		return
	var t0 := Time.get_ticks_usec()
	# results from the worker
	while Time.get_ticks_usec() - t0 < INSTALL_BUDGET_USEC:
		_mutex.lock()
		var r: Variant = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if r == null:
			break
		_queued.erase(r[0])
		_install(r[0], r[1])
	_plan_t -= dt
	if _plan_t > 0.0:
		return
	_plan_t = PLAN_EVERY
	_focus = _focus_now()
	_update_visible()
	_unload_far()
	var jobs := _wanted(_focus, true)
	if threaded:
		_mutex.lock()
		# keep the queue short and nearest-first: drop what was waiting, queue the best again
		for p in _pending:
			_queued.erase(p[0])
		_pending.clear()
		var added := 0
		for j in jobs:
			if _pending.size() >= MAX_PENDING:
				break
			var key: Vector3i = j[1]
			if _queued.has(key):
				continue                # the worker is on it
			_pending.append([key, _payload(key)])
			_queued[key] = true
			added += 1
		_mutex.unlock()
		for i in added:
			_sem.post()
	else:
		# no spare core: a little work per plan on this thread
		for j in jobs:
			if Time.get_ticks_usec() - t0 > INSTALL_BUDGET_USEC * 2:
				break
			var key: Vector3i = j[1]
			_install(key, _run(key, _payload(key)))


func _focus_now() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		return cam.global_position
	return center


func _worker() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		if _quit:
			_mutex.unlock()
			return
		var job: Variant = _pending.pop_front() if not _pending.is_empty() else null
		_mutex.unlock()
		if job == null:
			continue
		var res: Variant = _run(job[0], job[1])
		_mutex.lock()
		_done.append([job[0], res])
		_mutex.unlock()


## Wait for the worker to finish what it holds and install it.
func _flush_worker() -> void:
	if not threaded:
		return
	_mutex.lock()
	for p in _pending:
		_queued.erase(p[0])
	_pending.clear()
	_mutex.unlock()
	for guard in 400:
		_mutex.lock()
		var busy := not _queued.is_empty() and _done.is_empty()
		var r: Variant = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if r != null:
			_queued.erase(r[0])
			_install(r[0], r[1])
		elif busy:
			OS.delay_msec(5)
		else:
			break


# --- planning (main thread) ----------------------------------------------------------------
func _lod_for(d: float) -> int:
	if d < LOD_RANGE[0]:
		return 0
	if d < LOD_RANGE[1]:
		return 1
	return 2


## Every missing piece of work for a camera at `at`, most urgent first: [priority, key].
## `background`: also the heights of the whole map, after everything else.
func _wanted(at: Vector3, background: bool) -> Array:
	var c := Vector2(at.x, at.z)
	if terrain.germany:
		return _wanted_germany(c)
	var out := []
	var seen := {}
	for sz in terrain.sections:
		for sx in terrain.sections:
			var s := Vector2i(sx, sz)
			var d := terrain.section_center(s).distance_to(c)
			var lod := _lod_for(d)
			if lod < 2 and not view.meshes.has(Vector3i(sx, sz, lod)):
				_want_with_heights(out, seen, s, lod, d * (0.5 if lod == 0 else 0.8))
			if veg and d < VEG_RANGE and not veg.is_loaded(s):
				_want_with_heights(out, seen, s, Job.VEG, d + 300.0)
			if not view.meshes.has(Vector3i(sx, sz, 2)):
				_want(out, seen, Vector3i(sx, sz, Job.LOD2), d * 0.3)
			if background and not terrain.has_section(s):
				_want(out, seen, Vector3i(sx, sz, Job.HEIGHTS), d + 8000.0)
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## A job that reads the heights of the section and its neighbours: the heights first.
func _want_with_heights(out: Array, seen: Dictionary, s: Vector2i, job: int, prio: float) -> void:
	var ready := true
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var q := Vector2i(s.x + dx, s.y + dz)
			if q.x < 0 or q.y < 0 or q.x >= terrain.sections or q.y >= terrain.sections:
				continue
			if not terrain.has_section(q):
				ready = false
				_want(out, seen, Vector3i(q.x, q.y, Job.HEIGHTS), prio)
	if ready:
		_want(out, seen, Vector3i(s.x, s.y, job), prio)


func _want(out: Array, seen: Dictionary, key: Vector3i, prio: float) -> void:
	if seen.has(key):
		return
	seen[key] = true
	out.append([prio, key])


func _payload(key: Vector3i) -> Array:
	if key.z == Job.HEIGHTS or key.z == Job.LOD2 or key.z == Job.TOWN or key.z == Job.BLOCK:
		return []
	return terrain.snapshot()


func _update_visible() -> void:
	var c := Vector2(_focus.x, _focus.z)
	if terrain.germany:
		_show_germany(c)
		return
	for sz in terrain.sections:
		for sx in terrain.sections:
			var s := Vector2i(sx, sz)
			view.show_level(s, _lod_for(terrain.section_center(s).distance_to(c)))


func _unload_far() -> void:
	var c := Vector2(_focus.x, _focus.z)
	if terrain.germany:
		_unload_germany(c)
		return
	for key: Vector3i in view.meshes.keys():
		if key.z >= 2:
			continue
		var d := terrain.section_center(Vector2i(key.x, key.y)).distance_to(c)
		if d > LOD_RANGE[key.z] + LOD_HYSTERESIS:
			view.unload(key)
	if veg:
		for s: Vector2i in veg._loaded.keys():
			if terrain.section_center(s).distance_to(c) > VEG_DROP:
				veg.unload(s)


# --- the Germany map ---------------------------------------------------------------------------
static func _block_centre(origin: Vector2, b: Vector2i) -> Vector2:
	return origin + (Vector2(b) + Vector2(0.5, 0.5)) * GermanyGround.BLOCK_SIZE


## Blocks with their middle within `r` of c, the land beyond the map's edge included.
func _blocks_near(c: Vector2, r: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var past := int(terrain.germany.margin / GermanyGround.BLOCK_SIZE)
	var last := terrain.sections / GermanyGround.BLOCK - 1 + past
	var q := (c - terrain.origin) / GermanyGround.BLOCK_SIZE
	var k := int(ceil(r / GermanyGround.BLOCK_SIZE)) + 1
	for z in range(maxi(int(floor(q.y)) - k, -past), mini(int(floor(q.y)) + k, last) + 1):
		for x in range(maxi(int(floor(q.x)) - k, -past), mini(int(floor(q.x)) + k, last) + 1):
			if _block_centre(terrain.origin, Vector2i(x, z)).distance_to(c) < r:
				out.append(Vector2i(x, z))
	return out


## Drawn section by section: near, and on the map.
func _split(b: Vector2i, c: Vector2) -> bool:
	var n := terrain.sections / GermanyGround.BLOCK
	return b.x >= 0 and b.y >= 0 and b.x < n and b.y < n and _block_centre(terrain.origin, b).distance_to(c) < BLOCK_NEAR


func _wanted_germany(c: Vector2) -> Array:
	var out := []
	var seen := {}
	for b in _blocks_near(c, BLOCK_FAR):
		var bd := _block_centre(terrain.origin, b).distance_to(c)
		if not view.blocks.has(b):
			_want(out, seen, Vector3i(b.x, b.y, Job.BLOCK), bd * 0.3)
		if not _split(b, c):
			continue
		for j in GermanyGround.BLOCK:
			for i in GermanyGround.BLOCK:
				var s := b * GermanyGround.BLOCK + Vector2i(i, j)
				var d := terrain.section_center(s).distance_to(c)
				var lod := _lod_for(d)
				if lod < 2 and not view.meshes.has(Vector3i(s.x, s.y, lod)):
					_want_with_heights(out, seen, s, lod, d * (0.5 if lod == 0 else 0.8))
				if not view.meshes.has(Vector3i(s.x, s.y, 2)):
					_want(out, seen, Vector3i(s.x, s.y, Job.LOD2), d * 0.4)
				if veg and d < GERMAN_VEG_RANGE and not veg.is_loaded(s):
					_want(out, seen, Vector3i(s.x, s.y, Job.VEG), d + 300.0)
				if towns and d < GermanyTowns.RANGE and not towns.is_loaded(s):
					_want(out, seen, Vector3i(s.x, s.y, Job.TOWN), d * 0.9 + 100.0)
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func _show_germany(c: Vector2) -> void:
	for b: Vector2i in view.blocks:
		var whole := not _split(b, c)
		if not whole:
			# until its sections are there the block fills in for them
			for j in GermanyGround.BLOCK:
				for i in GermanyGround.BLOCK:
					var s := b * GermanyGround.BLOCK + Vector2i(i, j)
					if not view.meshes.has(Vector3i(s.x, s.y, 2)):
						whole = true
		view.blocks[b].visible = whole
		view.blocks[b].set_meta("whole", whole)
	for key: Vector3i in view.meshes:
		if key.z != 2:
			continue
		var s := Vector2i(key.x, key.y)
		var b := s / GermanyGround.BLOCK
		var want := _lod_for(terrain.section_center(s).distance_to(c))
		var shown := view.show_level(s, want)
		if view.blocks.has(b) and view.blocks[b].visible and shown >= 0:
			view.meshes[Vector3i(s.x, s.y, shown)].visible = false


func _unload_germany(c: Vector2) -> void:
	for key: Vector3i in view.meshes.keys():
		var d := terrain.section_center(Vector2i(key.x, key.y)).distance_to(c)
		if d > (LOD_RANGE[key.z] + LOD_HYSTERESIS if key.z < 2 else BLOCK_NEAR + 2800.0):
			view.unload(key)
	for b: Vector2i in view.blocks.keys():
		if _block_centre(terrain.origin, b).distance_to(c) > BLOCK_FAR + 1000.0:
			view.unload_block(b)
	if veg:
		for s: Vector2i in veg._loaded.keys():
			if terrain.section_center(s).distance_to(c) > GERMAN_VEG_DROP:
				veg.unload(s)
	if towns:
		for s: Vector2i in towns._loaded.keys():
			if terrain.section_center(s).distance_to(c) > GermanyTowns.DROP:
				towns.unload(s)
	terrain.drop_far(c, HEIGHTS_DROP)


func _load_germany(c: Vector2) -> void:
	terrain.build_near(c, LOD_RANGE[0] + 900.0)
	var store := terrain.snapshot()
	for job: Array in _wanted_germany(c):
		var key: Vector3i = job[1]
		if key.z == Job.LOD1 or key.z == Job.HEIGHTS:
			continue
		if key.z == Job.VEG and terrain.section_center(Vector2i(key.x, key.y)).distance_to(c) > 900.0:
			continue
		if key.z == Job.TOWN and terrain.section_center(Vector2i(key.x, key.y)).distance_to(c) > 1500.0:
			continue
		_install(key, _run(key, store))
	# LOD0 jobs only turn up once their heights are there: they were made above
	_update_visible()


# --- the work (any thread) -----------------------------------------------------------------
func _run(key: Vector3i, store: Array) -> Variant:
	var s := Vector2i(key.x, key.y)
	match key.z:
		Job.HEIGHTS:
			return terrain.make_section(s.x, s.y)
		Job.VEG:
			return veg.section_buffers(store, s)
		Job.TOWN:
			return towns.section_buffers(s)
		Job.BLOCK:
			return view.germany.block_arrays(s)
		_:
			return view.chunk_arrays(store, s, key.z)


func _install(key: Vector3i, res: Variant) -> void:
	var s := Vector2i(key.x, key.y)
	match key.z:
		Job.HEIGHTS:
			terrain.store_section(s.x, s.y, res)
		Job.VEG:
			if veg:
				veg.install(s, res)
		Job.TOWN:
			towns.install(s, res)
		Job.BLOCK:
			view.install_block(s, res)
		_:
			view.install(key, res)
			view.show_level(s, _lod_for(terrain.section_center(s).distance_to(Vector2(_focus.x, _focus.z))))
