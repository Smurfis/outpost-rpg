extends SceneTree
## Actual occupancy worker and physical publisher, with a fixture-only
## topology guard standing in for the mine registry's commit boundary.
## Does not claim full live RPG mine transaction acceptance.
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const ISLAND=preload("res://scripts/world/fractal_archipelago_data.gd")
const SNAP=preload("res://scripts/world/island_section_snapshot.gd")
const REGISTRY=preload("res://scripts/dungeons/world_site_registry.gd")
const CACHE=preload("res://scripts/world/voxel_region_cache.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
var failures:=0
var committed:Dictionary={}

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6 REFRESH: "+message)

func current(binding:Dictionary)->bool:
	return committed==binding

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var old:=ISLAND.new(64012,true)
	var next:=ISLAND.new(64012,true)
	var site:="fractal_physical_goblin_mine_1_64012"
	var seed0:int=REGISTRY.cycle_seed(64012,site,0,"initial")
	var seed1:int=REGISTRY.cycle_seed(64012,site,1,"initial")
	if not old.caves.carve_mine(old,seed0) or not next.caves.carve_mine(next,seed1):
		check(false,"seeded mine generation failed")
		quit(1)
		return
	committed={"revision":1,"world_seed":64012,"site_id":site,"cycle":0,"layout_seed":seed0,"caves":SNAP.capture_caves(old)}
	var binding:Dictionary={"revision":2,"world_seed":64012,"site_id":site,"cycle":1,"layout_seed":seed1,"caves":SNAP.capture_caves(next)}
	var union:Dictionary=committed.caves.floors.duplicate()
	union.merge(binding.caves.floors)
	union.merge(committed.caves.ceilings)
	union.merge(binding.caves.ceilings)
	var changed:Dictionary={}
	var cell:=Vector3i.ZERO
	var found:=false
	for p:Vector2i in union:
		if committed.caves.floors.get(p)==binding.caves.floors.get(p) and committed.caves.ceilings.get(p)==binding.caves.ceilings.get(p): continue
		changed[p]=true
		if not found:
			for y:int in range(ISLAND.BEDROCK,maxi(old.height_at(p.x,p.y),next.height_at(p.x,p.y))+5):
				if old.is_solid(p.x,y,p.y)!=next.is_solid(p.x,y,p.y):
					cell=Vector3i(p.x,y,p.y)
					found=true
					break
	if not found:
		check(false,"no actual changed occupancy in cycle pair")
		quit(1)
		return
	var stream:=STREAM.new()
	root.add_child(stream)
	if not stream.configure(64012,"",1,"",384,false,true,{},384,committed.caves) or not stream.bind_island_topology(committed,current,current):
		check(false,"physical stream binding failed")
		quit(1)
		return
	var store:STORE=stream.streamer.world.voxels
	var affected:=STORE.section_of(cell)
	var affected_key:=STORE.section_key(affected.x,affected.y,affected.z)
	var x:=285
	var z:=-205
	var h:int=old.height_at(x,z)
	var far:=STORE.section_of(Vector3i(x,h-1,z))
	var far_key:=STORE.section_key(far.x,far.y,far.z)
	var edit:=Vector3i(x,h+1,z)
	store.set_edit(edit,3)
	if not stream.show_section(far,1000):
		check(false,"unaffected section admission failed")
		quit(1)
		return
	var deadline:=Time.get_ticks_msec()+90000
	while not stream.is_physics_ready(far) and Time.get_ticks_msec()<deadline: await process_frame
	if not stream.is_physics_ready(far):
		check(false,"unaffected collision not synchronized")
		quit(1)
		return
	# A separate edit cache verifies the disk-only conflict path without
	# changing this live stream's store or page residency.
	var page_store:=STORE.new()
	var cache:=CACHE.new()
	var slot:="user://phase6-refresh-conflict.json"
	var manifest:=PROGRESS._write_region_manifest(slot+".regions",[[affected.x,affected.y,affected.z,0,3]])
	if manifest.is_empty() or not cache.configure(slot,page_store,manifest):
		check(false,"conflict page fixture failed")
	else:
		var col:=Vector2i(affected.x,affected.z)
		check(cache.resident.is_empty() and page_store.serialise_edits().is_empty(),"fixture unexpectedly resident")
		check(not cache.columns_edit_free({col:true}),"nonresident saved edit missed")
		check(cache.columns_edit_free({Vector2i(far.x,far.z):true}),"disjoint saved edit rejected")
		check(cache.resident.is_empty() and page_store.serialise_edits().is_empty(),"preflight admitted an edit page")
	var actor_sections:Array[Vector3i]=[far]
	check(stream.set_actor_sections(actor_sections),"unaffected actor retention failed")
	var resident:Node=stream.publisher.residents.get(far_key)
	if not is_instance_valid(resident):
		check(false,"unaffected publisher resident missing")
		quit(1)
		return
	var revision:int=stream.versions[far_key]
	var frame:int=stream.published_frames[far_key]
	var edits:=store.serialise_edits()
	# Explicitly cache the old changed section without publishing it.
	stream.streamer.world.ensure_section_xyz(affected.x,affected.y,affected.z)
	check(store.generated.has(affected_key),"old changed occupancy not cached")
	check(store.voxel_at(cell)==(3 if old.is_solid(cell.x,cell.y,cell.z) else 0) or (store.voxel_at(cell)!=0)==old.is_solid(cell.x,cell.y,cell.z),"old cache occupancy wrong")
	check(stream.prepare_island_refresh(old,next,{},binding).is_empty(),"unreported changes accepted")
	store.set_edit(cell,1 if store.voxel_at(cell)!=1 else 3)
	check(stream.prepare_island_refresh(old,next,changed,binding).is_empty(),"changed column edit accepted")
	# base_at_xyz includes player edits; only generated_at restores the
	# actual unedited source. Do not relax the runtime edit-conflict veto.
	store.set_edit(cell,store.generated_at(cell))
	check(not store.edits.has(affected_key) and store.serialise_edits()==edits,"fixture did not clear only its conflicting edit")
	# Protect an affected generated neighbour from eviction; preflight
	# must reject even when no visible mesh exists.
	stream.streamer.retained[affected_key]=true
	check(stream.prepare_island_refresh(old,next,changed,binding).is_empty(),"affected retained section accepted")
	stream.streamer.retained.erase(affected_key)
	# Queue one more old-source job, then refresh in the same main-thread
	# boundary. Old prepared data cannot enter the next generation epoch.
	stream.streamer.request(affected.x,affected.y+1,affected.z,1000)
	var plan:=stream.prepare_island_refresh(old,next,changed,binding)
	if plan.is_empty():
		check(false,"disjoint refresh preflight rejected")
		quit(1)
		return
	var epoch:int=stream.streamer.epoch
	check(not stream.commit_island_refresh(plan,binding,current),"uncommitted topology accepted")
	check(stream.island_topology_current() and store.generated.has(affected_key),"failed commit altered old source")
	committed=binding
	check(stream.commit_island_refresh(plan,binding,current),"committed refresh rejected")
	check(stream.streamer.epoch==epoch+1 and stream.island_topology_current(),"new epoch/guard unavailable")
	check(stream.streamer.world.voxels==store and not store.generated.has(affected_key),"store replaced or obsolete cache retained")
	check(store.serialise_edits()==edits,"unaffected edit changed")
	check(stream.publisher.residents.get(far_key)==resident and stream.versions.get(far_key)==revision and stream.published_frames.get(far_key)==frame and stream.actor_sections.has(far_key),"unaffected resident identity/receipt lost")
	check(stream.streamer.request(affected.x,affected.y,affected.z,1000),"fresh worker request rejected")
	deadline=Time.get_ticks_msec()+90000
	while not store.generated.has(affected_key) and Time.get_ticks_msec()<deadline: await process_frame
	check(store.generated.has(affected_key),"new worker never generated changed section")
	check((store.voxel_at(cell)!=0)==next.is_solid(cell.x,cell.y,cell.z),"new worker published old topology")
	check(stream.is_physics_ready(far) and stream.publisher.residents.get(far_key)==resident,"unaffected physical admission lost after worker restart")
	print("PHASE6 REFRESH: ",failures," failures")
	stream.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
