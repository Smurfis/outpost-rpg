extends RefCounted
## Experimental single-writer terrain/inventory journal. Immutable numbered
## commit files and at most one pending intent. Native terrain save must finish
## before finish() is called. No cross-process or power-loss guarantee.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const VERSION := 1
const STACK_LIMIT := 99
const STARTING_BLOCKS := 16
const STARTING_NEW_BLOCKS := 8
# Derived from committed history; not an independent authoritative save.
var gravity_candidates: Dictionary = {}
var directory := ""
var state: Dictionary = {}
var pending: Dictionary = {}
var error := ""

func _fail(reason: String) -> bool:
	error = reason
	return false

func _name(seq: int) -> String:
	return "commit_%012d.bin" % seq

func _path(filename: String) -> String:
	return directory.path_join(filename)

func _read(filename: String) -> Dictionary:
	var file := FileAccess.open(_path(filename), FileAccess.READ)
	if file == null:
		return {}
	var value = file.get_var(false)
	if file.get_error() != OK or file.get_position() != file.get_length() or not value is Dictionary:
		return {}
	return value

func _write_new(filename: String, value: Dictionary) -> bool:
	var target := _path(filename)
	if FileAccess.file_exists(target):
		return _fail("Journal target already exists")
	var temp := _path("write.tmp")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return _fail("Cannot open journal temporary file")
	file.store_var(value, false)
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK:
		return _fail("Journal write failed")
	if DirAccess.rename_absolute(temp, target) != OK:
		return _fail("Journal rename failed")
	return true

func _initial_counts() -> Dictionary:
	return {CATALOG.STONE: STARTING_BLOCKS, CATALOG.WOOD: STARTING_BLOCKS,
		CATALOG.SAND: STARTING_NEW_BLOCKS, CATALOG.DIRT: STARTING_NEW_BLOCKS}

func _counts(value: Dictionary) -> Dictionary:
	# Old journals have only stone/wood. Add the same one-time starter
	# allocation to their logical state without rewriting historic records.
	var result := _initial_counts()
	result.merge(value.get("counts", {}), true)
	return result

func _valid_state(value: Dictionary) -> bool:
	if value.get("version") != VERSION or typeof(value.get("seq")) != TYPE_INT or int(value.seq) < 0:
		return false
	var counts = value.get("counts")
	if not counts is Dictionary or not counts.has(CATALOG.STONE) or not counts.has(CATALOG.WOOD):
		return false
	for id in counts:
		if typeof(id) != TYPE_INT or id not in CATALOG.IDS:
			return false
		var n = counts[id]
		if typeof(n) != TYPE_INT or n < 0 or n > STACK_LIMIT:
			return false
	return true

func open(folder: String, allow_new: bool) -> bool:
	directory = ProjectSettings.globalize_path(folder)
	state = {}
	pending = {}
	gravity_candidates.clear()
	error = ""
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _fail("Cannot create journal directory")
	var dir := DirAccess.open(directory)
	if dir == null:
		return _fail("Cannot open journal directory")
	var commits: Array[String] = []
	for filename in dir.get_files():
		if filename.begins_with("commit_") and filename.ends_with(".bin"):
			commits.append(filename)
	commits.sort()
	if commits.is_empty():
		if not allow_new or FileAccess.file_exists(_path("pending.bin")):
			return _fail("World exists but inventory journal is missing")
		var initial := {"version": VERSION, "seq": 0, "counts": _initial_counts()}
		if not _write_new(_name(0), initial):
			return false
		commits.append(_name(0))
	# Validate the full sequence and count transitions. No silent fallback on a
	# corrupt newest record. Future checkpoint/compaction must preserve this.
	var previous: Dictionary = {}
	for i in range(commits.size()):
		if commits[i] != _name(i):
			return _fail("Journal sequence gap")
		var record := _read(commits[i])
		if not _valid_state(record) or record.seq != i:
			return _fail("Invalid committed inventory record")
		if i == 0:
			if _counts(record) != _initial_counts():
				return _fail("Invalid initial inventory")
		elif not _valid_transition(previous, record):
			return _fail("Invalid committed edit transition")
		if i > 0:
			_track_gravity(record)
		previous = record
	state = previous
	if FileAccess.file_exists(_path("pending.bin")):
		pending = _read("pending.bin")
		if not _valid_transition(state, pending):
			return _fail("Invalid pending edit; do not discard journal")
	return true

func count(id: int) -> int:
	return int(_counts(state).get(CATALOG.material_id(id), 0)) if not state.is_empty() else 0

func rejection(before: int, after: int) -> String:
	if not pending.is_empty():
		return "Previous edit is still saving"
	return _rejection_for(state, before, after)

func _rejection_for(snapshot: Dictionary, before: int, after: int) -> String:
	if before == CATALOG.AIR and CATALOG.is_placeable(after):
		if int(_counts(snapshot).get(CATALOG.material_id(after), 0)) <= 0:
			return "No " + CATALOG.display_name(after) + " blocks left"
	elif after == CATALOG.AIR and CATALOG.is_placeable(before):
		if int(_counts(snapshot).get(CATALOG.material_id(before), STACK_LIMIT)) >= STACK_LIMIT:
			return "Block stack full"
	else:
		return "Invalid edit transition"
	return ""

func _next_counts(snapshot: Dictionary, before: int, after: int) -> Dictionary:
	var counts: Dictionary = _counts(snapshot)
	if before == CATALOG.AIR:
		counts[CATALOG.material_id(after)] -= 1
	else:
		counts[CATALOG.material_id(before)] += 1
	return counts

func _valid_transition(previous: Dictionary, record: Dictionary) -> bool:
	if not _valid_state(previous) or not _valid_state(record):
		return false
	if record.seq != previous.seq + 1 or typeof(record.get("cell")) != TYPE_VECTOR3I:
		return false
	var cell: Vector3i = record.cell
	if not _valid_cell(cell):
		return false
	if typeof(record.get("before")) != TYPE_INT or typeof(record.get("after")) != TYPE_INT:
		return false
	var before: int = record.before
	var after: int = record.after
	if record.get("kind", "edit") == "fall":
		if typeof(record.get("destination")) != TYPE_VECTOR3I:
			return false
		var dest: Vector3i = record.destination
		return CATALOG.has_gravity(before) and after == CATALOG.AIR and _valid_cell(dest) and dest.x == cell.x and dest.z == cell.z and dest.y < cell.y and _counts(record) == _counts(previous)
	if record.get("kind", "edit") != "edit":
		return false
	return _rejection_for(previous, before, after).is_empty() and _counts(record) == _next_counts(previous, before, after)

func _valid_cell(cell: Vector3i) -> bool:
	return cell.x >= -1048576 and cell.x < 1048576 and cell.z >= -1048576 and cell.z < 1048576 and cell.y >= -64 and cell.y < 64

func _track_gravity(record: Dictionary) -> void:
	var cell: Vector3i = record.cell
	if record.get("kind", "edit") == "fall":
		gravity_candidates.erase(cell)
		gravity_candidates[record.destination] = true
		gravity_candidates[cell + Vector3i.UP] = true
	elif CATALOG.has_gravity(int(record.after)):
		gravity_candidates[cell] = true
	elif int(record.after) == CATALOG.AIR:
		gravity_candidates.erase(cell)
		gravity_candidates[cell + Vector3i.UP] = true

func begin_fall(source: Vector3i, destination: Vector3i, id: int) -> bool:
	if not pending.is_empty():
		return _fail("Previous edit is still saving")
	var record := {"version": VERSION, "seq": int(state.seq) + 1, "kind": "fall",
		"cell": source, "destination": destination, "before": id, "after": CATALOG.AIR, "counts": _counts(state)}
	if not _valid_transition(state, record):
		return _fail("Invalid falling block transaction")
	if not _write_new("pending.bin", record):
		return false
	pending = record
	return true

func fall_recovery_action(source_id: int, destination_id: int) -> String:
	if pending.get("kind", "") != "fall":
		return "conflict"
	# Both writes can be persisted independently across a process interruption.
	if source_id not in [pending.before, CATALOG.AIR] or destination_id not in [pending.before, CATALOG.AIR]:
		return "conflict"
	return "finish" if source_id == CATALOG.AIR and destination_id == pending.before else "apply"

func begin(cell: Vector3i, before: int, after: int) -> bool:
	var reason := rejection(before, after)
	if not reason.is_empty():
		return _fail(reason)
	var record := {"version": VERSION, "seq": int(state.seq) + 1, "cell": cell,
		"before": before, "after": after, "counts": _next_counts(state, before, after)}
	if not _valid_transition(state, record):
		return _fail("Invalid edit coordinate")
	if not _write_new("pending.bin", record):
		return false
	pending = record
	return true

## Recovery decides whether to replay the edit or only finish its commit.
## An unexpected third value is an explicit conflict, never overwritten.
func recovery_action(actual_id: int) -> String:
	if pending.is_empty():
		return "none"
	if actual_id == pending.before:
		return "apply"
	if actual_id == pending.after:
		return "finish"
	return "conflict"

func finish() -> bool:
	if pending.is_empty() or not _valid_transition(state, pending):
		return _fail("No valid pending edit to finish")
	var destination := _path(_name(int(pending.seq)))
	if FileAccess.file_exists(destination) or DirAccess.rename_absolute(_path("pending.bin"), destination) != OK:
		return _fail("Cannot commit inventory journal; pending edit retained")
	_track_gravity(pending)
	state = pending
	pending = {}
	error = ""
	return true
