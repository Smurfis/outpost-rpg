extends Node3D
## Owns the Skeletal City occupation encounter. Uses only published
## physical sections, one shared retention union, and existing RPG rewards.
const CAMPS=preload("res://scripts/world/procedural_goblin_camp.gd")
const POP=preload("res://scripts/world/goblin_city_combat_population.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
var world
var game: Node
var rows: Array=[]
var active_site:String=""
var population: Node3D
var nav:=NAV.new()
var last_route_frame: int=-1
var route_searches:=0
var route_peak_usec:=0

func setup(owner,owner_game: Node) -> void:
	world=owner
	game=owner_game

func tick() -> void:
	if not world.active_overworld() or world.pending_teleport.is_finite() or not is_instance_valid(game.hero):
		suspend()
		return
	var at: Vector3=world.hero_world_position()
	# The settlement has entrance/outdoor patrol markers too. In the
	# restored adventure, activate by actual marker proximity, not the
	# underground camera classification (which can change on stairs).
	if not world.restoration_checkpoint and not world.is_underground(at):
		suspend()
		return
	var city_rows:Array=[]
	if world.source.underground_site!=null and not world.source.underground_site.plan.is_empty():
		city_rows=world.source.underground_site.plan.encounters
	var chosen:Array=[]
	var site_id:String=""
	for marker:Dictionary in city_rows:
		var feet:=Vector3(marker.position)+Vector3(0.5,0,0.5)
		if not world.restoration_checkpoint or at.distance_squared_to(feet)<=POP.RETIRE_DISTANCE*POP.RETIRE_DISTANCE:
			chosen=city_rows
			site_id="original_skeletal_city"
			break
	if site_id.is_empty() and world.restoration_checkpoint and not world.is_underground(at) and world.source.camps_enabled:
		var camp:Dictionary=_nearby_camp(at)
		if not camp.is_empty():
			site_id=camp.id
			for marker:Dictionary in camp.markers:
				var cell:Array=marker.cell
				chosen.append({"id":marker.id,"role":marker.role,"position":Vector3i(cell[0],cell[1],cell[2])})
	if site_id.is_empty():
		suspend()
		return
	if is_instance_valid(population) and active_site==site_id: return
	suspend()
	rows=chosen
	active_site=site_id
	if world.craters!=null: world.craters.set_posts(rows)
	population=POP.new()
	add_child(population)
	if not population.configure("goblin",rows,world.scene_position(Vector3.ZERO),game.hero,{
		"register":_register,"unregister":_unregister,"admit":_admit,
		"route":_route,"route_edge_ready":_route_edge_ready,"spawn_ready":_spawn_ready,"segment_ready":_segment_ready,
		"restore_state":_restore,"retire_state":_retire,"is_defeated":_defeated,"death":_death,
		"large_spawn_ready":_large_spawn_ready,"terrain_impact":_impact
	}):
		population.queue_free()
		population=null

func _nearby_camp(at:Vector3)->Dictionary:
	if not world.contains(at.x,at.z): return {}
	var rx:int=world.source.geography.cell_at(floori(at.x),CAMPS.SPACING)
	var rz:int=world.source.geography.cell_at(floori(at.z),CAMPS.SPACING)
	var best:Dictionary={}
	var best_distance:float=INF
	for dz in range(-1,2):
		for dx in range(-1,2):
			var camp:Dictionary=world.source.camp_plan_at(rx+dx,rz+dz)
			if camp.is_empty(): continue
			var cell:Array=camp.cell
			if not world.contains(cell[0],cell[2]): continue
			var distance:float=at.distance_to(Vector3(cell[0]+0.5,cell[1],cell[2]+0.5))
			if distance<=POP.RETIRE_DISTANCE and distance<best_distance:
				best=camp
				best_distance=distance
	return best

func _ready_cell(p: Vector3i) -> bool:
	return world.native_navigation_cell_ready(p)

# Route cells are scene-space integers in the existing combat actor API.
# Convert them back to logical cells before consulting the physical owner.
func _route_edge_ready(body:CharacterBody3D,from_cell:Vector3i,to_cell:Vector3i)->bool:
	var a_world:Vector3=world.world_position(Vector3(from_cell))
	var b_world:Vector3=world.world_position(Vector3(to_cell))
	if not a_world.is_finite() or not b_world.is_finite(): return false
	var a:=Vector3i(a_world.round())
	var b:=Vector3i(b_world.round())
	if not world.native_navigation_edge_ready(a,b): return false
	var radius:float=float(body.get("body_radius"))
	var height:float=float(body.get("body_height"))
	if radius>0.40:
		if a.y!=b.y: return false
		for i:int in range(3):
			var at:=Vector3(a).lerp(Vector3(b),float(i)*0.5)+Vector3(0.5,0,0.5)
			if not _footprint_ready(at,radius,height,true): return false
	return true

func _spawn_ready(at: Vector3) -> bool:
	return _large_spawn_ready(at,0.35,1.65)

func _large_spawn_ready(at: Vector3,radius: float,height: float) -> bool:
	if game.hero.global_position.distance_to(at)<3.0: return false
	if not _footprint_ready(world.world_position(at),radius,height,true): return false
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*0.5,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or absf(float(hit.position.y)-at.y)>0.05 or not hit.collider.get_meta("physical_voxel_section",false): return false
	var capsule:=CapsuleShape3D.new()
	capsule.radius=radius
	capsule.height=height
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=capsule
	query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*(height*0.5+0.025))
	query.collision_mask=3
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _footprint_ready(at: Vector3,radius: float,height: float,flat_floor: bool) -> bool:
	var store: STORE=world.stream.streamer.world.voxels
	var foot:=floori(at.y+0.15)
	for z in range(floori(at.z-radius),floori(at.z+radius)+1):
		for x in range(floori(at.x-radius),floori(at.x+radius)+1):
			if flat_floor:
				var below:=Vector3i(x,foot-1,z)
				if not world.native_navigation_voxel_ready(below) or store.voxel_at(below)==STORE.AIR: return false
			for y in range(foot,ceili(float(foot)+height)):
				var p:=Vector3i(x,y,z)
				if not world.native_navigation_voxel_ready(p) or store.voxel_at(p)!=STORE.AIR: return false
	return true

func _register(body: CharacterBody3D,radius: float,height: float) -> bool:
	if radius>0.90 or height>3.6: return false
	if not _footprint_ready(world.world_position(body.global_position),radius,height,true): return false
	return world.admit_npc(body,Vector3.ZERO)

func _unregister(body: CharacterBody3D) -> void:
	world.release_npc(body)

func _admit(body: CharacterBody3D,motion: Vector3) -> bool:
	var radius:=float(body.get("body_radius"))
	var height:=float(body.get("body_height"))
	if radius>0.40:
		var at:=body.global_position
		if absf(motion.y)>0.2: return false
		for i in range(3):
			if not _footprint_ready(world.world_position(at+motion*float(i)*0.5),radius,height,true): return false
	return world.admit_npc(body,motion)

func _route(body: CharacterBody3D,goal: Vector3) -> Variant:
	var frame:=Engine.get_physics_frames()
	if frame==last_route_frame: return null # Preserve previous route; defer work.
	last_route_frame=frame
	var started_at:=Time.get_ticks_usec()
	route_searches+=1
	var from_world:Vector3=world.world_position(body.global_position)
	var goal_world:Vector3=world.world_position(goal)
	var a:=Vector3i(floori(from_world.x),floori(from_world.y+0.15),floori(from_world.z))
	var b:=Vector3i(floori(goal_world.x),floori(goal_world.y+0.15),floori(goal_world.z))
	var result: Array[Vector3i]=[]
	if float(body.get("body_radius"))>0.40:
		result=nav.route_local(world.stream.streamer.world.voxels,a,b,func(p: Vector3i)->bool:
			return p.y==a.y and _ready_cell(p) and _footprint_ready(Vector3(p)+Vector3(0.5,0,0.5),float(body.body_radius),float(body.body_height),true),3500,world.native_navigation_voxel_ready)
	else: result=nav.route_local(world.stream.streamer.world.voxels,a,b,_ready_cell,3500,world.native_navigation_voxel_ready)
	route_peak_usec=maxi(route_peak_usec,Time.get_ticks_usec()-started_at)
	var scene_route:Array[Vector3i]=[]
	for cell:Vector3i in result: scene_route.append(Vector3i(world.scene_position(Vector3(cell))))
	return scene_route

func _segment_ready(a: Vector3,b: Vector3) -> bool:
	var count:=maxi(1,ceili(a.distance_to(b)*2.0))
	for i in range(count+1):
		var at:Vector3=world.world_position(a.lerp(b,float(i)/count))
		if not world.stream.is_physics_ready(STORE.section_of(Vector3i(at.floor()))): return false
	return true

func _impact(id: String,at: Vector3,radius: float,depth: int,recovery: float) -> bool:
	return world.craters!=null and world.craters.impact(id,world.world_position(at),radius,depth,recovery)

func _restore(id: String) -> Dictionary:
	return {"hp":game.natural_cave_encounters.get(id,32.0)} if game.natural_cave_encounters.has(id) else {}

func _defeated(id: String) -> bool:
	return game.natural_cave_encounters.has(id) and float(game.natural_cave_encounters[id])<=0.0

func _retire(id: String,state: Dictionary) -> void:
	if not _defeated(id): game.natural_cave_encounters[id]=maxf(0.0,float(state.hp))

func _death(id: String) -> void:
	if _defeated(id): return
	game.natural_cave_encounters[id]=0.0
	game.on_enemy_killed("goblin")

func snapshot_health() -> void:
	if not is_instance_valid(population): return
	for id: String in population.actors:
		var actor: Variant=population.actors[id]
		if is_instance_valid(actor) and actor.alive and not _defeated(id): game.natural_cave_encounters[id]=actor.hp

func suspend() -> void:
	active_site=""
	if is_instance_valid(population):
		population.shutdown()
		population.queue_free()
		population=null

