extends SceneTree
const NAV = preload("res://scripts/world/voxel_native_city_navigation.gd")
const BUDGET = preload("res://scripts/debug/native_city_route_budget.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
class FakeQuery extends RefCounted:
	var blocks := {}
	var unloaded := {}
	var reads := {}
	var total_reads:=0
	func sample_cell(cell: Vector3i) -> Dictionary:
		reads[cell]=int(reads.get(cell,0))+1
		total_reads+=1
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
	query.reads.clear()
	query.total_reads=0
	var detour := nav.route(start,goal)
	ok=ok and nav.last_cache_hits>0 and nav.last_samples==query.total_reads and query.total_reads==query.reads.size()
	print("VOXEL CITY ROUTE CACHE: visits=%d reads=%d reused=%d"%[nav.last_visits,nav.last_samples,nav.last_cache_hits])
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
	var budget:=BUDGET.new()
	ok=ok and budget.request(100) and not budget.request(100) and budget.request(101)
	budget.record(1500,12,30,15)
	var metrics:=budget.take_stats()
	ok=ok and metrics.routes==2 and metrics.deferred==1 and metrics.voxel_reads==30 and metrics.cache_hits==15 and is_equal_approx(metrics.max_ms,1.5)
	ok=ok and not budget.request(101) and budget.request(102)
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
