class_name CoopMenu
extends MenuCanvas
## CO-OP from the main menu: host a game, or join one found on the same Wi-Fi / phone hotspot or
## typed in as an IP address (number pad, no system keyboard needed), or play over the internet:
## the host gets a 6-digit game code, the others type it in. Then the lobby: who is in, which
## helicopter each flies or whose gunner they are, and START for the host.

signal closed

var screen := "choose"           # choose, join, code, lobby
var ip_text := ""
var code_text := ""
var _status := ""
var picker: AircraftPicker


func _ready() -> void:
	super()
	dim_background = 0.55
	picker = AircraftPicker.new()
	picker.planes = false
	picker.visible = false
	picker.pressed.connect(func(id: String) -> void:
		if id != "close" and not id.begins_with("pick:"):
			return
		if id.begins_with("pick:"):
			GameSettings.set_aircraft(id.substr(5))
			NetSession.session().set_aircraft(id.substr(5))
		picker.visible = false)
	add_child(picker)
	NetSession.session().players_changed.connect(_on_players)
	NetSession.session().session_ended.connect(func(reason: String) -> void:
		_status = reason
		screen = "choose")


func open() -> void:
	visible = true
	_status = NetSession.session().notice
	NetSession.session().notice = ""
	screen = "lobby" if NetSession.session().active else "choose"


func close() -> void:
	NetSession.session().stop_discovery()
	visible = false
	closed.emit()


## Android back: one step back.
func go_back() -> void:
	if picker.visible:
		picker.visible = false
		return
	match screen:
		"lobby":
			NetSession.session().leave()
			screen = "choose"
		"join":
			NetSession.session().stop_discovery()
			screen = "choose"
		"code":
			screen = "choose"
		_:
			close()


func _on_players() -> void:
	if _status.begins_with("Connecting"):
		_status = ""
	if NetSession.session().active and (screen == "join" or screen == "code"):
		screen = "lobby"
		NetSession.session().stop_discovery()


func _panel() -> Rect2:
	var w := clampf(size.x * 0.7, 700.0, 1120.0)
	var h := size.y * 0.9
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


func _layout() -> void:
	var p := _panel()
	var bh := clampf(size.y * 0.085, 52.0, 66.0)
	buttons.append(["back", "BACK" if screen != "lobby" else "LEAVE", Rect2(p.end.x - 228.0, p.position.y + 24.0, 200.0, bh), false])
	match screen:
		"choose":
			# two columns: same Wi-Fi, left; over the internet, right
			var w := minf(360.0, (p.size.x - 56.0 - 40.0) * 0.5)
			var lx := p.get_center().x - 20.0 - w
			var rx := p.get_center().x + 20.0
			var y0 := p.position.y + p.size.y * 0.36
			buttons.append(["host", "HOST", Rect2(lx, y0, w, bh * 1.2), true])
			buttons.append(["join", "JOIN", Rect2(lx, y0 + bh * 1.6, w, bh * 1.2), false])
			buttons.append(["host_online", "HOST", Rect2(rx, y0, w, bh * 1.2), true])
			buttons.append(["join_online", "JOIN WITH CODE", Rect2(rx, y0 + bh * 1.6, w, bh * 1.2), false])
			var aw := 420.0
			buttons.append(["aircraft", "FLYING: " + AircraftDef.display_name_of(GameSettings.aircraft()),
				Rect2(p.get_center().x - aw * 0.5, y0 + bh * 3.4, aw, bh), false])
		"code":
			var pad := _pad_rect()
			var k := pad.size.x / 3.0
			var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "<"]
			for n in keys.size():
				if keys[n] == "":
					continue
				var r := Rect2(pad.position.x + (n % 3) * k + 4.0, pad.position.y + (n / 3) * (k * 0.62) + 4.0, k - 8.0, k * 0.62 - 8.0)
				buttons.append(["digit:" + keys[n], keys[n], r, false])
			buttons.append(["join_code", "JOIN", Rect2(pad.position.x, pad.position.y + 4 * k * 0.62 + 8.0, pad.size.x, bh), code_text.length() == 6])
		"join":
			# games found on the network, left; the number pad, right
			var lx := p.position.x + 28.0
			var y := p.position.y + 150.0
			var i := 0
			for ip in NetSession.session().found:
				var g: Dictionary = NetSession.session().found[ip]
				buttons.append(["game:" + ip, "%s  (%d/%d)%s" % [g["name"], g["players"], NetSession.MAX_PLAYERS, "  IN FLIGHT" if g["in_game"] else ""],
					Rect2(lx, y + i * (bh + 12.0), p.size.x * 0.48, bh), true])
				i += 1
				if i >= 4:
					break
			var pad := _pad_rect()
			var k := pad.size.x / 3.0
			var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "<"]
			for n in keys.size():
				var r := Rect2(pad.position.x + (n % 3) * k + 4.0, pad.position.y + (n / 3) * (k * 0.62) + 4.0, k - 8.0, k * 0.62 - 8.0)
				buttons.append(["key:" + keys[n], keys[n], r, false])
			buttons.append(["connect", "CONNECT", Rect2(pad.position.x, pad.position.y + 4 * k * 0.62 + 8.0, pad.size.x, bh), ip_text.length() >= 7])
		"lobby":
			var x := p.position.x + 28.0
			var y := p.end.y - bh - 28.0
			buttons.append(["aircraft", AircraftDef.display_name_of(GameSettings.aircraft()), Rect2(x, y, 300.0, bh), false])
			# BE THE GUNNER beside a pilot with a free seat, FLY MY OWN beside ourselves
			var net := NetSession.session()
			var ids := _in_order()
			for i in ids.size():
				var r := Rect2(p.end.x - 28.0 - 226.0, _rows_top() + i * ROW - 30.0, 222.0, 44.0)
				if ids[i] == net.my_id() and net.pilot_of(ids[i]) != 0:
					buttons.append(["crew:0", "FLY MY OWN", r, false])
				elif net.can_join_crew(net.my_id(), ids[i]):
					buttons.append(["crew:%d" % ids[i], "BE THE GUNNER", r, false])
			if NetSession.session().is_host:
				buttons.append(["start", "START", Rect2(p.end.x - 28.0 - 300.0, y, 300.0, bh), true])


const ROW := 52.0

## The first player's line in the lobby.
func _rows_top() -> float:
	var y := _panel().position.y + 186.0
	if NetSession.session().is_host:
		y += 34.0 if not NetSession.session().online else (40.0 if NetSession.session().game_code() != "" else 0.0)
	return y


## Everyone in the lobby by slot.
func _in_order() -> Array:
	var ids := NetSession.session().players.keys()
	ids.sort_custom(func(a, b) -> bool: return int(NetSession.session().players[a]["slot"]) < int(NetSession.session().players[b]["slot"]))
	return ids


func _pad_rect() -> Rect2:
	var p := _panel()
	var w := minf(p.size.x * 0.38, 400.0)
	return Rect2(p.end.x - 28.0 - w, p.position.y + 180.0, w, w * 0.62 * 4.0)


func _on_pressed(id: String) -> void:
	_status = ""
	if id.begins_with("key:"):
		var k := id.substr(4)
		if k == "<":
			ip_text = ip_text.left(maxi(ip_text.length() - 1, 0))
		elif ip_text.length() < 15:
			ip_text += k
		return
	if id.begins_with("digit:"):
		var d := id.substr(6)
		if d == "<":
			code_text = code_text.left(maxi(code_text.length() - 1, 0))
		elif code_text.length() < 6:
			code_text += d
		return
	if id.begins_with("game:"):
		_join(id.substr(5))
		return
	if id.begins_with("crew:"):
		NetSession.session().set_crew(int(id.substr(5)))
		return
	match id:
		"back":
			go_back()
		"host":
			var err := NetSession.session().host(GameSettings.aircraft())
			if err != "":
				_status = err
			else:
				screen = "lobby"
		"join":
			screen = "join"
			NetSession.session().start_discovery()
		"host_online":
			var err := NetSession.session().host(GameSettings.aircraft(), true)
			if err != "":
				_status = err
			else:
				screen = "lobby"
		"join_online":
			screen = "code"
		"join_code":
			var err := NetSession.session().join_code(code_text, GameSettings.aircraft())
			if err != "":
				_status = err
			else:
				_status = "Connecting to game %s..." % _spaced(code_text)
		"connect":
			if ip_text.is_valid_ip_address():
				_join(ip_text)
			else:
				_status = "That is not an IP address (four numbers with dots, like 192.168.1.23)"
		"aircraft":
			picker.open()
		"start":
			if NetSession.session().is_host:
				NetSession.session().start_game()


func _join(ip: String) -> void:
	var err := NetSession.session().join(ip, GameSettings.aircraft())
	if err != "":
		_status = err
	else:
		ip_text = ip
		_status = "Connecting to %s..." % ip


## "123456" -> "123 456", easier to read out.
static func _spaced(c: String) -> String:
	return c.left(3) + " " + c.substr(3) if c.length() == 6 else c


func _paint() -> void:
	var p := _panel()
	var title: String = {"choose": "CO-OP", "join": "JOIN A GAME", "code": "JOIN AN ONLINE GAME", "lobby": "CO-OP LOBBY"}[screen]
	panel(p, title)
	var x := p.position.x + 28.0
	match screen:
		"choose":
			paragraph(Vector2(x, p.position.y + 110.0), "Fly together, up to %d players against the same enemy: each in their own helicopter, or as the gunner in a friend's. The host's phone runs the battle." % NetSession.MAX_PLAYERS,
				p.size.x - 56.0, 22, DIM)
			var w := minf(360.0, (p.size.x - 56.0 - 40.0) * 0.5)
			var y0 := p.position.y + p.size.y * 0.36 - 18.0
			text(Vector2(p.get_center().x - 20.0 - w, y0), "SAME WI-FI / HOTSPOT", 22, AMBER)
			text(Vector2(p.get_center().x + 20.0, y0), "OVER THE INTERNET", 22, AMBER)
		"code":
			paragraph(Vector2(x, p.position.y + 128.0), "Type the 6-digit game code shown in the host's lobby. Works on mobile data or any Wi-Fi.",
				p.size.x * 0.48, 22, DIM)
			var pad := _pad_rect()
			box(self, Rect2(pad.position.x, pad.position.y - 62.0, pad.size.x, 52.0), Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.2))
			text(Vector2(pad.position.x + 14.0, pad.position.y - 22.0), _spaced(code_text) if code_text != "" else "game code", 34, INK if code_text != "" else DIM)
		"join":
			text(Vector2(x, p.position.y + 128.0), "GAMES ON THIS NETWORK", 22, AMBER)
			if NetSession.session().found.is_empty():
				paragraph(Vector2(x, p.position.y + 170.0), "Looking... If nothing shows up, type the IP address the host's lobby shows.",
					p.size.x * 0.48, 22, DIM)
			var pad := _pad_rect()
			box(self, Rect2(pad.position.x, pad.position.y - 62.0, pad.size.x, 52.0), Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.2))
			text(Vector2(pad.position.x + 14.0, pad.position.y - 24.0), ip_text if ip_text != "" else "host IP address", 30, INK if ip_text != "" else DIM)
		"lobby":
			var y := p.position.y + 130.0
			if NetSession.session().is_host and NetSession.session().online:
				var c := NetSession.session().game_code()
				if c == "":
					text(Vector2(x, y), "Getting a game code...", 24, DIM)
				else:
					text(Vector2(x, y + 6.0), "GAME CODE:  " + _spaced(c), 40, AMBER)
					y += 40.0
					text(Vector2(x, y), "The others tap CO-OP > JOIN WITH CODE and type this code, on any network.", 20, DIM)
			elif NetSession.session().is_host:
				var ips := NetSession.session().local_ips()
				text(Vector2(x, y), "YOUR ADDRESS: " + (", ".join(ips) if not ips.is_empty() else "no Wi-Fi network found"), 24, AMBER)
				y += 34.0
				text(Vector2(x, y), "The others tap JOIN A GAME; your game shows up, or they type this address.", 20, DIM)
			elif NetSession.session().players.is_empty():
				text(Vector2(x, y), "Connecting...", 24, DIM)
			else:
				text(Vector2(x, y), "Waiting for the host to start", 24, DIM)
			y = _rows_top()
			for id in _in_order():
				var pl: Dictionary = NetSession.session().players[id]
				var me: bool = id == NetSession.session().my_id()
				box(self, Rect2(x, y - 30.0, p.size.x - 56.0, 44.0), Color(1, 1, 1, 0.08 if not me else 0.16))
				text(Vector2(x + 12.0, y), "%s%s" % [pl["name"], "  (you)" if me else ""], 26, INK)
				if id == 1:
					text(Vector2(x + 196.0, y), "HOST", 18, DIM)
				var with := NetSession.session().pilot_of(id)
				text(Vector2(x + 262.0, y), "GUNNER FOR " + NetSession.session().name_of(with) if with != 0 else AircraftDef.display_name_of(str(pl["aircraft"])),
					24, INK if with != 0 else AMBER)
				y += ROW
	if _status != "":
		paragraph(Vector2(x, p.end.y - (110.0 if screen == "lobby" else 40.0)), _status, p.size.x - 56.0, 21, BAD if not _status.begins_with("Connecting") else DIM)
