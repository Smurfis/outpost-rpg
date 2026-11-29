extends SceneTree
const CITY=preload("res://scripts/world/city_lab_mesher.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const PUB=preload("res://scripts/world/voxel_section_publication.gd")
const COMP=preload("res://scripts/world/voxel_visual_compression.gd")
const MATERIAL=preload("res://scripts/world/voxel_block_material.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)

func _run() -> void:
	# All AO signatures, orientations, positions and palette IDs, spanning
	# different AABBs and UV2 values well outside the conventional 0..1 range.
	var city:=CITY.new()
	city.set_architecture("terrain")
	var quads: Array=[]
	for face in 6:
		for signature in 256:
			quads.append([Vector3i(face,signature%16,signature%7),signature%12,signature%13,2,3,signature])
	var source:=city.build_mesh({"quads":quads})
	var packed:=COMP.compress(source)
	check(COMP.is_compressed(packed),"Engine compression flag absent")
	var a:=source.surface_get_arrays(0)
	var b:=packed.surface_get_arrays(0)
	var max_position:=0.0
	var max_normal:=0.0
	var max_uv:=0.0
	var max_uv2:=0.0
	check(a[Mesh.ARRAY_INDEX]==b[Mesh.ARRAY_INDEX],"Index order changed")
	var count: int=a[Mesh.ARRAY_VERTEX].size()
	check(count==b[Mesh.ARRAY_VERTEX].size(),"Vertex count changed")
	var snapped:=true
	var color_equal:=true
	for i in count:
		var pa: Vector3=a[Mesh.ARRAY_VERTEX][i]
		var pb: Vector3=b[Mesh.ARRAY_VERTEX][i]
		var na: Vector3=a[Mesh.ARRAY_NORMAL][i]
		var nb: Vector3=b[Mesh.ARRAY_NORMAL][i]
		var ua: Vector2=a[Mesh.ARRAY_TEX_UV][i]
		var ub: Vector2=b[Mesh.ARRAY_TEX_UV][i]
		var u2a: Vector2=a[Mesh.ARRAY_TEX_UV2][i]
		var u2b: Vector2=b[Mesh.ARRAY_TEX_UV2][i]
		max_position=maxf(max_position,pa.distance_to(pb))
		max_normal=maxf(max_normal,na.distance_to(nb))
		max_uv=maxf(max_uv,ua.distance_to(ub))
		max_uv2=maxf(max_uv2,u2a.distance_to(u2b))
		if pa!=pb.round() or na.round()!=nb.round() or ua!=ub.round() or u2a!=u2b.round(): snapped=false
		if a[Mesh.ARRAY_COLOR][i]!=b[Mesh.ARRAY_COLOR][i]: color_equal=false
	check(snapped,"Integer shader reconstruction failed")
	check(color_equal,"Palette/AO changed")
	check(max_position<0.001 and max_normal<0.005 and max_uv<0.001 and max_uv2<0.001,"Quantization tolerance exceeded")
	var before:=COMP.payload_bytes(source)
	var after:=COMP.payload_bytes(packed)
	check(before>0 and after>0 and after<before,"Compression did not reduce surface payload")
	print("VERTEX COMPRESSION BENCHMARK vertices=%d original_bytes=%d compressed_bytes=%d position_error=%.7f normal_error=%.7f uv_error=%.7f uv2_error=%.7f" % [count,before,after,max_position,max_normal,max_uv,max_uv2])
	var cpu_arrays:=city.packed_arrays({"quads":quads})
	var direct:=COMP.compress_arrays(cpu_arrays)
	check(COMP.is_compressed(direct),"Direct CPU array compression missing")
	check(direct.surface_get_arrays(0)==packed.surface_get_arrays(0),"Direct upload differs from reference compression")
	var exact:=COMP.exact_collision(cpu_arrays)
	check(exact!=null and exact.get_faces()==source.create_trimesh_shape().get_faces(),"Direct exact collision differs")
	# Different bounds on a flat mesh: compression must not corrupt axes.
	var flat:=city.build_mesh({"quads":[[Vector3i(2,3,2),0,0,16,16]]})
	var flat_packed:=COMP.compress(flat)
	check(COMP.is_compressed(flat_packed),"Flat compression failed")
	var flat_vertices: PackedVector3Array=flat_packed.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in flat_vertices: check(v.round().y==4.0,"Flat position changed")
	# Non-grid mesh rejected rather than snapping foreign geometry.
	var invalid_arrays:=flat.surface_get_arrays(0)
	var invalid_vertices: PackedVector3Array=invalid_arrays[Mesh.ARRAY_VERTEX]
	invalid_vertices[0].x+=0.25
	invalid_arrays[Mesh.ARRAY_VERTEX]=invalid_vertices
	var invalid:=ArrayMesh.new()
	invalid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,invalid_arrays)
	check(COMP.compress(invalid)==invalid,"Non-grid fallback failed")
	# Exact collision, compressed physical and capped visuals in one revision.
	var store:=STORE.new()
	store.set_generated_uniform(Vector3i.ZERO,STORE.AIR)
	for z in 4:
		for x in 4: store.set_edit(Vector3i(x,0,z),1)
	store.set_edit(Vector3i(2,1,2),3)
	var floors:=PackedInt32Array()
	floors.resize(256)
	floors.fill(0)
	store.city_floors["0:0:0"]=floors
	var mesher:=MESHER.new()
	var data:=mesher.build_data(store,Vector3i.ZERO)
	data.city_view=mesher.build_data_xyz(store,0,0,0,true)
	var original_shape:=mesher.publish_collision(mesher.publish_mesh(data,"terrain"))
	var pub:=PUB.new()
	pub.architecture="terrain"
	pub.material=MATERIAL.create()
	pub.material.set_shader_parameter("section_grid_snap",true)
	pub.compress_visuals=true
	root.add_child(pub)
	pub.set_revision("0:0:0",1)
	check(pub.publish(data,1),"Compressed publication failed")
	if pub.residents.has("0:0:0"):
		var resident: Node3D=pub.residents["0:0:0"]
		var physical:=resident.get_node("PhysicalVisual") as MeshInstance3D
		var sliced:=resident.get_node("CityVisual") as MeshInstance3D
		check(COMP.is_compressed(physical.mesh) and COMP.is_compressed(sliced.mesh),"Physical/capped compression missing")
		var collider: CollisionShape3D
		for child in resident.get_children():
			if child is StaticBody3D: collider=child.get_child(0)
		check(collider!=null and collider.shape.get_faces()==original_shape.get_faces(),"Exact collision changed")
		pub.set_city_view(true)
		check(sliced.visible and not physical.visible,"Cutaway visibility changed")
		check(bool(sliced.material_override.get_shader_parameter("section_grid_snap")),"Capped grid snap lost")
		var stats:=pub.compression_stats()
		check(stats.compressed==2 and stats.surfaces==2 and stats.payload_bytes>0,"Resident accounting")
	pub.queue_free()
	await process_frame
	print("RENDERER COMPRESSION RESULT: %d failures" % failures)
	quit(1 if failures else 0)
