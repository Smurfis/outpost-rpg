extends RefCounted
## Phase 1 reservations only. They do not constitute a completed transfer.
const VERSION := 1
const MAX_AREAS := 64
const WORLD_SEED := 64012

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and absf(float(value)) <= 9007199254740991.0 and value == int(value)

static func decode(record: Variant) -> Dictionary:
	if not record is Dictionary or record.get("version") != VERSION or not _integer(record.get("world_seed")) or int(record.world_seed) != WORLD_SEED or not record.get("areas") is Array: return {"ok":false}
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
