extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/ore_%d_%d" % [Time.get_ticks_usec(), OS.get_process_id()]
	var ledger := LEDGER.new()
	var cell := Vector3i(30,-9,8)
	var id := CATALOG.IRON_ORE
	var ok := ledger.open(folder, true)
	ok = ok and ledger.count(id) == 0 and ledger.begin(cell, id, 0)
	ok = ok and ledger.pending.kind == "ore_drop" and ledger.ore_drops.is_empty()
	var restarted := LEDGER.new()
	ok = ok and restarted.open(folder, false)
	ok = ok and restarted.recovery_action(id) == "apply" and restarted.recovery_action(0) == "finish"
	ok = ok and restarted.finish() and restarted.count(id) == 0 and restarted.ore_drops.has(1)
	var after := LEDGER.new()
	ok = ok and after.open(folder, false) and after.ore_drops.has(1)
	ok = ok and after.begin_collect(1) and after.count(id) == 0
	var recovery := LEDGER.new()
	ok = ok and recovery.open(folder, false) and recovery.pending.kind == "collect"
	ok = ok and recovery.finish() and recovery.count(id) == 1 and recovery.ore_drops.is_empty()
	ok = ok and not recovery.begin_collect(1) and not recovery.begin(cell, 0, id)
	var final := LEDGER.new()
	ok = ok and final.open(folder, false) and final.count(id) == 1 and final.ore_drops.is_empty()
	if not ok:
		push_error("VOXEL ORE DROP TEST FAILED: " + folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL ORE DROP TEST PASS")
	quit(0)
