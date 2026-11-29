extends RefCounted
## Conservative shared admission gate for player and NPC capsules. Call once
## before movement, with every active actor in the same array. This reserves
## sections touched by their current and proposed capsule bounds. Physics
## collision still belongs to CharacterBody3D and is never disabled here.
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const NAV = preload("res://scripts/world/voxel_section_navigation.gd")
const MAX_STEP_DISTANCE := 0.5
var stream
var nav := NAV.new()

func _init(physical_stream) -> void:
	stream = physical_stream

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
		if not is_instance_valid(body) or not body is CharacterBody3D or not motion is Vector3: return false
		if radius <= 0.0 or radius > 2.0 or height < radius*2.0 or height > 4.0: return false
		if absf(motion.y) > 0.0001 or motion.length() > MAX_STEP_DISTANCE: return false
		var from: Vector3 = body.global_position
		var target: Vector3 = from+motion
		_collect_sections(required,from,target,radius,height)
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
		# Four support samples make the conservative flat-floor rule explicit.
		for offset in [Vector2(-radius,-radius),Vector2(radius,-radius),Vector2(-radius,radius),Vector2(radius,radius)]:
			var cell := Vector3i(floori(p.x+offset.x),floori(p.y+0.05),floori(p.z+offset.y))
			if not nav.walkable(stream.streamer.world.voxels,cell): return false
	return stream.set_actor_sections(sections)

func _collect_sections(required: Dictionary, a: Vector3, b: Vector3, radius: float, height: float) -> void:
	var lower := Vector3(minf(a.x,b.x)-radius,minf(a.y,b.y)-0.1,minf(a.z,b.z)-radius)
	var upper := Vector3(maxf(a.x,b.x)+radius,maxf(a.y,b.y)+height,maxf(a.z,b.z)+radius)
	var low := Vector3i(floori(lower.x)>>4,floori(lower.y)>>4,floori(lower.z)>>4)
	var high := Vector3i(floori(upper.x)>>4,floori(upper.y)>>4,floori(upper.z)>>4)
	for z in range(low.z,high.z+1):
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var section := Vector3i(x,y,z)
				required[section] = true
