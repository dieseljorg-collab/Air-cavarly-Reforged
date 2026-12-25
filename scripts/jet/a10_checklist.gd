class_name A10Checklist
extends RefCounted
## The cold start, step by step: what to do, which control it is, how to tell that it is done,
## and what to set when the player asks for it to be done for them.

## [words, control, setting that does it, how to tell it is done (empty = the control stands there)]
const STEPS := [
	["Oxygen SUPPLY: ON", "oxy_sup", 0, ""],
	["BATTERY: PWR", "battery", 0, ""],
	["INVERTER: STBY, power for the instruments", "inverter", 0, ""],
	["Press MASTER CAUTION to reset it", "master_caution", 1, "caution"],
	["Hold FIRE DETECT TEST: three fire lights", "fire_test", 1, "did"],
	["Hold LAMP TEST: every light comes on", "lamp_test", 1, "did"],
	["Left MAIN boost pump: ON", "boost_main_l", 0, ""],
	["Right MAIN boost pump: ON", "boost_main_r", 0, ""],
	["Left WING boost pump: ON", "boost_wing_l", 0, ""],
	["Right WING boost pump: ON", "boost_wing_r", 0, ""],
	["APU: START, then wait for 100 %", "apu", 0, "apu"],
	["APU GENERATOR: PWR", "apu_gen", 0, ""],
	["INS mode: FAST, it starts to align", "ins_mode", 1, "ins"],
	["LEFT throttle to IDLE: tap it. Wait for 56 % core", "thr_l", 0, "eng_l"],
	["RIGHT throttle to IDLE: tap it. Wait for 56 % core", "thr_r", 0, "eng_r"],
	["APU GENERATOR: OFF", "apu_gen", 1, ""],
	["APU: OFF", "apu", 1, ""],
	["Standby attitude: tap to release it", "sai_cage", 0, ""],
	["CANOPY: CLOSE", "canopy", 2, "canopy"],
	["Left YAW SAS: ENGAGE", "sas_yaw_l", 0, ""],
	["Right YAW SAS: ENGAGE", "sas_yaw_r", 0, ""],
	["Left PITCH SAS: ENGAGE", "sas_pit_l", 0, ""],
	["Right PITCH SAS: ENGAGE", "sas_pit_r", 0, ""],
	["Hold T/O TRIM until its light comes on", "to_trim", 1, "trim"],
	["ANTI-SKID: ON", "anti_skid", 0, ""],
	["FLAPS lever: MVR, 7 degrees", "flap_lever", 1, ""],
	["HUD mode: NAV", "hud_mode", 2, ""],
	["Radar warning POWER: press", "rwr_power", 1, "rwr"],
	["TACAN mode: T/R", "tcn_mode", 2, ""],
	["Altimeter: turn the knob until it reads 30.02", "alt_baro", 0.592, "baro"],
	["INS mode: NAV, when it says ALIGNED", "ins_mode", 3, "ins_nav"],
	["UHF function: MAIN", "uhf_mode", 1, ""],
	["MIC switch: call the tower", "mic", 1, "did"],
	["ANTI-COLLISION lights: ON", "lt_anti", 0, ""],
	["MASTER EXTERIOR LIGHTS: ON", "master_ext", 0, ""],
	["NOSEWHEEL STEERING: press", "nws", 1, "nws"],
	["EJECTION SEAT lever: ARMED", "seat_arm", 0, ""],
]

var at := 0
var did := {}                             # controls pressed since the step began


static func count() -> int:
	return STEPS.size()


func over() -> bool:
	return at >= STEPS.size()


func control() -> String:
	return "" if over() else STEPS[at][1]


## Call when a control was used, then after each step of the systems.
func used(id: String) -> void:
	did[id] = true


func update(s: A10Systems) -> bool:
	if over() or not _done(s, STEPS[at]):
		return false
	at += 1
	did.clear()
	return true


func words(s: A10Systems) -> String:
	if over():
		return "READY TO TAXI. Both engines run and the caution panel is dark."
	return STEPS[at][0] + note(s, STEPS[at][3])


## How far a step that takes a while has come.
static func note(s: A10Systems, key: String) -> String:
	var extra := ""
	match key:
		"apu": if s.on("apu"): extra = "   %d %%" % roundi(s.apu_rpm)
		"eng_l": if s.at("thr_l") >= 0 and s.knob("thr_l") >= 0.0: extra = "   %d %%" % roundi(s.core[0])
		"eng_r": if s.knob("thr_r") >= 0.0: extra = "   %d %%" % roundi(s.core[1])
		"canopy": if s.at("canopy") == 2: extra = "   closing"
		"ins_nav": if not s.ins_ready(): extra = "   wait %d s" % ceili(s.ins_need - s.ins)
		"baro": extra = "   now %.2f" % (s.val["baro"] / 100.0)
	return extra


func _done(s: A10Systems, st: Array) -> bool:
	if st[3] == "did": return did.has(st[1])
	return reached(s, st[3]) if st[3] != "" else absf(s.sw.get(st[1], -9.0) - float(st[2])) < 0.01


static func reached(s: A10Systems, key: String) -> bool:
	match key:
		"caution": return not s._master and s.dc_ess
		"apu": return s.apu_rpm > 99.0
		"eng_l": return s.burning[0] and s.core[0] > 56.0
		"eng_r": return s.burning[1] and s.core[1] > 56.0
		"canopy": return s.canopy <= 0.0
		"trim": return absf(s.trim["pitch"]) + absf(s.trim["roll"]) + absf(s.trim["yaw"]) < 0.02
		"rwr": return s.rwr_on
		"baro": return absf(s.val["baro"] - s.qnh * 100.0) < 1.6
		"ins": return s.at("ins_mode") in [1, 2, 3]
		"ins_nav": return s.at("ins_mode") == 3 and s.ins_ready()
		"nws": return s.nws
	return false
