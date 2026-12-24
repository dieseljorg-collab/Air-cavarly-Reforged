class_name CrashReport
extends RefCounted
## What the phone knows about the last time the game went down: Android keeps the reason an app ended
## and, for a crash in native code (the engine or the graphics driver), the list of functions it was in.
## Android 11 and newer; anything missing is simply left out. Also the last errors in the game's own log.

const REASONS := {1: "the game quit by itself", 2: "killed by the system", 3: "out of memory", 4: "crash in Java code", 5: "crash in native code",
	6: "not responding", 7: "failed to start", 8: "a permission changed", 9: "used too much power or memory", 10: "closed by the player", 11: "stopped by the player",
	12: "something it needs ended", 13: "closed by the system"}
const FRAMES := 14
const TRACE_MAX := 4000000


static func text() -> String:
	var out: Array[String] = ["%s, Android %s, %s" % [OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name()]]
	out.append_array(_exit_lines())
	out.append_array(log_lines())
	return "\n".join(out)


## The newest record Android has of the game ending.
static func _exit_lines() -> Array[String]:
	var out: Array[String] = []
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return out
	var ctx: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if ctx == null: return out
	var am: Variant = ctx.getSystemService("activity")
	if am == null or _threw(): return out
	var list: Variant = am.getHistoricalProcessExitReasons(ctx.getPackageName(), 0, 1)
	if list == null or _threw(): return out + (["Android gave no exit record"] as Array[String])
	if int(list.size()) < 1 or _threw(): return out + (["Android has no exit record"] as Array[String])
	var info: Variant = list.get(0)
	if info == null or _threw(): return out + (["The exit record can't be read"] as Array[String])
	var why := int(info.getReason())
	out.append("Ended: %s (reason %d, status %d), memory %d MB" % [REASONS.get(why, "unknown"), why, int(info.getStatus()), int(info.getRss()) / 1024])
	var told: Variant = info.getDescription()
	if told is String and told != "": out.append(str(told).left(160))
	_threw()
	if why == 5:
		var stream: Variant = info.getTraceInputStream()
		if stream != null and not _threw():
			var raw: Variant = stream.readAllBytes()
			if not _threw() and raw != null:
				var bytes := PackedByteArray(raw)
				if bytes.size() < TRACE_MAX: out.append_array(tombstone(bytes))
			stream.close()
	_threw()
	return out


## True when the last Java call failed; forgets the failure.
static func _threw() -> bool:
	return JavaClassWrapper.get_exception() != null


## The errors at the end of the log of the run before this one.
static func log_lines(dir := "user://logs") -> Array[String]:
	var newest := ""
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		if f.ends_with(".log") and f != "godot.log" and f > newest: newest = f        # the date is in the name
	var out: Array[String] = []
	if newest == "": return out
	var lines := FileAccess.get_file_as_string(dir.path_join(newest)).split("\n", false)
	for k in lines.size():
		if "ERROR" in lines[k] or "CrashHandler" in lines[k]:
			out.append(lines[k].strip_edges().left(150))
			if k + 1 < lines.size() and lines[k + 1].strip_edges().begins_with("at:"): out.append("  " + lines[k + 1].strip_edges().left(120))
	return out.slice(-6)


# --- Android's crash record (tombstone.proto in the Android source) ------------------------------------------------
## The signal, the abort message and the functions of the thread that crashed.
static func tombstone(b: PackedByteArray) -> Array[String]:
	var top := fields(b, 0, b.size())
	var out: Array[String] = []
	var tid := int(_first(top, 6, 0))
	var sig: Variant = _first(top, 10, null)
	if sig is Vector2i:
		var s := fields(b, sig.x, sig.y)
		out.append("Signal %s %s at 0x%x" % [_str(b, _first(s, 2, null)), _str(b, _first(s, 4, null)), int(_first(s, 9, 0))])
	var said := _str(b, _first(top, 14, null))
	if said != "": out.append("Message: " + said.left(200))
	for c: Variant in top.get(15, []):
		if c is Vector2i: out.append("Cause: " + _str(b, _first(fields(b, c.x, c.y), 1, null)).left(120))
	for t: Variant in top.get(16, []):
		if not t is Vector2i: continue
		var pair := fields(b, t.x, t.y)
		var th: Variant = _first(pair, 2, null)
		if int(_first(pair, 1, -1)) != tid or not th is Vector2i: continue
		var thread := fields(b, th.x, th.y)
		out.append("Thread: " + _str(b, _first(thread, 2, null)))
		var n := 0
		for f: Variant in thread.get(4, []):
			if n >= FRAMES or not f is Vector2i: break
			var fr := fields(b, f.x, f.y)
			out.append("#%d %s %x %s" % [n, _str(b, _first(fr, 6, null)).get_file(), int(_first(fr, 1, 0)), _str(b, _first(fr, 4, null)).left(70)])
			n += 1
	return out


## Protobuf: field number -> its values; numbers as int, everything with a length as Vector2i(from, to).
static func fields(b: PackedByteArray, from: int, to: int) -> Dictionary:
	var out := {}
	var p := from
	while p < to:
		var key := _varint(b, p, to)
		p = key[1]
		var v: Variant
		match key[0] & 7:
			0:
				var n := _varint(b, p, to)
				v = n[0]
				p = n[1]
			1:
				if p + 8 > to: break
				v = b.decode_s64(p)
				p += 8
			2:
				var n := _varint(b, p, to)
				if n[0] < 0 or n[1] + n[0] > to: break
				v = Vector2i(n[1], n[1] + n[0])
				p = v.y
			5:
				if p + 4 > to: break
				v = b.decode_u32(p)
				p += 4
			_:
				break
		if v == null: break
		var id := key[0] >> 3
		if not out.has(id): out[id] = []
		out[id].append(v)
	return out


static func _varint(b: PackedByteArray, p: int, to: int) -> PackedInt64Array:
	var v := 0
	var shift := 0
	while p < to:
		var x := b[p]
		p += 1
		v |= (x & 127) << shift
		shift += 7
		if x < 128 or shift > 63: break
	return PackedInt64Array([v, p])


static func _first(f: Dictionary, id: int, none: Variant) -> Variant:
	return f[id][0] if f.has(id) else none


static func _str(b: PackedByteArray, r: Variant) -> String:
	return b.slice(r.x, r.y).get_string_from_utf8() if r is Vector2i else ""
