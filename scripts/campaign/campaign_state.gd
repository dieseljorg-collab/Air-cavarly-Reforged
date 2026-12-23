class_name CampaignState
extends RefCounted
## The dynamic campaign, as plain data and rules (no engine nodes, so a Unity port can reuse it):
## who holds each village and outpost of the map in use, how many insurgents are left in each,
## the coalition garrison in the ones that were taken, and the counterattacks the insurgents
## mount on them. Saved as JSON between sessions.
##
## Time only runs while the campaign is being flown (`tick`). The insurgents:
##   - refill a position they hold, one fighter every REFILL seconds, up to its full strength,
##     while nobody is fighting there (the director says which positions are "live");
##   - every ATTACK_EVERY seconds or so, mass at the insurgent position nearest to one of
##     the coalition's and counterattack it after a WARNING;
##   - if the attack is near the player (live), the battlefield fights it out with real soldiers;
##     otherwise it is settled on paper after ASSAULT_TIME, garrison against attackers.
## The coalition tops its garrisons up from the FOB, one soldier every REFILL_GARRISON seconds.

const SAVE_PATH := "user://campaign.json"
const VERSION := 1

const GARRISON := 4                  # soldiers who move in when a position is taken
const GARRISON_ROLES := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "medic"]
const REFILL := 150.0                # s per insurgent fighter regained at a quiet position
const REFILL_GARRISON := 240.0       # s per garrison soldier sent from the FOB
const ATTACK_FIRST := 240.0          # s after the first capture before the first counterattack
const ATTACK_EVERY := Vector2(270.0, 420.0)   # s between counterattacks (random in this range)
const WARNING := 90.0                # s between the warning on the radio and the assault
const ASSAULT_TIME := 75.0           # s an assault far from the player takes to settle
const ATTACK_SIZE := Vector2i(4, 8)  # attackers: more as the coalition holds more
const ATTACKER_ROLES := ["rifleman", "rifleman", "machine_gunner", "rpg", "rifleman", "rpg", "machine_gunner", "sniper"]

## name -> {owner: "ins" | "coa", fighters: int, full: int, garrison: int, refill: float}
var sites := {}
## The site order and centres (from MapLayout.SITES; not saved).
var order: Array[String] = []
var centres := {}                    # name -> Vector2
## The current counterattack, or {}: {target, from, fighters, eta (s to the assault),
## left (s of a paper assault), live (fought on the battlefield)}
var attack := {}
var clock := 0.0                     # campaign seconds flown
var next_attack := -1.0              # clock time of the next counterattack (-1: not planned)
var won := false
var news: Array = []                 # [clock, text], newest last, the last few
var rng := RandomNumberGenerator.new()


## Each map has its own saved campaign.
static func save_path() -> String:
	return SAVE_PATH if MapLayout.current == MapLayout.DEFAULT else "user://campaign_%s.json" % MapLayout.current


static func fresh(layout_sites: Array) -> CampaignState:
	var c := CampaignState.new()
	c.rng.randomize()
	c._layout(layout_sites)
	for s in layout_sites:
		var n: int = (s["roles"] as Array).size()
		c.sites[s["name"]] = {"owner": "ins", "fighters": n, "full": n, "garrison": 0, "refill": 0.0}
	c.add_news("%s: %s hold every town and outpost." % [MapLayout.title(), MapLayout.enemy()])
	return c


func _layout(layout_sites: Array) -> void:
	order.clear()
	for s in layout_sites:
		order.append(s["name"])
		centres[s["name"]] = s["center"]


# --- questions ------------------------------------------------------------------------------
func owner(name: String) -> String:
	return sites[name]["owner"] if sites.has(name) else "ins"


func held() -> int:
	var n := 0
	for k in sites:
		if sites[k]["owner"] == "coa":
			n += 1
	return n


func total() -> int:
	return sites.size()


func fighters(name: String) -> int:
	return int(sites[name]["fighters"])


func garrison(name: String) -> int:
	return int(sites[name]["garrison"])


func under_attack(name: String) -> bool:
	return not attack.is_empty() and attack["target"] == name


## The insurgent position the attack comes from (or "" for the hills).
func attack_source() -> String:
	return attack.get("from", "")


func add_news(text: String) -> void:
	news.append([clock, text])
	while news.size() > 8:
		news.pop_front()


# --- what happened in the game --------------------------------------------------------------
## The coalition flag went up at `name`; `garrison_n` soldiers hold it now.
func capture(name: String, garrison_n := GARRISON) -> void:
	var s: Dictionary = sites[name]
	s["owner"] = "coa"
	s["fighters"] = 0
	s["garrison"] = garrison_n
	s["refill"] = 0.0
	if under_attack(name):
		attack = {}
	add_news("%s taken: the coalition flag is up." % name)
	if next_attack < 0.0:
		next_attack = clock + ATTACK_FIRST
	if held() == total() and not won:
		won = true
		add_news("%s is secure. Every position flies the coalition flag." % MapLayout.title())


## Insurgents pulled the flag down at `name`; `survivors` of them stay there.
func lose(name: String, survivors: int) -> void:
	var s: Dictionary = sites[name]
	s["owner"] = "ins"
	s["fighters"] = clampi(survivors, 1, int(s["full"]))
	s["garrison"] = 0
	s["refill"] = 0.0
	if under_attack(name):
		attack = {}
	won = false
	add_news("%s lost: %s pulled the flag down." % [name, MapLayout.enemy()])


## A counterattack fought on the battlefield is over and the garrison held.
func repelled(name: String, garrison_left: int) -> void:
	if under_attack(name):
		attack = {}
	sites[name]["garrison"] = garrison_left
	add_news("%s held: the counterattack was beaten off." % name)


## Head counts from the battlefield for positions that are spawned there.
func set_fighters(name: String, n: int) -> void:
	sites[name]["fighters"] = clampi(n, 0, int(sites[name]["full"]))


func set_garrison(name: String, n: int) -> void:
	sites[name]["garrison"] = maxi(0, n)


# --- the clock ------------------------------------------------------------------------------
## Run the campaign for `dt` seconds. `live` (Callable name -> bool) says which positions are
## spawned on the battlefield near the player (their head counts come from there, and an
## assault on one is fought for real). Returns events: {type, site, from?, fighters?}, type in
## massing, assault (fight it on the battlefield), held, lost.
func tick(dt: float, live: Callable) -> Array:
	var out := []
	clock += dt
	for name in order:
		var s: Dictionary = sites[name]
		if live.call(name):
			s["refill"] = 0.0
			continue
		s["refill"] = float(s["refill"]) + dt
		if s["owner"] == "ins" and int(s["fighters"]) < int(s["full"]) and s["refill"] >= REFILL:
			s["refill"] = 0.0
			s["fighters"] = int(s["fighters"]) + 1
		elif s["owner"] == "coa" and int(s["garrison"]) < GARRISON and s["refill"] >= REFILL_GARRISON \
				and not under_attack(name):
			s["refill"] = 0.0
			s["garrison"] = int(s["garrison"]) + 1
		elif s["owner"] == "ins" and int(s["fighters"]) >= int(s["full"]):
			s["refill"] = 0.0
		elif s["owner"] == "coa" and int(s["garrison"]) >= GARRISON:
			s["refill"] = 0.0
	if attack.is_empty():
		if next_attack >= 0.0 and clock >= next_attack:
			var a := plan_attack()
			next_attack = clock + rng.randf_range(ATTACK_EVERY.x, ATTACK_EVERY.y)
			if not a.is_empty():
				attack = a
				var from: String = a["from"]
				add_news("Enemy massing near %s to hit %s." % [from if from != "" else str(MapLayout.INFO[MapLayout.current]["hills"]), a["target"]])
				out.append({"type": "massing", "site": a["target"], "from": from, "fighters": a["fighters"]})
		return out
	var t: String = attack["target"]
	if not sites.has(t) or sites[t]["owner"] != "coa":
		attack = {}
		return out
	if attack["eta"] > 0.0:
		attack["eta"] = float(attack["eta"]) - dt
		if attack["eta"] <= 0.0:
			attack["eta"] = 0.0
			attack["left"] = ASSAULT_TIME
			add_news("%s under attack." % t)
			if live.call(t):
				attack["live"] = true
			out.append({"type": "assault", "site": t, "from": attack["from"], "fighters": attack["fighters"]})
		return out
	if attack.get("live", false):
		return out          # the battlefield decides (lose / repelled)
	if live.call(t):
		# the player flew in while it was being fought on paper: fight the rest for real
		attack["live"] = true
		out.append({"type": "assault", "site": t, "from": attack["from"], "fighters": attack["fighters"]})
		return out
	attack["left"] = float(attack["left"]) - dt
	if attack["left"] <= 0.0:
		var r := settle(garrison(t), int(attack["fighters"]))
		if r[0]:
			repelled(t, r[1])
			out.append({"type": "held", "site": t})
		else:
			lose(t, r[1])
			out.append({"type": "lost", "site": t})
	return out


## The coalition position nearest an insurgent one that still has fighters, and that one.
func plan_attack() -> Dictionary:
	var best_d := INF
	var target := ""
	var from := ""
	for a in order:
		if sites[a]["owner"] != "coa":
			continue
		for b in order:
			if sites[b]["owner"] != "ins" or int(sites[b]["fighters"]) < 2:
				continue
			var d: float = (centres[a] as Vector2).distance_to(centres[b])
			if d < best_d:
				best_d = d
				target = a
				from = b
	if target == "":
		# nobody left to attack from: some come down from the hills at a random position
		var mine: Array[String] = []
		for a in order:
			if sites[a]["owner"] == "coa":
				mine.append(a)
		if mine.is_empty():
			return {}
		target = mine[rng.randi() % mine.size()]
	var n := clampi(ATTACK_SIZE.x + held() / 2, ATTACK_SIZE.x, ATTACK_SIZE.y)
	return {"target": target, "from": from, "fighters": n, "eta": WARNING, "left": ASSAULT_TIME, "live": false}


## A fight on paper: [garrison held, soldiers left on the winning side]. Dug-in defenders count
## for about twice their number.
func settle(defenders: int, attackers: int) -> Array:
	var d := float(defenders) * 2.0
	var p_hold := d / maxf(0.001, d + float(attackers))
	if rng.randf() < p_hold:
		var losses := rng.randi_range(0, mini(2, defenders - 1)) if defenders > 1 else 0
		return [true, maxi(1, defenders - losses)]
	return [false, maxi(1, attackers - rng.randi_range(1, 3))]


## Roles for a site's fighters (from its layout roles), or the garrison's.
static func garrison_roles(n: int) -> Array:
	var out := []
	for i in n:
		out.append(GARRISON_ROLES[i % GARRISON_ROLES.size()])
	return out


static func attacker_roles(n: int) -> Array:
	var out := []
	for i in n:
		out.append(ATTACKER_ROLES[i % ATTACKER_ROLES.size()])
	return out


# --- saving ---------------------------------------------------------------------------------
func to_dict() -> Dictionary:
	return {"version": VERSION, "sites": sites, "attack": attack, "clock": clock,
		"next_attack": next_attack, "won": won, "news": news}


## A saved campaign on the current map layout; sites added to the map since start insurgent.
static func from_dict(d: Dictionary, layout_sites: Array) -> CampaignState:
	var c := fresh(layout_sites)
	c.news.clear()
	var saved: Dictionary = d.get("sites", {})
	for k in saved:
		if c.sites.has(k):
			var s: Dictionary = c.sites[k]
			var v: Dictionary = saved[k]
			s["owner"] = "coa" if v.get("owner", "ins") == "coa" else "ins"
			s["fighters"] = clampi(int(v.get("fighters", s["full"])), 0, int(s["full"]))
			s["garrison"] = maxi(0, int(v.get("garrison", 0)))
			s["refill"] = float(v.get("refill", 0.0))
	var a: Dictionary = d.get("attack", {})
	if not a.is_empty() and c.sites.has(a.get("target", "")):
		c.attack = {"target": a["target"], "from": String(a.get("from", "")), "fighters": int(a.get("fighters", 4)),
			"eta": float(a.get("eta", WARNING)), "left": float(a.get("left", ASSAULT_TIME)), "live": false}
		if c.attack["eta"] <= 0.0:
			c.attack["eta"] = 20.0      # a live assault cut short by quitting: it comes again shortly
	c.clock = float(d.get("clock", 0.0))
	c.next_attack = float(d.get("next_attack", -1.0))
	c.won = bool(d.get("won", false))
	for n in d.get("news", []):
		if n is Array and n.size() == 2:
			c.news.append([float(n[0]), String(n[1])])
	return c


func save(path := "") -> bool:
	if path == "":
		path = save_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	return true


static func load_or_null(layout_sites: Array, path := "") -> CampaignState:
	if path == "":
		path = save_path()
	if not FileAccess.file_exists(path):
		return null
	var txt := FileAccess.get_file_as_string(path)
	var d: Variant = JSON.parse_string(txt)
	if not d is Dictionary:
		return null
	return from_dict(d, layout_sites)


static func erase_save(path := "") -> void:
	if path == "":
		path = save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
