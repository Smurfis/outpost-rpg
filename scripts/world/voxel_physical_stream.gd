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
const REGION_CACHE=preload("res://scripts/world/voxel_region_cache.gd")
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
const GARDEN_SHAPES=preload("res://scripts/world/gardening_section_candidate.gd")
const MAX_VISIBLE := 32
const MAX_EDIT_CELLS := 16
const MAX_EDIT_SECTIONS := 4
## Separate identity until the mixed island/mainland generator has one schema.
const ISLAND_TEST_GENERATOR_VERSION := 10001
const MIXED_TEST_GENERATOR_VERSION := 10002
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
var native_section_collision_enabled:bool=false
var max_mesh_usec := 0
var max_occupancy_usec := 0
var max_greedy_usec := 0
var max_array_usec := 0
var native_jobs := 0
var native_packed_jobs := 0
var gdscript_jobs := 0
var macro_jobs:=0
var macro_boundary_jobs:=0
var max_publication_usec := 0
var mesh_mutex := Mutex.new()
var mesh_wake := Semaphore.new()
var mesh_thread := Thread.new()
var mesh_job: Dictionary = {}
var mesh_result: Dictionary = {}
var mesh_busy := false
var mesh_stopping := false
var staged_edit: Dictionary = {}
var edit_generation := 0
var journal_path := ""
var journal_seed := 0
var journal_generator_version := 1
var journal_dirty := false
var region_cache:REGION_CACHE
var full_city_geometry := false
signal edit_published(position: Vector3i, material_id: int)
signal player_edit_finished(committed:bool)
signal section_requested(section: Vector3i)
signal section_published(section:Vector3i)
signal logical_section_published(section:Array)
signal temporary_finished(id: int,committed: bool)
var temporary_guard: Callable
var island_topology_guard: Callable
var island_topology_binding: Dictionary = {}
var owner_handoff: Dictionary = {}
## Recovery reservations are distinct from actors and cannot be evicted by
## the ordinary view window while complete-area collision is being prepared.
var recovery_pins: Dictionary = {}
var _garden_prepare:Dictionary={}
var _garden_ticket:=0
var garden_prepare_status:="idle"

func set_recovery_pins(sections: Array[Vector3i]) -> bool:
	if not initialized or sections.size() > MAX_VISIBLE: return false
	var next := {}
	for section: Vector3i in sections:
		var key := STORE.section_key(section.x,section.y,section.z)
		if next.has(key): return false
		next[key] = section
	recovery_pins = next
	return true

## Attach the already-loaded RPG island to the existing mainland store before
## any generated sections or workers exist. Never replace its journal/store.
func attach_live_island(island, manager, half: int) -> bool:
	if not initialized or not island_topology_binding.is_empty() or not visible_sections.is_empty() or not streamer.world.voxels.generated.is_empty() or streamer.worker.is_started(): return false
	if not is_instance_valid(island) or island.terrain == null or not island.terrain.expanded or half <= 0 or half % STORE.SIZE != 0 or island.terrain.seed != journal_seed: return false
	var binding: Dictionary = island.capture_section_topology(manager)
	if binding.is_empty(): return false
	var source = preload("res://scripts/world/fractal_archipelago_data.gd").new(journal_seed,island.terrain.expanded)
	source.planned_roads = island.terrain.planned_roads.duplicate(true)
	streamer.world.island_source = source
	streamer.world.island_region_half = half
	streamer.island_sections_enabled = true
	streamer.island_region_half = half
	streamer.island_roads = source.planned_roads.duplicate(true)
	if bind_island_topology(binding,island.section_topology_current.bind(manager),island.section_topology_matches_data.bind(manager)): return true
	streamer.world.island_source = null
	streamer.world.island_region_half = -1
	streamer.island_sections_enabled = false
	streamer.island_region_half = -1
	streamer.island_roads.clear()
	return false

## Stage replacement sections using this stream's existing world and edits.
## No candidate is installed in the scene tree before commit.
func stage_owner_handoff(sections: Array[Vector3i]) -> bool:
	if not initialized or not island_topology_current() or not owner_handoff.is_empty() or not staged_edit.is_empty() or not streamer.world.voxels.temporary_air.is_empty() or sections.is_empty(): return false
	var requested := {}
	for section: Vector3i in sections:
		var key := STORE.section_key(section.x,section.y,section.z)
		if requested.has(key) or visible_sections.has(key): return false
		requested[key] = section
	if visible_sections.size()+requested.size() > MAX_VISIBLE: return false
	owner_handoff = {"sections":requested,"data":{},"prepared":{}}
	for section: Vector3i in sections:
		if not show_section(section,1000):
			cancel_owner_handoff()
			return false
	return true

func owner_handoff_ready() -> bool:
	return not owner_handoff.is_empty() and not owner_handoff.prepared.is_empty() and island_topology_current()

func commit_owner_handoff(retire_nodes: Array, guard: Callable) -> bool:
	if not owner_handoff_ready() or retire_nodes.is_empty(): return false
	if not publisher.commit_owner_handoff(owner_handoff.prepared,retire_nodes,guard): return false
	for key: String in owner_handoff.sections:
		pending_meshes.erase(key)
		published_frames[key] = Engine.get_physics_frames()
		section_published.emit(owner_handoff.sections[key])
	owner_handoff.clear()
	return true

func cancel_owner_handoff() -> void:
	if owner_handoff.is_empty(): return
	var sections: Dictionary = owner_handoff.sections.duplicate()
	publisher.discard_owner_handoff(owner_handoff.prepared)
	owner_handoff.clear()
	for section: Vector3i in sections.values(): _hide_coords(_coords(section))

## Bind before requesting any section. An invalidated binding stops new
## publications and interactions; it does not remove resident collision.
## A future live owner must coordinate actor-safe replacement separately.
func bind_island_topology(binding: Dictionary, guard: Callable, validate: Callable) -> bool:
	if not initialized or not visible_sections.is_empty() or not streamer.world.voxels.generated.is_empty() or streamer.worker.is_started(): return false
	if streamer.world.island_source == null or not guard.is_valid() or not guard.call(binding) or not validate.is_valid() or not validate.call(binding): return false
	if binding.get("world_seed") != journal_seed or not binding.get("caves") is Dictionary: return false
	var copy: Dictionary = binding.duplicate(true)
	if not preload("res://scripts/world/island_section_snapshot.gd").apply_caves(streamer.world.island_source,copy.caves): return false
	streamer.island_cave_snapshot = copy.caves.duplicate(true)
	island_topology_binding = copy
	island_topology_guard = guard
	return true

func island_topology_current() -> bool:
	return island_topology_binding.is_empty() or (island_topology_guard.is_valid() and island_topology_guard.call(island_topology_binding))

## Optional journal must be a separate user:// file. A malformed or mismatched
## record fails closed before any section or collider is published.
func configure(seed_value: int, save_path: String = "", generator_version: int = 1, terrain_profile: String = "", ocean_half:int=DATA.HOME_HALF,camps:bool=false, island_sections:bool=false, island_roads:Dictionary={}, mixed_island_half:int=-1, cave_snapshot:Dictionary={}) -> bool:
	assert(not initialized)
	if (not save_path.is_empty() and not save_path.begins_with("user://")) or generator_version < 1: return false
	if not cave_snapshot.is_empty() and not island_sections: return false
	if mixed_island_half >= 0 and (not island_sections or mixed_island_half % STORE.SIZE != 0): return false
	if not save_path.is_empty():
		var expected_test_version := MIXED_TEST_GENERATOR_VERSION if mixed_island_half >= 0 else ISLAND_TEST_GENERATOR_VERSION if island_sections else -1
		if expected_test_version >= 0 and generator_version != expected_test_version: return false
		if expected_test_version < 0 and generator_version in [ISLAND_TEST_GENERATOR_VERSION,MIXED_TEST_GENERATOR_VERSION]: return false
	streamer = STREAMER.new()
	add_child(streamer)
	streamer.configure(seed_value,terrain_profile,ocean_half,camps,island_sections,island_roads,mixed_island_half,cave_snapshot)
	if streamer.world == null:
		remove_child(streamer)
		streamer.queue_free()
		return false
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
	if native_section_collision_enabled:
		publisher.native_collision=preload("res://scripts/world/native_section_collision.gd").new()
	if terrain_profile in [DATA.OUTPOST_PROFILE,DATA.OUTPOST_PROFILE_V1,DATA.UNDERGROUND_PROFILE]: publisher.architecture = "terrain"
	publisher.material = preload("res://scripts/world/voxel_block_material.gd").create()
	if is_inside_tree() and bool(get_tree().root.get_meta("outpost_classic_restoration",false)) and publisher.architecture=="terrain":
		var atlas:Texture2D=preload("res://scripts/voxel/voxel_palette.gd").get_material().albedo_texture
		publisher.material.set_shader_parameter("classic_atlas",atlas)
		publisher.material.set_shader_parameter("classic_coast_atlas",preload("res://scripts/voxel/voxel_palette.gd").coast_texture())
		publisher.material.set_shader_parameter("classic_tree_atlas",preload("res://scripts/voxel/foliage_renderer.gd").material().albedo_texture)
		publisher.material.set_shader_parameter("classic_atlas_enabled",true)

	publisher.cutaway_culling=OS.get_environment("OUTPOST_CUTAWAY_CULLING")=="1"
	publisher.screen_occlusion=OS.get_environment("OUTPOST_SCREEN_OCCLUSION")=="1"
	publisher.compress_visuals=OS.get_environment("OUTPOST_VERTEX_COMPRESSION")=="1"
	if publisher.compress_visuals: publisher.material.set_shader_parameter("section_grid_snap",true)
	add_child(publisher)
	mesh_stopping = false
	# Start the mesh worker on its first ready snapshot, not at boot.
	initialized = true
	return true

## Explicit checkpoint. An in-flight edit is never saved halfway through its
## publication. A failed write leaves the running edit dirty and retriable.
func save_edits() -> bool:
	if not initialized or journal_path.is_empty() or not staged_edit.is_empty(): return false
	if not JOURNAL.save(journal_path,streamer.world.voxels,journal_seed,journal_generator_version): return false
	journal_dirty = false
	return true

func enable_region_cache(path:String,manifest:Variant=null)->bool:
	if not initialized or region_cache!=null or not visible_sections.is_empty(): return false
	var cache:=REGION_CACHE.new()
	if not cache.configure(path,streamer.world.voxels,manifest): return false
	region_cache=cache
	return true

func _admit_region(section:Array)->bool:
	return region_cache==null or region_cache.ensure_sections(_neighbours(section))

func show_section(section: Vector3i, priority: int = 0) -> bool:
	if not initialized or not island_topology_current(): return false
	if not publisher.managed_origin.is_empty() and not _fits_origin(_coords(section),publisher.managed_origin): return false
	var key := STORE.section_key(section.x,section.y,section.z)
	if visible_sections.has(key):
		priorities[key] = priority
		return true
	if not visible_sections.has(key) and visible_sections.size() >= MAX_VISIBLE: return false
	if not _admit_region(_coords(section)): return false
	section_requested.emit(section)
	visible_sections[key] = section
	priorities[key] = priority
	_mark_pending(key)
	_update_retention()
	return true

# Existing RPG callers keep their Vector3i interface. Managed-frame callers
# can address exact far sections without narrowing to a 32-bit vector.
static func _coords(section:Variant)->Array:
	if section is Vector3i: return [section.x,section.y,section.z]
	return section

static func _section_key(section:Array)->String:
	return STORE.section_key(section[0],section[1],section[2])

static func _neighbours(section:Array)->Array:
	var result:Array=[section]
	for d:Vector3i in NORMALS:
		result.append([section[0]+d.x,section[1]+d.y,section[2]+d.z])
	return result

static func _fits_origin(section:Variant,origin:Array)->bool:
	if not section is Array or section.size()!=3: return false
	for value in section:
		if not value is int or value<-(LOGICAL.LIMIT>>4) or value>(LOGICAL.LIMIT>>4): return false
	return LOGICAL.local_position([section[0]*16,section[1]*16,section[2]*16],origin).is_finite()

func show_logical_section(section:Array,priority:int=0)->bool:
	if not initialized or not island_topology_current() or publisher.managed_origin.is_empty() or not _fits_origin(section,publisher.managed_origin): return false
	var key:String=_section_key(section)
	if visible_sections.has(key):
		priorities[key]=priority
		return true
	if visible_sections.size()>=MAX_VISIBLE or not _admit_region(section): return false
	visible_sections[key]=section.duplicate()
	priorities[key]=priority
	_mark_pending(key)
	_update_retention()
	return true

func is_logical_physics_ready(section:Array)->bool:
	if not initialized or not island_topology_current() or publisher.managed_origin.is_empty() or not _fits_origin(section,publisher.managed_origin): return false
	var key:String=_section_key(section)
	return publisher.residents.has(key) and not pending_meshes.has(key) and published_frames.has(key) and Engine.get_physics_frames()>int(published_frames[key])

func set_logical_actor_sections(sections:Array)->bool:
	var next:Dictionary={}
	for section in sections:
		if not section is Array or not is_logical_physics_ready(section): return false
		next[_section_key(section)]=true
	actor_sections=next
	_update_retention()
	return true

func hide_logical_section(section:Array)->bool:
	if not initialized or publisher.managed_origin.is_empty() or not _fits_origin(section,publisher.managed_origin): return false
	return _hide_coords(section)

func hide_section(section: Vector3i) -> bool:
	return _hide_coords(_coords(section))

func _hide_coords(section:Array)->bool:
	var key:String=_section_key(section)
	if recovery_pins.has(key): return false
	if not owner_handoff.is_empty() and owner_handoff.sections.has(key): return false
	if actor_sections.has(key) or (not staged_edit.is_empty() and staged_edit.keys_set.has(key)): return false
	# Keep transient crater owners and their seam neighbours resident until
	# recovery; bounded by the impact controller, never persisted.
	for p:Array in _neighbours(section):
		if streamer.world.voxels.temporary_air.has(_section_key(p)): return false
	if not visible_sections.has(key): return false
	visible_sections.erase(key)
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
func set_actor_sections(sections: Array[Vector3i], allow_jump_motion:bool=false) -> bool:
	for section in sections:
		var key := STORE.section_key(section.x,section.y,section.z)
		if not visible_sections.has(key) or (not is_published(section) and not (allow_jump_motion and is_jump_motion_ready(section))): return false
	var next: Dictionary={}
	for section in sections:
		next[STORE.section_key(section.x,section.y,section.z)] = true
	if next==actor_sections: return true
	actor_sections=next
	# All occupied sections are already visible. Only publisher occupancy
	# changes, not the retained generated halo.
	var occupied: Array[String]=[]
	for key: String in actor_sections: occupied.append(key)
	publisher.set_retained(occupied)
	return true

func is_published(section: Vector3i) -> bool:
	if not island_topology_current(): return false
	var key := STORE.section_key(section.x,section.y,section.z)
	return publisher.residents.has(key) and not pending_meshes.has(key)

## Physics synchronization is separate from successful resource publication.
func is_physics_ready(section: Vector3i) -> bool:
	var key := STORE.section_key(section.x,section.y,section.z)
	return is_published(section) and published_frames.has(key) and Engine.get_physics_frames() > int(published_frames[key])

# The future RPG region controller calls this only at a coordinated
# physics boundary with movement paused and ALL local actor roots supplied.
# Worker snapshots use logical section keys and local mesh vertices, so
# pending results remain valid; their publication uses the new frame.
# Never shift during an inventory/terrain transaction or temporary crater.
func rebase_publication(previous:Array,next:Array,anchors:Array[Node3D])->bool:
	if not initialized or not owner_handoff.is_empty() or not staged_edit.is_empty() or not streamer.world.voxels.temporary_air.is_empty(): return false
	for section in visible_sections.values():
		if not _fits_origin(_coords(section),next): return false
	if not publisher.rebase_origin(previous,next,anchors): return false
	for key:String in publisher.residents:
		published_frames[key]=Engine.get_physics_frames()
	return true

# CODEX REVIEW: movement during a jump edit may use only the exact old
# synchronized resident captured at admission. This is NOT publication
# readiness for picking, new edits, recovery, teleport or ownership.
func is_jump_motion_ready(section:Vector3i)->bool:
	if is_physics_ready(section): return true
	if staged_edit.is_empty() or not island_topology_current(): return false
	var key:=STORE.section_key(section.x,section.y,section.z)
	var retained:Dictionary=staged_edit.get("jump_motion_receipts",{}).get(key,{})
	if retained.is_empty() or not visible_sections.has(key) or not pending_meshes.has(key): return false
	var resident:Node=publisher.residents.get(key)
	return is_instance_valid(resident) and resident.is_inside_tree() and not resident.is_queued_for_deletion() and resident.get_instance_id()==int(retained.id) and int(published_frames.get(key,-1))==int(retained.frame)

## After a teleport or major priority change, discard queued generation.
## Still-visible sections are requested again on subsequent physics ticks;
## already-running mesh jobs are protected by their revision checks.
func cancel_pending_generation() -> void:
	if initialized:
		cancel_owner_handoff()
		if not _garden_prepare.is_empty():
			_garden_prepare={}
			garden_prepare_status="stale"
		streamer.cancel_generation()

## Conservative transaction: all affected sections must be published and
## unoccupied, including face neighbours touched by boundary edits. The
## old occupancy/colliders remain authoritative until the group commits.
func request_edit(position: Vector3i, material_id: int) -> bool:
	return request_edits([{"position":position,"material":material_id}])

# CODEX REVIEW: optional admission-only guard and bounded publication gate
# allow one explicitly requested construction-jump placement to prepare
# while the hero clears the cell. The original commit guard is mandatory
# and unchanged at publication. Gate: -1 abort, 0 wait, 1 proceed.
func request_edits(changes: Array, guard:Callable=Callable(), admission_guard:Callable=Callable(), publication_gate:Callable=Callable()) -> bool:
	if admission_guard.is_valid()!=publication_gate.is_valid() or (admission_guard.is_valid() and not guard.is_valid()): return false
	if not initialized or not island_topology_current() or not owner_handoff.is_empty() or not staged_edit.is_empty() or changes.is_empty() or changes.size()>MAX_EDIT_CELLS: return false
	# Permanent edits cannot race temporary support or regeneration.
	if not streamer.world.voxels.temporary_air.is_empty(): return false
	var keys_set: Dictionary = {}
	var seen: Dictionary = {}
	var rows: Array[Dictionary] = []
	for raw in changes:
		if not raw is Dictionary or not raw.get("position") is Vector3i or not raw.get("material") is int: return false
		var position: Vector3i = raw.position
		var material_id: int = raw.material
		if material_id<0 or material_id>7 or seen.has(position): return false
		# An absent generated snapshot is unknown, not empty terrain. Check
		# publication before either occupancy or caller-supplied guards read it.
		var section := STORE.section_of(position)
		if not streamer.world.voxels.generated.has(STORE.section_key(section.x,section.y,section.z)) or not is_physics_ready(section): return false
		if streamer.world.voxels.voxel_at(position)==material_id: return false
		if admission_guard.is_valid():
			if not admission_guard.call(position,material_id): return false
		elif guard.is_valid() and not guard.call(position,material_id): return false
		seen[position] = true
		rows.append({"position":position,"material":material_id})
		keys_set[STORE.section_key(section.x,section.y,section.z)] = section
		for d in NORMALS:
			var adjacent := STORE.section_of(position+d)
			if adjacent!=section: keys_set[STORE.section_key(adjacent.x,adjacent.y,adjacent.z)] = adjacent
	if keys_set.size()>MAX_EDIT_SECTIONS: return false
	for key: String in keys_set:
		if guard.is_valid():
			if not is_physics_ready(keys_set[key]): return false
		elif actor_sections.has(key) or not is_published(keys_set[key]): return false
	var jump_motion_receipts:Dictionary={}
	if publication_gate.is_valid():
		for key:String in keys_set:
			var resident:Node=publisher.residents.get(key)
			if not is_instance_valid(resident) or not resident.is_inside_tree() or resident.is_queued_for_deletion(): return false
			jump_motion_receipts[key]={"id":resident.get_instance_id(),"frame":published_frames[key]}
	edit_generation += 1
	staged_edit = {"id":edit_generation,"keys_set":keys_set,"rows":rows,"prepared":{},"guard":guard,"player":guard.is_valid(),"publication_gate":publication_gate,"jump_motion_receipts":jump_motion_receipts}
	for key: String in keys_set: _mark_pending(key)
	return true

## Asynchronous temporary removal/restoration. Caller supplies a precise
## actor clearance guard. Permanent journal and base occupancy are untouched.
func request_temporary(changes: Array) -> int:
	if not initialized or not island_topology_current() or not owner_handoff.is_empty() or not staged_edit.is_empty() or changes.is_empty() or changes.size()>MAX_EDIT_CELLS or not temporary_guard.is_valid(): return 0
	var keys_set: Dictionary={}
	var seen: Dictionary={}
	var rows: Array[Dictionary]=[]
	var store: STORE=streamer.world.voxels
	for raw in changes:
		if not raw is Dictionary or not raw.get("position") is Vector3i or not raw.get("remove") is bool: return 0
		var p: Vector3i=raw.position
		var remove: bool=raw.remove
		if seen.has(p) or store.has_temporary(p)==remove: return 0
		var section:=STORE.section_of(p)
		if not store.generated.has(STORE.section_key(section.x,section.y,section.z)) or not is_physics_ready(section): return 0
		if store.base_at_xyz(p.x,p.y,p.z)==STORE.AIR or not temporary_guard.call(p,remove): return 0
		seen[p]=true
		rows.append({"position":p,"remove":remove})
		keys_set[STORE.section_key(section.x,section.y,section.z)]=section
		for d in NORMALS:
			var adjacent:=STORE.section_of(p+d)
			if adjacent!=section: keys_set[STORE.section_key(adjacent.x,adjacent.y,adjacent.z)]=adjacent
	if keys_set.size()>MAX_EDIT_SECTIONS: return 0
	for key: String in keys_set:
		if not is_physics_ready(keys_set[key]): return 0
	edit_generation+=1
	staged_edit={"id":edit_generation,"keys_set":keys_set,"rows":rows,"prepared":{},"temporary":true}
	for key: String in keys_set: _mark_pending(key)
	return edit_generation

func _abort_temporary() -> void:
	var aborted: Dictionary=staged_edit
	staged_edit={}
	# Keep old physical residents; rebuild authoritative occupancy normally.
	for key: String in aborted.keys_set: _mark_pending(key)
	temporary_finished.emit(int(aborted.id),false)

func _abort_player_edit()->void:
	var aborted:Dictionary=staged_edit
	staged_edit={}
	for key:String in aborted.keys_set: _mark_pending(key)
	player_edit_finished.emit(false)

func _try_commit_edit() -> void:
	if staged_edit.is_empty(): return
	var gate:Callable=staged_edit.get("publication_gate",Callable())
	var gate_state:=1
	if gate.is_valid():
		gate_state=int(gate.call())
		if gate_state<0:
			_abort_player_edit()
			return
	var prepared: Dictionary = staged_edit.prepared
	var entries: Array = []
	for key: String in staged_edit.keys_set:
		if not prepared.has(key): return
		if not visible_sections.has(key) or (not staged_edit.get("temporary",false) and not staged_edit.get("player",false) and actor_sections.has(key)) or int(prepared[key].revision)!=int(versions.get(key,-1)):
			prepared.erase(key)
			return
		entries.append(prepared[key])
	if gate_state==0: return
	var temporary: bool=staged_edit.get("temporary",false)
	if temporary:
		for row: Dictionary in staged_edit.rows:
			if not temporary_guard.is_valid() or not temporary_guard.call(row.position,row.remove):
				_abort_temporary()
				return
	if staged_edit.get("player",false):
		var guard:Callable=staged_edit.guard
		for row:Dictionary in staged_edit.rows:
			if not guard.is_valid() or not guard.call(row.position,int(row.material)):
				_abort_player_edit()
				return
	var started := Time.get_ticks_usec()
	if not publisher.publish_batch(entries):
		# No partial swap on failure; release reservations and rebuild old
		# authoritative occupancy through the ordinary publication path.
		if temporary: _abort_temporary()
		elif staged_edit.get("player",false): _abort_player_edit()
		else: staged_edit.clear()
		return
	var committed: Dictionary = staged_edit
	for row: Dictionary in committed.rows:
		if temporary: streamer.world.voxels.set_temporary(row.position,row.remove)
		else:
			var applied: bool = streamer.world.voxels.set_edit(row.position,int(row.material))
			assert(applied)
			if region_cache!=null: region_cache.mark_cell(row.position.x,row.position.z)
	for key: String in committed.keys_set:
		streamer.world.voxels.dirty.erase(key)
		pending_meshes.erase(key)
		published_frames[key] = Engine.get_physics_frames()
	if not temporary: journal_dirty = true
	staged_edit = {}
	max_publication_usec = maxi(max_publication_usec,Time.get_ticks_usec()-started)
	if temporary: temporary_finished.emit(int(committed.id),true)
	else:
		for row: Dictionary in committed.rows: edit_published.emit(row.position,int(row.material))
		if committed.get("player",false): player_edit_finished.emit(true)

func _mark_pending(key: String) -> void:
	if not owner_handoff.is_empty() and owner_handoff.sections.has(key):
		owner_handoff.data.erase(key)
		publisher.discard_owner_handoff(owner_handoff.prepared)
	revision_counter += 1
	versions[key] = revision_counter
	pending_meshes[key] = true
	publisher.set_revision(key,versions[key])
	if not staged_edit.is_empty(): staged_edit.prepared.erase(key)

func _update_retention() -> void:
	var keep: Dictionary = {}
	for section in visible_sections.values():
		for p:Array in _neighbours(_coords(section)):
			keep[_section_key(p)]=true
	if region_cache!=null:
		var sections:Array=[]
		for section in visible_sections.values(): sections.append_array(_neighbours(_coords(section)))
		region_cache.retain_sections(sections)
	var keys: Array[String] = []
	for key: String in keep: keys.append(key)
	streamer.set_retained_sections(keys)
	var occupied: Array[String] = []
	for key: String in actor_sections: occupied.append(key)
	publisher.set_retained(occupied)

## CODEX REVIEW: preparation only. Caller guard binds shape revision and
## ownership; these pages never become a second live terrain store.
## No terrain/inventory changes or publication are performed here.
func prepare_garden_shapes(changes:Array,before_pages:Dictionary,shape_revision:int,guard:Callable)->int:
	if not initialized or not island_topology_current() or not _garden_prepare.is_empty() or not staged_edit.is_empty() or not owner_handoff.is_empty() or not guard.is_valid() or shape_revision<0 or changes.is_empty() or changes.size()>MAX_EDIT_CELLS: return 0
	if not streamer.world.voxels.temporary_air.is_empty() or not guard.call(shape_revision): return 0
	var sections:Dictionary={}
	var seen:Dictionary={}
	for raw:Variant in changes:
		if not raw is Dictionary or not raw.get("position") is Vector3i or not raw.get("before") is int or not raw.get("after") is int: return 0
		var p:Vector3i=raw.position
		var before:int=raw.before
		var after:int=raw.after
		if before<0 or before>GARDEN_SHAPES.SOIL_MOIST or after<0 or after>GARDEN_SHAPES.SOIL_MOIST or before==after or seen.has(p): return 0
		seen[p]=true
		var cell_section:=STORE.section_of(p)
		var key:=STORE.section_key(cell_section.x,cell_section.y,cell_section.z)
		if not streamer.world.voxels.generated.has(key) or streamer.world.voxels.voxel_at(p)==STORE.AIR: return 0
		var page:Variant=before_pages.get(key,{})
		if not page is Dictionary or page.get(STORE.local_index(p),GARDEN_SHAPES.FULL)!=before: return 0
		sections[key]=_coords(cell_section)
		# Both removal and addition affect the higher seam neighbour.
		for normal:Vector3i in NORMALS:
			var adjacent:Array=[(int(p.x)+normal.x)>>4,(int(p.y)+normal.y)>>4,(int(p.z)+normal.z)>>4]
			sections[_section_key(adjacent)]=adjacent
	if sections.size()>MAX_EDIT_SECTIONS: return 0
	var snapshots:Dictionary={}
	var revisions:Dictionary={}
	var residents:Dictionary={}
	var pages:Dictionary={}
	for key:String in sections:
		if not visible_sections.has(key) or pending_meshes.has(key) or not publisher.residents.has(key) or not published_frames.has(key) or Engine.get_physics_frames()<=int(published_frames[key]): return 0
		if streamer.world.voxels.dirty.has(key): return 0
		var snapshot:=_copy_mesh_snapshot(_neighbours(sections[key]))
		if snapshot==null or not snapshot.city_floors.is_empty(): return 0
		snapshots[key]=snapshot
		revisions[key]=int(versions.get(key,-1))
		var resident:Node=publisher.residents[key]
		if not is_instance_valid(resident) or not resident.is_inside_tree() or resident.is_queued_for_deletion(): return 0
		residents[key]=resident.get_instance_id()
		for halo_key:String in snapshot.generated:
			if not before_pages.has(halo_key): continue
			var page:Variant=before_pages[halo_key]
			if not page is Dictionary or page.size()>STORE.VOLUME: return 0
			for index:Variant in page:
				if not index is int or index<0 or index>=STORE.VOLUME or not page[index] is int or page[index]<GARDEN_SHAPES.PATH or page[index]>GARDEN_SHAPES.SOIL_MOIST: return 0
			pages[halo_key]=page.duplicate(true)
	var next_pages:=pages.duplicate(true)
	for row:Dictionary in changes:
		var p:Vector3i=row.position
		var key:=STORE.section_key_at(p.x,p.y,p.z)
		var page:Dictionary=next_pages.get(key,{})
		if row.after==GARDEN_SHAPES.FULL: page.erase(STORE.local_index(p))
		else: page[STORE.local_index(p)]=row.after
		if page.is_empty(): next_pages.erase(key)
		else: next_pages[key]=page
	_garden_ticket+=1
	_garden_prepare={"ticket":_garden_ticket,"shape_revision":shape_revision,"guard":guard,"sections":sections,"snapshots":snapshots,"revisions":revisions,"residents":residents,"before":pages,"after":next_pages,"origin":publisher.managed_origin.duplicate(),"architecture":publisher.architecture,"prepared":{},"inflight":""}
	garden_prepare_status="preparing"
	return _garden_ticket

func _garden_prepare_current()->bool:
	if _garden_prepare.is_empty() or not island_topology_current() or not staged_edit.is_empty() or not owner_handoff.is_empty() or not streamer.world.voxels.temporary_air.is_empty(): return false
	if _garden_prepare.origin!=publisher.managed_origin or _garden_prepare.architecture!=publisher.architecture: return false
	var guard:Callable=_garden_prepare.guard
	if not guard.is_valid() or not guard.call(int(_garden_prepare.shape_revision)): return false
	for key:String in _garden_prepare.sections:
		if not visible_sections.has(key) or pending_meshes.has(key) or streamer.world.voxels.dirty.has(key) or int(versions.get(key,-1))!=int(_garden_prepare.revisions[key]): return false
		var resident:Node=publisher.residents.get(key)
		if not is_instance_valid(resident) or not resident.is_inside_tree() or resident.is_queued_for_deletion() or resident.get_instance_id()!=int(_garden_prepare.residents[key]): return false
		var snapshot:STORE=_garden_prepare.snapshots[key]
		var live=streamer.world.voxels
		for halo_key:String in snapshot.generated:
			if live.generated.get(halo_key,{})!=snapshot.generated[halo_key] or live.edits.get(halo_key,{})!=snapshot.edits.get(halo_key,{}) or live.temporary_air.get(halo_key,{})!=snapshot.temporary_air.get(halo_key,{}) or live.city_floors.get(halo_key,PackedInt32Array())!=snapshot.city_floors.get(halo_key,PackedInt32Array()): return false
	return true

func cancel_garden_shape_prepare(ticket:int)->bool:
	if _garden_prepare.is_empty() or ticket!=int(_garden_prepare.ticket): return false
	_garden_prepare={}
	garden_prepare_status="cancelled"
	return true

## Return once, after all affected sections are prepared and still current.
## A returned receipt is NOT authorization to publish it later.
func take_garden_shape_batch(ticket:int)->Dictionary:
	if _garden_prepare.is_empty() or ticket!=int(_garden_prepare.ticket): return {}
	if not _garden_prepare_current():
		_garden_prepare={}
		garden_prepare_status="stale"
		return {}
	if garden_prepare_status!="ready": return {}
	var receipt:Dictionary={"ticket":ticket,"shape_revision":_garden_prepare.shape_revision,"sections":_garden_prepare.sections,"revisions":_garden_prepare.revisions,"residents":_garden_prepare.residents,"origin":_garden_prepare.origin,"before":_garden_prepare.before,"after":_garden_prepare.after,"prepared":_garden_prepare.prepared}
	_garden_prepare={}
	garden_prepare_status="consumed"
	return receipt

func _copy_mesh_snapshot(required:Array)->STORE:
	var snapshot:=STORE.new()
	for q:Array in required:
		var neighbour:String=_section_key(q)
		if not streamer.world.voxels.generated.has(neighbour): return null
		snapshot.generated[neighbour]=streamer.world.voxels.generated[neighbour].duplicate(true)
		if streamer.world.voxels.city_floors.has(neighbour): snapshot.city_floors[neighbour]=streamer.world.voxels.city_floors[neighbour].duplicate()
		if streamer.world.voxels.edits.has(neighbour): snapshot.edits[neighbour]=streamer.world.voxels.edits[neighbour].duplicate(true)
		if streamer.world.voxels.temporary_air.has(neighbour): snapshot.temporary_air[neighbour]=streamer.world.voxels.temporary_air[neighbour].duplicate(true)
	return snapshot

func _queue_garden_shape_job()->void:
	if _garden_prepare.is_empty() or garden_prepare_status!="preparing" or not str(_garden_prepare.inflight).is_empty(): return
	if not _garden_prepare_current():
		_garden_prepare={}
		garden_prepare_status="stale"
		return
	for key:String in _garden_prepare.sections:
		if _garden_prepare.prepared.has(key): continue
		if not mesh_thread.is_started() and mesh_thread.start(_mesh_work)!=OK:
			_garden_prepare={}
			garden_prepare_status="failed"
			return
		_garden_prepare.inflight=key
		mesh_mutex.lock()
		mesh_job={"garden_ticket":_garden_prepare.ticket,"key":key,"section":_garden_prepare.sections[key].duplicate(),"revision":_garden_prepare.revisions[key],"store":_garden_prepare.snapshots[key],"shape_pages":_garden_prepare.after,"shape_revision":_garden_prepare.shape_revision,"architecture":_garden_prepare.architecture,"packed":OS.get_environment("OUTPOST_PACKED_MESH")=="1" or publisher.compress_visuals}
		mesh_busy=true
		mesh_mutex.unlock()
		mesh_wake.post()
		return

func _accept_garden_shape_result(result:Dictionary)->void:
	if _garden_prepare.is_empty() or int(result.garden_ticket)!=int(_garden_prepare.ticket): return
	if not _garden_prepare_current() or result.key!=_garden_prepare.inflight or int(result.revision)!=int(_garden_prepare.revisions.get(result.key,-1)) or int(result.shape_revision)!=int(_garden_prepare.shape_revision):
		_garden_prepare={}
		garden_prepare_status="stale"
		return
	var data:Dictionary=result.data
	if data.get("mode","") not in ["mixed","greedy"] or data.get("section",[])!=_garden_prepare.sections[result.key] or int(data.get("revision",-1))!=int(result.revision):
		_garden_prepare={}
		garden_prepare_status="failed"
		return
	_garden_prepare.prepared[result.key]=data
	_garden_prepare.inflight=""
	if _garden_prepare.prepared.size()==_garden_prepare.sections.size(): garden_prepare_status="ready"

func _physics_process(_delta: float) -> void:
	if not initialized: return
	if not island_topology_current():
		if not _garden_prepare.is_empty():
			_garden_prepare={}
			garden_prepare_status="stale"
		if not owner_handoff.is_empty(): cancel_owner_handoff()
		# Resolve a caller's reservation without publishing stale geometry.
		# Existing residents remain intact until an actor-safe handoff exists.
		if not staged_edit.is_empty():
			if staged_edit.get("temporary",false): _abort_temporary()
			elif staged_edit.get("player",false): _abort_player_edit()
			else: staged_edit.clear()
		return
	streamer.publish_ready(2,4000)
	for key: String in streamer.world.voxels.take_dirty():
		if visible_sections.has(key): _mark_pending(key)
	mesh_mutex.lock()
	var result := mesh_result
	mesh_result = {}
	if not result.is_empty(): mesh_busy = false
	var busy := mesh_busy
	mesh_mutex.unlock()
	if not result.is_empty() and result.has("garden_ticket"):
		_accept_garden_shape_result(result)
		result={}
	if not _garden_prepare.is_empty() and not _garden_prepare_current():
		_garden_prepare={}
		garden_prepare_status="stale"
	if not result.is_empty():
		var key: String = result.key
		max_mesh_usec = maxi(max_mesh_usec,int(result.usec))
		max_occupancy_usec=maxi(max_occupancy_usec,int(result.get("occupancy_usec",0)))
		max_greedy_usec=maxi(max_greedy_usec,int(result.get("greedy_usec",0)))
		max_array_usec=maxi(max_array_usec,int(result.get("array_usec",0)))
		if result.data.get("macro_mesh",false): macro_jobs+=1
		if result.data.get("macro_boundary",false): macro_boundary_jobs+=1
		if result.get("native_packed",false): native_packed_jobs+=1
		if result.get("native",false): native_jobs+=1
		else: gdscript_jobs+=1
		if visible_sections.has(key) and int(versions.get(key,-1)) == int(result.revision):
			var started := Time.get_ticks_usec()
			var transaction := int(result.get("transaction",0))
			if transaction!=0:
				if not staged_edit.is_empty() and transaction==int(staged_edit.id) and staged_edit.keys_set.has(key):
					staged_edit.prepared[key] = {"data":result.data,"revision":int(result.revision)}
			elif not owner_handoff.is_empty() and owner_handoff.sections.has(key):
				owner_handoff.data[key] = {"data":result.data,"revision":int(result.revision)}
				pending_meshes.erase(key)
			elif publisher.publish(result.data,int(result.revision)):
				pending_meshes.erase(key)
				published_frames[key] = Engine.get_physics_frames()
				if visible_sections[key] is Vector3i: section_published.emit(visible_sections[key])
				else: logical_section_published.emit(_coords(visible_sections[key]).duplicate())
			max_publication_usec = maxi(max_publication_usec,Time.get_ticks_usec()-started)
	_try_commit_edit()
	if not owner_handoff.is_empty() and owner_handoff.prepared.is_empty() and owner_handoff.data.size() == owner_handoff.sections.size():
		owner_handoff.prepared = publisher.prepare_owner_handoff(owner_handoff.data.values())
	if busy: return
	var ordered := pending_meshes.keys()
	ordered.sort_custom(func(a,b): return int(priorities.get(a,0)) > int(priorities.get(b,0)))
	for key: String in ordered:
		if not visible_sections.has(key): continue
		if not staged_edit.is_empty() and staged_edit.prepared.has(key): continue
		var p:Array=_coords(visible_sections[key])
		var ready := true
		var required:Array=_neighbours(p)
		for q:Array in required:
			var neighbour:String=_section_key(q)
			if not streamer.world.voxels.generated.has(neighbour):
				streamer.request(q[0],q[1],q[2],int(priorities.get(key,0)) + (1 if q==p else 0))
				ready = false
		if not ready: continue
		# Copy only this section and its six culling neighbours. Neither the
		# worker nor its private store can mutate the authoritative world.
		var snapshot:=_copy_mesh_snapshot(required)
		if snapshot==null: continue
		var transaction := 0
		if not staged_edit.is_empty() and staged_edit.keys_set.has(key):
			transaction = int(staged_edit.id)
			for row: Dictionary in staged_edit.rows:
				var position: Vector3i = row.position
				var section := STORE.section_of(position)
				if snapshot.generated.has(STORE.section_key(section.x,section.y,section.z)):
					if staged_edit.get("temporary",false): snapshot.set_temporary(position,row.remove)
					else: snapshot.set_edit(position,int(row.material))
		if not mesh_thread.is_started() and mesh_thread.start(_mesh_work)!=OK:
			push_error("Voxel mesh worker could not start")
			return
		mesh_mutex.lock()
		mesh_job = {"key":key,"section":p,"revision":versions[key],"store":snapshot,"transaction":transaction,"architecture":publisher.architecture,"packed":OS.get_environment("OUTPOST_PACKED_MESH")=="1" or publisher.compress_visuals}
		mesh_busy = true
		mesh_mutex.unlock()
		mesh_wake.post()
		return
	# Ordinary terrain jobs retain priority over gardening preparation.
	_queue_garden_shape_job()

func _mesh_work() -> void:
	var mesher := MESHER.new()
	mesher.configure_native(OS.get_environment("OUTPOST_NATIVE_MESHER")=="1")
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
		var section:Array=job.section
		var direct: bool=job.get("packed",false)
		if job.has("garden_ticket"):
			var candidate:=GARDEN_SHAPES.build(job.store,section,job.shape_pages,int(job.revision))
			if candidate.get("mode","")=="greedy":
				var normal:=mesher.build_data_xyz(job.store,section[0],section[1],section[2],false,direct,str(job.architecture))
				if native_section_collision_enabled and not normal.quads.is_empty():
					normal["native_collision_snapshot"]=mesher._padded(job.store,section[0],section[1],section[2],false)
				if direct: mesher.prepare_render_arrays(normal,str(job.architecture))
				candidate["greedy_data"]=normal
			var garden_island:Dictionary=job.store.generated.get(_section_key(section),{})
			if not candidate.is_empty():
				candidate["architecture"]=job.architecture
				if garden_island.has("island_top_tiles"):
					candidate["island_top_tiles"]=garden_island.island_top_tiles
					candidate["island_heights"]=garden_island.island_heights
					candidate["island_edits"]=job.store.edits.get(_section_key(section),{})
					if candidate.has("greedy_data"):
						for field:String in ["island_top_tiles","island_heights","island_edits"]:
							candidate.greedy_data[field]=candidate[field]
			mesh_mutex.lock()
			mesh_result={"garden_ticket":job.garden_ticket,"key":job.key,"revision":job.revision,"shape_revision":job.shape_revision,"data":candidate}
			mesh_mutex.unlock()
			continue
		var data := mesher.build_data_xyz(job.store,section[0],section[1],section[2],false,direct,str(job.architecture))
		var island_key := _section_key(section)
		var island_snapshot:Dictionary=job.store.generated.get(island_key,{})
		if island_snapshot.has("island_top_tiles"):
			data["island_top_tiles"]=island_snapshot.island_top_tiles
			data["island_heights"]=island_snapshot.island_heights
			data["island_edits"]=job.store.edits.get(island_key,{})
		if native_section_collision_enabled and not data.quads.is_empty():
			data["native_collision_snapshot"]=mesher._padded(job.store,section[0],section[1],section[2],false)
		if not full_city_geometry and job.store.city_floors.has(_section_key(section)):
			data["city_view"]=mesher.build_data_xyz(job.store,section[0],section[1],section[2],true,direct,str(job.architecture))
		var occupancy_usec: int=data.occupancy_usec
		var greedy_usec: int=data.greedy_usec
		if data.has("city_view"):
			occupancy_usec+=int(data.city_view.occupancy_usec)
			greedy_usec+=int(data.city_view.greedy_usec)
		var array_started:=Time.get_ticks_usec()
		if job.get("packed",false):
			mesher.prepare_render_arrays(data,str(job.architecture))
			if data.has("city_view"): mesher.prepare_render_arrays(data.city_view,str(job.architecture))
		var result := {"key":job.key,"revision":job.revision,"data":data,"transaction":job.transaction,"usec":Time.get_ticks_usec()-started,"occupancy_usec":occupancy_usec,"greedy_usec":greedy_usec,"array_usec":Time.get_ticks_usec()-array_started if job.get("packed",false) else 0,"native":data.native_greedy and (not data.has("city_view") or data.city_view.native_greedy),"native_packed":data.get("native_packed",false) and (not data.has("city_view") or data.city_view.get("native_packed",false))}
		mesh_mutex.lock()
		mesh_result = result
		mesh_mutex.unlock()

func _exit_tree() -> void:
	mesh_mutex.lock()
	mesh_stopping = true
	mesh_mutex.unlock()
	mesh_wake.post()
	if mesh_thread.is_started(): mesh_thread.wait_to_finish()
