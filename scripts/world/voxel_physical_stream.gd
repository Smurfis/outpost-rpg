extends Node3D
## Coordinates background occupancy preparation and main-thread section
## publication. A private worker prepares mesh data from immutable section
## snapshots; rendering and physics resources are published on the main thread.
const STREAMER = preload("res://scripts/world/voxel_section_streamer.gd")
const PUBLISHER = preload("res://scripts/world/voxel_section_publication.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const JOURNAL = preload("res://scripts/world/voxel_edit_journal.gd")
const NORMALS = preload("res://scripts/world/voxel_section_mesher.gd").NORMALS
const MAX_VISIBLE := 32
var streamer: Node
var publisher: Node3D
var visible_sections: Dictionary = {}
var actor_sections: Dictionary = {}
var pending_meshes: Dictionary = {}
var versions: Dictionary = {}
var priorities: Dictionary = {}
var published_frames: Dictionary = {}
var revision_counter := 0
var initialized := false
var max_mesh_usec := 0
var max_publication_usec := 0
var mesh_mutex := Mutex.new()
var mesh_wake := Semaphore.new()
var mesh_thread := Thread.new()
var mesh_job: Dictionary = {}
var mesh_result: Dictionary = {}
var mesh_busy := false
var mesh_stopping := false
var staged_edit: Dictionary = {}
var journal_path := ""
var journal_seed := 0
var journal_generator_version := 1
var journal_dirty := false
signal edit_published(position: Vector3i, material_id: int)

## Optional journal must be a separate user:// file. A malformed or mismatched
## record fails closed before any section or collider is published.
func configure(seed_value: int, save_path: String = "", generator_version: int = 1, terrain_profile: String = "") -> bool:
	assert(not initialized)
	if (not save_path.is_empty() and not save_path.begins_with("user://")) or generator_version < 1: return false
	streamer = STREAMER.new()
	add_child(streamer)
	streamer.configure(seed_value,terrain_profile)
	journal_path = save_path
	journal_seed = seed_value
	journal_generator_version = generator_version
	journal_dirty = false
	if not save_path.is_empty() and (FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path+".bak")):
		var loaded: Dictionary = JOURNAL.load_into(save_path,streamer.world.voxels,seed_value,generator_version)
		if not loaded.get("ok",false):
			streamer.stop()
			remove_child(streamer)
			streamer.queue_free()
			push_warning("Physical voxel journal rejected: %s" % str(loaded.get("reason","invalid")))
			return false
	publisher = PUBLISHER.new()
	if terrain_profile in [DATA.OUTPOST_PROFILE,DATA.OUTPOST_PROFILE_V1]: publisher.architecture = "terrain"
	publisher.material = preload("res://scripts/world/voxel_block_material.gd").create()
	add_child(publisher)
	mesh_stopping = false
	mesh_thread.start(_mesh_work)
	initialized = true
	return true

## Explicit checkpoint. An in-flight edit is never saved halfway through its
## publication. A failed write leaves the running edit dirty and retriable.
func save_edits() -> bool:
	if not initialized or journal_path.is_empty() or not staged_edit.is_empty(): return false
	if not JOURNAL.save(journal_path,streamer.world.voxels,journal_seed,journal_generator_version): return false
	journal_dirty = false
	return true

func show_section(section: Vector3i, priority: int = 0) -> bool:
	if not initialized: return false
	var key := STORE.section_key(section.x,section.y,section.z)
	if visible_sections.has(key):
		priorities[key] = priority
		return true
	if not visible_sections.has(key) and visible_sections.size() >= MAX_VISIBLE: return false
	visible_sections[key] = section
	priorities[key] = priority
	_mark_pending(key)
	_update_retention()
	return true

func hide_section(section: Vector3i) -> bool:
	var key := STORE.section_key(section.x,section.y,section.z)
	if actor_sections.has(key): return false
	if not visible_sections.has(key): return false
	visible_sections.erase(key)
	if not staged_edit.is_empty() and staged_edit.key == key: staged_edit.clear()
	pending_meshes.erase(key)
	priorities.erase(key)
	revision_counter += 1
	publisher.set_revision(key,revision_counter)
	if publisher.residents.has(key): publisher.unload(key)
	versions.erase(key)
	published_frames.erase(key)
	publisher.revisions.erase(key)
	_update_retention()
	return true

## The actor controller must declare occupied sections before streaming moves.
## This does not infer occupancy from the scene tree or move actors to safety.
func set_actor_sections(sections: Array[Vector3i]) -> bool:
	for section in sections:
		var key := STORE.section_key(section.x,section.y,section.z)
		if not visible_sections.has(key) or not is_published(section): return false
	actor_sections.clear()
	for section in sections:
		actor_sections[STORE.section_key(section.x,section.y,section.z)] = true
	_update_retention()
	return true

func is_published(section: Vector3i) -> bool:
	var key := STORE.section_key(section.x,section.y,section.z)
	return publisher.residents.has(key) and not pending_meshes.has(key)

## Physics synchronization is separate from successful resource publication.
func is_physics_ready(section: Vector3i) -> bool:
	var key := STORE.section_key(section.x,section.y,section.z)
	return is_published(section) and published_frames.has(key) and Engine.get_physics_frames() > int(published_frames[key])

## After a teleport or major priority change, discard queued generation.
## Still-visible sections are requested again on subsequent physics ticks;
## already-running mesh jobs are protected by their revision checks.
func cancel_pending_generation() -> void:
	if initialized: streamer.cancel_generation()

## Initial safe edit contract: one edit at a time, in an unoccupied, published
## section, away from its boundaries. Its occupancy remains unchanged while
## the replacement is built. Boundary edits need a multi-section transaction.
func request_edit(position: Vector3i, material_id: int) -> bool:
	if not initialized or not staged_edit.is_empty() or material_id < 0 or material_id > 7: return false
	for axis in [position.x,position.y,position.z]:
		if (axis & 15) == 0 or (axis & 15) == 15: return false
	var section := STORE.section_of(position)
	var key := STORE.section_key(section.x,section.y,section.z)
	if actor_sections.has(key) or not is_published(section): return false
	if streamer.world.voxels.voxel_at(position) == material_id: return false
	staged_edit = {"key":key,"position":position,"material":material_id}
	_mark_pending(key)
	return true

func _mark_pending(key: String) -> void:
	revision_counter += 1
	versions[key] = revision_counter
	pending_meshes[key] = true
	publisher.set_revision(key,versions[key])

func _update_retention() -> void:
	var keep: Dictionary = {}
	for section: Vector3i in visible_sections.values():
		keep[STORE.section_key(section.x,section.y,section.z)] = true
		for d in NORMALS:
			var p: Vector3i = section+d
			keep[STORE.section_key(p.x,p.y,p.z)] = true
	var keys: Array[String] = []
	for key: String in keep: keys.append(key)
	streamer.set_retained_sections(keys)
	var occupied: Array[String] = []
	for key: String in actor_sections: occupied.append(key)
	publisher.set_retained(occupied)

func _physics_process(_delta: float) -> void:
	if not initialized: return
	streamer.publish_ready(2,4000)
	for key: String in streamer.world.voxels.take_dirty():
		if visible_sections.has(key): _mark_pending(key)
	mesh_mutex.lock()
	var result := mesh_result
	mesh_result = {}
	if not result.is_empty(): mesh_busy = false
	var busy := mesh_busy
	mesh_mutex.unlock()
	if not result.is_empty():
		var key: String = result.key
		max_mesh_usec = maxi(max_mesh_usec,int(result.usec))
		if visible_sections.has(key) and int(versions.get(key,-1)) == int(result.revision):
			var started := Time.get_ticks_usec()
			var edit: Dictionary = result.get("edit",{})
			if not edit.is_empty() and (staged_edit.is_empty() or staged_edit != edit or actor_sections.has(key)):
				pass # State changed while the worker was busy; keep the old section.
			elif publisher.publish(result.data,int(result.revision)):
				if not edit.is_empty():
					# Material and boundary validation make this in-memory update
					# deterministic; no actor can enter this section mid-commit.
					var applied: bool = streamer.world.voxels.set_edit(edit.position,int(edit.material))
					assert(applied)
					streamer.world.voxels.dirty.erase(key)
					journal_dirty = true
					staged_edit.clear()
				pending_meshes.erase(key)
				published_frames[key] = Engine.get_physics_frames()
				if not edit.is_empty(): edit_published.emit(edit.position,int(edit.material))
			max_publication_usec = maxi(max_publication_usec,Time.get_ticks_usec()-started)
	if busy: return
	var ordered := pending_meshes.keys()
	ordered.sort_custom(func(a,b): return int(priorities.get(a,0)) > int(priorities.get(b,0)))
	for key: String in ordered:
		if not visible_sections.has(key): continue
		var p: Vector3i = visible_sections[key]
		var ready := true
		var required: Array[Vector3i] = [p]
		for d in NORMALS: required.append(p+d)
		for q in required:
			var neighbour := STORE.section_key(q.x,q.y,q.z)
			if not streamer.world.voxels.generated.has(neighbour):
				streamer.request(q.x,q.y,q.z,int(priorities.get(key,0)) + (1 if q==p else 0))
				ready = false
		if not ready: continue
		# Copy only this section and its six culling neighbours. Neither the
		# worker nor its private store can mutate the authoritative world.
		var snapshot := STORE.new()
		for q in required:
			var neighbour := STORE.section_key(q.x,q.y,q.z)
			snapshot.generated[neighbour] = streamer.world.voxels.generated[neighbour].duplicate(true)
			if streamer.world.voxels.edits.has(neighbour):
				snapshot.edits[neighbour] = streamer.world.voxels.edits[neighbour].duplicate(true)
		var edit: Dictionary = staged_edit.duplicate() if not staged_edit.is_empty() and staged_edit.key == key else {}
		if not edit.is_empty(): snapshot.set_edit(edit.position,int(edit.material))
		mesh_mutex.lock()
		mesh_job = {"key":key,"section":p,"revision":versions[key],"store":snapshot,"edit":edit}
		mesh_busy = true
		mesh_mutex.unlock()
		mesh_wake.post()
		break

func _mesh_work() -> void:
	var mesher := MESHER.new()
	while true:
		mesh_wake.wait()
		mesh_mutex.lock()
		if mesh_stopping:
			mesh_mutex.unlock()
			return
		var job := mesh_job
		mesh_job = {}
		mesh_mutex.unlock()
		var started := Time.get_ticks_usec()
		var data := mesher.build_data(job.store,job.section)
		var result := {"key":job.key,"revision":job.revision,"data":data,"edit":job.edit,"usec":Time.get_ticks_usec()-started}
		mesh_mutex.lock()
		mesh_result = result
		mesh_mutex.unlock()

func _exit_tree() -> void:
	mesh_mutex.lock()
	mesh_stopping = true
	mesh_mutex.unlock()
	mesh_wake.post()
	if mesh_thread.is_started(): mesh_thread.wait_to_finish()
