extends SceneTree
const GRAVITY = preload("res://scripts/world/voxel_gravity.gd")
const QUERY = preload("res://scripts/world/voxel_terrain_query.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")

class FakeTool extends RefCounted:
	var blocks := {}
	var missing := {}
	func is_area_editable(area: AABB) -> bool:
		return not missing.has(Vector3i(area.position))
	func get_voxel(cell: Vector3i) -> int:
		return int(blocks.get(cell, 0))

func _initialize() -> void:
	var tool := FakeTool.new()
	var query := QUERY.new(tool)
	var source := Vector3i(-2, 5, 3)
	var destination := Vector3i(-2, 1, 3)
	tool.blocks[source] = 3
	tool.blocks[destination + Vector3i.DOWN] = 1
	var clear := func(_cell: Vector3i) -> bool: return false
	var result := GRAVITY.plan(query, source, clear)
	var ok: bool = result.status == "fall" and result.destination == destination
	tool.missing[Vector3i(-2, 2, 3)] = true
	ok = ok and GRAVITY.plan(query, source, clear).status == "defer"
	tool.missing.clear()
	var blocked := func(cell: Vector3i) -> bool: return cell == destination
	ok = ok and GRAVITY.plan(query, source, blocked).status == "defer"
	tool.blocks[source + Vector3i.DOWN] = 4
	ok = ok and GRAVITY.plan(query, source, clear).status == "supported"
	tool.blocks[source] = 4
	ok = ok and GRAVITY.plan(query, source, clear).status == "not_gravity"
	tool.blocks[source] = 3
	tool.blocks.erase(source + Vector3i.DOWN)
	ok = ok and GRAVITY.plan(query, source, clear, 2).status == "defer"
	# Exercise a paired edit through the real on-disk ledger.
	var folder := "user://voxel_tools_lab/tests/gravity_%d_%d" % [Time.get_ticks_usec(), OS.get_process_id()]
	var ledger := LEDGER.new()
	ok = ok and ledger.open(folder, true)
	ok = ok and ledger.begin(source, 0, 3) and ledger.finish()
	var count: int = ledger.count(3)
	ok = ok and count == LEDGER.STARTING_NEW_BLOCKS - 1
	ok = ok and ledger.begin_fall(source, destination, 3)
	var reopened := LEDGER.new()
	ok = ok and reopened.open(folder, false)
	ok = ok and reopened.fall_recovery_action(3, 0) == "apply"
	ok = ok and reopened.fall_recovery_action(3, 3) == "apply"
	ok = ok and reopened.fall_recovery_action(0, 0) == "apply"
	ok = ok and reopened.fall_recovery_action(0, 3) == "finish"
	ok = ok and reopened.fall_recovery_action(1, 3) == "conflict"
	ok = ok and reopened.finish() and reopened.count(3) == count
	ok = ok and reopened.gravity_candidates.has(destination) and not reopened.gravity_candidates.has(source)
	var final := LEDGER.new()
	ok = ok and final.open(folder, false) and final.count(3) == count and final.gravity_candidates.has(destination)
	ok = ok and not final.begin_fall(destination, destination + Vector3i.RIGHT, 3)
	if not ok:
		push_error("VOXEL GRAVITY TEST FAILED: " + folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL GRAVITY TEST PASS")
	quit(0)
