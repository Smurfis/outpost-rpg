extends SceneTree
## Isolated engine fixture: original island source, real physical stream,
## native Voxel Tools colliders, immutable page cache and barrier adapter.
## No live RPG ownership acquisition, player inventory or existing save.
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const SNAPSHOT=preload("res://scripts/world/island_section_snapshot.gd")
const ADAPTER=preload("res://scripts/world/island_column_stream_adapter.gd")
const M=ADAPTER.RESIDENCY
const LEDGER=M.LEDGER
const RES=LEDGER.RESERVATIONS
const STORE=M.STORE
var stream:STREAM
var adapter=ADAPTER.new()
var failures:=0

func _initialize()->void:
	root.set_meta("outpost_classic_restoration",true)
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("NATIVE COLUMN SEAM: "+message)

func _wait(predicate:Callable,seconds:float=180.0)->bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await physics_frame
	return false

func _run()->void:
	if not ClassDB.class_exists("VoxelMesherBlocky"):
		push_error("NATIVE COLUMN SEAM: Voxel Tools runtime required")
		quit(1); return
	stream=STREAM.new()
	root.add_child(stream)
	stream.native_section_collision_enabled=true
	if not stream.configure(64012,"",1,DATA.OUTPOST_PROFILE,384,false,true,{},384):
		quit(1); return
	var source=stream.streamer.world.island_source
	var caves:=SNAPSHOT.capture_caves(source)
	var id:="fractal_physical_goblin_mine_1_64012"
	var binding:Dictionary={"world_seed":64012,"site_id":id,"cycle":0,"layout_seed":RES.REGISTRY.cycle_seed(64012,id,0,"initial"),"caves":caves}
	var match_binding:=func(candidate:Dictionary)->bool: return candidate==binding
	var slot:="user://phase4b-column-native-%d-%d/progress.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	if not stream.bind_island_topology(binding,match_binding,match_binding) or not stream.enable_region_cache(slot):
		push_error("NATIVE COLUMN SEAM: topology or page cache unavailable")
		quit(1); return
	var ledger:=LEDGER.from_record({"version":2,"surface_trial":1,"world_seed":64012,"site_id":id,"cycle":0,"layout_seed":binding.layout_seed,"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest(caves),"roads_digest":RES.roads_digest(source.planned_roads),"areas":[[240,-192],[288,-192]]})
	var walls:=ADAPTER.BARRIERS.new()
	root.add_child(walls)
	# This fixture contains no actors or legacy scene. The live RPG must
	# supply real durable-owner and padded actor-clearance receipts.
	var no_actors:=func(_col:Vector2i)->bool: return true
	var fixture_owner:=func()->bool: return true
	if not adapter.configure(stream,walls,ledger,no_actors,fixture_owner):
		push_error("NATIVE COLUMN SEAM: adapter configuration failed")
		quit(1); return
	var cell:=Vector3i.ZERO
	var found:=false
	var east_height:=0
	for z:int in range(-190,-145):
		if posmod(z,16) in [0,15]: continue
		var h:int=source.height_at(287,z)
		var e:int=source.height_at(288,z)
		if h<0 or e<0 or absi(h-e)>1 or source.caves.has_cave(287,z) or source.caves.has_cave(288,z): continue
		cell=Vector3i(287,h,z)
		east_height=e
		found=true
		break
	if not found:
		push_error("NATIVE COLUMN SEAM: no dry original-island test seam")
		quit(1); return
	var feet:=float(maxi(cell.y,east_height))+0.1
	var at:=Vector3(287.6,feet,cell.z+0.5)
	var to:=Vector3(288.4,feet,cell.z+0.5)
	check(not adapter.motion_ready(at,to,0.4),"Unpublished seam admitted")
	if not await _wait(func()->bool: return adapter.request_motion(at,to,0.4,{})):
		push_error("NATIVE COLUMN SEAM: native recovery timed out "+str(adapter.stats()))
		quit(1); return
	check(stream.visible_sections.size()<=stream.MAX_VISIBLE and adapter.last_pins.size()<=32,"Native stream exceeded cap")
	check(adapter.edit_halo_ready(cell),"Cross-owner edit halo not ready")
	var query:=PhysicsRayQueryParameters3D.create(Vector3(cell.x+0.5,cell.y+3,cell.z+0.5),Vector3(cell.x+0.5,cell.y-1,cell.z+0.5),1)
	var hit:=root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-cell.y)<0.05 and hit.collider.get_meta("voxel_tools_collision",false),"Original native floor not preserved")
	var before:int=stream.streamer.world.voxels.voxel_at(cell)
	if before!=0 or not stream.request_edit(cell,3):
		push_error("NATIVE COLUMN SEAM: could not stage explicit cross-owner placement")
		quit(1); return
	if not await _wait(func()->bool: return stream.staged_edit.is_empty() and adapter.edit_halo_ready(cell)):
		push_error("NATIVE COLUMN SEAM: edit publication timed out")
		quit(1); return
	check(stream.streamer.world.voxels.voxel_at(cell)==3,"Placement was not published")
	var manifest:Dictionary=stream.region_cache.checkpoint_manifest()
	check(not manifest.is_empty() and not manifest.get("pages",[]).is_empty(),"Edit page was not retained")
	hit=root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-(cell.y+1))<0.05,"Placed block collider mismatches occupancy")
	var section:=STORE.section_of(cell)
	var far:=Vector2i.ZERO
	check(stream.set_actor_sections([section]),"Could not install actual stream actor pin")
	for i:int in range(32):
		adapter.tick(far,Vector2.ZERO,{}, {},0)
		await physics_frame
	check(stream.visible_sections.has(M.key(section)) and adapter.last_pins.has(M.key(section)),"Departure evicted occupied floor")
	check(stream.set_actor_sections([]),"Could not release actor pin")
	if not await _wait(func()->bool:
		adapter.tick(far,Vector2.ZERO,{}, {},0)
		return adapter.last_pins.is_empty()):
		push_error("NATIVE COLUMN SEAM: retirement timed out")
		quit(1); return
	check(not stream.visible_sections.has(M.key(section)) and not adapter.motion_ready(at,to,0.4),"Eviction left seam admitted")
	check(stream.region_cache.checkpoint_manifest()==manifest,"Retirement changed immutable checkpoint")
	if not await _wait(func()->bool: return adapter.request_motion(at,to,0.4,{})):
		push_error("NATIVE COLUMN SEAM: reentry timed out")
		quit(1); return
	check(stream.streamer.world.voxels.voxel_at(cell)==3,"Saved edit disappeared after reentry")
	hit=root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-(cell.y+1))<0.05,"Reloaded edit collider disagrees with saved occupancy")
	check(stream.visible_sections.size()<=32,"Reentry exceeded cap")
	print("NATIVE COLUMN SEAM: ",failures," failures | ",adapter.stats()," | ",slot)
	walls.queue_free()
	stream.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
