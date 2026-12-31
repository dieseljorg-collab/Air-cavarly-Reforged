class_name GraphicsQuality
extends RefCounted
## SETTINGS > GRAPHICS: LOW, MEDIUM or HIGH, saved with the other settings (GameSettings).
## World calls apply() once the sun and sky exist; the distances it sets are read by the systems
## that make things later (Vegetation, AircraftLod).
##
## HIGH is how the game looked before the setting existed. MEDIUM (the default) keeps the look
## but draws shadows from one cascade over a shorter distance and renders the 3D view
## at 85 % size (760 lines at most), with edges smoothed as on HIGH until the phone falls behind (FramePace). LOW is for older phones: no shadows, a smaller 3D view, trees and small aircraft
## parts drawn less far, and 30 frames a second, which also keeps the phone cooler.

const ORDER := ["low", "medium", "high"]
const DEFAULT := "medium"
const NAMES := {"low": "LOW", "medium": "MEDIUM", "high": "HIGH"}
const HINTS := {"low": "30 fps, no shadows", "medium": "most phones", "high": "newer phones"}

const PRESETS := {
	"low": {"max_lines": 540, "shadows": false, "shadow_distance": 0.0, "shadow_splits": 1, "msaa": Viewport.MSAA_DISABLED,
		"scale": 0.7, "veg_range": 0.6, "detail_range": 0.6, "part_shadow_min": 1.5, "max_fps": 30, "sky_radiance": Sky.RADIANCE_SIZE_32},
	"medium": {"max_lines": 760, "shadows": true, "shadow_distance": 140.0, "shadow_splits": 1, "msaa": Viewport.MSAA_2X,
		"scale": 0.85, "veg_range": 0.85, "detail_range": 0.85, "part_shadow_min": 1.5, "max_fps": 60, "sky_radiance": Sky.RADIANCE_SIZE_64},
	"high": {"max_lines": 0, "shadows": true, "shadow_distance": 220.0, "shadow_splits": 2, "msaa": Viewport.MSAA_2X,
		"scale": 1.0, "veg_range": 1.0, "detail_range": 1.0, "part_shadow_min": 0.0, "max_fps": 60, "sky_radiance": Sky.RADIANCE_SIZE_64},
}

## The preset in force for the game being built (World sets it from GameSettings).
static var current := DEFAULT


static func preset(id: String = "") -> Dictionary:
	if id == "":
		id = current
	return PRESETS.get(id, PRESETS[DEFAULT])


static func next(id: String) -> String:
	var i := ORDER.find(id)
	return ORDER[(i + 1) % ORDER.size()]


## How far trees and bushes are drawn, relative to HIGH.
static func veg_range() -> float:
	return float(preset()["veg_range"])


## How far small aircraft parts are drawn, relative to HIGH (AircraftLod).
static func detail_range() -> float:
	return float(preset()["detail_range"])


## Aircraft parts smaller than this (metres) cast no shadow (AircraftLod).
static func part_shadow_min() -> float:
	return float(preset()["part_shadow_min"])


## Sets up the viewport, the sun's shadows and the frame cap for preset `id`.
static func apply(id: String, viewport: Viewport, sun: DirectionalLight3D, env: Environment) -> void:
	current = id if PRESETS.has(id) else DEFAULT
	var p := preset()
	if viewport:
		viewport.msaa_3d = p["msaa"]
		# bilinear is the cheapest upscale and the only one every renderer has
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	if sun:
		sun.shadow_enabled = p["shadows"]
		sun.directional_shadow_max_distance = p["shadow_distance"] if p["shadows"] else 0.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if p["shadow_splits"] == 1 \
				else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if env and env.sky:
		env.sky.radiance_size = p["sky_radiance"]
	Engine.max_fps = p["max_fps"]
	apply_pace(viewport, sun)


## What FramePace has taken off the preset on a phone that can't keep up (nothing, normally).
static func apply_pace(viewport: Viewport, sun: DirectionalLight3D) -> void:
	var p := preset()
	if viewport:
		viewport.msaa_3d = p["msaa"] if FramePace.now() == 0 else Viewport.MSAA_DISABLED
		viewport.scaling_3d_scale = scale_3d(DisplayServer.window_get_size()) * FramePace.scale()
	if sun:
		sun.shadow_enabled = p["shadows"] and FramePace.shadows()


## The 3D view's share of the screen's resolution: the preset's scale, and never more than its
## max_lines from top to bottom. A mid-range phone often has a very sharp screen (1080 x 2520)
## in front of a small graphics chip; the buttons and text stay at the full resolution.
static func scale_3d(window: Vector2i) -> float:
	var p := preset()
	var s := float(p["scale"])
	var lines := int(p["max_lines"])
	var short := mini(window.x, window.y)
	if lines > 0 and short > 0:
		s = minf(s, float(lines) / short)
	return s
