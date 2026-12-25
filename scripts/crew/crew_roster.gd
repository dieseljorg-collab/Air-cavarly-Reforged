class_name CrewRoster
extends RefCounted
## The player's own crew: a co-pilot (the gunner in the front seat of a gunship) and two door
## gunners. They have names and voices, fly every aircraft with the player, get better with every
## mission they come home from, and a man killed in action is gone for good: a rookie takes his
## place and his name goes on the list of the fallen. Plain data and rules, saved as JSON.

const SEATS := ["copilot", "gunner_l", "gunner_r"]
const VOICES := 5
const FEMALE_VOICES := [4]
const FALLEN_KEPT := 40
## Experience it takes for each level: a mission home is 1, a kill from the door gun KILL_XP.
const LEVELS := [[0.0, "ROOKIE"], [3.0, "REGULAR"], [8.0, "EXPERIENCED"], [16.0, "VETERAN"], [30.0, "ACE"]]
const KILL_XP := 0.1
const NAMES := "res://data/crew/names.json"

static var save_path := "user://crew.json"


class Member:
	var last := ""
	var first := ""
	var seat := ""
	var voice := 0
	var missions := 0
	var kills := 0
	var wounds := 0          # times wounded

	func xp() -> float:
		return missions + kills * KILL_XP

	## 0 = never flown .. close to 1 = seen it all. What the guns, look-out and controls use.
	func skill() -> float:
		return 1.0 - exp(-xp() / 10.0)

	func level() -> String:
		var out := ""
		for l: Array in LEVELS:
			if xp() >= float(l[0]):
				out = l[1]
		return out

	func rank() -> String:
		if seat == "copilot":
			return "WO1" if missions < 3 else ("CW2" if missions < 12 else "CW3")
		return "PFC" if missions < 2 else ("SPC" if missions < 6 else ("SGT" if missions < 14 else "SSG"))

	func title() -> String:
		return "%s %s" % [rank(), last.to_upper()]

	func to_dict() -> Dictionary:
		return {"last": last, "first": first, "seat": seat, "voice": voice, "missions": missions,
			"kills": kills, "wounds": wounds}

	static func from_dict(d: Dictionary) -> Member:
		var m := Member.new()
		m.last = String(d.get("last", ""))
		m.first = String(d.get("first", ""))
		m.seat = String(d.get("seat", ""))
		m.voice = clampi(int(d.get("voice", 0)), 0, VOICES - 1)
		m.missions = maxi(0, int(d.get("missions", 0)))
		m.kills = maxi(0, int(d.get("kills", 0)))
		m.wounds = maxi(0, int(d.get("wounds", 0)))
		return m


var members := {}                   # seat -> Member (every seat always has one)
var fallen: Array = []              # {last, first, rank, seat, missions, kills, how, date}, newest first
var _rng := RandomNumberGenerator.new()

static var _names := {}


func _init(seed_value := 0) -> void:
	if seed_value != 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	fill()


## Empty seats get a rookie.
func fill() -> void:
	for s: String in SEATS:
		if not members.has(s):
			recruit(s)


## A rookie for `seat`, with a name and a voice nobody aboard has.
func recruit(seat: String) -> Member:
	if _names.is_empty():
		_names = JSON.parse_string(FileAccess.get_file_as_string(NAMES))
	var last := []
	var voices := []
	for n: String in _names["names"]:
		last.append(n)
	for v in VOICES:
		voices.append(v)
	for o: Member in members.values():
		last.erase(o.last)
		voices.erase(o.voice)
	var fresh := last.duplicate()         # rather not the name of a man just lost
	for f: Dictionary in fallen.slice(0, 12):
		fresh.erase(f.get("last", ""))
	if not fresh.is_empty():
		last = fresh
	var m := Member.new()
	m.seat = seat
	m.last = last[_rng.randi() % last.size()]
	m.voice = voices[_rng.randi() % voices.size()]
	var firsts: Array = _names["first_f"] if m.voice in FEMALE_VOICES else _names["first"]
	m.first = firsts[_rng.randi() % firsts.size()]
	members[seat] = m
	return m


## Killed in action: off the crew for good. The seat stays empty until recruit() or fill().
func lose(seat: String, how: String) -> Dictionary:
	var m: Member = members.get(seat)
	if m == null:
		return {}
	members.erase(seat)
	var f := {"last": m.last, "first": m.first, "rank": m.rank(), "seat": seat, "missions": m.missions,
		"kills": m.kills, "how": how, "date": Time.get_date_string_from_system()}
	fallen.push_front(f)
	fallen.resize(mini(fallen.size(), FALLEN_KEPT))
	return f


func to_dict() -> Dictionary:
	var out := {"version": 1, "members": [], "fallen": fallen}
	for m: Member in members.values():
		out["members"].append(m.to_dict())
	return out


func save(path := "") -> bool:
	var f := FileAccess.open(path if path != "" else save_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	return true


static func load_or_new(path := "") -> CrewRoster:
	var r := CrewRoster.new()
	if path == "":
		path = save_path
	if not FileAccess.file_exists(path):
		return r
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return r
	r.members.clear()
	for md in d.get("members", []):
		if md is Dictionary and String(md.get("seat", "")) in SEATS and String(md.get("last", "")) != "":
			var m := Member.from_dict(md)
			r.members[m.seat] = m
	for f in d.get("fallen", []):
		if f is Dictionary:
			r.fallen.append(f)
	r.fill()
	return r
