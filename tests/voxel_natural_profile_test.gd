extends SceneTree
const PROFILE = preload("res://scripts/world/voxel_natural_profile.gd")

class FakeBuffer extends RefCounted:
	var values := {}
	var size := Vector3i(16, 16, 16)
	func get_size() -> Vector3i:
		return size
	func fill(id: int, _channel: int) -> void:
		values.clear()
		if id != 0:
			for z in range(size.z):
				for y in range(size.y):
					for x in range(size.x):
						values[Vector3i(x,y,z)] = id
	func fill_area(id: int, lo: Vector3i, hi: Vector3i, _channel: int) -> void:
		for z in range(lo.z, hi.z):
			for y in range(lo.y, hi.y):
				for x in range(lo.x, hi.x):
					values[Vector3i(x,y,z)] = id

func _initialize() -> void:
	var profile := PROFILE.new()
	var again := PROFILE.new()
	var ok := true
	ok = ok and profile.column(0, 0).x == 0
	ok = ok and profile.material_at(0, -1, 0) == 15
	ok = ok and profile.material_at(0, -2, 0) == 4
	ok = ok and profile.material_at(0, -5, 0) == 1
	ok = ok and profile.material_at(0, 0, 0) == 0
	# Generate independently at horizontal and vertical chunk boundaries.
	for origin in [Vector3i(-16,-16,-16), Vector3i(0,-16,-16), Vector3i(0,0,-16), Vector3i(32,0,32), Vector3i(32,16,32)]:
		var buffer := FakeBuffer.new()
		profile.fill_block(buffer, origin)
		for z in range(16):
			for x in range(16):
				var info := again.column(origin.x + x, origin.z + z)
				ok = ok and info == profile.column(origin.x + x, origin.z + z)
				for y in range(16):
					var world_y: int = origin.y + y
					var expected := 0 if world_y >= info.x else info.y if world_y == info.x - 1 else info.z if world_y >= info.x - 4 else 1
					ok = ok and int(buffer.values.get(Vector3i(x,y,z), 0)) == expected
	if not ok:
		push_error("VOXEL NATURAL PROFILE TEST FAILED")
		quit(1)
		return
	print("VOXEL NATURAL PROFILE TEST PASS")
	quit(0)
