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
	# Replace existing section after staged edit. The collider must be
	# regenerated from the changed snapshot, not cached native terrain.
	store.set_edit(Vector3i(15,4,7),0)
	result=mesher.build_data(store,Vector3i.ZERO)
	result["native_collision_snapshot"]=mesher._padded(store,0,0,0)
	publisher.set_revision("0:0:0",2)
	if not publisher.publish(result,2):
		fail("edited section publication failed")
		return
	resident=publisher.residents["0:0:0"]
	bodies=resident.find_children("*","StaticBody3D",true,false)
	if bodies.size()!=1 or (require_native and (not bool(bodies[0].get_meta("voxel_tools_collision",false)) or adapter.accepted!=2)):
		fail("edited section did not use a single refreshed collider")
		return
	print("NATIVE SECTION COLLISION PASS accepted=",adapter.accepted," rejected=",adapter.rejected," unavailable=",adapter.unavailable)
	publisher.free()
	quit()
