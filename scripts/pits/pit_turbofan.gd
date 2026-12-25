class_name PitTurbofan
extends RefCounted
## One fighter's turbofan with an afterburner as its pilot sees it (one of these for each engine): a starter turns it, fuel lights
## it once it turns fast enough, it runs up to idle by itself, and the lever then takes it to MIL and through the
## afterburner. Fuel too early makes a hot start.
## Per cent, degrees C, psi, pounds an hour.

const MIL := 0.75                         # the lever's place where the afterburner begins

# the engine's own numbers; as they stand here an F110
var light_at := 20.0                      # % rpm: fuel before that makes a hot start
var idle := 70.0
var top := 100.0                          # % rpm at MIL, 3 more in the afterburner
var hot_idle := 470.0                     # C
var hot_mil := 900.0
var oil_idle := 31.0                      # psi
var burn_idle := 1000.0                   # lb/h
var burn_mil := 9800.0
var burn_ab := 40000.0                    # on top of MIL

var rpm := 0.0
var ftit := 15.0
var oil := 0.0
var nozzle := 96.0
var flow := 0.0
var lit := false
var hot := false                          # fuel burns behind a compressor that hardly turns
var quick := false                        # started from the MENU: at idle in a moment


func cold(oat: float) -> void:
	rpm = 0.0; ftit = oat; oil = 0.0; nozzle = 96.0; flow = 0.0
	lit = false; hot = false; quick = false


func set_running(speed: float) -> void:
	lit = true
	hot = false
	quick = true
	rpm = maxf(rpm, speed * idle)
	ftit = maxf(ftit, 480.0)
	oil = maxf(oil, 30.0 * speed)


## It gives thrust.
func driving() -> bool:
	return lit and rpm > idle - 12.0


## starter: the speed the starter turns it to, 0 = it does not. fuel: the lever is out of OFF and the fuel is on.
## lever: 0..1. burner: the afterburner may light. kt: airspeed turns it too. Returns "", "light", "hot" or "out".
func step(dt: float, starter: float, fuel: bool, lever: float, burner: bool, kt: float, oat: float) -> String:
	var what := ""
	if not fuel:
		if lit: what = "out"
		lit = false; hot = false; quick = false
	elif not lit and not hot:
		if rpm >= light_at:
			lit = true
			what = "light"
		elif starter > 0.0 and rpm > 2.0:
			hot = true
			what = "hot"
	var to := maxf(starter, minf(kt * 0.05, 24.0))
	var rate := 2.7 if starter > rpm else 2.0
	if lit:
		to = lerpf(idle, top, minf(lever / MIL, 1.0)) + (3.0 * clampf((lever - MIL) / (1.0 - MIL), 0.0, 1.0) if burner else 0.0)
		rate = 30.0 if quick else (4.2 if rpm < idle - 1.0 else 14.0)
	elif hot:
		to = maxf(starter, 12.0)
	rpm = move_toward(rpm, to, dt * rate) if rpm < to or lit else maxf(to, rpm - dt * (1.0 + rpm * 0.09))
	if quick and rpm >= idle - 0.5: quick = false
	var ab := clampf((lever - MIL) / (1.0 - MIL), 0.0, 1.0) if burner and lit and rpm > top - 5.0 else 0.0
	var heat := oat
	if hot: heat = 1080.0
	elif lit: heat = 610.0 if rpm < idle - 2.0 else lerpf(hot_idle, hot_mil, clampf((rpm - idle) / (top - idle), 0.0, 1.0))
	ftit = lerpf(ftit, heat, 1.0 - exp(-dt / (1.6 if lit or hot else 14.0)))
	oil = lerpf(oil, clampf(rpm * oil_idle / idle - (0.0 if rpm > 15.0 else 5.0), 0.0, 55.0), 1.0 - exp(-dt * 1.5))
	var open := 96.0
	if lit and rpm > idle - 8.0: open = lerpf(94.0, 6.0, clampf((rpm - idle - 4.0) / 18.0, 0.0, 1.0)) if ab <= 0.0 else lerpf(18.0, 82.0, ab)
	nozzle = lerpf(nozzle, open, 1.0 - exp(-dt * 2.5))
	var burns := 0.0
	if lit: burns = burn_idle * 0.7 if rpm < idle - 2.0 else lerpf(burn_idle, burn_mil, pow(clampf((rpm - idle) / (top - idle), 0.0, 1.0), 1.5)) + burn_ab * ab
	flow = lerpf(flow, burns, 1.0 - exp(-dt * 2.0))
	return what
