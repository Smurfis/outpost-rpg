extends SceneTree
const RESOURCES=preload("res://scripts/world/gardening_section_resources.gd")
const SHAPES=preload("res://scripts/world/gardening_section_candidate.gd")
const ATLAS=preload("res://scripts/voxel/greedy_mesher.gd")
const MATERIAL=preload("res://scripts/world/voxel_block_material.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN RESOURCES: "+message)

func _run()->void:
	var data:Dictionary={"mode":"mixed","architecture":"terrain","section":[-1,0,0],"faces":[],"triangles":PackedVector3Array()}
	for row:Dictionary in [
		{"cell":Vector3i(14,0,0),"face":2,"material":1,"shape":0,"low":10,"high":10},
		{"cell":Vector3i(14,0,0),"face":0,"material":1,"shape":0,"low":9,"high":10},
		{"cell":Vector3i(15,0,0),"face":2,"material":2,"shape":2,"low":9,"high":9},
		{"cell":Vector3i(15,0,1),"face":2,"material":2,"shape":3,"low":9,"high":9}
	]:
		data.faces.append(row)
		data.triangles.append_array(SHAPES._face(row.cell,row.face,row.low,row.high))
	var material:=MATERIAL.create()
	material.set_shader_parameter("section_grid_snap",true)
	var result:=RESOURCES.build(data,material,"terrain")
	if result.is_empty() or result.mesh==null:
		check(false,"mixed mainland resources rejected")
		quit(1)
		return
	var mesh:ArrayMesh=result.mesh
	check(mesh.get_surface_count()==2,"ordinary and garden materials not separated")
	check(result.collision.get_faces()==mesh.get_faces() and result.native==false,"wrong physical triangles or native claim")
	check(material.get_shader_parameter("section_grid_snap")==true,"changed shared terrain shader")
	var mixed_material:ShaderMaterial=mesh.surface_get_material(0)
	check(mixed_material.get_shader_parameter("section_grid_snap")==false,"fractional heights rounded by shader")
	check(mesh.surface_get_material(1)==ATLAS.material(),"garden atlas not reused")
	var uv:PackedVector2Array=mesh.surface_get_arrays(1)[Mesh.ARRAY_TEX_UV2]
	check(uv[0].x==20.0 and uv[6].x==22.0,"soil texture variants missing")
	var body:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	collider.shape=result.collision
	body.add_child(collider)
	root.add_child(body)
	await physics_frame
	await physics_frame
	for target:Vector3 in [Vector3(14.5,1.0,0.5),Vector3(15.5,0.9,0.5),Vector3(15.5,0.9,1.5)]:
		var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(target+Vector3.UP,target-Vector3.UP))
		check(not hit.is_empty() and absf(hit.position.y-target.y)<0.001,"collision floor differs from visible height")
	var tiles:=PackedInt32Array()
	var heights:=PackedInt32Array()
	tiles.resize(256)
	heights.resize(256)
	tiles.fill(2)
	heights.fill(1)
	data["island_top_tiles"]=tiles
	data["island_heights"]=heights
	data["island_edits"]={}
	var island:=RESOURCES.build(data,material,"terrain")
	check(not island.is_empty(),"original island metadata rejected")
	if not island.is_empty():
		var island_mesh:ArrayMesh=island.mesh
		var atlas_uv:PackedVector2Array=island_mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		check(island_mesh.get_surface_count()==1 and atlas_uv[0].x==2.0 and atlas_uv[12].x==20.0,"original island top or soil atlas lost")
	var corrupt:=data.duplicate(true)
	corrupt.triangles[0]+=Vector3.UP
	check(RESOURCES.build(corrupt,material,"terrain").is_empty(),"corrupt geometry accepted")
	check(RESOURCES.build(data,material,"city").is_empty(),"wrong architecture accepted")
	body.queue_free()
	print("GARDEN SECTION RESOURCES: ",failures," failures")
	quit(0 if failures==0 else 1)
