extends "res://scripts/debug/outpost_forest_voxel_playtest.gd"
## Independent prop trees share the deterministic forest planning grid but
## never occupy native terrain voxels. This scene has its own save identity.
const STRUCTURE_PLAN = preload("res://scripts/world/voxel_structure_plan.gd")
const SETTLEMENT_PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
const SETTLEMENT_GENERATOR_SOURCE := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
func _get_used_channels_mask() -> int:
	return 1
func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int) -> void:
	if lod != 0:
		out_buffer.fill(0,0)
		return
	var profile := PROFILE.new()
	profile.fill_block(out_buffer,origin_in_voxels)
"""
const PROP_RADIUS := 28.0
const PROP_RETAIN := 34.0
const PROP_LIMIT := 24
const PROP_LAYER := 4
var prop_nodes := {}
var prop_elapsed := 0.0
var prop_scan: Array[Vector2i] = []
var prop_cursor := 0
var prop_work := {}
var prop_clock := 0.0
var settlement_profile := SETTLEMENT_PROFILE.new()

func _database_filename() -> String:
	return "outpost_settlement_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_settlement_v1"

func _create_generator():
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	var script := GDScript.new()
	script.source_code = SETTLEMENT_GENERATOR_SOURCE
	if script.reload() != OK or not script.can_instantiate():
		return null
	return script.new()

func _ready() -> void:
	tree_profile = settlement_profile
	super._ready()
	if not failed:
		player.collision_mask |= PROP_LAYER

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not active or failed or saving or quitting or recovering_edit:
		return
	if bool(get_tree().root.get_meta("outpost_native_loading",false)):
		return
	prop_clock += delta
	for root in prop_work.keys():
		if float(prop_work[root].expiry) <= prop_clock:
			prop_work.erase(root)
	_tick_props(delta)

func _root_available(root: Vector3i) -> bool:
	var ground: Dictionary = terrain_query.sample_cell(root+Vector3i.DOWN)
	if ground.status != "loaded" or not ground.full_support:
		return false
	for y in range(3):
		var sample: Dictionary = terrain_query.sample_cell(root+Vector3i.UP*y)
		if sample.status != "loaded" or sample.solid:
			return false
	return true

func _tick_props(delta: float) -> void:
	prop_elapsed += delta
	if prop_elapsed < 0.2:
		return
	prop_elapsed = 0.0
	for root in prop_nodes.keys():
		var body: StaticBody3D = prop_nodes[root]
		if player.global_position.distance_to(body.global_position) > PROP_RETAIN or ledger.harvested_props.has(root) or not _root_available(root):
			body.queue_free()
			prop_nodes.erase(root)
	if prop_cursor >= prop_scan.size():
		var origin := Vector3i(player.global_position.floor())-Vector3i(28,0,28)
		prop_scan = STRUCTURE_PLAN.regions(origin,Vector3i(57,1,57),FOREST_PROFILE.TREE_SPACING,0)
		prop_cursor = 0
	for _i in range(4):
		if prop_cursor >= prop_scan.size() or prop_nodes.size() >= PROP_LIMIT:
			break
		var region: Vector2i = prop_scan[prop_cursor]
		prop_cursor += 1
		var desc: Dictionary = settlement_profile.prop_descriptor(region)
		if desc.is_empty():
			continue
		var root: Vector3i = desc.root
		if prop_nodes.has(root) or ledger.harvested_props.has(root):
			continue
		if player.global_position.distance_to(Vector3(root)+Vector3(0.5,0,0.5)) > PROP_RADIUS or not _root_available(root):
			continue
		if _gravity_obstructed(root):
			continue
		_spawn_prop(root,desc)

func _spawn_prop(root: Vector3i,desc: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PROP_LAYER
	body.collision_mask = 0
	body.set_meta("prop_root",root)
	var art: MeshInstance3D = PROPS.pine_tree() if desc.pine else PROPS.tree()
	body.add_child(art)
	var shape := CylinderShape3D.new()
	shape.radius = 0.40
	shape.height = 2.6
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 1.3
	body.add_child(collision)
	add_child(body)
	body.global_position = Vector3(root)+Vector3(0.5,0,0.5)
	prop_nodes[root] = body

func _prop_hit() -> Dictionary:
	var screen := _aim_screen()
	var origin := _world_ray_origin(screen)
	var ray := PhysicsRayQueryParameters3D.create(origin,origin+camera.project_ray_normal(screen)*camera.far,1|PROP_LAYER)
	ray.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and is_instance_valid(hit.collider) and hit.collider.has_meta("prop_root"):
		return hit
	return {}

func _mine(delta: float) -> void:
	var hit: Dictionary = _prop_hit()
	if hit.is_empty():
		super._mine(delta)
		return
	var root: Vector3i = hit.collider.get_meta("prop_root")
	if not prop_nodes.has(root) or ledger.harvested_props.has(root) or player.global_position.distance_to(hit.position) > EDIT_REACH or not _root_available(root):
		notice = "Prop tree outside reach or unavailable"
		return
	mining.reset()
	var available := CATALOG.available_tools(equipped_tools,tool_inventory,DEMO_TOOL_POWERS)
	held_tool = CATALOG.choose_tool(CATALOG.LOG,smart_tool,available)
	_show_held(held_tool if not held_tool.is_empty() else "hand")
	var entry: Dictionary = prop_work.get(root,{"work":0.0,"expiry":0.0})
	var work := float(entry.work) + CATALOG.power(CATALOG.LOG,held_tool,available)*delta
	var progress := minf(1.0,work/4.0)
	prop_work[root] = {"work":work,"expiry":prop_clock+MINING.RETENTION_SECONDS}
	notice = "Chopping prop tree: %d%%" % floori(progress*100.0)
	mining_phase += delta*13.0
	limbs[1].rotation.x = -0.95+sin(mining_phase)*0.9
	if progress < 1.0:
		return
	if not ledger.begin_prop_fell(root) or not ledger.finish():
		_fail("Prop harvest journal failed: "+ledger.error)
		return
	prop_work.erase(root)
	prop_nodes[root].queue_free()
	prop_nodes.erase(root)
	recent_ore[LEDGER.tree_drop_key(int(ledger.state.seq),0)] = true
	notice = "Prop tree harvested — collect wood"

func _placement_error(cell: Vector3i,id: int) -> String:
	for root in prop_nodes:
		if cell.x == root.x and cell.z == root.z and cell.y >= root.y-1 and cell.y < root.y+3:
			return "Prop tree footprint occupied"
	return super._placement_error(cell,id)
