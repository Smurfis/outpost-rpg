extends SceneTree
const LEDGER=preload("res://scripts/world/voxel_edit_ledger.gd")

func _initialize() -> void:
	var folder:="user://voxel_tools_lab/tests/quest_%d_%d"%[Time.get_ticks_usec(),OS.get_process_id()]
	var ledger:=LEDGER.new()
	var ok:=ledger.open(folder,true)
	ok=ok and ledger.rpg_starter_stage==0 and not ledger.starter_quest_ready()
	ok=ok and not ledger.begin_rpg_starter_quest("claim")
	# Recognize existing accomplishments from before the NPC was added.
	ok=ok and ledger.begin_rpg_craft("spear",true) and ledger.finish()
	ok=ok and not ledger.starter_quest_ready()
	ok=ok and ledger.begin_rpg_kill() and ledger.finish()
	ok=ok and ledger.starter_quest_ready()
	ok=ok and ledger.begin_rpg_starter_quest("accept") and ledger.finish()
	ok=ok and ledger.rpg_starter_stage==1 and not ledger.begin_rpg_starter_quest("accept")
	var xp:=ledger.rpg_xp
	var coins:=int(ledger.rpg_extra.get("coins",0))
	ok=ok and ledger.begin_rpg_starter_quest("claim")
	var recovered:=LEDGER.new()
	ok=ok and recovered.open(folder,false) and recovered.rpg_starter_stage==1
	ok=ok and recovered.finish() and recovered.rpg_starter_stage==2
	ok=ok and recovered.rpg_xp==xp+20 and recovered.rpg_extra.coins==coins+10
	ok=ok and not recovered.begin_rpg_starter_quest("claim") and not recovered.begin_rpg_starter_quest("accept")
	var final:=LEDGER.new()
	ok=ok and final.open(folder,false) and final.rpg_starter_stage==2
	ok=ok and final.rpg_xp==xp+20 and final.rpg_extra.coins==coins+10
	ok=ok and final.begin_rpg_death(Vector3(1.5,2.8,1.5)) and final.finish()
	ok=ok and final.rpg_starter_stage==2 and not final.begin_rpg_starter_quest("claim")
	# Preserve old kill receipts and also exercise a real city encounter ID.
	var city_folder:=folder+"_city"
	var city:=LEDGER.new()
	var city_id:="city:"+"starter_goblin_fixture".sha256_text()
	ok=ok and city.open(city_folder,true)
	ok=ok and city.begin_rpg_craft("spear",true) and city.finish()
	ok=ok and city.starter_objective().contains("goblin") and not city.starter_quest_ready()
	ok=ok and city.begin_rpg_starter_quest("accept") and city.finish()
	ok=ok and city.begin_rpg_kill(city_id) and city.finish()
	ok=ok and city.rpg_kills==0 and city.rpg_defeated_city.has(city_id) and city.starter_quest_ready()
	ok=ok and not city.begin_rpg_kill(city_id)
	ok=ok and city.begin_rpg_starter_quest("claim") and city.finish()
	var city_reopened:=LEDGER.new()
	ok=ok and city_reopened.open(city_folder,false) and city_reopened.rpg_starter_stage==2
	ok=ok and not city_reopened.begin_rpg_starter_quest("claim")
	if not ok:
		push_error("VOXEL RPG STARTER QUEST TEST FAILED: "+folder)
		quit(1)
		return
	var absolute:=ProjectSettings.globalize_path(folder)
	var dir:=DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	var city_absolute:=ProjectSettings.globalize_path(city_folder)
	var city_dir:=DirAccess.open(city_absolute)
	for filename in city_dir.get_files():
		city_dir.remove(filename)
	DirAccess.remove_absolute(city_absolute)
	print("VOXEL RPG STARTER QUEST TEST PASS")
	quit(0)
