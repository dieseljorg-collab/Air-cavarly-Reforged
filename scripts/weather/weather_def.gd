class_name WeatherDef
extends RefCounted
## The weather, as plain data and math (no scene nodes), so it ports to another engine as-is.
## Weather (the Godot node) turns it into sky, fog, cloud and dust; the flight model gets the
## wind from wind_vector() and the gusts from `turbulence`.
##
## Preset keys:
##   name            shown in the menu
##   wind            steady wind, m/s (at 60 m and above; less close to the ground)
##   wind_spread     degrees the wind may swing either side of the valley's prevailing wind
##   turbulence      gust strength for HeliFlightModel.turbulence (1 = light chop)
##   dust            how readily the rotor wash raises a dust cloud (brownout), 0..1
##   haze            dust or mist hanging in the air everywhere, 0..1 (fog, airborne dust)
##   visibility      metres you can see at ground level (sets the fog)
##   cloud_base      metres above the valley floor (the FOB pad is at 0); 0 = no low cloud
##   cloud_depth     metres from the cloud base to the top of the deck
##   cloud_cover     0..1 how much of the sky the deck covers
##   enemy_range     scales how far the enemy can see and engage the aircraft
##   sun             sun strength (overcast and dust dim it)
##   sky / fog       colours
##   snow            (winter) the land is under snow; how thickly it falls, 0 none .. 1 blizzard

const ORDER := ["clear", "windy", "dust", "low_cloud", "winter", "snow", "blizzard", "random"]
const DEFAULT := "clear"

## The valley's prevailing wind blows from the north-west, down the valley (degrees, the
## direction it blows FROM, like a weather report).
const PREVAILING_FROM := 315.0

const PRESETS := {
	"clear": {
		"name": "CLEAR", "wind": 3.0, "wind_spread": 60.0, "turbulence": 0.7, "dust": 0.55,
		"haze": 0.0, "visibility": 14000.0, "cloud_base": 0.0, "cloud_depth": 0.0, "cloud_cover": 0.0,
		"enemy_range": 1.0, "sun": 1.15,
		"sky_top": Color(0.25, 0.45, 0.78), "sky_horizon": Color(0.70, 0.76, 0.82),
		"fog": Color(0.68, 0.74, 0.82),
	},
	"windy": {
		"name": "WINDY", "wind": 10.0, "wind_spread": 35.0, "turbulence": 1.7, "dust": 0.8,
		"haze": 0.3, "visibility": 5000.0, "cloud_base": 0.0, "cloud_depth": 0.0, "cloud_cover": 0.0,
		"enemy_range": 0.95, "sun": 1.1,
		"sky_top": Color(0.30, 0.48, 0.76), "sky_horizon": Color(0.76, 0.76, 0.74),
		"fog": Color(0.76, 0.74, 0.70),
	},
	"dust": {
		"name": "DUST STORM", "wind": 14.0, "wind_spread": 25.0, "turbulence": 2.3, "dust": 1.0,
		"haze": 1.0, "visibility": 900.0, "cloud_base": 0.0, "cloud_depth": 0.0, "cloud_cover": 0.0,
		"enemy_range": 0.7, "sun": 0.7,
		"sky_top": Color(0.62, 0.52, 0.38), "sky_horizon": Color(0.80, 0.66, 0.47),
		"fog": Color(0.78, 0.64, 0.46),
	},
	"low_cloud": {
		"name": "LOW CLOUD", "wind": 5.0, "wind_spread": 45.0, "turbulence": 1.0, "dust": 0.25,
		"haze": 0.45, "visibility": 3500.0, "cloud_base": 150.0, "cloud_depth": 60.0, "cloud_cover": 0.72,
		"enemy_range": 1.0, "sun": 0.62,
		"sky_top": Color(0.48, 0.53, 0.60), "sky_horizon": Color(0.70, 0.72, 0.74),
		"fog": Color(0.66, 0.69, 0.72),
	},
	"winter": {
		"name": "WINTER", "wind": 3.0, "wind_spread": 60.0, "turbulence": 0.6, "dust": 0.85, "snow": 0.0,
		"haze": 0.05, "visibility": 11000.0, "cloud_base": 0.0, "cloud_depth": 0.0, "cloud_cover": 0.0,
		"enemy_range": 1.0, "sun": 1.05,
		"sky_top": Color(0.30, 0.49, 0.78), "sky_horizon": Color(0.76, 0.81, 0.87),
		"fog": Color(0.74, 0.80, 0.88),
	},
	"snow": {
		"name": "SNOWFALL", "wind": 4.0, "wind_spread": 50.0, "turbulence": 0.9, "dust": 0.95, "snow": 0.55,
		"haze": 0.7, "visibility": 2600.0, "cloud_base": 0.0, "cloud_depth": 0.0, "cloud_cover": 0.0,
		"enemy_range": 0.85, "sun": 0.58,
		"sky_top": Color(0.60, 0.64, 0.69), "sky_horizon": Color(0.74, 0.77, 0.80),
		"fog": Color(0.73, 0.76, 0.80),
	},
	"blizzard": {
		"name": "BLIZZARD", "wind": 13.0, "wind_spread": 25.0, "turbulence": 2.1, "dust": 1.0, "snow": 1.0,
		"haze": 1.0, "visibility": 750.0, "cloud_base": 0.0, "cloud_depth": 0.0, "cloud_cover": 0.0,
		"enemy_range": 0.6, "sun": 0.42,
		"sky_top": Color(0.66, 0.69, 0.73), "sky_horizon": Color(0.74, 0.77, 0.80),
		"fog": Color(0.74, 0.77, 0.81),
	},
}


static func display_name(id: String) -> String:
	if id == "random":
		return "RANDOM"
	return str(PRESETS.get(id, PRESETS[DEFAULT])["name"])


## Is the land under snow in this weather (from resolve())?
static func winter(w: Dictionary) -> bool:
	return w.has("snow")


## The next setting in the menu's cycle.
static func next(id: String) -> String:
	var i := ORDER.find(id)
	return ORDER[(i + 1) % ORDER.size()]


## A concrete preset id for a setting: RANDOM picks one from `seed`.
static func pick(id: String, seed: int) -> String:
	if PRESETS.has(id):
		return id
	var real := ORDER.filter(func(o: String) -> bool: return PRESETS.has(o))
	return real[posmod(seed, real.size())]


## The weather for a game: the preset's values, plus the wind direction for this `seed`.
## Every game that uses the same id and seed (co-op) gets the same weather.
static func resolve(id: String, seed: int) -> Dictionary:
	var pid := pick(id, seed)
	var w: Dictionary = PRESETS[pid].duplicate()
	w["id"] = pid
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var spread: float = w["wind_spread"]
	w["wind_from"] = fposmod(PREVAILING_FROM + rng.randf_range(-spread, spread), 360.0)
	w["wind"] = float(w["wind"]) * rng.randf_range(0.85, 1.15)
	return w


## Steady wind as a world vector (m/s): -Z is north, +X east. Wind FROM the north-west
## blows towards the south-east (+X, +Z).
static func wind_vector(w: Dictionary) -> Vector3:
	var from := deg_to_rad(float(w["wind_from"]))
	# the direction it comes from, on the map: north = -Z, east = +X
	var src := Vector3(sin(from), 0.0, -cos(from))
	return -src * float(w["wind"])


## Fog density for the renderer from a visibility in metres (where about 5% of the light gets
## through: exp(-density * d) = 0.05).
static func fog_density(visibility: float) -> float:
	return 3.0 / maxf(visibility, 100.0)


## How thick the rotor's dust cloud is, 0..1. `agl` metres above the ground, `rotor_d` the
## rotor diameter, `thrust` 0..1 of the rotor's lift (collective x rpm^2), `ground_speed` m/s,
## `surface` how dusty the ground is (0 water/concrete .. 1 loose dirt), `dust` the weather's.
## Dust rises within about 1.5 rotor diameters of the ground, thickest in a slow hover or
## landing; above about 15 kt the aircraft outruns its own cloud.
static func brownout(agl: float, rotor_d: float, thrust: float, ground_speed: float, surface: float, dust: float) -> float:
	var height := 1.0 - smoothstep(rotor_d * 0.35, rotor_d * 1.5, agl)
	var wash := smoothstep(0.15, 0.55, thrust)
	var slow := 1.0 - smoothstep(5.0, 12.0, ground_speed)
	return clampf(height * wash * (0.25 + 0.75 * slow) * surface * dust, 0.0, 1.0)


## Wind for a report: "310/12" (from, knots).
static func report(wind: Vector3) -> String:
	var kt := Vector2(wind.x, wind.z).length() * HeliFlightModel.KT
	if kt < 1.0:
		return "CALM"
	var from := fposmod(rad_to_deg(atan2(-wind.x, wind.z)), 360.0)
	var d := roundi(from / 10.0) * 10 % 360
	return "%03d/%02d" % [360 if d == 0 else d, roundi(kt)]
