class_name ReconJet
extends AttackJet
## A photo jet: the RF-4C and the Su-17M4R. One fast, level pass over `strike.focus` with the cameras running, then home. The
## pictures count once it is well away (AirStrike.photographed), so shooting it down on its way out still helps.
##   ingress - low, fast, straight at it
##   run     - level over the place, taking pictures
##   egress  - round and home

const FAST := 240.0                  # m/s
const RUN_AT := 2600.0               # m from the place it goes to the height for the pictures
const PHOTO_HEIGHT := 240.0
const PHOTO_RANGE := 420.0           # m beside the place the cameras still show it

const AWAY := 4200.0                 # m from the place nobody there can stop it any more

var has_photos := false
var delivered := false


func arm() -> void:
	cruise = FAST


func think(dt: float) -> void:
	_t += dt
	var fm := heli.fm as PlaneFlightModel
	if not _flies(fm):
		return
	var p := strike.focus
	var d := _flat(p - fm.pos)
	if state != "egress" and hurt():
		set_state("egress")
	match state:
		"ingress":
			pilot.fly_to(p, cruise, LOW)
			if d < RUN_AT:
				set_state("run")
		"run":
			var ahead := (p - fm.pos).dot(fm.vel) > 0.0
			if ahead:
				pilot.fly_to(p, cruise, PHOTO_HEIGHT)
			if d < PHOTO_RANGE:
				has_photos = true
			if not ahead and d > 500.0:
				passes += 1
				set_state("egress")
		"egress":
			pilot.fly_to(strike.exit_point(), cruise + 25.0, LOW)
			if has_photos and not delivered and d > AWAY:
				delivered = true
				strike.photographed.emit(heli.def.id, p)
			if d > strike.GONE:
				gone = true
	_steer(fm, dt)
