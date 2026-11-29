extends Node
## Bounded preparation of immutable voxel bytes. The worker never touches the
## scene tree, world store, ArrayMesh, collision or navigation resources.
const WORLD = preload("res://scripts/world/expansion_voxel_world.gd")
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MAX_PENDING := 32
const MAX_READY := 8
signal section_ready(sx: int, sy: int, sz: int)

var world: WORLD
var seed_value := 64012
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

func configure(seed: int) -> void:
	stop()
	seed_value = seed
	world = WORLD.new(seed)
	epoch = 0
	completed_count = 0
	discarded_count = 0
	longest_generation_usec = 0
	longest_publication_usec = 0
	stopping = false
	worker.start(_work)

func request(sx: int, sy: int, sz: int, priority: int = 0) -> bool:
	if world == null:
		return false
	var key := STORE.section_key(sx, sy, sz)
	mutex.lock()
	if stopping or world.voxels.generated.has(key):
		mutex.unlock()
		return false
	if scheduled.has(key):
		mutex.unlock()
		return true
	if pending.size() >= MAX_PENDING:
		mutex.unlock()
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
		longest_publication_usec = maxi(longest_publication_usec, Time.get_ticks_usec() - publication_started)
		completed_count += 1
		published += 1
		section_ready.emit(int(result["sx"]), int(result["sy"]), int(result["sz"]))
	return published

func counts() -> Dictionary:
	mutex.lock()
	var result := {"pending": pending.size(), "ready": prepared.size(), "scheduled": scheduled.size(), "epoch": epoch, "published": completed_count, "discarded": discarded_count, "longest_generation_usec": longest_generation_usec, "longest_publication_usec": longest_publication_usec}
	mutex.unlock()
	return result

func _work() -> void:
	var source := DATA.new(seed_value) # Thread-private deterministic generator.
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
		var snapshot: Dictionary = WORLD.prepare_snapshot(source, int(job["sx"]), int(job["sy"]), int(job["sz"]))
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

func _exit_tree() -> void:
	stop()
