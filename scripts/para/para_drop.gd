class_name ParaDrop
extends Node3D
## Paratroopers out of a C-130's side doors. The player's own Hercules has one, and so has each AI Hercules that
## brings some (Airlift). Everyone who rides along wears his parachute once the aeroplane is in the air.
##
## The DROP TROOPS button (or the jump light in the cockpit) goes through the real steps:
##   1  HOOK UP      the doors open, red light, they stand up, hook their static lines on and shuffle to the doors
##   2  GREEN LIGHT  one leaves every half second, the two doors in turn
##   3  RED LIGHT    stops them; green again lets the rest go
## A ring on the ground shows where the next man would come down, and with a DROP ZONE chosen there is a countdown.
## 500 ft or more over the ground, 90 to 150 kt, wings level.

const LOW := 150.0                   # m over the ground: lowest for a static line jump (500 ft)
const SLOW := 90.0                   # kt
const FAST := 150.0
const BANK := 20.0
const KNOTS := 1.94384
const GAP := 1.0                     # s between two men out of the same door
const FRONT := 3.70                  # m aft: the first in line, and how close they stand behind each other
const CLOSE := 0.58
const RUSH := 4.0                    # s the player may hesitate in the door before the jumpmaster helps
const WINDY := 6.7                   # m/s (13 kt): more than that and men get hurt
const DOORS_SHUT := 9.0              # s after the last one
const DOOR_NAMES: Array[String] = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
const YELLOW := Color(0.86, 0.70, 0.12)

signal jumped(b: SoldierBrain)
signal landed(b: SoldierBrain)
signal all_down

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls          # null: an AI aircraft
var audio: GameAudio
var cargo: CargoOps                  # it knows the drop zone the player chose
var zone := {}                       # an AI aircraft's own drop zone
var sq: Squad
var obstacles: Callable
var ground: Callable
var phase := ""                      # "", hook, ready, go
var men: Array[ParaJump] = []        # inside, first to go first
var out: Array[ParaJump] = []        # outside, until they are out of their harness
var count := 0                       # of this drop
var injured := 0
var misses: Array[float] = []        # m from the drop zone
var aim := Vector3.INF

var _down: Array[SoldierBrain] = []  # landed on this drop
var _next := {-1.0: 0.0, 1.0: 0.0}
var _kit_t := 0.0
var _aim_t := 0.0
var _shut_t := 0.0
var _green_t := 0.0
var _mark: MeshInstance3D
var _lines: MeshInstance3D
var _trail: Array[Dictionary] = []   # static lines left hanging out of the doors: {side, t}
var _lights := {}
var _rng := RandomNumberGenerator.new()


func setup(h: Helicopter, b: Battlefield, c: TouchControls, a: GameAudio, squad: Squad, p_cargo: CargoOps = null, p_obstacles := Callable()) -> void:
	heli = h
	battle = b
	controls = c
	audio = a
	sq = squad
	sq.para = self
	cargo = p_cargo
	obstacles = p_obstacles
	ground = h.fm.ground_height
	_rng.randomize()
	_mark = CargoOps.ring(Color(0.45, 1.0, 0.45))
	add_child(_mark)
	_lines = MeshInstance3D.new()
	_lines.mesh = ImmediateMesh.new()
	_lines.top_level = true
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_color = YELLOW
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lines.material_override = m
	add_child(_lines)
	heli.was_reset.connect(_strip)
	heli.aircraft_changed.connect(_strip)
	if controls:
		controls.action.connect(func(id: String) -> void:
			if id == "para_drop":
				press())


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)


func _sound(key: String, pitch: float, at: Vector3) -> void:
	if audio:
		audio.play_at(key, at, 0.0, pitch, false)


func fitted() -> bool:
	return heli.def.para_doors


func in_flight() -> bool:
	return not heli.fm.on_ground and not heli.fm.crashed


## Whoever still sits or stands inside is an ordinary passenger again.
func _strip() -> void:
	for j in men:
		j.brain.jump = null
	men.clear()
	_trail.clear()
	phase = ""
	_shut_t = 0.0


func busy() -> bool:
	return phase != "" or not out.is_empty()


func height() -> float:
	return heli.fm.pos.y - float(ground.call(heli.fm.pos))


# --- who jumps ------------------------------------------------------------------------------------------------
func _kit(dt: float) -> void:
	_kit_t -= dt
	if _kit_t > 0.0:
		return
	_kit_t = 0.4
	for s in battle.soldiers:
		if s.jump == null and s.state == SoldierBrain.State.RIDING and battle._in_squad(s, sq) and not s.wounded and not battle.keep_aboard.has(s.id):
			add(s)
	for k in range(men.size() - 1, -1, -1):          # hit in the cabin: he stays in his seat
		var s := men[k].brain
		if s.wounded or s.state != SoldierBrain.State.RIDING:
			s.jump = null
			men.remove_at(k)


## `s`, already in a seat, gets his parachute.
func add(s: SoldierBrain) -> ParaJump:
	var j := ParaJump.new(s)
	var d := heli.def
	var i := int(battle._seat_of.get(s.id, 0)) % maxi(d.seats.size(), 1)
	var p := d.seats[i]
	j.seat = Vector3(p.x, d.cabin_floor, p.z)
	j.seat_yaw = d.seat_yaws[i]
	j.side = signf(p.x)
	j.at = j.seat
	j.yaw = j.seat_yaw
	j.steerable = s is MarineBrain                # the player
	s.jump = j
	men.append(j)
	_sort()
	if phase != "":
		j.wait = 0.2
		j.to(ParaJump.UP)
	return j


## The player first, then whoever sits nearest the door.
func _sort() -> void:
	men.sort_custom(func(a: ParaJump, b: ParaJump) -> bool:
		if a.steerable != b.steerable:
			return a.steerable
		return a.seat.z > b.seat.z if a.seat.z != b.seat.z else a.side > b.side)


func _line(side: float) -> Array[ParaJump]:
	var l: Array[ParaJump] = []
	for j in men:
		if j.side == side:
			l.append(j)
	return l


# --- the button ------------------------------------------------------------------------------------------------
func press() -> void:
	if not fitted():
		return
	if not in_flight():
		return
	_kit_t = 0.0
	_kit(0.0)
	if men.is_empty():
		_say("NO PARATROOPERS ABOARD" if out.is_empty() else "EVERYBODY IS OUT", 2.0)
		return
	match phase:
		"":
			hook_up()
		"hook":
			_say("STILL HOOKING UP", 1.5)
		"ready":
			var why := problem()
			if why != "":
				_say(why, 3.0)
			else:
				green()
		"go":
			_red("RED LIGHT: JUMP STOPPED")


## The cockpit's jump light: GREEN lets them go, off GREEN stops them.
func jump_light(green_: bool) -> void:
	if green_ and phase == "":
		press()                                   # nobody has hooked up yet: that comes first
	elif green_ != (phase == "go") and phase in ["ready", "go"]:
		press()


func hook_up() -> void:
	phase = "hook"
	count = 0
	injured = 0
	_down.clear()
	misses.clear()
	_trail.clear()
	_shut_t = 0.0
	heli.set_doors(DOOR_NAMES, true)
	var k := 0
	for j in men:
		j.wait = k * 0.07 + _rng.randf() * 0.25
		j.to(ParaJump.UP)
		k += 1
	_sound("caution_chime", 0.9, heli.fm.pos)
	_say("RED LIGHT: STAND UP, HOOK UP", 3.0)


func green() -> void:
	phase = "go"
	_green_t = 0.0
	_next = {-1.0: 0.0, 1.0: GAP * 0.5}
	if men.any(func(j: ParaJump) -> bool: return j.steerable):
		_next[-1.0] = GAP * 0.5
		_next[1.0] = 0.0
	_sound("caution_chime", 1.25, heli.fm.pos)
	_say("GREEN LIGHT: GO", 1.5)


func _red(text: String) -> void:
	phase = "ready"
	_say(text, 3.0)


## Why nobody can jump now, or "".
func problem() -> String:
	var fm := heli.fm
	if not in_flight():
		return "NO JUMP"
	if height() < LOW:
		return "TOO LOW TO JUMP: %d FT OR MORE" % int(LOW * HeliFlightModel.FT + 8.0)
	if absf(fm.bank_deg()) > BANK:
		return "LEVEL THE WINGS"
	if fm.airspeed_kt() > FAST:
		return "TOO FAST TO JUMP: BELOW %d KT" % int(FAST)
	return ""


## Everyone hooked up, the first two in the doors.
func set_to_go() -> bool:
	return phase in ["ready", "go"]


## What the button does next.
func title() -> String:
	return {"": "HOOK UP", "hook": "HOOKING UP", "ready": "GREEN LIGHT", "go": "RED LIGHT"}[phase]


# --- every step ---------------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if heli and not get_tree().paused:
		step(dt)


func step(dt: float) -> void:
	_falling(dt)
	if fitted():
		_cabin(dt)
	if controls:
		_status(dt)


func _cabin(dt: float) -> void:
	if heli.fm.crashed or (heli.fm.on_ground and heli.fm.vel.length() < 30.0):
		if not men.is_empty() or phase != "":
			if phase != "":
				heli.set_doors(DOOR_NAMES, false)
			_strip()
		_shut(dt)
		return
	_kit(dt)
	_shut(dt)
	if phase == "go":
		_green_t += dt
		var why := problem()
		if why != "":
			_red("RED LIGHT: " + why)
	var steady := heli.doors_open(DOOR_NAMES) > 0.95
	for side: float in [-1.0, 1.0]:
		_next[side] -= dt
		var l := _line(side)
		var place := 0
		for j in l:
			j.t += dt
			match j.stage:
				ParaJump.UP:
					if j.t < j.wait:
						j.brain.pos = (Transform3D(heli.fm.basis, heli.fm.pos) * j.at)
						place += 1
						steady = false
						continue
					if j.t - j.wait >= ParaJump.UP_TIME:
						j.hooked = true
						j.at += Basis(Vector3.UP, j.yaw) * Vector3(0, 0, -0.2)       # the clip ends a step ahead
						j.to(ParaJump.STAND)
					steady = false
				ParaJump.STAND:
					var in_place := j.walk(dt, Vector3(side * ParaJump.AISLE, heli.def.cabin_floor, FRONT - CLOSE * (place - 1)), PI)
					if place == 0:
						if heli.doors_open(DOOR_NAMES) > 0.95:
							j.to(ParaJump.DOOR)
					steady = steady and (in_place or place == 0)
				ParaJump.DOOR:
					var there := j.walk(dt, Vector3(side * (heli.def.cabin_half_width - ParaJump.SILL), heli.def.cabin_floor, heli.def.door_z), -PI * 0.5 * side, 1.9)
					steady = steady and there
					if there and phase == "go" and _next[side] <= 0.0 and (not j.steerable or j.brain.get_meta("go", false) or _green_t > RUSH):
						j.to(ParaJump.EXIT)
						_next[side] = GAP
				ParaJump.EXIT:
					var k := clampf(j.t / ParaJump.EXIT_TIME, 0.0, 1.0)
					j.at.x = side * (heli.def.cabin_half_width - ParaJump.SILL + 1.15 * k * k)
					j.at.y = heli.def.cabin_floor + 0.16 * sin(PI * k)
					if k >= 1.0:
						_out(j)
						continue
					if k > 0.3:
						place -= 1                    # the next one may come up
			if j.stage == ParaJump.DOOR or j.stage == ParaJump.EXIT:
				place = maxi(place, 0)
			place += 1
			j.brain.pos = Transform3D(heli.fm.basis, heli.fm.pos) * j.at
			j.brain.facing = atan2(heli.fm.basis.z.x, heli.fm.basis.z.z) + j.yaw
	if phase == "hook" and steady and not men.is_empty():
		phase = "ready"
		_say("STANDING IN THE DOOR: GREEN LIGHT WHEN YOU ARE READY", 3.0)
	if phase != "" and men.is_empty():
		phase = ""
		_shut_t = DOORS_SHUT
		_say("ALL %d ARE OUT" % count if count > 1 else "HE IS OUT", 2.5)


func _shut(dt: float) -> void:
	for l in _trail:
		l["t"] += dt
	if _shut_t > 0.0:
		_shut_t -= dt
		if _shut_t <= 0.0:
			_trail.clear()
			heli.set_doors(DOOR_NAMES, false)


func _out(j: ParaJump) -> void:
	men.erase(j)
	out.append(j)
	count += 1
	var x := Transform3D(heli.fm.basis, heli.fm.pos)
	j.leave(x, heli.fm.vel)
	j.brain.state = SoldierBrain.State.JUMP
	j.brain.crouched = false
	j.brain.pos = j.frame(x).origin
	j.canopy = Parachute.new("mc1" if j.steerable else "t10")
	get_parent().add_child(j.canopy)
	_trail.append({"side": j.side, "t": 0.0, "man": j})
	jumped.emit(j.brain)


func _falling(dt: float) -> void:
	if out.is_empty():
		return
	var plane := Transform3D(heli.fm.basis, heli.fm.pos)
	var wind := heli.fm.wind
	for k in range(out.size() - 1, -1, -1):
		var j := out[k]
		if j.stage == ParaJump.AIR:
			var g := float(ground.call(j.fall.pos))
			var w := wind * clampf((j.fall.pos.y - g) / 60.0, 0.45, 1.0)          # less of it near the ground
			var was := j.fall.stage
			j.choose_spot(g, w, _clear)
			j.step_air(dt, w, plane, g)
			if was == ParachuteFall.STREAM and j.fall.stage == ParachuteFall.FILL:
				_sound("a10_pop", 0.55, j.fall.pos)
			if j.stage == ParaJump.ROLL:
				_land(j, w)
		else:
			j.step_ground(dt)
			j.touch.y = float(ground.call(j.touch))
			if j.hurt and j.stage == ParaJump.GET_UP:
				j.to(ParaJump.DONE)
		j.brain.pos = j.frame(plane).origin if j.stage != ParaJump.AIR else j.frame(plane).origin
		j.brain.facing = j.fall.heading
		if j.stage == ParaJump.DONE:
			out.remove_at(k)
			_finish(j)
	if out.is_empty() and men.is_empty():
		_report()


func _clear(p: Vector3) -> bool:
	if float(ground.call(p)) < Terrain.WATER_LEVEL + 0.1:
		return false
	return not obstacles.is_valid() or (obstacles.call(p, 1.6) as Array).is_empty()


func _land(j: ParaJump, wind: Vector3) -> void:
	var v := Vector2(j.fall.vel.x, j.fall.vel.z).length()
	j.canopy.touch_down(j.touch, wind)
	var risk := 0.015 + 0.05 * maxf(0.0, maxf(v, wind.length()) - WINDY)
	j.hurt = not j.steerable and _rng.randf() < risk
	if not target().is_empty():
		misses.append(Vector2(j.touch.x, j.touch.z).distance_to(target()["center"]))
	if _down.is_empty():
		battle.gather_squad(j.touch, sq)
	_down.append(j.brain)
	_sound("hit_dirt_1", 0.6, j.touch)


func _finish(j: ParaJump) -> void:
	var b := j.brain
	b.jump = null
	b.pos = j.touch
	b.facing = j.fall.heading
	b._has_goal = false
	if b.is_dead():
		landed.emit(b)
		return
	if j.hurt:
		injured += 1
		b.wound()
	else:
		b.state = SoldierBrain.State.GUARD if b is MarineBrain else SoldierBrain.State.REGROUP
	landed.emit(b)


func _report() -> void:
	var mid := Vector3.ZERO
	var n := 0
	for s in _down:
		if s.alive():
			mid += s.pos
			n += 1
	if n > 0:
		battle.move_squad_to(mid / n, sq)
	var text := "%d PARATROOPERS DOWN" % count
	if injured > 0:
		text += ", %d HURT" % injured
	if not misses.is_empty():
		var sum := 0.0
		for d in misses:
			sum += d
		text += ", %d M FROM THE SMOKE" % int(sum / misses.size())
	_say(text, 4.0)
	all_down.emit()


# --- where they come down --------------------------------------------------------------------------------------------
func target() -> Dictionary:
	return cargo.zone if cargo else zone


## Where a man who jumped now would land.
func where() -> Vector3:
	var fm := heli.fm
	return where_from(fm.pos + fm.vel * ParaJump.EXIT_TIME + fm.basis * Vector3(0, 2.4, heli.def.door_z), fm.vel, fm.wind, ground)


static func where_from(at: Vector3, speed: Vector3, wind: Vector3, p_ground: Callable) -> Vector3:
	var f := ParachuteFall.make("t10", at, speed)
	f.open(0.9)
	for i in 120:
		f.step(0.08, wind)
		if f.stage == ParachuteFall.OPEN and f.age > 1.0:
			break
	for i in 3:                                          # the ground there, not here
		var left := (f.pos.y - ParaJump.SHOULDERS - float(p_ground.call(f.pos))) / f.sink
		if absf(left) < 0.3:
			break
		f.pos += (Vector3(wind.x, 0, wind.z) * 0.95 + Vector3.DOWN * f.sink) * left
	f.pos.y = float(p_ground.call(f.pos))
	return f.pos


## With the next man landing at `p`: seconds until the green light, and metres the zone lies to the right.
func to_go(p: Vector3) -> Vector2:
	var flat := Vector2(heli.fm.vel.x, heli.fm.vel.z)
	var speed := maxf(flat.length(), 1.0)
	var go := flat / speed
	var c: Vector2 = target()["center"]
	var miss := c - Vector2(p.x, p.z)
	var longest := maxi(_line(-1.0).size(), _line(1.0).size())
	var stick := maxf(longest - 0.5, 0.0) * GAP * 0.5               # the middle man belongs on the smoke
	if men.any(func(j: ParaJump) -> bool: return j.steerable):
		stick *= 0.4                                                # the player goes first and steers
	return Vector2(miss.dot(go) / speed - stick, miss.dot(Vector2(-go.y, go.x)))


func cue() -> String:
	var why := problem()
	if why != "":
		return why
	if aim == Vector3.INF:
		return ""
	var fm := heli.fm
	var z := target()
	if z.is_empty() or Vector2(fm.pos.x, fm.pos.z).distance_to(z["center"]) > 6000.0:
		return "THEY LAND %d M AHEAD" % int(Vector2(aim.x - fm.pos.x, aim.z - fm.pos.z).length())
	var to := to_go(aim)
	var text := "PAST THE DROP ZONE" if to.x < -1.5 else ("GREEN LIGHT NOW" if to.x < 0.8 else "GREEN LIGHT IN %d S" % ceili(to.x))
	if absf(to.y) > 20.0:
		text += "   %d M %s" % [int(absf(to.y)), "RIGHT" if to.y > 0.0 else "LEFT"]
	return text


func _status(dt: float) -> void:
	_aim_t -= dt
	if not (fitted() and in_flight()) or men.is_empty():
		aim = Vector3.INF
		_mark.visible = false
		controls.weapon_buttons.erase("para_drop")
		controls.weapon_trigger.erase("para_drop")
	else:
		if _aim_t <= 0.0:
			_aim_t = 0.25
			aim = where() if phase != "" else Vector3.INF
		_mark.visible = aim != Vector3.INF
		if _mark.visible:
			_mark.global_position = aim + Vector3(0, 1.5, 0)
		controls.weapon_buttons["para_drop"] = {"label": {"": "HOOK UP", "hook": "WAIT", "ready": "GREEN", "go": "RED"}[phase], "count": men.size(),
			"hue": {"": Color(1.0, 0.72, 0.2), "hook": Color(1.0, 0.72, 0.2), "ready": Color(0.3, 0.9, 0.35), "go": Color(0.95, 0.3, 0.2)}[phase]}
		var line := "%d PARATROOPERS%s" % [men.size(), {"": "", "hook": ": HOOKING UP", "ready": ": IN THE DOOR", "go": ": JUMPING"}[phase]]
		if phase != "":
			line += "   " + cue()
		heli.load_line = line if heli.load_line == "" else heli.load_line + "   " + line
	var up := out.filter(func(j: ParaJump) -> bool: return j.stage == ParaJump.AIR).size()
	if up > 0:
		var line := "%d UNDER CANOPY" % up
		heli.load_line = line if heli.load_line == "" else heli.load_line + "   " + line


# --- drawing ---------------------------------------------------------------------------------------------------------
func _process(_dt: float) -> void:
	if heli == null:
		return
	var ahead := 0.0
	if BatterySaver.glides():
		ahead = Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	for j in out:
		if j.stage == ParaJump.AIR:
			j.canopy.show_fall(j.fall)
			if j.canopy.visible:
				j.canopy.global_position += j.fall.vel * ahead
	_draw_lines(ahead)
	_show_lights()


func _draw_lines(ahead: float) -> void:
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	var any := not _trail.is_empty() or men.any(func(j: ParaJump) -> bool: return j.hooked)
	_lines.visible = any
	if not any:
		return
	var x := heli.global_transform
	_lines.global_transform = x
	var back := x.affine_inverse()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in men:
		if j.hooked:
			# from his hand up to the cable
			var hand := j.at + Basis(Vector3.UP, j.yaw) * Vector3(0.345, 1.60, -0.16)
			var top := Vector3(j.side * 0.92, CABLE, clampf(hand.z + 0.05, -7.0, 4.5))
			if j.stage >= ParaJump.DOOR and not j.moving:
				hand = j.at + Vector3(-j.side * 0.30, 1.45, 0)          # to the pack on his back
			_strip_of(im, [top, (top + hand) * 0.5 + Vector3(0, -0.04, 0), hand])
	for l in _trail:
		var side: float = l["side"]
		var j: ParaJump = l["man"]
		var top := Vector3(side * 0.92, CABLE, 4.45)
		var edge := Vector3(side * 2.0, 2.72, 4.90)
		if j.stage == ParaJump.AIR and j.fall.stage == ParachuteFall.FALL:
			var b := j.frame(x, ahead)
			_strip_of(im, [top, edge, back * (b * Vector3(0, 1.30, 0.28))])
			continue
		# left behind: it whips along the fuselage in the slipstream
		var pts := [top, edge]
		var t: float = l["t"] * 9.0 + float(j.brain.id)
		for i in 5:
			var s := (i + 1) / 5.0
			pts.append(edge + Vector3(side * (0.25 + 0.20 * s * sin(t + s * 4.0)), -0.55 * s + 0.22 * s * cos(t * 1.3 + s * 5.0), 3.3 * s))
		_strip_of(im, pts)
	im.surface_end()


## A piece of webbing through `pts`, 4 cm wide, seen from every side.
func _strip_of(im: ImmediateMesh, pts: Array) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var d := (b - a).normalized()
		var u := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * 0.02
		for w: Vector3 in [u, d.cross(u)]:
			im.surface_set_normal(d.cross(w).normalized())
			for p: Vector3 in [a - w, a + w, b + w, a - w, b + w, b - w]:
				im.surface_add_vertex(p)


## The red and green lamps beside the doors.
func _show_lights() -> void:
	var lit := "" if phase == "" else ("green" if phase == "go" else "red")
	if lit != "" and _lights.is_empty():
		for c: Array in [["red", Color(1.0, 0.08, 0.05), 3.08], ["green", Color(0.1, 1.0, 0.25), 2.96]]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = c[1]
			m.emission_enabled = true
			m.emission = c[1]
			m.emission_energy_multiplier = 3.0
			var s := BoxMesh.new()
			s.size = Vector3(0.03, 0.10, 0.11)
			s.material = m
			_lights[c[0]] = []
			for side: float in [-1.0, 1.0]:
				var i := MeshInstance3D.new()
				i.mesh = s
				i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				i.position = Vector3(side * LAMP_X, c[2], 5.12)
				heli.add_child(i)
				_lights[c[0]].append(i)
	for id: String in _lights:
		for i: MeshInstance3D in _lights[id]:
			if is_instance_valid(i):
				i.visible = id == lit


const LAMP_X := 1.865
const CABLE := 3.40                  # m: the static line cables under the roof
