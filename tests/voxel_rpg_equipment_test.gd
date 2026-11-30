extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const RPG = preload("res://scripts/world/voxel_rpg_rules.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/gear_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger := LEDGER.new()
	var ok := ledger.open(folder,true)
	ok = ok and ledger.begin_rpg_craft("axe",true)
	var first: Dictionary = ledger.pending.get("roll",{}).duplicate(true)
	ok = ok and RPG.roll_valid(first) and ledger.finish()
	ok = ok and ledger.rpg_best_rolls.get("axe",{})==first and ledger.rpg_extra.axe==1
	ok = ok and ledger.begin_rpg_craft("axe",true)
	var second: Dictionary = ledger.pending.get("roll",{}).duplicate(true)
	var expected: Dictionary = second if RPG.QUALITY.is_upgrade(second,first) else first
	var reopened := LEDGER.new()
	ok = ok and reopened.open(folder,false) and reopened.finish()
	ok = ok and reopened.rpg_extra.axe==1 and reopened.rpg_best_rolls.get("axe",{})==expected
	ok = ok and reopened.count(CATALOG.WOOD)==8 and reopened.count(CATALOG.STONE)==12
	ok = ok and not reopened.begin_rpg_discard("axe",1)
	ok = ok and reopened.begin_rpg_equip("axe") and reopened.finish()
	ok = ok and reopened.begin_rpg_discard("axe",1) and reopened.finish()
	ok = ok and not reopened.rpg_best_rolls.has("axe") and reopened.rpg_extra.axe==0
	for i in range(2):
		ok = ok and reopened.begin_rpg_kill() and reopened.finish()
	ok = ok and reopened.rpg_extra.hide==2 and reopened.rpg_extra.coins==6 and reopened.rpg_xp==40
	ok = ok and reopened.begin_rpg_craft("shield",true) and reopened.finish()
	ok = ok and reopened.rpg_equipment.offhand=="shield" and reopened.rpg_extra.hide==0
	ok = ok and reopened.begin_rpg_craft("spear",true) and reopened.finish()
	ok = ok and reopened.rpg_equipment.weapon=="spear"
	ok = ok and reopened.begin_rpg_equip("spear") and reopened.finish()
	ok = ok and reopened.rpg_equipment.weapon=="training_blade"
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.rpg_xp==56
	ok = ok and final.rpg_equipment.weapon=="training_blade" and final.rpg_equipment.offhand=="shield"
	ok = ok and final.rpg_best_rolls.has("shield") and final.rpg_best_rolls.has("spear")
	if not ok:
		push_error("VOXEL RPG EQUIPMENT TEST FAILED: "+folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL RPG EQUIPMENT TEST PASS")
	quit(0)
