class_name VoiceWarnings
extends Node
## The cockpit's warning voice: engine fire (and which one), missile launch (and where, by the clock),
## vortex ring, retreating blade stall, bingo and low fuel. One long sound file with an index, both made
## by tools/audio/make_cockpit_voice.py. The worst warning goes first and cuts off a lesser one.
##
## Like GameAudio, which owns it, it only listens. It speaks for the player at the controls, not for the
## AI crew that flies him as a Marine. Jets keep quiet about missiles: there it is tones and HUD symbols.

const INDEX := "res://data/cockpit_voice.json"
const SOUND := "res://audio/cockpit_voice.ogg"

## Warning -> [how urgent (more goes first), seconds before it is said again].
const WARNINGS := {
	"missile": [5, 2.5], "engine_fire": [4, 8.0], "vortex": [3, 4.0], "blade_stall": [3, 6.0],
	"fuel_low": [2, 45.0], "bingo": [1, 60.0],
}
const FIRE_TIMES := 3                # a fire that keeps burning is called this often
const STALE := 4.0                   # s after which a warning that had to wait is dropped

var heli: Helicopter
## What was said, for tests: the lines of each warning.
var said: Array = []

var _index := {}
var _player: AudioStreamPlayer
var _queue: Array = []               # [urgency, warning, lines, time it came]
var _now: Array = []                 # the lines still to say
var _now_level := 0
var _left := 0.0
var _time := 0.0
var _again := {}                     # warning -> when it may be said again
var _fires := 0
var _fire_lines: Array = []


func setup(h: Helicopter) -> void:
	heli = h
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if d is Dictionary:
		_index = d
	_player = AudioStreamPlayer.new()
	_player.bus = "Radio" if AudioServer.get_bus_index("Radio") >= 0 else "Master"
	if ResourceLoader.exists(SOUND):
		_player.stream = load(SOUND)
	add_child(_player)
	heli.damage_event.connect(_on_damage_event)
	heli.missile_warned.connect(_on_missile)
	heli.was_reset.connect(quiet)
	heli.aircraft_changed.connect(quiet)


func on_duty() -> bool:
	return GameSettings.voice_warnings and heli != null and not heli.autopilot.is_valid() and not heli.fm.crashed


## This aircraft's voice calls the missiles, so the crew need not (they do where no warner is fitted).
func calls_missiles() -> bool:
	return on_duty() and heli.def.missile_warner and not heli.def.plane


func speaking() -> bool:
	return _left > 0.0 or not _now.is_empty() or not _queue.is_empty()


func quiet() -> void:
	_queue.clear()
	_now = []
	_left = 0.0
	_again.clear()
	_fires = 0
	if _player:
		_player.stop()


func warn(what: String, lines: Array) -> void:
	if not on_duty() or _time < float(_again.get(what, -1.0)):
		return
	var known := lines.filter(func(k: String) -> bool: return _index.has(k))
	if known.is_empty():
		return
	_again[what] = _time + float(WARNINGS[what][1])
	var level: int = WARNINGS[what][0]
	if speaking() and level > _now_level:
		_now = []                    # cut off whatever matters less
		_left = 0.0
	_queue.append([level, what, known, _time])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[3] < b[3]))


func _process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	_time += dt
	if heli == null:
		return
	if not on_duty():
		if speaking():
			quiet()
		return
	_watch()
	if _left > 0.0:
		_left -= dt
		if _left > 0.0:
			return
		_player.stop()
	while _now.is_empty():
		if _queue.is_empty():
			_now_level = 0
			return
		var q: Array = _queue.pop_front()
		if _time - float(q[3]) > STALE:
			continue
		_now_level = q[0]
		_now = (q[2] as Array).duplicate()
		said.append(q[2])
		if said.size() > 60:
			said.pop_front()
	var at: Array = _index[_now.pop_front()]
	if _player.stream:
		_player.play(float(at[0]))
	_left = float(at[1])


## What goes on for as long as it lasts: the rotor's dangers, and a fire nobody has put out.
func _watch() -> void:
	var fm := heli.fm
	if fm.in_vortex_ring:
		warn("vortex", ["vortex"])
	elif fm.in_blade_stall:
		warn("blade_stall", ["blade_stall"])
	if heli.damage and heli.damage.any_fire():
		if _fires > 0 and _fires < FIRE_TIMES and _time >= float(_again.get("engine_fire", 0.0)):
			_fires += 1
			warn("engine_fire", _fire_lines)
	else:
		_fires = 0


func _on_damage_event(e: Dictionary) -> void:
	match String(e["type"]):
		"fire":
			_fire_lines = ["engine_fire"]
			var which := _which_engine(String(e["text"]))
			if which != "":
				_fire_lines.append(which)
			_fires = 1
			_again.erase("engine_fire")          # a second engine: say so at once
			warn("engine_fire", _fire_lines)
		"bingo": warn("bingo", ["bingo"])
		"fuel_low": warn("fuel_low", ["fuel_low"])


## The line that names the burning engine, from the zone's name ("NO 1 ENGINE", "ENGINE 2",
## "LEFT ENGINE"); "" where there is only one.
static func _which_engine(text: String) -> String:
	for i in range(1, 5):
		if text.contains(str(i)):
			return "engine_%d" % i
	if text.contains("LEFT"):
		return "engine_left"
	return "engine_right" if text.contains("RIGHT") else ""


func _on_missile() -> void:
	if calls_missiles():
		warn("missile", ["missile", "clock_%d" % heli.missile_clock])
