extends SceneTree
const LEDGER=preload("res://scripts/world/voxel_edit_ledger.gd")
const LEVELS=preload("res://scripts/progression/character_levels.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/mastery_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger := LEDGER.new()
	var ok := ledger.open(folder,true)
	ok = ok and not ledger.begin_rpg_mastery("spear",12)
	ok = ok and not ledger.begin_rpg_mastery("training_blade",999)
	ok = ok and ledger.begin_rpg_mastery("training_blade",18)
	var resumed := LEDGER.new()
	ok = ok and resumed.open(folder,false) and resumed.pending.kind=="rpg_mastery" and resumed.finish()
	ok = ok and resumed.rpg_weapon_mastery.training_blade==18 and resumed.rpg_xp==3
	for i in range(19):
		ok = ok and resumed.begin_rpg_mastery("training_blade",12) and resumed.finish()
	ok = ok and LEVELS.available_skill_slots(resumed.rpg_weapon_mastery.training_blade)==3
	ok = ok and resumed.begin_rpg_craft("spear",true) and resumed.finish()
	ok = ok and not resumed.begin_rpg_mastery("training_blade",12)
	ok = ok and resumed.begin_rpg_mastery("spear",12) and resumed.finish()
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.rpg_weapon_mastery.training_blade==246 and final.rpg_weapon_mastery.spear==12
	ok = ok and final.rpg_xp==11 and LEVELS.available_skill_slots(final.rpg_weapon_mastery.spear)==1
	if not ok:
		push_error("VOXEL RPG MASTERY TEST FAILED: "+folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL RPG MASTERY TEST PASS")
	quit(0)
