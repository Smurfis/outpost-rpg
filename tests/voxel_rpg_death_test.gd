extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/death_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger := LEDGER.new()
	var at := Vector3(64.5,-37.2,0.5)
	var ok := ledger.open(folder,true)
	ok = ok and not ledger.begin_rpg_position(Vector3.INF)
	ok = ok and ledger.begin_rpg_position(at) and ledger.finish()
	ok = ok and ledger.begin_rpg_craft("axe",true) and ledger.finish()
	var quality: Dictionary = ledger.rpg_best_rolls.axe.duplicate(true)
	var carried: Dictionary = ledger.rpg_inventory()
	var xp := ledger.rpg_xp
	ok = ok and ledger.begin_rpg_death(at)
	var id := "grave_%d" % int(ledger.pending.seq)
	var recovered := LEDGER.new()
	ok = ok and recovered.open(folder,false) and recovered.rpg_position==at
	ok = ok and recovered.finish() and recovered.rpg_position==null
	ok = ok and recovered.rpg_graves[id].contents.axe==1 and recovered.rpg_graves[id].position==at
	ok = ok and recovered.count(CATALOG.STONE)==0 and recovered.rpg_extra.is_empty()
	ok = ok and recovered.rpg_equipment.tool_wood=="" and recovered.rpg_equipment.weapon=="training_blade"
	ok = ok and recovered.rpg_best_rolls.is_empty() and recovered.rpg_xp==xp
	ok = ok and recovered.begin_rpg_grave_take(id,"axe")
	var replay := LEDGER.new()
	ok = ok and replay.open(folder,false) and replay.finish()
	ok = ok and replay.rpg_best_rolls.axe==quality and replay.rpg_extra.axe==1
	ok = ok and not replay.begin_rpg_grave_take(id,"axe")
	for item in ["wood","stone","sand","dirt"]:
		ok = ok and replay.begin_rpg_grave_take(id,item) and replay.finish()
	ok = ok and replay.rpg_graves.is_empty()
	for item in carried:
		ok = ok and int(replay.rpg_inventory().get(item,0))==int(carried[item])
	ok = ok and replay.begin_rpg_position(at+Vector3.RIGHT) and replay.finish()
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.rpg_position==at+Vector3.RIGHT
	ok = ok and final.rpg_graves.is_empty() and final.rpg_xp==xp and final.rpg_best_rolls.axe==quality
	if not ok:
		push_error("VOXEL RPG DEATH TEST FAILED: "+folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL RPG DEATH TEST PASS")
	quit(0)
