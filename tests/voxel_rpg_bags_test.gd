extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const RPG = preload("res://scripts/world/voxel_rpg_rules.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/bags_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger := LEDGER.new()
	var ok := ledger.open(folder,true)
	var file := FileAccess.open("res://data/recipes.json",FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text()) if file != null else null
	ok = ok and data is Array and RPG.recipe_data_matches(data)
	ok = ok and ledger.begin_rpg_plant(Vector2i(6,2))
	var recovered := LEDGER.new()
	ok = ok and recovered.open(folder,false) and recovered.finish()
	ok = ok and recovered.rpg_extra.fiber==3 and recovered.rpg_skills.foraging==6
	ok = ok and not recovered.begin_rpg_plant(Vector2i(6,2)) and not recovered.begin_rpg_plant(Vector2i(1,1))
	for cycle in range(3):
		for i in range(3):
			ok = ok and recovered.begin_rpg_kill() and recovered.finish()
		if cycle>0:
			ok = ok and recovered.begin_rpg_plant(Vector2i(6,2+12*cycle)) and recovered.finish()
		ok = ok and recovered.begin_rpg_craft("wood_satchel_t1",true) and recovered.finish()
		ok = ok and recovered.rpg_bag()=="wood_satchel_t1" and recovered.rpg_bag_stars()==cycle+1
		ok = ok and recovered.rpg_extra.wood_satchel_t1==1
	ok = ok and RPG.CARRY.capacity(recovered.rpg_bag(),recovered.rpg_bag_stars())==66.0
	ok = ok and is_equal_approx(RPG.CARRY.weight("wood",recovered.rpg_bag(),recovered.rpg_bag_stars()),0.45*0.53)
	ok = ok and not recovered.begin_rpg_craft("wood_satchel_t1",true)
	ok = ok and not recovered.begin_rpg_discard("wood_satchel_t1",1)
	ok = ok and recovered.begin_rpg_equip("wood_satchel_t1") and recovered.finish()
	ok = ok and recovered.rpg_bag().is_empty()
	ok = ok and recovered.begin_rpg_equip("wood_satchel_t1") and recovered.finish()
	ok = ok and recovered.begin_rpg_plant(Vector2i(2,2)) and recovered.finish()
	ok = ok and recovered.begin_rpg_plant(Vector2i(6,38)) and recovered.finish()
	ok = ok and recovered.begin_rpg_craft("linen",true) and recovered.finish()
	ok = ok and recovered.rpg_extra.linen==1
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.rpg_bag_stars()==3 and final.rpg_extra.linen==1
	ok = ok and final.rpg_harvested_plants.size()==5 and final.rpg_skills.foraging==30
	if not ok:
		push_error("VOXEL RPG BAGS TEST FAILED: "+folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL RPG BAGS TEST PASS")
	quit(0)
