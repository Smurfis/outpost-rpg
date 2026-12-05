extends SceneTree
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const SHAPES=preload("res://scripts/world/gardening_section_candidate.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
var failures:=0
var shape_revision:=7
var allowed:=true

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN STREAM PREPARE: "+message)

func guard(revision:int)->bool:
	return allowed and revision==shape_revision

func wait_ready(stream:STREAM,left:Vector3i,right:Vector3i)->bool:
	for i:int in range(600):
		await physics_frame
		var dirty:Dictionary=stream.streamer.world.voxels.dirty
		if not dirty.has(STORE.section_key(left.x,left.y,left.z)) and not dirty.has(STORE.section_key(right.x,right.y,right.z)) and stream.is_physics_ready(left) and stream.is_physics_ready(right): return true
	return false

func wait_batch(stream:STREAM)->bool:
	for i:int in range(600):
		await physics_frame
		if stream.garden_prepare_status=="ready": return true
		if stream.garden_prepare_status!="preparing": return false
	return false

func find_face(data:Dictionary,cell:Vector3i,face:int)->Dictionary:
	for row:Dictionary in data.get("faces",[]):
		if row.cell==cell and row.face==face: return row
	return {}

func _run()->void:
	var stream:=STREAM.new()
	root.add_child(stream)
	if not stream.configure(64012):
		check(false,"stream setup failed")
		quit(1)
		return
	var left:=Vector3i(-1,0,0)
	var right:=Vector3i.ZERO
	var store:STORE=stream.streamer.world.voxels
	# Synthetic bounded world, real physical stream/worker/publisher.
	# Keep y/z away from section edges so only two sections are affected.
	for center:Vector3i in [left,right]:
		store.set_generated_uniform(center,0)
		for d:Vector3i in MESHER.NORMALS: store.set_generated_uniform(center+d,0)
	var p:=Vector3i(0,4,5)
	store.set_edit(p,2)
	store.set_edit(Vector3i(-1,4,5),1)
	var admitted:bool=stream.show_section(left) and stream.show_section(right)
	var initial_ready:=false
	if admitted: initial_ready=await wait_ready(stream,left,right)
	if not initial_ready:
		check(false,"initial real section publication timed out")
		quit(1)
		return
	var old_edits:=store.edits.duplicate(true)
	var old_nodes:Dictionary=stream.publisher.residents.duplicate()
	var old_frames:=stream.published_frames.duplicate()
	var changes:Array=[{"position":p,"before":SHAPES.FULL,"after":SHAPES.SOIL_DRY}]
	var pages:Dictionary={}
	var ticket:=stream.prepare_garden_shapes(changes,pages,shape_revision,guard)
	if ticket<=0:
		check(false,"valid seam prepare rejected")
		quit(1)
		return
	check(stream.prepare_garden_shapes(changes,pages,shape_revision,guard)==0,"second batch admitted")
	pages["0:0:0"]={STORE.local_index(p):SHAPES.PATH}
	changes[0].after=SHAPES.PATH
	var prepared:=await wait_batch(stream)
	if not prepared:
		check(false,"async batch failed: "+stream.garden_prepare_status)
		quit(1)
		return
	var batch:=stream.take_garden_shape_batch(ticket)
	if batch.is_empty():
		check(false,"completed batch not returned")
		quit(1)
		return
	check(batch.prepared.size()==2 and batch.sections.has("-1:0:0"),"seam neighbour not included")
	check(find_face(batch.prepared["-1:0:0"],Vector3i(15,4,5),0).get("low",-1)==9,"seam lip missing")
	check(find_face(batch.prepared["0:0:0"],p,2).get("shape",-1)==SHAPES.SOIL_DRY,"mutable caller input changed snapshot")
	check(stream.take_garden_shape_batch(ticket).is_empty(),"batch consumed twice")
	check(store.edits==old_edits and stream.publisher.residents==old_nodes and stream.published_frames==old_frames,"prepare mutated live world")
	# Reversal is preparation against proposed pages, not a live garden edit.
	# The last lowered block disappearing must rebuild both original meshes.
	var reverse:Array=[{"position":p,"before":SHAPES.SOIL_DRY,"after":SHAPES.FULL}]
	ticket=stream.prepare_garden_shapes(reverse,batch.after,shape_revision,guard)
	var reverse_ready:=false
	if ticket>0: reverse_ready=await wait_batch(stream)
	if not reverse_ready:
		check(false,"restore preparation failed")
		quit(1)
		return
	var restored:=stream.take_garden_shape_batch(ticket)
	check(restored.get("prepared",{}).size()==2,"restore did not prepare both sections")
	for data:Dictionary in restored.get("prepared",{}).values():
		check(data.get("mode","")=="greedy" and data.has("greedy_data"),"restore did not use original greedy worker")
	changes[0].after=SHAPES.SOIL_DRY
	ticket=stream.prepare_garden_shapes(changes,{},shape_revision,guard)
	check(ticket>0 and stream.cancel_garden_shape_prepare(ticket),"cancellation rejected")
	check(stream.take_garden_shape_batch(ticket).is_empty(),"cancelled result returned")
	ticket=stream.prepare_garden_shapes(changes,{},shape_revision,guard)
	check(ticket>0,"new ticket not accepted after cancellation")
	shape_revision+=1
	check(stream.take_garden_shape_batch(ticket).is_empty() and stream.garden_prepare_status=="stale","changed shape revision accepted")
	# Stale occupancy before any dirty processing must also invalidate.
	ticket=stream.prepare_garden_shapes(changes,{},shape_revision,guard)
	check(ticket>0,"occupancy stale scenario admission failed")
	store.set_edit(Vector3i(1,4,5),1)
	check(stream.take_garden_shape_batch(ticket).is_empty() and stream.garden_prepare_status=="stale","changed occupancy accepted")
	if not (await wait_ready(stream,left,right)):
		check(false,"ordinary stream did not recover after stale prepare")
		quit(1)
		return
	# Invalid shape over a stacked support is rejected by the real worker.
	store.set_edit(p+Vector3i.UP,1)
	await physics_frame
	if not await wait_ready(stream,left,right):
		check(false,"stacked ordinary geometry not ready")
		quit(1)
		return
	ticket=stream.prepare_garden_shapes(changes,{},shape_revision,guard)
	check(ticket>0,"invalid-candidate scenario failed admission")
	if ticket>0:
		var ready:=await wait_batch(stream)
		check(not ready and stream.garden_prepare_status=="failed","invalid mixed geometry fell back to full cubes")
		check(stream.take_garden_shape_batch(ticket).is_empty(),"invalid batch escaped")
	check(stream.publisher.residents.size()==2,"ordinary residents lost")
	print("GARDEN STREAM PREPARATION: ",failures," failures")
	quit(0 if failures==0 else 1)
