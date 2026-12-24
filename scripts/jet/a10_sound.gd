class_name A10Sound
extends Node
## Plays what A10Effects.hum() and the systems' events ask for. Loops only run while they can be
## heard. Every sound is synthesised by tools/audio/make_a10_sounds.py.

const DIR := "res://audio/"
## loop -> [file, bus, loudness in dB at full]
const LOOPS := {
	"static": ["a10_static", "Radio", -16.0], "growl": ["a10_growl", "Radio", -10.0], "morse_tcn": ["a10_morse_tcn", "Radio", -18.0],
	"morse_ils": ["a10_morse_ils", "Radio", -18.0], "rwr": ["a10_rwr", "Radio", -10.0], "iff": ["a10_iff", "Radio", -12.0],
	"breath": ["a10_breath", "Radio", -12.0], "horn": ["a10_horn", "Aircraft", -8.0], "stall": ["a10_stall", "Radio", -10.0],
	"air": ["a10_air", "Aircraft", -20.0], "rain": ["a10_rain", "Aircraft", -12.0], "apu": ["a10_apu_loop", "Aircraft", -13.0],
	"eng_l": ["a10_engine_loop", "Aircraft", -9.0], "eng_r": ["a10_engine_loop", "Aircraft", -9.0], "inverter": ["a10_inverter", "Aircraft", -14.0],
	"gun": ["a10_gun_loop", "Weapons", 0.0],
}
const SHOTS := {"click": "a10_click", "relay": "a10_relay", "clunk": "a10_clunk", "hiss": "a10_hiss", "pop": "a10_pop", "tone": "a10_tone",
	"apu_light": "a10_light", "engine_light": "a10_light", "engine_down": "a10_relay", "gun_off": "a10_gun_end", "eject": "a10_eject", "caution": "caution_chime"}

var silent := false
var _loops := {}
var _shots := {}
var _pool: Array[AudioStreamPlayer] = []


func _ready() -> void:
	if silent: return
	for bus_name: String in ["Aircraft", "Weapons", "Battle", "Radio"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	GameSettings.apply_audio()
	for k: String in LOOPS:
		var st: AudioStream = load(DIR + LOOPS[k][0] + ".ogg").duplicate()
		st.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = st
		p.bus = LOOPS[k][1]
		add_child(p)
		_loops[k] = p
	for k: String in SHOTS:
		_shots[k] = load(DIR + SHOTS[k] + ".ogg")
	for k in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "Aircraft"
		add_child(p)
		_pool.append(p)


func play(id: String) -> void:
	if not _shots.has(id):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _shots[id]
			p.play()
			return


## `shut`: how far the canopy is closed, which keeps the engines' noise out.
func step(hum: Dictionary, firing: bool, shut: float) -> void:
	if silent: return
	for k: String in LOOPS:
		var x: float = (1.0 if firing else 0.0) if k == "gun" else float(hum.get(k, 0.0))
		var p: AudioStreamPlayer = _loops[k]
		if x < 0.02:
			if p.playing: p.stop()
			continue
		if k in ["apu", "eng_l", "eng_r"]:
			p.pitch_scale = (0.35 + 0.65 * x) * (1.013 if k == "eng_r" else 1.0)
			x = x * x * lerpf(1.0, 0.35, shut)
		p.volume_db = float(LOOPS[k][2]) + linear_to_db(clampf(x, 0.001, 1.0))
		if not p.playing: p.play()
