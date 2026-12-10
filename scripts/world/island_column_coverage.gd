extends RefCounted
## Build the bounded residency catalogue from the existing archipelago
## source and its admitted immutable edit pages. No new terrain source.
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const ISLAND=preload("res://scripts/world/fractal_archipelago_data.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const HEADROOM:=20 # existing surface+16 construction bound, plus actor head/halo
const MIN_SECTION:=-7
const MAX_SECTION:=6

## CODEX REVIEW: catalogue generation is bounded to the existing island
## ownership limits. Cache immutable natural heights, not stale edit spans.
## Sample per-column maximum exactly rather than using corner approximations.
## This must run before actor admission; extension of an active catalogue
## requires separate coordination with the durable acquisition transaction.
static func build(source,ledger:Variant,edits:Array)->Dictionary:
	var clean:=LEDGER.decode(ledger)
	if clean.is_empty() or source==null: return {}
	var spans:Dictionary={}
	var areas:Dictionary={}
	for row:Array in clean.areas:
		var area:=Rect2i(int(row[0]),int(row[1]),48,48)
		var area_key:=LEDGER.area_key(area)
		areas[area_key]=[]
		for z:int in range(area.position.y,area.end.y,STORE.SIZE):
			for x:int in range(area.position.x,area.end.x,STORE.SIZE):
				var maximum:int=ISLAND.BEDROCK
				for dz:int in range(STORE.SIZE):
					for dx:int in range(STORE.SIZE):
						maximum=maxi(maximum,int(source.height_at(x+dx,z+dz)))
				var col:=Vector2i(STORE.section_coord(x),STORE.section_coord(z))
				spans[col]={"area":area_key,"low":STORE.section_coord(ISLAND.BEDROCK),"high":STORE.section_coord(maximum+HEADROOM)}
	# All records originate in the admitted region cache. Include saved
	# construction/excavation even beyond the natural vertical span.
	for row:Variant in edits:
		if not row is Array or row.size()!=5: return {}
		for value:Variant in row:
			if not value is int: return {}
		var col:=Vector2i(row[0],row[2])
		if not spans.has(col): continue
		var span:Dictionary=spans[col]
		span.low=mini(int(span.low),int(row[1])-1)
		span.high=maxi(int(span.high),int(row[1])+1)
	# Physical wall height matches original +/-128 barrier; keep spans
	# strictly within that envelope until a larger tested policy exists.
	for col:Vector2i in spans:
		var span:Dictionary=spans[col]
		if int(span.low)<MIN_SECTION or int(span.high)>MAX_SECTION or int(span.high)<int(span.low): return {}
		for y:int in range(int(span.low),int(span.high)+1):
			areas[span.area].append(Vector3i(col.x,y,col.y))
	return areas

static func from_stream(stream:STREAM,ledger:Variant)->Dictionary:
	if not is_instance_valid(stream) or not stream.initialized or stream.region_cache==null or stream.island_topology_binding.is_empty() or not stream.island_topology_current(): return {}
	var clean:=LEDGER.decode(ledger)
	if clean.is_empty(): return {}
	var source=stream.streamer.world.island_source
	if source==null: return {}
	var record:=LEDGER.to_record(clean)
	if not preload("res://scripts/world/island_regional_topology.gd").matches_record(source,record,stream.island_topology_binding): return {}
	# Admit the complete horizontal area plus its face halo before reading
	# the edit catalogue. Cache is bounded; failure keeps everything closed.
	var sections:Array=[]
	for row:Array in clean.areas:
		var first:=Vector2i(STORE.section_coord(int(row[0])),STORE.section_coord(int(row[1])))
		for z:int in range(first.y-1,first.y+4):
			for x:int in range(first.x-1,first.x+4):
				sections.append([x,0,z])
	if not stream.region_cache.ensure_sections(sections): return {}
	return build(source,clean,stream.streamer.world.voxels.serialise_edits())
