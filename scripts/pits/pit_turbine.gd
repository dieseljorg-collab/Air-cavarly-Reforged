class_name PitTurbine
extends RefCounted
## One turboshaft engine as its pilot sees it: a starter turns the core, fuel and a spark light it,
## it speeds up by itself, and a lever chooses ground idle or governed flight speed.
## Per cent of core speed (ng), per cent of power turbine speed (np), degrees C and psi.

var idle := 63.0                          # core speed at ground idle
var light_at := 12.0                      # core speed where fuel will burn
var cut_out := 58.0                       # the starter lets go here
var idle_np := 62.0                       # power turbine (and rotor) speed at ground idle
var hot := 880.0                          # temperature of a start with too little air

var ng := 0.0
var np := 0.0
var tgt := 15.0
var oil_c := 15.0
var oil_psi := 0.0
var lit := false
var starter := false
var cooked := false                       # fuel went in before there was air to cool it
var quick := false                        # started from the MENU: up to speed in a moment
var _spark_t := 0.0


## At flight speed at once.
func set_running(rotor: float) -> void:
	lit = true
	starter = false
	cooked = false
	quick = true
	ng = maxf(ng, idle if rotor < 0.8 else 90.0)
	tgt = maxf(tgt, 480.0)
	oil_c = maxf(oil_c, 60.0)
	oil_psi = maxf(oil_psi, 45.0)
	np = maxf(np, rotor * 100.0)


func stop() -> void:
	lit = false
	starter = false
	quick = false


func cold(oat: float) -> void:
	stop()
	ng = 0.0; np = 0.0; tgt = oat; oil_c = oat; oil_psi = 0.0
	cooked = false
	_spark_t = 0.0


## It is turning fast enough to drive the rotor.
func driving() -> bool:
	return lit and ng > idle - 5.0


## lever: 0 off, 1 idle, 2 fly. load: how hard the rotor pulls, 0..1. rotor: its speed, 0..1.
## Returns what just happened: "", "light", "out" or "cut" (the starter let go).
func step(dt: float, air: bool, spark: bool, fuel: bool, lever: int, load: float, rotor: float, oat: float) -> String:
	var what := ""
	if starter and (not air or ng >= cut_out):
		starter = false
		what = "cut"
	if lit and (not fuel or lever == 0):
		lit = false
		quick = false
		what = "out"
	if not lit and fuel and lever > 0 and spark and ng > 4.0:
		_spark_t += dt
		if _spark_t > 1.2:
			lit = true
			cooked = ng < light_at
			_spark_t = 0.0
			what = "light"
	elif not lit:
		_spark_t = 0.0
	var pull := clampf(load, 0.0, 1.1)
	if lit:
		var want := idle if lever == 1 else lerpf(86.0, 101.0, pull)
		var rate := (3.2 if ng < idle else 7.0) * (4.0 if quick else 1.0)
		if ng < 38.0 and not starter and not quick:
			want = 0.0                    # not self-sustaining yet: it hangs and dies
			if ng < 8.0:
				lit = false
				what = "out"
		ng = move_toward(ng, want, dt * rate)
		if ng > idle and lever == 2:
			quick = false
	else:
		if starter:
			ng = move_toward(ng, 27.0, dt * lerpf(5.0, 2.0, ng / 27.0))
		else:
			ng = maxf(0.0, ng - dt * (1.0 + ng * 0.16))
	var heat := oat
	if lit:
		heat = 690.0 - 3.6 * maxf(ng - 25.0, 0.0) if ng < idle - 3.0 else lerpf(520.0, 800.0, pull if lever == 2 else 0.0)
		if cooked and ng < idle - 3.0:
			heat = hot
		elif ng >= idle:
			cooked = false
	tgt = lerpf(tgt, heat, 1.0 - exp(-dt / (1.6 if lit else 14.0)))
	oil_psi = lerpf(oil_psi, clampf(ng * 0.72, 0.0, 68.0), 1.0 - exp(-dt * 1.2))
	oil_c = lerpf(oil_c, 88.0 + 14.0 * pull if lit else oat, 1.0 - exp(-dt / (26.0 if lit else 200.0)))
	# the power turbine is free of the core and geared to the rotor through a freewheel: while it
	# drives, both turn together; a faster rotor runs away from it
	var spin := (idle_np if lever == 1 else 100.0) if driving() else (18.0 if lit else 0.0)
	np = move_toward(np, minf(spin, rotor * 100.0 + 4.0) if driving() else spin, dt * (20.0 if driving() else 8.0))
	if driving() and np > rotor * 100.0 and rotor > 0.05:
		np = rotor * 100.0
	return what
