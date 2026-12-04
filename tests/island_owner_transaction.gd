extends SceneTree
const SAVE = preload("res://scripts/world/continental_progress.gd")
const REG = preload("res://scripts/dungeons/world_site_registry.gd")

func _initialize() -> void:
	var path := "user://owner-transaction-%d.json" % Time.get_ticks_usec()
	var site := "fractal_physical_goblin_mine_1_64012"
	var old := {"version":5,"inventory":{"wood":2},"player_voxel_edits":[[18,0,-12,1,3]]}
	var data := old.duplicate(true)
	data.island_ownership = {"version":2,"world_seed":64012,"site_id":site,"cycle":0,"layout_seed":REG.cycle_seed(64012,site,0,"initial"),"generator_version":REG.GENERATOR_VERSION,"topology_digest":"a".repeat(64),"roads_digest":"b".repeat(64),"areas":[[288,-192]]}
	if not SAVE.save_progress(path,old,true): return fail("legacy save")
	var reference := SAVE.load_progress(path)
	var legacy := FileAccess.get_file_as_string(path)
	if not SAVE.save_progress(path,data,true,true): return fail("publish")
	if not SAVE.save_progress(path,data,true): return fail("same-process subsequent save")
	var intent := FileAccess.get_file_as_string(path+".owner.intent")
	var committed := FileAccess.get_file_as_string(path)
	var marker := FileAccess.get_file_as_string(path+".owner.commit")
	for stage: String in ["before","intent","backup","primary","committed","truncated","stale","invalid"]:
		var slot := path+stage
		# Use the same immutable region pages as the source slot.
		if not SAVE.save_progress(slot,old,true): return fail("region fixture")
		write(slot,legacy)
		write(slot+".bak",legacy)
		if stage != "before": write(slot+".owner.intent",intent)
		else: write(slot+".owner.intent.writing",intent.left(30))
		if stage in ["backup","primary","committed","truncated"]: write(slot+".bak",committed)
		if stage in ["primary","committed"]: write(slot,committed)
		if stage in ["committed","truncated","stale","invalid"]: write(slot+".owner.commit",marker)
		if stage in ["truncated","stale"]: write(slot,"{")
		if stage == "invalid": write(slot+".owner.intent",intent.left(30))
		var loaded := SAVE.load_progress(slot)
		if stage in ["stale","invalid"]:
			if not loaded.is_empty() or SAVE.save_progress(slot,data,true): return fail(stage)
		else:
			if loaded.get("inventory") != reference.inventory or loaded.get("player_voxel_edits") != reference.player_voxel_edits: return fail(stage)
			if loaded.has("island_ownership") != (stage!="before"): return fail(stage)
			if stage!="before" and SAVE.save_progress(slot,old,true): return fail("owner downgrade")
		print("OWNER JOURNAL PASS ",stage)
	quit(0)

func write(path:String,value:String) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(value)
	f.close()

func fail(message:String) -> void:
	push_error("OWNER JOURNAL FAIL "+message)
	quit(1)
