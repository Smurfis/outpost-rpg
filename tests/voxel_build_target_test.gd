extends SceneTree
const TARGET = preload("res://scripts/world/voxel_build_target.gd")

func _initialize() -> void:
	var support := Vector3i(0, 3, 0)
	assert(TARGET.feet_cell(Vector3(0.5, 4.75, 0.5)) == Vector3i(0, 4, 0))
	assert(TARGET.feet_cell(Vector3(-0.5, 4.75, -0.5)) == Vector3i(-1, 4, -1))
	assert(TARGET.cardinal_neighbor(Vector3i(1, 3, 0), support))
	assert(TARGET.cardinal_neighbor(Vector3i(0, 3, -1), support))
	assert(not TARGET.cardinal_neighbor(Vector3i(1, 3, 1), support))
	assert(not TARGET.cardinal_neighbor(Vector3i(1, 4, 0), support))
	var bridge := TARGET.bridge_cell(Vector3(1.5, 8.0, 0.5), Vector3.DOWN, support, 10.0)
	assert(not bridge.is_empty() and bridge.cell == Vector3i(1, 3, 0))
	var west := TARGET.bridge_cell(Vector3(-0.5, 8.0, 0.5), Vector3.DOWN, support, 10.0)
	assert(not west.is_empty() and west.cell == Vector3i(-1, 3, 0))
	assert(TARGET.bridge_cell(Vector3(1.5, 8.0, 1.5), Vector3.DOWN, support, 10.0).is_empty())
	assert(TARGET.bridge_cell(Vector3(2.5, 8.0, 0.5), Vector3.DOWN, support, 10.0).is_empty())
	assert(TARGET.bridge_cell(Vector3(1.5, 8.0, 0.5), Vector3.DOWN, support, 2.0).is_empty())
	assert(TARGET.bridge_cell(Vector3(1.5, 8.0, 0.5), Vector3.UP, support, 10.0).is_empty())
	assert(TARGET.bridge_cell(Vector3(1.5, 8.0, 0.5), Vector3.RIGHT, support, 10.0).is_empty())
	for direction in [Vector3(1,9,0),Vector3(-1,-9,0),Vector3(0,4,1),Vector3(0,-4,-1),Vector3(1,20,1)]:
		var next:=TARGET.forward_cell(support,direction)
		assert(not next.is_empty() and TARGET.cardinal_neighbor(next.cell,support))
		assert(next.cell.y==support.y)
	assert(TARGET.forward_cell(support,Vector3.UP).is_empty())
	assert(TARGET.forward_cell(support,Vector3.ZERO).is_empty())
	# Face-based placement is exactly one cardinal step, even on negative
	# world coordinates and a lowered path. No hidden staircase or support.
	var cell := Vector3i(-8,15,-20)
	for offset: Vector3i in [Vector3i.RIGHT,Vector3i.LEFT,Vector3i.UP,Vector3i.DOWN,Vector3i.FORWARD,Vector3i.BACK]:
		var point := Vector3(cell)+Vector3.ONE*0.5+Vector3(offset)*0.5
		var face := TARGET.from_face(point,Vector3(offset))
		assert(face.cell==cell and face.adjacent==cell+offset)
		if offset.y==0: assert(face.adjacent.y==cell.y)
	var lowered := TARGET.from_face(Vector3(cell)+Vector3(0.5,0.9,0.5),Vector3.UP)
	assert(lowered.cell==cell and lowered.adjacent==cell+Vector3i.UP)
	assert(TARGET.from_face(Vector3.ZERO,Vector3.ZERO).is_empty())
	assert(TARGET.from_face(Vector3.INF,Vector3.UP).is_empty())
	print("VOXEL BUILD TARGET TEST PASS")
	quit(0)
