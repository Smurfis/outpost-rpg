extends SceneTree
const PROFILER = preload("res://scripts/world/world_lab_profiler.gd")
var failed := 0

func check(ok: bool, reason: String) -> void:
	if not ok:
		failed += 1
		push_error(reason)

func _initialize() -> void:
	var profile := PROFILER.new()
	for milliseconds in range(1, 101):
		profile.frame(float(milliseconds) / 1000.0)
	var stats: Dictionary = profile.frame_stats()
	check(stats.p50 == 50.0 and stats.p95 == 95.0 and stats.worst == 100.0, "rolling frame percentiles")
	profile.chunk_built(1000)
	profile.chunk_built(3000)
	profile.origin_shifts = 2
	var text_value := profile.label(7, 3, 1048576, 2, 42)
	check(text_value.contains("chunks 7 pending 3") and text_value.contains("2.0 / 3.0 ms") and text_value.contains("terrain 1.0 MiB") and text_value.contains("shifts 2"), "developer panel reports measured inputs")
	for i in 200:
		profile.frame(0.016)
	check(profile.intervals.size() == PROFILER.WINDOW and profile.frame_stats().worst <= 16.01, "frame history remains bounded")
	print("WORLD LAB PROFILER RESULT: %d failures" % failed)
	quit(0 if failed == 0 else 1)
