class_name TimeOfDay
extends RefCounted
## Day, dusk and night, as plain data and math (no scene nodes), so it ports to another engine
## as-is. NightWorld (the Godot node) turns it into the sun or moon, the sky, the stars, the
## night vision goggles and the lights; AirDefense asks it how far the enemy can see you.
##
## Preset keys:
##   name            shown in the menu
##   sun_pitch       degrees the sun (or the moon, at night) stands above the horizon
##   sun_yaw         its compass bearing, as the Sun node's rotation y
##   sun             sun / moon strength
##   sun_colour      its colour
##   shadows         the sun casts shadows (off at night: the moon is too weak to bother, and it
##                   saves a shadow pass on phones)
##   sky_k           how bright the weather's sky colours stay, 0..1
##   sky_tint        colour the sky is pulled towards
##   fog_k           how bright the weather's fog colour stays
##   ambient         ambient light colour and energy (the moonlit night has a little blue)
##   stars           0..1 how many stars show (none under the low cloud deck or in a dust storm)
##   dark            0..1 how dark it is: 1 = full night (lights and NVG matter)
##   nvg_gain        how much the night vision goggles brighten the picture
##   enemy_range     share of a clear day's range the enemy sees and engages an unlit aircraft at

const ORDER := ["day", "dusk", "night", "random"]
const DEFAULT := "day"

const PRESETS := {
	"day": {
		"name": "DAY", "sun_pitch": 38.0, "sun_yaw": -150.0, "sun": 1.0,
		"sun_colour": Color(1.0, 0.95, 0.86), "shadows": true,
		"sky_k": 1.0, "sky_tint": Color(1, 1, 1), "fog_k": 1.0,
		"ambient": Color(0, 0, 0, 0), "stars": 0.0, "dark": 0.0, "nvg_gain": 1.0, "enemy_range": 1.0,
	},
	"dusk": {
		"name": "DUSK", "sun_pitch": 4.0, "sun_yaw": -95.0, "sun": 0.55,
		"sun_colour": Color(1.0, 0.55, 0.3), "shadows": true,
		"sky_k": 0.55, "sky_tint": Color(0.95, 0.55, 0.42), "fog_k": 0.45,
		"ambient": Color(0.42, 0.36, 0.42, 0.75), "stars": 0.15, "dark": 0.45, "nvg_gain": 2.2, "enemy_range": 0.8,
	},
	"night": {
		"name": "NIGHT", "sun_pitch": 42.0, "sun_yaw": 140.0, "sun": 0.16,
		"sun_colour": Color(0.62, 0.72, 1.0), "shadows": false,
		"sky_k": 0.05, "sky_tint": Color(0.1, 0.14, 0.32), "fog_k": 0.07,
		"ambient": Color(0.16, 0.2, 0.32, 0.55), "stars": 1.0, "dark": 1.0, "nvg_gain": 5.5, "enemy_range": 0.45,
	},
}

## Lights the aircraft shows at night, and how far they let the enemy see it (share of a day).
const RANGE_NAV_LIGHTS := 0.6
const RANGE_LANDING_LIGHT := 1.0
## Inside an illumination flare's light it is as good as day for the enemy too.
const RANGE_UNDER_FLARE := 1.0

## Illumination flares: how many a sortie carries, how long one burns, how fast it sinks, how
## far its light reaches.
const FLARES := 4
const FLARE_BURN := 55.0
const FLARE_SINK := 2.6
const FLARE_RADIUS := 420.0


static func resolve(id: String, seed: int = 0) -> Dictionary:
	var real := pick(id, seed)
	var d: Dictionary = PRESETS[real].duplicate()
	d["id"] = real
	return d


## A concrete preset id: RANDOM is rolled from `seed` (day twice as likely as the others).
static func pick(id: String, seed: int = 0) -> String:
	if id == "random":
		var bag := ["day", "day", "dusk", "night"]
		return bag[absi(seed) % bag.size()]
	return id if PRESETS.has(id) else DEFAULT


static func display_name(id: String) -> String:
	return "RANDOM" if id == "random" else str(PRESETS.get(id, PRESETS[DEFAULT])["name"])


static func next(id: String) -> String:
	return ORDER[(ORDER.find(id) + 1) % ORDER.size()]


## How far the enemy sees an aircraft, as a share of a clear day: `nav` its nav lights on,
## `landing` its landing light on, `under_flare` inside a burning flare's light.
static func enemy_range(t: Dictionary, nav: bool, landing: bool, under_flare: bool) -> float:
	var r := float(t.get("enemy_range", 1.0))
	if r >= 1.0:
		return 1.0
	if landing:
		r = maxf(r, RANGE_LANDING_LIGHT)
	if under_flare:
		r = maxf(r, RANGE_UNDER_FLARE)
	if nav:
		# nav lights give you away less as the light fades into dusk
		r = maxf(r, lerpf(1.0, RANGE_NAV_LIGHTS, float(t["dark"])))
	return r


## The flare's light strength, 0..1, `age` seconds after it lit: flares up, burns, gutters out.
static func flare_strength(age: float) -> float:
	if age < 0.0 or age > FLARE_BURN:
		return 0.0
	return clampf(age / 1.2, 0.0, 1.0) * clampf((FLARE_BURN - age) / 6.0, 0.0, 1.0)


## How bright the weather's sky / fog colour `c` is at this time of day.
static func darken(c: Color, k: float, tint: Color) -> Color:
	var d := Color(c.r * k, c.g * k, c.b * k, c.a)
	return d.lerp(Color(tint.r * k, tint.g * k, tint.b * k, c.a), 0.5 if k < 1.0 else 0.0)
