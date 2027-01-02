class_name Haptics
extends Node
## Phone vibration for what you'd feel through the seat: touchdowns, the vortex ring shudder,
## the door gun firing, rounds hitting the aircraft and crashes. Android needs the VIBRATE
## permission (set in export_presets.cfg). Does nothing on a computer.
##
## Phones only feel a buzz that is long and strong enough: a vibration motor needs about 50 ms
## to spin up, and a phone with strength control makes a 30 ms pulse at 40 % strength all but
## silent. So every pulse is at least MIN_MS long and at least MIN_AMPLITUDE strong.
##
## Android 13+ files a short buzz sent without a usage (which is what Godot's
## Input.vibrate_handheld sends) as TOUCH feedback, and drops it when the phone's touch /
## keyboard vibration is switched off, which many people do. So on Android the buzz goes to
## the Vibrator directly, marked as MEDIA (what games use), through JavaClassWrapper. Godot's
## own call stays as the fallback.

const MIN_MS := 60
const MIN_AMPLITUDE := 0.55
const USAGE_MEDIA := 19    # android.os.VibrationAttributes.USAGE_MEDIA

## How buzzes reach the motor: "media" (Android, direct), "godot" (Input.vibrate_handheld),
## or "" before the first buzz.
static var route := ""
static var _vibrator: Variant = null
static var _effects: Variant = null      # JavaClass android.os.VibrationEffect
static var _attrs: Variant = null        # VibrationAttributes(USAGE_MEDIA)
static var _vibrate_method: Variant = null    # Vibrator.vibrate(VibrationEffect, VibrationAttributes)

var enabled := true
var heli: Helicopter
var _was_on_ground := true
var _was_crashed := false
var _vrs_t := 0.0
var _gun_t := 0.0
var _cooldown := 0.0
var _last_sink := 0.0
## Every pulse asked for, [ms, amplitude], for tests. Cleared by whoever reads it.
var pulses: Array = []


func setup(h: Helicopter) -> void:
	heli = h
	heli.hit_taken.connect(func(_p: Vector3, _z: Array) -> void: pulse(60, 0.9))
	heli.impact.connect(func(e: Dictionary) -> void:
		_cooldown = 0.0
		pulse(250 if e["crash"] else 120, 1.0 if e["crash"] else 0.7))
	heli.damage_event.connect(func(e: Dictionary) -> void:
		if e["type"] == "fuel_out":       # the engines going quiet: you feel it in the seat
			_cooldown = 0.0
			pulse(400, 1.0))
	_was_on_ground = heli.fm.on_ground


## One vibration, `ms` long at `amplitude` 0..1. Short pulses close together are merged.
func pulse(ms: int, amplitude: float) -> void:
	if not enabled or _cooldown > 0.0:
		return
	_cooldown = ms / 1000.0 * 0.8
	pulses.append([ms, amplitude])
	if pulses.size() > 50:
		pulses.pop_front()
	buzz(ms, amplitude)


## Vibrate the phone now, with the floors that make it noticeable. Ignores the VIBRATION switch
## (the settings TEST button uses it). Returns what was sent, [ms, amplitude], for tests.
static func buzz(ms: int, amplitude: float) -> Array:
	var out := [maxi(ms, MIN_MS), lerpf(MIN_AMPLITUDE, 1.0, clampf(amplitude, 0.0, 1.0))]
	if not OS.has_feature("mobile"):
		return out
	if route == "":
		_bind_android()
	if route == "media" and _vibrate_media(out[0], out[1]):
		return out
	Input.vibrate_handheld(out[0], out[1])
	return out


## Find Vibrator.vibrate(VibrationEffect, VibrationAttributes) (Android 13+). It is called
## through reflection because the phone's Vibrator is a hidden subclass whose own vibrate()
## overloads would shadow the public ones in JavaClassWrapper.
static func _bind_android() -> void:
	route = "godot"
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	var cls: Variant = JavaClassWrapper.wrap("java.lang.Class")
	if cls == null:
		return
	# forName throws (and returns null) on Android 12 and older, which have no VibrationAttributes
	var attrs_class: Variant = cls.forName("android.os.VibrationAttributes")
	if attrs_class == null or JavaClassWrapper.get_exception() != null:
		print("Haptics: no VibrationAttributes (Android 12 or older), using Godot's vibrate")
		return
	var ctx: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if ctx == null:
		return
	_vibrator = ctx.getSystemService("vibrator")
	_effects = JavaClassWrapper.wrap("android.os.VibrationEffect")
	var attrs_wrap: Variant = JavaClassWrapper.wrap("android.os.VibrationAttributes")
	if _vibrator == null or _effects == null or attrs_wrap == null:
		return
	_attrs = attrs_wrap.createForUsage(USAGE_MEDIA)
	var vib_class: Variant = cls.forName("android.os.Vibrator")
	var eff_class: Variant = cls.forName("android.os.VibrationEffect")
	if _attrs == null or vib_class == null or eff_class == null or JavaClassWrapper.get_exception() != null:
		return
	_vibrate_method = vib_class.getMethod("vibrate", [eff_class, attrs_class])
	if _vibrate_method == null or JavaClassWrapper.get_exception() != null:
		return
	route = "media"
	print("Haptics: vibrating as MEDIA through the Android Vibrator")


static func _vibrate_media(ms: int, amplitude: float) -> bool:
	var effect: Variant = _effects.createOneShot(ms, clampi(roundi(amplitude * 255.0), 1, 255))
	if effect == null or JavaClassWrapper.get_exception() != null:
		route = "godot"
		return false
	_vibrate_method.invoke(_vibrator, [effect, _attrs])
	if JavaClassWrapper.get_exception() != null:
		print("Haptics: MEDIA vibration failed, falling back to Godot's vibrate")
		route = "godot"
		return false
	return true


## Why the phone may still be silent, read from Android: no motor, or battery saver on (Android
## drops game vibration then). Empty when nothing is wrong or it can't tell.
static func phone_status() -> String:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return ""
	var ctx: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if ctx == null:
		return ""
	var notes: Array[String] = []
	var vib: Variant = ctx.getSystemService("vibrator")
	if vib != null and vib.hasVibrator() == false:
		notes.append("phone reports no vibration motor")
	var pm: Variant = ctx.getSystemService("power")
	if pm != null and pm.isPowerSaveMode() == true:
		notes.append("battery saver on: it blocks vibration")
	return ", ".join(notes)


func _physics_process(dt: float) -> void:
	if heli == null:
		return
	_cooldown = maxf(_cooldown - dt, 0.0)
	if heli.controls:
		enabled = heli.controls.haptics_enabled
	var fm := heli.fm
	if fm.crashed and not _was_crashed:
		_cooldown = 0.0
		pulse(500, 1.0)
	elif fm.on_ground and not _was_on_ground and not fm.crashed:
		# a bump scaled by how hard it touched down (the sink rate is gone by now, use the log)
		pulse(40 + int(clampf(_last_sink * 20.0, 0.0, 120.0)), clampf(0.25 + _last_sink * 0.15, 0.25, 1.0))
	_was_crashed = fm.crashed
	_was_on_ground = fm.on_ground
	_last_sink = maxf(-fm.vel.y, 0.0)

	# vortex ring, a stalling blade: an irregular shudder
	# and a jet's wing near its limit
	if fm.in_vortex_ring or fm.in_blade_stall or (fm is PlaneFlightModel and (fm as PlaneFlightModel).buffet > 0.5 and not heli.autopilot.is_valid()):
		_vrs_t -= dt
		if _vrs_t <= 0.0:
			_vrs_t = randf_range(0.18, 0.35)
			pulse(70, 0.3 + 0.3 * (fm as PlaneFlightModel).buffet if fm is PlaneFlightModel else 0.6)
	else:
		_vrs_t = 0.0

	# door gun: a buzz every few rounds while it is actually shooting
	var g := heli.guns.current() if heli.guns and heli.guns.available() else null
	if g == null and heli.guns and heli.guns.sight_trigger:
		g = heli.sight_gun       # the nose gun fired from the gunner sight
	if g and g.firing and g.spin > 0.98 and g.ammo > 0:
		_gun_t -= dt
		if _gun_t <= 0.0:
			_gun_t = 0.12
			pulse(50, 0.45)
	else:
		_gun_t = 0.0
