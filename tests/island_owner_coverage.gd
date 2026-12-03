extends SceneTree
const ISLAND = preload("res://scripts/world/island_archipelago.gd")
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var island := ISLAND.new()
	root.add_child(island)
	island.setup(64013,false)
	var stream := STREAM.new()
	root.add_child(stream)
	if not stream.configure(64013,"",1,"",384,false,true,{},384):
		_fail("Stream unavailable"); return
	var area := Rect2i(144,0,48,48)
	if not island.section_handoff_coverage(area,stream).is_empty():
		_fail("Missing chunks accepted"); return
	var prop: Node3D
	for dz in range(0,48,12):
		for dx in range(0,48,12):
			var key := area.position+Vector2i(dx,dz)
			var ground := MeshInstance3D.new()
			ground.name="IslandRock_%d_%d" % [key.x,key.y]
			ground.mesh=BoxMesh.new()
			island.add_child(ground)
			var shadow := MeshInstance3D.new()
			shadow.name="IslandShadow_%d_%d" % [key.x,key.y]
			shadow.mesh=ground.mesh
			island.add_child(shadow)
			var body := StaticBody3D.new()
			body.name="IslandCollision_%d_%d" % [key.x,key.y]
			var collision := CollisionShape3D.new()
			collision.shape=BoxShape3D.new()
			body.add_child(collision)
			island.add_child(body)
			prop=Node3D.new()
			prop.name="ChunkInteractables"
			island.add_child(prop)
			island._loaded[key]=[ground,shadow,body,prop]
	var coverage: Dictionary = island.section_handoff_coverage(area,stream)
	if coverage.is_empty() or coverage.members_by_chunk.size()!=16 or coverage.retire.size()!=48 or prop in coverage.retire or coverage.sections.size()<18:
		_fail("Incomplete coverage or prop included"); return
	if not island.section_handoff_coverage_current(coverage,stream):
		_fail("Unchanged coverage rejected"); return
	var key := area.position
	var original: Node = island._loaded[key][0]
	var replacement := MeshInstance3D.new()
	replacement.name="IslandRock_replacement"
	replacement.mesh=BoxMesh.new()
	island.add_child(replacement)
	island._loaded[key][0]=replacement
	if island.section_handoff_coverage_current(coverage,stream):
		_fail("Rebuilt legacy chunk did not invalidate staged coverage"); return
	island._loaded[key][0]=original
	replacement.queue_free()
	if not island.section_handoff_coverage(Rect2i(145,0,48,48),stream).is_empty():
		_fail("Misaligned coverage accepted"); return
	stream.streamer.world.island_source.planned_roads[Vector2i.ZERO]=1
	if not island.section_handoff_coverage(area,stream).is_empty():
		_fail("Stale road metadata accepted"); return
	island._loaded.clear()
	island.queue_free()
	stream.queue_free()
	await process_frame
	print("ISLAND OWNER COVERAGE PASS")
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND OWNER COVERAGE FAIL: " + message)
	quit(1)
