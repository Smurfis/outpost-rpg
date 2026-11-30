extends SceneTree
const MINING = preload("res://scripts/world/voxel_block_mining.gd")

func _initialize() -> void:
	var mining = MINING.new()
	var a := Vector3i(1, 2, 3)
	var b := a + Vector3i.RIGHT
	var ok := true
	ok = ok and is_equal_approx(mining.advance(a, 1, 1.0, 1.2), 0.5)
	ok = ok and is_equal_approx(mining.advance(a, 1, 1.0, 1.2), 1.0)
	ok = ok and mining.advance(b, 1, 1.0, 0.0) == 0.0
	ok = ok and is_equal_approx(mining.advance(b, 2, 1.0, 0.65), 0.5)
	ok = ok and mining.advance(b, 1, 1.0, 0.0) == 0.0
	mining.reset()
	ok = ok and mining.advance(a, 1, 1.0, 0.0) == 0.0
	ok = ok and mining.advance(a, 0, 1.0, 100.0) == 0.0
	ok = ok and is_equal_approx(mining.advance(a, 2, 2.0, 0.65), 1.0)
	if not ok:
		push_error("VOXEL MINING TEST FAILED")
		quit(1)
		return
	print("VOXEL MINING TEST PASS")
	quit(0)
