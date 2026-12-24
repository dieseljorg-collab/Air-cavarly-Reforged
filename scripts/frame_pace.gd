class_name FramePace
extends RefCounted
## Keeps the game playable on a phone that can't hold the frame rate its GRAPHICS setting asks
## for. BatterySaver feeds it every frame while flying; when the frame rate stays under 80 % of
## the cap it takes one step down, looks again, and stops as soon as the phone keeps up:
##   1  no shadows, the 3D view drawn a fifth smaller, and flying is simulated 30 times a second
##      with the aircraft moved on in between (BatterySaver.glides), so it still looks like 60
##   2  a steady 30 frames instead of an uneven 40
##   3  the 3D view smaller again
## The step is saved with the settings, so the next flight starts smooth, and forgotten when the
## player picks a GRAPHICS setting. HIGH is left alone: whoever picks it wants the picture.

const MAX_LEVEL := 3
## Raised whenever the game got much lighter: a phone that stepped down before tries in full again.
const TUNING := 3
const SETTLE := 8.0              # seconds after the world appears before judging (loading, shaders)
const WINDOW := 3.0              # seconds each judgement looks at
const KEEP_UP := 0.8             # of the frame cap
const HITCH := 0.5               # a frame this long is a one-off, not the pace
const SCALE := [1.0, 0.8, 0.8, 0.65]

static var level := 0
## Measuring tools: stay at the level set, whatever the frame rate.
static var hold := false

var _t := 0.0
var _frames := 0
var _settle := SETTLE


## A new world, or something else on screen: wait before judging again.
func restart() -> void:
	_settle = SETTLE
	_t = 0.0
	_frames = 0


## One frame of `dt` seconds under a cap of `cap` frames. True when the level just went up.
func frame(dt: float, cap: int) -> bool:
	if hold or not allowed() or dt > HITCH:
		return false
	if _settle > 0.0:
		_settle -= dt
		return false
	_t += dt
	_frames += 1
	if _t < WINDOW:
		return false
	var fps := _frames / _t
	_t = 0.0
	_frames = 0
	if level >= MAX_LEVEL or fps >= cap * KEEP_UP:
		return false
	level += 1
	return true


static func allowed() -> bool:
	return GraphicsQuality.current != "high"


## The level in force (0 on HIGH).
static func now() -> int:
	return level if allowed() else 0


static func scale() -> float:
	return SCALE[now()]


static func shadows() -> bool:
	return now() == 0


## Simulate flying at 30 Hz while drawing up to 60 frames.
static func light_simulation() -> bool:
	return now() >= 1


## Half-rate simulation and a 30 frame cap (LOW draws 30 frames anyway, so stepping twice for
## each would be wasted).
static func half_rate() -> bool:
	return now() >= 2 or int(GraphicsQuality.preset()["max_fps"]) <= 30
