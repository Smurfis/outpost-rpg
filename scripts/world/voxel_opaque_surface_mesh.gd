extends RefCounted
## Greedy visual mesh for small, immutable sets of opaque, untextured cubes.
## Not a streamed terrain mesher: no AO, UV atlas, partial shapes or collision.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

static func rectangles(cells: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for axis in range(3):
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for sign_value in [-1, 1]:
			var side := int(sign_value)
			var normal := Vector3i.ZERO
			normal[axis] = side
			var planes := {}
			for key in cells:
				var p: Vector3i = key
				if cells.has(p + normal):
					continue
				var plane := Vector2i(p[axis] + (1 if side > 0 else 0), int(cells[p]))
				if not planes.has(plane):
					planes[plane] = {}
				var mask: Dictionary = planes[plane]
				mask[Vector2i(p[u], p[v])] = true
			for plane_key in planes:
				var plane: Vector2i = plane_key
				var mask: Dictionary = planes[plane]
				var ordered := mask.keys()
				ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
				for key in ordered:
					var start: Vector2i = key
					if not mask.has(start):
						continue
					var width := 1
					while mask.has(start + Vector2i(width, 0)):
						width += 1
					var height := 1
					while true:
						var complete := true
						for x in range(width):
							if not mask.has(start + Vector2i(x, height)):
								complete = false
								break
						if not complete:
							break
						height += 1
					for y in range(height):
						for x in range(width):
							mask.erase(start + Vector2i(x, y))
					var origin := Vector3i.ZERO
					origin[axis] = plane.x
					origin[u] = start.x
					origin[v] = start.y
					var du := Vector3i.ZERO
					var dv := Vector3i.ZERO
					du[u] = width
					dv[v] = height
					result.append({"origin": origin, "du": du, "dv": dv, "normal": normal, "id": plane.y})
	return result

static func make_mesh(cells: Dictionary, offset := Vector3.ZERO) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for rect in rectangles(cells):
		var origin := Vector3(rect.origin) + offset
		var du := Vector3(rect.du)
		var dv := Vector3(rect.dv)
		var normal := Vector3(rect.normal)
		var tint: Color = CATALOG.tint(int(rect.id))
		var base := vertices.size()
		vertices.append_array(PackedVector3Array([origin, origin + du, origin + du + dv, origin + dv]))
		for i in range(4):
			normals.append(normal)
			colors.append(tint)
		# Godot uses clockwise front faces. Cyclic u/v axes cross toward
		# positive axis, so reverse that winding for positive normals.
		if normal.x + normal.y + normal.z > 0.0:
			indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		else:
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	if vertices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
