class_name SmokeMarker
extends FxSource
## A coloured smoke grenade burning on the ground: a thick cloud that rolls up and drifts off with the wind, for BURN
## seconds, then thins out and frees itself. Green marks friendlies, red the target.

const GREEN := Color(0.35, 0.85, 0.35)
const RED := Color(0.95, 0.25, 0.2)
const VIOLET := Color(0.7, 0.35, 0.95)
const YELLOW := Color(1.0, 0.85, 0.2)
const BURN := 45.0


static func pop(parent: Node, at: Vector3, tone: Color, burn := BURN) -> SmokeMarker:
	var s := SmokeMarker.new("marker")
	s.left = burn
	s.name = "Smoke"
	# dyed smoke is deeper than the colour it is marked with on the HUD
	s.colour = Color(Color(tone.r ** 1.5, tone.g ** 1.5, tone.b ** 1.5).lerp(Color(0.6, 0.6, 0.6), 0.35), 0.9) if tone.get_luminance() > 0.25 else Color(tone, 0.85)
	s.position = at + Vector3(0, 0.3, 0)       # the parent sits at the world origin
	parent.add_child(s)
	s.on = true
	Sight.add_smoke(at, burn)
	return s


func _process(dt: float) -> void:
	super(dt)
	if not on or left <= 0.0:
		queue_free()
