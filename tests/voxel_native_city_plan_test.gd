extends SceneTree
const CITY = preload("res://scripts/world/voxel_native_city_plan.gd")
const PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

class FakeBuffer extends RefCounted:
	var values := {}
	func get_size() -> Vector3i:
		return Vector3i(16,16,16)
	func set_voxel(id:int,x:int,y:int,z:int,_channel:int) -> void:
		values[Vector3i(x,y,z)] = id

func _initialize() -> void:
	var a := CITY.new()
	var b := CITY.new()
	var profile := PROFILE.new()
	var ok := a.build(profile) and b.build(profile)
	ok = ok and a.cells==b.cells and a.approach==b.approach
	ok = ok and a.cells.size()>10000
	for id in a.cells.values():
		ok = ok and id in CATALOG.CITY_IDS and CATALOG.is_placeable(id)
	var gate := Vector3i(CITY.GATE_X,a.gate_floor,CITY.GATE_Z)
	ok = ok and a.cells.has(gate) and not a.cells.has(gate+Vector3i.UP)
	var previous := int(a.approach[CITY.ENTRY_X].x)
	for x in range(CITY.ENTRY_X+1,CITY.GATE_X):
		var height: int = a.approach[x].x
		ok = ok and absi(height-previous)<=1
		previous = height
	ok = ok and absi(previous-a.gate_floor)<=1
	var origin := Vector3i(58,-48,-6)
	var first := FakeBuffer.new()
	var second := FakeBuffer.new()
	var shift := Vector3i(5,4,3)
	a.fill_block(first,origin)
	b.fill_block(second,origin+shift)
	for z in range(shift.z,16):
		for y in range(shift.y,16):
			for x in range(shift.x,16):
				var p := Vector3i(x,y,z)
				ok = ok and first.values.get(p,-1)==second.values.get(p-shift,-1)
	if not ok:
		push_error("VOXEL NATIVE CITY PLAN TEST FAILED")
		quit(1)
		return
	print("VOXEL NATIVE CITY PLAN TEST PASS")
	quit(0)
