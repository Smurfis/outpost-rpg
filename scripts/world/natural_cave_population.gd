extends RefCounted
const GUARD = preload("res://scripts/world/natural_cave_goblin.gd")
const OBJECT = preload("res://scripts/interaction/world_object.gd")
const PROPS = preload("res://scripts/voxel/voxel_props.gd")
var guard_at: Vector3
var ore_at: Vector3
var guard_key: Vector2i
var ore_key: Vector2i
var encounter_id: String
var ore_id: String
var pending := false
var last_cell := Vector3i.MAX
var guard_actor:Variant
var ore_actor:Variant
var ore_pending:=false

func configure(island) -> void:
	var cave = island.terrain.caves.natural
	guard_at = Vector3(cave.guard_cell.x+0.5,cave.floors[cave.guard_cell]+0.08,cave.guard_cell.y+0.5)
	ore_at = Vector3(cave.ore_cell.x+0.5,cave.floors[cave.ore_cell],cave.ore_cell.y+0.5)
	guard_key = island._cell_at(guard_at)
	ore_key = island._cell_at(ore_at)
	var prefix := "natural_cave_%d_island2_" % int(island.terrain.seed)
	encounter_id = prefix+"goblin_0"
	ore_id = prefix+"iron_0"

## Preserve original placement and loot ID. Native support must be current,
## not merely a generated halo. This check also guards direct interaction.
func support_ready(island,key:Vector2i,at:Vector3)->bool:
	if not is_instance_valid(island) or not island._loaded.has(key): return false
	if not island._recovery_blocks_chunk(key): return true
	if not island.column_population_gate.is_valid() or not island.column_population_gate.call(key): return false
	var world:Variant=island.get_parent().get("continental_world")
	if not is_instance_valid(world) or not world.native_navigation_cell_ready(Vector3i(at.floor())): return false
	var feet:Vector3=island.to_global(at)
	var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.45,feet-Vector3.UP*0.25,1)
	var hit:Dictionary=island.get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and absf(hit.position.y-feet.y)<0.19 and hit.normal.y>0.78 and hit.collider.get_meta("physical_voxel_section",false)

func _ore_ready(island)->bool:
	return support_ready(island,ore_key,ore_at)

func populate(island, game, key: Vector2i, members: Array) -> void:
	if key==ore_key: ore_pending=true
	if key == ore_key and not is_instance_valid(ore_actor) and _ore_ready(island):
		var ore := OBJECT.new()
		island.add_child(ore)
		ore.position = ore_at
		var art := PROPS.rock("iron")
		art.scale = Vector3.ONE*0.6
		ore.setup(game, ore_id, "Cave iron", "loot", art, {"iron":3})
		ore.support_guard=_ore_ready.bind(island)
		ore.visible = not ore.remaining().is_empty()
		members.append(ore)
		ore_actor=ore
		ore_pending=false
	if key == guard_key and game.natural_cave_encounters.get(encounter_id, 1.0) > 0:
		pending = true
		last_cell = Vector3i.MAX
		try_spawn(island, game)

## Retry only the original ore placement; never create a second loot ID
## or grant contents as a side effect of streaming.
func tick_ore(island,game)->void:
	if not island._loaded.has(ore_key): return
	if is_instance_valid(ore_actor):
		if ore_actor.is_queued_for_deletion(): return
		ore_actor.visible=_ore_ready(island) and not ore_actor.remaining().is_empty()
		return
	if ore_pending: populate(island,game,ore_key,island._loaded[ore_key])

func unload(key:Vector2i)->void:
	if key==ore_key:
		ore_pending=false
		if is_instance_valid(ore_actor): ore_actor.hide()
	if key==guard_key:
		pending=false
		last_cell=Vector3i.MAX
		if is_instance_valid(guard_actor):
			guard_actor.set_physics_process(false)
			guard_actor._cancel_heavy_attack()
			guard_actor._release_native()

func try_spawn(island, game) -> void:
	if not pending or not island._loaded.has(guard_key) or is_instance_valid(guard_actor):
		return
	# A deferred guard spawn must not outlive its column admission.
	# Check the actual current support before caching a visibility sample.
	# Keep legacy cave behavior for chunks outside native ownership.
	if island._recovery_blocks_chunk(guard_key):
		if not island.column_population_gate.is_valid() or not island.column_population_gate.call(guard_key): return
		if not support_ready(island,guard_key,guard_at): return
	var hero: Vector3 = island.to_local(game.hero.global_position)
	var cell := Vector3i(hero.floor())
	if last_cell == cell:
		return
	last_cell = cell
	var sight := guard_at + Vector3.UP - (hero+Vector3.UP)
	var distance := sight.length()
	if distance < 13 or (game.hero.torch_light.visible and distance <= game.hero.torch_light.omni_range):
		return
	var terrain = island.terrain
	if terrain.caves.natural.floors.has(Vector2i(cell.x,cell.z)) and game.camera.is_position_in_frustum(island.to_global(guard_at + Vector3.UP)):
		return # A cutaway can reveal a room even when solid rock separates the actors.
	var foot := Vector3i(guard_at.floor())
	if terrain.height_at(foot.x,foot.z) - terrain.caves.ceiling_at(foot.x,foot.z,foot.y) < 1:
		return
	# Sample original rock: unloaded collision bodies cannot provide LOS.
	for i in range(1, ceili(distance*2)):
		var p := Vector3i((hero+Vector3.UP+sight.normalized()*i*0.5).floor())
		var world:Variant=island.get_parent().get("continental_world")
		var solid:bool=terrain.is_solid(p.x,p.y,p.z)
		if island._recovery_blocks_chunk(island._cell_at(Vector3(p))):
			# Unknown native occupancy cannot establish a concealed spawn.
			if not is_instance_valid(world) or not world.native_navigation_voxel_ready(p): continue
			solid=world.stream.streamer.world.voxels.voxel_at(p)!=0
		if not solid: continue
		# The goblin frees itself after its death animation. Only the stable
		# chunk owner belongs in the streamer's visual/collision member list.
		var group := Node3D.new()
		island.add_child(group)
		var goblin := GUARD.new()
		goblin.encounter_id = encounter_id
		goblin.terrain = terrain
		goblin.island_root=island
		goblin.native_world=island.get_parent().get("continental_world")
		group.add_child(goblin)
		goblin.setup(game.hero,null,0,guard_at,"goblin")
		goblin.display_name = "Cave goblin"
		goblin.hp = game.natural_cave_encounters.get(encounter_id,goblin.max_hp)
		if not goblin.admit_guardian_motion(Vector3.ZERO):
			goblin.set_physics_process(false)
			group.queue_free()
			last_cell=Vector3i.MAX
			return
		island._loaded[guard_key].append(group)
		guard_actor=goblin
		pending = false
		return
