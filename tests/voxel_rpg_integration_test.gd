extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const RPG = preload("res://scripts/world/voxel_rpg_rules.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/rpg_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger := LEDGER.new()
	var ok := ledger.open(folder,true)
	var file := FileAccess.open("res://data/recipes.json",FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text()) if file != null else null
	ok = ok and data is Array and RPG.recipe_data_matches(data)
	ok = ok and RPG.item_id(CATALOG.COPPER_ORE) == "copper_ore" and RPG.item_id(CATALOG.LOG) == "wood"
	ok = ok and ledger.rpg_xp == 0 and ledger.rpg_extra.is_empty()
	ok = ok and ledger.begin_rpg_craft("axe")
	var recovered := LEDGER.new()
	ok = ok and recovered.open(folder,false) and recovered.pending.kind == "rpg_craft"
	ok = ok and recovered.finish() and recovered.rpg_xp == 8
	ok = ok and recovered.count(CATALOG.WOOD)==12 and recovered.count(CATALOG.STONE)==14
	ok = ok and recovered.rpg_equipment.tool_wood=="axe" and recovered.rpg_extra.axe==1
	ok = ok and not recovered.begin_rpg_craft("axe")
	ok = ok and recovered.begin_rpg_equip("axe") and recovered.finish() and recovered.rpg_equipment.tool_wood==""
	ok = ok and recovered.begin_rpg_equip("axe") and recovered.finish() and recovered.rpg_equipment.tool_wood=="axe"
	ok = ok and recovered.begin_rpg_craft("pickaxe") and recovered.finish()
	ok = ok and recovered.rpg_equipment.tool_mining=="pickaxe" and recovered.rpg_xp==16
	var cell := Vector3i(5,-8,5)
	ok = ok and recovered.begin(cell,CATALOG.STONE,0) and recovered.finish()
	ok = ok and recovered.rpg_xp==18 and recovered.rpg_skills.mining==2
	for id in [CATALOG.IRON_ORE,CATALOG.IRON_ORE,CATALOG.IRON_ORE,CATALOG.COAL_ORE]:
		ok = ok and recovered.begin(cell,id,0) and recovered.finish()
		var key: int = recovered.state.seq
		ok = ok and recovered.begin_collect(key) and recovered.finish()
	ok = ok and recovered.rpg_xp==26 and recovered.rpg_skills.mining==10
	ok = ok and recovered.begin_rpg_craft("iron_ingot") and recovered.finish()
	ok = ok and recovered.rpg_extra.iron_ingot==1 and recovered.count(CATALOG.IRON_ORE)==0 and recovered.count(CATALOG.COAL_ORE)==0
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.rpg_xp==34
	ok = ok and final.rpg_skills.mining==10 and final.rpg_extra.iron_ingot==1
	ok = ok and final.rpg_equipment.tool_wood=="axe" and final.rpg_equipment.tool_mining=="pickaxe"
	ok = ok and RPG.LEVELS.level_for(final.rpg_xp)==1
	ok = ok and not RPG.can_fit({1:99},{},CATALOG.STONE,1)
	if not ok:
		push_error("VOXEL RPG INTEGRATION TEST FAILED: "+folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL RPG INTEGRATION TEST PASS")
	quit(0)
