extends SceneTree
## The crash page: reading Android's crash record, the log of the run before, and stepping down a part that failed.
## Run: godot --headless --path . --script res://tests/crash_report_test.gd

var _bad := 0


func _check(what: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: _bad += 1


func _num(id: int, v: int) -> PackedByteArray:
	return _var(id << 3) + _var(v)


func _var(v: int) -> PackedByteArray:
	var out := PackedByteArray()
	while v > 127:
		out.append((v & 127) | 128)
		v >>= 7
	out.append(v)
	return out


func _block(id: int, b: PackedByteArray) -> PackedByteArray:
	return _var(id << 3 | 2) + _var(b.size()) + b


func _text(id: int, s: String) -> PackedByteArray:
	return _block(id, s.to_utf8_buffer())


func _init() -> void:
	var frame := _num(1, 0x1a2b3c) + _num(2, 0x7000001a2b3c) + _text(4, "A6xCommandBuffer::Draw") + _text(6, "/vendor/lib64/hw/vulkan.adreno.so")
	var other := _num(1, 7) + _block(2, _num(1, 7) + _text(2, "audio") + _block(4, _text(4, "wrong")))
	var mine := _num(1, 4321) + _block(2, _num(1, 4321) + _text(2, "VkThread") + _block(4, frame) + _block(4, _num(1, 16) + _text(6, "/data/app/libgodot_android.so")))
	var b := _num(1, 1) + _num(5, 4300) + _num(6, 4321) + _block(10, _num(1, 11) + _text(2, "SIGSEGV") + _text(4, "SEGV_MAPERR") + _num(9, 24)) + _text(14, "null pointer") + _block(16, other) + _block(16, mine)
	var t := "\n".join(CrashReport.tombstone(b))
	print(t)
	_check("signal and address", "SIGSEGV SEGV_MAPERR at 0x18" in t)
	_check("abort message", "Message: null pointer" in t)
	_check("the right thread and its functions", "Thread: VkThread" in t and "#0 vulkan.adreno.so 1a2b3c A6xCommandBuffer::Draw" in t and "#1 libgodot_android.so 10" in t and not "wrong" in t)
	for cut in range(0, b.size(), 3): CrashReport.tombstone(b.slice(0, cut))
	_check("a cut off record does no harm", true)

	var dir := "user://crash_report_test"
	DirAccess.make_dir_recursive_absolute(dir)
	for f: Array in [["godot.log", "ERROR: now"], ["godot2026-01-01T00.00.00.log", "ERROR: old"], ["godot2026-01-02T00.00.00.log", "hello\nERROR: Vulkan device was lost.\n   at: draw (rendering_device.cpp:1)\nbye"]]:
		var o := FileAccess.open(dir.path_join(f[0]), FileAccess.WRITE)
		o.store_string(f[1])
		o.close()
	var l := "\n".join(CrashReport.log_lines(dir))
	_check("the errors of the run before", l == "ERROR: Vulkan device was lost.\n  at: draw (rendering_device.cpp:1)")

	var kept := FileAccess.get_file_as_bytes(A10Loader.FILE) if FileAccess.file_exists(A10Loader.FILE) else PackedByteArray()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(A10Loader.FILE))
	for part: String in A10Loader.PARTS:
		for level in [1, 2, 2]:
			A10Loader._cfg = null
			A10Loader.press()
			A10Loader.opening(part)
			A10Loader._cfg = null             # the game went down and starts again
			_check("%s: found, level %d" % [part, level], A10Loader.died() == part and A10Loader.plain[part] == level and A10Loader.name_of(part) in A10Loader.trail())
	A10Loader._cfg = null
	_check("told only once", A10Loader.died() == "")
	A10Loader.press()
	A10Loader._cfg = null
	_check("before the first part", A10Loader.died() == "start")
	A10Loader.press()
	A10Loader.done(true)
	A10Loader._cfg = null
	_check("no page after a good opening", A10Loader.died() == "" and A10Loader.fine)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(A10Loader.FILE))
	if not kept.is_empty():
		var o := FileAccess.open(A10Loader.FILE, FileAccess.WRITE)
		o.store_buffer(kept)
		o.close()
	print("crash report: ", "ALL OK" if _bad == 0 else "%d FAILED" % _bad)
	quit(_bad)
