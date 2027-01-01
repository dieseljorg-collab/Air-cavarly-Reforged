class_name Ballistics
extends RefCounted
## Exterior ballistics for every round and rocket in the game. Plain math, no scene nodes, so it
## ports to Unity as-is (Vector3 = Vector3, Dictionary = a struct table).
##
## A round is a point mass: gravity pulls it down and air drag slows it,
##   a = g - k * |v| * v          (k = rho * Cd * A / 2m, in 1/m)
## which gives v(x) = v0 * e^(-k x) along the path. k is fitted per cartridge so the speed at
## range matches published ball-ammo tables (sea level, standard air). Rockets add a motor that
## pushes along the velocity for `burn` seconds.
##
## Over flat-ish fire the time to range x is t = (e^(k x) - 1) / (k v0), and the round drops
## g t^2 / 2 below the bore line in that time, whatever the drag. That is what shooters hold over.

const GRAVITY := 9.81

## velocity: muzzle velocity (m/s); k: drag (1/m); tracer: burn-out range of the tracer (m);
## colour: tracer colour (NATO red, Warsaw Pact green); burn/thrust: rocket motor (s, m/s^2);
## life: self-destruct after this many seconds (0 = flies until it hits something).
const ROUNDS := {
	# 7.62x51 NATO M80 ball / M62 tracer (M134, M60, M24): 853 m/s, ~550 m/s at 500 m
	"762x51": {"velocity": 853.0, "k": 0.00088, "tracer": 900.0, "colour": Color(1.0, 0.38, 0.15)},
	# 5.56x45 M855 (M4, M249): 880 m/s, ~620 m/s at 300 m
	"556x45": {"velocity": 880.0, "k": 0.00115, "tracer": 800.0, "colour": Color(1.0, 0.38, 0.15)},
	# 7.62x39 M43 / T-45 tracer (AK): 715 m/s, ~470 m/s at 300 m
	"762x39": {"velocity": 715.0, "k": 0.0014, "tracer": 800.0, "colour": Color(0.45, 1.0, 0.35)},
	# 7.62x54R LPS / T-46 (PKM, SVD): 825 m/s, ~540 m/s at 500 m
	"762x54r": {"velocity": 825.0, "k": 0.00085, "tracer": 1000.0, "colour": Color(0.45, 1.0, 0.35)},
	# 12.7x108 B-32 / BZT (DShK): 840 m/s, ~500 m/s at 1000 m
	"127x108": {"velocity": 840.0, "k": 0.00052, "tracer": 1500.0, "colour": Color(0.45, 1.0, 0.35)},
	# 12.7x99 M33 / M17 tracer (M2 on the gun trucks): 887 m/s, ~560 m/s at 1000 m
	"127x99": {"velocity": 887.0, "k": 0.00046, "tracer": 1600.0, "colour": Color(1.0, 0.38, 0.15)},
	# 14.5x114 B-32 / BZT (KPVT in the BRDM-2 / BTR-70 turret): ~990 m/s, ~790 m/s at 500 m
	"145x114": {"velocity": 990.0, "k": 0.00045, "tracer": 2000.0, "colour": Color(0.45, 1.0, 0.35)},
	# PG-7V (RPG-7): 115 m/s off the launcher, sustainer to ~295 m/s, self-destructs at ~920 m
	"pg7v": {"velocity": 115.0, "k": 0.0006, "tracer": 920.0, "colour": Color(1.0, 0.7, 0.3),
		"burn": 0.45, "thrust": 420.0, "life": 4.3},
	# M136 AT4: 285 m/s, no sustainer
	"at4": {"velocity": 285.0, "k": 0.0008, "tracer": 600.0, "colour": Color(1.0, 0.7, 0.3), "life": 3.0},
	# 20x102 HEI (GIAT M621 on the Gazelle): ~1005 m/s, ~690 m/s at 1000 m. he/he_damage: the
	# shell bursts where it strikes (fragment radius m, damage at the centre)
	"20x102": {"velocity": 1005.0, "k": 0.00038, "tracer": 2000.0, "colour": Color(1.0, 0.38, 0.15),
		"he": 3.0, "he_damage": 90.0},
	# 30x113 M789 HEDP (M230 on the AH-64): ~805 m/s, heavy for its speed so it slows and drops a
	# lot (~520 m/s at 1500 m); bursts on impact
	"30x113": {"velocity": 805.0, "k": 0.0007, "tracer": 1800.0, "colour": Color(1.0, 0.38, 0.15),
		"he": 4.0, "he_damage": 120.0},
	# 23x115 OFZ / BZ (NR-23 on the Mi-2URN): ~690 m/s, a short barrel and a stubby shell, so it
	# slows and drops quickly (~420 m/s at 1000 m); bursts on impact
	"23x115": {"velocity": 690.0, "k": 0.00068, "tracer": 1500.0, "colour": Color(0.45, 1.0, 0.35),
		"he": 2.5, "he_damage": 80.0},
	# 125 mm 2A46 (T-72), HEAT-FS: 905 m/s
	"125mm": {"velocity": 905.0, "k": 0.00025, "tracer": 3000.0, "colour": Color(0.45, 1.0, 0.35)},
	# 120 mm of the Leopard 2, a long-rod shot
	"120mm": {"velocity": 1500.0, "k": 0.00005, "tracer": 3500.0, "colour": Color(1.0, 0.45, 0.2)},
	# 105 mm L7 of the Leopard 1 and 115 mm U-5TS of the T-62: solid shot of the 1970s, 1478 and 1615 m/s
	"105x617": {"velocity": 1478.0, "k": 0.00007, "tracer": 3500.0, "colour": Color(1.0, 0.45, 0.2)},
	"115mm": {"velocity": 1615.0, "k": 0.00009, "tracer": 3500.0, "colour": Color(0.45, 1.0, 0.35)},
	# 122 mm D-30 / BM-21, for the D-30's direct fire: HEAT-FS at 740 m/s
	"122mm": {"velocity": 740.0, "k": 0.0003, "tracer": 3000.0, "colour": Color(0.45, 1.0, 0.35)},
	# 30x165 3UBR6 / 3UOF8 (2A42 on the BMP-2): 970 m/s, ~690 m/s at 1000 m; HE bursts on impact
	"30x165": {"velocity": 970.0, "k": 0.00034, "tracer": 2500.0, "colour": Color(0.45, 1.0, 0.35),
		"he": 3.0, "he_damage": 110.0, "life": 8.0},
	# 30x173 (GAU-8/A of the A-10), four PGU-14 armour-piercing to one PGU-13 HE: 1010 m/s, ~780 m/s at 1000 m
	"30x173": {"velocity": 1010.0, "k": 0.00026, "tracer": 3200.0, "colour": Color(1.0, 0.45, 0.18),
		"he": 2.6, "he_damage": 120.0, "life": 8.0},
	# 25x137 M792 HEI-T / M791 APDS-T (M242 on the Bradley): 1100 m/s, ~790 m/s at 1000 m
	"25x137": {"velocity": 1100.0, "k": 0.00033, "tracer": 2200.0, "colour": Color(1.0, 0.38, 0.15),
		"he": 2.6, "he_damage": 95.0},
	# 20x139 (Rh 202 on the Marder): like the 20x102 with more behind it
	"20x139": {"velocity": 1050.0, "k": 0.00036, "tracer": 2100.0, "colour": Color(1.0, 0.38, 0.15),
		"he": 2.4, "he_damage": 85.0},
	# 35x228 (KDA on the Gepard): a heavy shell that keeps its speed, bursts on impact
	"35x228": {"velocity": 1175.0, "k": 0.00028, "tracer": 2600.0, "colour": Color(1.0, 0.45, 0.18),
		"he": 3.4, "he_damage": 130.0, "life": 7.0},
	# 105 mm M102 firing straight at something: HEAT-T at 494 m/s; the 155 mm of the M109 (the towed one never does)
	"105mm": {"velocity": 494.0, "k": 0.0002, "tracer": 3000.0, "colour": Color(1.0, 0.45, 0.2)},
	"155mm": {"velocity": 565.0, "k": 0.0001, "tracer": 3000.0, "colour": Color(1.0, 0.45, 0.2)},
	# 152 mm of the 2S3, straight at something close
	"152mm": {"velocity": 600.0, "k": 0.0001, "tracer": 3000.0, "colour": Color(0.45, 1.0, 0.35)},
	# 73 mm of the BMP-1: a slow, light shell with a short reach
	"73mm": {"velocity": 560.0, "k": 0.0004, "tracer": 1800.0, "colour": Color(0.45, 1.0, 0.35)},
	# 23x152B OFZT / BZT (ZU-23-2 anti-aircraft gun): ~970 m/s, a heavy 190 g shell that keeps
	# its speed well (~690 m/s at 1000 m); the HE shells burst on impact, every few a tracer
	"23x152": {"velocity": 970.0, "k": 0.00034, "tracer": 2000.0, "colour": Color(0.45, 1.0, 0.35),
		"he": 2.5, "he_damage": 80.0, "life": 7.0},
	# 120x570 M829A1 (M256 on the M1A1): a long-rod sabot at ~1575 m/s that loses only ~65 m/s a
	# kilometre. Flown by TankShells, single player only (not in ORDER).
	"120x570": {"velocity": 1575.0, "k": 0.00004, "tracer": 3500.0, "colour": Color(1.0, 0.55, 0.3)},
	# 120x570 M830 HEAT-MP-T: ~1140 m/s, blunt, so it slows quickly; shaped charge and fragments
	"120heat": {"velocity": 1140.0, "k": 0.0002, "tracer": 3500.0, "colour": Color(1.0, 0.45, 0.2)},
}

## What a round does when it strikes (armour and hit damage): cal = calibre (mm), pen = steel
## armour (mm RHA, flat on) it goes through at the muzzle; a bullet's falls as it slows (about
## v^1.4, the De Marre rule). kind: "ball" (lead or mild-steel core), "ap" (hardened core),
## "api" (armour-piercing incendiary: starts fires), "heat" (shaped-charge rocket: its jet goes
## through whatever its speed, and it bursts: blast = radius (m) of the burst on the airframe).
## Figures are rounded published values for the ammunition the game's guns fire:
## 7.62x39 M43 (mild steel core) ~7 mm, 7.62x54R LPS ~10 mm, 7.62x51 M80 ~6 mm, 5.56 M855 ~7 mm,
## 12.7x108 B-32 API ~25 mm (~20 mm at 500 m), 12.7x99 M33 ~18 mm, 14.5x114 B-32 ~38 mm
## (~32 mm at 500 m), PG-7V ~260 mm, AT4 ~400 mm.
const TERMINAL := {
	"762x51": {"cal": 7.62, "pen": 6.0, "kind": "ball"},
	"556x45": {"cal": 5.56, "pen": 7.0, "kind": "ball"},
	"762x39": {"cal": 7.62, "pen": 7.0, "kind": "ball"},
	"762x54r": {"cal": 7.62, "pen": 10.0, "kind": "ap"},
	"127x108": {"cal": 12.7, "pen": 25.0, "kind": "api"},
	"127x99": {"cal": 12.7, "pen": 18.0, "kind": "ball"},
	"145x114": {"cal": 14.5, "pen": 38.0, "kind": "api"},
	"pg7v": {"cal": 85.0, "pen": 260.0, "kind": "heat", "blast": 3.0},
	"at4": {"cal": 84.0, "pen": 400.0, "kind": "heat", "blast": 2.5},
	"20x102": {"cal": 20.0, "pen": 15.0, "kind": "api"},
	"30x113": {"cal": 30.0, "pen": 50.0, "kind": "api"},
	"23x115": {"cal": 23.0, "pen": 18.0, "kind": "api"},
	"125mm": {"cal": 125.0, "pen": 450.0, "kind": "heat", "blast": 6.0},
	"120mm": {"cal": 120.0, "pen": 560.0, "kind": "ap"},
	"105x617": {"cal": 105.0, "pen": 320.0, "kind": "ap"},
	"115mm": {"cal": 115.0, "pen": 330.0, "kind": "ap"},
	"20x139": {"cal": 20.0, "pen": 32.0, "kind": "api"},
	"35x228": {"cal": 35.0, "pen": 65.0, "kind": "api"},
	"122mm": {"cal": 122.0, "pen": 460.0, "kind": "heat", "blast": 9.0},
	"25x137": {"cal": 25.0, "pen": 60.0, "kind": "api"},
	"105mm": {"cal": 105.0, "pen": 130.0, "kind": "heat", "blast": 7.5},
	"155mm": {"cal": 155.0, "pen": 60.0, "kind": "heat", "blast": 12.0},
	"152mm": {"cal": 152.0, "pen": 60.0, "kind": "heat", "blast": 11.0},
	"73mm": {"cal": 73.0, "pen": 300.0, "kind": "heat", "blast": 4.0},
	"30x165": {"cal": 30.0, "pen": 55.0, "kind": "api"},
	"30x173": {"cal": 30.0, "pen": 69.0, "kind": "api"},
	"23x152": {"cal": 23.0, "pen": 25.0, "kind": "api"},
	# a MANPADS warhead (9M32M Strela-2M 1.15 kg, 9M39 Igla 1.17 kg HE-frag) going off against the
	# airframe: the "heat" kind makes it burst on the zones round the point it strikes
	"manpads": {"cal": 72.0, "pen": 20.0, "kind": "heat", "blast": 3.0},
	# an anti-tank missile's warhead (HOT, Falanga, Hellfire) striking an aircraft
	# M829A1 ~570 mm at 2 km, M830 ~600 mm at any range (published estimates)
	"120x570": {"cal": 120.0, "pen": 600.0, "kind": "ap"},
	"120heat": {"cal": 120.0, "pen": 600.0, "kind": "heat", "blast": 6.0},
	"tow2": {"cal": 152.0, "pen": 900.0, "kind": "heat", "blast": 6.0},      # TOW-2A: a second charge against reactive armour
	"atgm": {"cal": 130.0, "pen": 700.0, "kind": "heat", "blast": 6.0},
}

## Index of each round for the network (stable order: only ever append).
const ORDER := ["762x51", "556x45", "762x39", "762x54r", "127x108", "127x99", "pg7v", "at4", "145x114", "20x102", "30x113", "atgm", "23x115", "23x152", "manpads", "125mm", "122mm", "30x165", "25x137", "105mm", "155mm", "30x173", "tow2", "120mm", "20x139", "35x228", "152mm", "73mm", "105x617", "115mm"]


static func round_data(id: String) -> Dictionary:
	return ROUNDS.get(id, ROUNDS["762x51"])


static func index_of(id: String) -> int:
	return maxi(ORDER.find(id), 0)


static func id_at(i: int) -> String:
	return ORDER[clampi(i, 0, ORDER.size() - 1)]


## Terminal data (TERMINAL) of a round; "" or unknown = a rifle ball round.
static func terminal(id: String) -> Dictionary:
	return TERMINAL.get(id, TERMINAL["762x39"])


## How much of its muzzle penetration a round has left at `speed` m/s (HEAT keeps all of it).
static func pen_at(id: String, speed: float) -> float:
	var t := terminal(id)
	if t["kind"] == "heat" or speed <= 0.0:
		return float(t["pen"])
	return float(t["pen"]) * pow(clampf(speed / velocity(id), 0.05, 1.2), 1.4)


static func velocity(id: String) -> float:
	return float(round_data(id)["velocity"])


static func drag(id: String) -> float:
	return float(round_data(id)["k"])


## One step of flight: returns the new velocity. `thrust` (m/s^2) pushes along the velocity.
static func step_velocity(v: Vector3, k: float, dt: float, thrust := 0.0) -> Vector3:
	if thrust > 0.0 and v.length_squared() > 1e-6:
		v += v.normalized() * thrust * dt
	v += Vector3.DOWN * GRAVITY * dt
	return v - v * minf(k * v.length() * dt, 0.5)


## Rocket motor push for a round of this kind `age` seconds after firing (0 for bullets).
static func thrust_at(id: String, age: float) -> float:
	var r := round_data(id)
	return float(r.get("thrust", 0.0)) if age < float(r.get("burn", 0.0)) else 0.0


## Seconds a bullet needs to fly `dist` metres (flat fire, no motor).
static func time_to(dist: float, v0: float, k: float) -> float:
	if k <= 1e-7:
		return dist / v0
	var e := exp(minf(k * dist, 30.0))
	return (e - 1.0) / (k * v0)


## Speed left after `dist` metres.
static func speed_at(dist: float, v0: float, k: float) -> float:
	return v0 * exp(-k * dist)


## How far the round falls below the bore line on the way to `dist` metres.
static func drop_at(dist: float, v0: float, k: float) -> float:
	var t := time_to(dist, v0, k)
	return 0.5 * GRAVITY * t * t


## Time of flight to `dist` metres for any round, rockets included (rockets by a short
## simulation, since the motor changes the speed along the way).
static func flight_time(id: String, dist: float, launch_speed := -1.0) -> float:
	var r := round_data(id)
	var v0 := float(r["velocity"]) if launch_speed < 0.0 else launch_speed
	if not r.has("burn"):
		return time_to(dist, v0, float(r["k"]))
	var s := 0.0
	var v := v0
	var t := 0.0
	var dt := 1.0 / 30.0
	while s < dist and t < 20.0:
		var a := thrust_at(id, t) - float(r["k"]) * v * v
		v = maxf(v + a * dt, 1.0)
		s += v * dt
		t += dt
	return t - (s - dist) / v


## The direction to fire so a round of `id` lands on `to`: aims above the line of sight by
## the drop, then corrects the aim point by where a simulated round actually passes (drag
## slows the fall a little too, so g t^2 / 2 alone over-holds at long range).
## `carrier_vel` is the shooter's own velocity (the round keeps it). Ignores target motion:
## add the lead to `to` before calling.
static func aim_dir(from: Vector3, to: Vector3, id: String, carrier_vel := Vector3.ZERO, passes := 3, muzzle_velocity := -1.0) -> Vector3:
	var d := to - from
	var dist := d.length()
	if dist < 0.01:
		return Vector3.FORWARD
	var v0 := muzzle_velocity if muzzle_velocity > 0.0 else velocity(id)
	var t := flight_time(id, dist, v0)
	var aim := to + Vector3.UP * (0.5 * GRAVITY * t * t) - carrier_vel * t
	for i in passes:
		var dir := (aim - from).normalized()
		var near := closest_approach(from, dir * v0 + carrier_vel, id, to, t * 1.5 + 0.5)
		aim += to - near
	return (aim - from).normalized()


## The point where a round fired from `from` at `v0` passes closest to `to`.
static func closest_approach(from: Vector3, v0: Vector3, id: String, to: Vector3, max_t: float, dt := 1.0 / 60.0) -> Vector3:
	var k := drag(id)
	var p := from
	var v := v0
	var age := 0.0
	var best := from
	var best_d := INF
	while age < max_t:
		var nv := step_velocity(v, k, dt, thrust_at(id, age))
		var np := p + (v + nv) * 0.5 * dt
		var ab := np - p
		var f := clampf((to - p).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var c := p + ab * f
		var dd := c.distance_squared_to(to)
		if dd < best_d:
			best_d = dd
			best = c
		elif f <= 0.0:
			break                           # moving away again
		p = np
		v = nv
		age += dt
	return best


## Where a round fired from `from` with launch velocity `v0` is after `t` seconds (a short
## simulation; used for drawing tracers and for tests). Returns [pos, vel].
static func fly(from: Vector3, v0: Vector3, id: String, t: float, dt := 1.0 / 60.0) -> Array:
	var k := drag(id)
	var p := from
	var v := v0
	var age := 0.0
	while age < t - 1e-6:
		var h := minf(dt, t - age)
		var nv := step_velocity(v, k, h, thrust_at(id, age))
		p += (v + nv) * 0.5 * h
		v = nv
		age += h
	return [p, v]


## A tracer's basis: `b` with its sides scaled by `width` and its length (local Z) by `length`.
## (Basis.scaled() scales along the parent's axes, which stretches a tracer the wrong way.)
static func stretch(b: Basis, width: float, length: float) -> Basis:
	return Basis(b.x * width, b.y * width, b.z * length)
