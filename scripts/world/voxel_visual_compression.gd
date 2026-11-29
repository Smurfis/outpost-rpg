extends RefCounted
## Visual-only Godot attribute compression for integer local voxel geometry.
## Never use this for the collision source or arbitrary non-grid meshes.
const FLAG := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
const EPSILON := 0.001

static func is_compressed(mesh: ArrayMesh) -> bool:
	return mesh!=null and mesh.get_surface_count()==1 and (mesh.surface_get_format(0)&FLAG)!=0

static func compress(source: ArrayMesh) -> ArrayMesh:
	if source==null or source.get_surface_count()!=1 or is_compressed(source): return source
	if source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES: return source
	var candidate:=compress_arrays(source.surface_get_arrays(0))
	if candidate==null: return source
	candidate.surface_set_material(0,source.surface_get_material(0))
	return candidate

## Direct upload from CPU arrays; no uncompressed render resource required.
static func compress_arrays(input: Array) -> ArrayMesh:
	var arrays:=input.duplicate()
	if arrays.size()!=Mesh.ARRAY_MAX: return null
	for channel in Mesh.ARRAY_MAX:
		if channel not in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_INDEX] and arrays[channel]!=null: return null
	if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array and arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array): return null
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
	if vertices.is_empty() or normals.size()!=vertices.size() or uv.size()!=vertices.size() or uv2.size()!=vertices.size(): return null
	var tangents:=PackedFloat32Array()
	tangents.resize(vertices.size()*4)
	# Compression requires tangents with normals. The terrain shader has no
	# tangent-space normal map; a deterministic orthogonal basis suffices.
	for i in vertices.size():
		var p:=vertices[i]
		if not p.is_finite() or p.distance_to(p.round())>EPSILON: return null
		if p.x<0 or p.y<0 or p.z<0 or p.x>16 or p.y>16 or p.z>16: return null
		var n:=normals[i].round()
		if not normals[i].is_finite() or not is_equal_approx(n.length_squared(),1.0) or normals[i].distance_to(n)>0.005: return null
		if not uv[i].is_finite() or uv[i].distance_to(uv[i].round())>EPSILON or uv[i].x<0 or uv[i].x>1 or uv[i].y<0 or uv[i].y>1: return null
		if not uv2[i].is_finite() or uv2[i].distance_to(uv2[i].round())>EPSILON or uv2[i].x<0 or uv2[i].x>14 or uv2[i].y!=0: return null
		normals[i]=n
		var tangent:=Vector3.RIGHT if absf(n.x)<0.5 else Vector3.UP
		tangents[i*4]=tangent.x
		tangents[i*4+1]=tangent.y
		tangents[i*4+2]=tangent.z
		tangents[i*4+3]=1.0
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TANGENT]=tangents
	var candidate:=ArrayMesh.new()
	candidate.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},FLAG)
	if not is_compressed(candidate): return null
	return candidate

## Build the same clockwise triangle list from the unquantized indexed
## positions. This is independent of render buffers and shader decoding.
static func exact_collision(input: Array) -> ConcavePolygonShape3D:
	if input.size()!=Mesh.ARRAY_MAX: return null
	if not (input[Mesh.ARRAY_VERTEX] is PackedVector3Array and input[Mesh.ARRAY_INDEX] is PackedInt32Array): return null
	var vertices: PackedVector3Array=input[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array=input[Mesh.ARRAY_INDEX]
	if indices.is_empty() or indices.size()%3!=0: return null
	var faces:=PackedVector3Array()
	faces.resize(indices.size())
	for i in indices.size():
		var index:=indices[i]
		if index<0 or index>=vertices.size(): return null
		faces[i]=vertices[index]
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape

## Engine format strides, not a driver VRAM allocation or CPU readback.
static func payload_bytes(mesh: ArrayMesh) -> int:
	if mesh==null or mesh.get_surface_count()!=1: return 0
	var format:=mesh.surface_get_format(0)
	var n:=mesh.surface_get_array_len(0)
	var indices:=mesh.surface_get_array_index_len(0)
	return n*(RenderingServer.mesh_surface_get_format_vertex_stride(format,n)+RenderingServer.mesh_surface_get_format_normal_tangent_stride(format,n)+RenderingServer.mesh_surface_get_format_attribute_stride(format,n)+RenderingServer.mesh_surface_get_format_skin_stride(format,n))+maxi(0,indices)*RenderingServer.mesh_surface_get_format_index_stride(format,n)
