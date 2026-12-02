extends RefCounted
## Continental inventory, progression and terrain share one checkpoint.
const PAGES=preload("res://scripts/world/voxel_region_pages.gd")
const MAX_REGION_PAGES:int=16384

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

static func load_progress(path:String,expand:bool=true)->Dictionary:
	var directory:String=path+".regions"
	var main:=_read(path,directory,expand)
	if not main.is_empty(): return main
	return _read(path+".bak",directory,expand)

static func save_progress(path:String,data:Dictionary,regional:bool=false)->bool:
	if not path.begins_with("user://"): return false
	var directory:String=path+".regions"
	var main:=_read(path,directory,false)
	var backup:=_read(path+".bak",directory,false)
	if (FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")) and main.is_empty() and backup.is_empty(): return false
	var payload_data:Dictionary=data.duplicate()
	# Once migrated, never silently downgrade a valid regional checkpoint.
	if regional or main.has("player_voxel_region_manifest") or backup.has("player_voxel_region_manifest"):
		var manifest:Dictionary={}
		if data.has("player_voxel_region_manifest") and not data.has("player_voxel_edits"):
			var proposed:Variant=data.player_voxel_region_manifest
			if not _read_region_manifest(directory,proposed,false).is_empty(): manifest=proposed
		else: manifest=_write_region_manifest(directory,data.get("player_voxel_edits"))
		if manifest.is_empty(): return false
		payload_data.erase("player_voxel_edits")
		payload_data["player_voxel_region_manifest"]=manifest
		payload_data["version"]=6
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
