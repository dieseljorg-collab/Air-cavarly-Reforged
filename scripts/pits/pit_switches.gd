class_name PitSwitches
extends RefCounted
## Which of the MENU's functions have a switch that works in each full cockpit: [control, its name as the pilot finds
## it]. While you sit in that cockpit those buttons leave the screen (TouchControls.in_pit), the switch does it.
## The start and stop of the engines are in every cockpit: LOOK > START-UP leads through it.
## What you need with your eyes outside stays on the screen: FIRE, WEAPON, FLARE, CHAFF and RELEASE.

const TABLE := {
	"uh60": {"lights": "lt_anti2", "landing_light": "lt_srch", "fire_ext": "fire_ext", "flares_auto": "cm_prog", "ir_jam": "ircm"},
	"uh1b": {"lights": "lt_anti", "landing_light": "ldg_sw"},
	"uh1y": {"lights": "lt_anti", "landing_light": "lt_ldg", "fire_ext": "bot_main", "flares_auto": "cm"},
	"ch47": {"lights": "anti_top", "landing_light": "slt_fil", "fire_ext": "fire_ext"},
	"ah64": {"lights": "lt_anti", "landing_light": "srch", "fire_ext": "fire_btl", "hover": "att_hold", "flares_auto": "cm_prog",
		"ir_jam": "ircm", "jam_auto": "rdrcm"},
	"mi8": {"lights": "beacon", "landing_light": "land_p", "fire_ext": "fb1_1", "hover": "ap_alt", "flares_auto": "aso_ser"},
	"bo105": {"lights": "lt_anti", "landing_light": "ldg_sw"},
	"ch53": {"lights": "anti", "landing_light": "ldg", "fire_ext": "fire_ext", "hover": "af_hov", "door_rear": "ramp"},
	"c130": {"lights": "anti", "landing_light": "ldg", "fire_ext": "fire_ext", "gear": "gear", "flaps": "flaps", "door_rear": "ramp"},
	"a10": {"eject": "eject_l", "lights": "master_ext", "landing_light": "ldg_lights", "fire_ext": "fire_disch", "gear": "gear", "flaps": "flap_lever",
		"air_brake": "speedbrake", "door_cockpit_l": "canopy"},
	"f16": {"eject": "eject", "lights": "ext_mst", "landing_light": "ldg_lts", "gear": "gear", "jam_auto": "ecm", "door_cockpit_l": "canopy"},
	"f15": {"eject": "eject", "lights": "anti", "landing_light": "ldg_lts", "gear": "gear", "flaps": "flaps", "air_brake": "spd_brk", "fire_ext": "fire_sw",
		"jam_auto": "ics_op", "flares_auto": "cm_mode", "door_cockpit_l": "canopy"},
	"mig29": {"eject": "eject", "lights": "nav_l", "landing_light": "ldg_lts", "gear": "gear", "flaps": "fl_dn", "air_brake": "spd_brk",
		"fire_ext": "fire_ext", "flares_auto": "cm_prog", "drag_chute": "chute", "door_cockpit_l": "canopy"},
	"tornado": {"eject": "eject", "lights": "nav", "landing_light": "ldg_lts", "gear": "gear", "flaps": "flaps", "air_brake": "air_brake",
		"fire_ext": "fire_e1", "door_cockpit_l": "canopy"},
	"su24": {"eject": "eject", "lights": "nav_l", "landing_light": "ldg_lts", "gear": "gear", "flaps": "flaps", "air_brake": "spd_brk",
		"fire_ext": "fire_1", "jam_auto": "rdrcm", "flares_auto": "cm_prog", "drag_chute": "chute", "door_cockpit_l": "canopy"},
	"rf4": {"eject": "eject", "lights": "anti", "landing_light": "ldg_lts", "gear": "gear", "flaps": "flaps", "air_brake": "spd_brk",
		"jam_auto": "ecm", "flares_auto": "cm_mode", "drag_chute": "chute", "door_cockpit_l": "canopy"},
	"su17": {"eject": "eject", "lights": "nav_l", "landing_light": "ldg_lts", "gear": "gear", "flaps": "fl_to", "air_brake": "spd_brk",
		"fire_ext": "fire_ext", "flares_auto": "cm_prog", "drag_chute": "chute", "door_cockpit_l": "canopy"},
	"f104": {"eject": "eject", "lights": "anti", "landing_light": "ldg_lts", "gear": "gear", "flaps": "flaps", "air_brake": "spd_brk", "drag_chute": "chute", "door_cockpit_l": "canopy"},
	"mig21": {"eject": "eject", "lights": "nav_l", "landing_light": "ldg_lts", "gear": "gear", "flaps": "fl_to", "air_brake": "spd_brk",
		"fire_ext": "fire_ext", "drag_chute": "chute", "door_cockpit_l": "canopy"},
	"mig23": {"eject": "eject", "lights": "nav_l", "landing_light": "ldg_lts", "gear": "gear", "flaps": "fl_to", "air_brake": "spd_brk",
		"fire_ext": "fire_ext", "drag_chute": "chute", "door_cockpit_l": "canopy"},
}


## The buttons that go in this cockpit: id -> the control that does it.
static func of(pit: String) -> Dictionary:
	var out: Dictionary = (TABLE.get(pit, {}) as Dictionary).duplicate()
	out["engine"] = ""
	if out.has("jam_auto"): out["jam"] = out["jam_auto"]
	return out
