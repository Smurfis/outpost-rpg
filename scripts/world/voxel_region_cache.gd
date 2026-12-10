extends RefCounted
## Main-thread regional edit cache. Immutable page hashes belong to the
## pending checkpoint; publishing the inventory manifest remains the only
## commit point. Never evict an edit until its page write has succeeded.
const PAGES=preload("res://scripts/world/voxel_region_pages.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const MAX_RESIDENT:int=64
var directory:String=""
var store:STORE
var references:Dictionary={}
var resident:Dictionary={}
var dirty:Dictionary={}

static func _key(rx:int,rz:int)->String:
	return "%d:%d" % [rx,rz]

func configure(path:String,owner:STORE,manifest:Variant=null)->bool:
	if store!=null or not path.begins_with("user://") or owner==null: return false
	var root:String=path+".regions"
	var initial:Dictionary
	if manifest==null:
		initial=PROGRESS._write_region_manifest(root,owner.serialise_edits())
	else:
		if PROGRESS._read_region_manifest(root,manifest,false).is_empty(): return false
		initial=manifest
	if initial.is_empty(): return false
	for row:Array in initial.pages:
		references[_key(int(row[0]),int(row[1]))]=row.duplicate()
	# No physical sections may be published before cache configuration.
	if not owner.load_edits([]): return false
	directory=root
	store=owner
	return true

func _ensure(rx:int,rz:int)->bool:
	if store==null or not PAGES._valid_region(rx,rz): return false
	var key:String=_key(rx,rz)
	if resident.has(key): return true
	if resident.size()>=MAX_RESIDENT: return false
	var records:Array=[]
	if references.has(key):
		var page:Dictionary=PAGES.load_page(directory,rx,rz,references[key][2])
		if page.is_empty(): return false
		records=page.records
	if not store.replace_region_edits(rx,rz,records): return false
	resident[key]=[rx,rz]
	return true

func ensure_sections(sections:Array)->bool:
	for section:Array in sections:
		var region:Array=PAGES.region_for_section(section[0],section[2])
		if not _ensure(region[0],region[1]): return false
	return true

func mark_cell(x:int,z:int)->void:
	var region:Array=PAGES.region_for_section(STORE.section_coord(x),STORE.section_coord(z))
	var key:String=_key(region[0],region[1])
	# Edits must have been admitted by the physical streamer beforehand.
	assert(resident.has(key))
	dirty[key]=true

func _flush(key:String)->bool:
	if not dirty.has(key): return true
	var region:Array=resident[key]
	var records:Array=store.serialise_region_edits(region[0],region[1])
	if records.is_empty():
		references.erase(key)
	else:
		if not references.has(key) and references.size()>=PROGRESS.MAX_REGION_PAGES: return false
		var digest:String=PAGES.save_page(directory,region[0],region[1],records)
		if digest.is_empty(): return false
		references[key]=[str(region[0]),str(region[1]),digest]
	dirty.erase(key)
	return true

# Retain every visible section and its six culling neighbours. If a write
# fails, keep that region in memory; future admission stops at the cap.
func retain_sections(sections:Array)->bool:
	if store==null: return false
	var keep:Dictionary={}
	for section:Array in sections:
		var region:Array=PAGES.region_for_section(section[0],section[2])
		keep[_key(region[0],region[1])]=true
	var ok:bool=true
	for key:String in resident.keys():
		if keep.has(key): continue
		if not _flush(key):
			ok=false
			continue
		var region:Array=resident[key]
		if not store.replace_region_edits(region[0],region[1],[]):
			ok=false
			continue
		resident.erase(key)
	return ok

func checkpoint_manifest()->Dictionary:
	if store==null: return {}
	for key:String in dirty.keys():
		if not _flush(key): return {}
	var keys:Array=references.keys()
	keys.sort()
	var pages:Array=[]
	for key:String in keys: pages.append(references[key].duplicate())
	return {"version":"1","pages":pages}

## Read-only conflict check including non-resident immutable pages.
## Do not admit/flush/evict unrelated edit regions during renewal preflight.
func columns_edit_free(columns:Dictionary)->bool:
	if store==null: return false
	var regions:Dictionary={}
	for col:Variant in columns:
		if not col is Vector2i: return false
		var region:Array=PAGES.region_for_section(col.x,col.y)
		regions[_key(region[0],region[1])]=region
	for row:Array in store.serialise_edits():
		if columns.has(Vector2i(row[0],row[2])): return false
	for key:String in regions:
		if resident.has(key) or not references.has(key): continue
		var region:Array=regions[key]
		var page:=PAGES.load_page(directory,region[0],region[1],references[key][2])
		if page.is_empty(): return false
		for row:Array in page.records:
			if columns.has(Vector2i(row[0],row[2])): return false
	return true
