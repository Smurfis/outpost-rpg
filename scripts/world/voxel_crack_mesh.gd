extends RefCounted
## Geometry overlays on the actual cube/ramp/slab surfaces. No textures,
## shader dependency, colliders or terrain remeshing for damage feedback.
const SHAPES = preload("res://scripts/world/voxel_shape_mesh.gd")
const SEGMENTS := [
	[Vector2(0.32,0.18), Vector2(0.46,0.36)],
	[Vector2(0.46,0.36), Vector2(0.40,0.54)],
	[Vector2(0.40,0.54), Vector2(0.57,0.68)],
	[Vector2(0.46,0.36), Vector2(0.67,0.29)],
	[Vector2(0.40,0.54), Vector2(0.21,0.65)],
	[Vector2(0.57,0.68), Vector2(0.68,0.91)],
	[Vector2(0.67,0.29), Vector2(0.87,0.15)],
	[Vector2(0.21,0.65), Vector2(0.05,0.78)],
	[Vector2(0.32,0.18), Vector2(0.25,0.02)],
	[Vector2(0.57,0.68), Vector2(0.84,0.57)],
	[Vector2(0.84,0.57), Vector2(0.97,0.72)],
	[Vector2(0.67,0.29), Vector2(0.72,0.43)]
]

static func _point(a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Vector2) -> Vector3:
	return a.lerp(b, uv.x).lerp(d.lerp(c, uv.x), uv.y)

static func make_mesh(id: int, stage: int) -> ArrayMesh:
	var vertices := SHAPES.vertices(id)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in SHAPES.FACES:
		var a: Vector3 = vertices[face[0]]
		var b: Vector3 = vertices[face[1]]
		var c: Vector3 = vertices[face[2]]
		var d: Vector3 = vertices[face[3]]
		var normal := (b-a).cross(c-a) + (c-a).cross(d-a)
		if normal.length_squared() < 0.000001:
			continue
		normal = normal.normalized()
		for i in range(clampi(stage, 1, 4) * 3):
			var segment: Array = SEGMENTS[i]
			var p := _point(a,b,c,d,segment[0]) + normal * 0.004
			var q := _point(a,b,c,d,segment[1]) + normal * 0.004
			var across := (q-p).cross(normal).normalized() * (0.009 + 0.002 * stage)
			if across.length_squared() < 0.000001:
				continue
			for vertex in [p-across, q-across, q+across, p-across, q+across, p+across]:
				st.add_vertex(vertex)
	return st.commit()
