extends RefCounted
## All vertices are in the native block model's unit cell. One indexed
## triangle surface is shared by rendering and native mesh collision.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const FACES := [[0,1,2,3], [4,7,6,5], [0,4,5,1], [1,5,6,2], [2,6,7,3], [3,7,4,0]]

static func vertices(id: int) -> Array[Vector3]:
	var v: Array[Vector3] = [Vector3(0,0,0), Vector3(1,0,0), Vector3(1,0,1), Vector3(0,0,1)]
	for i in range(4):
		var p := v[i]
		v.append(Vector3(p.x, CATALOG.surface_height(id, p.x, p.z), p.z))
	return v

static func triangles(id: int) -> Array[Vector3]:
	var v := vertices(id)
	var result: Array[Vector3] = []
	for face in FACES:
		for j in range(1, face.size() - 1):
			var a: Vector3 = v[face[0]]
			var b: Vector3 = v[face[j]]
			var c: Vector3 = v[face[j + 1]]
			if (b - a).cross(c - a).length_squared() > 0.000001:
				# Face order above is counterclockwise from outside. Godot
				# uses clockwise winding for front faces.
				result.append_array([a, c, b])
	return result

static func make_mesh(id: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := triangles(id)
	for i in range(0, points.size(), 3):
		var normal := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		for j in range(3):
			var p := points[i + j]
			st.set_normal(normal)
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(p.x + p.z * absf(normal.x), p.y + p.z * absf(normal.y)))
			st.add_vertex(p)
	st.index()
	return st.commit()

## Exact intersection for custom shapes, using the same faces as the mesh.
static func intersect(id: int, cell: Vector3i, origin: Vector3, direction: Vector3, reach: float) -> Dictionary:
	var local := origin - Vector3(cell)
	var points := triangles(id)
	var nearest := reach + 1.0
	var result := {}
	for i in range(0, points.size(), 3):
		var hit = Geometry3D.ray_intersects_triangle(local, direction, points[i], points[i + 1], points[i + 2])
		if hit == null:
			continue
		var distance: float = (Vector3(hit) - local).dot(direction)
		if distance < 0.0 or distance > reach or distance >= nearest:
			continue
		nearest = distance
		var n := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		# The slope surface always attaches to the cell above; sides
		# attach to their cardinal neighbor. Never target the occupied cell.
		var offset := Vector3i(roundi(n.x), roundi(n.y), roundi(n.z))
		if absf(n.y) >= absf(n.x) - 0.0001 and absf(n.y) >= absf(n.z) - 0.0001:
			offset = Vector3i.UP if n.y > 0.0 else Vector3i.DOWN
		result = {"position": cell, "previous_position": cell + offset, "distance": distance}
	return result

static func exit_distance(cell: Vector3i, origin: Vector3, direction: Vector3) -> float:
	var far := INF
	for axis in range(3):
		if absf(direction[axis]) < 0.00001:
			continue
		var edge := float(cell[axis]) + (1.0 if direction[axis] > 0.0 else 0.0)
		far = minf(far, (edge - origin[axis]) / direction[axis])
	return far
