extends "res://scripts/debug/outpost_voxel_playtest.gd"
## Isolated live collision/edit fixture spanning a mesh-block boundary.
## Uses the same ledger/save transaction as the interrupted edit fixture.
## The cells are intentionally suspended above natural terrain to make
## collision removal observable independently of the ground below.
## Two 2x2 mergeable stone pads share the x=16 mesh seam. Remove the
## first cube at the seam, then check both pads, rotated ramps and slab.
const CELLS: Array[Vector3i] = [
	Vector3i(15,20,3), Vector3i(14,20,3), Vector3i(14,20,4), Vector3i(15,20,4),
	Vector3i(16,20,3), Vector3i(17,20,3), Vector3i(16,20,4), Vector3i(17,20,4),
	Vector3i(15,20,5), Vector3i(16,20,5), Vector3i(17,20,5)
]
const IDS: Array[int] = [1,1,1,1,1,1,1,1,5,6,9]
var slot := ""
var phase := ""
var elapsed_test := 0.0
var stage := 0

func _database_filename() -> String:
	return "mixed_native_" + slot + ".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/mixed_native_" + slot + "_ledger"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mixed-native-slot="):
			slot=arg.get_slice("=",1)
		elif arg.begins_with("--mixed-native-phase="):
			phase=arg.get_slice("=",1)
	if not slot.is_valid_identifier() or phase not in ["write","read"]:
		_make_hud()
		_fail("Mixed native fixture requires an isolated slot and write/read phase")
		return
	super._ready()

func _update_camp(_delta: float) -> void:
	pass

func _unhandled_input(_event: InputEvent) -> void:
	pass

func _collision_matches(cell: Vector3i, id: int) -> bool:
	for offset in [Vector2(0.25,0.25),Vector2(0.75,0.75),Vector2(0.25,0.75)]:
		var from := Vector3(cell)+Vector3(offset.x,1.3,offset.y)
		var to := Vector3(cell)+Vector3(offset.x,-0.15,offset.y)
		var ray := PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if id == AIR:
			if not hit.is_empty():
				return false
		else:
			if hit.is_empty():
				return false
			var expected := float(cell.y)+CATALOG.surface_height(id,offset.x,offset.y)
			if absf(float(hit.position.y)-expected)>0.035 or hit.normal.y<0.5:
				return false
	return true

func _transaction(cell: Vector3i, before: int, after: int) -> bool:
	if int(tool.get_voxel(cell))!=before or not ledger.begin(cell,before,after):
		_fail("Mixed native edit intent failed")
		return false
	tool.set_voxel(cell,after)
	if int(tool.get_voxel(cell))!=after:
		_fail("Mixed native voxel write failed")
		return false
	_save(false)
	return saving and not failed

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if failed:
		return
	elapsed_test+=delta
	if elapsed_test>150.0:
		_fail("Mixed native fixture timeout, stage=%d phase=%s" % [stage,phase])
		return
	if not active or saving or recovering_edit:
		return
	for cell in CELLS:
		if not _editable(cell):
			return
	if phase=="read" or stage==CELLS.size()+2:
		if ledger.state.seq!=CELLS.size()+1 or not ledger.pending.is_empty() or ledger.count(STONE)!=LEDGER.STARTING_BLOCKS-CELLS.size()+1:
			_fail("Mixed native final journal/inventory mismatch: " + phase)
			return
		for i in range(CELLS.size()):
			var id := AIR if i==0 else IDS[i]
			if int(tool.get_voxel(CELLS[i]))!=id:
				_fail("Mixed native reload voxel mismatch")
				return
			if not _collision_matches(CELLS[i],id):
				return
		print("VOXEL MIXED NATIVE TEST PASS: ",phase)
		get_tree().quit(0)
		return
	if stage==0:
		if terrain.get_mesh_block_size()!=16:
			_fail("Mixed native fixture requires a real x=16 mesh-block seam")
			return
		if ledger.state.seq!=0 or not ledger.pending.is_empty():
			_fail("Mixed native write slot is not fresh")
			return
		for cell in CELLS:
			if int(tool.get_voxel(cell))!=AIR:
				_fail("Mixed native fixture expected air")
				return
		stage=1
	if stage>=1 and stage<=CELLS.size():
		var i := stage-1
		# Verify all previously published shapes before the next edit.
		for j in range(i):
			if not _collision_matches(CELLS[j],IDS[j]):
				return
		if _transaction(CELLS[i],AIR,IDS[i]):
			stage+=1
		return
	if stage==CELLS.size()+1:
		for i in range(CELLS.size()):
			if not _collision_matches(CELLS[i],IDS[i]):
				return
		if _transaction(CELLS[0],IDS[0],AIR):
			stage+=1
