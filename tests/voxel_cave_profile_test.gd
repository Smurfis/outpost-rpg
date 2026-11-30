extends SceneTree
const PROFILE = preload("res://scripts/world/voxel_cave_profile.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

class FakeBuffer extends RefCounted:
	var size := Vector3i(16,16,16)
	var values := {}
	func get_size() -> Vector3i:
		return size
	func fill(_id: int, _channel: int) -> void:
		values.clear()
	func fill_area(id: int, lo: Vector3i, hi: Vector3i, _channel: int) -> void:
		for z in range(lo.z, hi.z):
			for y in range(lo.y, hi.y):
				for x in range(lo.x, hi.x):
					values[Vector3i(x,y,z)] = id
	func set_voxel(id: int, x: int, y: int, z: int, _channel: int) -> void:
		values[Vector3i(x,y,z)] = id

func _initialize() -> void:
	var first := PROFILE.new()
	var second := PROFILE.new()
	var ok := true
	var cave_count := 0
	var ore_count := 0
	# Independently generated overlapping regions exercise both the
	# horizontal and vertical boundary contract.
	var origins := [Vector3i(16,-32,0), Vector3i(24,-24,8), Vector3i(-16,-32,-16)]
	for origin in origins:
		var a := FakeBuffer.new()
		var b := FakeBuffer.new()
		first.fill_block(a, origin)
		var shifted: Vector3i = origin + Vector3i(8,8,8)
		second.fill_block(b, shifted)
		for z in range(8,16):
			for y in range(8,16):
				for x in range(8,16):
					var local := Vector3i(x,y,z)
					ok = ok and int(a.values.get(local,0)) == int(b.values.get(local - Vector3i(8,8,8),0))
		for local in a.values:
			var id: int = a.values[local]
			if id == 0:
				cave_count += 1
			elif CATALOG.is_ore(id):
				ore_count += 1
	var camp := FakeBuffer.new()
	first.fill_block(camp, Vector3i(-8,-16,-8))
	for z in range(16):
		for x in range(16):
			ok = ok and camp.values.get(Vector3i(x,15,z),0) == CATALOG.GRASS
	ok = ok and cave_count > 0 and ore_count > 0
	if not ok:
		push_error("VOXEL CAVE PROFILE TEST FAILED")
		quit(1)
		return
	print("VOXEL CAVE PROFILE TEST PASS: caves=%d ores=%d" % [cave_count,ore_count])
	quit(0)
