extends RefCounted
## Generic integer, max-exclusive descriptor clipping. Generation workers
## derive the same stable owners independently; no chunk owns a whole tree.
static func regions(origin: Vector3i, size: Vector3i, spacing: int, margin: int) -> Array[Vector2i]:
	var low := Vector2i(floori(float(origin.x - margin) / spacing), floori(float(origin.z - margin) / spacing))
	var high := Vector2i(floori(float(origin.x + size.x - 1 + margin) / spacing), floori(float(origin.z + size.z - 1 + margin) / spacing))
	var result: Array[Vector2i] = []
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			result.append(Vector2i(x,z))
	return result

static func clip(minimum: Vector3i, maximum: Vector3i, origin: Vector3i, size: Vector3i) -> Dictionary:
	var end := origin + size
	var lo := Vector3i(maxi(minimum.x,origin.x),maxi(minimum.y,origin.y),maxi(minimum.z,origin.z))
	var hi := Vector3i(mini(maximum.x,end.x),mini(maximum.y,end.y),mini(maximum.z,end.z))
	if lo.x >= hi.x or lo.y >= hi.y or lo.z >= hi.z:
		return {}
	return {"lo": lo, "hi": hi}
