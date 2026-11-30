extends SceneTree
const C=preload("res://scripts/world/renderer_cutaway_cull.gd")
const PUB=preload("res://scripts/world/voxel_section_publication.gd")
const MAT=preload("res://scripts/world/voxel_block_material.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func data_at(y: int,city: bool=false) -> Dictionary:
	var data: Dictionary={"section":[0,y,0],"quads":[[Vector3i(2,0,0),0,0,16,16]]}
	if city: data.city_view={"quads":[[Vector3i(2,0,0),0,0,16,16]]}
	return data
func _run() -> void:
	check(C.fully_above(AABB(Vector3(0,5,0),Vector3.ONE),Transform3D.IDENTITY,4),"Above plane")
	check(not C.fully_above(AABB(Vector3(0,4,0),Vector3.ONE),Transform3D.IDENTITY,4),"Plane-touch fail open")
	check(not C.fully_above(AABB(Vector3.ZERO,Vector3.ONE),Transform3D.IDENTITY,INF),"Invalid plane")
	var pub:=PUB.new()
	pub.material=MAT.create()
	pub.cutaway_culling=true
	root.add_child(pub)
	for y in 3:
		pub.set_revision("0:%d:0"%y,1)
		check(pub.publish(data_at(y,y==2),1),"Fixture publication")
	var low: Node3D=pub.residents["0:0:0"]
	var high: Node3D=pub.residents["0:1:0"]
	var city: Node3D=pub.residents["0:2:0"]
	pub.material.set_shader_parameter("underground_cutaway",true)
	pub.material.set_shader_parameter("cutaway_y",4.0)
	pub.sync_cutaway_culling(true,4.0)
	check(low.get_node("PhysicalVisual").visible and not high.get_node("PhysicalVisual").visible,"Plane culling")
	check(pub.cutaway_culled_count()==2,"Culled count")
	pub.set_city_view(true)
	check(city.get_node("CityVisual").visible and not city.get_node("PhysicalVisual").visible,"City cutaway preserved")
	check(pub.cutaway_culled_count()==1,"Do not count inactive city physical")
	pub.set_revision("0:1:0",2)
	check(pub.publish(data_at(1),2),"Replacement")
	high=pub.residents["0:1:0"]
	check(not high.get_node("PhysicalVisual").visible,"New revision not culled")
	await physics_frame
	await physics_frame
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(2,20,2),Vector3(2,15,2),1)
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and absf(hit.position.y-17.0)<0.01,"Culling removed collision")
	pub.material.set_shader_parameter("cutaway_y",20.0)
	pub.sync_cutaway_culling(true,20.0)
	check(high.get_node("PhysicalVisual").visible,"Floor change did not restore")
	pub.material.set_shader_parameter("underground_cutaway",false)
	pub.sync_cutaway_culling(false,0.0)
	pub.set_city_view(false)
	check(city.get_node("PhysicalVisual").visible and not city.get_node("CityVisual").visible and pub.cutaway_culled_count()==0,"Exit restoration")
	pub.queue_free()
	await process_frame
	print("RENDERER CUTAWAY RESULT: %d failures" % failures)
	quit(1 if failures else 0)
