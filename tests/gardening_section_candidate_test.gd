extends SceneTree
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const SHAPES=preload("res://scripts/world/gardening_section_candidate.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN SECTION: "+message)

func find_face(data:Dictionary,cell:Vector3i,face:int)->Dictionary:
	for row:Dictionary in data.get("faces",[]):
		if row.cell==cell and row.face==face: return row
	return {}

func install(data:Dictionary,position:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.position=position
	body.collision_layer=1
	body.collision_mask=0
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(data.triangles)
	var collider:=CollisionShape3D.new()
	collider.shape=shape
	body.add_child(collider)
	root.add_child(body)
	return body

func floor_is(x:float,z:float,y:float)->bool:
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,3,z),Vector3(x,-1,z),1))
	return not hit.is_empty() and absf(hit.position.y-y)<0.001 and hit.normal.y>0.99

func _run()->void:
	var store:=STORE.new()
	# Two adjacent sections straddle x=-1/0. Explicit complete halo.
	for center:Vector3i in [Vector3i(-1,0,0),Vector3i.ZERO]:
		store.set_generated_uniform(center,0)
		for d:Vector3i in MESHER.NORMALS: store.set_generated_uniform(center+d,0)
	var grass:=Vector3i(-1,0,0)
	var soil:=Vector3i(0,0,0)
	var moist:=Vector3i(1,0,0)
	store.set_edit(grass,1)
	store.set_edit(soil,2)
	store.set_edit(moist,2)
	var pages:Dictionary={"0:0:0":{0:SHAPES.SOIL_DRY,1:SHAPES.SOIL_MOIST}}
	var old_edits:=store.edits.duplicate(true)
	var left:=SHAPES.build(store,[-1,0,0],pages,40)
	var right:=SHAPES.build(store,[0,0,0],pages,41)
	if left.get("mode","")!="mixed" or right.get("mode","")!="mixed":
		check(false,"Mixed section/halo rejected")
		quit(1)
		return
	var lip:=find_face(left,Vector3i(15,0,0),0)
	check(lip.get("low",-1)==9 and lip.get("high",-1)==10 and lip.get("material",-1)==1,"Missing full-height seam lip or original material")
	var top:=find_face(right,Vector3i.ZERO,2)
	check(top.get("high",-1)==9 and top.get("material",-1)==2 and top.get("shape",-1)==SHAPES.SOIL_DRY,"Lowered top or material ID incorrect")
	check(find_face(right,Vector3i.ZERO,1).is_empty() and find_face(right,Vector3i.ZERO,0).is_empty() and find_face(right,Vector3i(1,0,0),1).is_empty(),"Duplicate internal walls")
	check(left.revision==40 and right.revision==41 and left.section==[-1,0,0],"Revision/section receipt missing")
	check(store.edits==old_edits and pages["0:0:0"].size()==2,"Candidate mutated authoritative inputs")
	var body_left:=install(left,Vector3(-16,0,0))
	var body_right:=install(right,Vector3.ZERO)
	await physics_frame
	await physics_frame
	check(floor_is(-0.5,0.5,1.0) and floor_is(0.5,0.5,0.9) and floor_is(1.5,0.5,0.9),"Real seam collider floor mismatch")
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.5,0.95,0.5),Vector3(-0.5,0.95,0.5),1))
	check(not hit.is_empty() and absf(hit.position.x)<0.001,"Real seam lip missing")
	root.remove_child(body_left)
	body_left.queue_free()
	root.remove_child(body_right)
	body_right.queue_free()
	var restored_pages:Dictionary={"0:0:0":{1:SHAPES.SOIL_MOIST}}
	var restored:=SHAPES.build(store,[0,0,0],restored_pages,42)
	if restored.get("mode","")!="mixed":
		check(false,"Restored candidate rejected")
		quit(1)
		return
	var left_restored:=SHAPES.build(store,[-1,0,0],restored_pages,42)
	check(left_restored.get("mode","")=="greedy","Shape-free neighbour did not return explicit greedy mode")
	var mesher:=MESHER.new()
	var original_mesh:=mesher.publish_mesh(mesher.build_data(store,Vector3i(-1,0,0)))
	if original_mesh==null:
		check(false,"Original neighbour mesh missing")
		quit(1)
		return
	body_left=install({"triangles":original_mesh.get_faces()},Vector3(-16,0,0))
	body_right=install(restored,Vector3.ZERO)
	await physics_frame
	await physics_frame
	check(floor_is(0.5,0.5,1.0) and floor_is(1.5,0.5,0.9),"Restored height/collider mismatch")
	check(find_face(restored,Vector3i.ZERO,0).get("low",-1)==9,"Restored neighbour lip missing")
	check(SHAPES.build(store,[0,0,0],{},43).get("mode","")=="greedy","Shape-free section should use original mesher")
	store.set_edit(Vector3i(0,1,0),3)
	check(SHAPES.build(store,[0,0,0],pages,44).is_empty(),"Stacked lowered support admitted")
	store.set_edit(Vector3i(0,1,0),0)
	store.set_temporary(soil,true)
	check(SHAPES.build(store,[0,0,0],pages,45).is_empty(),"Temporary air accepted as soil")
	store.set_temporary(soil,false)
	check(SHAPES.build(store,[0,0,0],{"0:0:0":{0:99}},46).is_empty(),"Invalid shape code accepted")
	store.remove_generated(Vector3i(0,0,-1))
	check(SHAPES.build(store,[0,0,0],pages,47).is_empty(),"Missing halo accepted")
	# Vertical seam: floor at y=-1, top at y=-0.1. A block in
	# the upper section must reject an unrestored lowered support.
	var vertical:=STORE.new()
	for center:Vector3i in [Vector3i(0,-1,0),Vector3i.ZERO]:
		vertical.set_generated_uniform(center,0)
		for d:Vector3i in MESHER.NORMALS: vertical.set_generated_uniform(center+d,0)
	vertical.set_edit(Vector3i(0,-1,0),2)
	var vp:Dictionary={"0:-1:0":{STORE.local_index(Vector3i(0,-1,0)):SHAPES.PATH}}
	var lower:=SHAPES.build(vertical,[0,-1,0],vp,48)
	check(find_face(lower,Vector3i(0,15,0),2).get("high",-1)==9,"Negative vertical seam lost lowered top")
	vertical.set_edit(Vector3i.ZERO,1)
	check(SHAPES.build(vertical,[0,-1,0],vp,49).is_empty() and SHAPES.build(vertical,[0,0,0],vp,49).is_empty(),"Vertical seam stacking admitted")
	body_left.queue_free()
	body_right.queue_free()
	print("GARDEN SECTION CANDIDATE: ",failures," failures")
	quit(0 if failures==0 else 1)
