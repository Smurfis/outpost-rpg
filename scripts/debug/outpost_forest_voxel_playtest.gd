extends "res://scripts/debug/outpost_cave_voxel_playtest.gd"
## Separate immutable generator identity for cross-chunk vegetation.
const FOREST_GENERATOR_SOURCE := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_forest_profile.gd")
func _get_used_channels_mask() -> int:
	return 1
func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int) -> void:
	if lod != 0:
		out_buffer.fill(0,0)
		return
	var profile := PROFILE.new()
	profile.fill_block(out_buffer,origin_in_voxels)
"""

func _database_filename() -> String:
	return "outpost_forest_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_forest_v1"

func _create_generator():
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	var script := GDScript.new()
	script.source_code = FOREST_GENERATOR_SOURCE
	if script.reload() != OK or not script.can_instantiate():
		return null
	return script.new()

const FELLING = preload("res://scripts/world/voxel_tree_felling.gd")
const TREE_BODY = preload("res://scripts/world/voxel_falling_tree.gd")
const FOREST_PROFILE = preload("res://scripts/world/voxel_forest_profile.gd")
const MAX_TREE_PRESENTATIONS := 4
var tree_profile := FOREST_PROFILE.new()
var tree_presentations := {}

func _edit(cell: Vector3i, before: int, after: int) -> bool:
	if before != CATALOG.LOG or after != AIR:
		return super._edit(cell,before,after)
	if failed or saving or quitting or recovering_edit or not active or not _in_reach(cell):
		return false
	if tree_presentations.size() >= MAX_TREE_PRESENTATIONS:
		notice = "Wait for falling trees to settle"
		return false
	var result := FELLING.plan(terrain_query,tree_profile,cell,_gravity_obstructed)
	match result.status:
		"ordinary":
			return super._edit(cell,before,after)
		"defer":
			notice = "Tree obstructed or not fully streamed; retry"
			return false
		"fell":
			if not ledger.begin_tree_fell(cell,result.cells):
				_fail("Cannot journal tree felling: " + ledger.error)
				return false
			if not _apply_tree_removal(result.cells,false):
				_fail("Tree felling interrupted; journal retained")
				return false
			_save(false)
			return saving and not failed
	return false

func _on_edit_committed(record: Dictionary, recovered: bool) -> void:
	super._on_edit_committed(record,recovered)
	if record.get("kind","") != "tree_fell" or recovered:
		return
	tree_presentations[int(record.seq)] = {"record":record,"elapsed":0.0,"body":null}

func _drop_spawn_allowed(key: int) -> bool:
	if key >= 0:
		return true
	# Both bundle IDs map back to the same tree transaction sequence.
	var seq := floori(float(-key-1)/2.0)
	return not tree_presentations.has(seq)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not active or failed or saving or quitting or recovering_edit:
		return
	_tick_falling_trees(delta)

func _tick_falling_trees(delta: float) -> void:
	for seq in tree_presentations.keys():
		var presentation: Dictionary = tree_presentations[seq]
		presentation.elapsed = float(presentation.elapsed) + delta
		var record: Dictionary = presentation.record
		var body = presentation.body
		if is_instance_valid(body):
			if body.age >= 2.8 or body.global_position.y < -62.0 or (body.age > 0.8 and body.sleeping):
				body.queue_free()
				_release_tree_bundles(int(seq))
			continue
		# Confirm cleared trunk colliders rather than dropping into stale
		# native collision. If publication is late, release durable bundles
		# without the cosmetic tree, rather than lose them.
		if presentation.elapsed > 8.0:
			_release_tree_bundles(int(seq))
			continue
		if not _tree_collider_ready(record):
			continue
		body = TREE_BODY.new()
		body.configure(record)
		add_child(body)
		body.global_position = Vector3(record.cell) + Vector3.ONE * 0.5
		var direction: Vector3 = body.global_position - player.global_position
		body.topple(direction)
		presentation.body = body

func _release_tree_bundles(seq: int) -> void:
	tree_presentations.erase(seq)
	for part in range(2):
		var key := LEDGER.tree_drop_key(seq,part)
		if ledger.ore_drops.has(key):
			recent_ore[key] = true
	notice = "Tree felled — collect wood and foliage"

func _tree_collider_ready(record: Dictionary) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * 0.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	for entry in record.cells:
		if entry.id != CATALOG.LOG:
			continue
		var p: Vector3i = entry.cell
		if not _editable(p) or tool.get_voxel(p) != AIR or not terrain.is_area_meshed(AABB(Vector3(p),Vector3.ONE)):
			return false
		query.transform = Transform3D(Basis.IDENTITY,Vector3(p)+Vector3.ONE*0.5)
		if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			return false
	return true
