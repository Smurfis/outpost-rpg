extends RefCounted
## Pure settling planner. A missing/unknown cell blocks planning; never
## interpret unloaded terrain as air. Call on the main thread.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

static func plan(query, source: Vector3i, obstructed: Callable, minimum_y: int = -64) -> Dictionary:
	var sample: Dictionary = query.sample_cell(source)
	if sample.status != "loaded":
		return {"status": "defer"}
	if not CATALOG.has_gravity(int(sample.id)):
		return {"status": "not_gravity"}
	if obstructed.call(source):
		return {"status": "defer"}
	var destination := source
	for y in range(source.y - 1, minimum_y - 1, -1):
		var cell := Vector3i(source.x, y, source.z)
		var below: Dictionary = query.sample_cell(cell)
		if below.status != "loaded":
			return {"status": "defer"}
		if below.solid:
			# Partial geometry blocks settling until a shape-aware sand
			# contact/slide rule exists. Never fall through it.
			if not below.full_support:
				return {"status": "defer"}
			if destination == source:
				return {"status": "supported"}
			return {"status": "fall", "source": source, "destination": destination, "id": sample.id}
		if obstructed.call(cell):
			return {"status": "defer"}
		destination = cell
	# No known support before world boundary: conserve the block in place.
	return {"status": "defer"}
