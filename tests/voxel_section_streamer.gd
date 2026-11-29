extends SceneTree
const STREAMER = preload("res://scripts/world/voxel_section_streamer.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var failed := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := STREAMER.new()
	root.add_child(stream)
	stream.configure(64012)
	check(stream.request(5, 0, 5, 1), "first background request accepted")
	stream.cancel_generation() # Teleport/seed-change semantics invalidate old results.
	check(stream.request(2, 0, 2, 100), "current high-priority request accepted")
	check(stream.request(3, 0, 2, 10), "neighbour request accepted")
	var deadline := Time.get_ticks_msec() + 10000
	while int(stream.counts()["published"]) < 2 and Time.get_ticks_msec() < deadline:
		stream.publish_ready(1, 4000)
		await create_timer(0.01).timeout
	check(int(stream.counts()["published"]) == 2, "two sections published within bounded budget")
	check(stream.world.voxels.generated.has(STORE.section_key(2, 0, 2)) and stream.world.voxels.generated.has(STORE.section_key(3, 0, 2)), "requested current sections published")
	check(not stream.world.voxels.generated.has(STORE.section_key(5, 0, 5)), "cancelled generation never published")
	check(int(stream.counts()["pending"]) <= STREAMER.MAX_PENDING and int(stream.counts()["ready"]) <= STREAMER.MAX_READY, "queues remain bounded")
	check(int(stream.counts()["longest_generation_usec"]) > 0 and int(stream.counts()["longest_publication_usec"]) > 0, "generation and main-thread publication measured separately")
	check(stream.world.voxels.voxel_at_xyz(32, 0, 32) == stream.world.voxel_at_xyz(32, 0, 32), "background snapshot matches synchronous geology")
	stream.resident_limit = 2
	stream.set_retained_sections([STORE.section_key(2, 0, 2)])
	check(stream.request(4, 0, 2, 5), "next section requested")
	while int(stream.counts()["published"]) < 3 and Time.get_ticks_msec() < deadline:
		stream.publish_ready(1, 4000)
		await create_timer(0.01).timeout
	check(stream.world.voxels.generated.has(STORE.section_key(2, 0, 2)) and not stream.world.voxels.generated.has(STORE.section_key(3, 0, 2)) and stream.world.voxels.generated.has(STORE.section_key(4, 0, 2)), "distant cache entry evicted while retained section stays")
	check(int(stream.counts()["resident"]) <= 2, "resident cache remains bounded")
	print("STREAM PROFILE ", stream.counts())
	stream.stop()
	stream.queue_free()
	await process_frame
	print("VOXEL STREAMER RESULT: %d failures" % failed)
	quit(0 if failed == 0 else 1)
