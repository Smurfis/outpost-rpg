extends RefCounted
## Phase 4B foundation: monotonic island ownership with canonical identity.
## Nothing here authorizes a scene swap or replaces the existing checkpoint.
## CODEX REVIEW: retain one common generator/topology binding while all
## acquired areas share the same archipelago source. If regional topology
## evolves independently, introduce explicit per-area bindings and migration,
## rather than accepting a changed global binding on an existing save.
const RESERVATIONS = preload("res://scripts/world/island_ownership_reservations.gd")
const VERSION := 1
const SIZE := 48

static func area_key(area:Rect2i)->String:
	return "%d:%d" % [area.position.x,area.position.y]

static func _binding(record:Dictionary)->Dictionary:
	return {
		"version":2,
		"world_seed":int(record.world_seed),
		"site_id":record.site_id,
		"cycle":int(record.cycle),
		"layout_seed":int(record.layout_seed),
		"generator_version":int(record.generator_version),
		"topology_digest":record.topology_digest,
		"roads_digest":record.roads_digest
	}

static func _sorted_areas(areas:Array)->Array:
	var sorted:=areas.duplicate()
	sorted.sort_custom(func(a:Rect2i,b:Rect2i)->bool:
		return a.position.x<b.position.x or (a.position.x==b.position.x and a.position.y<b.position.y))
	var rows:Array=[]
	for area:Rect2i in sorted:
		rows.append([area.position.x,area.position.y])
	return rows

## Reuse the existing reservation validator, not a second world-bounds rule.
## Strictly decode the surface trial only; do not silently promote v1 records,
## unknown policy versions, or extra malformed area coordinates.
static func from_record(raw:Variant)->Dictionary:
	if not raw is Dictionary or not RESERVATIONS.decode(raw).ok or int(raw.version)!=2: return {}
	if not RESERVATIONS._integer(raw.get("surface_trial")) or int(raw.surface_trial)!=1: return {}
	var parsed:Dictionary=RESERVATIONS.decode(raw)
	if parsed.areas.is_empty(): return {}
	return {"version":VERSION,"binding":_binding(raw),"areas":_sorted_areas(parsed.areas)}

static func to_record(ledger:Variant)->Dictionary:
	if not ledger is Dictionary or not RESERVATIONS._integer(ledger.get("version")) or int(ledger.version)!=VERSION: return {}
	if not ledger.get("binding") is Dictionary or not ledger.get("areas") is Array: return {}
	var raw:Dictionary=ledger.binding.duplicate(true)
	raw["surface_trial"]=1
	raw["areas"]=ledger.areas.duplicate(true)
	if not RESERVATIONS.decode(raw).ok or int(raw.version)!=2 or raw.areas.is_empty(): return {}
	# Reject noncanonical or unexpected binding fields rather than letting
	# those fields accidentally participate in future identity.
	var canonical:=from_record(raw)
	if canonical.is_empty() or canonical.binding!=ledger.binding: return {}
	if canonical.areas!=ledger.areas: return {}
	return raw

static func decode(raw:Variant)->Dictionary:
	if to_record(raw).is_empty(): return {}
	var result:Dictionary=from_record(to_record(raw))
	return result

static func digest(ledger:Variant)->String:
	var clean:=decode(ledger)
	if clean.is_empty(): return ""
	# Stable explicit field ordering, independent of Dictionary key order
	# and JSON's int/float round trip.
	var b:Dictionary=clean.binding
	var identity:Array=[VERSION,b.version,b.world_seed,b.site_id,b.cycle,b.layout_seed,b.generator_version,b.topology_digest,b.roads_digest,clean.areas]
	return JSON.stringify(identity).sha256_text()

static func owns(ledger:Variant,x:int,z:int)->bool:
	var clean:=decode(ledger)
	if clean.is_empty(): return false
	for row:Array in clean.areas:
		if x>=int(row[0]) and x<int(row[0])+SIZE and z>=int(row[1]) and z<int(row[1])+SIZE: return true
	return false

## A proposal adds exactly one complete aligned footprint. Existing owner
## identity is immutable. Ownership can never be removed to free memory.
static func propose_add(previous:Variant,area:Rect2i)->Dictionary:
	var raw:=to_record(previous)
	if raw.is_empty() or area.size!=Vector2i(SIZE,SIZE): return {}
	raw.areas.append([area.position.x,area.position.y])
	var next:=from_record(raw)
	if next.is_empty() or next.areas.size()!=previous.areas.size()+1: return {}
	return next

static func transition_valid(previous:Variant,next:Variant)->bool:
	var a:=decode(previous)
	var b:=decode(next)
	if a.is_empty() or b.is_empty() or a.binding!=b.binding or b.areas.size()!=a.areas.size()+1: return false
	for row:Array in a.areas:
		if row not in b.areas: return false
	return true

## CODEX REVIEW: this is a pure intent envelope for the *existing* regional
## progress checkpoint. It is deliberately not a second authoritative save.
## A future atomic intent publication must validate all referenced edit pages
## with ContinentalProgress before writing; publishing/retiring live owners
## is allowed only after durable success and actor-safe coverage checks.
static func make_intent(previous:Variant,next:Variant,checkpoint_bytes:String)->Dictionary:
	if not transition_valid(previous,next) or checkpoint_bytes.is_empty(): return {}
	var checkpoint:Variant=JSON.parse_string(checkpoint_bytes)
	if not checkpoint is Dictionary or checkpoint.get("version")!=6 or not checkpoint.get("inventory") is Dictionary or not checkpoint.get("player_voxel_region_manifest") is Dictionary or checkpoint.has("player_voxel_edits"): return {}
	var owner:=from_record(checkpoint.get("island_ownership"))
	if digest(owner)!=digest(next): return {}
	return {"version":VERSION,"previous":digest(previous),"next":digest(next),"checkpoint":checkpoint_bytes,"checkpoint_digest":checkpoint_bytes.sha256_text()}

static func validate_intent(envelope:Variant,previous:Variant)->Dictionary:
	if not envelope is Dictionary or envelope.get("version")!=VERSION or not envelope.get("checkpoint") is String: return {}
	var bytes:String=envelope.checkpoint
	if envelope.get("checkpoint_digest")!=bytes.sha256_text() or envelope.get("previous")!=digest(previous): return {}
	var checkpoint:Variant=JSON.parse_string(bytes)
	if not checkpoint is Dictionary: return {}
	var next:=from_record(checkpoint.get("island_ownership"))
	if not transition_valid(previous,next): return {}
	var rebuilt:=make_intent(previous,next,bytes)
	if rebuilt.is_empty() or envelope.get("next")!=rebuilt.next: return {}
	return {"ledger":next,"checkpoint":checkpoint,"digest":rebuilt.checkpoint_digest}
