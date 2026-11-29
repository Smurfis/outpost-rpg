extends RefCounted
## Conservative shared admission gate for player and NPC capsules. Call once
## before movement, with every active actor in the same array. This reserves
## sections touched by their current and proposed capsule bounds. Physics
## collision still belongs to CharacterBody3D and is never disabled here.
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const NAV = preload("res://scripts/world/voxel_section_navigation.gd")
const STEP = preload("res://scripts/world/voxel_step.gd")
const MAX_STEP_DISTANCE := 0.5
var stream
var nav := NAV.new()
var agents: Dictionary = {}

func _init(physical_stream) -> void:
	stream = physical_stream

## Registration does not permit spawning on unknown terrain. Call try_motion
## with zero displacement and wait for success before enabling actor physics.
func register_actor(body: CharacterBody3D, radius: float, height: float) -> bool:
	if not is_instance_valid(body) or radius <= 0.0 or radius > 2.0 or height < radius*2.0 or height > 4.0: return false
	agents[body.get_instance_id()] = {"body":weakref(body),"radius":radius,"height":height}
	return true

func unregister_actor(body: CharacterBody3D) -> void:
	if is_instance_valid(body): agents.erase(body.get_instance_id())

## Each actor's physics tick includes all other registered bodies in the
## retention set. A rejected move leaves the previous reservations intact.
func try_motion(body: CharacterBody3D, motion: Vector3) -> bool:
	if not is_instance_valid(body) or not agents.has(body.get_instance_id()): return false
	var entries: Array = []
	for id in agents.keys():
		var info: Dictionary = agents[id]
		var actor: Variant = (info.body as WeakRef).get_ref()
		if not is_instance_valid(actor):
			agents.erase(id)
			continue
		entries.append({"body":actor,"radius":info.radius,"height":info.height,"motion":motion if actor == body else Vector3.ZERO})
	return reserve_motion(entries)

## Attempt a single one-block ascent through the existing collision-tested
## step solver. All registered bodies remain reserved throughout the probe.
func try_step(body: CharacterBody3D, horizontal_motion: Vector3) -> bool:
	if not is_instance_valid(body) or not agents.has(body.get_instance_id()) or not body.is_on_floor(): return false
	if absf(horizontal_motion.y) > 0.0001 or horizontal_motion.length_squared() < 0.000001 or horizontal_motion.length() > MAX_STEP_DISTANCE: return false
	var probe := horizontal_motion + horizontal_motion.normalized()*0.48
	var entries: Array = []
	for id in agents.keys():
		var info: Dictionary = agents[id]
		var actor: Variant = (info.body as WeakRef).get_ref()
		if not is_instance_valid(actor):
			agents.erase(id)
			continue
		entries.append({"body":actor,"radius":info.radius,"height":info.height,"motion":probe if actor == body else Vector3.ZERO,"step":actor == body})
	if not reserve_motion(entries): return false
	return STEP.try_step(body,horizontal_motion,1.05) > 0.0

## Shared path planning over the same occupancy as collision. Every capsule
## footprint must have support/headroom and its section must be published.
## Callers still reserve each movement and invoke try_step for ascents.
func plan_route(body: CharacterBody3D, goal: Vector3i) -> Array[Vector3i]:
	var empty: Array[Vector3i] = []
	if stream == null or not stream.initialized or not is_instance_valid(body) or not agents.has(body.get_instance_id()): return empty
	var p := body.global_position
	var start := Vector3i(floori(p.x),floori(p.y+0.05),floori(p.z))
	var radius: float = float(agents[body.get_instance_id()].radius)
	return nav.route(stream.streamer.world.voxels,start,goal,_route_cell_ready.bind(radius))

func _route_cell_ready(cell: Vector3i, radius: float) -> bool:
	for offset in [Vector2(-radius,-radius),Vector2(radius,-radius),Vector2(-radius,radius),Vector2(radius,radius)]:
		var foot := Vector3i(floori(cell.x+0.5+offset.x),cell.y,floori(cell.z+0.5+offset.y))
		if not nav.walkable(stream.streamer.world.voxels,foot): return false
		for voxel in [foot+Vector3i.DOWN,foot,foot+Vector3i.UP]:
			if not stream.is_published(STORE.section_of(voxel)): return false
	return true

func plan_flat_route(body: CharacterBody3D, goal: Vector3i) -> Array[Vector3i]:
	var path := plan_route(body,goal)
	for cell in path:
		if cell.y != goal.y:
			var empty: Array[Vector3i] = []
			return empty
	return path

## Each entry: {body: CharacterBody3D, motion: horizontal displacement,
## radius: capsule radius, height: capsule height}. Returns false without
## changing existing retention if any actor's current or destination coverage
## is unpublished or the destination lacks flat, solid support.
func reserve_motion(entries: Array) -> bool:
	if stream == null or not stream.initialized: return false
	var required: Dictionary = {}
	var feet: Array[Vector3] = []
	for entry in entries:
		if not entry is Dictionary: return false
		var body: Variant = entry.get("body")
		var motion: Variant = entry.get("motion")
		var radius: float = float(entry.get("radius",0.0))
		var height: float = float(entry.get("height",0.0))
		var stepping: bool = bool(entry.get("step",false))
		if not is_instance_valid(body) or not body is CharacterBody3D or not motion is Vector3: return false
		if radius <= 0.0 or radius > 2.0 or height < radius*2.0 or height > 4.0: return false
		if absf(motion.y) > 0.0001 or motion.length() > (MAX_STEP_DISTANCE+0.48 if stepping else MAX_STEP_DISTANCE): return false
		var from: Vector3 = body.global_position
		var target: Vector3 = from+motion
		_collect_sections(required,from,target,radius,height+(1.1 if stepping else 0.0))
		feet.append(target)
	var all_ready := true
	var sections: Array[Vector3i] = []
	for section: Vector3i in required:
		sections.append(section)
		if not stream.show_section(section,100): all_ready = false
		if not stream.is_published(section): all_ready = false
	if not all_ready: return false
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var p: Vector3 = feet[i]
		var radius: float = float(entry.radius)
		var stepping: bool = bool(entry.get("step",false))
		var raised_support := false
		# Four support samples make the conservative flat-floor rule explicit.
		for offset in [Vector2(-radius,-radius),Vector2(radius,-radius),Vector2(-radius,radius),Vector2(radius,radius)]:
			var cell := Vector3i(floori(p.x+offset.x),floori(p.y+0.05),floori(p.z+offset.y))
			var voxels = stream.streamer.world.voxels
			if stepping:
				var overhead := cell+Vector3i(0,2,0)
				if not nav.loaded(voxels,overhead) or voxels.voxel_at(overhead) != STORE.AIR: return false
				if nav.walkable(voxels,cell+Vector3i.UP): raised_support = true
				elif not nav.walkable(voxels,cell): return false
			elif not nav.walkable(voxels,cell) and not nav.walkable(voxels,cell+Vector3i.DOWN): return false
		if stepping and not raised_support: return false
	return stream.set_actor_sections(sections)

func _collect_sections(required: Dictionary, a: Vector3, b: Vector3, radius: float, height: float) -> void:
	# Include one lower voxel of collision coverage for safe step-downs.
	var lower := Vector3(minf(a.x,b.x)-radius,minf(a.y,b.y)-1.1,minf(a.z,b.z)-radius)
	var upper := Vector3(maxf(a.x,b.x)+radius,maxf(a.y,b.y)+height,maxf(a.z,b.z)+radius)
	var low := Vector3i(floori(lower.x)>>4,floori(lower.y)>>4,floori(lower.z)>>4)
	var high := Vector3i(floori(upper.x)>>4,floori(upper.y)>>4,floori(upper.z)>>4)
	for z in range(low.z,high.z+1):
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var section := Vector3i(x,y,z)
				required[section] = true
