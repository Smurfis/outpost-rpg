extends SceneTree
const FLOW = preload("res://scripts/world/voxel_water_flow.gd")

class Room extends RefCounted:
	var solid := {}
	var unknown := {}
	var low := Vector3i(-4,0,-4)
	var high := Vector3i(4,6,4)
	func space(cell: Vector3i) -> int:
		if unknown.has(cell):
			return -1
		if cell.x<low.x or cell.y<low.y or cell.z<low.z or cell.x>high.x or cell.y>high.y or cell.z>high.z or solid.has(cell):
			return 0
		return 1

func _initialize() -> void:
	var room:=Room.new()
	var flow:=FLOW.new()
	var start:=Vector3i(0,3,0)
	var ok:=flow.inject(start,8,room.space)
	room.unknown[start+Vector3i.DOWN]=true
	var stats:=flow.step(room.space)
	ok=ok and stats.moved==0 and flow.amount(start)==8
	room.unknown.clear()
	stats=flow.step(room.space)
	ok=ok and stats.moved==8 and flow.amount(start)==0 and flow.amount(start+Vector3i.DOWN)==8
	for i in range(4):
		flow.step(room.space)
	ok=ok and flow.levels.size()>1
	var blocked:=Vector3i(1,0,0)
	room.solid[blocked]=true
	# Retain any existing volume in a newly blocked cell, do not
	# create additional water or erase it on an unexpected terrain change.
	var blocked_before:=flow.amount(blocked)
	ok=ok and not flow.inject(blocked,1,room.space)
	for i in range(40):
		stats=flow.step(room.space,999)
		ok=ok and stats.visits<=FLOW.MAX_VISITS
	var sum:=0
	for cell: Vector3i in flow.levels:
		var amount:=flow.amount(cell)
		sum+=amount
		ok=ok and amount>0 and amount<=FLOW.CAPACITY
	ok=ok and sum==8 and flow.total==8 and flow.amount(blocked)==blocked_before
	# Full supported column cannot exceed either cap, including lateral flow.
	var capped:=FLOW.new()
	var open_space:=func(_cell:Vector3i)->int:return 1
	for i in range(FLOW.MAX_CELLS):
		ok=ok and capped.inject(Vector3i(i,2,0),8,open_space)
	ok=ok and not capped.inject(Vector3i(999,2,0),1,open_space)
	for i in range(20):
		capped.step(open_space)
		ok=ok and capped.levels.size()<=FLOW.MAX_CELLS
	sum=0
	for cell: Vector3i in capped.levels:
		sum+=capped.amount(cell)
	ok=ok and sum==FLOW.MAX_UNITS
	capped.clear()
	ok=ok and capped.total==0 and capped.levels.is_empty()
	if not ok:
		push_error("VOXEL WATER FLOW TEST FAILED")
		quit(1)
		return
	print("VOXEL WATER FLOW TEST PASS")
	quit(0)
