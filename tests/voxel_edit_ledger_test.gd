extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")

func _initialize() -> void:
	var folder := "user://voxel_tools_lab/tests/ledger_%d_%d" % [Time.get_ticks_usec(), OS.get_process_id()]
	var ledger := LEDGER.new()
	var cell := Vector3i(5, 1, 5)
	# Build a legacy v2 journal with the original two-material schema.
	var legacy_folder := folder.path_join("legacy")
	var absolute_legacy := ProjectSettings.globalize_path(legacy_folder)
	var ok := DirAccess.make_dir_recursive_absolute(absolute_legacy) == OK
	var old := FileAccess.open(absolute_legacy.path_join("commit_000000000000.bin"), FileAccess.WRITE)
	if old == null:
		push_error("Could not write legacy fixture")
		quit(1)
		return
	old.store_var({"version": 1, "seq": 0, "counts": {1: 16, 2: 16}}, false)
	old.close()
	var legacy := LEDGER.new()
	ok = ok and legacy.open(legacy_folder, false)
	ok = ok and legacy.count(1) == 16 and legacy.count(3) == 8 and legacy.count(4) == 8
	ok = ok and legacy.begin(cell, 0, 3) and legacy.finish()
	var legacy_again := LEDGER.new()
	ok = ok and legacy_again.open(legacy_folder, false) and legacy_again.count(3) == 7
	ok = ok and ledger.open(folder, true)
	ok = ok and ledger.count(1) == 16 and ledger.count(2) == 16
	ok = ok and ledger.begin(cell, 1, 0)
	ok = ok and ledger.count(1) == 16 and not ledger.rejection(0, 2).is_empty()
	var restarted := LEDGER.new()
	ok = ok and restarted.open(folder, false)
	ok = ok and restarted.recovery_action(1) == "apply"
	ok = ok and restarted.recovery_action(0) == "finish"
	ok = ok and restarted.recovery_action(2) == "conflict"
	ok = ok and restarted.finish() and restarted.count(1) == 17
	var after_commit := LEDGER.new()
	ok = ok and after_commit.open(folder, false) and after_commit.count(1) == 17
	ok = ok and after_commit.pending.is_empty() and not after_commit.finish()
	ok = ok and after_commit.begin(cell, 0, 1) and after_commit.finish()
	ok = ok and after_commit.count(1) == 16
	for i in range(16):
		ok = ok and after_commit.begin(cell + Vector3i(i, 0, 0), 0, 2) and after_commit.finish()
	ok = ok and after_commit.count(2) == 0 and not after_commit.begin(cell, 0, 2)
	for i in range(99):
		ok = ok and after_commit.begin(cell + Vector3i(i, 0, 0), 2, 0) and after_commit.finish()
	ok = ok and after_commit.count(2) == 99 and not after_commit.begin(cell, 2, 0)
	ok = ok and not after_commit.begin(Vector3i(0, 64, 0), 1, 0)
	var final := LEDGER.new()
	ok = ok and final.open(folder, false) and final.count(2) == 99 and final.count(1) == 16
	ok = ok and not LEDGER.new().open(folder.path_join("missing"), false)
	# A corrupt newest committed record must not silently restore old stock.
	var corrupt := FileAccess.open(ProjectSettings.globalize_path(folder).path_join("commit_%012d.bin" % int(final.state.seq)), FileAccess.WRITE)
	if corrupt != null:
		corrupt.store_8(0)
		corrupt.close()
		ok = ok and not LEDGER.new().open(folder, false)
	else:
		ok = false
	if not ok:
		push_error("VOXEL EDIT LEDGER TEST FAILED: " + folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	var legacy_dir := DirAccess.open(absolute_legacy)
	for filename in legacy_dir.get_files():
		legacy_dir.remove(filename)
	dir.remove("legacy")
	dir.remove("missing")
	DirAccess.remove_absolute(absolute)
	print("VOXEL EDIT LEDGER TEST PASS")
	quit(0)
