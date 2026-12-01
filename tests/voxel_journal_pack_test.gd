extends SceneTree
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
var folder := ""
var failures := 0

func _check(condition: bool,label: String) -> void:
	if not condition:
		failures+=1
		push_error("VOXEL JOURNAL PACK CHECK: "+label)

func _write(filename: String,record: Dictionary) -> bool:
	var file := FileAccess.open(folder.path_join(filename),FileAccess.WRITE)
	if file==null:
		return false
	file.store_var(record,false)
	file.close()
	return true

func _initialize() -> void:
	folder=ProjectSettings.globalize_path("user://voxel_tools_lab/tests/pack_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()])
	var ledger := LEDGER.new()
	if not ledger.open(folder,true):
		push_error("VOXEL JOURNAL PACK TEST FAILED: "+ledger.error)
		quit(1)
		return
	var cell:=Vector3i(5,-8,5)
	# 2 full packs plus a tail, including exploration and position.
	for i in range(LEDGER.PACK_SIZE):
		_check(ledger.begin(cell,0,CATALOG.STONE) and ledger.finish(),"place")
		_check(ledger.begin(cell,CATALOG.STONE,0) and ledger.finish(),"remove")
	var tile:=Vector3i(10,-8,10)
	_check(ledger.begin_rpg_map({tile:CATALOG.STONE+EXPLORE.UNDERGROUND}) and ledger.finish(),"map")
	_check(ledger.begin_rpg_position(Vector3(5,-7,5)) and ledger.finish(),"position")
	var expected:=ledger.state.duplicate(true)
	var duplicate:=ledger._read(ledger._name(1))
	var pending_cell:=cell+Vector3i.RIGHT
	_check(ledger.begin(pending_cell,0,CATALOG.STONE),"pending placement")
	_check(ledger.compact_history(2)==-1 and not FileAccess.file_exists(folder.path_join(ledger._pack_name(1))),"pending blocks packing")
	_check(ledger.finish(),"finish pending")
	expected=ledger.state.duplicate(true)
	_check(ledger.compact_history(2)==2,"pack two batches")
	var dir:=DirAccess.open(folder)
	_check(dir!=null and dir.get_files().size()==6,"two packs, genesis and three loose records")
	_check(not FileAccess.file_exists(folder.path_join(ledger._name(1))),"first loose record removed")
	var reopened:=LEDGER.new()
	_check(reopened.open(folder,false),"packed reopen: "+reopened.error)
	_check(reopened.state==expected and reopened.count(CATALOG.STONE)==LEDGER.STARTING_BLOCKS-1,"inventory equality")
	_check(reopened.rpg_explored.get(tile)==CATALOG.STONE+EXPLORE.UNDERGROUND and reopened.rpg_position==Vector3(5,-7,5) and reopened.has_terrain_edits,"derived replay")
	_check(_write(ledger._name(1),duplicate),"simulate interrupted cleanup")
	var overlap:=LEDGER.new()
	_check(overlap.open(folder,false) and overlap.state==expected,"duplicate not replayed twice")
	_check(overlap.compact_history()==0 and not FileAccess.file_exists(folder.path_join(ledger._name(1))),"resume cleanup")
	var wrong:=duplicate.duplicate(true)
	wrong.cell+=Vector3i.RIGHT
	_check(_write(ledger._name(1),wrong),"simulate conflicting duplicate")
	_check(not LEDGER.new().open(folder,false),"conflicting duplicate rejected")
	DirAccess.remove_absolute(folder.path_join(ledger._name(1)))
	var after:=LEDGER.new()
	_check(after.open(folder,false) and after.begin(pending_cell,CATALOG.STONE,0),"pending after pack")
	var pending:=LEDGER.new()
	_check(pending.open(folder,false) and pending.recovery_action(CATALOG.STONE)=="apply" and pending.finish(),"recovery after pack")
	_check(pending.count(CATALOG.STONE)==LEDGER.STARTING_BLOCKS,"inventory after recovery")
	var first_pack:=ledger._pack_name(1)
	var pack:=ledger._read(first_pack)
	var bad:=pack.duplicate(true)
	bad.sha256="wrong"
	_check(_write(first_pack,bad),"corrupt checksum")
	_check(not LEDGER.new().open(folder,false),"corrupt pack rejected")
	_check(_write(first_pack,pack),"restore pack")
	DirAccess.remove_absolute(folder.path_join(first_pack))
	_check(not LEDGER.new().open(folder,true),"missing pack rejected even with allow_new")
	if failures>0:
		push_error("VOXEL JOURNAL PACK TEST FAILED: "+folder)
		quit(1)
		return
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(folder)
	print("VOXEL JOURNAL PACK TEST PASS")
	quit(0)
