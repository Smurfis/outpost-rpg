extends RefCounted
## Immutable, content-addressed pages for future region-paged RPG checkpoints.
## A region covers 16 x 16 horizontal voxel sections (256 x 256 blocks).
## Callers must supply a save-slot-specific directory and publish the manifest
## only after all referenced pages have been written successfully. Existing
## monolithic saves are not read or modified by this foundation.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const COORDS=preload("res://scripts/world/logical_world_coordinates.gd")
const MAX_BYTES:int=32*1024*1024

# GDScript constant folding rejects a negative left operand for >>.
# Floor division of signed addresses must also round toward negative infinity.
static func _floor_shift(value:int,bits:int)->int:
	if value>=0: return value>>bits
	return -((-(value+1))>>bits)-1

static func _valid_region(rx:int,rz:int)->bool:
	var minimum:int=_floor_shift(-COORDS.LIMIT,8)
	var maximum:int=COORDS.LIMIT>>8
	return rx>=minimum and rx<=maximum and rz>=minimum and rz<=maximum

static func region_for_section(sx:int,sz:int)->Array:
	return [_floor_shift(sx,4),_floor_shift(sz,4)]

static func _valid_record(row:Variant,rx:int,rz:int)->bool:
	if not row is Array or row.size()!=5: return false
	for value in row:
		if not value is int: return false
	var minimum:int=_floor_shift(-COORDS.LIMIT,4)
	var maximum:int=COORDS.LIMIT>>4
	for axis in range(3):
		if row[axis]<minimum or row[axis]>maximum: return false
	return _floor_shift(row[0],4)==rx and _floor_shift(row[2],4)==rz and row[3]>=0 and row[3]<STORE.VOLUME and row[4]>=0 and row[4]<=255

static func _canonical_rows(records:Array,rx:int,rz:int)->Dictionary:
	if not _valid_region(rx,rz): return {}
	var seen:Dictionary={}
	var sorted:Array=[]
	for row in records:
		if not _valid_record(row,rx,rz): return {}
		var key:String="%d:%d:%d:%d" % [row[0],row[1],row[2],row[3]]
		if seen.has(key): return {}
		seen[key]=true
		sorted.append(row.duplicate())
	sorted.sort_custom(func(a:Array,b:Array)->bool:
		for axis in range(4):
			if a[axis]!=b[axis]: return a[axis]<b[axis]
		return false)
	var encoded:Array=[]
	for row in sorted:
		# JSON parsers need not preserve 64-bit numeric precision.
		encoded.append([str(row[0]),str(row[1]),str(row[2]),str(row[3]),str(row[4])])
	return {"version":"1","region":[str(rx),str(rz)],"records":encoded}

static func _valid_root(directory:String)->bool:
	return directory.begins_with("user://") and directory.length()>7 and not directory.contains("..") and not directory.contains("\\")

static func _valid_hash(digest:String)->bool:
	if digest.length()!=64: return false
	for index in range(digest.length()):
		if not "0123456789abcdef".contains(digest.substr(index,1)): return false
	return true

static func _page_path(directory:String,rx:int,rz:int,digest:String)->String:
	return directory.path_join("%d_%d" % [rx,rz]).path_join(digest+".json")

## A successful save returns the immutable page hash; failure returns "".
## An empty edit set is a valid page, distinct from a missing/corrupt page.
static func save_page(directory:String,rx:int,rz:int,records:Array)->String:
	if not _valid_root(directory): return ""
	var data:Dictionary=_canonical_rows(records,rx,rz)
	if data.is_empty(): return ""
	var payload:String=JSON.stringify(data)
	if payload.to_utf8_buffer().size()>MAX_BYTES: return ""
	var digest:String=payload.sha256_text()
	var path:String=_page_path(directory,rx,rz,digest)
	var absolute:String=ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())!=OK: return ""
	if FileAccess.file_exists(path):
		return digest if not load_page(directory,rx,rz,digest).is_empty() else ""
	var temporary:String=path+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null: return ""
	file.store_string(payload)
	file.flush()
	file.close()
	if FileAccess.get_file_as_string(temporary)!=payload: return ""
	# The old manifest still references its old immutable pages if this fails.
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),absolute)!=OK: return ""
	return digest if not load_page(directory,rx,rz,digest).is_empty() else ""

## {} means absent, corrupt or invalid. {"records": []} means valid empty.
static func load_page(directory:String,rx:int,rz:int,digest:String)->Dictionary:
	if not _valid_root(directory) or not _valid_region(rx,rz) or not _valid_hash(digest): return {}
	var file:=FileAccess.open(_page_path(directory,rx,rz,digest),FileAccess.READ)
	if file==null: return {}
	if file.get_length()>MAX_BYTES:
		file.close()
		return {}
	var payload:String=file.get_as_text()
	file.close()
	if payload.sha256_text()!=digest: return {}
	var parser:=JSON.new()
	if parser.parse(payload)!=OK or not parser.data is Dictionary: return {}
	var data:Dictionary=parser.data
	if data.get("version")!="1" or data.get("region")!=[str(rx),str(rz)] or not data.get("records") is Array: return {}
	var records:Array=[]
	for raw in data["records"]:
		if not raw is Array or raw.size()!=5: return {}
		var row:Array=[]
		for value in raw:
			if not value is String or value.length()>16 or not value.is_valid_int() or str(int(value))!=value: return {}
			row.append(int(value))
		records.append(row)
	var canonical:Dictionary=_canonical_rows(records,rx,rz)
	if canonical.is_empty() or JSON.stringify(canonical)!=payload: return {}
	return {"records":records}
