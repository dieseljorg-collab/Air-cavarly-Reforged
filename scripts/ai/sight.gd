class_name Sight
extends RefCounted
## What a man can make out with his eyes. Nobody is told where his enemy is: he sees him, or he does not.
## Looking at a drawn picture for every soldier would be far too much for a phone, so this asks the same
## things a picture would answer, from the same data the picture is drawn from:
##
##   - colour: the man's or vehicle's own colours (`TONES`, measured from their textures) against the colour of
##     the ground picture where he stands, the trees he stands among, or the sky if he is on a crest. This is what
##     camouflage changes: green on snow is seen from half as far again as white on snow
##   - movement, standing up or down low, dug in, the flash of his own shots
##   - light (dusk, night, flares) and weather
##   - what is in the way: hills and houses (CombatMath), woods, which swallow the view metre by metre, and smoke
##
## All of it gives a distance, `reach`. Inside it he still has to notice: see `notice`.
## No scene nodes but the two it asks for light and weather, so it ports as plain code.

## Linear colours. Soldiers: the mean of their cloth; vehicles: of their paint.
const TONES := {
	"us": Color(0.078, 0.064, 0.033), "su": Color(0.160, 0.133, 0.058), "snow_suit": Color(0.45, 0.48, 0.51),
	"green": Color(0.034, 0.036, 0.021), "whitewash": Color(0.27, 0.29, 0.30), "aircraft": Color(0.045, 0.048, 0.034),
}
const WOOD := Color(0.022, 0.030, 0.014)
const WOOD_WINTER := Color(0.14, 0.15, 0.15)
const SNOW := Color(0.44, 0.48, 0.54)
## The ground's picture is drawn this much darker than it is (GermanyGround.GROUND_SHADER).
const GROUND_K := 0.62
const COLOURS := "res://data/germany/colours.bin"      # the ground picture at 36 m a pixel (a WebP, tools/germany/README.md)

## Share of his normal view a man has of something that matches its background, and of something that stands out.
const CONTRAST := Vector2(0.75, 1.15)
## No target is ever seen from further than this, times the viewer's range.
const MOST := 1.6
const AMONG_TREES := 0.8
## A target is kept in view a little further out than it is found.
const KEEP := 1.25
## Seconds to notice something right ahead: at his feet, and at the far end of his reach.
const NOTICE := Vector2(0.2, 2.0)
## How far into cover the view goes: metres after which a third is left. Winter: the broadleaf trees are bare.
const WOOD_DEPTH := 45.0
const BARE_DEPTH := 90.0
const CROWN := 18.0              # m, the height of the woods
const LINE_KEEPS := 1.0          # s a look along a line is good for, if neither end moved
const FLASH := 1.5               # s a shot shows
const SMOKE := Vector2(7.0, 16.0)        # m, radius and height of a smoke grenade's cloud

static var now := 0.0                    # the battle's clock (Battlefield)
static var weather: Weather
static var night: NightWorld
static var smokes: Array = []            # [where, from, till]
static var _colours: Image
static var _lines := {}


## A new world.
static func begin(w: Weather, n: NightWorld) -> void:
	weather = w
	night = n
	now = 0.0
	smokes.clear()
	_lines.clear()


static func add_smoke(at: Vector3, seconds: float) -> void:
	smokes = smokes.filter(func(s: Array) -> bool: return float(s[2]) > now)
	smokes.append([at, now + 2.0, now + seconds + 4.0])


static func _land() -> GermanyData:
	return (CombatMath.ground as Terrain).germany if CombatMath.ground is Terrain else null


# --- colour ------------------------------------------------------------------------------------------------
## The colour of the ground at (x, z) as it is drawn (linear).
static func ground_colour(x: float, z: float) -> Color:
	var g := _land()
	if g == null:
		return Color(0.06, 0.085, 0.02)
	var cover := g.cover_at(x, z)
	if cover == GermanyData.Cover.CONIFER or cover == GermanyData.Cover.BROAD:
		return WOOD_WINTER if Winter.on else WOOD
	if _colours == null:
		_colours = Image.new()
		if _colours.load_webp_from_buffer(FileAccess.get_file_as_bytes(COLOURS)) != OK:
			push_error("no ground colours: %s" % COLOURS)
			_colours = Image.create(1, 1, false, Image.FORMAT_RGB8)
			_colours.fill(Color(0.35, 0.41, 0.20))
	var n := _colours.get_width()
	var c := _colours.get_pixel(clampi(int((x - g.origin.x) / g.size * n), 0, n - 1),
		clampi(int((z - g.origin.y) / g.size * n), 0, n - 1)).srgb_to_linear()
	if Winter.on:
		if cover == GermanyData.Cover.BARE:
			return Color(0.30, 0.32, 0.36)          # swept roads and yards
		return SNOW.lerp(c * GROUND_K, 0.08)
	return c * GROUND_K


## How much `a` stands out against `b`, 0 (the same) .. 1.
static func contrast(a: Color, b: Color) -> float:
	var la := maxf(0.2126 * a.r + 0.7152 * a.g + 0.0722 * a.b, 0.002)
	var lb := maxf(0.2126 * b.r + 0.7152 * b.g + 0.0722 * b.b, 0.002)
	var sa := a.r + a.g + a.b + 0.006
	var sb := b.r + b.g + b.b + 0.006
	var hue := absf(a.r / sa - b.r / sb) + absf(a.g / sa - b.g / sb) + absf(a.b / sa - b.b / sb)
	return clampf(absf(log(la / lb)) / 1.5 + hue * 0.6, 0.0, 1.0)


static func tone(b: SoldierBrain) -> Color:
	if b.is_vehicle_gunner():
		return TONES["whitewash" if Winter.on else "green"]
	if b.airman == "" and Winter.on:
		return TONES["snow_suit"]
	return TONES["us" if b.team == SoldierBrain.FRIENDLY else "su"]


static func _share(c: float) -> float:
	return lerpf(CONTRAST.x, CONTRAST.y, c)


# --- a man or a vehicle ----------------------------------------------------------------------------------------
## How well `b` shows where he is now, as a share of the normal view: his colours, how he stands and moves. Kept for half a second.
static func shows(b: SoldierBrain) -> float:
	var pose := (1 if b.crouched else 0) + (2 if b.moving else 0) + (4 if b.is_vehicle_gunner() else 0)
	if now < b.look_till and pose == b.look_pose and b.pos.distance_squared_to(b.look_at) < 4.0:
		return b.look_k
	var k := _share(contrast(tone(b), ground_colour(b.pos.x, b.pos.z)))
	if b.is_vehicle_gunner():
		var v := b.vehicle
		k *= 0.75 if v.dug_in else (1.2 if absf(v.speed) > 2.0 else 1.0)
	elif not b is PilotBrain:            # (the player's own: PilotBrain.conceal)
		k *= 1.2 if b.moving else 0.75
		if b.crouched:
			k *= 0.85
	if _in_wood(b.pos):
		k *= AMONG_TREES
	b.look_pose = pose
	b.look_at = b.pos
	b.look_till = now + 0.5
	b.look_k = k
	return k


static func _in_wood(p: Vector3) -> bool:
	var g := _land()
	return g != null and g.cover_at(p.x, p.z) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD, GermanyData.Cover.SCRUB]


static func flashing(b: SoldierBrain) -> bool:
	return now - b.flash_at < FLASH


## Share of a day's view at `at`, with the weather. `by`: who looks.
static func light(at: Vector3, by: SoldierBrain = null) -> float:
	var k := 1.0
	if is_instance_valid(night) and night.is_dark() and not night.under_flare(at):
		k = float(night.t["enemy_range"])
		if by and by.team == SoldierBrain.FRIENDLY and not by.is_vehicle_gunner():
			k = maxf(k, 0.65)            # his night vision goggles
		elif by and SoldierBrain.enemy_eyes != 1.0:
			k = 1.0                      # a raid has its own rule for the dark, already in his view_range()
	if is_instance_valid(weather):
		k *= weather.enemy_range()
	return k


## From how far `by` can make out `b` (m), looking straight at him. 0: something is in the way.
static func reach(by: SoldierBrain, b: SoldierBrain) -> float:
	var k := shows(b)
	var lit := light(b.pos, by)
	if flashing(b):
		k = maxf(k, CONTRAST.y)
		lit = maxf(lit, 0.9)
	var far := by.view_range() * lit * (1.0 - b.concealment)
	var d := by.pos.distance_to(b.pos)
	if d > far * minf(k * 1.5, MOST) * KEEP:
		return far * k                   # too far off whatever lies between
	var l := line(by.id, b.id, by.pos + Vector3(0, 1.6, 0), b.pos + Vector3(0, 1.2, 0))
	if l.y > 0.5 and not b.is_vehicle_gunner():
		k = maxf(k, CONTRAST.y * (0.8 if b.crouched else 1.0))
	return far * minf(k, MOST) * l.x


## How the player's own man shows in his HUD: 0 in plain view .. 0.85 hidden.
static func hidden(b: SoldierBrain) -> float:
	if flashing(b):
		return 0.0
	return clampf(1.0 - (1.0 - b.concealment) * shows(b) * light(b.pos), 0.0, 0.85)


## How much of `by`'s noticing something at `at` gets done in `dt` seconds (1 = noticed). `far`: his reach.
static func notice(dt: float, by: SoldierBrain, at: Vector3, far: float, help := 1.0) -> float:
	var d := by.pos.distance_to(at)
	var q := clampf(d / maxf(far, 1.0), 0.0, 1.0)
	return dt / lerpf(NOTICE.x, NOTICE.y, q * q) * ahead(by, at) * help


## How well he watches that way: eyes front, out of the corner of the eye, behind his back. Once there is a fight on he
## looks about him, and a vehicle has a crew.
static func ahead(by: SoldierBrain, at: Vector3) -> float:
	if by.pos.distance_squared_to(at) < 36.0:
		return 1.0
	var off := absf(angle_difference(by.facing, atan2(-(at.x - by.pos.x), -(at.z - by.pos.z))))
	if off < 1.2:
		return 1.0
	var alert := by.target != null or by.suppression > 0.05 or by.is_vehicle_gunner() \
		or by.state in [SoldierBrain.State.ENGAGE, SoldierBrain.State.TAKE_COVER]
	return (0.6 if alert else 0.4) if off < 2.1 else (0.4 if alert else 0.12)


# --- what lies between -------------------------------------------------------------------------------------------
## x: how much gets through woods and smoke (1 clear, 0 nothing), y: 1 if the far end stands against the sky.
## Hills and houses are CombatMath's. `a_id`, `b_id`: whose line it is, to keep the answer a moment.
static func line(a_id: int, b_id: int, a: Vector3, b: Vector3) -> Vector2:
	var key := Vector2i(a_id, b_id)
	var old: Variant = _lines.get(key)
	if old != null and now < float(old[0]) and a.distance_squared_to(old[1]) < 4.0 and b.distance_squared_to(old[2]) < 4.0:
		return old[3]
	if _lines.size() > 3000:
		_lines.clear()
	var out := Vector2(through(a, b), 1.0 if against_sky(a, b) else 0.0)
	_lines[key] = [now + LINE_KEEPS * (0.8 + 0.05 * (b_id & 7)), a, b, out]
	return out


static func through(a: Vector3, b: Vector3, open := 14.0) -> float:
	var murk := 0.0
	for s: Array in smokes:
		if now > float(s[1]) and now < float(s[2]) and _in_smoke(a, b, s[0]):
			murk += 3.0
	var g := _land()
	var d := b - a
	var flat := Vector2(d.x, d.z).length()
	if g and flat > 24.0:
		var ground: Terrain = CombatMath.ground
		var n := clampi(int(flat / 20.0), 2, 24)
		var step := flat / n
		for i in n:
			var p := a + d * ((i + 0.5) / n)
			var deep := 0.0
			var high := CROWN
			match g.cover_at(p.x, p.z):
				GermanyData.Cover.CONIFER: deep = WOOD_DEPTH
				GermanyData.Cover.BROAD: deep = BARE_DEPTH if Winter.on else WOOD_DEPTH
				GermanyData.Cover.SCRUB:
					deep = WOOD_DEPTH
					high = 2.2
				GermanyData.Cover.ORCHARD:
					deep = 90.0
					high = 6.0
				GermanyData.Cover.TOWN:
					deep = 110.0
					high = 7.0
				_: continue
			# the edge of the wood he looks out of, or stands at, hides nothing
			var gone := flat * (i + 0.5) / n
			if gone < open or flat - gone < 14.0 or p.y > ground.height(p.x, p.z) + high:
				continue
			murk += step / deep
			if murk > 3.0:
				return 0.0
	return 1.0 if murk == 0.0 else (exp(-murk) if murk < 2.2 else 0.0)


static func _in_smoke(a: Vector3, b: Vector3, at: Vector3) -> bool:
	var p := Geometry3D.get_closest_point_to_segment(at + Vector3(0, minf(SMOKE.y, maxf(a.y, b.y) - at.y) * 0.5, 0), a, b)
	return Vector2(p.x - at.x, p.z - at.z).length() < SMOKE.x and p.y < at.y + SMOKE.y


## Past `b`, does the eye at `a` meet sky, or a hill or wood behind him?
static func against_sky(a: Vector3, b: Vector3) -> bool:
	return behind(a, b) == Vector3.INF


## Where the line from `a` past `b` comes to the ground (woods included), INF: the sky.
static func behind(a: Vector3, b: Vector3) -> Vector3:
	var g := _land()
	if g == null:
		return b
	var dir := (b - a).normalized()
	if dir.y > 0.35:
		return Vector3.INF
	for r: float in [25.0, 60.0, 120.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0]:
		var p := b + dir * r
		if p.y < g.far_height(p.x, p.z, 15.0) + 1.5:
			return p
	return Vector3.INF


## Hills, houses, woods and smoke together: can anything be seen from `a` at `b`?
static func clear(a: Vector3, b: Vector3, obstacles: Array[AABB]) -> bool:
	return CombatMath.has_los(a, b, obstacles) and through(a, b) > 0.0


# --- aircraft ----------------------------------------------------------------------------------------------------------
## From how far eyes at `eye` make out the aircraft `h` (m), 0 if something is in the way. Against the sky it is a
## dark spot from kilometres off, down among the trees with a wood behind it hardly more than half that.
const AIR_REACH := 2800.0

static func air_reach(eye: Vector3, h: Helicopter, obstacles: Array[AABB], open := 14.0) -> float:
	var at := h.aim_point()
	var far := AIR_REACH * (1.0 if not is_instance_valid(night) else night.enemy_range(h))
	if is_instance_valid(weather):
		far *= weather.enemy_range()
	if eye.distance_to(at) > far * 1.2 or not CombatMath.has_los(eye, at, obstacles):
		return 0.0
	var past := behind(eye, at)
	var c := 1.0 if past == Vector3.INF else contrast(TONES["aircraft"], ground_colour(past.x, past.z))
	return far * lerpf(0.55, 1.15, c) * through(eye, at, open)
