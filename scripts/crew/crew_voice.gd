class_name CrewVoice
extends Node
## The crew on the intercom: plays lines out of audio/crew_voice_<n>.ogg, one long file per voice
## with an index (data/crew/voices.json, both made by tools/audio/make_crew_voices.py). A call is
## several lines one after the other ("Vehicle!" "nine o'clock!").

const INDEX := "res://data/crew/voices.json"
const MAX_WAITING := 3

## Says when somebody else has the radio (the squad): the crew wait.
var busy: Callable
## What was said, for tests: [voice, keys].
var said: Array = []

var _index: Array = []
var _player: AudioStreamPlayer
var _queue: Array = []               # [voice, keys]
var _now: Array = []
var _left := 0.0


func _ready() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if d is Array:
		_index = d
	_player = AudioStreamPlayer.new()
	_player.bus = "Radio" if AudioServer.get_bus_index("Radio") >= 0 else "Master"
	_player.volume_db = -2.0
	add_child(_player)


## `urgent` lines go first and clear out what was still waiting.
func say(voice: int, keys: Array, urgent := false) -> void:
	if voice < 0 or voice >= _index.size():
		return
	var known := keys.filter(func(k: String) -> bool: return (_index[voice] as Dictionary).has(k))
	if known.is_empty():
		return
	if urgent:
		_queue = _queue.filter(func(q: Array) -> bool: return q[2])
	elif _queue.size() >= MAX_WAITING:
		return
	_queue.append([voice, known, urgent])
	said.append([voice, known])
	if said.size() > 60:
		said.pop_front()


func _process(dt: float) -> void:
	if _left > 0.0:
		_left -= dt
		if _left > 0.0:
			return
		_player.stop()
	if _now.is_empty():
		if _queue.is_empty() or (busy.is_valid() and busy.call()):
			return
		_now = _queue.pop_front()
	var voice: int = _now[0]
	var keys: Array = _now[1]
	var at: Array = _index[voice][keys.pop_front()]
	if keys.is_empty():
		_now = []
	var path := "res://audio/crew_voice_%d.ogg" % voice
	if not ResourceLoader.exists(path):
		return
	var stream: AudioStream = load(path)
	if _player.stream != stream:
		_player.stream = stream
	_player.play(float(at[0]))
	_left = float(at[1])
