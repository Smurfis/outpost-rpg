extends SceneTree
const LEDGER=preload("res://scripts/world/voxel_edit_ledger.gd")
const RPG=preload("res://scripts/world/voxel_rpg_rules.gd")

func _initialize() -> void:
	var folder:="user://voxel_tools_lab/tests/food_%d_%d"%[Time.get_ticks_usec(),OS.get_process_id()]
	var ledger:=LEDGER.new()
	var ok:=ledger.open(folder,true)
	for site in [Vector2i(0,0),Vector2i(4,0),Vector2i(8,0),Vector2i(12,0),Vector2i(24,0),Vector2i(6,2)]:
		ok=ok and ledger.begin_rpg_plant(site) and ledger.finish()
	ok=ok and ledger.rpg_extra.berries==9 and ledger.rpg_extra.herbs==3 and ledger.rpg_extra.mushrooms==3
	for id in ["meal","tonic","stew"]:
		ok=ok and ledger.begin_rpg_craft(id,true) and ledger.finish()
		ok=ok and ledger.rpg_extra[id]==1
	ok=ok and not ledger.begin_rpg_quick("potion","meal")
	ok=ok and ledger.begin_rpg_quick("potion","tonic") and ledger.finish()
	ok=ok and ledger.begin_rpg_quick("consumable","stew") and ledger.finish()
	ok=ok and ledger.begin_rpg_consume("tonic")
	var reopened:=LEDGER.new()
	ok=ok and reopened.open(folder,false) and reopened.finish()
	ok=ok and reopened.rpg_extra.tonic==0 and reopened.rpg_quick.potion=="tonic" and reopened.rpg_quick.consumable=="stew"
	ok=ok and not reopened.begin_rpg_consume("tonic") and not reopened.begin_rpg_consume("berries")
	ok=ok and reopened.begin_rpg_consume("stew") and reopened.finish()
	ok=ok and reopened.rpg_extra.stew==0 and reopened.rpg_extra.meal==1
	if not ok:
		push_error("VOXEL RPG CONSUMABLES TEST FAILED: "+folder)
		quit(1)
		return
	var absolute:=ProjectSettings.globalize_path(folder)
	var dir:=DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL RPG CONSUMABLES TEST PASS")
	quit(0)
