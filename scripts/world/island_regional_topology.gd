extends RefCounted
## Versioned regional SOURCE identity for future durable owner migration.
## Not a replacement ledger, owner, generated occupancy, or edit journal.
## Every owned column and the full one-section generation/mesh apron is
## included; no dependency on the unrelated renewable mine's cycle.
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const ISLAND=preload("res://scripts/world/fractal_archipelago_data.gd")
const VERSION:=1
const CAVE_VERSION:=2
const CAVE_KIND:="dry_natural_cave"
const APRON:=STORE.SIZE
const AREA_SIZE:=48

static func _valid_area(area:Rect2i)->bool:
	return area.size==Vector2i(AREA_SIZE,AREA_SIZE) and posmod(area.position.x,AREA_SIZE)==0 and posmod(area.position.y,AREA_SIZE)==0 and area.position.x>=-384 and area.position.y>=-384 and area.end.x<=384 and area.end.y<=384 and not area.intersects(Rect2i(-96,-96,192,192))

## Fixed, signed coordinates, exact column bitset as decimal STRING (JSON
## numbers cannot losslessly encode every 63-bit column), original atlas
## metadata and explicit cave floor/ceiling identity. No mutable scene refs.
## This receipt is intentionally built off the hot path.
static func describe(source,area:Rect2i)->Dictionary:
	if source==null or not _valid_area(area) or source.seed!=RES.WORLD_SEED or not source.expanded: return {}
	var padded:=area.grow(APRON)
	var rows:Array=[]
	for z:int in range(padded.position.y,padded.end.y):
		for x:int in range(padded.position.x,padded.end.x):
			# The mixed mainland source owns columns beyond the island
			# boundary; do not pretend they have island atlas identity.
			if x< -384 or x>=384 or z< -384 or z>=384: continue
			var floor_y:int=source.caves.floor_at(x,z)
			var ceiling:int=source.caves.ceiling_at(x,z,floor_y) if source.caves.has_cave(x,z) else floor_y
			rows.append([x,z,str(source.solid_column(x,z)),int(source.height_at(x,z)),int(source.top_tile(x,z)),floor_y,ceiling])
	var identity:Array=[VERSION,RES.REGISTRY.GENERATOR_VERSION,source.seed,source.expanded,AREA_SIZE,APRON,area.position.x,area.position.y,ISLAND.BEDROCK,ISLAND.SEA_LEVEL,rows]
	return {"version":VERSION,"generator_version":RES.REGISTRY.GENERATOR_VERSION,"world_seed":source.seed,"area":[area.position.x,area.position.y],"apron":APRON,"digest":JSON.stringify(identity).sha256_text()}

static func _is_digest(value:Variant)->bool:
	if not value is String or value.length()!=64: return false
	for ch in value:
		if ch not in "0123456789abcdef": return false
	return true

static func decode(raw:Variant)->Dictionary:
	if not raw is Dictionary or not RES._integer(raw.get("version")) or int(raw.version) not in [VERSION,CAVE_VERSION]: return {}
	if int(raw.version)==VERSION and raw.size()!=6: return {}
	if int(raw.version)==CAVE_VERSION and (raw.size()!=7 or raw.get("kind")!=CAVE_KIND): return {}
	if not RES._integer(raw.get("generator_version")) or int(raw.generator_version)!=RES.REGISTRY.GENERATOR_VERSION or not RES._integer(raw.get("world_seed")) or int(raw.world_seed)!=RES.WORLD_SEED or not RES._integer(raw.get("apron")) or int(raw.apron)!=APRON or not _is_digest(raw.get("digest")): return {}
	if not raw.get("area") is Array or raw.area.size()!=2 or not RES._integer(raw.area[0]) or not RES._integer(raw.area[1]): return {}
	var area:=Rect2i(int(raw.area[0]),int(raw.area[1]),AREA_SIZE,AREA_SIZE)
	if not _valid_area(area): return {}
	var clean:Dictionary={"version":int(raw.version),"generator_version":RES.REGISTRY.GENERATOR_VERSION,"world_seed":RES.WORLD_SEED,"area":[area.position.x,area.position.y],"apron":APRON,"digest":raw.digest}
	if clean.version==CAVE_VERSION: clean["kind"]=CAVE_KIND
	return clean

static func matches(source,receipt:Variant)->bool:
	var clean:=decode(receipt)
	if clean.is_empty(): return false
	var area:=Rect2i(int(clean.area[0]),int(clean.area[1]),AREA_SIZE,AREA_SIZE)
	return (describe_cave(source,area) if clean.version==CAVE_VERSION else describe(source,area))==clean

## A cave receipt is a distinct policy, not an extra name for a surface
## proof. Same original source bytes plus a domain-separated policy digest.
## Private workers have ceiling spans, not natural encounter metadata.
## Check every original cave in the protected apron; never admit wet
## or insufficiently supported passages into this first dry policy.
static func describe_cave(source,area:Rect2i)->Dictionary:
	if source==null or not _valid_area(area) or source.caves.natural==null: return {}
	var padded:=area.grow(APRON)
	var natural_count:=0
	for cell:Vector2i in source.caves.floors:
		if not padded.has_point(cell): continue
		var floor_y:int=source.caves.floor_at(cell.x,cell.y)
		var ceiling:int=source.caves.ceiling_at(cell.x,cell.y,floor_y)
		if floor_y<=ISLAND.SEA_LEVEL+1 or floor_y<=ISLAND.BEDROCK or ceiling<floor_y+2: return {}
		if not source.is_solid(cell.x,floor_y-1,cell.y) or source.is_solid(cell.x,floor_y,cell.y) or source.is_solid(cell.x,floor_y+1,cell.y): return {}
		if area.has_point(cell) and source.caves.natural.ceilings.has(cell): natural_count+=1
	if natural_count==0: return {}
	var proof:=describe(source,area)
	if proof.is_empty(): return {}
	proof.version=CAVE_VERSION
	proof["kind"]=CAVE_KIND
	proof.digest=("outpost:dry_natural_cave:v1:"+str(proof.digest)).sha256_text()
	return proof

static func intersects_natural_cave(source,area:Rect2i)->bool:
	if source==null or source.caves.natural==null: return false
	for cell:Vector2i in source.caves.natural.ceilings:
		if area.has_point(cell): return true
	return false

## Capture only from an exactly validated old global record and the same
## already hydrated source. Never infer/migrate a record after mismatch.
static func capture_legacy(source,record:Variant,binding:Dictionary)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	if source==null or not record is Dictionary or not RES._integer(record.get("surface_trial")) or int(record.surface_trial)!=1 or not RES.matches_binding(record,binding,source.planned_roads): return result
	var live_caves:Dictionary=preload("res://scripts/world/island_section_snapshot.gd").capture_caves(source)
	if source.seed!=binding.get("world_seed") or live_caves!=binding.get("caves"): return result
	var parsed:=RES.decode(record)
	for area:Rect2i in parsed.areas:
		var receipt:=describe(source,area)
		if receipt.is_empty(): return []
		result.append(receipt)
	result.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		return int(a.area[0])<int(b.area[0]) or (int(a.area[0])==int(b.area[0]) and int(a.area[1])<int(b.area[1])))
	return result

## Verify the complete existing owner set against already captured proofs.
## Does not authorize migration: the caller must first establish that the
## receipts came from an exactly validated old record, then durably commit
## the receipt set in the same player checkpoint as its ownership record.
static func matches_owner_set(source,record:Variant,receipts:Variant)->bool:
	if source==null or not record is Dictionary or not receipts is Array or not RES._integer(record.get("surface_trial")) or int(record.surface_trial)!=1: return false
	var parsed:=RES.decode(record)
	if not parsed.ok or int(record.version) not in [2,3] or parsed.areas.is_empty() or receipts.size()!=parsed.areas.size(): return false
	var expected:Dictionary={}
	for area:Rect2i in parsed.areas: expected[area.position]=true
	var seen:Dictionary={}
	for raw:Variant in receipts:
		var receipt:=decode(raw)
		if receipt.is_empty(): return false
		var key:=Vector2i(int(receipt.area[0]),int(receipt.area[1]))
		if not expected.has(key) or seen.has(key) or not matches(source,receipt): return false
		seen[key]=true
	return seen.size()==expected.size()

## Compare an actual candidate against all existing owner source proofs.
## The changed-column test protects the generation apron even if a change
## happens to leave the same occupancy (e.g. a new mine reservation).
static func renewal_clear(areas:Array,protected_columns:Dictionary)->bool:
	for item:Variant in areas:
		if not item is Rect2i or not _valid_area(item): return false
		var padded:Rect2i=item.grow(APRON)
		for cell:Variant in protected_columns:
			if not cell is Vector2i or padded.has_point(cell): return false
	return true

static func renewal_equivalent(previous,candidate,areas:Array,protected_columns:Dictionary)->bool:
	if previous==null or candidate==null or not renewal_clear(areas,protected_columns): return false
	for area:Rect2i in areas:
		var receipt:=describe(previous,area)
		if receipt.is_empty() or not matches(candidate,receipt): return false
	return true

## Runtime/startup source check. Scoped saves never fall back to global
## matching; old global saves must still match their exact old binding.
static func matches_record(source,record:Dictionary,binding:Dictionary)->bool:
	if source==null or binding.is_empty() or not RES.decode(record).ok: return false
	if source.seed!=binding.get("world_seed") or preload("res://scripts/world/island_section_snapshot.gd").capture_caves(source)!=binding.get("caves"): return false
	if int(record.version)==3:
		return matches_owner_set(source,record,record.receipts)
	return RES.matches_binding(record,binding,source.planned_roads)

static func migrate_record(source,record:Dictionary,binding:Dictionary)->Dictionary:
	var receipts:=capture_legacy(source,record,binding)
	if receipts.is_empty(): return {}
	var areas:Array=[]
	for receipt:Dictionary in receipts: areas.append(receipt.area.duplicate())
	var next:Dictionary={"version":3,"world_seed":RES.WORLD_SEED,"generator_version":RES.REGISTRY.GENERATOR_VERSION,"surface_trial":1,"areas":areas,"receipts":receipts}
	if not RES.decode(next).ok or not matches_record(source,next,binding): return {}
	return next

## Reuse the same independently captured proof at staging and publication.
## Existing source receipts must still match on both private and live
## terrain; a new proof is never supplied by a GM coordinate alone.
static func propose_scoped_add(source,private_source,previous:Dictionary,binding:Dictionary,area:Rect2i)->Dictionary:
	if previous.get("version")!=3 or not matches_record(source,previous,binding) or not matches_record(private_source,previous,binding): return {}
	if intersects_natural_cave(source,area) or intersects_natural_cave(private_source,area): return {}
	var proof:=describe(source,area)
	if proof.is_empty() or not matches(private_source,proof): return {}
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	return ledger.propose_scoped_add(ledger.from_record(previous),proof)

## Prospective cave addition, not publication permission. Actual native
## collider/roof, population and water receipts still gate durable commit.
static func propose_cave_add(source,private_source,previous:Dictionary,binding:Dictionary,area:Rect2i,mine_footprint:Dictionary)->Dictionary:
	if previous.get("version")!=3 or not matches_record(source,previous,binding) or not matches_record(private_source,previous,binding): return {}
	if mine_footprint.is_empty() or not renewal_clear([area],mine_footprint): return {}
	var proof:=describe_cave(source,area)
	if proof.is_empty() or not matches(private_source,proof): return {}
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	return ledger.propose_scoped_add(ledger.from_record(previous),proof)
