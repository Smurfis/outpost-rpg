extends RefCounted
## Small rolling window for the isolated World Lab. Measurements are sampled
## without sorting or querying rendering state every gameplay frame.
const WINDOW := 180
var intervals: Array[float] = []
var position := 0
var chunk_count := 0
var chunk_total_usec := 0
var chunk_max_usec := 0
var origin_shifts := 0
var teleports := 0

func frame(delta: float) -> void:
	if delta <= 0.0:
		return
	var milliseconds := delta * 1000.0
	if intervals.size() < WINDOW:
		intervals.append(milliseconds)
	else:
		intervals[position] = milliseconds
	position = (position + 1) % WINDOW

func chunk_built(usec: int) -> void:
	chunk_count += 1
	chunk_total_usec += usec
	chunk_max_usec = maxi(chunk_max_usec, usec)

func frame_stats() -> Dictionary:
	if intervals.is_empty():
		return {"p50": 0.0, "p95": 0.0, "worst": 0.0}
	var ordered: Array[float] = intervals.duplicate()
	ordered.sort()
	return {"p50": ordered[clampi(ceili(ordered.size() * 0.50) - 1, 0, ordered.size() - 1)],
		"p95": ordered[clampi(ceili(ordered.size() * 0.95) - 1, 0, ordered.size() - 1)],
		"worst": ordered.back()}

func label(active_chunks: int, pending_chunks: int, terrain_bytes: int, active_npcs: int, draw_calls: int) -> String:
	var stats := frame_stats()
	return "FPS %d | frame %.1f / %.1f / %.1f ms p50/p95/max | chunks %d pending %d | generation %.1f / %.1f ms avg/max | NPC %d | draws %d | terrain %.1f MiB | shifts %d jumps %d" % [Engine.get_frames_per_second(), float(stats["p50"]), float(stats["p95"]), float(stats["worst"]), active_chunks, pending_chunks, float(chunk_total_usec) / maxf(1.0, float(chunk_count)) / 1000.0, float(chunk_max_usec) / 1000.0, active_npcs, draw_calls, float(terrain_bytes) / 1048576.0, origin_shifts, teleports]
