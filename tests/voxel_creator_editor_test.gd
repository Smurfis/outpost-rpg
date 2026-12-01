extends SceneTree
const RULES=preload("res://scripts/world/native_creator_rules.gd")
const LEDGER=preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG=preload("res://scripts/world/voxel_block_catalog.gd")
const EDITOR=preload("res://scripts/debug/native_creator_editor.gd")

func _initialize()->void:
	var ok:=true
	for id in range(28):
		ok=ok and CATALOG.command_id(CATALOG.command_key(id))==id
	ok=ok and CATALOG.command_id("999")==-1 and CATALOG.command_id("outpost:unknown")==-1
	var pattern:=RULES.pattern("70%outpost:stone,30%dirt")
	ok=ok and pattern.size()==2 and RULES.pattern("70%stone,20%dirt").is_empty() and RULES.pattern("stone,20%dirt").is_empty()
	ok=ok and RULES.pattern("stone,dirt").size()==2 and RULES.pattern("stone,").is_empty()
	ok=ok and RULES.speed("10")==10.0 and RULES.speed("10.1")<0.0 and RULES.speed("0")<0.0 and RULES.speed("nan")<0.0
	var n:=0
	for x in range(10000):
		var p:=Vector3i(x,0,0)
		var id:=RULES.choose(pattern,p,42)
		ok=ok and id==RULES.choose(pattern,p,42)
		n+=int(id==CATALOG.STONE)
	ok=ok and n>6400 and n<7600
	ok=ok and RULES.bounds(Vector3i(2,3,4),Vector3i(0,1,2)).volume==27
	var folder:="user://voxel_tools_lab/tests/creator_%d_%d"%[Time.get_ticks_usec(),OS.get_process_id()]
	var ledger:=LEDGER.new()
	ok=ok and ledger.open(folder,true)
	var counts:Dictionary=ledger.state.counts.duplicate()
	var edits:Array=[{"cell":Vector3i(16,2,0),"before":1,"after":4},{"cell":Vector3i(17,2,0),"before":0,"after":1}]
	ok=ok and not ledger.begin_creator_edit([edits[0],edits[0]])
	ok=ok and ledger.begin_creator_edit(edits)
	var recovered:=LEDGER.new()
	ok=ok and recovered.open(folder,false) and recovered.pending.kind=="creator_edit"
	ok=ok and recovered.finish() and recovered.state.counts==counts and recovered.rpg_xp==0 and recovered.has_terrain_edits
	ok=ok and recovered.edited_lod_columns.has(Vector2i(1,0))
	var reopened:=LEDGER.new()
	ok=ok and reopened.open(folder,false) and reopened.state.counts==counts and reopened.has_terrain_edits
	if not ok:
		push_error("VOXEL CREATOR EDITOR TEST FAILED "+folder)
		quit(1)
		return
	var absolute:=ProjectSettings.globalize_path(folder)
	var dir:=DirAccess.open(absolute)
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(absolute)
	print("VOXEL CREATOR EDITOR TEST PASS")
	quit(0)
