extends SceneTree
## Synthetic closed cave in the existing physical store/publisher. No
## owner acquisition or actual original mine release is exercised here.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const PUB=preload("res://scripts/world/voxel_section_publication.gd")
const APERTURE=preload("res://scripts/world/underground_aperture.gd")
const GREEDY=preload("res://scripts/voxel/greedy_mesher.gd")
const MATERIAL=preload("res://scripts/world/voxel_block_material.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5 CAVE: "+message)

func _run()->void:
	var store:=STORE.new()
	store.set_generated_uniform(Vector3i.ZERO,3)
	for d:Vector3i in MESHER.NORMALS: store.set_generated_uniform(d,3)
	# Supported room, three empty cells of headroom. A generated but
	# unadmitted part of that same room must not enter the native mask.
	for x:int in range(5,10):
		for z:int in range(5,10):
			for y:int in range(1,4): store.set_edit(Vector3i(x,y,z),0)
	var data:=MESHER.new().build_data(store,Vector3i.ZERO)
	var tiles:=PackedInt32Array()
	var heights:=PackedInt32Array()
	tiles.resize(256)
	heights.resize(256)
	tiles.fill(2)
	heights.fill(16)
	data["island_top_tiles"]=tiles
	data["island_heights"]=heights
	data["island_edits"]={}
	var publisher:=PUB.new()
	publisher.material=MATERIAL.create()
	root.add_child(publisher)
	publisher.set_revision("0:0:0",1)
	if not publisher.publish(data,1):
		check(false,"physical cave publication rejected")
		quit(1)
		return
	var resident:Node3D=publisher.residents["0:0:0"]
	var visual:=resident.get_node("PhysicalVisual") as MeshInstance3D
	var bodies:=resident.find_children("*","StaticBody3D",true,false)
	check(resident.get_meta("physical_island_atlas",false) and bodies.size()==1 and bodies[0].get_meta("physical_island_atlas",false),"missing atlas owner identity or duplicate collider")
	var atlas:=publisher.island_material()
	check(visual.material_override==atlas and atlas!=GREEDY.material(),"native material not isolated")
	check(atlas.get_shader_parameter("native_room_enabled")==false,"native room enabled by default")
	var vertices:PackedVector3Array=visual.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=visual.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	for i:int in range(0,vertices.size(),3):
		var geometric:Vector3=(vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i]).normalized()
		if geometric.dot(normals[i])<0.99:
			check(false,"atlas face normal disagrees with clockwise physical geometry")
			break
	var aperture:=APERTURE.new()
	root.add_child(aperture)
	var guard:=func(p:Vector3i)->bool: return p.x<=7 and STORE.section_of(p)==Vector3i.ZERO
	var seed:=Vector3i(6,1,6)
	check(aperture.refresh(store,atlas,seed,0.0,1,guard,false),"native aperture failed")
	atlas.set_shader_parameter("native_room_enabled",true)
	check(not GREEDY.material().get_shader_parameter("native_room_enabled"),"legacy shared material changed")
	check(not aperture.room_cells.is_empty(),"no supported room admitted")
	for p:Vector3i in aperture.room_cells:
		check(guard.call(p),"generated-only floor admitted")
	var floor:=Vector3(6.5,1,6.5)
	var roof:=Vector3(6.5,4,6.5)
	check(not aperture.hides(floor,Vector3.UP),"visible floor not pickable")
	check(aperture.hides(roof,Vector3.DOWN),"hidden roof not skipped")
	check(aperture.hides(Vector3(9.5,1,6.5),Vector3.UP),"unadmitted floor visible")
	check(aperture.edges.mesh==null and aperture.shape.shape==null,"unverified visual caps emitted")
	await physics_frame
	await physics_frame
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(6.5,2.5,6.5),Vector3(6.5,0.5,6.5),1)
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and absf(hit.position.y-1.0)<0.001,"physical floor lost during cutaway")
	for angle:float in [PI*0.5,PI,PI*1.5]:
		check(aperture.refresh(store,atlas,seed,angle,1,guard,false) and not aperture.hides(floor,Vector3.UP),"orbit lost visible floor")
	aperture.close()
	atlas.set_shader_parameter("native_room_enabled",false)
	check(not aperture.hides(roof,Vector3.DOWN),"closed aperture still hides picks")
	check(not aperture.refresh(store,atlas,Vector3i(9,1,6),0.0,2,guard,false),"unadmitted seed accepted")
	print("PHASE5 NATIVE CAVE: ",failures," failures")
	quit(0 if failures==0 else 1)
