class_name CrewMan
extends Node3D
## A man of the aircraft's crew as you see him (models/aircrew.glb: tools/soldiers/aircrew.py): flying suit, vest,
## straps, helmet. The aircraft's own model still has the simple figure that sat there; it is no longer drawn, but
## it goes on doing the work: the clips move its hands on the stick, CrewFigure and DoorGunner bend it when he is
## hit. This man follows it, limb by limb: his fists where its hands are, his boots on its pedals, his back
## bent like its back. On top he breathes, looks about and keeps his head level in a turn.
##
## Drawn: `near` up close, its light copy further off, and `limbs` (arms and legs alone) when you sit in his place.

const MODEL := "res://models/aircrew.glb"
const LIGHT_RANGE := 11.0              # m: from here the light copy is enough
const FAR_RANGE := 260.0
const LOOK_RANGE := 30.0               # m: nobody sees him breathe beyond this
const SEAT := Vector3(0.0, 0.125, 0.0)          # his hips above the seat pan
const HIPS := 0.97                     # the hip bone's height in the model, standing
const FIST := Vector2(0.088, 0.034)    # the middle of his fist: along the hand from the wrist, towards the palm
## Who sits where. The pilots' helmets differ, so the two in front are never twins.
const SOVIET := ["mi8", "mi17", "mi24a", "mi24v", "mi35", "mi2", "mi6", "su25"]
## How far a door gunner sits back from where the simple one sat (m): that one had short legs, this one needs room
## between the gun and his chest and for his knees behind the sill. His seat (<x>_GunnerSeat_L/R) goes with him.
const ROOM := {"uh60": 0.20, "uh1b": 0.13, "mi8": 0.14, "mi17": 0.14, "gazelle_dg": 0.07}
const BACK := [-0.18, -0.12, -0.06]     # how far hips, spine and chest lie back against the seat (rad, hips first)

static var _bones := {}                # name -> index
static var _rest := []                 # index -> global rest Transform3D
static var _meshes := {}               # name -> Mesh
static var _skin: Skin
static var _proto: Skeleton3D

var near: MeshInstance3D
var far: MeshInstance3D
var limbs: MeshInstance3D
var skel: Skeleton3D
var figure: CrewFigure                 # the hurt one, when he has one
var gunner: DoorGunner
var still := false
var can_left := false                  # an ammunition can stands where a gunner's left boot would be
var variant := ""
var moved := Vector3.ZERO              # a gunner: from the simple one's place, in the gun station's frame
## The stand-in's parts (pilots): {"L": [upper, lower, far end in the lower]}.
var _body: Node3D
var _body0: Transform3D
var _arms := {}
var _legs := {}
var _frame: Transform3D                # from his own space (feet down, looking along +Z) to the parent's
var _unframe: Transform3D
var _turn: Quaternion
var _q: Array[Quaternion] = []         # how far each bone is turned from rest, in his own space
var _p: PackedVector3Array = []
var _t := 0.0
var _due := 0.0
var _gaze := Vector2.ZERO              # where he looks: left, down (rad)
var _gaze_to := Vector2.ZERO
var _gaze_left := 0.0
var _roll := 0.0
var _stain: Node3D
var _rng := RandomNumberGenerator.new()


# --- who gets one ------------------------------------------------------------------------------------------------

static func soviet(id: String) -> bool:
	return id in SOVIET


## A man over every simple figure in `model`. `figures`: seat -> CrewFigure, `guns`: side -> DoorGunner.
static func dress(model: Node3D, def: AircraftDef, figures := {}, guns := {}) -> Array[CrewMan]:
	var out: Array[CrewMan] = []
	if model == null or not ResourceLoader.exists(MODEL):
		return out
	var east := soviet(def.id)
	var bodies := {}
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if m.skin == null and model.find_child(String(m.name) + "_ArmL_Up", true, false) != null:
			bodies[String(m.name)] = m
	var names := bodies.keys()
	names.sort()
	for n: String in names:
		var who := ("E_" if east else "W_") + _job(def, n)
		var man := CrewMan.new()
		man.name = "Crew_" + n
		man._set_up(model, who, bodies[n])
		for f: CrewFigure in figures.values():
			if f.body == bodies[n]:
				man.figure = f
		for g: DoorGunner in guns.values():
			if g.body == bodies[n]:        # a gunship's front-seater is hidden as the gun's own man
				g.body = man.near
		out.append(man)
	_sit_still(model, def, out)
	for side: String in guns:
		var g: DoorGunner = guns[side]
		if g.skeleton and g.body and g.body.skin:
			var man := CrewMan.new()
			man.name = "CrewGunner_" + side
			man._set_up_gunner(g, "E_Gunner" if east else "W_Gunner", ROOM.get(def.id, 0.1))
			for seat: Node3D in model.find_children("*_GunnerSeat_" + side, "Node3D", true, false):
				seat.position += AircraftJoin._under(seat.get_parent_node_3d(), model).basis.inverse() * (g.transform.basis * man.moved) * 0.5
			if def.id in ["uh60", "uh1y", "ch47"]:
				man._add_seat()
			out.append(man)
	return out


## These models have no seat for their gunners: a plain one of canvas and tube.
func _add_seat() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pan := HIPS - SEAT.y - 0.03
	var deck: float = (_legs["L"]["foot"] as Vector3).y - 0.10
	var parts := [[Vector3(0, pan, 0.03), Vector3(0.44, 0.045, 0.42)], [Vector3(0, pan + 0.26, -0.20), Vector3(0.42, 0.40, 0.035)]]
	for x: float in [-0.20, 0.20]:
		parts.append([Vector3(x, (pan + deck) * 0.5, 0.21), Vector3(0.026, pan - deck, 0.026)])
		parts.append([Vector3(x, (pan + 0.48 + deck) * 0.5, -0.205), Vector3(0.026, pan + 0.48 - deck, 0.026)])
	for b: Array in parts:
		var box := BoxMesh.new()
		box.size = b[1]
		st.append_from(box, 0, Transform3D(Basis.IDENTITY, b[0]))
	var mi := MeshInstance3D.new()
	mi.name = "GunnerSeat"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.17, 0.18, 0.15)
	mat.roughness = 0.9
	mi.mesh.surface_set_material(0, mat)
	mi.transform = _frame
	mi.visibility_range_end = 60.0
	gunner.add_child(mi)


## Two aircraft of the computer's have one still figure for the whole crew: the Cobra's two men, the Frogfoot's pilot.
## Nothing in there moves, so the new ones only breathe and look about. They hang on the old figure: hidden with it.
const STILL := {"ah1f": ["AH1F_Pilot", [Vector3(0.0, 1.335, -1.50), Vector3(0.0, 1.105, -2.52)]], "su25": ["Su25_Pilot", []]}


static func _sit_still(model: Node3D, def: AircraftDef, out: Array[CrewMan]) -> void:
	if not STILL.has(def.id):
		return
	var old := model.find_child(STILL[def.id][0], true, false) as MeshInstance3D
	if old == null:
		return
	_hide(old)
	var back := AircraftJoin._under(old, model).affine_inverse()
	for k in (STILL[def.id][1] as Array).size():
		var man := CrewMan.new()
		man.name = "Crew_%d" % k
		man._make(old, "W_Pilot" if k == 0 else "W_Copilot", "_Limbs")
		man.transform = back
		man.still = true
		man._settle(Transform3D(Basis(Vector3.UP, PI), (STILL[def.id][1][k] as Vector3) + Vector3(0, SEAT.y - HIPS, 0)))
		man.update(0.0, Vector3.UP, true)
		out.append(man)
	if def.id == "su25":
		var pilot := Airman.new("east")
		old.add_child(pilot)
		pilot.transform = back * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(13.0)), def.cockpit_eye + Vector3(0.0, -0.76, 0.05))
		pilot.play("Seat", 0.0)
		pilot.at(0.0)
		for m: MeshInstance3D in pilot.find_children("*", "MeshInstance3D", true, false):
			m.set_meta("damage_mark", true)


## Hands on the two side sticks, boots on the pedals.
func _follow_nothing(dt: float, up: Vector3) -> void:
	_look(dt, up, false)
	_trunk(Quaternion.IDENTITY, 0.012 * sin(_t * 1.5), Quaternion(Vector3.BACK, _roll) * Quaternion(Vector3.UP, _gaze.x) * Quaternion(Vector3.RIGHT, _gaze.y))
	for s: String in ["L", "R"]:
		var side := 1.0 if s == "L" else -1.0
		_arm(s, Vector3(side * 0.24, HIPS + 0.13, 0.33), Vector3(side * 0.55, HIPS - 0.1, -0.1), Vector3(0.0, 0.95, 0.3), Vector3(-side, 0.0, 0.0))
		_leg(s, Vector3(side * 0.12, HIPS - 0.24, 0.68), Vector3(side * 0.16, HIPS + 0.5, 0.45), -1.0)
	_write()


static func _job(def: AircraftDef, n: String) -> String:
	var mine: bool = not def.cockpit_hide.is_empty() and def.cockpit_hide[0] == n
	if def.id == "c130" or def.id == "mi6":
		return "Transport" if mine or not n.ends_with("_R") else "Transport2"
	if def.id == "ah64":
		return "Apache"
	return "Pilot" if mine else "Copilot"


static func _load() -> void:
	if _proto:
		return
	var m := (load(MODEL) as PackedScene).instantiate() as Node3D
	_proto = m.find_children("*", "Skeleton3D", true, false)[0]
	for i in _proto.get_bone_count():
		_bones[_proto.get_bone_name(i)] = i
		_rest.append(_proto.get_bone_global_rest(i))
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(mi.name)] = mi.mesh
		_skin = mi.skin
		mi.get_parent().remove_child(mi)
		mi.free()
	_proto.get_parent().remove_child(_proto)
	_proto.owner = null
	m.free()


func _piece(tail: String, holder: Node3D, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Man" + tail
	mi.mesh = _meshes[variant + tail]
	mi.skin = _skin
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("damage_mark", true)       # no holes in him, no joining, no range by size (AircraftLod)
	holder.add_child(mi)
	mi.skeleton = mi.get_path_to(skel)
	return mi


func _make(parent: Node3D, who: String, own: String) -> void:
	_load()
	variant = who
	parent.add_child(self)
	set_meta("damage_mark", true)
	skel = _proto.duplicate() as Skeleton3D
	skel.name = "Bones"
	add_child(skel)
	var mat := SoldierLook.crew("east" if who.begins_with("E_") else "west")
	near = _piece("", skel, mat)
	near.visibility_range_end = LIGHT_RANGE
	far = _piece("_Far", near, mat)        # hangs on the near one: hidden with it
	far.visibility_range_begin = LIGHT_RANGE
	far.visibility_range_end = FAR_RANGE
	limbs = _piece(own, skel, mat)
	limbs.visible = false
	_q.resize(_rest.size())
	_p.resize(_rest.size())
	_rng.seed = hash(name)
	_t = _rng.randf() * 20.0


func _set_up(model: Node3D, who: String, body: MeshInstance3D) -> void:
	_make(model, who, "_Limbs")
	_body = body
	_body0 = AircraftJoin._under(body, model)
	for s: String in ["L", "R"]:
		_arms[s] = _chain(model, "%s_Arm%s" % [body.name, s], false)
		_legs[s] = _chain(model, "%s_Leg%s" % [body.name, s], true)
	# the figure's box starts at the seat pan and looks along -Z
	_settle(Transform3D(Basis(Vector3.UP, PI), _body0.origin + Vector3(0, SEAT.y - HIPS, 0)))
	_hide(body)
	for c: Dictionary in _arms.values() + _legs.values():
		_hide(c.get("up"))
		_hide(c.get("lo"))
	body.visibility_changed.connect(_sync)
	if not _arms["L"].is_empty():
		(_arms["L"]["up"] as Node3D).visibility_changed.connect(_sync)
	_sync()
	update(0.0, Vector3.UP, true)


## The simple figure is there, but not drawn (layer 0; AircraftJoin leaves such parts alone as well).
static func _hide(m: MeshInstance3D) -> void:
	if m:
		m.layers = 0


static func _chain(model: Node3D, stem: String, leg: bool) -> Dictionary:
	var up := model.find_child(stem + "_Up", true, false) as MeshInstance3D
	var lo := model.find_child(stem + "_Lo", true, false) as MeshInstance3D
	if up == null or lo == null or lo.mesh == null:
		return {}
	var end := CrewFigure._far_end(lo.mesh)
	if leg:                                # the lower leg's mesh ends in a boot: the ankle is as far from the knee as the knee from the hip
		end = _shaft(lo.mesh) * lo.position.length()
	return {"up": up, "lo": lo, "end": end}


## The way a shin points from its knee (the origin), by the part close to the knee.
static func _shaft(mesh: Mesh) -> Vector3:
	var sum := Vector3.ZERO
	for v in mesh.get_faces():
		var l := v.length()
		if l > 0.12 and l < 0.34:
			sum += v
	return sum.normalized() if sum.length() > 0.01 else Vector3(0, -0.7, -0.7)


func _set_up_gunner(g: DoorGunner, who: String, room: float) -> void:
	_make(g, who, "_Hands")
	gunner = g
	var sk := g.skeleton
	var x := AircraftJoin._under(sk, g)
	var at := func(b: String) -> Vector3: return x * sk.get_bone_global_rest(sk.find_bone(b)).origin
	var right: Vector3 = at.call("UpperArm.R") - at.call("UpperArm.L") if sk.find_bone("UpperArm.R") >= 0 else Vector3.RIGHT
	right.y = 0.0
	right = right.normalized()
	var ahead := Vector3.UP.cross(right)
	var pelvis: Vector3 = at.call("Pelvis")
	moved = -ahead * room
	_settle(Transform3D(Basis(-right, Vector3.UP, ahead), pelvis + moved + Vector3(0, -HIPS, 0)))
	for s: String in ["L", "R"]:
		_legs[s] = {"foot": _unframe * (at.call("Foot." + s) as Vector3)}
	g.body.layers = 0
	g.body.visible = false
	can_left = g.find_child("DoorGun_AmmoCan_L*", true, false) != null
	if g.fp_arms:
		g.fp_arms.queue_free()
	g.body = near
	g.fp_arms = limbs
	g.man = self
	update(0.0, Vector3.UP, true)


func _settle(f: Transform3D) -> void:
	_frame = f
	_unframe = f.affine_inverse()
	_turn = f.basis.get_rotation_quaternion()
	skel.transform = f


## He is seen when his figure would be; sitting in his place you see his arms and legs.
func _sync() -> void:
	var arm: Node3D = _arms["L"].get("up")
	near.visible = _body.visible
	limbs.visible = not _body.visible and arm != null and arm.visible


## The simple figure's own parts, which he is shown and hidden with.
func figure_nodes() -> Array:
	var out: Array = [_body]
	for c: Dictionary in _arms.values() + _legs.values():
		if not c.is_empty():
			out.append(c["up"])
	return out


# --- moving ------------------------------------------------------------------------------------------------------

## Once a frame, after the aircraft's clips and after the hurt ones are bent. `up`: the sky in the aircraft's frame.
func update(dt: float, up: Vector3, now := false) -> void:
	_t += dt
	_due += dt
	if not now:
		if not is_visible_in_tree() or not (near.visible or limbs.visible):
			return
		# far off he moves in steps, and not at all when he is too small to tell
		var cam := get_viewport().get_camera_3d()
		var d := cam.global_position.distance_to(global_position) if cam else 0.0
		if d > 120.0 or _due < (0.0 if limbs.visible or d < 2.5 else 0.03 if d < 14.0 else 0.05 if d < LOOK_RANGE else 0.2):
			return
	var step := minf(_due, 0.25)
	_due = 0.0
	if still:
		_follow_nothing(step, up)
	elif gunner:
		_follow_gunner(step, up)
	else:
		_follow_figure(step, up)


func _follow_figure(dt: float, up: Vector3) -> void:
	var model := get_parent_node_3d()
	var hurt := figure != null and figure.bent()
	# his back: the whole lean at the chest, less of it lower down
	var lean := Quaternion.IDENTITY
	if hurt:
		lean = _turn.inverse() * (AircraftJoin._under(_body, model).basis * _body0.basis.inverse()).get_rotation_quaternion() * _turn
	var nod := figure._nod if hurt else 0.0
	var breath := sin(_t * (1.5 if not hurt else 3.1))
	if hurt and figure.state == CrewFigure.State.DEAD:
		breath = 0.0
	_look(dt, up, hurt)
	var head := Quaternion(Vector3.BACK, _roll) * Quaternion(Vector3.UP, _gaze.x) * Quaternion(Vector3.RIGHT, _gaze.y + nod)
	_trunk(lean, 0.012 * breath, head)
	var hands := []                        # [side, fist, elbow, thumb, palm]
	var short := 0.0
	for s: String in _arms:
		var a: Dictionary = _arms[s]
		if a.is_empty():
			continue
		var x := _unframe * AircraftJoin._under(a["up"], model)
		var xl: Transform3D = x * (a["lo"] as Node3D).transform
		var side := 1.0 if s == "L" else -1.0              # his left is +X
		# the right hand round the stick, the left round the lever, like a handbrake
		var thumb := Vector3(0.10, 0.97, 0.22) if s == "R" else Vector3(0.0, 0.55, 0.83)
		var palm := Vector3(-side, -0.10 if s == "R" else -0.25, 0.0)
		if hurt and figure._hands > 0.0 and not (figure.flying and s == "R" and figure.state == CrewFigure.State.WOUNDED):
			# on the wound the palm lies against him, dead it hangs on his lap
			var t := Vector3(0.0, 0.95, 0.3) if figure.state != CrewFigure.State.DEAD else Vector3(-side, 0.1, 0.25)
			var p := Vector3(0.1 * -side, 0.0, -1.0) if figure.state != CrewFigure.State.DEAD else Vector3(0.0, -1.0, 0.1)
			thumb = thumb.slerp(t.normalized(), figure._hands)
			palm = palm.slerp(p, figure._hands)
		hands.append([s, xl * (a["end"] as Vector3), xl.origin, thumb, palm])
		short = maxf(short, _short(s, hands[-1][1], thumb, palm))
	if short > 0.0:                        # the stick is far forward: he leans after it
		_trunk(lean * Quaternion(Vector3.RIGHT, minf(short * 2.6, 0.35)), 0.012 * breath, Quaternion(Vector3.RIGHT, -minf(short * 2.6, 0.35)) * head)
	for h: Array in hands:
		_arm(h[0], h[1], h[2], h[3], h[4])
	for s: String in _legs:
		var l: Dictionary = _legs[s]
		if l.is_empty():
			continue
		var x := _unframe * AircraftJoin._under(l["up"], model)
		var xl: Transform3D = x * (l["lo"] as Node3D).transform
		_leg(s, xl * (l["end"] as Vector3), xl.origin + Vector3(0, 0.3, 0), -1.0)
	_write()
	_bleed(hurt and figure.state != CrewFigure.State.OK)


func _follow_gunner(dt: float, up: Vector3) -> void:
	var g := gunner
	var sk := g.skeleton
	var x := AircraftJoin._under(sk, g)
	var hurt := maxf(g._wound, minf(g._slump, 1.0))
	var to_me := _turn.inverse() * x.basis.get_rotation_quaternion()
	var chest := _bent_by(sk, g.chest_bone, to_me)
	var head := _bent_by(sk, g.head_bone, to_me)
	_look(dt, up, true)                    # the gun is what he looks along
	_trunk(chest.slerp(Quaternion.IDENTITY, 0.5 * g._wound) * Quaternion(Vector3.RIGHT, 0.14 * (1.0 - hurt)), 0.012 * sin(_t * 1.6) * (1.0 if g.crew_state < 2 else 0.0),
			chest.inverse() * head)
	for s: String in ["L", "R"]:
		if not g.arms.has(s):
			continue
		var side := 1.0 if s == "L" else -1.0
		# a wounded man keeps his right hand on the gun
		var off := smoothstep(0.0, 1.0, maxf(g._wound if s == "L" and not g.first_person else 0.0, minf(g._slump, 1.0)))
		var fist: Vector3 = _unframe * (AircraftJoin._under(g.pitch_node, g) * (g.GRIP_L if s == "L" else g.GRIP_R))
		if off > 0.0:
			fist = fist.lerp(_unframe * (x * sk.get_bone_global_pose(g.arms[s][2]).origin), off)
		# both fists on the upright spade grips, thumbs on the trigger
		var gun := _unframe.basis * AircraftJoin._under(g.pitch_node, g).basis
		var thumb := gun.y
		var palm := Vector3(-side, 0.0, 0.0)
		if off > 0.0:
			thumb = thumb.slerp(Vector3(-side * 0.5, 0.8, 0.2).normalized(), off)
			palm = palm.slerp(Vector3(-side * 0.2, -0.3, -0.9).normalized(), off * 0.9)
		_arm(s, fist, _p[_bones["upper_arm_" + s]] + Vector3(side * 0.5, -0.8, -0.1), thumb, palm)
	for s: String in _legs:
		var side := 1.0 if s == "L" else -1.0
		var f: Vector3 = _legs[s]["foot"]
		_leg(s, Vector3(0.13 if s == "L" and can_left else side * 0.23, f.y, 0.24), Vector3(side * 0.62, HIPS + 0.5, 0.7), 0.0)
	_write()
	_bleed(g.crew_state > 0)


func _bent_by(sk: Skeleton3D, bone: int, to_me: Quaternion) -> Quaternion:
	if bone < 0:
		return Quaternion.IDENTITY
	var r := (sk.get_bone_global_pose(bone).basis * sk.get_bone_global_rest(bone).basis.inverse()).get_rotation_quaternion()
	return to_me * r * to_me.inverse()


## He watches the sky and his instruments; in a turn his head stays half level.
func _look(dt: float, up: Vector3, busy: bool) -> void:
	_gaze_left -= dt
	if _gaze_left < 0.0:
		_gaze_left = _rng.randf_range(1.2, 4.5)
		match _rng.randi() % 6:
			0: _gaze_to = Vector2(_rng.randf_range(0.5, 0.95), 0.03)         # out to the left
			1: _gaze_to = Vector2(_rng.randf_range(-0.95, -0.5), 0.03)
			2, 3: _gaze_to = Vector2(_rng.randf_range(-0.15, 0.15), 0.36)    # the panel
			_: _gaze_to = Vector2(_rng.randf_range(-0.2, 0.2), 0.04)
	var k := 1.0 - exp(-dt * 7.0)
	_gaze = _gaze.lerp(Vector2.ZERO if busy else _gaze_to, k)
	# `up` leans to the aircraft's low side's opposite: his own left is the aircraft's -X
	_roll = lerpf(_roll, 0.0 if busy else clampf(atan2(up.x, maxf(up.y, 0.2)) * 0.45, -0.35, 0.35), k * 0.5)


## Hips to head. `lean`: the chest's whole turn from sitting straight; `head`: what the head adds to it.
func _trunk(lean: Quaternion, breath: float, head: Quaternion) -> void:
	_q[_bones["root"]] = Quaternion.IDENTITY
	_p[_bones["root"]] = (_rest[_bones["root"]] as Transform3D).origin
	_add("hips", "root", Quaternion.IDENTITY.slerp(lean, 0.30) * Quaternion(Vector3.RIGHT, BACK[0]))
	_add("spine", "hips", Quaternion.IDENTITY.slerp(lean, 0.65) * Quaternion(Vector3.RIGHT, BACK[1] - breath * 0.5))
	_add("chest", "spine", lean * Quaternion(Vector3.RIGHT, BACK[2] - breath))
	_add("neck", "chest", lean * Quaternion(Vector3.RIGHT, 0.10) * Quaternion.IDENTITY.slerp(head, 0.4))
	_add("head", "neck", lean * head)
	_add("weapon", "chest", lean)


## Turns a bone and hangs it on its parent.
func _add(b: String, parent: String, q: Quaternion) -> void:
	var i: int = _bones[b]
	var j: int = _bones[parent]
	_q[i] = q
	_p[i] = _p[j] + _q[j] * ((_rest[i] as Transform3D).origin - (_rest[j] as Transform3D).origin)


## How much too far from his shoulder that grip is (m).
func _short(s: String, fist: Vector3, thumb: Vector3, palm: Vector3) -> float:
	_add("upper_arm_" + s, "chest", Quaternion.IDENTITY)
	var t := thumb.normalized()
	var p := (palm - t * palm.dot(t)).normalized()
	var wrist := fist - (t.cross(p) if s == "L" else p.cross(t)) * FIST.x - p * FIST.y
	return wrist.distance_to(_p[_bones["upper_arm_" + s]]) - 0.535


## His fist round `fist`, the elbow towards `pole`. `thumb`: the way the thumb's side of the fist looks.
func _arm(s: String, fist: Vector3, pole: Vector3, thumb: Vector3, palm: Vector3) -> void:
	var up := "upper_arm_" + s
	var lo := "forearm_" + s
	var hd := "hand_" + s
	_add(up, "chest", Quaternion.IDENTITY)
	var from := _p[_bones[up]]
	thumb = thumb.normalized()
	palm = (palm - thumb * palm.dot(thumb)).normalized()
	var along := thumb.cross(palm) if s == "L" else palm.cross(thumb)
	var wrist := fist - along * FIST.x - palm * FIST.y
	var q := _two_bones(up, lo, hd, from, wrist, pole)
	var side := 1.0 if s == "L" else -1.0
	# the hand as it hangs at rest: along, palm
	var a0 := Vector3(0.055 * side, -0.992, 0.110)
	var p0 := Vector3(-0.998 * side, -0.054, 0.012)
	p0 = (p0 - a0 * p0.dot(a0)).normalized()
	var hand := _carry(a0.normalized(), p0, along, palm)
	# half of the hand's turn about the forearm happens in the forearm
	var f: Vector3 = q[2]
	var rel := hand * (q[1] as Quaternion).inverse()
	var twist := 2.0 * atan2(Vector3(rel.x, rel.y, rel.z).dot(f), rel.w)
	twist = clampf(wrapf(twist, -PI, PI), -1.9, 1.9)
	_add(up, "chest", q[0])
	_add(lo, up, Quaternion(f, twist * 0.5) * (q[1] as Quaternion))
	_add(hd, lo, hand)


## The boot on `ankle`. `toes`: how far they point up (rad), -1 = as the shin lies.
func _leg(s: String, ankle: Vector3, pole: Vector3, toes: float) -> void:
	var up := "thigh_" + s
	var lo := "shin_" + s
	var ft := "foot_" + s
	_add(up, "hips", Quaternion.IDENTITY)
	var q := _two_bones(up, lo, ft, _p[_bones[up]], ankle, pole)
	_add(up, "hips", q[0])
	_add(lo, up, q[1])
	var f: Vector3 = q[2]
	if toes < 0.0:
		toes = clampf(atan2(f.z, -f.y) - 0.2, 0.0, 0.8)
	var out := clampf(atan2(pole.x - ankle.x, maxf(pole.z - ankle.z, 0.3)), -0.45, 0.45) if gunner else 0.08 * (1.0 if s == "L" else -1.0)
	_add(ft, lo, Quaternion(Vector3.UP, out) * Quaternion(Vector3.RIGHT, -toes))


## Turns for the upper and the lower bone that bring the third one's head to `goal`: [q upper, q lower, lower's way].
func _two_bones(a: String, b: String, c: String, from: Vector3, goal: Vector3, pole: Vector3) -> Array:
	var ra := (_rest[_bones[a]] as Transform3D).origin
	var rb := (_rest[_bones[b]] as Transform3D).origin
	var rc := (_rest[_bones[c]] as Transform3D).origin
	var l1 := ra.distance_to(rb)
	var l2 := rb.distance_to(rc)
	var way := goal - from
	var d := clampf(way.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.003)
	var dir := way.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var side := pole - from
	side = side - dir * side.dot(dir)
	side = side.normalized() if side.length() > 1e-4 else Vector3.DOWN
	var mid := from + dir * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))
	var u := (mid - from) / l1
	var f := (from + dir * d - mid) / l2
	var n := side.cross(dir).normalized()
	var u0 := (rb - ra) / l1
	var f0 := (rc - rb) / l2
	var n0 := u0.cross(f0).normalized()
	return [_carry(u0, n0, u, n), _carry(f0, n0, f, n), f]


## The turn that takes the directions a0, b0 (square to each other) to a, b.
static func _carry(a0: Vector3, b0: Vector3, a: Vector3, b: Vector3) -> Quaternion:
	return (Basis(a, b, a.cross(b)) * Basis(a0, b0, a0.cross(b0)).transposed()).get_rotation_quaternion()


func _write() -> void:
	for i in _rest.size():
		var j := skel.get_bone_parent(i)
		var g := _q[i] * (_rest[i] as Transform3D).basis.get_rotation_quaternion()
		if j >= 0:
			g = (_q[j] * (_rest[j] as Transform3D).basis.get_rotation_quaternion()).inverse() * g
		skel.set_bone_pose_rotation(i, g)


## Blood where his hand goes.
func _bleed(on: bool) -> void:
	if on and _stain == null:
		var hold := BoneAttachment3D.new()
		skel.add_child(hold)
		hold.bone_name = "spine"
		var m := MeshInstance3D.new()
		m.set_meta("damage_mark", true)
		var s := SphereMesh.new()
		s.radius = 0.065
		s.height = 0.13
		s.radial_segments = 10
		s.rings = 5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.16, 0.012, 0.010)
		mat.roughness = 0.4
		s.material = mat
		m.mesh = s
		m.visibility_range_end = 40.0
		var r := _rest[_bones["spine"]] as Transform3D
		m.transform = r.affine_inverse() * Transform3D(Basis.from_scale(Vector3(1.0, 1.3, 0.25)), Vector3(0.05, 1.17, 0.145))
		hold.add_child(m)
		_stain = m
	if _stain:
		_stain.visible = on and near.visible
