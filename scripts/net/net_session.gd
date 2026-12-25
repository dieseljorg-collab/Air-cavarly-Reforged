class_name NetSession
extends Node
## Co-op sessions (autoload "Net"). One player hosts; up to three more join over the same Wi-Fi
## or phone hotspot (found automatically) or by typing the host's IP address, or from anywhere
## over the internet with the host's 6-digit game code (through the relay server, RelayPeer).
## Everyone flies their own helicopter in one world, or rides as the gunner in another player's
## (set_crew, CoopCrew); the host's game runs the battle (CoopWorld).
##
## This node is the only place that knows about the transport (Godot's ENet on Wi-Fi, RelayPeer
## online, through two RPCs that carry plain Arrays, see NetProto). The game only calls send()
## and listens to `message`, so another engine replaces this file and nothing else.
##
## Lobby: host() or join(), then the host calls start_game() and every player's game loads the
## valley. Someone joining a game already running goes straight in.

signal players_changed
signal message(from: int, msg: Array)
## The session is over (host left, connection lost, refused); `reason` is shown in the menu.
signal session_ended(reason: String)
signal found_changed

const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 4
const MAGIC := "AERIAL-ASSAULT-COOP"
const GAME_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
## Where each player's aircraft starts: the main pad, the two pads beside it, the apron.
const SPAWNS := [Vector3(0, 0, 0), Vector3(-62, 0, 30), Vector3(62, 0, 30), Vector3(-31, 0, 2)]
## Seconds a join waits for the host before giving up.
const JOIN_TIMEOUT := 8.0
const ONLINE_JOIN_TIMEOUT := 15.0
## The co-op relay server for internet games (relay/ in the repository, on Cloudflare Workers).
## AA_RELAY_URL in the environment overrides it (tests use a local relay).
const RELAY_URL := "wss://aerial-assault-relay.dieseljorg.workers.dev"

var active := false              # hosting or joined
var is_host := false
var online := false              # through the relay server (else Wi-Fi / IP)
var in_game := false             # the valley is loaded (host: the game has started)
var players := {}                # peer id -> {name, aircraft, slot, crew, took} (see NetProto.PLAYERS)
var found := {}                  # host IP -> {name, players, in_game, seen}
## Why the last session ended, for the menu to show once.
var notice := ""

var _peer: MultiplayerPeer
var _beacon: PacketPeerUDP
var _listen: PacketPeerUDP
var _beacon_t := 0.0
var _aircraft := ""
var _join_left := 0.0
## Load the game scene when the host starts (off in tests that drive two sessions by hand).
var change_scenes := true
## The Wi-Fi game's port (tests run several games at once).
var port := PORT


static var _instance: NetSession


## The session (the "Net" autoload). Game code uses this rather than the autoload's global name,
## so scripts also compile where autoloads are not registered yet (tests run with --script).
static func session() -> NetSession:
	if _instance == null:
		_instance = NetSession.new()     # no autoload (a bare test): never active
	return _instance


func _enter_tree() -> void:
	_instance = self


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _end(_why("Could not reach the host")))
	multiplayer.server_disconnected.connect(func() -> void: _end(_why("The host has left")))


## The relay's own words for a failure, if it gave any.
func _why(fallback: String) -> String:
	if _peer is RelayPeer and (_peer as RelayPeer).error_text != "":
		return (_peer as RelayPeer).error_text
	return fallback


func relay_url() -> String:
	var env := OS.get_environment("AA_RELAY_URL")
	return env if env != "" else RELAY_URL


## The 6-digit code others type to join this online game ("" until the relay gave one).
func game_code() -> String:
	return (_peer as RelayPeer).code if online and _peer is RelayPeer else ""


# --- starting and ending -------------------------------------------------------------------
## Open a game others can join. Returns "" or what went wrong.
## `internet`: through the relay server, others join with the game code (game_code()).
func host(aircraft: String, internet := false) -> String:
	leave()
	if internet:
		var rp := RelayPeer.new()
		if rp.open_host(relay_url()) != OK:
			return rp.error_text
		_peer = rp
	else:
		var ep := ENetMultiplayerPeer.new()
		var err := ep.create_server(port, MAX_PLAYERS - 1)
		if err != OK:
			return "Could not open port %d (error %d)" % [port, err]
		ep.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
		_peer = ep
	multiplayer.multiplayer_peer = _peer
	(multiplayer as SceneMultiplayer).server_relay = false
	active = true
	online = internet
	is_host = true
	in_game = false
	notice = ""
	_aircraft = aircraft
	players = {1: {"name": "PILOT 1", "aircraft": aircraft, "slot": 0, "crew": 0, "took": 0}}
	if not internet:
		_beacon = PacketPeerUDP.new()
		_beacon.set_broadcast_enabled(true)
		_beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	stop_discovery()
	players_changed.emit()
	return ""


## Join the game hosted at `ip`. Returns "" or what went wrong; the result of the connection
## comes later (players_changed, or session_ended).
func join(ip: String, aircraft: String) -> String:
	leave()
	var ep := ENetMultiplayerPeer.new()
	var err := ep.create_client(ip.strip_edges(), port)
	if err != OK:
		return "Could not connect to %s (error %d)" % [ip, err]
	ep.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	_peer = ep
	_joined(aircraft, false)
	return ""


## Join an internet game by the host's 6-digit code. Like join(), the result comes later.
func join_code(game_code_: String, aircraft: String) -> String:
	leave()
	var c := game_code_.replace(" ", "").strip_edges()
	if c.length() != 6 or not c.is_valid_int():
		return "A game code has 6 digits"
	var rp := RelayPeer.new()
	if rp.open_join(relay_url(), c) != OK:
		return rp.error_text
	_peer = rp
	_joined(aircraft, true)
	return ""


func _joined(aircraft: String, internet: bool) -> void:
	multiplayer.multiplayer_peer = _peer
	active = true
	online = internet
	is_host = false
	in_game = false
	notice = ""
	_aircraft = aircraft
	players = {}
	_join_left = ONLINE_JOIN_TIMEOUT if internet else JOIN_TIMEOUT


## Leave the session (the host leaving ends it for everyone).
func leave() -> void:
	if _peer:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_beacon = null
	active = false
	online = false
	is_host = false
	in_game = false
	players = {}


func _end(reason: String) -> void:
	if not active:
		return
	var was_in_game := in_game
	leave()
	notice = reason
	session_ended.emit(reason)
	players_changed.emit()
	if was_in_game and change_scenes:
		TitleScreen.start_at_menu = true
		TitleScreen.open_coop = true
		get_tree().paused = false
		get_tree().change_scene_to_file(TITLE_SCENE)


## Host: everyone into the valley.
func start_game() -> void:
	if not is_host:
		return
	# everyone flies in the host's weather (RANDOM is rolled once, here)
	Weather.forced_id = WeatherDef.pick(GameSettings.weather(), randi() % 1000000)
	Weather.forced_seed = randi() % 1000000
	NightWorld.forced_id = TimeOfDay.pick(GameSettings.time_of_day(), randi() % 1000000)
	MapLayout.forced_id = GameSettings.map()
	send(0, [NetProto.START, Weather.forced_id, Weather.forced_seed, NightWorld.forced_id, MapLayout.forced_id])
	_load_game()


func _load_game() -> void:
	in_game = true
	MissionDirector.selected = ""        # co-op flies the free-flight valley for now
	if change_scenes:
		get_tree().paused = false
		get_tree().change_scene_to_file(GAME_SCENE)


## Change our helicopter (lobby).
func set_aircraft(id: String) -> void:
	_aircraft = id
	if not active:
		return
	if is_host:
		players[1]["aircraft"] = id
		_trim_crew(1)
		_broadcast_players()
	else:
		send(1, [NetProto.AIRCRAFT, id])


# --- two in one helicopter ----------------------------------------------------------------------
## Ride as the gunner of `pilot` (a peer id), or fly our own helicopter again with 0. The host
## decides; the answer comes as players_changed.
func set_crew(pilot: int) -> void:
	if not active:
		return
	if is_host:
		_assign_crew(1, pilot)
	else:
		send(1, [NetProto.CREW, pilot])


## The pilot `id` rides with, 0 when they fly themselves.
func pilot_of(id: int) -> int:
	return int(players.get(id, {}).get("crew", 0))


## The gunners riding with pilot `id`, in the order of their slots.
func crew_of(id: int) -> Array:
	var out := players.keys().filter(func(p: int) -> bool: return pilot_of(p) == id)
	out.sort_custom(func(a: int, b: int) -> bool: return int(players[a]["slot"]) < int(players[b]["slot"]))
	return out


## The aircraft `id` sits in: their own, or their pilot's.
func aircraft_of(id: int) -> String:
	var who := pilot_of(id) if pilot_of(id) != 0 else id
	return str(players.get(who, {}).get("aircraft", AircraftDef.DEFAULT))


func name_of(id: int) -> String:
	return str(players.get(id, {}).get("name", "PILOT"))


## Whether `id` may take a gunner's seat with `pilot` now.
func can_join_crew(id: int, pilot: int) -> bool:
	return id != pilot and players.has(id) and players.has(pilot) and pilot_of(id) != pilot and pilot_of(pilot) == 0 \
		and crew_of(pilot).size() < AircraftDef.by_id(aircraft_of(pilot)).gunner_seats()


## Host. In flight only a client can change seats (their game loads again; the host's runs the
## battle), and not one with gunners aboard.
func _assign_crew(id: int, pilot: int) -> void:
	if in_game and (id == 1 or not crew_of(id).is_empty()):
		return
	if pilot == 0:
		if pilot_of(id) == 0:
			return
	elif not can_join_crew(id, pilot):
		return
	else:
		for other: int in crew_of(id):       # a gunner takes nobody along
			players[other]["crew"] = 0
	players[id]["crew"] = pilot
	players[id]["took"] = 0
	_broadcast_players()


## Host: the pilot picked another helicopter, which may have fewer seats for gunners.
func _trim_crew(pilot: int) -> void:
	for other: int in crew_of(pilot).slice(AircraftDef.by_id(aircraft_of(pilot)).gunner_seats()):
		players[other]["crew"] = 0


# --- who is who ------------------------------------------------------------------------------
func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1


func my_slot() -> int:
	return int(players.get(my_id(), {}).get("slot", 0))


func spawn_point(slot: int) -> Vector3:
	return SPAWNS[clampi(slot, 0, SPAWNS.size() - 1)]


## This device's addresses on the local network, for the host to read out to the others.
func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or _is_172_private(a):
			out.append(a)
	return out


static func _is_172_private(a: String) -> bool:
	if not a.begins_with("172."):
		return false
	var second := a.get_slice(".", 1).to_int()
	return second >= 16 and second <= 31


# --- sending -----------------------------------------------------------------------------------
## Send `msg` (an Array, see NetProto) to peer `to` (1 = the host), or to everyone else with 0.
## Unreliable messages may be dropped or arrive late; use them for state sent again and again.
func send(to: int, msg: Array, reliable := true) -> void:
	if not active or _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if reliable:
		if to == 0:
			_r.rpc(msg)
		else:
			_r.rpc_id(to, msg)
	else:
		if to == 0:
			_u.rpc(msg)
		else:
			_u.rpc_id(to, msg)


## Everyone but `except` (host only: clients talk to the host alone).
func send_all_but(except: int, msg: Array, reliable := true) -> void:
	for id in players:
		if id != except and id != my_id():
			send(id, msg, reliable)


@rpc("any_peer", "call_remote", "reliable", 0)
func _r(msg: Array) -> void:
	_receive(multiplayer.get_remote_sender_id(), msg)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _u(msg: Array) -> void:
	_receive(multiplayer.get_remote_sender_id(), msg)


func _receive(from: int, msg: Variant) -> void:
	if not NetProto.valid(msg):
		return
	var m: Array = msg
	# clients only listen to the host
	if not is_host and from != 1:
		return
	match String(m[0]):
		NetProto.HELLO:
			if is_host:
				_on_hello(from, m)
		NetProto.REJECT:
			_end(str(m[1]) if m.size() > 1 else "The host refused")
		NetProto.PLAYERS:
			if not is_host and m.size() > 1 and m[1] is Dictionary:
				players = m[1]
				players_changed.emit()
		NetProto.START:
			if not is_host and not in_game:
				# [START, weather id, weather seed]: the host's weather
				Weather.forced_id = str(m[1]) if m.size() > 2 else ""
				Weather.forced_seed = int(m[2]) if m.size() > 2 else 0
				# [.., time of day] (an older host sends none: day)
				NightWorld.forced_id = str(m[3]) if m.size() > 3 else "day"
				MapLayout.forced_id = str(m[4]) if m.size() > 4 else MapLayout.DEFAULT
				_load_game()
		NetProto.AIRCRAFT:
			if is_host and players.has(from) and m.size() > 1 and AircraftDef.ORDER.has(str(m[1])):
				players[from]["aircraft"] = str(m[1])
				_trim_crew(from)
				_broadcast_players()
		NetProto.CREW:
			if is_host and players.has(from) and m.size() > 1:
				_assign_crew(from, int(m[1]))
		_:
			if is_host and not players.has(from):
				return               # not through the lobby yet
			message.emit(from, m)


# --- lobby -------------------------------------------------------------------------------------
func _on_connected() -> void:
	send(1, [NetProto.HELLO, NetProto.VERSION, _aircraft, ""])


func _on_peer_connected(_id: int) -> void:
	pass                             # wait for their HELLO


func _on_hello(from: int, m: Array) -> void:
	if m.size() < 3 or int(m[1]) != NetProto.VERSION:
		_refuse(from, "Different game version: update both phones to the same build")
		return
	if players.size() >= MAX_PLAYERS:
		_refuse(from, "The game is full (%d pilots)" % MAX_PLAYERS)
		return
	var used := {}
	for p in players.values():
		used[int(p["slot"])] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	var ac := str(m[2]) if AircraftDef.ORDER.has(str(m[2])) else AircraftDef.DEFAULT
	players[from] = {"name": "PILOT %d" % (slot + 1), "aircraft": ac, "slot": slot, "crew": 0, "took": 0}
	_broadcast_players()
	if in_game:
		send(from, [NetProto.START, Weather.forced_id, Weather.forced_seed, NightWorld.forced_id, MapLayout.forced_id])     # late join: straight into the valley


func _refuse(id: int, reason: String) -> void:
	send(id, [NetProto.REJECT, reason])
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if _peer and is_host:
			_peer.disconnect_peer(id))


func _on_peer_disconnected(id: int) -> void:
	if is_host and players.has(id):
		var aboard := crew_of(id)
		if in_game and not aboard.is_empty():
			# their gunner takes the controls, and the other gunner now rides with that one
			var heir: int = aboard[0]
			players[heir].merge({"crew": 0, "took": id, "aircraft": players[id]["aircraft"]}, true)
			for other: int in aboard.slice(1):
				players[other]["crew"] = heir
		else:
			for other: int in aboard:
				players[other]["crew"] = 0
		players.erase(id)
		_broadcast_players()


func _broadcast_players() -> void:
	send(0, [NetProto.PLAYERS, players])
	players_changed.emit()


# --- finding games on the local network ----------------------------------------------------------
## Listen for hosts announcing themselves on the Wi-Fi (the join screen).
func start_discovery() -> void:
	if _listen:
		return
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISCOVERY_PORT) != OK:
		_listen = null
	found.clear()


func stop_discovery() -> void:
	if _listen:
		_listen.close()
		_listen = null


func _process(dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if active and not is_host and players.is_empty():
		_join_left -= dt
		if _join_left <= 0.0:
			_end(_why("No answer from the host: check the code and the internet connection") if online
				else "No answer from that address: is the host's game open, on the same Wi-Fi?")
	# online host: the relay connection itself dropped (clients hear it as server_disconnected)
	if active and is_host and online and _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_end(_why("Lost the connection to the co-op server"))
	# host: say we are here, once a second
	if is_host and _beacon:
		_beacon_t -= dt
		if _beacon_t <= 0.0:
			_beacon_t = 1.0
			var info := {"magic": MAGIC, "v": NetProto.VERSION, "name": "%s's game" % players[1]["name"],
				"players": players.size(), "in_game": in_game}
			_beacon.put_packet(JSON.stringify(info).to_utf8_buffer())
	if _listen:
		var changed := false
		while _listen.get_available_packet_count() > 0:
			var pkt := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			var d: Variant = JSON.parse_string(pkt.get_string_from_utf8())
			if d is Dictionary and d.get("magic", "") == MAGIC and int(d.get("v", -1)) == NetProto.VERSION and ip != "":
				changed = changed or not found.has(ip)
				found[ip] = {"name": str(d.get("name", ip)), "players": int(d.get("players", 1)),
					"in_game": bool(d.get("in_game", false)), "seen": now}
		for ip in found.keys():
			if now - float(found[ip]["seen"]) > 4.0:
				found.erase(ip)
				changed = true
		if changed:
			found_changed.emit()
