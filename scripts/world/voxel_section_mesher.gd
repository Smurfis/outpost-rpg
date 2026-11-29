extends RefCounted
## Pure face preparation from 3D occupancy; neighbouring sections are queried
## for culling. Publish ArrayMesh and physics resources on the main thread.
const Store = preload("res://scripts/world/voxel_section_store.gd")
const CITY_MESHER = preload("res://scripts/world/city_lab_mesher.gd")
const NORMALS: Array[Vector3i] = CITY_MESHER.NORMALS

static func _local(face: int, plane: int, u: int, v: int) -> Vector3i:
	if face < 2:
		return Vector3i(plane, v, u)
	if face < 4:
		return Vector3i(u, plane, v)
	return Vector3i(u, v, plane)

func build_data(store: Store, section: Vector3i) -> Dictionary:
	return build_data_xyz(store, section.x, section.y, section.z)

func build_data_xyz(store: Store, sx: int, sy: int, sz: int) -> Dictionary:
	var quads: Array = []
	var exposed := 0
	for face in 6:
		for plane in Store.SIZE:
			var mask := PackedInt32Array()
			mask.resize(Store.SIZE * Store.SIZE)
			for v in Store.SIZE:
				for u in Store.SIZE:
					var local := _local(face, plane, u, v)
					var x: int = sx * Store.SIZE + local.x
					var y: int = sy * Store.SIZE + local.y
					var z: int = sz * Store.SIZE + local.z
					var material_id := store.voxel_at_xyz(x, y, z)
					if material_id == Store.AIR or store.voxel_at_xyz(x + NORMALS[face].x, y + NORMALS[face].y, z + NORMALS[face].z) != Store.AIR:
						continue
					mask[v * Store.SIZE + u] = material_id
					exposed += 1
			for v in Store.SIZE:
				for u in Store.SIZE:
					var material_id := mask[v * Store.SIZE + u]
					if material_id == Store.AIR:
						continue
					var width := 1
					while u + width < Store.SIZE and mask[v * Store.SIZE + u + width] == material_id:
						width += 1
					var height := 1
					while v + height < Store.SIZE:
						var full := true
						for du in width:
							if mask[(v + height) * Store.SIZE + u + du] != material_id:
								full = false
								break
						if not full:
							break
						height += 1
					for dv in height:
						for du in width:
							mask[(v + dv) * Store.SIZE + u + du] = Store.AIR
					# Existing city mesher uses zero-based material palette IDs.
					quads.append([Vector3i(face, plane, material_id - 1), u, v, width, height])
	return {"quads": quads, "exposed": exposed, "section": [sx, sy, sz]}

func publish_mesh(data: Dictionary, architecture: String = "") -> ArrayMesh:
	if (data["quads"] as Array).is_empty():
		return null
	var mesher := CITY_MESHER.new()
	if architecture != "":
		mesher.set_architecture(architecture)
	for quad in data["quads"]:
		var palette_index: int = (quad[0] as Vector3i).z
		if palette_index < 0 or palette_index >= mesher.palette.size():
			return null
	return mesher.build_mesh(data)

func publish_collision(mesh: ArrayMesh) -> ConcavePolygonShape3D:
	return mesh.create_trimesh_shape() if mesh != null else null
