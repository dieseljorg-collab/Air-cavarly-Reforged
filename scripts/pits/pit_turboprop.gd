class_name PitTurboprop
extends RefCounted
## One turboprop engine (the C-130's T56) as its crew sees it. Turbine and propeller turn on one shaft, so
## there is one speed: compressed air turns the starter, at 16 % fuel and spark come by themselves, and
## from then on the propeller's blades hold 100 %, or 72 % at low speed ground idle. The throttle only
## changes how hard it pulls. The condition lever feathers or stops it.
## Per cent, degrees C, psi, inch pounds x1000, pounds an hour x100, gallons.

enum { FEATHER, STOP, RUN, AIR_START }

const LIGHT_AT := 16.0
const CUT_OUT := 60.0                     # the starter lets go here
const LOW := 72.0

var rpm := 0.0
var tit := 15.0
var torque := 0.0
var flow := 0.0
var oil_c := 15.0
var oil_psi := 0.0
var oil_gal := 12.0
var lit := false
var starter := false
var feathered := false
var quick := false                        # started from the MENU: up to speed in a moment


## At flight speed at once.
func set_running(speed: float) -> void:
	lit = true
	starter = false
	feathered = false
	quick = true
	rpm = maxf(rpm, maxf(speed * 100.0, 66.0))
	tit = maxf(tit, 620.0)
	oil_c = maxf(oil_c, 62.0)
	oil_psi = maxf(oil_psi, 50.0)


func cold(oat: float) -> void:
	lit = false; starter = false; feathered = false; quick = false
	rpm = 0.0; tit = oat; torque = 0.0; flow = 0.0; oil_c = oat; oil_psi = 0.0


## It turns fast enough to pull.
func driving() -> bool:
	return lit and rpm > 65.0


## air: pressure at the starter. ready: its start switch is not at STOP. fuel: pressure at the engine.
## lever: the condition lever. power: the throttle, 0..1. kt: airspeed. Returns what just happened: "",
## "light", "out", "hung" (it lost the starter too early) or "cut" (the starter let go).
func step(dt: float, air: bool, ready: bool, fuel: bool, lever: int, low: bool, power: float, on_ground: bool, kt: float, oat: float) -> String:
	var what := ""
	if starter and (not air or not ready or rpm >= CUT_OUT):
		starter = false
		what = "cut"
	if lever == FEATHER:
		feathered = true
	elif lever == AIR_START or on_ground:
		feathered = false
	var asked := fuel and ready and (lever >= RUN or lever == STOP and not on_ground)      # GROUND STOP only works on the ground
	if lit and not asked:
		lit = false
		quick = false
		what = "out"
	elif not lit and asked and rpm >= LIGHT_AT and (starter or not feathered and not on_ground):
		lit = true
		what = "light"
	var full := LOW if low and on_ground else 100.0
	if lit:
		if rpm < 42.0 and not starter and not quick and on_ground:
			lit = false                   # it cannot carry itself yet
			what = "hung"
		else:
			rpm = move_toward(rpm, full, dt * (40.0 if quick else (5.5 if rpm < CUT_OUT else 8.0)))
			if rpm >= full: quick = false
	elif starter:
		rpm = move_toward(rpm, 26.0, dt * 5.0)
	elif not on_ground and not feathered and kt > 60.0:
		rpm = move_toward(rpm, 40.0, dt * 12.0)      # the airstream turns the propeller
	else:
		rpm = maxf(0.0, rpm - dt * (3.0 + rpm * (0.35 if feathered else 0.12)))
	var pull := clampf(power, 0.0, 1.0) if driving() else 0.0
	var heat := oat
	if lit:
		heat = 830.0 - 4.0 * maxf(rpm - 45.0, 0.0) if rpm < 90.0 and not quick and full > 90.0 else lerpf(600.0, 1035.0, pull)
	tit = lerpf(tit, heat, 1.0 - exp(-dt / (1.4 if lit else 12.0)))
	torque = lerpf(torque, lerpf(1.2, 18.6, pull) if driving() else 0.0, 1.0 - exp(-dt / 0.6))
	flow = lerpf(flow, (lerpf(8.0, 24.0, pull) if driving() else 4.0) if lit else 0.0, 1.0 - exp(-dt / 0.6))
	oil_psi = lerpf(oil_psi, clampf(rpm * 0.62, 0.0, 53.0), 1.0 - exp(-dt * 1.2))
	oil_c = lerpf(oil_c, 68.0 + 12.0 * pull if lit else oat, 1.0 - exp(-dt / (26.0 if lit else 200.0)))
	return what
