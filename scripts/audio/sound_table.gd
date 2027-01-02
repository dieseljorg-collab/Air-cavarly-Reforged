class_name SoundTable
extends RefCounted
## Which sounds every aircraft and vehicle is made of (tools/audio/make_machines.py makes them, or a recording under the
## same name). All loops are equally loud as files; `level` here is how loud the thing is next to the others.

## Helicopters: each has a rotor, slap, tail rotor and turbine sound of its own (rotor_<id> and so on; loops at pitch 1
## at 100 % rotor speed). `slap` is how readily the rotor slaps, `always` how much it does so in any flight (two broad
## blades, a tandem), `reach` the size of the noise in metres (AudioStreamPlayer3D.unit_size), `mix` how loud rotor,
## tail rotor and turbine are next to each other, dB: a Gazelle is its fan, a Hind its turbines, a Huey its rotor.
## The Black Hawk's and the Huey's rotor are recordings of the whole helicopter, so their other parts only add to it.
const HELIS := {
	"uh60": {"slap": 0.6, "reach": 30.0, "mix": [3.0, -4.0, -2.0]},
	"ah64": {"slap": 0.7, "reach": 30.0, "mix": [1.0, 4.0, -4.0]},
	"uh1b": {"slap": 1.0, "always": 0.42, "reach": 36.0, "mix": [2.0, -8.0, -6.0]},
	"ah1f": {"slap": 1.0, "always": 0.30, "reach": 34.0, "mix": [0.0, 1.0, 2.0]},
	"uh1y": {"slap": 0.5, "reach": 28.0, "mix": [0.0, -1.0, 0.0]},
	"ah1z": {"slap": 0.6, "reach": 28.0, "mix": [-2.0, 1.0, 4.0]},
	"ch47": {"slap": 0.9, "always": 0.5, "reach": 42.0, "mix": [1.0, 0.0, 1.0], "no_tail": true},
	"ch53": {"slap": 0.6, "reach": 42.0, "mix": [1.0, -2.0, 3.0]},
	"mi8": {"slap": 0.6, "reach": 36.0, "mix": [1.0, -1.0, 1.0]},
	"mi17": {"slap": 0.6, "reach": 36.0, "mix": [-1.0, 1.0, 3.0]},
	"mi35": {"slap": 0.75, "reach": 37.0, "mix": [1.0, 0.0, 4.0]},
	"mi24v": {"slap": 0.75, "reach": 37.0, "mix": [-1.0, 1.0, 6.0]},
	"mi2": {"slap": 0.6, "reach": 26.0, "mix": [0.0, 1.0, 3.0]},
	"mi6": {"slap": 0.7, "always": 0.15, "reach": 48.0, "mix": [2.0, -3.0, 1.0]},
	"gazelle": {"slap": 0.5, "reach": 22.0, "mix": [-3.0, 5.0, 1.0]},
	"bo105": {"slap": 0.9, "always": 0.2, "reach": 25.0, "mix": [1.0, 1.0, -2.0]},
	"mh6": {"slap": 0.4, "reach": 20.0, "mix": [0.0, 3.0, 2.0]},
}

## Jets: the whine of the engine in front, the roar behind; `deep` pitches the roar (a big nozzle is deeper), `burner`:
## it has an afterburner; `gun`: the loop at the rate its gun fires in the game.
const JETS := {
	"a10": {"whine": "tf34", "deep": 1.25, "loud": -5.0, "whine_db": 5.0, "burner": false, "gun": "gun_gau8_loop"},
	"su25": {"whine": "r95", "deep": 1.1, "loud": -2.0, "burner": false, "gun": "gun_gsh302_loop"},
	"f16": {"whine": "f110", "deep": 0.92, "loud": 0.0, "burner": true, "gun": "gun_m61_loop"},
	"f15": {"whine": "f100", "deep": 0.96, "loud": 2.0, "burner": true, "gun": "gun_m61_loop"},
	"rf4": {"whine": "j79", "deep": 1.0, "loud": 3.0, "whine_db": 3.0, "burner": true, "gun": ""},
	"tornado": {"whine": "rb199", "deep": 1.12, "loud": 1.0, "burner": true, "gun": "gun_bk27_loop"},
	"mig29": {"whine": "rd33", "deep": 1.05, "loud": 2.0, "burner": true, "gun": "gun_gsh301_loop"},
	"su24": {"whine": "al21", "deep": 0.95, "loud": 3.0, "burner": true, "gun": "gun_gsh623_loop"},
	"su17": {"whine": "al21", "deep": 0.95, "loud": 1.0, "burner": true, "gun": "gun_30mm_loop"},
	"f104": {"whine": "j79", "deep": 1.05, "loud": 2.0, "whine_db": 3.0, "burner": true, "gun": "gun_m61_loop"},
	"mig21": {"whine": "r95", "deep": 1.1, "loud": 1.0, "burner": true, "gun": "gun_gsh302_loop"},
	"mig23": {"whine": "al21", "deep": 0.98, "loud": 2.0, "burner": true, "gun": "gun_gsh302_loop"},
}

## Ground vehicles: the engine, the rpm its loop was made at, rpm at idle and flat out, gears, and what it rolls on.
const ENGINES := {
	"v8_diesel": [1800.0, 650.0, 3400.0, 4], "i6_diesel": [1500.0, 650.0, 2400.0, 6], "multifuel": [1600.0, 700.0, 2600.0, 5],
	"v8_petrol": [2000.0, 600.0, 3200.0, 5], "i4_diesel": [2000.0, 750.0, 3800.0, 5], "v12_diesel": [1500.0, 750.0, 2000.0, 7],
	"v6_diesel": [1800.0, 700.0, 2600.0, 5], "v6_twostroke": [1800.0, 600.0, 2800.0, 3], "v8_turbo": [1900.0, 700.0, 2600.0, 3],
	# the turbine tanks: per cent of the power turbine's speed
	"agt1500": [100.0, 58.0, 104.0, 4], "gtd1250": [100.0, 60.0, 104.0, 4],
}
const VEHICLES := {
	"humvee": ["v8_diesel", "tyres", -3.0], "gun_truck": ["v8_diesel", "tyres", -3.0], "matv": ["i6_diesel", "tyres", -1.0], "technical": ["i4_diesel", "tyres", -5.0],
	"m35": ["multifuel", "tyres", 0.0], "m49": ["multifuel", "tyres", 0.0], "ural": ["v8_petrol", "tyres", -1.0], "uralfuel": ["v8_petrol", "tyres", -1.0],
	"bm21": ["v8_petrol", "tyres", -1.0], "brdm2": ["v8_petrol", "tyres", -2.0], "btr70": ["v8_petrol", "tyres", 0.0], "scud": ["v12_diesel", "tyres", 1.0],
	"m113": ["v6_twostroke", "track_rubber", 0.0], "m2": ["v8_turbo", "track_rubber", 1.0], "m1a1": ["agt1500", "track_rubber", 1.0],
	"leo2": ["v12_diesel", "track_rubber", 3.0], "marder": ["v6_diesel", "track_rubber", 2.0], "gepard": ["v12_diesel", "track_rubber", 2.0], "sa8": ["v6_diesel", "tyres", 1.0],
	"m109": ["v8_turbo", "track_rubber", 2.0], "akatsiya": ["v12_diesel", "track_steel", 1.0], "t64b": ["v12_diesel", "track_steel", 2.0], "bmp1": ["v6_diesel", "track_steel", 1.0], "leo1": ["v12_diesel", "track_rubber", 2.0], "t62": ["v12_diesel", "track_steel", 3.0],
	"t72": ["v12_diesel", "track_steel", 3.0], "t80bv": ["gtd1250", "track_steel", 2.0], "bmp2": ["v6_diesel", "track_steel", 1.0], "zsu234": ["v6_diesel", "track_steel", 1.0],
}

## A vehicle's gun, by its round: [sounds up close, dB, pitch, sounds from far off ("" = the same, only duller)].
const GUNS := {
	"120mm": [["cannon_tank_0", "cannon_tank_1"], 7.0, 1.0, "cannon_far"], "125mm": [["cannon_tank_0", "cannon_tank_1"], 7.0, 0.95, "cannon_far"],
	"105x617": [["cannon_tank_0", "cannon_tank_1"], 6.0, 1.08, "cannon_far"], "115mm": [["cannon_tank_0", "cannon_tank_1"], 7.0, 1.02, "cannon_far"],
	"105mm": [["howitzer_0", "howitzer_1"], 6.0, 1.08, "cannon_far"], "122mm": [["howitzer_0", "howitzer_1"], 7.0, 1.0, "cannon_far"], "155mm": [["howitzer_0", "howitzer_1"], 8.0, 0.88, "cannon_far"],
	"152mm": [["howitzer_0", "howitzer_1"], 8.0, 0.9, "cannon_far"], "73mm": [["cannon_tank_0", "cannon_tank_1"], 3.0, 1.2, "cannon_far"],
	"30x165": [["autocannon_0", "autocannon_1", "autocannon_2"], 3.0, 0.95, ""], "25x137": [["autocannon_0", "autocannon_1", "autocannon_2"], 2.0, 1.08, ""],
	"35x228": [["autocannon_0", "autocannon_1", "autocannon_2"], 4.0, 0.88, ""], "20x139": [["autocannon_0", "autocannon_1", "autocannon_2"], 1.0, 1.2, ""],
	"23x152": [["autocannon_0", "autocannon_1", "autocannon_2"], 2.0, 1.15, ""], "20x102": [["autocannon_0", "autocannon_1", "autocannon_2"], 0.0, 1.3, ""],
	"145x114": [["heavy_mg_0", "heavy_mg_1"], 2.0, 0.85, ""], "127x99": [["heavy_mg_0", "heavy_mg_1"], 0.0, 1.0, ""], "127x108": [["heavy_mg_0", "heavy_mg_1"], 0.0, 0.97, ""],
}


static func heli(id: String) -> Dictionary:
	return HELIS[heli_id(id)]


## Whose sounds it has: the variants of one airframe share them.
static func heli_id(id: String) -> String:
	id = {"gazelle_dg": "gazelle", "ah6": "mh6", "mi24a": "mi35"}.get(id, id)
	return id if HELIS.has(id) else "uh60"


## The high notes the air swallows on the way: the corner in Hz above which a sound is dulled after `metres`.
static func air_corner(metres: float) -> float:
	return clampf(20500.0 / (1.0 + metres / 170.0), 450.0, 20500.0)
