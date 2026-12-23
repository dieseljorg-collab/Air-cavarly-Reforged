extends SceneTree
## A tiny stand-in for the editor's debugger, so the GDScript profiler works headlessly.
## Start this first, then the game with --remote-debug pointing at it:
##   godot --headless --path . --script res://tools/profile_server.gd &
##   godot --headless --path . --remote-debug tcp://127.0.0.1:6007 --script res://tools/perf_probe.gd -- battle profile
## The probe switches the "servers" profiler on for its measuring window; when it switches it off
## the game sends the totals, and this prints the functions that took the most time.

var server := TCPServer.new()
var peer: StreamPeerTCP
var sigs := {}
var top := 40
var by := "total" if "total" in OS.get_cmdline_user_args() else "self"  # after "--": "total" sorts by inclusive time


func _initialize() -> void:
	server.listen(6007, "127.0.0.1")
	print("profile server listening on 6007")


func _process(_dt: float) -> bool:
	if peer == null:
		if server.is_connection_available():
			peer = server.take_connection()
		return false
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return true   # the game quit: done
	while peer.get_available_bytes() >= 4:
		var msg = peer.get_var()
		if typeof(msg) != TYPE_ARRAY or msg.size() < 3:
			continue
		var cmd: String = msg[0]
		var data: Array = msg[2]
		match cmd:
			"servers:function_signature":
				sigs[int(data[1])] = str(data[0])
			"servers:profile_total":
				_report(data)
			"debug_enter":
				# a script error broke into the "debugger": print it and carry on
				print("debug_enter: ", data)
				peer.put_var(["continue", msg[1], []])
			"error":
				print("game error: ", data.slice(0, 8))
	return false


func _report(d: Array) -> void:
	var frames_note := "frame %d" % int(d[0])
	var i := 6
	var nserv := int(d[i]); i += 1
	for s in nserv:
		i += 1
		var nf := int(d[i]); i += 1 + nf
	var n := int(d[i]) / 5; i += 1
	var rows := []
	for k in n:
		rows.append({"sig": sigs.get(int(d[i]), "?%d" % int(d[i])), "calls": int(d[i + 1]),
			"self": float(d[i + 2]), "total": float(d[i + 3])})
		i += 5
	rows.sort_custom(func(a, b): return a[by] > b[by])
	var all_self := 0.0
	for r in rows:
		all_self += r["self"]
	print("\n== script profile (%s), %d functions, %.1f ms self time in all" % [frames_note, rows.size(), all_self * 1000.0])
	print("  self ms   total ms    calls  function")
	for r in rows.slice(0, top):
		print("  %8.1f  %9.1f  %7d  %s" % [r["self"] * 1000.0, r["total"] * 1000.0, r["calls"], r["sig"]])
