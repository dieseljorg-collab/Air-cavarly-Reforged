class_name Haptics
extends Node
## Phone vibration for what you'd feel through the seat: touchdowns, the vortex ring shudder,
## the door gun firing, rounds hitting the aircraft and crashes. Android needs the VIBRATE
## permission (set in export_presets.cfg). Does nothing on a computer.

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
	_was_on_ground = heli.fm.on_ground


## One vibration, `ms` long at `amplitude` 0..1. Short pulses close together are merged.
func pulse(ms: int, amplitude: float) -> void:
	if not enabled or _cooldown > 0.0:
		return
	_cooldown = ms / 1000.0 * 0.8
	pulses.append([ms, amplitude])
	if pulses.size() > 50:
		pulses.pop_front()
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(amplitude, 0.05, 1.0))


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

	# vortex ring: an irregular shudder
	if fm.in_vortex_ring:
		_vrs_t -= dt
		if _vrs_t <= 0.0:
			_vrs_t = randf_range(0.18, 0.35)
			pulse(70, 0.6)
	else:
		_vrs_t = 0.0

	# door gun: a buzz every few rounds while it is actually shooting
	var g := heli.guns.current() if heli.guns and heli.guns.available() else null
	if g and g.firing and g.spin > 0.98 and g.ammo > 0:
		_gun_t -= dt
		if _gun_t <= 0.0:
			_gun_t = 0.09
			pulse(30, 0.45)
	else:
		_gun_t = 0.0
