extends SceneTree
## Real worker + publisher with controlled flat occupancy at a signed seam.
## This is not an original-island, user-input or full RPG acceptance test.
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const STORE=STREAM.STORE
const STATE=preload("res://scripts/world/gardening_state.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const LEFT:=Vector3i(-1,4,4)
const RIGHT:=Vector3i(0,4,4)
const SECTIONS:Array[Vector3i]=[Vector3i(-1,0,0),Vector3i(0,0,0)]
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN STREAM: "+message)

func make_stream(shapes:Array=[],edits:Array=[])->Node3D:
	var stream:=STREAM.new()
	root.add_child(stream)
	stream.garden_shapes_enabled=true
	if not stream.configure(64012): return null
	var store:STORE=stream.streamer.world.voxels
	var required:Dictionary={}
	for section:Vector3i in SECTIONS:
		for d:Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
			required[section+d]=true
	for section:Vector3i in required:
		if section.y<0:
			store.set_generated_uniform(section,3)
		elif section.y>0:
			store.set_generated_uniform(section,0)
		else:
			var cells:=PackedByteArray()
			cells.resize(STORE.VOLUME)
			for y:int in range(5):
				for z:int in range(16):
					for x:int in range(16): cells[(y*16+z)*16+x]=1 if y==4 else 2
			store.set_generated_dense(section,cells)
	if not edits.is_empty() and not store.load_edits(edits): return null
	if not stream.import_surface_shapes(shapes): return null
	for section:Vector3i in SECTIONS:
		if not stream.show_section(section,100): return null
	return stream

func ready(stream)->bool:
	for section:Vector3i in SECTIONS:
		if not stream.is_physics_ready(section): return false
	return stream.staged_edit.is_empty()

func wait_ready(stream)->bool:
	var deadline:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<deadline:
		if ready(stream): return true
		await physics_frame
	return false

func floor_is(p:Vector3i,expected:float)->bool:
	var at:=Vector3(p)+Vector3(0.5,0,0.5)
	var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*4,at-Vector3.UP,1)
	var hit:=root.world_3d.direct_space_state.intersect_ray(query)
	return not hit.is_empty() and absf(hit.position.y-expected)<0.002

func _run()->void:
	var stream=make_stream()
	if stream==null or not await wait_ready(stream):
		check(false,"Controlled stream failed initial publication")
		quit(1); return
	var allow:=[true]
	var guard:=func(_p:Vector3i,_kind:String)->bool: return allow[0]
	var edit_guard:=func(_p:Vector3i,_id:int)->bool: return true
	var cover_guard:=func(_p:Vector3i)->bool: return true
	check(floor_is(LEFT,5.0) and floor_is(RIGHT,5.0),"Baseline collision differs")
	check(stream.request_surface_edits([{"position":LEFT,"shape":"soil_dry"}],guard),"Lowered seam request refused")
	check(stream.surface_shape(LEFT)=="" and not stream.hide_section(SECTIONS[1]),"Prepare changed state or lost neighbour pin")
	if not await wait_ready(stream):
		check(false,"Lowered seam publication timed out"); quit(1); return
	check(floor_is(LEFT,4.9) and floor_is(RIGHT,5.0),"Mixed height collision differs")
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(-0.5,4.95,4.5),Vector3(0.5,4.95,4.5),1)
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and absf(hit.position.x)<0.002,"Neighbour-owned 0.1 lip missing")
	for section:Vector3i in SECTIONS:
		var key:=STORE.section_key(section.x,section.y,section.z)
		var resident:Node=stream.publisher.residents[key]
		var bodies:=resident.find_children("*","StaticBody3D",true,false)
		check(bodies.size()==1 and bodies[0].get_meta("shape_aware_collision",false) and not bodies[0].get_meta("voxel_tools_collision",false),"Duplicate or incorrectly labelled collision")
	check(stream.request_surface_edits([{"position":RIGHT,"shape":"soil_moist"}],guard),"Guard cancellation setup refused")
	allow[0]=false
	if not await wait_ready(stream): check(false,"Cancelled edit did not recover"); quit(1); return
	check(stream.surface_shape(RIGHT)=="" and floor_is(RIGHT,5.0),"Late permission loss still published")
	allow[0]=true
	check(stream.request_surface_edits([{"position":RIGHT,"shape":"soil_moist"}],guard),"Neighbour lowering refused")
	if not await wait_ready(stream): check(false,"Neighbour publication timeout"); quit(1); return
	check(floor_is(RIGHT,4.9),"Moist soil height changed")
	check(root.world_3d.direct_space_state.intersect_ray(ray).is_empty(),"Equal-height seam retains a wall")
	check(not stream.request_edit(LEFT,0) and not stream.request_edit(LEFT+Vector3i.DOWN,0),"Shape-blind mining removed soil or support")
	check(not stream.request_edits([{"position":LEFT+Vector3i.UP,"material":3}],edit_guard),"Ordinary placement omitted support guard")
	var inventory:=[1]
	var receipt:=[0]
	stream.player_edit_finished.connect(func(ok:bool):
		if ok:
			inventory[0]-=1
			receipt[0]+=1)
	check(stream.request_edits([{"position":LEFT+Vector3i.UP,"material":3}],edit_guard,Callable(),Callable(),cover_guard),"Compound placement rejected")
	if not await wait_ready(stream): check(false,"Compound placement timeout"); quit(1); return
	check(stream.surface_shape(LEFT)=="" and stream.streamer.world.voxels.voxel_at(LEFT)==1 and stream.streamer.world.voxels.voxel_at(LEFT+Vector3i.UP)==3 and inventory[0]==0 and receipt[0]==1,"Support restore or one-placement accounting failed")
	check(floor_is(LEFT,6.0) and floor_is(RIGHT,4.9),"Compound placement left old collision")
	var state:=STATE.new()
	check(state.import_state({"version":1,"clock":0,"plots":[[RIGHT.x,RIGHT.y,RIGHT.z,"soil","berry",0,0,180]]}),"Garden state fixture invalid")
	var edits:Array=stream.streamer.world.voxels.serialise_edits()
	var path:="user://garden-stream-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	check(PROGRESS.save_progress(path,{"version":5,"inventory":{"stone":inventory[0]},"gardening":state.export_state(),"player_voxel_edits":edits},true),"Regional shared checkpoint rejected")
	var saved:=PROGRESS.load_progress(path)
	var restored_state:=STATE.new()
	if not restored_state.import_state(saved.get("gardening")):
		check(false,"Garden checkpoint did not reload"); quit(1); return
	var shapes:Array=[]
	for p:Vector3i in restored_state.rows: shapes.append([p.x,p.y,p.z,restored_state.surface(p,"")])
	check(shapes==stream.export_surface_shapes() and int(saved.inventory.stone)==0,"Shared checkpoint separated shape and inventory")
	stream.queue_free()
	await process_frame
	stream=make_stream(shapes,saved.player_voxel_edits)
	if stream==null or not await wait_ready(stream): check(false,"Restored stream failed"); quit(1); return
	check(floor_is(LEFT,6.0) and floor_is(RIGHT,4.9),"Checkpoint reload lost physical shapes")
	check(stream.hide_section(SECTIONS[1]) and stream.show_section(SECTIONS[1],100),"Eviction/reentry refused")
	if not await wait_ready(stream): check(false,"Reentry failed"); quit(1); return
	check(floor_is(RIGHT,4.9),"Reentry reverted soil height")
	print("GARDEN STREAM PUBLICATION: ",failures," failures")
	stream.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
