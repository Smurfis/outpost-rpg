extends SceneTree
const PROFILE = preload("res://scripts/world/voxel_forest_profile.gd")
const PLAN = preload("res://scripts/world/voxel_structure_plan.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

class FakeBuffer extends RefCounted:
	var size := Vector3i(16,16,16)
	var values := {}
	func get_size() -> Vector3i:
		return size
	func fill(_id: int, _channel: int) -> void:
		values.clear()
	func fill_area(id: int, lo: Vector3i, hi: Vector3i, _channel: int) -> void:
		for z in range(lo.z,hi.z):
			for y in range(lo.y,hi.y):
				for x in range(lo.x,hi.x):
					values[Vector3i(x,y,z)] = id
	func set_voxel(id: int,x: int,y: int,z: int,_channel: int) -> void:
		values[Vector3i(x,y,z)] = id

func _initialize() -> void:
	var a := PROFILE.new()
	var b := PROFILE.new()
	var ok := PLAN.clip(Vector3i(-2,-2,-2),Vector3i(2,2,2),Vector3i.ZERO,Vector3i(16,16,16)) == {"lo":Vector3i.ZERO,"hi":Vector3i(2,2,2)}
	ok = ok and PLAN.clip(Vector3i(-2,-2,-2),Vector3i.ZERO,Vector3i.ZERO,Vector3i(16,16,16)).is_empty()
	var tree: Dictionary = {}
	for z in range(-6,7):
		for x in range(-6,7):
			var candidate := a.tree_descriptor(Vector2i(x,z))
			ok = ok and candidate == b.tree_descriptor(Vector2i(x,z))
			if not candidate.is_empty() and tree.is_empty():
				tree = candidate
	if tree.is_empty():
		push_error("No test tree found")
		quit(1)
		return
	var root: Vector3i = tree.root
	ok = ok and a.tree_voxel(tree,root) == CATALOG.LOG
	ok = ok and a.tree_voxel(tree,root+Vector3i.UP*int(tree.height)) == CATALOG.LEAVES
	var origin := root - Vector3i(8,4,8)
	var shift := Vector3i(4,3,4)
	var first := FakeBuffer.new()
	var second := FakeBuffer.new()
	a.fill_block(first,origin)
	b.fill_block(second,origin+shift)
	for z in range(shift.z,16):
		for y in range(shift.y,16):
			for x in range(shift.x,16):
				var p := Vector3i(x,y,z)
				ok = ok and first.values.get(p,0) == second.values.get(p-shift,0)
	ok = ok and first.values.get(root-origin,0) == CATALOG.LOG
	ok = ok and CATALOG.material_id(CATALOG.LOG) == CATALOG.WOOD
	if not ok:
		push_error("VOXEL FOREST PROFILE TEST FAILED")
		quit(1)
		return
	print("VOXEL FOREST PROFILE TEST PASS")
	quit(0)
