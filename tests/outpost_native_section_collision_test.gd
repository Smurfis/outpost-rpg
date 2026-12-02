extends SceneTree
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const NATIVE=preload("res://scripts/world/native_section_collision.gd")
const PUB=preload("res://scripts/world/voxel_section_publication.gd")

func _initialize()->void:
	call_deferred("_run")

func fail(reason:String)->void:
	push_error("NATIVE SECTION COLLISION FAIL: "+reason)
	quit(1)

func _run()->void:
	var adapter=NATIVE.new()
	var store=STORE.new()
	var mesher=MESHER.new()
	store.set_generated_uniform(Vector3i.ZERO,0)
	for direction:Vector3i in MESHER.NORMALS: store.set_generated_uniform(direction,0)
	store.set_edit(Vector3i(15,4,7),3)
	var single:Dictionary=mesher.build_data(store,Vector3i.ZERO)
	var reference:Mesh=mesher.publish_mesh(single,"terrain")
	if not adapter.exact_faces(reference.get_faces(),single.quads):
		fail("original unit cube not accepted")
		return
	var invalid:PackedVector3Array=reference.get_faces()
	invalid[0]+=Vector3(0.25,0,0)
	if adapter.exact_faces(invalid,single.quads):
		fail("non-grid triangle accepted")
		return
	store.set_edit(Vector3i(14,4,7),7)
	store.set_edit(Vector3i(16,4,7),3)
	var result:Dictionary=mesher.build_data(store,Vector3i.ZERO)
	result["native_collision_snapshot"]=mesher._padded(store,0,0,0)
	var publisher=PUB.new()
	publisher.architecture="terrain"
	publisher.material=preload("res://scripts/world/voxel_block_material.gd").create()
	publisher.native_collision=adapter
	root.add_child(publisher)
	publisher.set_revision("0:0:0",1)
	if not publisher.publish(result,1):
		fail("original publication path refused fixture")
		return
	var resident:Node3D=publisher.residents["0:0:0"]
	var bodies:Array[Node]=resident.find_children("*","StaticBody3D",true,false)
	if bodies.size()!=1 or resident.get_node_or_null("PhysicalVisual")==null:
		fail("publication lost original visual or created multiple colliders")
		return
	var require_native:bool=OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION")=="1"
	if require_native and (not bool(bodies[0].get_meta("voxel_tools_collision",false)) or adapter.accepted!=1):
		fail("native extension did not supply validated collision")
		return
	# Shift the real resident collider, independent character and camera
	# together. Mesh identity and global logical address must survive.
	var actor:=CharacterBody3D.new()
	var camera:=Camera3D.new()
	root.add_child(actor)
	root.add_child(camera)
	actor.position=Vector3(14.5,5.05,7.5)
	camera.position=actor.position+Vector3(8,12,8)
	var relative:Vector3=camera.position-actor.position
	var anchors:Array[Node3D]=[actor,camera]
	var prior_mesh:Mesh=resident.get_node("PhysicalVisual").mesh
	await physics_frame
	await physics_frame
	var query:=PhysicsRayQueryParameters3D.create(Vector3(15.5,9,7.5),Vector3(15.5,3,7.5),1)
	var hit:=root.world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty() or not is_equal_approx(hit.position.y,5.0):
		fail("Original collider unavailable before origin shift")
		return
	if not publisher.rebase_origin([0,0,0],[256,0,0],anchors):
		fail("Coordinated resident origin shift rejected")
		return
	if resident.position!=Vector3(-256,0,0) or actor.position!=Vector3(-241.5,5.05,7.5) or not (camera.position-actor.position).is_equal_approx(relative) or resident.get_node("PhysicalVisual").mesh!=prior_mesh:
		fail("Origin shift lost resident mesh or actor/camera relative placement")
		return
	if publisher.rebase_origin([256,0,0],[16384,0,0],anchors) or resident.position!=Vector3(-256,0,0):
		fail("Invalid origin shift partially moved terrain")
		return
	await physics_frame
	await physics_frame
	hit=root.world_3d.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		fail("Old collision remained at pre-shift address")
		return
	query.from.x-=256.0
	query.to.x-=256.0
	hit=root.world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty() or not is_equal_approx(hit.position.y,5.0):
		fail("Shifted terrain collider no longer supports original floor")
		return
	# Replace existing section after staged edit. The collider must be
	# regenerated from the changed snapshot, not cached native terrain.
	store.set_edit(Vector3i(15,4,7),0)
	result=mesher.build_data(store,Vector3i.ZERO)
	result["native_collision_snapshot"]=mesher._padded(store,0,0,0)
	publisher.set_revision("0:0:0",2)
	if publisher.publish(result,2,[0,0,0]):
		fail("Stale explicit frame was allowed to replace resident")
		return
	if not publisher.publish(result,2):
		fail("edited section publication failed")
		return
	resident=publisher.residents["0:0:0"]
	bodies=resident.find_children("*","StaticBody3D",true,false)
	if bodies.size()!=1 or (require_native and (not bool(bodies[0].get_meta("voxel_tools_collision",false)) or adapter.accepted!=2)):
		fail("edited section did not use a single refreshed collider")
		return
	if resident.position!=Vector3(-256,0,0):
		fail("Edited publication reverted to the old origin")
		return
	await physics_frame
	await physics_frame
	if not root.world_3d.direct_space_state.intersect_ray(query).is_empty():
		fail("Edited collision remained after origin shift")
		return
	actor.free()
	camera.free()
	print("NATIVE SECTION ORIGIN SHIFT AND EDIT PASS")
	print("NATIVE SECTION COLLISION PASS accepted=",adapter.accepted," rejected=",adapter.rejected," unavailable=",adapter.unavailable)
	publisher.free()
	# Run the same frame shift through the actual asynchronous stream
	# owner, including a section requested after the shift.
	var stream=preload("res://scripts/world/voxel_physical_stream.gd").new()
	root.add_child(stream)
	if not stream.configure(64012):
		fail("Origin stream configuration failed")
		return
	var h:int=int(stream.streamer.world.terrain.column(4,4).height)
	var section:=Vector3i(0,(h-1)>>4,0)
	if not stream.show_section(section):
		fail("Origin stream section request failed")
		return
	for tick in range(600):
		await physics_frame
		if stream.is_physics_ready(section): break
	if not stream.is_physics_ready(section):
		fail("Origin stream did not publish initial ground")
		return
	var no_anchors:Array[Node3D]=[]
	if not stream.rebase_publication([0,0,0],[256,0,-256],no_anchors) or stream.is_physics_ready(section):
		fail("Origin stream failed to reset physical admission after shift")
		return
	await physics_frame
	await physics_frame
	if not stream.is_physics_ready(section):
		fail("Origin stream did not restore physical readiness")
		return
	var adjacent:=section+Vector3i.RIGHT
	if not stream.show_section(adjacent):
		fail("Origin stream could not request a new section after shift")
		return
	for tick in range(600):
		await physics_frame
		if stream.is_physics_ready(adjacent): break
	var adjacent_key:String=STORE.section_key(adjacent.x,adjacent.y,adjacent.z)
	if not stream.is_physics_ready(adjacent) or stream.publisher.residents[adjacent_key].position!=Vector3(-240,adjacent.y*16,256):
		fail("Async worker published a section in the old coordinate frame")
		return
	print("NATIVE SECTION ASYNC ORIGIN FRAME PASS")
	stream.queue_free()
	await process_frame
	await process_frame
	# Use the real async worker, not a synthetic cube or a narrowed
	# Vector3i address. Physics remains local at signed trillion blocks.
	var far_stream=preload("res://scripts/world/voxel_physical_stream.gd").new()
	far_stream.native_section_collision_enabled=require_native
	root.add_child(far_stream)
	if not far_stream.configure(64012):
		fail("Far stream configuration failed")
		return
	var origin:Array=[1000000000000,0,-1000000000000]
	if not far_stream.rebase_publication([0,0,0],origin,no_anchors):
		fail("Far stream could not initialise local frame")
		return
	var far_h:int=int(far_stream.streamer.world.terrain.column(origin[0]+4,origin[2]+4).height)
	var far_section:Array=[origin[0]>>4,STORE.section_coord(far_h-1),-62500000000]
	var far_key:String=STORE.section_key(far_section[0],far_section[1],far_section[2])
	if not far_stream.show_logical_section(far_section,1000) or far_stream.show_logical_section([0,0,0]):
		fail("Far logical section admission did not enforce local frame")
		return
	for tick in range(600):
		await physics_frame
		if far_stream.is_logical_physics_ready(far_section): break
	if not far_stream.is_logical_physics_ready(far_section):
		fail("Far logical worker did not publish terrain")
		return
	if far_stream.publisher.residents[far_key].position!=Vector3(0,far_section[1]*16,0):
		fail("Far logical worker narrowed section coordinates")
		return
	if not far_stream.set_logical_actor_sections([far_section]) or far_stream.hide_logical_section(far_section):
		fail("Far logical actor reservation did not protect floor")
		return
	var far_actor:=CharacterBody3D.new()
	var far_camera:=Camera3D.new()
	root.add_child(far_actor)
	root.add_child(far_camera)
	far_actor.position=Vector3(4.5,far_h+0.05,4.5)
	far_camera.position=far_actor.position+Vector3(8,12,8)
	var far_anchors:Array[Node3D]=[far_actor,far_camera]
	var next:Array=[origin[0]+256,0,origin[2]-256]
	var far_query:=PhysicsRayQueryParameters3D.create(Vector3(4.5,far_h+1.0,4.5),Vector3(4.5,far_h-1.0,4.5),1)
	var before:Dictionary=root.world_3d.direct_space_state.intersect_ray(far_query)
	if before.is_empty() or not is_equal_approx(before.position.y,float(far_h)):
		fail("Far generated ground missing actual collision")
		return
	if not far_stream.rebase_publication(origin,next,far_anchors) or far_stream.is_logical_physics_ready(far_section):
		fail("Far stream could not shift occupied frame")
		return
	await physics_frame
	await physics_frame
	far_query.from+=Vector3(-256,0,256)
	far_query.to+=Vector3(-256,0,256)
	var after:Dictionary=root.world_3d.direct_space_state.intersect_ray(far_query)
	if after.is_empty() or not is_equal_approx(after.position.y,float(far_h)) or far_actor.position!=Vector3(-251.5,far_h+0.05,260.5) or not far_stream.is_logical_physics_ready(far_section):
		fail("Far origin shift lost actor or collision")
		return
	# Automatic rebase chooses the logical cell from the current local
	# actor position, not a supplied destination origin.
	var frame=preload("res://scripts/world/automatic_origin_frame.gd").new()
	if not frame.configure(far_stream,far_actor,next):
		fail("Automatic origin owner rejected the real far stream")
		return
	var logical_before:Array=frame.logical_cell_at(far_actor.global_position)
	var camera_offset:Vector3=far_camera.global_position-far_actor.global_position
	if frame.tick(far_anchors) or frame.origin!=origin or frame.logical_cell_at(far_actor.global_position)!=logical_before or not (far_camera.global_position-far_actor.global_position).is_equal_approx(camera_offset):
		fail("Automatic origin shift lost the logical actor or camera")
		return
	if far_stream.is_logical_physics_ready(far_section) or frame.tick(far_anchors):
		fail("Automatic origin shift admitted motion before physics sync")
		return
	await physics_frame
	await physics_frame
	if not frame.tick(far_anchors) or not far_stream.is_logical_physics_ready(far_section):
		fail("Automatic origin shift did not restore motion readiness")
		return
	far_query.from+=Vector3(256,0,-256)
	far_query.to+=Vector3(256,0,-256)
	after=root.world_3d.direct_space_state.intersect_ray(far_query)
	if after.is_empty() or not is_equal_approx(after.position.y,float(far_h)):
		fail("Automatically restored local frame lost ground collision")
		return
	if not far_stream.set_logical_actor_sections([]) or not far_stream.hide_logical_section(far_section):
		fail("Far stream could not retire released section")
		return
	# Request the real swept footprint across the next positive region
	# seam. Logical section addresses must stay exact before and after.
	var seam_h:int=int(far_stream.streamer.world.terrain.column(origin[0]+320,origin[2]+4).height)
	var seam_from:=Vector3(319.5,seam_h+0.05,4.5)
	var seam_to:=Vector3(320.5,seam_h+0.05,4.5)
	far_actor.position=seam_from
	far_camera.position=seam_from+camera_offset
	var admitted:bool=false
	for tick in range(600):
		await physics_frame
		if frame.admit_motion(seam_from,seam_to):
			admitted=true
			break
	if not admitted or not frame.tick(far_anchors):
		fail("Managed real terrain did not admit a seam-crossing footprint")
		return
	far_actor.position=seam_to
	far_camera.position=seam_to+camera_offset
	var seam_cell:Array=frame.logical_cell_at(seam_to)
	if frame.tick(far_anchors) or frame.origin!=[origin[0]+256,0,origin[2]] or frame.logical_cell_at(far_actor.position)!=seam_cell:
		fail("Crossing positive seam did not automatically rebase")
		return
	await physics_frame
	await physics_frame
	if not frame.tick(far_anchors) or not frame.admit_motion(far_actor.position,far_actor.position):
		fail("Automatic seam shift could not resume real physical motion")
		return
	print("NATIVE SECTION AUTOMATIC ORIGIN MOTION PASS")
	far_actor.queue_free()
	far_camera.queue_free()
	far_stream.queue_free()
	await process_frame
	await process_frame
	print("NATIVE SECTION FAR LOGICAL STREAM PASS")
	quit()
