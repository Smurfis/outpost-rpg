extends SceneTree
const GEO=preload("res://scripts/world/gardening_surface_geometry.gd")
const PLANTS=preload("res://scripts/world/gardening_plant_geometry.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN SURFACE: "+message)

func sample(_p:Vector3i)->String:
	return "air"

func install(data:Dictionary)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	var visual:=MeshInstance3D.new()
	visual.mesh=data.mesh
	body.add_child(visual)
	var collision:=CollisionShape3D.new()
	collision.shape=data.collision
	body.add_child(collision)
	root.add_child(body)
	return body

func floor_hit(x:float,z:float)->Dictionary:
	var query:=PhysicsRayQueryParameters3D.create(Vector3(x,3,z),Vector3(x,-1,z),1)
	return root.world_3d.direct_space_state.intersect_ray(query)

func floor_is(x:float,z:float,y:float)->bool:
	var hit:=floor_hit(x,z)
	return not hit.is_empty() and absf(hit.position.y-y)<0.001 and hit.normal.y>0.99

func _run()->void:
	var patch:Dictionary={Vector3i(0,0,0):"grass",Vector3i(1,0,0):"soil_dry",Vector3i(2,0,0):"soil_moist",Vector3i(3,0,0):"path"}
	var data:=GEO.build(patch,sample)
	if data.is_empty() or data.collision==null:
		check(false,"No mixed-height patch geometry")
		quit(1); return
	var mesh:ArrayMesh=data.mesh
	check(mesh.get_surface_count()==2,"Original and gardening atlas surfaces not retained")
	check(data.collision.get_faces()==mesh.get_faces(),"Collision triangles differ from visible surface")
	var faces:=mesh.get_faces()
	var lip:=0
	var shared_wall:=0
	for i:int in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		if is_equal_approx(a.x,1.0) and is_equal_approx(b.x,1.0) and is_equal_approx(c.x,1.0):
			lip+=1
			check(minf(a.y,minf(b.y,c.y))>=0.899 and maxf(a.y,maxf(b.y,c.y))<=1.001,"Full-block lip not exactly 0.1")
		if (is_equal_approx(a.x,2.0) and is_equal_approx(b.x,2.0) and is_equal_approx(c.x,2.0)) or (is_equal_approx(a.x,3.0) and is_equal_approx(b.x,3.0) and is_equal_approx(c.x,3.0)):
			shared_wall+=1
	check(lip==2 and shared_wall==0,"Shared lowered faces contain hidden duplicate walls")
	var body:=install(data)
	await physics_frame
	await physics_frame
	check(floor_is(0.5,0.5,1.0),"Full grass floor changed")
	check(floor_is(1.5,0.5,0.9) and floor_is(2.5,0.5,0.9) and floor_is(3.5,0.5,0.9),"Soil or path physical surface is not 0.9")
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(1.5,0.95,0.5),Vector3(0.5,0.95,0.5),1))
	check(not hit.is_empty() and absf(hit.position.x-1.0)<0.001,"Actual lip collision missing")
	var invalid:=patch.duplicate()
	invalid[Vector3i(1,1,0)]="stone"
	check(GEO.build(invalid,sample).is_empty(),"Stacking above lowered cell bypassed restore policy")
	check(GEO.build(patch,func(_p:Vector3i)->String: return "unready").is_empty(),"Missing neighbour halo treated as air")
	# Replace the actual mesh and shape together, no overlay collider.
	root.remove_child(body)
	body.queue_free()
	patch[Vector3i(1,0,0)]="grass"
	var restored:=GEO.build(patch,sample)
	if restored.is_empty():
		check(false,"Restored full-block mesh rejected")
		quit(1); return
	body=install(restored)
	await physics_frame
	await physics_frame
	check(floor_is(1.5,0.5,1.0) and floor_is(2.5,0.5,0.9),"Restore did not replace physical height")
	for crop:String in ["herb","berry","oak"]:
		var young:=PLANTS.build(crop,1,64012,Vector3i(-16,4,-5))
		var mature:=PLANTS.build(crop,4,64012,Vector3i(-16,4,-5))
		check(young!=null and mature!=null and mature.get_aabb().size.y>young.get_aabb().size.y,"Growth stage missing for "+crop)
		check(mature==PLANTS.build(crop,4,64012,Vector3i(-16,4,-5)),"Plant mesh was regenerated instead of shared")
		check(mature.surface_get_material(0)==GEO.PALETTE.get_material(),"Crop does not use original shared atlas")
	check(PLANTS.build("unknown",4,64012,Vector3i.ZERO)==null,"Unknown crop generated art")
	var hoe:=PLANTS.hoe()
	check(hoe.mesh!=null and hoe.mesh.get_aabb().size.y>0.8,"Held hoe art missing")
	hoe.free()
	body.queue_free()
	print("GARDEN SURFACE GEOMETRY: ",failures," failures")
	quit(0 if failures==0 else 1)
