extends RefCounted
## Phase 1 reservations only. They do not constitute a completed transfer.
const VERSION := 1
const MAX_AREAS := 64
const WORLD_SEED := 64012
const REGISTRY = preload("res://scripts/dungeons/world_site_registry.gd")

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and absf(float(value)) <= 9007199254740991.0 and value == int(value)

static func decode(record: Variant) -> Dictionary:
	if not record is Dictionary or not _integer(record.get("version")) or int(record.version) not in [1,2] or not _integer(record.get("world_seed")) or int(record.world_seed) != WORLD_SEED or not record.get("areas") is Array: return {"ok":false}
	if int(record.version) == 2:
		var site := "fractal_physical_goblin_mine_1_%d" % WORLD_SEED
		if record.get("site_id") != site or not _integer(record.get("cycle")) or not _integer(record.get("layout_seed")) or not _integer(record.get("generator_version")): return {"ok":false}
		if int(record.cycle) < 0 or int(record.cycle) > REGISTRY.MAX_MINE_CYCLE or int(record.generator_version) != REGISTRY.GENERATOR_VERSION: return {"ok":false}
		if int(record.layout_seed) != REGISTRY.cycle_seed(WORLD_SEED,site,int(record.cycle),"initial"): return {"ok":false}
		for field in ["topology_digest","roads_digest"]:
			if not record.get(field) is String or record[field].length() != 64: return {"ok":false}
			for character in record[field]:
				if character not in "0123456789abcdef": return {"ok":false}
	if record.areas.size() > MAX_AREAS: return {"ok":false}
	var seen := {}
	var areas: Array[Rect2i] = []
	for row in record.areas:
		if not row is Array or row.size() != 2 or not _integer(row[0]) or not _integer(row[1]): return {"ok":false}
		var x := int(row[0])
		var z := int(row[1])
		if posmod(x,48) != 0 or posmod(z,48) != 0 or x < -384 or z < -384 or x+48 > 384 or z+48 > 384: return {"ok":false}
		var area := Rect2i(x,z,48,48)
		if area.intersects(Rect2i(-96,-96,192,192)) or seen.has(area.position): return {"ok":false}
		seen[area.position]=true
		areas.append(area)
	return {"ok":true,"areas":areas}

## Stable across Dictionary iteration and independent Godot processes.
static func _columns_digest(columns: Dictionary) -> String:
	var keys := columns.keys()
	keys.sort()
	var rows := []
	for key in keys:
		if not key is Vector2i or not columns[key] is int: return ""
		rows.append([key.x,key.y,columns[key]])
	return JSON.stringify(rows).sha256_text()

static func topology_digest(caves: Dictionary) -> String:
	if not caves.get("floors") is Dictionary or not caves.get("ceilings") is Dictionary: return ""
	var floors := _columns_digest(caves.floors)
	var ceilings := _columns_digest(caves.ceilings)
	if floors.is_empty() or ceilings.is_empty(): return ""
	return (floors + ":" + ceilings).sha256_text()

static func roads_digest(roads: Dictionary) -> String:
	return _columns_digest(roads)

static func matches_binding(record: Dictionary, binding: Dictionary, roads: Dictionary) -> bool:
	if not decode(record).ok or int(record.version) != 2 or not binding.get("caves") is Dictionary: return false
	return record.site_id == binding.get("site_id") and int(record.world_seed) == binding.get("world_seed") and int(record.cycle) == binding.get("cycle") and int(record.layout_seed) == binding.get("layout_seed") and record.topology_digest == topology_digest(binding.caves) and record.roads_digest == roads_digest(roads)

static func blocks_motion(areas: Array, from: Vector3, to: Vector3, margin := 0.4) -> bool:
	var a := Vector2(from.x,from.z)
	var b := Vector2(to.x,to.z)
	for item in areas:
		var area: Rect2i = item
		var padded := Rect2(Vector2(area.position),Vector2(area.size)).grow(margin)
		if padded.has_point(a) or padded.has_point(b): return true
		var p := padded.position
		var q := padded.end
		for edge in [[p,Vector2(q.x,p.y)],[Vector2(q.x,p.y),q],[q,Vector2(p.x,q.y)],[Vector2(p.x,q.y),p]]:
			if Geometry2D.segment_intersects_segment(a,b,edge[0],edge[1]) != null: return true
	return false
