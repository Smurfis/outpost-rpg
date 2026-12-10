extends RefCounted
## Continental inventory, progression and terrain share one checkpoint.
const PAGES=preload("res://scripts/world/voxel_region_pages.gd")
const MAX_REGION_PAGES:int=16384
const RESERVATIONS=preload("res://scripts/world/island_ownership_reservations.gd")
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")

# Publish new immutable edit pages before committing the inventory manifest.
# Never modify a page referenced by the existing main or backup checkpoint.
static func _write_region_manifest(directory:String,records:Variant)->Dictionary:
	if not records is Array: return {}
	var groups:Dictionary={}
	for row in records:
		if not row is Array or row.size()!=5: return {}
		for value in row:
			if not value is int: return {}
		var region:Array=PAGES.region_for_section(row[0],row[2])
		if not PAGES._valid_region(region[0],region[1]): return {}
		var key:String="%d:%d" % region
		if not groups.has(key): groups[key]={"region":region,"records":[]}
		groups[key].records.append(row)
		if groups.size()>MAX_REGION_PAGES: return {}
	var keys:Array=groups.keys()
	keys.sort()
	var pages:Array=[]
	for key:String in keys:
		var group:Dictionary=groups[key]
		var region:Array=group.region
		var digest:String=PAGES.save_page(directory,region[0],region[1],group.records)
		if digest.is_empty(): return {}
		pages.append([str(region[0]),str(region[1]),digest])
	return {"version":"1","pages":pages}

static func _read_region_manifest(directory:String,manifest:Variant,expand:bool=true)->Dictionary:
	if not manifest is Dictionary or manifest.get("version")!="1" or not manifest.get("pages") is Array: return {}
	var pages:Array=manifest.pages
	if pages.size()>MAX_REGION_PAGES: return {}
	var seen:Dictionary={}
	var records:Array=[]
	for row in pages:
		if not row is Array or row.size()!=3: return {}
		for value in row:
			if not value is String: return {}
		for axis in range(2):
			if row[axis].length()>16 or not row[axis].is_valid_int() or str(int(row[axis]))!=row[axis]: return {}
		var rx:int=int(row[0])
		var rz:int=int(row[1])
		var key:String="%d:%d" % [rx,rz]
		if seen.has(key): return {}
		seen[key]=true
		var page:Dictionary=PAGES.load_page(directory,rx,rz,row[2])
		if page.is_empty(): return {}
		if expand: records.append_array(page.records)
	return {"records":records}

static func _read(path:String,directory:String,expand:bool=true)->Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parser:=JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path))!=OK: return {}
	var raw:Variant=parser.data
	if not raw is Dictionary or int(raw.get("version",0)) not in [2,3,4,5,6] or not raw.get("inventory") is Dictionary: return {}
	if int(raw.version)==6:
		# Validate every referenced page before admitting inventory or edits.
		if raw.has("player_voxel_edits"): return {}
		var decoded:Dictionary=_read_region_manifest(directory,raw.get("player_voxel_region_manifest"),expand)
		if decoded.is_empty(): return {}
		# Legacy in-memory interface; no existing game caller reads disk v6.
		if expand: raw["player_voxel_edits"]=decoded.records
		raw["version"]=5
	return raw

# For the first live footprint, the intent contains the exact regional
# checkpoint, including inventory and immutable edit-page references.
# The marker binds the committed owner to those bytes. After commitment
# ordinary checkpoints continue to advance independently of the intent.
static func _publish_bytes(path:String, payload:String) -> bool:
	var temp := path+".writing"
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file == null: return false
	file.store_string(payload)
	file.flush()
	file.close()
	if FileAccess.get_file_as_string(temp) != payload: return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path)) == OK

# CODEX REVIEW: detect extensions even if the first-owner anchor is missing.
# Keep .writing temporary files outside the durable decision set.
static func extension_files(path:String)->PackedStringArray:
	var found:=PackedStringArray()
	var absolute:=ProjectSettings.globalize_path(path)
	var directory:=DirAccess.open(absolute.get_base_dir())
	if directory==null: return found
	var prefix:=absolute.get_file()+".owner.add."
	for name:String in directory.get_files():
		if name.begins_with(prefix) and (name.ends_with(".intent") or name.ends_with(".commit")):
			found.append(name.trim_prefix(prefix))
	return found

static func ownership_pending_or_committed(path:String) -> bool:
	return FileAccess.file_exists(path+".owner.intent") or FileAccess.file_exists(path+".owner.commit") or not extension_files(path).is_empty()

static func _unanchored_multi_owner(raw:Dictionary)->bool:
	var owner:Variant=raw.get("island_ownership")
	return owner is Dictionary and (owner.get("version")==3 or (owner.get("version")==2 and owner.get("areas",[]) is Array and owner.areas.size()>1))

# Dynamic load avoids a static preload cycle: transition store uses our
# existing byte publication and page-validation helpers.
static func _transition_store()->Variant:
	return load("res://scripts/world/island_owner_transition_store.gd")

static func _disk_has_multi_owner(path:String)->bool:
	if not FileAccess.file_exists(path): return false
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return raw is Dictionary and _unanchored_multi_owner(raw)

static func _recover_owner(path:String) -> Dictionary:
	var intent := path+".owner.intent"
	if not FileAccess.file_exists(intent): return {}
	var raw := FileAccess.get_file_as_string(intent)
	var parser := JSON.new()
	if parser.parse(raw) != OK: return {}
	var envelope: Variant = parser.data
	if not envelope is Dictionary or envelope.get("version") != 1 or not envelope.get("checkpoint") is String: return {}
	var payload: String = envelope.checkpoint
	if envelope.get("digest") != payload.sha256_text(): return {}
	var checkpoint: Variant = JSON.parse_string(payload)
	if not checkpoint is Dictionary or checkpoint.get("version") != 6: return {}
	var record: Variant = checkpoint.get("island_ownership")
	var decoder = preload("res://scripts/world/island_ownership_reservations.gd")
	if not decoder.decode(record).ok or record.version != 2 or record.areas.size() != 1: return {}
	var marker := path+".owner.commit"
	if FileAccess.file_exists(marker):
		if FileAccess.get_file_as_string(marker) != raw.sha256_text(): return {}
		return record
	if _read_region_manifest(path+".regions",checkpoint.get("player_voxel_region_manifest"),false).is_empty() or not checkpoint.get("inventory") is Dictionary: return {}
	for destination in [path+".bak",path]:
		if not _publish_bytes(destination,payload): return {}
	if not _publish_bytes(marker,raw.sha256_text()): return {}
	return record

static func load_progress(path:String,expand:bool=true)->Dictionary:
	# Extended slots must ALWAYS recover via their chain, even when
	# the development activation flag is absent. Never downgrade a save.
	if not extension_files(path).is_empty():
		var transitions:Variant=_transition_store()
		return transitions.load_matching(path,expand) if transitions!=null else {}
	# A readable reservation must not be discarded even when its pages fail.
	if _disk_has_multi_owner(path) or _disk_has_multi_owner(path+".bak"): return {}
	var directory:String=path+".regions"
	var main:=_read(path,directory,expand)
	if ownership_pending_or_committed(path):
		var record := _recover_owner(path)
		if record.is_empty(): return {}
		main = _read(path,directory,expand)
		if main.get("island_ownership") == record: return main
		var backup := _read(path+".bak",directory,expand)
		if backup.get("island_ownership") == record: return backup
		return {}
	var backup:=_read(path+".bak",directory,expand)
	if _unanchored_multi_owner(main) or _unanchored_multi_owner(backup): return {}
	if not main.is_empty(): return main
	return backup

## Shared regional payload creation. All references are checked before
## publishing either an ordinary save or an owner extension.
static func _regional_payload(path:String,data:Dictionary)->Dictionary:
	var directory:=path+".regions"
	var manifest:Dictionary={}
	if data.has("player_voxel_region_manifest") and not data.has("player_voxel_edits"):
		var proposed:Variant=data.player_voxel_region_manifest
		if not _read_region_manifest(directory,proposed,false).is_empty(): manifest=proposed
	else: manifest=_write_region_manifest(directory,data.get("player_voxel_edits"))
	if manifest.is_empty(): return {}
	var result:=data.duplicate()
	result.erase("player_voxel_edits")
	result["player_voxel_region_manifest"]=manifest
	result["version"]=6
	return result

## Exclusive public save entry point for owner extensions. The caller
## explicitly requests acquisition; ordinary gameplay can only save the
## committed owner set. No environment gate may prevent existing slots
## from saving/recovering their already committed identity.
static func _save_extended(path:String,data:Dictionary,acquire_owner:bool,scope_source=null,scope_binding:Dictionary={})->bool:
	var transitions:Variant=_transition_store()
	if transitions==null: return false
	var ledger:Dictionary=transitions.recover(path)
	if ledger.is_empty(): return false
	var next:=LEDGER.from_record(data.get("island_ownership"))
	if next.is_empty(): return false
	if acquire_owner:
		if OS.get_environment("OUTPOST_MULTI_OWNER_ACQUIRE")!="1" or not LEDGER.transition_valid(ledger,next): return false
		if ledger.version==LEDGER.REGIONAL_VERSION:
			var regional=preload("res://scripts/world/island_regional_topology.gd")
			if not regional.matches_record(scope_source,LEDGER.to_record(ledger),scope_binding) or not regional.matches_record(scope_source,LEDGER.to_record(next),scope_binding): return false
	elif LEDGER.digest(ledger)!=LEDGER.digest(next): return false
	var payload:=_regional_payload(path,data)
	if payload.is_empty() or not payload.get("inventory") is Dictionary: return false
	payload["island_ownership"]=LEDGER.to_record(next)
	var bytes:=JSON.stringify(payload)
	if acquire_owner:
		var result:Dictionary=transitions.acquire(path,ledger,bytes)
		return bool(result.get("ok",false))
	return transitions.save_matching(path,bytes)

## Explicit opt-in migration, only at validated startup before any live
## native publication. Existing scoped slots always recover without flag.
static func migrate_regional_owner(path:String,record:Dictionary,source,binding:Dictionary)->Dictionary:
	if OS.get_environment("OUTPOST_REGIONAL_OWNER_MIGRATION")!="1" or not path.begins_with("user://"): return {}
	var transitions:Variant=_transition_store()
	return transitions.migrate_scope(path,record,source,binding) if transitions!=null else {}

static func save_progress(path:String,data:Dictionary,regional:bool=false, acquire_owner:bool=false,scope_source=null,scope_binding:Dictionary={})->bool:
	if not path.begins_with("user://"): return false
	if not extension_files(path).is_empty() or (acquire_owner and ownership_pending_or_committed(path)):
		return _save_extended(path,data,acquire_owner,scope_source,scope_binding)
	if _unanchored_multi_owner(data) or _disk_has_multi_owner(path) or _disk_has_multi_owner(path+".bak"): return false
	var directory:String=path+".regions"
	var main:=_read(path,directory,false)
	var backup:=_read(path+".bak",directory,false)
	if (FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")) and main.is_empty() and backup.is_empty(): return false
	if _unanchored_multi_owner(main) or _unanchored_multi_owner(backup): return false
	if ownership_pending_or_committed(path):
		var owner := _recover_owner(path)
		if owner.is_empty() or owner != JSON.parse_string(JSON.stringify(data.get("island_ownership"))): return false
		main = _read(path,directory,false)
		backup = _read(path+".bak",directory,false)
		if main.get("island_ownership") != owner:
			if backup.get("island_ownership") != owner: return false
			main = {}
	var payload_data:Dictionary=data.duplicate()
	# Once migrated, never silently downgrade a valid regional checkpoint.
	if regional or main.has("player_voxel_region_manifest") or backup.has("player_voxel_region_manifest"):
		payload_data=_regional_payload(path,data)
		if payload_data.is_empty(): return false
	var absolute := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())!=OK: return false
	var temp := path+".tmp"
	var payload := JSON.stringify(payload_data)
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file==null: return false
	file.store_string(payload)
	file.flush()
	file.close()
	# Read back the exact bytes; do not depend on backend-specific
	# FileAccess.get_error() semantics after flushing a write-only file.
	if FileAccess.get_file_as_string(temp)!=payload or _read(temp,directory,false).is_empty():
		push_warning("Continental checkpoint temporary file verification failed")
		return false
	# The immutable intent rename is the point of no return. Startup can
	# complete either checkpoint write even if both old saves disappear.
	var owner: Variant = payload_data.get("island_ownership")
	if acquire_owner and not ownership_pending_or_committed(path):
		if not owner is Dictionary or owner.get("version") != 2 or main.has("island_ownership") or backup.has("island_ownership"): return false
		if owner.get("areas",[]).size() != 1 or payload_data.get("version") != 6 or not preload("res://scripts/world/island_ownership_reservations.gd").decode(owner).ok: return false
		var intent := JSON.stringify({"version":1,"checkpoint":payload,"digest":payload.sha256_text()})
		if not _publish_bytes(path+".owner.intent",intent): return false
		return not _recover_owner(path).is_empty()
	# Refresh backup only from a readable main. Never replace a valid
	# backup with a corrupt main. Keep all operations in one directory.
	if not main.is_empty():
		var backup_temp := path+".bak.tmp"
		if DirAccess.copy_absolute(absolute,ProjectSettings.globalize_path(backup_temp))!=OK: return false
		if _read(backup_temp,directory,false).is_empty(): return false
		var backup_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(backup_temp),absolute+".bak")
		if backup_error!=OK:
			push_warning("Continental checkpoint backup rename failed: %s" % error_string(backup_error))
			return false
	var replace_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),absolute)
	if replace_error!=OK:
		push_warning("Continental checkpoint replacement failed: %s" % error_string(replace_error))
		return false
	return true
