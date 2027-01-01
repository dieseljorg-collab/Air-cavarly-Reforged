class_name Captivity
extends MenuCanvas
## Wounded and reached by the enemy: they take the pilot to their command post and question him. Four parts:
##   taken: lying there, looking up at the man who has found him,
##   camp: marched past the vehicles and tents to the dugout (EnemyBase, on the real land behind the border),
##   talk: the officer's questions (Interrogation has the rules, Dugout the room),
##   after: what they know now, and what it means for the next attack.
## The battle stands still meanwhile. EvadeDirector starts it and gets `done` with what they know (Interrogation.knowledge).

signal done(knowledge: Dictionary)

const LINES := "res://data/captive/lines.json"
const VOICE := "res://audio/interrogator.ogg"
const TAKEN := 3.4
const MARCH := 9.5
const BLACK := 0.7                   # s to fade
const PAUSE := 0.45                  # s between two lines
const ANSWER := {"truth": "TELL HIM", "lie": "LIE", "silent": "SAY NOTHING"}
const TITLES := {"positions": "YOUR POSITIONS", "tank": "ANTI-TANK MISSILES", "air": "AIR DEFENCE", "fly": "FLIGHT ROUTES"}

var evade: EvadeDirector
var captor: SoldierBrain
## What the prisoner can say: {photos, marks, truth: {tank, air, fly}, lies: {...}, results: Callable(knowledge) -> Array of text}.
var facts := {}
var rules := Interrogation.new()
var stage := ""
var time := 0.0                      # s in this stage
var room: Dugout
var base: EnemyBase
var choosing := false                # his turn to answer

var _lines := {}
var _voice: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _line := ""                      # what is being said
var _line_t := 0.0
var _queue: Array = []               # [line, what the officer does, Callable afterwards]
var _you := ""                       # what the prisoner has just said
var _you_t := 0.0
var _cam: Camera3D
var _dark := 1.0
var _was_visible := true
var _said := {}
var _results: Array = []
var _rng := RandomNumberGenerator.new()
var _look_id := -1


static func possible() -> bool:
	return MapLayout.current == "germany" and ResourceLoader.exists(CaptiveFigure.PEOPLE) and ResourceLoader.exists(Dugout.ROOM)


## Called when he goes down: the phone loads the models while he still lies there.
static func make_ready() -> void:
	if possible():
		for path in Dugout.wanted() + [EnemyBase.CAMP, VOICE]:
			ResourceLoader.load_threaded_request(path)


func _ready() -> void:
	super()
	dim_background = 0.0
	_rng.randomize()
	_lines = JSON.parse_string(FileAccess.get_file_as_string(LINES))
	_voice = AudioStreamPlayer.new()
	_voice.stream = load(VOICE)
	_voice.volume_db = 2.0
	add_child(_voice)
	_ambience = AudioStreamPlayer.new()
	_ambience.volume_db = -14.0
	add_child(_ambience)
	rules.photos = facts.get("photos", false)
	_was_visible = evade.layer.visible
	evade.layer.visible = false
	get_tree().paused = true
	_taken()


func _exit_tree() -> void:
	if is_instance_valid(evade) and is_instance_valid(evade.layer):
		evade.layer.visible = _was_visible


func _process(dt: float) -> void:
	step(minf(dt, 0.1))
	super(dt)


func step(dt: float) -> void:
	time += dt
	_talk(dt)
	_you_t -= dt
	match stage:
		"taken":
			_step_taken(dt)
		"camp":
			base.step(dt, time / MARCH)
			_dark = maxf(1.0 - time / BLACK, smoothstep(MARCH - BLACK, MARCH, time))
			if time >= MARCH:
				_enter_room()
		"talk":
			_dark = clampf(1.0 - (time - 0.2) / 1.2, 0.0, 1.0)
			room.step(dt, _mouth())
			if rules.over() and _queue.is_empty() and _line == "" and not choosing:
				_after()
		"leaving":
			room.step(dt, 0.0)
			_dark = smoothstep(0.0, 1.0, time / 1.4)
			if time > 1.5:
				stage = "after"
				time = 0.0
				room.queue_free()
				room = null


# --- taken ---------------------------------------------------------------------------------------------------
func _taken() -> void:
	stage = "taken"
	time = 0.0
	_dark = 0.0
	_cam = Camera3D.new()
	_cam.fov = 66.0
	_cam.near = 0.05
	_cam.far = 3000.0
	evade.add_child(_cam)
	_cam.cull_mask &= ~DoorGunner.BODY_HIDDEN_LAYER
	var p := evade.pilot.pos
	var to := Vector3(captor.pos.x - p.x, 0, captor.pos.z - p.z) if captor else Vector3.FORWARD
	to = to.normalized() if to.length() > 0.2 else Vector3.FORWARD
	if captor:                               # he stops three steps away, his rifle on you
		captor.pos = _ground(p + to * 2.7)
		captor.facing = atan2(to.x, to.z)
		captor.moving = false
		captor.crouched = false
		captor.target = evade.pilot
		captor.state = SoldierBrain.State.ENGAGE
	var body := evade.battle.nodes.get(evade.pilot.id) as Node3D
	if body:
		body.visible = false
	for gun in evade.find_children("ViewModel", "MarineViewModel", true, false):
		(gun as Node3D).visible = false          # he has dropped his own rifle
	_cam.look_at_from_position(_ground(p) + Vector3(0, 0.60, 0), _ground(p) + to * 1.9 + Vector3(0, 1.10, 0))
	_cam.current = true
	_say("halt", "")


func _ground(p: Vector3) -> Vector3:
	p.y = evade.battle.ground_y(p)
	return p


func _step_taken(dt: float) -> void:
	if captor:
		var him := evade.battle.nodes[captor.id] as Soldier
		him.sync(dt, Transform3D.IDENTITY, false)
		him.rotate_object_local(Vector3.RIGHT, -0.30)          # bent over you, the muzzle down at you
	_cam.rotation.z = 0.10 + sin(time * 1.1) * 0.03
	_cam.position.y += sin(time * 2.0) * 0.0006
	_dark = smoothstep(TAKEN - 1.1, TAKEN, time)
	if time >= TAKEN + 0.3:
		_to_camp()


# --- the camp ------------------------------------------------------------------------------------------------
func _to_camp() -> void:
	stage = "camp"
	time = 0.0
	_dark = 1.0
	_hush()
	base = EnemyBase.new()
	base.process_mode = Node.PROCESS_MODE_ALWAYS
	evade.add_child(base)
	base.setup(evade.battle, EnemyBase.find_place(), evade.night != null and evade.night.is_dark())
	var world := evade.get_parent()
	if world.has_method("settle_map"):
		world.settle_map(base.place)
	base.cam.current = true
	_cam.queue_free()
	_cam = null
	_ambient("truck_engine_loop", -19.0)


func _ambient(key: String, db: float) -> void:
	var path := "res://audio/%s.ogg" % key
	if not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path).duplicate()
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_ambience.stream = s
	_ambience.volume_db = db
	_ambience.play()


# --- the questions -------------------------------------------------------------------------------------------
func _enter_room() -> void:
	stage = "talk"
	time = 0.0
	_dark = 1.0
	_ambient("wind_loop", -30.0)
	room = Dugout.new()
	room.marks = facts.get("marks", [])
	add_child(room)
	move_child(room, 0)
	room.show_behind_parent = true
	get_viewport().disable_3d = true         # (the land behind it need not be drawn)
	base.queue_free()
	base = null
	_queue = [["sit", "wait", Callable()], ["map", "point", Callable()]]
	if rules.photos:
		_queue.append(["photos", "lean_in", Callable()])
	_ask()


func _ask() -> void:
	_queue.append(["q_" + rules.question(), "ask", _his_turn])


func _his_turn() -> void:
	choosing = true
	if room:
		room.act("lean_in")


func answer(how: String) -> void:
	if not choosing or not ANSWER.has(how) or (how == "lie" and not rules.can_lie):
		return
	choosing = false
	var q := rules.question()
	match how:
		"truth": _you = facts["truth"][q]
		"lie": _you = facts["lies"][q]
		_: _you = facts.get("name", "Name, rank and number. Nothing else.")
	_you_t = 2.2
	var out := rules.answer(how, _rng.randf())
	var wait := [["", "wait", Callable()]]
	match out:
		"told": _queue = wait + [[_next(["truth_1", "truth_2"]), "write", Callable()]]
		"broke": _queue = [["", "lean_in", Callable()], ["broke", "write", Callable()]]
		"held": _queue = wait + [[_next(["silent_1", "silent_2"]), "back", Callable()]]
		"believed": _queue = [["", "lean_in", Callable()], [_next(["lie_ok_1", "lie_ok_2"]), "write", Callable()]]
		"caught":
			_queue = [["", "lean_in", Callable()], [_next(["lie_bad_1", "lie_bad_2"]), "slam", Callable()], ["again", "lean_in", Callable()]]
	if rules.over():
		var n := rules.told.size()
		_queue.append(["end_all" if n == 3 else ("end_some" if n > 0 else "end_none"), "dismiss", Callable()])
	else:
		_ask()


## The first of `of` that he has not said yet, then the last one.
func _next(of: Array) -> String:
	for k: String in of:
		if not _said.has(k):
			return k
	return of[-1]


func _after() -> void:
	stage = "leaving"
	time = 0.0
	_results = facts["results"].call(rules.knowledge()) if facts.has("results") else []


## Straight to the next part (the SKIP button). The questions themselves are not skipped: only the line being said.
func skip() -> void:
	match stage:
		"taken":
			time = TAKEN + 1.0
		"camp":
			time = MARCH
		"talk":
			_hush()


func _hush() -> void:
	_voice.stop()
	if _line != "":
		_line_t = 1e6


# --- the voice -----------------------------------------------------------------------------------------------
func _say(key: String, what: String) -> void:
	_line = key
	_line_t = 0.0
	_said[key] = true
	if room and what != "":
		room.act(what)
	_voice.play(float(_lines[key]["at"]))


func _talk(dt: float) -> void:
	if _line != "":
		_line_t += dt
		var l := float(_lines[_line]["len"])
		if _line_t >= l and _voice.playing:
			_voice.stop()
		if _line_t < l + PAUSE:
			return
		_line = ""
		if _queue.is_empty() or stage != "talk":
			return
		var then: Callable = _queue.pop_front()[2]
		if then.is_valid():
			then.call()
		return
	if stage != "talk" or _queue.is_empty() or time < 1.6 or _you_t > 0.0:
		return
	if _queue[0][0] == "":                     # he only looks at you
		room.act(_queue.pop_front()[1])
		_you_t = 0.5
		return
	_say(_queue[0][0], _queue[0][1])


func _mouth() -> float:
	if _line == "":
		return 0.0
	var m: Array = _lines[_line]["mouth"]
	var i := int(_line_t * 20.0)
	return float(m[i]) if i < m.size() else 0.0


# --- the screen ----------------------------------------------------------------------------------------------
func _layout() -> void:
	if stage in ["taken", "camp"] or (stage == "talk" and not choosing):
		buttons.append(["skip", "SKIP", Rect2(size.x - 190.0, 22.0, 150.0, 56.0), false])
	if stage == "talk" and choosing:
		var w := minf((size.x - 160.0) / 3.0, 430.0)
		var x := (size.x - w * 3.0 - 32.0) * 0.5
		for id: String in ANSWER:
			if id != "lie" or rules.can_lie:
				buttons.append([id, "", Rect2(x, size.y - 118.0, w, 92.0), false, true])
			x += w + 16.0
	if stage == "after":
		buttons.append(["continue", "CONTINUE", Rect2(size.x * 0.5 - 150.0, size.y - 104.0, 300.0, 70.0), true])


func _on_pressed(id: String) -> void:
	match id:
		"skip":
			skip()
		"continue":
			finish()
		_:
			answer(id)


func finish() -> void:
	if stage == "gone":
		return
	stage = "gone"
	get_viewport().disable_3d = false
	get_tree().paused = false
	done.emit(rules.knowledge())
	queue_free()


func _input(event: InputEvent) -> void:
	# a finger on the empty part of the screen turns his head
	if stage == "talk" and room:
		var d := event as InputEventScreenDrag
		if d and d.index == _look_id:
			room.turn_head(d.relative)
		var t := event as InputEventScreenTouch
		if t and t.pressed and _look_id < 0 and not buttons.any(func(b: Array) -> bool: return (b[2] as Rect2).has_point(t.position)):
			_look_id = t.index
		elif t and not t.pressed and t.index == _look_id:
			_look_id = -1
	super(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_look_id = -1


func _paint() -> void:
	if stage == "after" or stage == "gone":
		_paint_after()
		return
	var bar := size.y * 0.075
	if stage != "talk" or not choosing:
		draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
		draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	if _dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, _dark))
	if stage == "camp" and time < 4.5 and time > 0.3:
		var a := clampf(minf(time - 0.3, 4.5 - time), 0.0, 1.0)
		text_outlined(Vector2(56, size.y - bar - 62), "SOVIET COMMAND POST", 34, Color(INK, a), 6)
		text_outlined(Vector2(56, size.y - bar - 28), "East of the border, one hour later", 24, Color(DIM, a), 5)
	if stage == "talk":
		_paint_state()
	_paint_words(bar)
	if stage == "talk" and choosing:
		_paint_answers()


## What they know so far, and how much nerve he has left.
func _paint_state() -> void:
	var x := 34.0
	var y := 28.0
	var h := 166.0
	box(self, Rect2(x, y, 270, h), Color(0.05, 0.05, 0.045, 0.62), Color(1, 1, 1, 0.14), 2, 10)
	text(Vector2(x + 16, y + 28), "THEY KNOW", 19, DIM)
	var ly := y + 55.0
	for k: String in TITLES:
		var known: bool = k == "positions" or rules.told.has(k)
		var done_with: bool = k == "positions" or Interrogation.QUESTIONS.find(k) < rules.index
		var c := BAD if known else (GOOD if done_with else Color(DIM, 0.55))
		draw_circle(Vector2(x + 23, ly - 6), 5.5, c)
		text(Vector2(x + 38, ly), TITLES[k], 20, c)
		ly += 27.0
	box(self, Rect2(x, y + h + 8, 270, 42), Color(0.05, 0.05, 0.045, 0.62), Color(1, 1, 1, 0.14), 2, 10)
	text(Vector2(x + 16, y + h + 36), "NERVE", 20, DIM)
	for i in Interrogation.NERVE:
		var r := Rect2(x + 92 + i * 84, y + h + 22, 76, 14)
		draw_rect(r, AMBER if i < rules.nerve else Color(1, 1, 1, 0.12))


func _paint_words(bar: float) -> void:
	var said := ""
	var who := ""
	var col := INK
	if _you_t > 0.0 and _you != "" and stage == "talk" and _line == "":
		said = _you
		who = "YOU"
		col = Color(0.72, 0.86, 1.0)
	elif _line != "" and _line_t < float(_lines[_line]["len"]) + PAUSE:
		said = _lines[_line]["text"]
	elif choosing:
		said = _lines["q_" + rules.question()]["text"]
	if said == "":
		return
	var y := size.y - (136.0 if choosing else bar + 22.0)
	var fs := fit_size(said, 31, size.x - 240.0)
	if who != "":
		said = "%s:  %s" % [who, said]
	text_centered(size.x * 0.5, y, said, fs, col, 8)


func _paint_answers() -> void:
	for b in buttons:
		var id: String = b[0]
		if not ANSWER.has(id):
			continue
		var r: Rect2 = b[2]
		box(self, r, Color(0.10, 0.10, 0.09, 0.95 if _down == id else 0.84), Color(1, 1, 1, 0.5 if _down == id else 0.24), 2, 12)
		text(r.position + Vector2(20, 36), ANSWER[id], 27, AMBER)
		var q := rules.question()
		var sub: String = facts["truth"][q] if id == "truth" else facts["lies"][q] if id == "lie" else \
			("Costs nerve" if rules.nerve > 0 else "No nerve left: you will break")
		text(r.position + Vector2(20, 68), sub, fit_size(sub, 21, r.size.x - 36.0), DIM if id != "silent" or rules.nerve > 0 else BAD)


func _paint_after() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.027, 0.03))
	var x := size.x * 0.5 - 520.0
	text(Vector2(x, 92), "CAPTURED", 50, BAD)
	text(Vector2(x, 130), "You stay behind as a prisoner of war. A new crew takes over at the base.", 23, DIM)
	text(Vector2(x, 196), "THEY KNOW", 20, DIM)
	var y := 232.0
	for k: String in TITLES:
		var known: bool = k == "positions" or rules.told.has(k)
		text(Vector2(x, y), TITLES[k], 26, BAD if known else GOOD)
		text(Vector2(x + 290, y), ("THEY FOUND YOUR MAP" if k == "positions" else "YOU GAVE IT AWAY") if known else ("THEY BELIEVED YOUR LIE" if rules.fooled.has(k) else "YOU SAID NOTHING"), 21, DIM)
		y += 36.0
	y += 26.0
	text(Vector2(x, y), String(facts.get("results_title", "WHAT COMES OF IT")), 20, DIM)
	for r: String in _results:
		y += 36.0
		text(Vector2(x, y), r, fit_size(r, 25, 1060.0), INK)
