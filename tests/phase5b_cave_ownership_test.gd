extends SceneTree
## Real seeded natural cave and native extension, using the actual physical
## worker and off-tree owner preparation. No save, no fabricated owner.
const ISLAND=preload("res://scripts/world/fractal_archipelago_data.gd")
const CANDIDATE=preload("res://scripts/world/island_cave_ownership_candidate.gd")
const SNAPSHOT=preload("res://scripts/world/island_section_snapshot.gd")
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const NATIVE=preload("res://scripts/world/native_section_collision.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5B CAVE: "+message)

func _run()->void:
	var source:=ISLAND.new(64012,true)
	var protected:Dictionary=source.caves.floors.duplicate()
	var mine:Dictionary={}
	# The original physical renewing mine is on island zero. The other
	# original stepped caves are static and may share the candidate.
	var mine_center:Vector2i=source.islands[0].center
	for p:Vector2i in protected:
		if p.distance_to(mine_center)<60.0: mine[p]=protected[p]
	if not source.caves.install_natural(source,protected,null):
		check(false,"original natural cave unavailable")
		quit(1)
		return
	var caves:=SNAPSHOT.capture_caves(source)
	var binding:Dictionary={"caves":caves}
	var areas:Dictionary={}
	for cell:Vector2i in source.caves.natural.floors:
		var start:=Vector2i(floori(float(cell.x)/48.0)*48,floori(float(cell.y)/48.0)*48)
		areas[start]=true
	var plan:Dictionary={}
	for start:Vector2i in areas:
		plan=CANDIDATE.describe(source,Rect2i(start,Vector2i(48,48)),mine,binding,32)
		if not plan.is_empty(): break
	if plan.is_empty():
		check(false,"no eligible dry natural cave footprint; inspect original seed and candidate rejection")
		quit(1)
		return
	var area:Rect2i=plan.area
	check(CANDIDATE.describe(source,area,mine,binding,1).is_empty(),"section cap ignored")
	var blocked:=mine.duplicate()
	blocked[plan.floors.keys()[0]]=true
	check(CANDIDATE.describe(source,area,blocked,binding,32).is_empty(),"renewing mine overlap admitted")
	check(CANDIDATE.describe(source,area,mine,{"caves":{}},32).is_empty(),"stale topology admitted")
	var stream:=STREAM.new()
	root.add_child(stream)
	stream.native_section_collision_enabled=true
	if not stream.configure(64012,"",1,"",384,false,true,{},-1,caves):
		check(false,"physical island stream setup failed")
		quit(1)
		return
	var native:=NATIVE.new()
	if not native.configure():
		check(false,"native Voxel Tools extension required; fallback is not a pass")
		quit(1)
		return
	stream.publisher.native_collision=native
	var store:STORE=stream.streamer.world.voxels
	if not stream.stage_owner_handoff(plan.sections):
		check(false,"real off-tree staging failed")
		quit(1)
		return
	var ready:=false
	var deadline:=Time.get_ticks_msec()+180000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if stream.owner_handoff_ready():
			ready=true
			break
	check(ready,"native candidate timed out")
	if ready:
		check(CANDIDATE.occupancy_current(source,store,plan),"actual generated cave differs from original")
		check(CANDIDATE.prepared_current(stream,plan),"native collision or prepared atlas parity rejected")
		check(stream.publisher.residents.is_empty(),"staging published a second terrain owner")
		for item:Dictionary in stream.owner_handoff.prepared.values():
			check(not item.node.is_inside_tree(),"candidate entered the live scene")
		var key:Vector2i=plan.floors.keys()[0]
		var span:Vector2i=plan.floors[key]
		var foot:=Vector3i(key.x,span.x,key.y)
		var before:=store.voxel_at(foot)
		store.set_edit(foot,3)
		check(not CANDIDATE.occupancy_current(source,store,plan),"saved overlay silently accepted")
		check(store.voxel_at(foot)==3,"validation changed saved edit")
		store.set_edit(foot,before)
	stream.cancel_owner_handoff()
	check(stream.owner_handoff.is_empty() and stream.publisher.residents.is_empty() and stream.visible_sections.is_empty(),"cancel left candidate ownership behind")
	# Exercise the ordinary publisher on the isolated fixture after
	# cancellation, not a production ownership exchange. Actual native
	# floor and ceiling raycasts must agree with the original cave.
	var cave_cell:Vector2i=plan.floors.keys()[0]
	var cave_span:Vector2i=plan.floors[cave_cell]
	var foot_cell:=Vector3i(cave_cell.x,cave_span.x,cave_cell.y)
	var needed:Dictionary={}
	for p:Vector3i in [foot_cell+Vector3i.DOWN,foot_cell,foot_cell+Vector3i.UP]:
		var section:=STORE.section_of(p)
		needed[STORE.section_key(section.x,section.y,section.z)]=section
	for section:Vector3i in needed.values():
		check(stream.show_section(section,1000),"isolated physical floor admission failed")
	var synced:=false
	deadline=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		synced=true
		for section:Vector3i in needed.values():
			if not stream.is_physics_ready(section): synced=false
		if synced: break
	check(synced,"isolated native floor not synchronized")
	if synced:
		var feet:=Vector3(foot_cell)+Vector3(0.5,0.0,0.5)
		var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.8,feet-Vector3.UP*0.2,1)
		var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
		check(not hit.is_empty() and absf(hit.position.y-feet.y)<0.001 and hit.collider.get_meta("voxel_tools_collision",false),"real native cave floor raycast mismatch")
	print("PHASE5B CAVE: ",failures," failures; area=",area," sections=",plan.sections.size()," native accepted=",native.accepted)
	stream.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
