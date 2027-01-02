class_name Airman
extends Node3D
## A jet's crewman in flying suit, harness, helmet and mask (models/airman.glb: tools/soldiers/airman.py, clips in
## tools/ejection/clips.py). Whoever owns him calls step(). He looks along -Z. In the seated clips (Seat, Pull_*, Ride_*)
## his origin is the seat's (EjectionSeat), in all the others it is the ground between his feet.
##
## tone: "west" USAF, "raf", "east"; the same file has the helicopter crews on foot, "crew_west" and "crew_east" (Soldier).

const MODEL := "res://models/airman.glb"
const LIGHT_RANGE := 30.0
const SHOULDERS := 1.43               # m above his feet: where the parachute holds him
const HIPS := Vector3(0.0, 0.125, -0.135)          # seated, from the seat's origin
const HIPS_UP := 0.97                 # standing
const LOOPED := ["Seat", "Seat_Side", "Seat_Nav", "Ride_ACES2", "Ride_K36", "Ride_MK10", "Ride_H7", "Drop", "Hang", "HangDead"]
const ROLLED := Vector3(-1.04, 0.0, 0.0)           # after Roll he lies here and looks the other way (GetUp stands him up there)

const LOOKS := {"west": "Airman", "raf": "Airman", "east": "AirmanEast", "crew_west": "W_Foot", "crew_east": "E_Foot"}

static var _mats := {}

var tone := "west"
var clip := ""
var skel: Skeleton3D
var _anim: AnimationPlayer


func _init(p_tone := "west") -> void:
	tone = p_tone
	var m := (load(MODEL) as PackedScene).instantiate() as Node3D
	m.rotation.y = PI                       # the glb faces +Z
	add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if not wears(tone, mi.name):
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		var far := String(mi.name).ends_with("_Far")
		mi.material_override = visor() if mi.name == "AirVisor" else SoldierLook.airman(tone)
		mi.visibility_range_begin = LIGHT_RANGE if far else 0.0
		mi.visibility_range_end = 0.0 if far else LIGHT_RANGE
	skel = m.find_children("*", "Skeleton3D", true, false)[0]
	_anim = m.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for c: String in LOOPED:
		_anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR


## Is this mesh of the model his? (The Soviet pilot has his visor pushed up: you see his eyes over the mask.)
static func wears(t: String, mesh: String) -> bool:
	var mine: String = LOOKS.get(t, "Airman")
	return mesh.trim_suffix("_Far") == mine or mesh == "AirVisor" and mine == "Airman"


static func visor() -> StandardMaterial3D:
	if not _mats.has("visor"):
		var v := StandardMaterial3D.new()
		v.albedo_color = Color(0.02, 0.022, 0.025)
		v.roughness = 0.12
		v.metallic_specular = 0.7
		_mats["visor"] = v
	return _mats["visor"]


func play(c: String, blend := 0.15, speed := 1.0) -> void:
	if clip == c:
		return
	clip = c
	_anim.play(c, blend, speed)
	_anim.advance(0.0)


func step(dt: float) -> void:
	_anim.advance(dt)


## A clip that does not repeat has come to its end.
func done() -> bool:
	return not _anim.is_playing()


func has(c: String) -> bool:
	return _anim.has_animation(c)


func length(c: String) -> float:
	return _anim.get_animation(c).length


func at(t: float) -> void:
	_anim.seek(t, true)
