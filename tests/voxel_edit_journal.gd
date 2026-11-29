extends SceneTree
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const JOURNAL = preload("res://scripts/world/voxel_edit_journal.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var path := "user://world-lab/edits-%d.json" % Time.get_ticks_usec()
	var x: int = 1000000000000000
	var store := STORE.new()
	store.set_generated_uniform_xyz(STORE.section_coord(x), -2, STORE.section_coord(-x), 0)
	store.set_edit_xyz(x, -17, -x, 3)
	check(JOURNAL.save(path, store, 64012, 1), "first atomic save")
	var loaded := STORE.new()
	var receipt: Dictionary = JOURNAL.load_into(path, loaded, 64012, 1)
	check(receipt.get("ok", false) and receipt.get("source") == "main" and loaded.voxel_at_xyz(x, -17, -x) == 3, "exact distant voxel survives JSON reload")
	check(not JOURNAL.load_into(path, STORE.new(), 64013, 1).get("ok", false), "wrong seed rejected")
	check(not JOURNAL.load_into(path, STORE.new(), 64012, 2).get("ok", false), "wrong generator rejected")
	store.set_edit_xyz(x + 1, -17, -x, 2)
	check(JOURNAL.save(path, store, 64012, 1), "second save retains recoverable backup")
	var absolute := ProjectSettings.globalize_path(path)
	check(FileAccess.file_exists(absolute + ".bak"), "previous complete version retained")
	# Simulate a crash after old main was moved to backup, before new main.
	check(DirAccess.remove_absolute(absolute) == OK, "interrupt publication fixture")
	loaded = STORE.new()
	receipt = JOURNAL.load_into(path, loaded, 64012, 1)
	check(receipt.get("ok", false) and receipt.get("source") == "backup" and loaded.voxel_at_xyz(x, -17, -x) == 3 and loaded.voxel_at_xyz(x + 1, -17, -x) == 0, "interrupted save recovers whole prior edit set")
	var corrupt := FileAccess.open(absolute, FileAccess.WRITE)
	corrupt.store_string("{broken")
	corrupt.close()
	loaded = STORE.new()
	receipt = JOURNAL.load_into(path, loaded, 64012, 1)
	check(receipt.get("ok", false) and receipt.get("source") == "backup", "corrupt main falls back to valid backup")
	check(not JOURNAL.save(path, store, 64012, 1), "corrupt main never overwritten by save")
	check(FileAccess.get_file_as_string(absolute) == "{broken", "corrupt source preserved for diagnosis")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(absolute + suffix):
			DirAccess.remove_absolute(absolute + suffix)
	print("VOXEL EDIT JOURNAL RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
