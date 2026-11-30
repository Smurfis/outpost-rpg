extends RefCounted
## Read-only adapter. Call on the scene thread. Unloaded is never equivalent
## to air or a guessed floor height. No static dependency on Voxel Tools.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const MAX_COLUMN_HEIGHT := 64
var voxel_tool

func _init(source = null) -> void:
	voxel_tool = source

func sample_cell(cell: Vector3i) -> Dictionary:
	if not is_instance_valid(voxel_tool) or not voxel_tool.is_area_editable(AABB(Vector3(cell), Vector3.ONE)):
		return {"status": "unloaded", "cell": cell}
	var id: int = voxel_tool.get_voxel(cell)
	if id != CATALOG.AIR and not CATALOG.is_placeable(id):
		return {"status": "unknown", "cell": cell, "id": id}
	return {"status": "loaded", "cell": cell, "id": id, "solid": id != CATALOG.AIR, "full_support": CATALOG.full_support(id), "shape": CATALOG.shape(id)}

func sample_ground(x: int, z: int, top: int, bottom: int, local_x: float = 0.5, local_z: float = 0.5) -> Dictionary:
	# Search downwards from the caller's stratum, not a global heightmap.
	# Sample the surface at the caller-specified local coordinates.
	if top < bottom or top - bottom >= MAX_COLUMN_HEIGHT:
		return {"status": "invalid_range"}
	var open_above := false
	for y in range(top, bottom - 1, -1):
		var cell := Vector3i(x, y, z)
		var sample := sample_cell(cell)
		if sample.status != "loaded":
			return sample
		if not sample.solid:
			open_above = true
		elif open_above:
			return {"status": "ground", "cell": cell, "height": float(y) + CATALOG.surface_height(sample.id, local_x, local_z), "id": sample.id}
		else:
			# Starting inside solid is not a safe surface query.
			return {"status": "start_inside_solid", "cell": cell}
	return {"status": "no_ground"}

## Bounded, flat cube-surface footprint for props/stations. Returns an explicit
## unloaded/unknown/uneven/blocked result rather than inventing ground.
func sample_footprint(origin: Vector2i, size: Vector2i, top: int, bottom: int, clearance: int) -> Dictionary:
	if size.x <= 0 or size.y <= 0 or size.x > 8 or size.y > 8 or clearance < 1 or clearance > 8:
		return {"status": "invalid_footprint"}
	var height := 0
	var first := true
	for z in range(origin.y, origin.y + size.y):
		for x in range(origin.x, origin.x + size.x):
			var surface := sample_ground(x, z, top, bottom)
			if surface.status != "ground":
				return surface
			if not CATALOG.full_support(int(surface.id)):
				return {"status": "partial_support"}
			var y := int(surface.height)
			if not first and height != y:
				return {"status": "uneven"}
			height = y
			first = false
			for dy in range(clearance):
				var sample := sample_cell(Vector3i(x, y + dy, z))
				if sample.status != "loaded":
					return sample
				if sample.solid:
					return {"status": "blocked"}
	return {"status": "ground", "height": height,
		"center": Vector3(float(origin.x) + size.x * 0.5, height, float(origin.y) + size.y * 0.5),
		"protected": AABB(Vector3(origin.x, height - 1, origin.y), Vector3(size.x, clearance + 1, size.y))}
