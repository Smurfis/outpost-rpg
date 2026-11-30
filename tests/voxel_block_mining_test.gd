extends SceneTree
const MINING = preload("res://scripts/world/voxel_block_mining.gd")
const CRACKS = preload("res://scripts/world/voxel_crack_mesh.gd")

func _initialize() -> void:
	var mining := MINING.new()
	var a := Vector3i(1, 2, 3)
	var b := a + Vector3i.RIGHT
	var ok := true
	ok = ok and is_equal_approx(mining.advance(a, 1, 1.0, 0.6), 0.25)
	mining.reset()
	mining.tick(3.0)
	ok = ok and is_equal_approx(mining.progress_at(a, 1), 0.25)
	ok = ok and is_equal_approx(mining.advance(b, 2, 1.0, 0.65), 0.5)
	ok = ok and is_equal_approx(mining.advance(a, 1, 1.0, 0.6), 0.5)
	ok = ok and is_equal_approx(mining.progress_at(b, 2), 0.5)
	ok = ok and is_equal_approx(mining.advance(a, 1, 2.0, 0.6), 1.0)
	mining.clear(a)
	ok = ok and mining.progress_at(a, 1) == 0.0
	ok = ok and mining.advance(b, 1, 1.0, 0.0) == 0.0
	mining.advance(a, 2, 2.0, 0.25)
	mining.reset()
	mining.tick(MINING.RETENTION_SECONDS)
	ok = ok and mining.progress_at(a, 2) == 0.0
	ok = ok and mining.advance(a, 0, 1.0, 100.0) == 0.0
	for i in range(MINING.MAX_DAMAGED + 3):
		mining.advance(Vector3i(i,0,0), 1, 1.0, 0.1)
		mining.tick(0.001)
	ok = ok and mining.damaged.size() == MINING.MAX_DAMAGED
	ok = ok and mining.progress_at(Vector3i.ZERO, 1) == 0.0
	ok = ok and MINING.stage(0.0) == 0 and MINING.stage(0.1) == 1 and MINING.stage(0.9) == 4
	for id in [1, 5, 9]:
		var previous := 0
		for stage in range(1,5):
			var mesh := CRACKS.make_mesh(id, stage)
			var count := mesh.surface_get_array_len(0)
			ok = ok and count > previous
			previous = count
	if not ok:
		push_error("VOXEL MINING TEST FAILED")
		quit(1)
		return
	print("VOXEL MINING TEST PASS")
	quit(0)
