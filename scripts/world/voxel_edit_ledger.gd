extends RefCounted
## Experimental single-writer terrain/inventory journal. Immutable numbered
## commit files and at most one pending intent. Native terrain save must finish
## before finish() is called. No cross-process or power-loss guarantee.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
const RPG = preload("res://scripts/world/voxel_rpg_rules.gd")
const VERSION := 1
const PACK_VERSION := 1
const PACK_SIZE := 64
const STACK_LIMIT := 99
const MAX_TREE_CELLS := 160
const MAX_CREATOR_CELLS := 128
const STARTING_BLOCKS := 16
const STARTING_NEW_BLOCKS := 8
# Derived from committed history; not an independent authoritative save.
var gravity_candidates: Dictionary = {}
# Outstanding ore drops are reconstructed from immutable committed records.
var ore_drops: Dictionary = {}
var harvested_props := {}
var has_terrain_edits := false
# Derived, conservative historical X/Z exclusions for visual-only LOD.
var edited_lod_columns := {}
# Derived RPG state is rebuilt exactly once from committed records.
var rpg_extra := {}
var rpg_starter_stage := 0
var rpg_quick := {"potion":"","consumable":""}
var rpg_position: Variant = null
var rpg_graves := {}
var rpg_explored := {}
var rpg_equipment := {"tool_wood":"","tool_mining":"","weapon":"training_blade","offhand":"","back":"","bag":"","tool_forage":"","tool_fishing":""}
var rpg_overflow := {}
var rpg_bag_quality := {}
var rpg_harvested_plants := {}
var rpg_best_rolls := {}
var rpg_last_roll := {}
var rpg_last_improved := false
var rpg_xp := 0
var rpg_weapon_mastery := {}
var rpg_kills := 0
var rpg_defeated_city := {}
var rpg_completed_recipes := {}
var rpg_skills := {"woodcutting":0,"mining":0,"foraging":0}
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
		CATALOG.SAND: STARTING_NEW_BLOCKS, CATALOG.DIRT: STARTING_NEW_BLOCKS, CATALOG.COAL_ORE: 0, CATALOG.IRON_ORE: 0, CATALOG.COPPER_ORE: 0, CATALOG.LEAVES: 0}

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
		if typeof(id) != TYPE_INT or id not in CATALOG.INVENTORY_IDS:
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
	ore_drops.clear()
	harvested_props.clear()
	has_terrain_edits = false
	edited_lod_columns.clear()
	rpg_extra.clear()
	rpg_starter_stage=0
	rpg_quick={"potion":"","consumable":""}
	rpg_position = null
	rpg_graves.clear()
	rpg_explored.clear()
	rpg_overflow.clear()
	rpg_bag_quality.clear()
	rpg_harvested_plants.clear()
	rpg_best_rolls.clear()
	rpg_last_roll.clear()
	rpg_last_improved = false
	rpg_equipment = {"tool_wood":"","tool_mining":"","weapon":"training_blade","offhand":"","back":"","bag":"","tool_forage":"","tool_fishing":""}
	rpg_xp = 0
	rpg_weapon_mastery.clear()
	rpg_kills = 0
	rpg_defeated_city.clear()
	rpg_completed_recipes.clear()
	rpg_skills = {"woodcutting":0,"mining":0,"foraging":0}
	error = ""
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _fail("Cannot create journal directory")
	var dir := DirAccess.open(directory)
	if dir == null:
		return _fail("Cannot open journal directory")
	var commits: Array[String] = []
	var packs: Array[String] = []
	for filename in dir.get_files():
		if filename.begins_with("commit_") and filename.ends_with(".bin"):
			commits.append(filename)
		elif filename.begins_with("pack_") and filename.ends_with(".bin"):
			packs.append(filename)
	commits.sort()
	packs.sort()
	if commits.is_empty():
		if not packs.is_empty() or not allow_new or FileAccess.file_exists(_path("pending.bin")):
			return _fail("World exists but inventory journal is missing")
		var initial := {"version": VERSION, "seq": 0, "counts": _initial_counts()}
		if not _write_new(_name(0), initial):
			return false
		commits.append(_name(0))
	# Keep commit zero and at least one loose tail record. Older readers
	# reject a compacted history as a gap rather than starting a new world.
	if commits[0]!=_name(0) or not _replay_record(_read(commits[0]),0):
		return _fail("Invalid initial inventory")
	var loose := {}
	for filename in commits:
		if filename!=_name(0):
			loose[filename]=true
	# Replay every transition, even in packs. During interrupted deletion
	# the old loose file may coexist with its packed record; compare it
	# exactly instead of applying it twice or silently ignoring a conflict.
	for filename in packs:
		var start := int(state.seq)+1
		if filename!=_pack_name(start):
			return _fail("Journal pack sequence gap")
		var records := _read_pack(filename,start)
		if records.size()!=PACK_SIZE:
			return _fail("Invalid committed journal pack")
		for record in records:
			var seq := int(state.seq)+1
			if not record is Dictionary or not _replay_record(record,seq):
				return _fail("Invalid packed edit transition")
			var name := _name(seq)
			if loose.has(name):
				if _read(name)!=record:
					return _fail("Packed and loose journal records disagree")
				loose.erase(name)
	for filename in commits:
		if not loose.has(filename):
			continue
		var seq := int(state.seq)+1
		if filename!=_name(seq):
			return _fail("Journal sequence gap")
		if not _replay_record(_read(filename),seq):
			return _fail("Invalid committed edit transition")
	if FileAccess.file_exists(_path("pending.bin")):
		pending = _read("pending.bin")
		if not _valid_transition(state, pending):
			return _fail("Invalid pending edit; do not discard journal")
	return true

func _replay_record(record: Dictionary, seq: int) -> bool:
	if not _valid_state(record) or record.seq!=seq:
		return false
	if seq==0:
		if _counts(record)!=_initial_counts():
			return false
	else:
		if not _valid_transition(state,record):
			return false
		_track_rpg(record)
		_track_gravity(record)
		_track_drops(record)
	state=record
	return true

func _pack_name(first: int) -> String:
	return "pack_%012d.bin" % first

func _digest(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256)!=OK or context.update(bytes)!=OK:
		return ""
	return context.finish().hex_encode()

func _read_pack(filename: String,first: int) -> Array:
	var envelope := _read(filename)
	var bytes = envelope.get("payload")
	if envelope.get("pack_version")!=PACK_VERSION or envelope.get("first")!=first or not bytes is PackedByteArray:
		return []
	var digest := _digest(bytes)
	if digest.is_empty() or envelope.get("sha256")!=digest:
		return []
	var records = bytes_to_var(bytes)
	if not records is Array or records.size()!=PACK_SIZE:
		return []
	return records

## Explicit maintenance only: no live gameplay caller. Caller must own
## the journal exclusively, have a backup, and have no pending transaction.
## Returns newly packed batches, or -1 on failure. Immutable packs are
## published and read back before deleting matching loose records.
## A process interruption may leave duplicates; open() validates those.
## This reduces file opens, not the number of validated transitions.
func compact_history(max_batches: int=1) -> int:
	if max_batches<1 or max_batches>16 or state.is_empty() or not pending.is_empty() or FileAccess.file_exists(_path("pending.bin")):
		_fail("Cannot compact an unopened or pending journal")
		return -1
	# Full validation before any deletion, including all RPG receipts.
	var verified = get_script().new()
	if not verified.open(directory,false) or verified.state!=state or not verified.pending.is_empty():
		_fail("Journal changed or failed validation before packing: "+str(verified.error))
		return -1
	var dir := DirAccess.open(directory)
	if dir==null:
		_fail("Cannot open journal for packing")
		return -1
	var packs: Array[String]=[]
	for filename in dir.get_files():
		if filename.begins_with("pack_") and filename.ends_with(".bin"):
			packs.append(filename)
	packs.sort()
	# Resume interrupted cleanup. Only remove a loose record when its
	# identical packed copy has been validated by the replay above.
	var first:=1
	for filename in packs:
		var records := _read_pack(filename,first)
		if records.size()!=PACK_SIZE:
			_fail("Pack changed during maintenance")
			return -1
		if not _remove_packed_duplicates(first,records):
			return -1
		first+=PACK_SIZE
	var completed:=0
	# Leave the newest commit loose, so a pre-pack reader fails closed
	# on the sequence gap rather than accepting only the initial record.
	while completed<max_batches and first+PACK_SIZE-1<int(state.seq):
		var records: Array=[]
		for seq in range(first,first+PACK_SIZE):
			var record := _read(_name(seq))
			if not _valid_state(record) or record.seq!=seq:
				_fail("Loose record changed before packing")
				return -1
			records.append(record)
		var bytes := var_to_bytes(records)
		var digest := _digest(bytes)
		var filename := _pack_name(first)
		if digest.is_empty() or not _write_new(filename,{"pack_version":PACK_VERSION,"first":first,"payload":bytes,"sha256":digest}):
			_fail("Unable to publish journal pack")
			return -1
		if _read_pack(filename,first)!=records:
			_fail("Published journal pack failed readback; loose records retained")
			return -1
		if not _remove_packed_duplicates(first,records):
			return -1
		completed+=1
		first+=PACK_SIZE
	return completed

func _remove_packed_duplicates(first: int,records: Array) -> bool:
	# Validate the whole batch before removing even one duplicate.
	for i in range(records.size()):
		var name := _name(first+i)
		if FileAccess.file_exists(_path(name)) and _read(name)!=records[i]:
			return _fail("Loose record changed during pack cleanup")
	for i in range(records.size()):
		var path := _path(_name(first+i))
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path)!=OK:
			return _fail("Pack published; duplicate cleanup incomplete")
	return true


func count(id: int) -> int:
	return int(_counts(state).get(CATALOG.material_id(id), 0)) if not state.is_empty() else 0

func rejection(before: int, after: int) -> String:
	if not pending.is_empty():
		return "Previous edit is still saving"
	return _rejection_for(state, before, after)

func _rejection_for(snapshot: Dictionary, before: int, after: int) -> String:
	if before == CATALOG.AIR and CATALOG.is_placeable(after) and not CATALOG.is_ore(after):
		if int(_counts(snapshot).get(CATALOG.material_id(after), 0)) <= 0:
			return "No " + CATALOG.display_name(after) + " blocks left"
	elif after == CATALOG.AIR and CATALOG.is_placeable(before):
		if not CATALOG.is_ore(before) and int(_counts(snapshot).get(CATALOG.material_id(before), STACK_LIMIT)) >= STACK_LIMIT:
			return "Block stack full"
	else:
		return "Invalid edit transition"
	return ""

func _next_counts(snapshot: Dictionary, before: int, after: int) -> Dictionary:
	var counts: Dictionary = _counts(snapshot)
	if before == CATALOG.AIR:
		counts[CATALOG.material_id(after)] -= 1
	elif not CATALOG.is_ore(before):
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
	if record.get("kind","edit") == "creator_edit":
		var cells=record.get("cells")
		if before!=0 or after!=0 or _counts(record)!=_counts(previous) or not cells is Array or cells.is_empty() or cells.size()>MAX_CREATOR_CELLS:
			return false
		var seen:Dictionary={}
		for entry in cells:
			if not entry is Dictionary or typeof(entry.get("cell"))!=TYPE_VECTOR3I or typeof(entry.get("before"))!=TYPE_INT or typeof(entry.get("after"))!=TYPE_INT:
				return false
			var p:Vector3i=entry.cell
			if not _valid_cell(p) or seen.has(p) or absi(p.x-cell.x)>12 or absi(p.y-cell.y)>12 or absi(p.z-cell.z)>12:
				return false
			if entry.before==entry.after or (entry.before!=0 and not CATALOG.is_placeable(entry.before)) or (entry.after!=0 and not CATALOG.is_placeable(entry.after)):
				return false
			seen[p]=true
		return cells[0].cell==cell
	if record.get("kind","edit") == "rpg_starter_quest":
		var plan:=_starter_quest_plan(str(record.get("action","")))
		return before==0 and after==0 and _counts(record)==_counts(previous) and not plan.is_empty() and record.get("stage")==plan.stage and record.get("extra",{})==plan.extra
	if record.get("kind","edit") == "rpg_quick":
		var slot = record.get("slot")
		var item = record.get("item")
		return before==0 and after==0 and _counts(record)==_counts(previous) and slot is String and item is String and RPG.quick_allowed(slot,item) and (item=="" or int(rpg_extra.get(item,0))>0)
	if record.get("kind","edit") == "rpg_consume":
		var item = record.get("item")
		if not item is String or not RPG.HEALING.has(item) or int(rpg_extra.get(item,0))<=0:
			return false
		var expected:=rpg_extra.duplicate()
		expected[item]-=1
		return before==0 and after==0 and _counts(record)==_counts(previous) and record.get("extra",{})==expected
	if record.get("kind","edit") == "rpg_map":
		var changes = record.get("changes")
		if before!=0 or after!=0 or _counts(record)!=_counts(previous) or not changes is Dictionary or changes.is_empty() or changes.size()>256:
			return false
		for tile in changes:
			if not tile is Vector3i or not _valid_cell(tile) or not EXPLORE.valid_value(changes[tile]):
				return false
		return true
	if record.get("kind","edit") == "rpg_position":
		return before==0 and after==0 and _valid_position(record.get("position")) and _counts(record)==_counts(previous)
	if record.get("kind","edit") == "rpg_death":
		return before==0 and after==0 and _valid_position(record.get("position")) and _counts(record)==_empty_counts() and record.get("extra",{})=={} 
	if record.get("kind","edit") == "rpg_grave_take":
		if before!=0 or after!=0 or not record.get("grave") is String or not record.get("item") is String:
			return false
		var plan := _grave_plan(previous,record.grave,record.item)
		return not plan.is_empty() and record.get("amount")==plan.amount and _counts(record)==plan.counts and record.get("extra",{})==plan.extra
	if record.get("kind","edit") == "rpg_mastery":
		var weapon = record.get("weapon")
		var amount = record.get("amount")
		return before==0 and after==0 and weapon is String and weapon in ["training_blade","spear","iron_blade"] and weapon==rpg_equipment.weapon and typeof(amount)==TYPE_INT and amount in [12,18] and _counts(record)==_counts(previous)
	if record.get("kind", "edit") == "rpg_craft":
		if before != 0 or after != 0 or typeof(record.get("recipe")) != TYPE_STRING:
			return false
		var modern: bool = record.has("roll") or record.has("bag_stars")
		var plan := RPG.craft_plan(record.recipe,_counts(previous),rpg_extra,modern,rpg_bag(),rpg_bag_quality)
		if plan.is_empty() or _counts(record) != plan.counts or record.get("extra",{}) != plan.extra:
			return false
		var result: String = RPG.RECIPES[record.recipe].result
		if RPG.CARRY.is_bag(result):
			return typeof(record.get("bag_stars"))==TYPE_INT and record.bag_stars==plan.bag_stars and not record.has("roll")
		return not modern or (record.has("roll") and RPG.QUALITY.is_gear(result) and RPG.roll_valid(record.roll))
	if record.get("kind","edit") == "rpg_plant":
		var plan := _plant_plan(previous,Vector2i(cell.x,cell.z))
		return cell.y==0 and before==0 and after==0 and not plan.is_empty() and _counts(record)==_counts(previous) and record.get("extra",{})==plan.extra
	if record.get("kind","edit") == "rpg_discard":
		if before != 0 or after != 0 or typeof(record.get("item")) != TYPE_STRING or typeof(record.get("amount")) != TYPE_INT:
			return false
		var plan := _discard_plan(previous,record.item,record.amount)
		return not plan.is_empty() and _counts(record)==plan.counts and record.get("extra",{})==plan.extra
	if record.get("kind","edit") == "rpg_claim":
		var plan := _claim_plan(previous)
		return before==0 and after==0 and not plan.is_empty() and _counts(record)==_counts(previous) and record.get("extra",{})==plan.extra and record.get("amount",0)==plan.amount
	if record.get("kind","edit") == "rpg_kill":
		if record.has("encounter_id"):
			var id = record.encounter_id
			if not id is String or not id.begins_with("city:") or id.length()!=69 or not id.substr(5).is_valid_hex_number(false) or rpg_defeated_city.has(id):
				return false
			if record.get("reward_version",1)!=2:
				return false
		var expected := rpg_extra.duplicate()
		var reward := 1 if RPG.CARRY.can_fit(RPG.inventory(_counts(previous),expected),"hide",1,rpg_bag(),rpg_bag_stars()) and int(expected.get("hide",0))<STACK_LIMIT else 0
		if reward > 0:
			expected["hide"] = int(expected.get("hide",0))+reward
		if record.get("reward_version",1)==2:
			expected["coins"] = int(expected.get("coins",0))+3
		return before==0 and after==0 and _counts(record)==_counts(previous) and record.get("extra",{})==expected
	if record.get("kind", "edit") == "rpg_equip":
		var item = record.get("item")
		return before == 0 and after == 0 and item is String and RPG.TOOL_SLOTS.has(item) and int(rpg_extra.get(item,0)) == 1 and _counts(record) == _counts(previous)
	if record.get("kind", "edit") == "collect":
		if typeof(record.get("drop_id")) != TYPE_INT:
			return false
		var drop: Dictionary = ore_drops.get(record.drop_id, {})
		if drop.is_empty() or drop.cell != cell or drop.id != before or after != before or before not in CATALOG.INVENTORY_IDS:
			return false
		var amount: int = drop.get("amount", 1)
		var expected := _counts(previous)
		if amount <= 0 or expected[before] + amount > STACK_LIMIT:
			return false
		expected[before] += amount
		return _counts(record) == expected
	if record.get("kind", "edit") == "prop_fell":
		return before == CATALOG.LOG and after == CATALOG.LOG and not harvested_props.has(cell) and _counts(record) == _counts(previous)
	if record.get("kind", "edit") == "tree_fell":
		if before != CATALOG.LOG or after != CATALOG.AIR or not record.get("cells") is Array:
			return false
		var cells: Array = record.cells
		if cells.size() < 2 or cells.size() > MAX_TREE_CELLS:
			return false
		var seen := {}
		var logs := 0
		var leaves := 0
		for entry in cells:
			if not entry is Dictionary or typeof(entry.get("cell")) != TYPE_VECTOR3I or typeof(entry.get("id")) != TYPE_INT:
				return false
			var p: Vector3i = entry.cell
			if not _valid_cell(p) or seen.has(p) or p.y < cell.y or p.y > cell.y + 9 or absi(p.x-cell.x)>3 or absi(p.z-cell.z)>3:
				return false
			if entry.id == CATALOG.LOG:
				logs += 1
			elif entry.id == CATALOG.LEAVES:
				leaves += 1
			else:
				return false
			seen[p] = entry.id
		return seen.get(cell,0) == CATALOG.LOG and logs >= 2 and logs <= STACK_LIMIT and leaves <= STACK_LIMIT and _counts(record) == _counts(previous)
	if record.get("kind", "edit") == "fall":
		if typeof(record.get("destination")) != TYPE_VECTOR3I:
			return false
		var dest: Vector3i = record.destination
		return CATALOG.has_gravity(before) and after == CATALOG.AIR and _valid_cell(dest) and dest.x == cell.x and dest.z == cell.z and dest.y < cell.y and _counts(record) == _counts(previous)
	if record.get("kind", "edit") == "ore_drop":
		return CATALOG.is_ore(before) and after == CATALOG.AIR and _counts(record) == _counts(previous)
	if record.get("kind", "edit") != "edit" or CATALOG.is_ore(before) or CATALOG.is_ore(after):
		return false
	return _rejection_for(previous, before, after).is_empty() and _counts(record) == _next_counts(previous, before, after)

func _valid_cell(cell: Vector3i) -> bool:
	return cell.x >= -1048576 and cell.x < 1048576 and cell.z >= -1048576 and cell.z < 1048576 and cell.y >= -64 and cell.y < 64

func _mark_lod_edit(cell: Vector3i) -> void:
	edited_lod_columns[Vector2i(floori(float(cell.x)/16.0),floori(float(cell.z)/16.0))]=true

func _track_gravity(record: Dictionary) -> void:
	if record.get("kind","")=="creator_edit":
		has_terrain_edits=true
		for entry in record.cells:
			var p:Vector3i=entry.cell
			_mark_lod_edit(p)
			gravity_candidates.erase(p)
			if CATALOG.has_gravity(entry.after):
				gravity_candidates[p]=true
			gravity_candidates[p+Vector3i.UP]=true
		return
	if record.get("kind","edit") in ["edit","fall","ore_drop","tree_fell"]:
		_mark_lod_edit(record.cell)
		if record.get("kind","edit")=="fall":
			_mark_lod_edit(record.destination)
		if record.get("kind","edit")=="tree_fell":
			for entry in record.cells:
				_mark_lod_edit(entry.cell)
	if record.get("kind","edit") in ["edit","fall","ore_drop","tree_fell"]:
		has_terrain_edits = true
	if str(record.get("kind","")).begins_with("rpg_") or record.get("kind","") in ["collect","prop_fell"]:
		return
	var cell: Vector3i = record.cell
	if record.get("kind", "") == "tree_fell":
		for entry in record.cells:
			var p: Vector3i = entry.cell
			gravity_candidates.erase(p)
			gravity_candidates[p + Vector3i.UP] = true
		return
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

func _track_drops(record: Dictionary) -> void:
	match record.get("kind", ""):
		"ore_drop":
			ore_drops[int(record.seq)] = {"cell": record.cell, "id": record.before}
		"prop_fell":
			harvested_props[record.cell] = true
			ore_drops[tree_drop_key(int(record.seq),0)] = {"cell":record.cell,"id":CATALOG.WOOD,"amount":4}
		"tree_fell":
			var wood := 0
			var leaves := 0
			for entry in record.cells:
				if entry.id == CATALOG.LOG:
					wood += 1
				else:
					leaves += 1
			# Negative keys cannot collide with the positive ore extraction sequence.
			ore_drops[tree_drop_key(int(record.seq), 0)] = {"cell":record.cell,"id":CATALOG.WOOD,"amount":wood}
			if leaves > 0:
				ore_drops[tree_drop_key(int(record.seq), 1)] = {"cell":record.cell,"id":CATALOG.LEAVES,"amount":leaves}
		"collect":
			ore_drops.erase(int(record.drop_id))

static func tree_drop_key(seq: int, part: int) -> int:
	return -(seq * 2 + part + 1)

func begin_tree_fell(cut: Vector3i, cells: Array) -> bool:
	if not pending.is_empty():
		return _fail("Previous edit is still saving")
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"tree_fell",
		"cell":cut,"before":CATALOG.LOG,"after":CATALOG.AIR,"cells":cells.duplicate(true),"counts":_counts(state)}
	if not _valid_transition(state, record):
		return _fail("Invalid tree felling intent")
	if not _write_new("pending.bin", record):
		return false
	pending = record
	return true

func begin_prop_fell(root: Vector3i) -> bool:
	if not pending.is_empty():
		return _fail("Previous edit is still saving")
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"prop_fell",
		"cell":root,"before":CATALOG.LOG,"after":CATALOG.LOG,"counts":_counts(state)}
	if not _valid_transition(state,record):
		return _fail("Invalid or already harvested prop")
	if not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func rpg_inventory() -> Dictionary:
	return RPG.inventory(_counts(state),rpg_extra)

func _track_rpg(record: Dictionary) -> void:
	var kind: String = record.get("kind","edit")
	if kind in ["edit","fall","ore_drop","tree_fell","creator_edit"]:
		var changed: Array[Vector3i]=[record.cell]
		if kind=="fall":
			changed.append(record.destination)
		if kind in ["tree_fell","creator_edit"]:
			for entry in record.cells:
				changed.append(entry.cell)
		for cell in changed:
			for y in range(3):
				rpg_explored.erase(cell-Vector3i.UP*y)
	if kind == "rpg_starter_quest":
		rpg_starter_stage=record.stage
		rpg_extra=record.extra.duplicate()
		if rpg_starter_stage==2:
			rpg_xp+=20
		return
	if kind == "rpg_quick":
		rpg_quick[record.slot]=record.item
		return
	if kind == "rpg_consume":
		rpg_extra=record.extra.duplicate()
		return
	if kind == "rpg_map":
		for tile in record.changes:
			if record.changes[tile]==0:
				rpg_explored.erase(tile)
			else:
				rpg_explored[tile]=record.changes[tile]
		return
	if kind == "rpg_position":
		rpg_position = record.position
		return
	if kind == "rpg_death":
		var carried := RPG.inventory(_counts(state),rpg_extra)
		# During replay state is set to the preceding record by open().
		for item in carried.keys():
			if int(carried[item])<=0:
				carried.erase(item)
		if not carried.is_empty():
			rpg_graves["grave_%d" % int(record.seq)] = {"position":record.position,"contents":carried,"bag_quality":rpg_bag_quality.duplicate(true),"rolls":rpg_best_rolls.duplicate(true)}
		rpg_extra.clear()
		rpg_bag_quality.clear()
		rpg_best_rolls.clear()
		rpg_last_roll.clear()
		rpg_last_improved = false
		for slot in rpg_equipment:
			rpg_equipment[slot] = "training_blade" if slot=="weapon" else ""
		rpg_position = null
		return
	if kind == "rpg_grave_take":
		var grave: Dictionary = rpg_graves[record.grave]
		var item: String = record.item
		rpg_extra = record.extra.duplicate()
		grave.contents[item] -= int(record.amount)
		if int(grave.contents[item])==0:
			grave.contents.erase(item)
			if grave.bag_quality.has(item):
				rpg_bag_quality[item] = grave.bag_quality[item]
			if grave.rolls.has(item):
				rpg_best_rolls[item] = grave.rolls[item].duplicate(true)
		if grave.contents.is_empty():
			rpg_graves.erase(record.grave)
		return
	if kind == "rpg_mastery":
		rpg_weapon_mastery[record.weapon] = mini(540,int(rpg_weapon_mastery.get(record.weapon,0))+int(record.amount))
		if record.amount==18:
			rpg_xp += 3
		return
	if kind == "rpg_craft":
		rpg_completed_recipes[record.recipe] = true
		rpg_extra = record.extra.duplicate()
		var result: String = RPG.RECIPES[record.recipe].result
		rpg_last_roll = record.get("roll",{}).duplicate(true)
		rpg_last_improved = not rpg_last_roll.is_empty() and RPG.QUALITY.is_upgrade(rpg_last_roll,rpg_best_rolls.get(result,{}))
		if rpg_last_improved:
			rpg_best_rolls[result] = rpg_last_roll.duplicate(true)
		if RPG.CARRY.is_bag(result):
			rpg_bag_quality[result] = record.bag_stars
		if RPG.TOOL_SLOTS.has(result):
			rpg_equipment[RPG.TOOL_SLOTS[result]] = result
		rpg_xp += 8
		return
	if kind == "rpg_equip":
		var item: String = record.item
		var slot: String = RPG.TOOL_SLOTS[item]
		rpg_equipment[slot] = ("training_blade" if slot=="weapon" else "") if rpg_equipment[slot] == item else item
		return
	if kind == "rpg_plant":
		rpg_extra = record.extra.duplicate()
		rpg_harvested_plants[Vector2i(record.cell.x,record.cell.z)] = true
		rpg_xp += 2*RPG.plant_amount()
		rpg_skills.foraging += 2*RPG.plant_amount()
		return
	if kind == "rpg_discard":
		rpg_extra = record.extra.duplicate()
		if int(rpg_extra.get(record.item,0)) == 0:
			rpg_best_rolls.erase(record.item)
			rpg_bag_quality.erase(record.item)
		return
	if kind == "rpg_claim":
		rpg_extra = record.extra.duplicate()
		var remaining := int(rpg_overflow.get("hide",0))-int(record.amount)
		if remaining > 0:
			rpg_overflow["hide"] = remaining
		else:
			rpg_overflow.erase("hide")
		return
	if kind == "rpg_kill":
		if record.has("encounter_id"):
			rpg_defeated_city[record.encounter_id] = true
		else:
			rpg_kills += 1
		if int(record.extra.get("hide",0)) == int(rpg_extra.get("hide",0)):
			rpg_overflow["hide"] = int(rpg_overflow.get("hide",0))+1
		rpg_extra = record.extra.duplicate()
		rpg_xp += 12 if record.get("reward_version",1)==2 else 10
		return
	var amount := 0
	var id: int = record.before
	if kind == "collect":
		# Called before the drop index is modified.
		amount = int(ore_drops.get(record.drop_id,{}).get("amount",1))
	elif kind == "edit" and int(record.after) == 0 and id != 0:
		amount = 1
	if amount > 0:
		rpg_xp += 2 * amount
		var skill := RPG.skill_for(id)
		rpg_skills[skill] = int(rpg_skills.get(skill,0))+2*amount

func begin_rpg_craft(id: String, quality: bool = false) -> bool:
	if not pending.is_empty():
		return _fail("Previous edit is still saving")
	var plan := RPG.craft_plan(id,_counts(state),rpg_extra,quality,rpg_bag(),rpg_bag_quality)
	if plan.is_empty():
		return _fail("Recipe unavailable, ingredients missing, bag full or tool already owned")
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_craft",
		"cell":Vector3i.ZERO,"before":0,"after":0,"recipe":id,"counts":plan.counts,"extra":plan.extra}
	var result: String = RPG.RECIPES[id].result
	if RPG.CARRY.is_bag(result):
		record["bag_stars"] = plan.bag_stars
	elif quality and RPG.QUALITY.is_gear(result):
		record["roll"] = RPG.QUALITY.roll_item(result)
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return _fail("Cannot record craft")
	pending = record
	return true

func begin_rpg_equip(item: String) -> bool:
	if not pending.is_empty():
		return _fail("Previous edit is still saving")
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_equip",
		"cell":Vector3i.ZERO,"before":0,"after":0,"item":item,"counts":_counts(state)}
	if not _valid_transition(state,record):
		return _fail("Tool not owned")
	if not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func begin_collect(drop_id: int) -> bool:
	if not pending.is_empty() or not ore_drops.has(drop_id):
		return _fail("Drop unavailable or another edit pending")
	var drop: Dictionary = ore_drops[drop_id]
	var counts := _counts(state)
	var id: int = drop.id
	var amount: int = drop.get("amount", 1)
	if amount <= 0 or counts[id] + amount > STACK_LIMIT:
		return _fail("Resource stack full")
	counts[id] += amount
	var record := {"version": VERSION, "seq": int(state.seq) + 1, "kind": "collect",
		"cell": drop.cell, "before": id, "after": id, "drop_id": drop_id, "counts": counts}
	if not _valid_transition(state, record) or not _write_new("pending.bin", record):
		return _fail("Cannot journal ore collection")
	pending = record
	return true

func begin(cell: Vector3i, before: int, after: int) -> bool:
	var reason := rejection(before, after)
	if not reason.is_empty():
		return _fail(reason)
	var record := {"version": VERSION, "seq": int(state.seq) + 1, "cell": cell,
		"before": before, "after": after, "counts": _next_counts(state, before, after)}
	if CATALOG.is_ore(before) and after == CATALOG.AIR:
		record["kind"] = "ore_drop"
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
	_track_rpg(pending)
	_track_gravity(pending)
	_track_drops(pending)
	state = pending
	pending = {}
	error = ""
	return true

func _discard_plan(snapshot: Dictionary,item: String,amount: int) -> Dictionary:
	if amount <= 0 or item in rpg_equipment.values():
		return {}
	var counts := _counts(snapshot)
	var extra := rpg_extra.duplicate()
	var material := RPG.material_id(item)
	if material != 0:
		if int(counts.get(material,0))<amount:
			return {}
		counts[material] -= amount
	elif item in RPG.EXTRA_IDS and int(extra.get(item,0))>=amount:
		extra[item] -= amount
	else:
		return {}
	return {"counts":counts,"extra":extra}

func begin_rpg_discard(item: String, amount: int) -> bool:
	if not pending.is_empty():
		return false
	var plan := _discard_plan(state,item,amount)
	if plan.is_empty():
		return false
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_discard","cell":Vector3i.ZERO,"before":0,"after":0,"item":item,"amount":amount,"counts":plan.counts,"extra":plan.extra}
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func begin_rpg_kill(encounter_id: String = "") -> bool:
	if not pending.is_empty():
		return false
	var extra := rpg_extra.duplicate()
	if rpg_can_fit("hide",1) and int(extra.get("hide",0))<STACK_LIMIT:
		extra["hide"] = int(extra.get("hide",0))+1
	extra["coins"] = int(extra.get("coins",0))+3
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_kill","reward_version":2,"cell":Vector3i.ZERO,"before":0,"after":0,"counts":_counts(state),"extra":extra}
	if not encounter_id.is_empty():
		record["encounter_id"] = encounter_id
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func _claim_plan(snapshot: Dictionary) -> Dictionary:
	var extra := rpg_extra.duplicate()
	var amount := mini(STACK_LIMIT-int(extra.get("hide",0)),RPG.CARRY.max_fit(RPG.inventory(_counts(snapshot),extra),"hide",int(rpg_overflow.get("hide",0)),rpg_bag(),rpg_bag_stars()))
	if amount <= 0:
		return {}
	extra["hide"] = int(extra.get("hide",0))+amount
	return {"extra":extra,"amount":amount}

func begin_rpg_claim() -> bool:
	if not pending.is_empty():
		return false
	var plan := _claim_plan(state)
	if plan.is_empty():
		return false
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_claim","cell":Vector3i.ZERO,"before":0,"after":0,"counts":_counts(state),"extra":plan.extra,"amount":plan.amount}
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func starter_objective() -> String:
	if not rpg_completed_recipes.has("spear") and not rpg_completed_recipes.has("iron_blade"):
		return "Gather wood and stone, then craft a spear at the workbench"
	if rpg_kills==0 and rpg_defeated_city.is_empty():
		return "Defeat a wild wolf or a goblin in the underground city"
	return "Starter quest finished: craft new gear, explore and survive"

func rpg_bag() -> String:
	return str(rpg_equipment.get("bag",""))

func rpg_bag_stars() -> int:
	return int(rpg_bag_quality.get(rpg_bag(),0))

func rpg_can_fit(item: String, amount: int) -> bool:
	return RPG.CARRY.can_fit(rpg_inventory(),item,amount,rpg_bag(),rpg_bag_stars())

func rpg_craft_plan(id: String) -> Dictionary:
	return RPG.craft_plan(id,_counts(state),rpg_extra,true,rpg_bag(),rpg_bag_quality)

func _plant_plan(snapshot: Dictionary, site: Vector2i) -> Dictionary:
	var item := RPG.plant_kind(site)
	if item.is_empty() or rpg_harvested_plants.has(site):
		return {}
	var extra := rpg_extra.duplicate()
	var amount := RPG.plant_amount()
	if int(extra.get(item,0))+amount>STACK_LIMIT or not RPG.CARRY.can_fit(RPG.inventory(_counts(snapshot),extra),item,amount,rpg_bag(),rpg_bag_stars()):
		return {}
	extra[item] = int(extra.get(item,0))+amount
	return {"extra":extra}

func begin_rpg_plant(site: Vector2i) -> bool:
	if not pending.is_empty():
		return false
	var plan := _plant_plan(state,site)
	if plan.is_empty():
		return false
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_plant","cell":Vector3i(site.x,0,site.y),"before":0,"after":0,"counts":_counts(state),"extra":plan.extra}
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func begin_rpg_mastery(weapon: String,amount: int) -> bool:
	if not pending.is_empty():
		return false
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":"rpg_mastery","cell":Vector3i.ZERO,"before":0,"after":0,"weapon":weapon,"amount":amount,"counts":_counts(state)}
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return false
	pending = record
	return true

func _valid_position(value: Variant) -> bool:
	return value is Vector3 and value.is_finite() and absf(value.x)<1048575 and absf(value.z)<1048575 and value.y>=-63.0 and value.y<63.0

func _empty_counts() -> Dictionary:
	var result := _initial_counts()
	for id in result:
		result[id] = 0
	return result

func _begin_player_record(kind: String, fields: Dictionary) -> bool:
	if not pending.is_empty():
		return _fail("Previous transaction pending")
	var record := {"version":VERSION,"seq":int(state.seq)+1,"kind":kind,"cell":Vector3i.ZERO,"before":0,"after":0,"counts":_counts(state)}
	record.merge(fields,true)
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return _fail("Invalid player transaction")
	pending = record
	return true

func begin_rpg_position(at: Vector3) -> bool:
	return _begin_player_record("rpg_position",{"position":at})

func begin_rpg_death(at: Vector3) -> bool:
	return _begin_player_record("rpg_death",{"position":at,"counts":_empty_counts(),"extra":{}})

func _grave_plan(snapshot: Dictionary,id: String,item: String) -> Dictionary:
	var grave: Dictionary = rpg_graves.get(id,{})
	var available: int = int(grave.get("contents",{}).get(item,0))
	if available<=0:
		return {}
	var counts := _counts(snapshot)
	var extra := rpg_extra.duplicate()
	var model := RPG.material_id(item)
	var existing: int = int(RPG.inventory(counts,extra).get(item,0))
	# One unique item per type. Keep the older item in the grave if
	# the player has crafted another; never overwrite quality metadata.
	if RPG.TOOL_SLOTS.has(item) and existing>0:
		return {}
	var amount := available if item=="coins" else mini(available,STACK_LIMIT-existing)
	amount = RPG.CARRY.max_fit(RPG.inventory(counts,extra),item,amount,rpg_bag(),rpg_bag_stars())
	if amount<=0:
		return {}
	if model!=0:
		counts[model] += amount
	elif item=="coins" or item in RPG.EXTRA_IDS:
		extra[item] = existing+amount
	else:
		return {}
	return {"counts":counts,"extra":extra,"amount":amount}

func begin_rpg_grave_take(id: String,item: String) -> bool:
	var plan := _grave_plan(state,id,item)
	if plan.is_empty():
		return false
	plan["grave"] = id
	plan["item"] = item
	return _begin_player_record("rpg_grave_take",plan)

func begin_rpg_map(changes: Dictionary) -> bool:
	return _begin_player_record("rpg_map",{"changes":changes.duplicate()})

func begin_rpg_quick(slot: String,item: String) -> bool:
	return _begin_player_record("rpg_quick",{"slot":slot,"item":item})

func begin_rpg_consume(item: String) -> bool:
	if not RPG.HEALING.has(item) or int(rpg_extra.get(item,0))<=0:
		return false
	var extra:=rpg_extra.duplicate()
	extra[item]-=1
	return _begin_player_record("rpg_consume",{"item":item,"extra":extra})

# The first quest recognizes existing journaled accomplishments, including
# players who explored before the quartermaster was introduced.
func starter_quest_ready() -> bool:
	return (rpg_completed_recipes.has("spear") or rpg_completed_recipes.has("iron_blade")) and (rpg_kills>0 or not rpg_defeated_city.is_empty())

func starter_quest_text() -> String:
	if rpg_starter_stage==0:
		return "Speak to the camp quartermaster (F)"
	if rpg_starter_stage==2:
		return "Outpost established. Explore, build and improve your gear."
	if starter_quest_ready():
		return "Return to the quartermaster for your reward"
	return starter_objective()

func _starter_quest_plan(action: String) -> Dictionary:
	var extra:=rpg_extra.duplicate()
	if action=="accept" and rpg_starter_stage==0:
		return {"stage":1,"extra":extra}
	if action=="claim" and rpg_starter_stage==1 and starter_quest_ready():
		extra["coins"]=int(extra.get("coins",0))+10
		return {"stage":2,"extra":extra}
	return {}

func begin_rpg_starter_quest(action: String) -> bool:
	var plan:=_starter_quest_plan(action)
	if plan.is_empty():
		return false
	plan["action"]=action
	return _begin_player_record("rpg_starter_quest",plan)

## Creator edits conserve inventory and award no drops/XP. The pending record
## owns every cell until the native save tracker completes.
func begin_creator_edit(cells:Array)->bool:
	if not pending.is_empty() or cells.is_empty() or cells.size()>MAX_CREATOR_CELLS or not cells[0] is Dictionary:
		return false
	var record:Dictionary={"version":VERSION,"seq":int(state.seq)+1,"kind":"creator_edit","cell":cells[0].get("cell"),"before":0,"after":0,"counts":_counts(state),"cells":cells.duplicate(true)}
	if not _valid_transition(state,record) or not _write_new("pending.bin",record):
		return false
	pending=record
	return true
