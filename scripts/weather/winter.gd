class_name Winter
extends RefCounted
## Snow on the ground. `on` is set by World before the map is built (Weather.choose(): the weathers WINTER,
## SNOWFALL and BLIZZARD have it), and everything that draws the land asks it while it is made:
##   ground, roads, runways, houses, grass   shaders with an #ifdef SNOW part (shader(); off, they cost nothing)
##   MeshBatch                               what faces up is white (`snow` = false leaves a batch or a part bare)
##   Vegetation                              snowy spruces, bare broadleaf trees, no autumn colours
##   Weather                                 the rotor blows up snow instead of dust

## Snow as a vertex colour (sRGB).
const LIT := Color(0.73, 0.76, 0.81)
## Snow blown up by the rotor.
const POWDER := Color(0.90, 0.93, 0.97)

static var on := false
## LIT, or brighter without the sun's shadows: this renderer then mixes in the sunlight weaker, and snow would look grey.
static var COLOUR := LIT
static var _gain := 1.0


## Before the map is built, after GraphicsQuality.apply().
static func begin(snowy: bool) -> void:
	on = snowy
	var shadows: bool = GraphicsQuality.preset()["shadows"] and FramePace.shadows()
	_gain = 1.0 if shadows else 1.4
	COLOUR = LIT if shadows else Color(0.85, 0.88, 0.93)


## Shader code for the season: in winter with SNOW defined, and the snow's colour (linear, as ALBEDO).
static func shader(code: String) -> String:
	if not on:
		return code
	return code.replace("shader_type spatial;", "shader_type spatial;\n#define SNOW\nconst vec3 SNOW_COLOUR = vec3(0.455, 0.495, 0.560) * %.2f;" % _gain)
