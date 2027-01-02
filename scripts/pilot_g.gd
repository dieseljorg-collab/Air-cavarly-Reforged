class_name PilotG
extends RefCounted
## What the g does to a jet's pilot (plain math, no scene nodes). Pulling hard drives the blood out of his head: first
## the colours go, then the sides of the picture, then everything, and if he still pulls he faints for some seconds.
## A short peak does nothing, for the blood takes a moment to go and the head has some seconds of oxygen in it.
## With a g-suit and straining he stands about seven g for as long as he likes and nine for about ten seconds; long
## hard turns wear him out. Pushing (negative g) fills the head instead: the picture goes red.

const STANDS := 7.1                  # g he can hold, rested, with suit and straining
const WORN := 1.3                    # g less when he is worn out
const LAG := 0.8                     # s the blood takes to follow
const FAINT := 7.0                   # s he is out
const GROGGY := 3.0                  # s his hands are weak after it
const RED_FROM := -1.8

var head := 1.0                      # the g his head feels, lagging behind
var oxygen := 1.0                    # 1 all right .. 0 he faints
var worn := 0.0                      # 0 rested .. 1 worn out
var red := 0.0                       # 0..1
var out := 0.0                       # s until he comes round
var groggy := 0.0
var faints := 0


func reset() -> void:
	head = 1.0
	oxygen = 1.0
	worn = 0.0
	red = 0.0
	out = 0.0
	groggy = 0.0


func step(g: float, dt: float) -> void:
	head = lerpf(head, g, 1.0 - exp(-dt / LAG))
	worn = clampf(worn + (maxf(g - 5.0, 0.0) / 150.0 if g > 5.0 else -1.0 / 50.0) * dt, 0.0, 1.0)
	var over := head - (STANDS - WORN * worn)
	if over > 0.0:
		oxygen = maxf(0.0, oxygen - (0.035 * over + 0.014 * over * over) * dt)
	elif over < -0.6:
		oxygen = minf(1.0, oxygen + 0.28 * dt)
	red = clampf(red + (0.14 * (RED_FROM - head) if head < RED_FROM else -0.5) * dt, 0.0, 1.0)
	groggy = maxf(0.0, groggy - dt)
	if out > 0.0:
		out -= dt
		if out <= 0.0:
			out = 0.0
			groggy = GROGGY
			oxygen = maxf(oxygen, 0.45)
	elif oxygen <= 0.0 or red >= 1.0:
		out = FAINT
		faints += 1


func awake() -> bool:
	return out <= 0.0


## How much of what he wants his hands do, 0..1.
func hands() -> float:
	return 0.0 if out > 0.0 else 1.0 - 0.6 * groggy / GROGGY


## How much the colours are gone, 0..1.
func grey() -> float:
	return 1.0 if out > 0.0 else smoothstep(0.85, 0.35, oxygen)


## How far the dark has come in from the sides, 0..1 = nothing left.
func tunnel() -> float:
	return 1.0 if out > 0.0 else maxf(smoothstep(0.65, 0.06, oxygen), 0.85 * groggy / GROGGY)
