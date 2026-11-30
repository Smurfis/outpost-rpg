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
	return {"status": "loaded", "cell": cell, "id": id, "solid": id != CATALOG.AIR}

func sample_ground(x: int, z: int, top: int, bottom: int) -> Dictionary:
	# Search downwards from the caller's stratum, not a global heightmap.
	# Initial cube-only adapter. Ramps need a shape-aware height contract.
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
			return {"status": "ground", "cell": cell, "height": float(y + 1), "id": sample.id}
		else:
			# Starting inside solid is not a safe surface query.
			return {"status": "start_inside_solid", "cell": cell}
	return {"status": "no_ground"}
