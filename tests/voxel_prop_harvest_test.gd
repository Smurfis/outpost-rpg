extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/prop_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var root := Vector3i(30,2,30)
	var ledger := LEDGER.new()
	var ok := ledger.open(folder,true)
	ok = ok and ledger.begin_prop_fell(root)
	var recovered := LEDGER.new()
	ok = ok and recovered.open(folder,false) and recovered.pending.kind == "prop_fell"
	ok = ok and recovered.finish() and recovered.harvested_props.has(root)
	ok = ok and recovered.count(CATALOG.WOOD) == LEDGER.STARTING_BLOCKS
	ok = ok and not recovered.begin_prop_fell(root)
	var key := LEDGER.tree_drop_key(1,0)
	ok = ok and recovered.ore_drops.get(key,{}).get("amount",0) == 4
	ok = ok and recovered.begin_collect(key) and recovered.finish()
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.harvested_props.has(root)
	ok = ok and final.ore_drops.is_empty() and final.count(CATALOG.WOOD) == LEDGER.STARTING_BLOCKS+4
	ok = ok and not final.begin_prop_fell(root) and not final.begin_collect(key)
	if not ok:
		push_error("VOXEL PROP HARVEST TEST FAILED: "+folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL PROP HARVEST TEST PASS")
	quit(0)
