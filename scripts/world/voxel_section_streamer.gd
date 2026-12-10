extends Node
## Bounded preparation of immutable voxel bytes. The worker never touches the
## scene tree, world store, ArrayMesh, collision or navigation resources.
const WORLD = preload("res://scripts/world/expansion_voxel_world.gd")
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const ISLAND = preload("res://scripts/world/fractal_archipelago_data.gd")
const ISLAND_SNAPSHOT = preload("res://scripts/world/island_section_snapshot.gd")
const MAX_PENDING := 32
const MAX_READY := 8
const DEFAULT_RESIDENT_LIMIT := 96
signal section_ready(sx: int, sy: int, sz: int)

var world: WORLD
var seed_value := 64012
var terrain_profile := ""
var legacy_ocean_half:int=DATA.HOME_HALF
var camps_enabled:bool=false
var island_sections_enabled:=false
var island_roads: Dictionary = {}
var island_region_half := -1
var island_cave_snapshot: Dictionary = {}
var epoch := 0
var pending: Array[Dictionary] = []
var prepared: Array[Dictionary] = []
var scheduled: Dictionary = {}
var mutex := Mutex.new()
var wake := Semaphore.new()
var worker := Thread.new()
var stopping := false
var completed_count := 0
var discarded_count := 0
var longest_generation_usec := 0
var longest_publication_usec := 0
var resident_limit := DEFAULT_RESIDENT_LIMIT
var recent: Array[String] = []
var retained: Dictionary = {}

func configure(seed: int, profile: String = "", ocean_half:int=DATA.HOME_HALF,camps:bool=false, island_sections:bool=false, roads:Dictionary={}, mixed_island_half:int=-1, cave_snapshot:Dictionary={}) -> void:
	if mixed_island_half >= 0 and mixed_island_half % STORE.SIZE != 0:
		push_error("Mixed island boundary must align with voxel sections")
		return
	stop()
	seed_value = seed
	terrain_profile = profile
	legacy_ocean_half=ocean_half
	camps_enabled=camps
	island_sections_enabled=island_sections
	island_region_half=mixed_island_half
	island_roads=roads.duplicate(true)
	island_cave_snapshot=cave_snapshot.duplicate(true)
	world = WORLD.new(seed,profile)
	if island_sections_enabled:
		world.island_source=ISLAND.new(seed,true)
		world.island_source.planned_roads=island_roads.duplicate(true)
		if not island_cave_snapshot.is_empty() and not ISLAND_SNAPSHOT.apply_caves(world.island_source,island_cave_snapshot):
			push_error("Invalid island cave occupancy snapshot")
			world = null
			return
		world.island_region_half=island_region_half
	world.terrain.legacy_ocean_half=legacy_ocean_half
	world.terrain.camps_enabled=camps_enabled
	epoch = 0
	completed_count = 0
	discarded_count = 0
	longest_generation_usec = 0
	longest_publication_usec = 0
	recent.clear()
	retained.clear()
	stopping = false
	# Start the idle generator only when a section is actually requested.

func request(sx: int, sy: int, sz: int, priority: int = 0) -> bool:
	if world == null:
		return false
	var key := STORE.section_key(sx, sy, sz)
	mutex.lock()
	if stopping or world.voxels.generated.has(key):
		mutex.unlock()
		return false
	if scheduled.has(key):
		for job: Dictionary in pending:
			if job.key == key and int(job.priority) < priority:
				job.priority = priority
		pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) > int(b["priority"]))
		mutex.unlock()
		return true
	if pending.size() >= MAX_PENDING:
		mutex.unlock()
		return false
	if not worker.is_started() and worker.start(_work)!=OK:
		mutex.unlock()
		push_error("Voxel section worker could not start")
		return false
	pending.append({"sx": sx, "sy": sy, "sz": sz, "priority": priority, "epoch": epoch, "key": key})
	pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) > int(b["priority"]))
	scheduled[key] = epoch
	mutex.unlock()
	wake.post()
	return true

func cancel_generation() -> void:
	mutex.lock()
	epoch += 1
	pending.clear()
	prepared.clear()
	scheduled.clear()
	mutex.unlock()

func publish_ready(max_sections: int = 2, budget_usec: int = 4000) -> int:
	if world == null:
		return 0
	var started := Time.get_ticks_usec()
	var published := 0
	while published < max_sections and Time.get_ticks_usec() - started < budget_usec:
		mutex.lock()
		if prepared.is_empty():
			mutex.unlock()
			break
		var result: Dictionary = prepared.pop_front()
		var valid: bool = int(result["epoch"]) == epoch
		if valid:
			scheduled.erase(result["key"])
		else:
			discarded_count += 1
		mutex.unlock()
		if not valid:
			continue
		# Publication of occupancy and dirtiness stays on the main thread.
		var publication_started := Time.get_ticks_usec()
		world.publish_snapshot(int(result["sx"]), int(result["sy"]), int(result["sz"]), result["snapshot"])
		_remember(result["key"])
		longest_publication_usec = maxi(longest_publication_usec, Time.get_ticks_usec() - publication_started)
		completed_count += 1
		published += 1
		section_ready.emit(int(result["sx"]), int(result["sy"]), int(result["sz"]))
	return published

func counts() -> Dictionary:
	mutex.lock()
	var result := {"pending": pending.size(), "ready": prepared.size(), "scheduled": scheduled.size(), "epoch": epoch, "published": completed_count, "discarded": discarded_count, "resident": recent.size(), "estimated_bytes": world.voxels.estimated_bytes() if world != null else 0, "longest_generation_usec": longest_generation_usec, "longest_publication_usec": longest_publication_usec}
	mutex.unlock()
	return result

func set_retained_sections(keys: Array[String]) -> void:
	retained.clear()
	for key in keys:
		retained[key] = true
	_evict()

func _remember(key: String) -> void:
	recent.erase(key)
	recent.append(key)
	_evict()

func _evict() -> void:
	while recent.size() > resident_limit:
		var victim := ""
		for key in recent:
			if not retained.has(key):
				victim = key
				break
		if victim.is_empty():
			return # Never evict an active visual/collision owner.
		recent.erase(victim)
		var coordinates := victim.split(":")
		world.voxels.remove_generated_xyz(int(coordinates[0]), int(coordinates[1]), int(coordinates[2]))

func _work() -> void:
	var source := DATA.new(seed_value,terrain_profile) # Thread-private deterministic generator.
	var island_source = ISLAND.new(seed_value,true) if island_sections_enabled else null
	if island_source != null: island_source.planned_roads=island_roads.duplicate(true)
	if island_source != null and not island_cave_snapshot.is_empty():
		if not ISLAND_SNAPSHOT.apply_caves(island_source,island_cave_snapshot):
			push_error("Invalid worker island cave occupancy snapshot")
			return
	source.legacy_ocean_half=legacy_ocean_half
	source.camps_enabled=camps_enabled
	while true:
		wake.wait()
		mutex.lock()
		if stopping:
			mutex.unlock()
			return
		if pending.is_empty():
			mutex.unlock()
			continue
		var job: Dictionary = pending.pop_front()
		mutex.unlock()
		var generation_started := Time.get_ticks_usec()
		var sx:=int(job["sx"])
		var sy:=int(job["sy"])
		var sz:=int(job["sz"])
		var snapshot: Dictionary = WORLD.prepare_island_snapshot(island_source,sx,sy,sz) if island_source != null and WORLD.section_uses_island(sx,sz,island_region_half) else WORLD.prepare_snapshot(source,sx,sy,sz)
		mutex.lock()
		longest_generation_usec = maxi(longest_generation_usec, Time.get_ticks_usec() - generation_started)
		mutex.unlock()
		while true:
			mutex.lock()
			if stopping:
				mutex.unlock()
				return
			if int(job["epoch"]) != epoch:
				discarded_count += 1
				mutex.unlock()
				break
			if prepared.size() < MAX_READY:
				job["snapshot"] = snapshot
				prepared.append(job)
				mutex.unlock()
				break
			mutex.unlock()
			OS.delay_msec(2)

func stop() -> void:
	mutex.lock()
	stopping = true
	pending.clear()
	prepared.clear()
	scheduled.clear()
	mutex.unlock()
	wake.post()
	if worker.is_started():
		worker.wait_to_finish()

## Main-thread source refresh. The caller has already proved that every
## retained section and mesh dependency is unaffected. Join at most the
## current occupancy job; never replace the authoritative world/store.
## Pending requests are speculative and will be reissued by the existing
## physical window. Do not retain old prepared bytes or wake tokens.
func replace_island_snapshot(source,snapshot:Dictionary,discard:Array[String])->bool:
	if Engine.is_in_physics_frame() or world==null or not island_sections_enabled or source==null or source.seed!=seed_value or not source.expanded: return false
	if ISLAND_SNAPSHOT.capture_caves(source)!=snapshot or source.planned_roads!=island_roads: return false
	for key:String in discard:
		if retained.has(key) or world.voxels.edits.has(key) or world.voxels.temporary_air.has(key): return false
		var parts:=key.split(":")
		if parts.size()!=3: return false
	stop()
	# The joined worker cannot publish a late result into this epoch.
	epoch+=1
	wake=Semaphore.new()
	worker=Thread.new()
	world.island_source=source
	island_cave_snapshot=snapshot.duplicate(true)
	for key:String in discard:
		var parts:=key.split(":")
		world.voxels.remove_generated_xyz(int(parts[0]),int(parts[1]),int(parts[2]))
		recent.erase(key)
	stopping=false
	return true

func _exit_tree() -> void:
	stop()
