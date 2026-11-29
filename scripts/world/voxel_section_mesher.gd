extends RefCounted
## Pure face preparation from 3D occupancy; neighbouring sections are queried
## for culling. Publish ArrayMesh and physics resources on the main thread.
const Store = preload("res://scripts/world/voxel_section_store.gd")
const CITY_MESHER = preload("res://scripts/world/city_lab_mesher.gd")
const NORMALS: Array[Vector3i] = CITY_MESHER.NORMALS
const PAD := 18
const PLANE := PAD*PAD

# Copy a section and its six face neighbours exactly once. The old inner
# loop performed two string-keyed world lookups for every candidate face.
# A flat padded buffer keeps the expensive lookups outside greedy meshing.
func _padded(store: Store,sx: int,sy: int,sz: int,city_view: bool=false) -> PackedByteArray:
	var voxels := PackedByteArray()
	voxels.resize(PAD*PAD*PAD)
	for y in range(-1,Store.SIZE+1):
		for z in range(-1,Store.SIZE+1):
			for x in range(-1,Store.SIZE+1):
				var outside := int(x<0 or x>=Store.SIZE)+int(y<0 or y>=Store.SIZE)+int(z<0 or z>=Store.SIZE)
				if outside > 1: continue
				var gx:=sx*Store.SIZE+x
				var gy:=sy*Store.SIZE+y
				var gz:=sz*Store.SIZE+z
				if city_view:
					var floors: PackedInt32Array=store.city_floors.get(Store.section_key_at(gx,gy,gz),PackedInt32Array())
					if not floors.is_empty() and gy>=floors[(gz&15)*16+(gx&15)]+2: continue
				voxels[(y+1)*PLANE+(z+1)*PAD+x+1] = store.voxel_at_xyz(gx,gy,gz)
	return voxels

static func _local(face: int, plane: int, u: int, v: int) -> Vector3i:
	if face < 2:
		return Vector3i(plane, v, u)
	if face < 4:
		return Vector3i(u, plane, v)
	return Vector3i(u, v, plane)

func build_data(store: Store, section: Vector3i) -> Dictionary:
	return build_data_xyz(store, section.x, section.y, section.z)

func build_data_xyz(store: Store, sx: int, sy: int, sz: int,city_view: bool=false) -> Dictionary:
	var quads: Array = []
	var exposed := 0
	var voxels := _padded(store,sx,sy,sz,city_view)
	for face in 6:
		var normal: Vector3i = NORMALS[face]
		var offset := normal.x+normal.y*PLANE+normal.z*PAD
		for plane in Store.SIZE:
			var mask := PackedInt32Array()
			mask.resize(Store.SIZE * Store.SIZE)
			for v in Store.SIZE:
				for u in Store.SIZE:
					var local := _local(face, plane, u, v)
					var index := (local.y+1)*PLANE+(local.z+1)*PAD+local.x+1
					var material_id := int(voxels[index])
					if material_id == Store.AIR or voxels[index+offset] != Store.AIR:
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
