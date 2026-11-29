extends SceneTree
const STATE = preload("res://scripts/world/continental_harvest_state.gd")
const PROGRESS = preload("res://scripts/world/continental_progress.gd")
const PATH := "user://continental_checkpoint_fixture.json"
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var history := {
		"natural:2:514":{"hits":2,"active":true,"until":1000},
		"natural:6:514":{"hits":0,"active":false,"until":19000},
		"natural:10:514":{"hits":0,"active":false,"until":999}
	}
	var packed := STATE.pack(history,64012,"outpost_coastal_v2",1000,100000)
	var roundtrip: Variant = JSON.parse_string(JSON.stringify(packed))
	var decoded := STATE.unpack(roundtrip,64012,"outpost_coastal_v2",50,104000)
	check(bool(decoded.get("ok",false)),"Valid checkpoint rejected")
	var restored: Dictionary = decoded.get("history",{})
	check(restored.get("natural:2:514",{}).get("hits")==2,"Partial harvest lost")
	check(restored.get("natural:6:514",{}).get("until")==14050,"Offline regrowth duration incorrect")
	check(not restored.has("natural:10:514"),"Expired harvest should not be stored")
	var expired := STATE.unpack(roundtrip,64012,"outpost_coastal_v2",50,120000)
	check(not expired.get("history",{}).has("natural:6:514"),"Depleted resource did not regrow offline")
	check(not STATE.unpack(roundtrip,64013,"outpost_coastal_v2",50,104000).ok,"Wrong seed accepted")
	check(not STATE.unpack(roundtrip,64012,"outpost_coastal_v1",50,104000).ok,"Wrong profile accepted")
	var invalid := packed.duplicate(true)
	invalid.records["natural:0:0"] = {"hits":2,"remaining_ms":0}
	check(not STATE.unpack(invalid,64012,"outpost_coastal_v2",50,104000).ok,"Invalid lattice or starter ID accepted")
	invalid = packed.duplicate(true)
	invalid.records["natural:2:514"].hits = 2.5
	check(not STATE.unpack(invalid,64012,"outpost_coastal_v2",50,104000).ok,"Fractional hit count accepted")
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(PATH+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH+suffix))
	var first := {"version":5,"inventory":{"wood":1},"continental_harvest":packed}
	var second := {"version":5,"inventory":{"wood":2},"continental_harvest":packed}
	check(PROGRESS.save_progress(PATH,first),"Initial checkpoint failed")
	check(PROGRESS.save_progress(PATH,second),"Replacement checkpoint failed")
	check(PROGRESS.load_progress(PATH).get("inventory",{}).get("wood")==2,"Latest checkpoint missing")
	var file := FileAccess.open(PATH,FileAccess.WRITE)
	if file!=null:
		file.store_string("broken")
		file.close()
	check(PROGRESS.load_progress(PATH).get("inventory",{}).get("wood")==1,"Backup recovery failed")
	check(PROGRESS.save_progress(PATH,second),"Recovery checkpoint failed")
	check(PROGRESS.load_progress(PATH).get("inventory",{}).get("wood")==2,"Recovered checkpoint missing")
	check(PROGRESS.load_progress(PATH).get("continental_harvest",{})==roundtrip,"Inventory and harvest state not recovered together")
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(PATH+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH+suffix))
	print("CONTINENTAL PROGRESS RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
