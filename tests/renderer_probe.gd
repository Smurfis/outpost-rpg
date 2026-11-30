extends SceneTree
const PROBE = preload("res://scripts/debug/renderer_probe.gd")
const GM = preload("res://scripts/debug/gm_commands.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures := 0
	var previous := OS.get_environment("OUTPOST_GM_MODE")
	var had_previous := OS.has_environment("OUTPOST_GM_MODE")
	OS.set_environment("OUTPOST_GM_MODE", "1")
	var report := GM.execute(null, ".renderer")
	if not report.begins_with(PROBE.identity()) or not report.contains("avg frame") or not report.contains("prim"):
		failures += 1
		push_error("Missing backend identity or frame diagnostics")
	if DisplayServer.get_name() == "headless" and not report.begins_with("headless (no GPU)"):
		failures += 1
		push_error("Headless probe must not claim GPU verification")
	OS.set_environment("OUTPOST_GM_MODE", "0")
	if not GM.execute(null, ".renderer").begins_with("GM mode disabled"):
		failures += 1
		push_error("Renderer command bypassed GM mode")
	if had_previous:
		OS.set_environment("OUTPOST_GM_MODE", previous)
	else:
		OS.unset_environment("OUTPOST_GM_MODE")
	print("RENDERER PROBE RESULT: %d failures" % failures)
	quit(1 if failures else 0)
