extends SceneTree
const ISLAND = preload("res://scripts/world/fractal_archipelago_data.gd")
const SNAPSHOT = preload("res://scripts/world/island_section_snapshot.gd")
const STREAM = preload("res://scripts/world/voxel_section_streamer.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var source := ISLAND.new(64013,true)
	var cell: Vector2i = source.caves.floors.keys()[0]
	var original: int = source.caves.floors[cell]
	source.caves.floors[cell] = original + 1
	var frozen := SNAPSHOT.capture_caves(source)
	var section := STORE.section_of(Vector3i(cell.x,original,cell.y))
	var stream := STREAM.new()
	root.add_child(stream)
	stream.configure(64013,"",384,false,true,{},384,frozen)
	# Mutations after setup must not alter either generator's snapshot.
	frozen.floors[cell] = original - 2
	if not stream.request(section.x,section.y,section.z):
		_fail("Could not request section"); return
	var key := STORE.section_key(section.x,section.y,section.z)
	for tick in 500:
		stream.publish_ready()
		if stream.world.voxels.generated.has(key): break
		await process_frame
	if not stream.world.voxels.generated.has(key):
		_fail("Worker timeout"); return
	for y in range(original-1,original+4):
		var point := Vector3i(cell.x,y,cell.y)
		if STORE.section_of(point) != section: continue
		if (stream.world.voxels.voxel_at(point) != STORE.AIR) != source.is_solid(point.x,point.y,point.z):
			_fail("Worker cave occupancy differs from loaded source"); return
	stream.world.voxels.remove_generated_xyz(section.x,section.y,section.z)
	stream.world.ensure_section(section)
	for y in range(original-1,original+4):
		var point := Vector3i(cell.x,y,cell.y)
		if STORE.section_of(point) != section: continue
		if (stream.world.voxels.voxel_at(point) != STORE.AIR) != source.is_solid(point.x,point.y,point.z):
			_fail("Synchronous cave occupancy differs from loaded source"); return
	var malformed := {"floors": {"bad":1}, "ceilings": {}}
	if SNAPSHOT.apply_caves(source,malformed):
		_fail("Malformed cave snapshot was accepted"); return
	print("ISLAND WORKER CAVES PASS")
	stream.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND WORKER CAVES FAIL: " + message)
	quit(1)
