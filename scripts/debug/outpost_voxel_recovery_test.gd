extends "res://scripts/debug/outpost_voxel_playtest.gd"
## Opt-in native regression. Every slot is separate from interactive worlds.
var phase := ""
var slot := ""
var started := false
var test_elapsed := 0.0

func _database_filename() -> String:
	return "recovery_" + slot + ".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/recovery_" + slot + "_ledger"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--outpost-edit-test="):
			phase = arg.get_slice("=", 1)
		elif arg.begins_with("--outpost-edit-slot="):
			slot = arg.get_slice("=", 1)
	if phase not in ["intent", "terrain", "recover", "read"] or not slot.is_valid_identifier():
		_make_hud()
		_fail("Invalid native recovery test arguments")
		return
	super._ready()

func _update_camp(_delta: float) -> void:
	pass

func _unhandled_input(_event: InputEvent) -> void:
	pass

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if failed:
		return
	test_elapsed += delta
	if test_elapsed > 150.0:
		_fail("Native recovery fixture timed out")
		return
	if started or not active or saving or recovering_edit or not _editable(TEST_REMOVE):
		return
	started = true
	if phase in ["intent", "terrain"]:
		if ledger.state.seq != 0 or not ledger.pending.is_empty() or tool.get_voxel(TEST_REMOVE) != STONE:
			_fail("Native recovery slot must be fresh")
			return
		if not ledger.begin(TEST_REMOVE, STONE, AIR):
			_fail("Cannot create test pending record: " + ledger.error)
			return
		if phase == "intent":
			print("VOXEL RECOVERY INTERRUPT: intent")
			get_tree().quit(0)
			return
		tool.set_voxel(TEST_REMOVE, AIR)
		if tool.get_voxel(TEST_REMOVE) != AIR:
			_fail("Test voxel write failed")
			return
		_save(false)
	else:
		if ledger.state.seq != 1 or ledger.count(STONE) != LEDGER.STARTING_BLOCKS + 1 or not ledger.pending.is_empty() or tool.get_voxel(TEST_REMOVE) != AIR:
			_fail("Native recovery fixture did not conserve inventory/terrain")
			return
		print("VOXEL RECOVERY TEST PASS: " + phase)
		get_tree().quit(0)

func _process(delta: float) -> void:
	if phase == "terrain" and started and saving and save_tracker.is_complete() and not save_tracker.is_aborted():
		# Exit intentionally before calling the normal inventory commit path.
		print("VOXEL RECOVERY INTERRUPT: terrain")
		get_tree().quit(0)
		return
	super._process(delta)
