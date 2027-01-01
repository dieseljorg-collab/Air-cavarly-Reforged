class_name RideSpots
extends RefCounted
## Where the player sits and looks from in each kind of vehicle (VehicleRide), in the model's frame
## (x right, y up, -z ahead), and what its gun does in his hands. A kind that is not in SPOTS gets
## places worked out from its size, so any new vehicle can be ridden.
## Plain data, engine-free.

## driver: his eye. hatch: true when his head is out of a roof hatch; periscope: he stays under his closed
## one and looks through its glass blocks. The 1988 trucks have a cab inside that VehicleView opens for him;
## the desert vehicles' glass is painted on, so there he looks from just outside the cab.
## deck: men sitting outside, [where (on the deck), the way he faces]. bench: the same, inside under a
## cover. cab: the passenger seat's eye point and the way he faces.
const SPOTS := {
	"m2": {"driver": Vector3(-0.63, 2.265, -1.08), "hatch": true,
		"deck": [[Vector3(1.05, 1.95, 2.1), -PI * 0.5], [Vector3(-1.05, 1.95, 2.1), PI * 0.5], [Vector3(1.05, 1.95, 2.7), -PI * 0.5], [Vector3(-1.05, 1.95, 2.7), PI * 0.5], [Vector3(0.4, 1.95, 2.85), PI], [Vector3(-0.4, 1.95, 2.85), PI]]},
	"m113": {"driver": Vector3(-0.68, 2.135, -0.94), "hatch": true,
		"deck": [[Vector3(1.1, 1.85, 1.1), -PI * 0.5], [Vector3(-1.1, 1.85, 1.1), PI * 0.5], [Vector3(1.1, 1.85, 1.7), -PI * 0.5], [Vector3(-1.1, 1.85, 1.7), PI * 0.5], [Vector3(0.45, 1.85, 1.95), PI], [Vector3(-0.45, 1.85, 1.95), PI]]},
	"bmp2": {"driver": Vector3(-0.62, 1.875, -0.92), "hatch": true,
		"deck": [[Vector3(1.12, 1.62, 1.5), -PI * 0.5], [Vector3(-1.12, 1.62, 1.5), PI * 0.5], [Vector3(1.12, 1.62, 2.1), -PI * 0.5], [Vector3(-1.12, 1.62, 2.1), PI * 0.5], [Vector3(0.45, 1.62, 2.75), PI], [Vector3(-0.45, 1.62, 2.75), PI]]},
	"btr70": {"driver": Vector3(-0.4, 2.13, -1.98), "hatch": true,
		"deck": [[Vector3(0.86, 1.86, 0.3), -PI * 0.5], [Vector3(-0.86, 1.86, 0.3), PI * 0.5], [Vector3(0.86, 1.86, 0.95), -PI * 0.5], [Vector3(-0.86, 1.86, 0.95), PI * 0.5], [Vector3(0.8, 1.94, 1.6), -PI * 0.5], [Vector3(-0.8, 1.94, 1.6), PI * 0.5]]},
	"brdm2": {"driver": Vector3(-0.4, 2.21, -1.0), "hatch": true,
		"deck": [[Vector3(0.66, 1.98, 1), -PI * 0.5], [Vector3(-0.66, 1.98, 1), PI * 0.5]]},
	"t80bv": {"driver": Vector3(0.0, 1.525, -2.19), "periscope": true,
		"deck": [[Vector3(1.5, 1.41, 1.9), -PI * 0.5], [Vector3(-1.5, 1.41, 1.9), PI * 0.5]]},
	"t72": {"driver": Vector3(0.0, 1.65, -2.2), "hatch": true,
		"deck": [[Vector3(1.55, 1.4, 1.9), -PI * 0.5], [Vector3(-1.55, 1.4, 1.9), PI * 0.5]]},
	"leo2": {"driver": Vector3(0.755, 1.98, -2.24), "hatch": true,
		"deck": [[Vector3(1.55, 1.74, 2.75), -PI * 0.5], [Vector3(-1.55, 1.74, 2.75), PI * 0.5]]},
	"marder": {"driver": Vector3(-0.66, 2.13, -1.92), "hatch": true,
		"deck": [[Vector3(1.4, 1.96, 1.1), -PI * 0.5], [Vector3(-1.4, 1.96, 1.1), PI * 0.5], [Vector3(1.4, 1.96, 1.75), -PI * 0.5], [Vector3(-1.4, 1.96, 1.75), PI * 0.5], [Vector3(0.45, 1.97, 3.15), PI], [Vector3(-0.45, 1.97, 3.15), PI]]},
	"gepard": {"driver": Vector3(0.77, 1.90, -1.84), "hatch": true,
		"deck": [[Vector3(1.42, 1.76, 2.75), -PI * 0.5], [Vector3(-1.42, 1.76, 2.75), PI * 0.5]]},
	"t64b": {"driver": Vector3(0.0, 1.462, -2.13), "periscope": true,
		"deck": [[Vector3(1.42, 1.36, 2.0), -PI * 0.5], [Vector3(-1.42, 1.36, 2.0), PI * 0.5]]},
	"leo1": {"driver": Vector3(0.735, 1.93, -2.02), "hatch": true,
		"deck": [[Vector3(1.4, 1.6, 2.6), -PI * 0.5], [Vector3(-1.4, 1.6, 2.6), PI * 0.5]]},
	"t62": {"driver": Vector3(-0.59, 1.95, -1.58), "hatch": true,
		"deck": [[Vector3(1.4, 1.5, 2.1), -PI * 0.5], [Vector3(-1.4, 1.5, 2.1), PI * 0.5]]},
	"bmp1": {"driver": Vector3(-0.62, 1.875, -0.92), "hatch": true,
		"deck": [[Vector3(1.12, 1.62, 1.75), -PI * 0.5], [Vector3(-1.12, 1.62, 1.75), PI * 0.5], [Vector3(1.12, 1.62, 2.35), -PI * 0.5], [Vector3(-1.12, 1.62, 2.35), PI * 0.5], [Vector3(0.45, 1.62, 2.75), PI], [Vector3(-0.45, 1.62, 2.75), PI]]},
	"m109": {"driver": Vector3(-0.86, 1.86, -2.05), "hatch": true},
	"akatsiya": {"driver": Vector3(-0.6, 1.82, -2.29), "hatch": true},
	"sa8": {"driver": Vector3(-0.5, 1.78, -2.66), "cab": [Vector3(0.5, 1.78, -2.66), -PI * 0.5]},
	"m35": {"driver": Vector3(-0.42, 2.14, -0.84),
		"bench": [[Vector3(0.9, 1.72, 2.9), PI * 0.5], [Vector3(-0.9, 1.72, 2.9), -PI * 0.5], [Vector3(0.9, 1.72, 2.2), PI * 0.5], [Vector3(-0.9, 1.72, 2.2), -PI * 0.5], [Vector3(0.9, 1.72, 1.5), PI * 0.5], [Vector3(-0.9, 1.72, 1.5), -PI * 0.5]]},
	"ural": {"driver": Vector3(-0.56, 2.26, -0.72),
		"bench": [[Vector3(0.95, 1.85, 2.9), PI * 0.5], [Vector3(-0.95, 1.85, 2.9), -PI * 0.5], [Vector3(0.95, 1.85, 2.2), PI * 0.5], [Vector3(-0.95, 1.85, 2.2), -PI * 0.5], [Vector3(0.95, 1.85, 1.5), PI * 0.5], [Vector3(-0.95, 1.85, 1.5), -PI * 0.5]]},
	"m49": {"driver": Vector3(-0.42, 2.14, -0.84), "cab": [Vector3(0.42, 2.14, -0.84), -PI * 0.5]},
	"uralfuel": {"driver": Vector3(-0.56, 2.26, -0.72), "cab": [Vector3(0.6, 2.26, -0.72), -PI * 0.5]},
	"bm21": {"driver": Vector3(-0.56, 2.26, -0.72), "cab": [Vector3(0.6, 2.26, -0.72), -PI * 0.5]},
	"humvee": {"driver": Vector3(-0.52, 1.5, -0.04),
		"deck": [[Vector3(0.7, 1.27, 1.75), PI * 0.5], [Vector3(-0.7, 1.27, 1.75), -PI * 0.5], [Vector3(0.7, 1.27, 1.05), PI * 0.5]]},
	"gun_truck": {"driver": Vector3(-0.5, 1.65, -0.72), "cab": [Vector3(1.15, 1.6, 0.0), -PI * 0.5]},
	"matv": {"driver": Vector3(-0.55, 2.25, -1.24), "cab": [Vector3(1.27, 2.2, -0.25), -PI * 0.5]},
	"technical": {"driver": Vector3(-0.38, 1.4, -0.72), "cab": [Vector3(0.9, 1.35, -0.1), -PI * 0.5]},
}

## The gun by cartridge: gap: s between rounds; ammo: carried; slew: how fast it is laid (rad/s);
## sound: [key, dB, pitch]; coax: a machine gun beside a tank gun. shell: a big round (TankShells).
const GUNS := {
	"25x137": {"gap": 0.3, "ammo": 300, "slew": 1.0, "sound": ["autocannon", 2.0, 1.08], "name": "25 MM"},
	"30x165": {"gap": 0.2, "ammo": 500, "slew": 0.8, "sound": ["autocannon", 3.0, 0.95], "name": "30 MM"},
	"23x152": {"gap": 0.06, "ammo": 2000, "slew": 1.0, "sound": ["autocannon", 2.0, 1.15], "name": "23 MM"},
	"20x102": {"gap": 0.06, "ammo": 500, "slew": 0.9, "sound": ["autocannon", 0.0, 1.3], "name": "20 MM"},
	"20x139": {"gap": 0.07, "ammo": 1000, "slew": 1.0, "sound": ["autocannon", 1.0, 1.2], "name": "20 MM"},
	"35x228": {"gap": 0.055, "ammo": 640, "slew": 1.2, "sound": ["autocannon", 4.0, 0.88], "name": "35 MM"},
	"127x99": {"gap": 0.12, "ammo": 600, "slew": 2.4, "sound": ["heavy_mg", 0.0, 1.0], "name": ".50 CAL"},
	"127x108": {"gap": 0.1, "ammo": 500, "slew": 2.4, "sound": ["heavy_mg", 0.0, 0.97], "name": "12.7 MM"},
	"145x114": {"gap": 0.1, "ammo": 500, "slew": 0.8, "sound": ["heavy_mg", 2.0, 0.85], "name": "14.5 MM"},
	"125mm": {"gap": 8.0, "ammo": 28, "slew": 0.5, "sound": ["cannon_tank", 4.0, 0.95], "name": "125 MM", "shell": true, "coax": "762x54r"},
	"120mm": {"gap": 7.0, "ammo": 42, "slew": 0.6, "sound": ["cannon_tank", 4.0, 1.0], "name": "120 MM", "shell": true, "coax": "762x51"},
	"105x617": {"gap": 6.5, "ammo": 55, "slew": 0.55, "sound": ["cannon_tank", 3.0, 1.08], "name": "105 MM", "shell": true, "coax": "762x51"},
	"115mm": {"gap": 9.0, "ammo": 40, "slew": 0.4, "sound": ["cannon_tank", 4.0, 1.02], "name": "115 MM", "shell": true, "coax": "762x54r"},
	"122mm": {"gap": 9.0, "ammo": 40, "slew": 0.35, "sound": ["howitzer", 4.0, 1.0], "name": "122 MM", "shell": true},
	"152mm": {"gap": 12.0, "ammo": 40, "slew": 0.35, "sound": ["howitzer", 5.0, 0.9], "name": "152 MM", "shell": true},
	"155mm": {"gap": 11.0, "ammo": 36, "slew": 0.35, "sound": ["howitzer", 5.0, 0.88], "name": "155 MM", "shell": true},
	"73mm": {"gap": 7.0, "ammo": 40, "slew": 0.8, "sound": ["cannon_tank", 1.0, 1.2], "name": "73 MM", "shell": true, "coax": "762x54r"},
	"105mm": {"gap": 7.0, "ammo": 40, "slew": 0.4, "sound": ["howitzer", 3.0, 1.08], "name": "105 MM", "shell": true},
}
## How far up each gun goes in his hands (rad) where VehicleView has no figure, and how far down.
const UP := {"leo2": 0.35, "t80bv": 0.24, "t64b": 0.24, "leo1": 0.35, "t62": 0.28, "m109": 0.6, "akatsiya": 0.6, "t72": 0.24, "d30": 0.6, "m102": 0.6, "tow": 0.4, "m113": 0.9, "gun_truck": 0.9, "matv": 0.9, "technical": 1.0}
const DOWN := -0.14
## The gunner's eye behind the sight of an open gun, in the gun's own frame.
## The same for a gunner inside whose sight sticks out somewhere else than over the gun: in the turret's frame, from the gun's pivot.
const SCOPES := {"leo1": Vector3(0.45, 0.70, -0.3), "gepard": Vector3(0, 0.97, -1.5), "marder": Vector3(0, 0.62, -0.55), "t64b": Vector3(-0.46, 0.42, 0.1), "bmp1": Vector3(-0.33, 0.22, 0.1), "m109": Vector3(-0.72, 0.51, 0.2), "akatsiya": Vector3(-0.66, 0.52, 0.26)}
const SIGHTS := {"zu23": Vector3(-0.33, 0.445, 0.5), "m167": Vector3(0, 0.588, 0.76)}


## A vehicle the player can get into: not a pallet, a towed gun without direct sights or the Abrams
## (that has a director of its own).
static func can_ride(v: VehicleBrain) -> bool:
	if v == null or v.destroyed or v.slung or v.marching or v is TankBrain:
		return false
	return not v.is_static() or can_gun(v)


static func can_gun(v: VehicleBrain) -> bool:
	if VehicleBrain.KINDS[v.kind].has("sam"):
		return false                     # a radar and its crew do that, there is nothing to aim
	return v.armed() and (GUNS.has(String(v.stat("gun_round"))) or bool(VehicleBrain.KINDS[v.kind].get("missile_only", false)))


## The places he can take in `v`, in the order SEAT goes through them.
static func posts(v: VehicleBrain) -> Array:
	var out := []
	if not v.is_static():
		out.append("driver")
	if can_gun(v):
		out.append("gunner")
	if not v.is_static() and rider_seats(v) > 0:
		out.append("rider")
	return out


## The first seat of the men who only ride.
static func rider_from(v: VehicleBrain) -> int:
	return 2 if v.armed() else 1


static func rider_seats(v: VehicleBrain) -> int:
	return maxi(v.seats.size() - rider_from(v), 0)


static func hatch(v: VehicleBrain) -> bool:
	return bool((SPOTS.get(v.kind, {}) as Dictionary).get("hatch", false))


static func periscope(v: VehicleBrain) -> bool:
	return bool((SPOTS.get(v.kind, {}) as Dictionary).get("periscope", false))


## The player's place is one behind an opened hatch, in the cab or under the canvas (VehicleView.open_up).
static func opened(v: VehicleBrain, post: String) -> bool:
	return post == "driver" or (post == "rider" and under_cover(v))


static func driver_eye(v: VehicleBrain) -> Vector3:
	var s: Dictionary = SPOTS.get(v.kind, {})
	if s.has("driver"):
		return s["driver"]
	return Vector3(-float(v.stat("width")) * 0.25, float(v.stat("height")) + 0.15, -float(v.stat("length")) * 0.2)


## Where men ride: [[point, yaw], ...] on the deck or the benches; empty for a cab passenger.
static func places(v: VehicleBrain) -> Array:
	var s: Dictionary = SPOTS.get(v.kind, {})
	if s.has("deck"):
		return s["deck"]
	if s.has("bench"):
		return s["bench"]
	if s.has("cab"):
		return []
	var w := float(v.stat("width")) * 0.42
	var h := float(v.stat("height"))
	return [[Vector3(w, h, 1.2), -PI * 0.5], [Vector3(-w, h, 1.2), PI * 0.5]]


## Under the canvas or in the cab: he only sees and shoots out of the side or the back.
static func under_cover(v: VehicleBrain) -> bool:
	var s: Dictionary = SPOTS.get(v.kind, {})
	return s.has("bench") or s.has("cab")


static func cab_seat(v: VehicleBrain) -> Array:
	return (SPOTS.get(v.kind, {}) as Dictionary).get("cab", [])


static func gun_of(v: VehicleBrain) -> Dictionary:
	return GUNS.get(String(v.stat("gun_round")), {})
