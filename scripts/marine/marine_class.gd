class_name MarineClass
extends RefCounted
## The Marine's kit, picked on the MARINE screen before the sortie. Each class is a SoldierBrain
## role (its weapon numbers, its look and its model) plus the player's own tuning and one
## special:
##   frag     a hand grenade, thrown up to 30 m where you look
##   launcher a 40 mm grenade from the rifle's under-barrel launcher, out to 220 m
##   rocket   a shoulder-fired rocket (vehicles, walls, men behind cover), out to 300 m
##   heal     the corpsman's kit: patches up a downed squad mate close by, or yourself
## Every class can AIM (down the sights: a closer view, slower feet, steadier and more accurate
## shots on what is in the middle of it); the marksman's AIM is his scope.
## Plain data, engine-free.

const ORDER := ["rifleman", "autorifleman", "grenadier", "assault", "marksman", "corpsman"]

## role: SoldierBrain role; mags: spare magazines; mag: rounds in one (else the role's);
## gap: s between shots (held FIRE); burst: rounds per pull (the M16A2 has no full automatic: held
## FIRE is one burst after the other);
## range/cone: aim reach and half-width either side of the view; speed: walking multiplier;
## special/count: the extra button and how many uses.
const CLASSES := {
	"rifleman": {"name": "RIFLEMAN", "weapon": "M16A2 RIFLE + FRAG GRENADES", "role": "rifleman",
		"mags": 7, "gap": 0.075, "burst": 3, "range": 220.0, "cone": 22.0, "speed": 1.0, "special": "frag", "count": 4,
		"text": "All-round fighter. Grenades clear men out from behind walls."},
	"autorifleman": {"name": "AUTOMATIC RIFLEMAN", "weapon": "M249 SAW, 200-ROUND BELTS", "role": "machine_gunner",
		"mags": 2, "mag": 200, "gap": 0.075, "range": 260.0, "cone": 26.0, "speed": 0.88, "special": "", "count": 0,
		"text": "Long bursts keep the enemy's heads down. Slower on foot."},
	"grenadier": {"name": "GRENADIER", "weapon": "M16A2 + M203 40 MM LAUNCHER", "role": "rifleman",
		"mags": 6, "gap": 0.075, "burst": 3, "range": 220.0, "cone": 22.0, "speed": 0.97, "special": "launcher", "count": 10,
		"text": "Lobs 40 mm grenades onto fighters in cover, out to 220 m."},
	"assault": {"name": "ASSAULTMAN", "weapon": "M16A2 + SMAW ROCKET LAUNCHER", "role": "rpg_marine",
		"mags": 5, "gap": 0.075, "burst": 3, "range": 220.0, "cone": 22.0, "speed": 0.9, "special": "rocket", "count": 4,
		"text": "Rockets for trucks, armour, walls and machine-gun nests."},
	"marksman": {"name": "DESIGNATED MARKSMAN", "weapon": "M21 SNIPER RIFLE + 3-9X SCOPE", "role": "sniper",
		"mags": 2, "mag": 20, "gap": 0.45, "range": 520.0, "cone": 12.0, "speed": 1.0, "special": "", "count": 0,
		"text": "Hits far and hard. AIM looks through the scope."},
	"corpsman": {"name": "CORPSMAN", "weapon": "M16A2 RIFLE + TRAUMA KIT", "role": "medic",
		"mags": 6, "gap": 0.075, "burst": 3, "range": 220.0, "cone": 22.0, "speed": 1.05, "special": "heal", "count": 6,
		"text": "Patches up downed Marines (and yourself) so they fight on."},
	# not on the MARINE screen: the player after bailing out (DownedMarine)
	"aircrew": {"name": "AIRCREW", "weapon": "CAR-15 CARBINE + SURVIVAL VEST", "role": "rifleman",
		"mags": 5, "gap": 0.14, "range": 200.0, "cone": 22.0, "speed": 1.0, "special": "frag", "count": 2, "aid": 2,
		"text": "What a pilot has on him when he climbs out of the wreck."},
}

## The special weapons' numbers: blast radius (m), damage at the centre, reach (m), flight speed.
const FRAG := {"radius": 6.0, "damage": 150.0, "reach": 30.0, "speed": 14.0}
const LAUNCHER := {"radius": 5.0, "damage": 130.0, "reach": 220.0, "speed": 75.0}
const ROCKET := {"radius": 5.5, "damage": 190.0, "reach": 320.0, "speed": 220.0}
const HEAL_REACH := 3.0          # m: a downed buddy this close can be patched up
const HEAL_TIME := 4.0           # s of work
const SELF_HEAL := 45.0          # health a kit gives back to yourself


static func get_class_def(id: String) -> Dictionary:
	return CLASSES.get(id, CLASSES["rifleman"])


static func next_id(id: String, step := 1) -> String:
	var i := ORDER.find(id)
	return ORDER[posmod(i + step, ORDER.size())]


## The SoldierBrain role behind the class (its rifle; the rocket is the special).
static func role_of(id: String) -> String:
	var r: String = get_class_def(id)["role"]
	return "rifleman" if r == "rpg_marine" else r


## Label of the class's extra button, with what is left ("" = none).
static func special_label(id: String, left: int) -> String:
	match String(get_class_def(id)["special"]):
		"frag": return "GRENADE %d" % left
		"launcher": return "40MM %d" % left
		"rocket": return "ROCKET %d" % left
		"zoom": return "ZOOM"
		"heal": return "HEAL %d" % left
	return ""
