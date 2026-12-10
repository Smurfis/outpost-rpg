extends Node3D
## Real gatherable mainland scenery. Only published terrain can own props.
## One plan or one resource allocation per tick; a small near-player window
## keeps existing RPG pick geometry, physics and harvest logic bounded.
const PLAN = preload("res://scripts/world/continental_ecology_plan.gd")
const RESOURCE = preload("res://scripts/resource_node.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const PLACEMENT = preload("res://scripts/world/prop_placement.gd")
const STATE = preload("res://scripts/world/continental_harvest_state.gd")
const ACCESS = preload("res://scripts/world/continental_settlement_access.gd")
const MAX_HISTORY := STATE.LIMIT
const RADIUS := 1
var mainland
var game: Node
var columns: Dictionary = {}
var history: Dictionary = {}
var spawned_count := 0
var peak_tick_usec := 0

func configure(world,owner_game: Node) -> void:
	mainland = world
	game = owner_game

func _remember(node: Node) -> void:
	if not node.has_meta("natural_id"): return
	var id := str(node.get_meta("natural_id"))
	if node.active and node.hits_left == node.max_hits:
		history.erase(id)
		return
	history[id] = {"hits":int(node.hits_left),"active":bool(node.active),"until":Time.get_ticks_msec()+int(maxf(0.0,float(node.cooldown))*1000.0)}
	while history.size()>MAX_HISTORY: history.erase(history.keys()[0])

func _retire(key: Vector2i) -> void:
	var entry: Dictionary = columns[key]
	var parent: Node3D = entry.root
	for node in parent.get_children(): _remember(node)
	remove_child(parent)
	parent.queue_free()
	columns.erase(key)

# Share the same reservation for new and late-planned scenery.
func _approach_conflict(at:Vector3,kind:String,size:float)->bool:
	return ACCESS.approach_conflicts(mainland.site_access,at,PLACEMENT.radius_for(kind)*maxf(1.0,size))

func _prune_unloaded() -> void:
	# An ecology column may outlive a vertical section when the hero moves
	# uphill or the stream reaches capacity. Retire any unsupported prop
	# and retry its deterministic candidate when physical ground returns.
	for key: Vector2i in columns.keys():
		var entry: Dictionary = columns[key]
		var parent: Node3D = entry.root
		var pending: Array = entry.pending
		for node in parent.get_children():
			var at: Vector3 = mainland.world_position(node.global_position)
			# A trail can finish planning after nearby resources were streamed.
			# Retire conflicting natural scenery only out of interaction range;
			# preserve harvest state and retry the candidate on future visits.
			var trail_conflict:bool=is_instance_valid(mainland.trails) and mainland.trails.conflicts(at,PLACEMENT.radius_for(str(node.kind)))
			if (trail_conflict or _approach_conflict(at,str(node.kind),float(node.environment_size))) and node.global_position.distance_to(game.hero.global_position)>8.0:
				_remember(node)
				parent.remove_child(node)
				node.queue_free()
				continue
			var floor_cell := Vector3i(floori(at.x),floori(at.y)-1,floori(at.z))
			var section := STORE.section_of(floor_cell)
			# A staged remesh is not an unload. The publisher retains its
			# existing collider until the replacement is committed. Keep
			# the live resource and its hit state during that interval.
			var section_key: String = STORE.section_key(section.x,section.y,section.z)
			if mainland.stream.publisher.residents.has(section_key):
				if not mainland.stream.is_physics_ready(section): continue
				if mainland.stream.streamer.world.voxels.voxel_at(floor_cell)!=STORE.AIR: continue
			_remember(node)
			var id := str(node.get_meta("natural_id"))
			pending.append({"id":id,"position":at-Vector3.UP*0.02,"kind":node.kind,"species":node.environment_tree_species,"size":node.environment_size})
			parent.remove_child(node)
			node.queue_free()

func _restore(node: Node,id: String) -> void:
	if not history.has(id): return
	var state: Dictionary = history[id]
	history.erase(id)
	if bool(state.active):
		node.hits_left = clampi(int(state.hits),1,node.max_hits)
		return
	var remaining := float(int(state.until)-Time.get_ticks_msec())/1000.0
	if remaining <= 0.0: return
	node.cooldown = minf(remaining,node.recovery)
	node.show_depleted()

func _spawn(entry: Dictionary,candidate: Dictionary) -> void:
	var at: Vector3 = candidate.position
	var id := str(candidate.id)
	var kind := str(candidate.kind)
	var node := RESOURCE.new()
	node.environment_size = float(candidate.size)
	node.environment_tree_species = int(candidate.species)
	node.set_meta("natural_id",id)
	var parent: Node3D = entry.root
	parent.add_child(node)
	node.global_position = mainland.scene_position(at) + Vector3.UP*0.02
	node.setup(kind,1)
	_restore(node,id)
	game.prop_placement.reserve(at+Vector3.UP*0.02,PLACEMENT.radius_for(kind),node)
	spawned_count += 1

func _candidate_state(candidate: Dictionary,hero: CharacterBody3D) -> int:
	# 0 wait, 1 spawn, -1 unsuitable. Do not trust unloaded cells as air.
	var at: Vector3 = candidate.position
	if _approach_conflict(at,str(candidate.kind),float(candidate.size)): return -1
	if is_instance_valid(mainland.trails) and mainland.trails.conflicts(at,PLACEMENT.radius_for(str(candidate.kind))): return -1
	var feet := Vector3i(floori(at.x),roundi(at.y),floori(at.z))
	var stream = mainland.stream
	for p: Vector3i in [feet+Vector3i.DOWN,feet,feet+Vector3i.UP]:
		if not stream.is_physics_ready(STORE.section_of(p)): return 0
	var voxels = stream.streamer.world.voxels
	if voxels.voxel_at(feet+Vector3i.DOWN)==STORE.AIR or voxels.voxel_at(feet)!=STORE.AIR or voxels.voxel_at(feet+Vector3i.UP)!=STORE.AIR: return -1
	# Never materialize a trunk or rock around the player's capsule.
	var scene_at:Vector3=mainland.scene_position(at)
	if not scene_at.is_finite(): return 0
	if Vector2(hero.global_position.x-scene_at.x,hero.global_position.z-scene_at.z).length()<2.4: return 0
	var query := PhysicsRayQueryParameters3D.create(scene_at+Vector3.UP*1.5,scene_at-Vector3.UP*0.8,1,[hero.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or absf(float(hit.position.y)-at.y)>0.05: return -1
	if not game.prop_placement.available(at,PLACEMENT.radius_for(str(candidate.kind))):
		return 0 if mainland.restoration_checkpoint else -1
	return 1

func tick(hero: CharacterBody3D) -> void:
	var started := Time.get_ticks_usec()
	var at:Vector3=mainland.world_position(hero.global_position)
	if not at.is_finite(): return
	var center := Vector2i(floori(at.x)>>4,floori(at.z)>>4)
	var wanted: Dictionary = {}
	var ordered: Array[Vector2i] = []
	var radius:int=2 if mainland.restoration_checkpoint else RADIUS
	for dz in range(-radius,radius+1):
		for dx in range(-radius,radius+1):
			var key := center+Vector2i(dx,dz)
			if not mainland.contains(key.x*16+8,key.y*16+8): continue
			if maxi(absi(dx),absi(dz))>RADIUS:
				var surface:int=floori(mainland.surface_y_at(key.x*16+8,key.y*16+8))-1
				if not mainland.stream.is_physics_ready(Vector3i(key.x,surface>>4,key.y)): continue
			wanted[key] = true
			ordered.append(key)
	ordered.sort_custom(func(a: Vector2i,b: Vector2i)->bool: return Vector2(a*16+Vector2i(8,8)).distance_squared_to(Vector2(at.x,at.z))<Vector2(b*16+Vector2i(8,8)).distance_squared_to(Vector2(at.x,at.z)))
	if mainland.restoration_checkpoint and ordered.size()>12:
		# Always keep the central nine columns. Within the outer ring,
		# prefer already resident scenery over a barely nearer new column.
		# This prevents a one-block movement from repeatedly swapping trees.
		ordered.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
			var da:int=maxi(absi(a.x-center.x),absi(a.y-center.y))
			var db:int=maxi(absi(b.x-center.x),absi(b.y-center.y))
			if (da<=RADIUS)!=(db<=RADIUS): return da<=RADIUS
			if da>RADIUS and columns.has(a)!=columns.has(b): return columns.has(a)
			return Vector2(a*16+Vector2i(8,8)).distance_squared_to(Vector2(at.x,at.z))<Vector2(b*16+Vector2i(8,8)).distance_squared_to(Vector2(at.x,at.z))
		)
		for key:Vector2i in ordered.slice(12): wanted.erase(key)
		ordered.resize(12)
	for key: Vector2i in columns.keys():
		if not wanted.has(key): _retire(key)
	_prune_unloaded()
	# Build candidates once per column; next ticks allocate real resources.
	for key: Vector2i in ordered:
		if columns.has(key): continue
		var root := Node3D.new()
		root.name = "Natural_%d_%d" % [key.x,key.y]
		add_child(root)
		var candidates:=PLAN.plan(mainland.source,key.x,key.y)
		if mainland.restoration_checkpoint:
			# Reserve the deterministic dungeon site before either ecology
			# or its portal is published; ordering cannot bury it in trees.
			var region:=Vector2i(floori(float(key.x)/4.0),floori(float(key.y)/4.0))
			var gate:Vector3=mainland.mainland_gate_site(region)
			if gate.is_finite():
				for index:int in range(candidates.size()-1,-1,-1):
					var candidate:Dictionary=candidates[index]
					var point:Vector3=candidate.position
					if Vector2(point.x-gate.x,point.z-gate.z).length()<2.3+PLACEMENT.radius_for(str(candidate.kind)):
						candidates.remove_at(index)
			# Reverse traversal below takes the nearest candidate first.
			candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return Vector3(a.position).distance_squared_to(at)>Vector3(b.position).distance_squared_to(at))
		columns[key] = {"root":root,"pending":candidates}
		peak_tick_usec = maxi(peak_tick_usec,Time.get_ticks_usec()-started)
		return
	for key: Vector2i in ordered:
		var entry: Dictionary = columns[key]
		var pending: Array = entry.pending
		for index in range(pending.size()-1,-1,-1):
			var candidate: Dictionary = pending[index]
			var state := _candidate_state(candidate,hero)
			if state==0: continue
			pending.remove_at(index)
			if state>0: _spawn(entry,candidate)
			peak_tick_usec = maxi(peak_tick_usec,Time.get_ticks_usec()-started)
			return
	peak_tick_usec = maxi(peak_tick_usec,Time.get_ticks_usec()-started)

func export_state() -> Dictionary:
	var snapshot := history.duplicate(true)
	var now := Time.get_ticks_msec()
	for entry: Dictionary in columns.values():
		var parent: Node3D = entry.root
		for node in parent.get_children():
			if not node.has_meta("natural_id"): continue
			var id := str(node.get_meta("natural_id"))
			snapshot.erase(id)
			if node.active and node.hits_left == node.max_hits: continue
			snapshot[id] = {"hits":int(node.hits_left),"active":bool(node.active),"until":now+int(maxf(0.0,float(node.cooldown))*1000.0)}
	return STATE.pack(snapshot,mainland.source.geography.world_seed,mainland.source.profile,now,int(Time.get_unix_time_from_system()*1000.0),mainland.half_extent,mainland.restoration_checkpoint)

func import_state(raw: Variant) -> bool:
	# Only at startup, before any resource is allocated. Never partially
	# replace a live population or restore an incompatible world profile.
	if not columns.is_empty(): return false
	var decoded := STATE.unpack(raw,mainland.source.geography.world_seed,mainland.source.profile,Time.get_ticks_msec(),int(Time.get_unix_time_from_system()*1000.0),mainland.half_extent,mainland.restoration_checkpoint)
	if not bool(decoded.get("ok",false)): return false
	history = decoded.history
	return true

func clear() -> void:
	for key: Vector2i in columns.keys(): _retire(key)
