extends SceneTree
const STREAM = preload("res://scripts/world/voxel_section_streamer.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var streamer := STREAM.new()
	root.add_child(streamer)
	streamer.configure(64013, "", 384, false, true, {}, 384)
	var samples := [Vector3i(-24,0,0), Vector3i(23,0,0), Vector3i(-25,0,0), Vector3i(24,0,0), Vector3i(0,0,-25), Vector3i(0,0,24)]
	for section: Vector3i in samples:
		var expected: bool = section.x >= -24 and section.x < 24 and section.z >= -24 and section.z < 24
		if not streamer.request(section.x,section.y,section.z):
			_fail("Could not request " + str(section)); return
		var key := STORE.section_key(section.x,section.y,section.z)
		for tick in 500:
			streamer.publish_ready()
			if streamer.world.voxels.generated.has(key): break
			await process_frame
		if not streamer.world.voxels.generated.has(key):
			_fail("Worker timeout " + str(section)); return
		var worker: Dictionary = streamer.world.voxels.generated[key]
		if worker.has("island_top_tiles") != expected:
			_fail("Wrong worker source " + str(section)); return
		var positions := [Vector3i(0,0,0), Vector3i(7,7,7), Vector3i(15,15,15)]
		var materials: Array[int] = []
		for local: Vector3i in positions:
			materials.append(streamer.world.voxels.voxel_at(section*16+local))
		streamer.world.voxels.remove_generated_xyz(section.x,section.y,section.z)
		streamer.world.ensure_section(section)
		var synchronous: Dictionary = streamer.world.voxels.generated[key]
		if synchronous.has("island_top_tiles") != expected:
			_fail("Synchronous halo chose different source " + str(section)); return
		for i in positions.size():
			if streamer.world.voxels.voxel_at(section*16+positions[i]) != materials[i]:
				_fail("Worker and synchronous occupancy disagree " + str(section)); return
	print("ISLAND MIXED SECTIONS PASS")
	streamer.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND MIXED SECTIONS FAIL: " + message)
	quit(1)
