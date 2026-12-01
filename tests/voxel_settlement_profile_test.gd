extends SceneTree
const PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
class FakeBuffer extends RefCounted:
	var values := {}
	func get_size() -> Vector3i:
		return Vector3i(16,16,16)
	func fill(_id:int,_channel:int) -> void:
		values.clear()
	func fill_area(id:int,lo:Vector3i,hi:Vector3i,_channel:int) -> void:
		for z in range(lo.z,hi.z):
			for y in range(lo.y,hi.y):
				for x in range(lo.x,hi.x):
					values[Vector3i(x,y,z)] = id
	func set_voxel(id:int,x:int,y:int,z:int,_channel:int) -> void:
		values[Vector3i(x,y,z)] = id

func _initialize() -> void:
	var a := PROFILE.new()
	var b := PROFILE.new()
	var ok := true
	var site: Dictionary = {}
	for z in range(-3,4):
		for x in range(-3,4):
			var region := Vector2i(x,z)
			var candidate := a.site_descriptor(region)
			ok = ok and candidate == b.site_descriptor(region)
			if site.is_empty() and not candidate.is_empty():
				site = candidate
	if site.is_empty():
		push_error("No settlement fixture")
		quit(1)
		return
	var root: Vector3i = site.root
	ok = ok and a.structure_voxel(site,root+Vector3i(0,0,-3)) == CATALOG.AIR
	ok = ok and a.structure_voxel(site,root+Vector3i(3,0,0)) == CATALOG.STONE
	ok = ok and a.structure_voxel(site,root+Vector3i(0,-1,0)) == CATALOG.STONE
	ok = ok and a.structure_voxel(site,root+Vector3i(-2,8,2)) == CATALOG.AIR
	var origin := root-Vector3i(8,4,8)
	var shift := Vector3i(5,3,4)
	var first := FakeBuffer.new()
	var second := FakeBuffer.new()
	a.fill_block(first,origin)
	b.fill_block(second,origin+shift)
	for z in range(shift.z,16):
		for y in range(shift.y,16):
			for x in range(shift.x,16):
				var p := Vector3i(x,y,z)
				ok = ok and first.values.get(p,0)==second.values.get(p-shift,0)
	var props := 0
	var voxel_trees := 0
	for z in range(-8,9):
		for x in range(-8,9):
			var region := Vector2i(x,z)
			var prop := a.prop_descriptor(region)
			var tree := a.tree_descriptor(region)
			ok = ok and prop == b.prop_descriptor(region) and tree == b.tree_descriptor(region)
			ok = ok and (prop.is_empty() or tree.is_empty())
			if not prop.is_empty():
				props += 1
			if not tree.is_empty():
				voxel_trees += 1
	ok = ok and props > 0 and voxel_trees > 0
	if not ok:
		push_error("VOXEL SETTLEMENT PROFILE TEST FAILED")
		quit(1)
		return
	print("VOXEL SETTLEMENT PROFILE TEST PASS")
	quit(0)
