extends SceneTree
const NAV = preload("res://scripts/world/voxel_native_city_navigation.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
class FakeQuery extends RefCounted:
	var blocks := {}
	var unloaded := {}
	func sample_cell(cell: Vector3i) -> Dictionary:
		if unloaded.has(cell):
			return {"status":"unloaded"}
		var solid: bool = blocks.has(cell) or cell.y==-1
		return {"status":"loaded","solid":solid,"full_support":solid}

func _initialize() -> void:
	var query := FakeQuery.new()
	var nav := NAV.new(query)
	var start := Vector3i(0,0,0)
	var goal := Vector3i(4,0,0)
	var ok := nav.route(start,goal).size()==4
	query.blocks[Vector3i(2,0,0)]=true
	query.blocks[Vector3i(2,1,0)]=true
	var detour := nav.route(start,goal)
	ok = ok and detour.size()>4 and not detour.has(Vector3i(2,0,0))
	query.unloaded[goal]=true
	ok = ok and nav.route(start,goal).is_empty()
	query.unloaded.clear()
	query.blocks.clear()
	query.blocks[Vector3i(1,0,0)]=true
	var raised := Vector3i(1,1,0)
	ok = ok and nav.route(start,raised)==[raised]
	query.blocks[Vector3i(0,2,0)]=true
	ok = ok and nav.route(start,raised).size()>1
	var folder := "user://voxel_tools_lab/tests/city_reward_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger := LEDGER.new()
	var id := "city:"+"native-test".sha256_text()
	ok = ok and ledger.open(folder,true) and ledger.begin_rpg_kill(id)
	var reopened := LEDGER.new()
	ok = ok and reopened.open(folder,false) and reopened.finish()
	ok = ok and reopened.rpg_defeated_city.has(id) and reopened.rpg_kills==0 and reopened.rpg_xp==12
	ok = ok and not reopened.begin_rpg_kill(id) and not reopened.begin_rpg_kill("invalid")
	if not ok:
		push_error("VOXEL NATIVE CITY NAVIGATION TEST FAILED")
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL NATIVE CITY NAVIGATION TEST PASS")
	quit(0)
