extends SceneTree
## Physical section integration of the original mountain plan and WFC city.
## No player teleport, save or graphical cutaway is used as proof of collision.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const WORLD = preload("res://scripts/world/expansion_voxel_world.gd")
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const NAV = preload("res://scripts/world/voxel_section_navigation.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const SITE = preload("res://scripts/world/continental_mountain_site.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _ready_section(stream: Node,section: Vector3i) -> bool:
	for i in 300:
		if stream.is_physics_ready(section): return true
		await create_timer(0.05).timeout
	return false

func _run() -> void:
	# Solid interior rock has no physical internal top face, but the
	# presentation slice must generate one without altering its occupancy.
	var cap_store:=STORE.new()
	cap_store.set_generated_uniform(Vector3i.ZERO,3)
	cap_store.set_generated_uniform(Vector3i.UP,3)
	var floors:=PackedInt32Array()
	floors.resize(256)
	for z in 16:
		for x in 16: floors[z*16+x]=2 if x<8 else 5
	cap_store.city_floors["0:0:0"]=floors
	var cap_data:=MESHER.new().build_data_xyz(cap_store,0,0,0,true)
	var physical_data:=MESHER.new().build_data_xyz(cap_store,0,0,0)
	var low:=false
	var high:=false
	for quad in cap_data.quads:
		if quad[0].x==2 and quad[0].y==3: low=true
		if quad[0].x==2 and quad[0].y==6: high=true
	check(low and high,"Capped visual did not expose both local floor elevations")
	for quad in physical_data.quads:
		check(quad[0].x!=2,"Physical mesh acquired a false cut face")
	check(cap_store.voxel_at(Vector3i(4,7,4))==3,"Visual cap modified physical occupancy")
	var world := WORLD.new(64012,DATA.UNDERGROUND_PROFILE)
	var source := world.terrain
	var old := DATA.new(64012,DATA.OUTPOST_PROFILE)
	check(source.column(0,512)==old.column(0,512),"Underground profile changed distant mainland")
	var site := source.underground_site
	check(site.build(64012,func(x: int,z: int)->int: return int(source.column(x,z).height)),"Original blueprint could not be embedded")
	if site.plan.is_empty():
		quit(1)
		return
	var route: Array = site.plan.route
	var keep: Vector3i = site.plan.keep
	var gate: Vector3i = site.plan.gateway
	check(route.size()>350,"Original multilevel route was lost")
	check(gate.y-keep.y>=25,"Original descent depth was lost")
	check(int(source.column(gate.x,gate.z).height)<=gate.y,"Gateway does not reach mountain surface")
	check(int(source.column(keep.x,keep.z).height)>=int(site.plan.ceiling)+4,"Keep lacks natural rock roof")
	var nav := NAV.new()
	var invalid := 0
	var jumps := 0
	for i in route.size():
		var p: Vector3i = route[i]
		for d in [Vector3i.DOWN,Vector3i.ZERO,Vector3i.UP,Vector3i(0,2,0)]:
			world.ensure_section(STORE.section_of(p+d))
		if not nav.walkable(world.voxels,p): invalid+=1
		if i>0:
			var previous: Vector3i = route[i-1]
			if absi(p.x-previous.x)+absi(p.z-previous.z)!=1 or absi(p.y-previous.y)>1: jumps+=1
	check(invalid==0,"Route contains blocked or unsupported cells: %d" % invalid)
	check(jumps==0,"Route contains disconnected steps: %d" % jumps)
	# The original three turns must remain separate physical floors.
	var layers: Dictionary = {}
	for p: Vector3i in site.plan.spiral:
		var xz := Vector2i(p.x,p.z)
		if not layers.has(xz): layers[xz]=[]
		if not layers[xz].has(p.y): layers[xz].append(p.y)
	var stacked: Array[Vector3i] = []
	for xz: Vector2i in layers:
		if layers[xz].size()>=3:
			for y in layers[xz]: stacked.append(Vector3i(xz.x,int(y),xz.y))
			break
	check(stacked.size()>=3,"Stacked spiral floors were collapsed")
	# Actual asynchronous worker + published physics, not a duplicate mesh.
	var stream := STREAM.new()
	root.add_child(stream)
	check(stream.configure(64012,"",1,DATA.UNDERGROUND_PROFILE),"Physical underground streamer failed configuration")
	var probes: Array[Vector3i] = [gate,keep]
	probes.append_array(stacked)
	var requested: Array[Vector3i] = []
	for p in probes:
		for d in [Vector3i.DOWN,Vector3i.ZERO,Vector3i.UP]:
			var section := STORE.section_of(p+d)
			if requested.has(section): continue
			requested.append(section)
			check(stream.show_section(section,100),"Underground section request rejected")
	for section in requested:
		check(await _ready_section(stream,section),"Underground section publication timed out")
	await physics_frame
	await physics_frame
	for p in probes:
		var at := Vector3(p)+Vector3(0.5,0,0.5)
		var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.5,at-Vector3.UP*0.8,1)
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		check(not hit.is_empty() and absf(float(hit.position.y)-at.y)<0.05,"Missing physical floor at %s" % str(p))
		check(stream.streamer.world.voxels.voxel_at(p)==STORE.AIR,"Live worker did not carve route at %s" % str(p))
	if OS.get_environment("OUTPOST_REQUIRE_NATIVE")=="1":
		check(stream.native_jobs>0 and stream.native_packed_jobs==stream.native_jobs and stream.gdscript_jobs==0,"Underground native direct worker not used")
	if OS.get_environment("OUTPOST_REQUIRE_GDSCRIPT")=="1":
		check(stream.native_jobs==0 and stream.gdscript_jobs>0,"Underground baseline worker not used")
	print("NATIVE UNDERGROUND WORKER native=%d gdscript=%d peak_mesh_ms=%.3f occupancy_ms=%.3f greedy_ms=%.3f arrays_ms=%.3f publication_ms=%.3f" % [stream.native_jobs,stream.gdscript_jobs,stream.max_mesh_usec/1000.0,stream.max_occupancy_usec/1000.0,stream.max_greedy_usec/1000.0,stream.max_array_usec/1000.0,stream.max_publication_usec/1000.0])
	print("PHYSICAL UNDERGROUND RESULT: %d failures | %d route cells | gateway %s | keep %s | %d physical probes" % [failures,route.size(),str(gate),str(keep),probes.size()])
	stream.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
