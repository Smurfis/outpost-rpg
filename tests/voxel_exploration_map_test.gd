extends SceneTree
const MAP = preload("res://scripts/world/voxel_exploration_map.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
class FakeQuery extends RefCounted:
	var cells := {}
	var unloaded := {}
	func sample_cell(cell: Vector3i) -> Dictionary:
		if unloaded.has(cell):
			return {"status":"unloaded"}
		var id: int=cells.get(cell,0)
		return {"status":"loaded","solid":id!=0,"id":id}

func _initialize() -> void:
	var query:=FakeQuery.new()
	for x in range(8):
		query.cells[Vector3i(x,-10,0)]=CATALOG.STONE
		query.cells[Vector3i(x,-5,0)]=CATALOG.STONE
	query.cells[Vector3i(3,-9,0)]=CATALOG.STONE
	query.unloaded[Vector3i(2,-8,0)]=true
	var map:=MAP.new(query)
	var result:=map.discover(Vector3i(0,-10,0),func(_p,_id):return true,func(_p):return true)
	var ok:=result.size()==2 and result.has(Vector3i(1,-10,0)) and not result.has(Vector3i(0,-5,0))
	query.unloaded.clear()
	result=map.discover(Vector3i(0,-10,0),func(p,_id):return p.x<2,func(_p):return true)
	ok=ok and result.size()==2 and not result.has(Vector3i(2,-10,0))
	var upper:=map.discover(Vector3i(0,-5,0),func(_p,_id):return true,func(_p):return true)
	ok=ok and upper.size()==6 and upper.has(Vector3i(5,-5,0)) and not upper.has(Vector3i(6,-5,0))
	var folder:="user://voxel_tools_lab/tests/map_%d_%d"%[Time.get_ticks_usec(),OS.get_process_id()]
	var ledger:=LEDGER.new()
	ok=ok and ledger.open(folder,true) and ledger.begin_rpg_map(result)
	var reopened:=LEDGER.new()
	ok=ok and reopened.open(folder,false) and reopened.finish()
	ok=ok and reopened.rpg_explored==result
	ok=ok and reopened.begin_rpg_map(upper) and reopened.finish()
	ok=ok and reopened.rpg_explored.has(Vector3i(0,-10,0)) and reopened.rpg_explored.has(Vector3i(0,-5,0))
	ok=ok and reopened.begin(Vector3i(0,-10,0),CATALOG.STONE,0) and reopened.finish()
	ok=ok and not reopened.rpg_explored.has(Vector3i(0,-10,0))
	var final:=LEDGER.new()
	ok=ok and final.open(folder,false) and final.rpg_explored==reopened.rpg_explored
	ok=ok and not final.begin_rpg_map({Vector3i.ZERO:999})
	if not ok:
		push_error("VOXEL EXPLORATION MAP TEST FAILED")
		quit(1)
		return
	var absolute:=ProjectSettings.globalize_path(folder)
	var dir:=DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL EXPLORATION MAP TEST PASS")
	quit(0)
