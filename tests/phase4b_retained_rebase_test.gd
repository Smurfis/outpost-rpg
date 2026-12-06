extends SceneTree
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("RETAINED REBASE: "+message)

func ready_pair(stream:STREAM,a:Vector3i,b:Vector3i)->bool:
	for i:int in range(600):
		await physics_frame
		if stream.is_physics_ready(a) and stream.is_physics_ready(b): return true
	return false

func floor_hit(x:float,z:float)->Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,4,z),Vector3(x,-1,z),1))

func _run()->void:
	var stream:=STREAM.new()
	root.add_child(stream)
	if not stream.configure(64012):
		check(false,"stream setup failed")
		quit(1)
		return
	var source:=Vector3i.ZERO
	var speculative:=Vector3i(-500,0,0)
	var source_key:=STORE.section_key(source.x,source.y,source.z)
	var retire_key:=STORE.section_key(speculative.x,speculative.y,speculative.z)
	var store:STORE=stream.streamer.world.voxels
	for center:Vector3i in [source,speculative]:
		store.set_generated_uniform(center,0)
		for d:Vector3i in MESHER.NORMALS: store.set_generated_uniform(center+d,0)
	store.set_edit(Vector3i.ZERO,1)
	store.set_edit(speculative*16,1)
	var admitted:bool=stream.show_section(source) and stream.show_section(speculative)
	var ready:=false
	if admitted: ready=await ready_pair(stream,source,speculative)
	if not ready:
		check(false,"initial physical sections not ready")
		quit(1)
		return
	var source_node:Node3D=stream.publisher.residents[source_key]
	var old_node:Node3D=stream.publisher.residents[retire_key]
	var old_frames:=stream.published_frames.duplicate()
	var old_versions:=stream.versions.duplicate()
	var old_edits:=store.edits.duplicate(true)
	var retire:Array[Vector3i]=[speculative]
	var none:Array[Node3D]=[]
	var occupied:Array[Vector3i]=[source,speculative]
	check(stream.set_actor_sections(occupied),"actor reservation setup failed")
	check(not stream.rebase_publication([0,0,0],[512,0,0],none,retire),"occupied retirement accepted")
	occupied=[source]
	check(stream.set_actor_sections(occupied),"source reservation setup failed")
	var bad_anchor:=Node3D.new()
	var bad:Array[Node3D]=[bad_anchor]
	check(not stream.rebase_publication([0,0,0],[512,0,0],bad,retire),"invalid anchor accepted")
	bad_anchor.free()
	# A wrong previous frame must not remove the speculative floor.
	check(not stream.rebase_publication([256,0,0],[512,0,0],none,retire),"wrong source frame accepted")
	check(stream.publisher.residents.get(source_key)==source_node and stream.publisher.residents.get(retire_key)==old_node,"rejected rebase changed resident identity")
	check(stream.visible_sections.size()==2 and stream.versions==old_versions and stream.published_frames==old_frames,"rejected rebase changed stream maps")
	check(not floor_hit(0.5,0.5).is_empty() and not floor_hit(-7999.5,0.5).is_empty(),"rejected rebase lost physical floor")
	var pins:Array[Vector3i]=[speculative]
	check(stream.set_recovery_pins(pins),"recovery reservation setup failed")
	check(not stream.rebase_publication([0,0,0],[512,0,0],none,retire),"recovery-pinned retirement accepted")
	pins.clear()
	check(stream.set_recovery_pins(pins),"recovery reservation release failed")
	# A queued section without a resident also needs retirement metadata
	# invalidation. No frame passes between request and the rebase.
	var queued:=Vector3i(-500,0,1)
	var queued_key:=STORE.section_key(queued.x,queued.y,queued.z)
	check(stream.show_section(queued),"pending speculative section admission failed")
	check(stream.pending_meshes.has(queued_key) and not stream.publisher.residents.has(queued_key),"expected an unpublished section")
	retire.append(queued)
	check(stream.rebase_publication([0,0,0],[512,0,0],none,retire),"valid retained rebase failed")
	check(stream.publisher.managed_origin==[512,0,0] and stream.publisher.residents.get(source_key)==source_node,"source resident not retained")
	check(not stream.visible_sections.has(retire_key) and not stream.publisher.residents.has(retire_key) and not stream.pending_meshes.has(retire_key) and not stream.versions.has(retire_key) and not stream.published_frames.has(retire_key) and not stream.publisher.revisions.has(retire_key),"retired section maps remain")
	check(not stream.visible_sections.has(queued_key) and not stream.pending_meshes.has(queued_key) and not stream.versions.has(queued_key) and not stream.publisher.revisions.has(queued_key),"queued section metadata survived retirement")
	check(store.edits==old_edits and stream.actor_sections.has(source_key),"rebase modified edits or occupied source reservation")
	check(not stream.is_physics_ready(source),"physics readiness granted in publication frame")
	await physics_frame
	await physics_frame
	var hit:=floor_hit(-511.5,0.5)
	check(not hit.is_empty() and absf(hit.position.y-1.0)<0.001 and stream.is_physics_ready(source),"retained floor not synchronized in new frame")
	check(stream.rebase_publication([512,0,0],[0,0,0],none),"return rebase rejected")
	await physics_frame
	await physics_frame
	hit=floor_hit(0.5,0.5)
	check(not hit.is_empty() and absf(hit.position.y-1.0)<0.001 and stream.publisher.residents.get(source_key)==source_node,"return lost retained source floor")
	# Exceptional distant-window exchange requires an exact current
	# receipt and explicit full retirement, not ordinary actor eviction.
	var player:Dictionary={source_key:source}
	var release:=stream.frozen_departure_receipt(player)
	var all:Array[Vector3i]=[source]
	check(not release.is_empty(),"frozen source receipt unavailable")
	var wrong:=release.duplicate(true)
	wrong.retained={}
	check(not stream.rebase_publication([0,0,0],[16384,0,0],none,all,wrong),"wrong actor receipt accepted")
	check(not stream.rebase_publication([0,0,0],[16384,0,0],none,all),"ordinary occupied retirement accepted")
	await physics_frame
	check(not stream.rebase_publication([0,0,0],[16384,0,0],none,all,release),"stale frame receipt accepted")
	check(stream.publisher.residents.get(source_key)==source_node and stream.actor_sections.has(source_key),"rejected distant exchange lost source")
	release=stream.frozen_departure_receipt(player)
	check(stream.rebase_publication([0,0,0],[16384,0,0],none,all,release),"valid frozen exchange failed")
	check(stream.visible_sections.is_empty() and stream.publisher.residents.is_empty() and stream.actor_sections.is_empty() and stream.publisher.retained.is_empty(),"distant exchange left active source ownership")
	check(store.edits==old_edits,"distant exchange discarded persistent edits")
	# Reconstruct the same source, not a new dummy collider.
	release=stream.frozen_departure_receipt({})
	var empty_sections:Array[Vector3i]=[]
	check(stream.rebase_publication([16384,0,0],[0,0,0],none,empty_sections,release),"empty-window return failed")
	check(stream.show_section(source),"source reconstruction refused")
	var restored:=false
	for i:int in range(600):
		await physics_frame
		if stream.is_physics_ready(source):
			restored=true
			break
	check(restored,"reconstructed floor timed out")
	if restored:
		check(stream.set_actor_sections([source]),"reconstructed actor reservation rejected")
		hit=floor_hit(0.5,0.5)
		check(not hit.is_empty() and absf(hit.position.y-1.0)<0.001 and store.edits==old_edits,"reconstructed floor or edit changed")
	print("RETAINED REBASE: ",failures," failures")
	quit(0 if failures==0 else 1)
