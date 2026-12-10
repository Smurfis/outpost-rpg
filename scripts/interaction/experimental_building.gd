extends Node3D
## Optional construction uses separate bodies; procedural terrain is untouched.
const PICKER = preload("res://scripts/interaction/world_picker.gd")
const MAX_REACH := 5.0
const MAX_BLOCKS := 1024
const DROPS=preload("res://scripts/world/outpost_block_drops.gd")
const VISUAL=preload("res://scripts/world/continental_voxel_break_visual.gd")
var drops:Node3D
var selected_item:="wood"
var pending_terrain:Dictionary={}
const MINING = preload("res://scripts/world/voxel_block_mining.gd")
const CATALOG = MINING.CATALOG
const FACE_TARGET = preload("res://scripts/world/voxel_build_target.gd")
const EXCAVATION=preload("res://scripts/world/underground_excavation_policy.gd")
const CRACK_MESH = preload("res://scripts/world/voxel_crack_mesh.gd")
# RPG section IDs and the older mining catalog have different encodings.
const MINING_IDS = {"stone":CATALOG.STONE,"wood":CATALOG.WOOD,"grass":CATALOG.GRASS,"dirt":CATALOG.DIRT,"sand":CATALOG.SAND,"snow":CATALOG.SAND,"leaves":CATALOG.LEAVES}
var mining := MINING.new()
var mining_target:Dictionary={}
var smart_mining:=false
var mining_visual_tool:=""
var mining_screen := Vector2.ZERO
# CODEX REVIEW: bounded last-stop receipt, not a per-frame log. Keep
# cancellation strict while distinguishing aim loss from a failed edit.
var mining_last_stop:Dictionary={}
var mining_pick_reason: String=""
var mining_cracks: MeshInstance3D
var mining_crack_meshes: Array[ArrayMesh] = []
var mining_crack_stage := 0
const MATERIAL_ORDER=["wood","stone","dirt","grass","sand","snow","leaves"]
var game: Node3D
var enabled := false
var preview: MeshInstance3D
var selection_outline: MeshInstance3D
var preview_cell := Vector3i.ZERO
var preview_valid := false
var preview_jump_placement := false
const JUMP_EDIT_TIMEOUT_MS := 1500
var blocks: Dictionary = {}
var valid_material: StandardMaterial3D
var invalid_material: StandardMaterial3D
var preview_support: WeakRef
const BUILD_PREFS="user://outpost_build_controls.cfg"
var single_tap:=false
var auto_pillar:=true
var range_visual:MeshInstance3D
var range_clock:=0.0
var range_dirty:=true
var range_last_foot:=Vector3i.MAX
var range_last_inventory:=-1
var range_last_publication:=-1
var tap_selected:=false
var pillar_selected:=false
var pillar_request:=false
var pillar_cell:=Vector3i.ZERO
var pillar_item:=""
const ROOM_SCAN_RADIUS := 8
var _room_clock := 0.0
var _room_cell := Vector3i(99999, 99999, 99999)
var _room_block_count := -1
var _room_cells: Dictionary = {}

# The grid and inventory transactions use logical cells. Only queries
# and presentation use the physics frame.
func _world_at(scene_at:Vector3)->Vector3:
	var mainland:Variant=_mainland()
	return mainland.world_position(scene_at) if is_instance_valid(mainland) else scene_at

func _scene_at(world_at:Vector3)->Vector3:
	var mainland:Variant=_mainland()
	return mainland.scene_position(world_at) if is_instance_valid(mainland) else world_at

func _world_half()->int:
	return maxi(1024,int(game.terrain_surface.map_world_half)) if is_instance_valid(game.terrain_surface) else 1024

static func preference(key:String,fallback:bool)->bool:
	var config:=ConfigFile.new()
	config.load(BUILD_PREFS)
	return bool(config.get_value("building",key,fallback))

static func save_preference(key:String,value:bool)->bool:
	var config:=ConfigFile.new()
	config.load(BUILD_PREFS)
	config.set_value("building",key,value)
	return config.save(BUILD_PREFS)==OK

func set_preference(key:String,value:bool)->bool:
	if key=="single_tap": single_tap=value
	elif key=="auto_pillar": auto_pillar=value
	elif key=="smart_mining":
		smart_mining=value
		stop_mining()
	else: return false
	clear_selection()
	return save_preference(key,value)

func setup(owner_game: Node3D, saved: Array, saved_drops:Array=[]) -> void:
	game = owner_game
	name = "ExperimentalBuilding"
	single_tap=preference("single_tap",false)
	auto_pillar=preference("auto_pillar",true)
	smart_mining=preference("smart_mining",false)
	range_visual=MeshInstance3D.new()
	range_visual.name="BuildReachTiles"
	range_visual.material_override=_preview_material(Color(0.37,0.85,0.91,0.23))
	range_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(range_visual)
	range_visual.hide()
	preview = MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.98
	preview.mesh = cube
	valid_material = _preview_material(Color(0.2, 0.9, 0.4, 0.45))
	invalid_material = _preview_material(Color(0.95, 0.2, 0.2, 0.45))
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(preview)
	selection_outline = _make_selection_outline()
	add_child(selection_outline)
	selection_outline.hide()
	preview.hide()
	mining_cracks = MeshInstance3D.new()
	mining_cracks.name = "ActiveMiningCracks"
	mining_cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crack_material := StandardMaterial3D.new()
	crack_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	crack_material.albedo_color = Color("#302923")
	mining_cracks.material_override = crack_material
	add_child(mining_cracks)
	mining_cracks.hide()
	# Restored RPG terrain currently uses full cubes. Cache only four meshes;
	# no allocations, colliders or terrain publication on held damage ticks.
	for stage in range(1,5): mining_crack_meshes.append(CRACK_MESH.make_mesh(CATALOG.STONE,stage))
	for entry in saved.slice(0, MAX_BLOCKS):
		if entry is Array and entry.size() in [3,4] and (entry[0] is int or entry[0] is float) and (entry[1] is int or entry[1] is float) and (entry[2] is int or entry[2] is float):
			var cell := Vector3i(int(entry[0]), int(entry[1]), int(entry[2]))
			if absi(cell.x) <= _world_half() and absi(cell.z) <= _world_half() and absi(cell.y) <= 128 and not blocks.has(cell):
				var item:String=str(entry[3]) if entry.size()==4 else "wood"
				if DROPS.MATERIALS.has(item) and not _castle_protected(cell): _spawn(cell,item)
	drops=DROPS.new()
	add_child(drops)
	drops.setup(game,saved_drops)

func serialize() -> Array:
	var result: Array = []
	for cell in blocks:
		var item:String=blocks[cell].get_meta("block_item","wood")
		result.append([cell.x, cell.y, cell.z] if item=="wood" else [cell.x,cell.y,cell.z,item])
	return result

func set_enabled(value: bool) -> void:
	stop_mining()
	if enabled!=value and is_instance_valid(game.controls):
		# Enter construction without the previous click/harvest route
		# continuing underneath the selection preview.
		game.controls.cancel()
		game.clear_interaction_focus()
		game.focus_target=null
	enabled = value
	if not enabled and is_instance_valid(game.hero): game.hero.cancel_build_jump()
	pillar_request=false
	clear_selection()
	range_dirty=true
	if not enabled: range_visual.hide()

func toggle_mode() -> void:
	set_enabled(not enabled)
	game.hud.toast("Construction: RMB place / hold LMB break" if enabled and game.controls.desktop else "Construction: tap place / hold break" if enabled else "Adventure mode")

func select_material(item: String) -> void:
	if not game.experimental_building_enabled or not item in MATERIAL_ORDER: return
	selected_item = item
	set_enabled(true)

func cycle_mode()->void:
	if not enabled:
		selected_item="wood"
		set_enabled(true)
	elif MATERIAL_ORDER.find(selected_item)<MATERIAL_ORDER.size()-1:
		selected_item=MATERIAL_ORDER[MATERIAL_ORDER.find(selected_item)+1]
	else:
		set_enabled(false)
	clear_selection()
	range_dirty=true
	game.hud.toast(("Build %s (%d) • "+("tap place" if single_tap else "tap select / tap confirm")+" / hold break" if not game.controls.desktop else "Build %s (%d) • RMB place / LMB break") % [selected_item,int(game.inventory.get(selected_item,0))] if enabled else "Building closed")

func _preview_material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	return material

func _process(delta: float) -> void:
	if game == null or game.hero == null or game.camera == null or blocks.is_empty():
		return
	_room_clock += delta
	if _room_clock < 0.15:
		return
	_room_clock = 0.0
	_update_interior_cutaway()

func _update_interior_cutaway() -> void:
	var position: Vector3 = _world_at(game.hero.global_position)
	if not position.is_finite(): return
	var head := Vector3i(floori(position.x), floori(position.y + 1.0), floori(position.z))
	if head != _room_cell or blocks.size() != _room_block_count:
		_room_cell = head
		_room_block_count = blocks.size()
		_room_cells = _enclosed_room(head)
	var camera_at:Vector3=_world_at(game.camera.global_position)
	var view := Vector2(camera_at.x - position.x, camera_at.z - position.z).normalized()
	for cell in blocks:
		var body: StaticBody3D = blocks[cell]
		if not is_instance_valid(body):
			continue
		var column := Vector2i(cell.x, cell.z)
		var roof: bool = cell.y > head.y and _room_cells.has(column)
		var foreground := false
		if cell.y >= head.y and not _room_cells.is_empty():
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var inside: Vector2i = column + offset
				if _room_cells.has(inside) and Vector2(-offset.x, -offset.y).dot(view) > 0.45:
					foreground = true
					break
		var hide: bool = roof or foreground
		var visual: MeshInstance3D = body.get_node_or_null("VisibleBlock")
		if visual != null:
			visual.visible = not hide
		body.set_meta("building_cutaway_hidden", hide)

func _enclosed_room(head: Vector3i) -> Dictionary:
	if blocks.has(head):
		return {}
	var roof_y := _roof_height(head.x, head.z, head.y)
	if roof_y > head.y:
		return _roofed_room(head, roof_y)
	var start := Vector2i(head.x, head.z)
	var found := {start: true}
	var pending: Array[Vector2i] = [start]
	var index := 0
	while index < pending.size():
		var cell: Vector2i = pending[index]
		index += 1
		if absi(cell.x - start.x) >= ROOM_SCAN_RADIUS or absi(cell.y - start.y) >= ROOM_SCAN_RADIUS:
			return {} # Open terrain or a room too large to safely classify.
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + offset
			if found.has(next) or blocks.has(Vector3i(next.x, head.y, next.y)):
				continue
			found[next] = true
			pending.append(next)
	return found

func _roof_height(x: int, z: int, head_y: int) -> int:
	# Allow useful headroom while keeping the scan bounded; a distant bridge
	# overhead must not classify the surrounding terrain as a building.
	for y in range(head_y + 1, head_y + 5):
		if blocks.has(Vector3i(x, y, z)):
			return y
	return head_y

func _roofed_room(head: Vector3i, roof_y: int) -> Dictionary:
	# Follow only supported roof columns, so an open doorway onto uncovered
	# ground does not make the whole building appear to be outdoor space.
	var start := Vector2i(head.x, head.z)
	var found := {start: true}
	var pending: Array[Vector2i] = [start]
	var index := 0
	while index < pending.size():
		var cell: Vector2i = pending[index]
		index += 1
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + offset
			if found.has(next) or absi(next.x - start.x) > ROOM_SCAN_RADIUS or absi(next.y - start.y) > ROOM_SCAN_RADIUS:
				continue
			if blocks.has(Vector3i(next.x, head.y, next.y)) or not blocks.has(Vector3i(next.x, roof_y, next.y)):
				continue
			# A narrow doorway is a boundary, not permission to reveal all
			# rooms beyond it. The player's own doorway cell is still usable.
			var side_a := Vector3i(next.x - 1, head.y, next.y)
			var side_b := Vector3i(next.x + 1, head.y, next.y)
			var side_c := Vector3i(next.x, head.y, next.y - 1)
			var side_d := Vector3i(next.x, head.y, next.y + 1)
			if (blocks.has(side_a) and blocks.has(side_b)) or (blocks.has(side_c) and blocks.has(side_d)):
				continue
			found[next] = true
			pending.append(next)
	return found

func _make_selection_outline() -> MeshInstance3D:
	var lines := ImmediateMesh.new()
	var material := _preview_material(Color.WHITE)
	lines.surface_begin(Mesh.PRIMITIVE_LINES,material)
	for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
		for i in 8:
			var corner := Vector3(i & 1,(i >> 1) & 1,(i >> 2) & 1)
			if corner.dot(axis) != 0: continue
			lines.surface_add_vertex((corner-Vector3.ONE*0.5)*1.008)
			lines.surface_add_vertex((corner+axis-Vector3.ONE*0.5)*1.008)
	lines.surface_end()
	var outline := MeshInstance3D.new()
	outline.mesh = lines
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return outline

func update_preview(screen: Vector2) -> void:
	selection_outline.hide()
	preview_valid = false
	preview_jump_placement=false
	preview_support = null
	if not enabled or game.controls.point_over_ui(screen):
		preview.hide()
		return
	var hit: Dictionary = PICKER.resolve(game, screen)
	if hit.is_empty() or hit.get("target") != null:
		preview.hide()
		return
	var support: Variant = hit.get("collider")
	if not support is StaticBody3D or not is_instance_valid(support):
		preview.hide()
		return
	preview_support = weakref(support)
	var point: Vector3 = _world_at(hit.position)
	if not point.is_finite():
		preview.hide()
		return
	var normal: Vector3 = hit.normal
	if normal.length_squared() < 0.5:
		preview.hide()
		return
	if support.get_meta("physical_voxel_section",false) or support.has_meta("placed_cell"):
		var face := FACE_TARGET.from_face(point,normal)
		if face.is_empty():
			preview.hide()
			return
		var selected: Vector3i = support.get_meta("placed_cell",face.cell)
		preview_cell = selected + Vector3i(face.offset)
		var selected_center := _scene_at(Vector3(selected)+Vector3.ONE*0.5)
		if selected_center.is_finite() and selected_center.distance_to(game.hero.global_position+Vector3.UP*0.8)<=MAX_REACH:
			selection_outline.global_position = selected_center
			selection_outline.show()
	else:
		# Legacy non-grid starter ground keeps its original top-plane handling.
		var adjacent: Vector3 = point + normal.normalized() * 0.05
		preview_cell = Vector3i(adjacent.floor())
		if normal.y > 0.7: preview_cell.y = ceili(point.y - 0.01)
	var center := Vector3(preview_cell) + Vector3.ONE * 0.5
	var scene_center := _scene_at(center)
	if not scene_center.is_finite():
		preview.hide()
		return
	preview_jump_placement=normal.y>0.7 and support.get_meta("physical_voxel_section",false) and _native_jump_candidate(preview_cell)
	preview_valid = can_place(preview_cell,preview_jump_placement)
	preview.global_position = scene_center
	preview.material_override = valid_material if preview_valid else invalid_material
	preview.visible=preview_valid or (selection_outline.visible and _scene_at(center).distance_to(game.hero.global_position+Vector3.UP*0.8)<=MAX_REACH) or not get_tree().root.has_meta("outpost_classic_restoration")

func clear_selection()->void:
	if is_instance_valid(selection_outline): selection_outline.hide()
	tap_selected=false
	pillar_selected=false
	preview_valid=false
	preview_jump_placement=false
	preview_support=null
	if is_instance_valid(preview): preview.hide()

# A geometric reach overlay, sampled from nearby actual support surfaces.
# Candidate tiles still pass the same final inventory/occupancy/edit guard.
func _physics_process(delta:float)->void:
	if not mining.damaged.is_empty(): mining.tick(delta)
	if not mining_target.is_empty():
		if not enabled: stop_mining("mode_disabled")
		elif not pending_terrain.is_empty(): stop_mining("edit_pending")
		elif game.controls.modal_open(): stop_mining("modal")
		else:
			var current:Dictionary=break_target_at(mining_screen)
			if current!=mining_target:
				stop_mining("target_changed:"+mining_pick_reason,current)
			else:
				_mine_step(mining_target,delta)
	if game==null or not is_instance_valid(game.hero): return
	if not enabled or not get_tree().root.has_meta("outpost_classic_restoration") or game.controls.modal_open():
		range_visual.hide()
		clear_selection()
		pillar_request=false
		return
	if pillar_request:
		pillar_request=false
		_place_pillar()
	range_clock+=delta
	var world_at:Vector3=_world_at(game.hero.global_position)
	if not world_at.is_finite(): return
	var foot:=Vector3i(world_at.floor())
	var count:=int(game.inventory.get(selected_item,0))
	var mainland:Variant=_mainland()
	var publication:int=int(mainland.stream.publisher.published_sections) if is_instance_valid(mainland) and mainland.initialized else -1
	if foot!=range_last_foot or count!=range_last_inventory or publication!=range_last_publication: range_dirty=true
	if range_dirty and range_clock>=0.15 or range_clock>=1.5:
		range_last_foot=foot
		range_last_inventory=count
		range_last_publication=publication
		range_clock=0.0
		range_dirty=false
		_rebuild_range()
	if tap_selected:
		if pillar_selected and not _pillar_allowed(preview_cell): clear_selection()
		elif not pillar_selected and not can_place(preview_cell,preview_jump_placement and _native_jump_candidate(preview_cell)): clear_selection()

func _rebuild_range()->void:
	var hero:Vector3=_world_at(game.hero.global_position)
	if not hero.is_finite():
		range_visual.hide()
		return
	var foot:=Vector3i(hero.floor())
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces:=0
	var space:=get_world_3d().direct_space_state
	var mainland:Variant=_mainland()
	for z in range(foot.z-5,foot.z+6):
		for x in range(foot.x-5,foot.x+6):
			var center:=Vector3(x+0.5,hero.y,z+0.5)
			if Vector2(center.x-hero.x,center.z-hero.z).length()>MAX_REACH: continue
			var scene_center:Vector3=_scene_at(center)
			if not scene_center.is_finite(): continue
			var query:=PhysicsRayQueryParameters3D.create(scene_center+Vector3.UP*2.2,scene_center-Vector3.UP*3.0,1,[game.hero.get_rid()])
			var hit:=space.intersect_ray(query)
			if hit.is_empty() or Vector3(hit.normal).y<0.7: continue
			var cell:=Vector3i(x,ceili(float(hit.position.y)-0.01),z)
			if not can_place(cell): continue
			if is_instance_valid(mainland) and mainland.contains(x,z):
				if mainland.underground_region(Vector3(cell)) or not mainland.stream.is_physics_ready(preload("res://scripts/world/voxel_section_store.gd").section_of(cell)): continue
			var p:=Vector3(x+0.06,float(hit.position.y)+0.025,z+0.06)
			for v:Vector3 in [p,p+Vector3(0,0,0.88),p+Vector3(0.88,0,0.88),p,p+Vector3(0.88,0,0.88),p+Vector3(0.88,0,0)]:
				st.add_vertex(range_visual.to_local(_scene_at(v)))
			faces+=1
	range_visual.mesh=st.commit() if faces>0 else null
	range_visual.visible=faces>0

func _standing_cell()->Vector3i:
	var hero:Vector3=_world_at(game.hero.global_position)
	if not hero.is_finite(): return Vector3i.MAX
	return Vector3i(floori(hero.x),roundi(hero.y),floori(hero.z))

func _pillar_allowed(cell:Vector3i)->bool:
	if _castle_protected(cell): return false
	if not auto_pillar or not enabled or game.hero.swimming or not game.hero.is_on_floor() or game.hero.in_combat: return false
	if _reserved_island_cell(cell): return false
	if cell!=_standing_cell() or blocks.has(cell) or blocks.size()>=MAX_BLOCKS or int(game.inventory.get(selected_item,0))<1: return false
	if not pending_terrain.is_empty() or game.controls.modal_open(): return false
	# The legacy placement path commits immediately. Mainland publication
	# is asynchronous and must use its own staged hop, never a fake floor.
	var mainland:Variant=_mainland()
	if is_instance_valid(mainland) and mainland.contains(cell.x,cell.z): return false
	if game.terrain_surface.archipelago!=null and game.terrain_surface.archipelago.terrain.caves.has_cave(cell.x,cell.z): return false
	var at:Vector3=_world_at(game.hero.global_position)
	if not at.is_finite(): return false
	if absf(at.x-(cell.x+0.5))>0.40 or absf(at.z-(cell.z+0.5))>0.40: return false
	var lift:=Vector3.UP*maxf(0.0,cell.y+1.06-at.y)
	return lift.y<=1.2 and not game.hero.test_move(game.hero.global_transform,lift)

func tap_at(screen:Vector2)->bool:
	if not enabled or not pending_terrain.is_empty(): return false
	var previous:=preview_cell
	var confirmed:=tap_selected
	var was_pillar:=pillar_selected
	update_preview(screen)
	var foot:=_standing_cell()
	# The same ground tile can be selected with the character standing on
	# it. It is not a normal placement collision exception.
	var underfoot:bool=preview_support!=null and preview_cell==foot and _pillar_allowed(foot)
	if underfoot:
		preview_valid=true
		preview.global_position=_scene_at(Vector3(foot)+Vector3.ONE*0.5)
		preview.material_override=valid_material
		preview.show()
	if not preview_valid:
		clear_selection()
		return false
	tap_selected=true
	pillar_selected=underfoot
	if not single_tap and (not confirmed or previous!=preview_cell or was_pillar!=underfoot): return true
	if underfoot:
		pillar_cell=foot
		pillar_item=selected_item
		pillar_request=true
		clear_selection()
		return true
	var placed:=place_preview()
	if not placed: clear_selection()
	return placed

func _place_pillar()->void:
	if pillar_item!=selected_item or not _pillar_allowed(pillar_cell): return
	var hero:CharacterBody3D=game.hero
	var before:=hero.global_position
	var lift:=Vector3.UP*maxf(0.0,pillar_cell.y+1.06-before.y)
	hero.global_position+=lift
	if not can_place(pillar_cell):
		hero.global_position=before
		return
	game.inventory[pillar_item]=int(game.inventory.get(pillar_item,0))-1
	_spawn(pillar_cell,pillar_item)
	if is_instance_valid(game.terrain_surface): game.terrain_surface.restore_path_below(pillar_cell)
	hero.velocity.y=0.0
	# Reuse the existing smooth one-voxel auto-step presentation.
	hero.visual_step_offset-=lift
	hero.step_hop_remaining=hero.STEP_HOP_DURATION
	game._save()
	game._refresh_menu()
	range_dirty=true

func _castle_protected(cell:Vector3i)->bool:
	return is_instance_valid(game.get("starter_castle")) and preload("res://scripts/world/classic_starter_castle.gd").protected_ground(cell.x+0.5,cell.z+0.5)

func _reserved_island_cell(cell:Vector3i) -> bool:
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not is_instance_valid(mainland.terrain.archipelago): return false
	for area: Rect2i in mainland.terrain.archipelago.owned_areas:
		if area.has_point(Vector2i(cell.x,cell.z)): return true
	return false

# Only edit where all six face neighbours belong to this recovered owner.
# The stream itself checks collider readiness before staging the edit.
func _editable_island_cell(cell:Vector3i) -> bool:
	return _island_edit_blocker(cell)==&""

# One evaluation of the authoritative guard, with a diagnostic reason.
func _island_edit_blocker(cell:Vector3i)->StringName:
	var world = _mainland()
	if not _reserved_island_cell(cell): return &"outside_owner"
	if not game.island_recovery_record.get("surface_trial",false): return &"unsupported_owner"
	if not world.stream.island_topology_current(): return &"stale_topology"
	# CODEX REVIEW: only the opt-in multi-owner path can admit a seam
	# edit, and only when the complete native halo is pinned. Original
	# singleton recovery keeps its one-block perimeter restriction.
	var column_mode:bool=world.column_recovery!=null
	if column_mode:
		if not world.column_recovery.edit_coverage_current(cell): return &"column_coverage"
	else:
		if not world.island_recovery_native_ready: return &"owner_recovering"
		if not world.island_recovery_area.grow(-1).has_point(Vector2i(cell.x,cell.z)): return &"owner_boundary"
	var island = world.terrain.archipelago
	# No below-sea breach, reseal or submerged edit is supported by the
	# island dry-owner policy. The existing coast and cave buffer stays
	# intact at both request and publication, including jump placement.
	if cell.y <= island.terrain.SEA_LEVEL + 1 or island.terrain.height_at(cell.x,cell.z) <= island.terrain.SEA_LEVEL + 1: return &"shoreline"
	if blocks.has(cell+Vector3i.UP): return &"supporting_block"
	if island.terrain.caves.has_cave(cell.x,cell.z): return &"cave"
	if not game.prop_placement.available(Vector3(cell)+Vector3.ONE*0.5,0.4): return &"prop_footprint"
	if not column_mode:
		for offset in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
			var section := preload("res://scripts/world/voxel_section_store.gd").section_of(cell+offset)
			if not world.island_recovery_coverage.has(world._key(section)): return &"missing_section_coverage"
	else:
		# Do not open cave/water/prop footprints at the opposite edge of
		# the newly permitted seam. Both ownership and surface policy hold.
		for offset:Vector3i in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
			var adjacent:=cell+offset
			if island.terrain.height_at(adjacent.x,adjacent.z)<=island.terrain.SEA_LEVEL+1: return &"adjacent_shoreline"
			if island.terrain.caves.has_cave(adjacent.x,adjacent.z): return &"adjacent_cave"
	return &""

# CODEX REVIEW: preflight may omit ONLY the hero capsule for an explicitly
# requested native jump edit. All other occupancy and ownership checks run.
# The authoritative publication guard always uses the ordinary full check.
# Experimental shallow mainland reseal from a dry, reachable position.
# No submerged player construction, authored cave acquisition or new
# deep wet allowance. Existing physics and inventory guards still apply.
func _dry_side_reseal(world,cell:Vector3i)->bool:
	if not world.connected_water_preview() or game.hero.swimming or world.pending_teleport.is_finite() or _reserved_island_cell(cell) or world.underground_region(Vector3(cell)): return false
	var store=world.stream.streamer.world.voxels
	if not EXCAVATION.exposed(store,cell,int(DROPS.MATERIALS.get(selected_item,0))): return false
	if world.flooded_scene_at(game.hero.global_position+Vector3.UP*0.1): return false
	var start:Vector3=game.hero.global_position+Vector3.UP*0.9
	var end:Vector3=_scene_at(Vector3(cell)+Vector3.ONE*0.5)
	if not end.is_finite() or start.distance_to(end)>MAX_REACH: return false
	var ray:=PhysicsRayQueryParameters3D.create(start,end,1,[game.hero.get_rid()])
	return game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func can_place(cell: Vector3i, jump_preflight:bool=false) -> bool:
	if jump_preflight and not _native_jump_candidate(cell): return false
	if _reserved_island_cell(cell) and not _editable_island_cell(cell): return false
	if _castle_protected(cell): return false
	if get_tree().root.has_meta("outpost_classic_restoration"):
		if game.hero.swimming: return false
		var mainland:Variant=_mainland()
		if is_instance_valid(mainland) and mainland.contains(cell.x,cell.z):
			var wet:bool=mainland.flooded_at(Vector3(cell)+Vector3(0.5,0.05,0.5))
			if wet or (mainland.connected_water_preview() and cell.y<-2):
				if jump_preflight or not _dry_side_reseal(mainland,cell): return false
				if not mainland.water_floor_classified(cell) and not (pending_terrain.get("cell")==cell and pending_terrain.get("water_classified",false)): return false
		elif cell.y+0.05<-2.82 and game.terrain_surface!=null and game.terrain_surface.surface_y_at(cell.x+0.5,cell.z+0.5)<-2.82:
			return false

	if absi(cell.x)>_world_half() or absi(cell.z)>_world_half() or absi(cell.y)>128: return false
	if blocks.has(cell) or int(game.inventory.get(selected_item, 0)) < 1:
		return false
	var physical:Variant=_mainland()
	if is_instance_valid(physical) and physical.contains(cell.x,cell.z):
		var surface:int=floori(physical.surface_y_at(cell.x+0.5,cell.z+0.5))
		if not EXCAVATION.depth_allowed(cell,surface,OS.get_environment("OUTPOST_DEEP_EXCAVATION")=="1",true): return false
		if EXCAVATION.extended(cell,surface) and not _deep_edit_allowed(physical,cell,int(DROPS.MATERIALS.get(selected_item,0))): return false
	elif blocks.size()>=MAX_BLOCKS: return false
	var dungeon: Node = game.get_node_or_null("Dungeons")
	if dungeon != null and dungeon.get("active_instance") != null:
		return false
	if game.terrain_surface != null and game.terrain_surface.archipelago != null and not (is_instance_valid(physical) and physical.contains(cell.x,cell.z)):
		var caves: Variant = game.terrain_surface.archipelago.terrain.caves
		if caves.has_cave(cell.x, cell.z):
			return false
	var center := _scene_at(Vector3(cell) + Vector3.ONE * 0.5)
	if not center.is_finite(): return false
	if center.distance_to(game.hero.global_position + Vector3.UP * 0.8) > MAX_REACH:
		return false
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * 0.94
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = 1 | 2 | 8
	query.collide_with_areas = true
	# Test the player's actual full-cell penetration separately. All
	# other actors, props and terrain retain the original physics guard.
	if not jump_preflight and preload("res://scripts/interaction/voxel_placement_clearance.gd").actor_overlaps_cell(Vector3i(center.floor()), game.hero):
		return false
	query.exclude = [game.hero.get_rid()]
	return game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func place_preview() -> bool:
	var support: Object = preview_support.get_ref() if preview_support != null else null
	if not enabled or not pending_terrain.is_empty() or not preview_valid or not is_instance_valid(support) or support.is_queued_for_deletion() or not can_place(preview_cell,preview_jump_placement):
		return false
	if preview_jump_placement:
		return _request_terrain(preview_cell,int(DROPS.MATERIALS[selected_item]),selected_item,true)
	var mainland:Variant=_mainland()
	if is_instance_valid(mainland) and (mainland.contains(preview_cell.x,preview_cell.z) or _editable_island_cell(preview_cell)):
		return _request_terrain(preview_cell,int(DROPS.MATERIALS[selected_item]),selected_item)
	game.inventory[selected_item] = int(game.inventory.get(selected_item, 0)) - 1
	_spawn(preview_cell,selected_item)
	if is_instance_valid(game.terrain_surface): game.terrain_surface.restore_path_below(preview_cell)
	game._save()
	clear_selection()
	range_dirty=true
	return true

# Capture a logical block identity, never a collider reference that may
# be replaced by streaming or origin rebasing during a touch hold.
func break_target_at(screen:Vector2)->Dictionary:
	mining_pick_reason="disabled_or_ui"
	if not enabled or game.controls.point_over_ui(screen): return {}
	mining_pick_reason="ray_no_collider"
	var hit:Dictionary=PICKER.resolve(game,screen)
	var body:Variant=hit.get("collider")
	if not is_instance_valid(body): return {}
	if body.has_meta("placed_cell"):
		mining_pick_reason="placed_unavailable_or_out_of_reach"
		var placed:Vector3i=body.get_meta("placed_cell")
		if not blocks.has(placed) or _scene_at(Vector3(placed)+Vector3.ONE*0.5).distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH: return {}
		mining_pick_reason="protected_placed"
		if _castle_protected(placed): return {}
		mining_pick_reason="placed_material"
		var item:String=str(body.get_meta("block_item","wood"))
		if not DROPS.MATERIALS.has(item): return {}
		mining_pick_reason="placed_hit"
		return {"kind":"placed","cell":placed,"body_id":body.get_instance_id(),"material":DROPS.MATERIALS[item]}
	mining_pick_reason="non_voxel_collider"
	if not body.get_meta("physical_voxel_section",false): return {}
	mining_pick_reason="invalid_voxel_face"
	var face := FACE_TARGET.from_face(_world_at(Vector3(hit.position)),Vector3(hit.normal))
	if face.is_empty(): return {}
	var cell: Vector3i = face.cell
	mining_pick_reason="out_of_reach"
	if _scene_at(Vector3(cell)+Vector3.ONE*0.5).distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH: return {}
	mining_pick_reason="native_section_not_ready"
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not mainland.stream.is_physics_ready(preload("res://scripts/world/voxel_section_store.gd").section_of(cell)): return {}
	var blocker:StringName=&""
	if _castle_protected(cell): blocker=&"protected_castle"
	elif _reserved_island_cell(cell): blocker=_island_edit_blocker(cell)
	if blocker!=&"":
		mining_pick_reason=String(blocker)
		if not mining_target.is_empty() and OS.get_environment("OUTPOST_TRACE_MINING")=="1":
			print("PROTECTED PICK reason=",blocker," cell=",cell," target=",mining_target.cell," hit=",hit.position," normal=",hit.normal)
			if blocker==&"prop_footprint":
				for row in game.prop_placement.entries:
					if Vector2(cell.x+0.5,cell.z+0.5).distance_to(row.at)<row.radius+0.7:
						print("FOOTPRINT ",row.at," ",row.radius," owner=",row.owner.get_ref() if row.owner!=null else null)
		return {}
	mining_pick_reason="protected_depth_or_reach"
	if mainland.contains(cell.x,cell.z) and not _deep_edit_allowed(mainland,cell,0): return {}
	mining_pick_reason="unsupported_material"
	var material:int=mainland.stream.streamer.world.voxels.voxel_at(cell)
	var item:Variant=DROPS.MATERIALS.find_key(material)
	if item==null: return {}
	mining_pick_reason="terrain_hit"
	return {"kind":"terrain","cell":cell,"material":material}

func break_at(screen:Vector2,expected:Dictionary={})->bool:
	clear_selection()
	range_dirty=true
	if not pending_terrain.is_empty() or game.controls.modal_open(): return false
	var target:Dictionary=break_target_at(screen)
	if target.is_empty() or (not expected.is_empty() and target!=expected): return false
	var item:Variant=DROPS.MATERIALS.find_key(int(target.material))
	if item==null or not MINING_IDS.has(item): return false
	# Both legacy placed bodies and already-editable native cells use the
	# same hardness clock. Their existing mutation paths remain separate.
	mining_screen=screen
	mining_last_stop={}
	mining_target=target
	if not expected.is_empty():
		# Touch already verified a half-second hold on this exact target.
		# Continue mining until release, target loss or the usual edit commit.
		_mine_step(target,0.5)
	return true

func stop_mining(reason:String="external_cancel",observed:Dictionary={}) -> void:
	if not mining_target.is_empty():
		mining_last_stop={"reason":reason,"target":mining_target.duplicate(),"observed":observed.duplicate(),"screen":mining_screen,"crack_stage":mining_crack_stage,"physics_frame":Engine.get_physics_frames()}
		if OS.get_environment("OUTPOST_TRACE_MINING")=="1":
			print("MINING STOP ",mining_last_stop)
	if not mining_visual_tool.is_empty() and is_instance_valid(game) and is_instance_valid(game.hero):
		game.hero.set_held_tool(game.active_quick_tool)
	mining_visual_tool=""
	mining_target={}
	mining.reset()
	mining_crack_stage=0
	if is_instance_valid(mining_cracks): mining_cracks.hide()

func _show_mining_damage(cell: Vector3i, progress: float) -> void:
	var stage := MINING.stage(progress)
	var at := _scene_at(Vector3(cell))
	if stage<=0 or not at.is_finite() or not is_instance_valid(mining_cracks):
		if is_instance_valid(mining_cracks): mining_cracks.hide()
		return
	if stage!=mining_crack_stage:
		mining_cracks.mesh=mining_crack_meshes[stage-1]
		mining_crack_stage=stage
	mining_cracks.global_position=at
	mining_cracks.show()

func _mine_step(target:Dictionary,delta:float) -> void:
	var item:String=DROPS.MATERIALS.find_key(int(target.material))
	var id:int=MINING_IDS[item]
	# CODEX REVIEW: optional smart selection uses owned, equipped and usable
	# tools without rewriting the adventure quick slot or saving mid-swing.
	# The tool delivering the final work tick pays one use on actual commit.
	var tools:=CATALOG.available_tools(game.equipment,game.inventory,game.construction_tool_powers())
	var chosen:String=CATALOG.choose_tool(id,true,tools) if smart_mining else game.active_quick_tool
	var power:=CATALOG.power(id,chosen,tools)
	var used_tool:String=chosen if power>1.0 else ""
	if smart_mining and not used_tool.is_empty() and mining_visual_tool!=used_tool:
		mining_visual_tool=used_tool
		game.hero.set_held_tool(used_tool)
	if mining.progress_at(target.cell,id)==0: game.hero.gather_swing(item)
	var progress := mining.advance(target.cell,id,power,delta)
	_show_mining_damage(target.cell,progress)
	if progress<1.0: return
	var accepted:bool=false
	if target.kind=="placed":
		accepted=break_cell(target.cell,used_tool)
	else:
		accepted=_request_terrain(target.cell,0,item,false,used_tool)
	if accepted: mining.clear(target.cell)
	stop_mining("edit_accepted" if accepted else "edit_rejected")

func _mainland()->Variant:
	if not get_tree().root.has_meta("outpost_classic_restoration") or not is_instance_valid(game.terrain_surface):
		return null
	return game.terrain_surface.get("continental_world")

# CODEX REVIEW: launch receipt is runtime-only. Require the exact launch
# column, a loaded solid native support and an actual construction jump.
# No queued placement on Space alone; the face click is a separate action.
func _native_jump_candidate(cell:Vector3i)->bool:
	if not enabled or not is_instance_valid(game.hero) or not game.hero.build_jump_active or game.hero.build_jump_origin!=cell or game.hero.swimming or game.hero.in_combat or game.controls.modal_open(): return false
	var hero_at:Vector3=_world_at(game.hero.global_position)
	if not hero_at.is_finite() or floori(hero_at.x)!=cell.x or floori(hero_at.z)!=cell.z: return false
	var world:Variant=_mainland()
	if not is_instance_valid(world) or not world.initialized or world.pending_teleport.is_finite(): return false
	if not world.contains(cell.x,cell.z) and not _editable_island_cell(cell): return false
	var support:=cell+Vector3i.DOWN
	var section:=preload("res://scripts/world/voxel_section_store.gd").section_of(support)
	return world.stream.is_jump_motion_ready(section) and world.stream.streamer.world.voxels.voxel_at(support)>0

func _jump_prepare_guard(cell:Vector3i,material:int)->bool:
	return material>0 and _native_jump_candidate(cell) and _terrain_guard(cell,material,true)

# CODEX REVIEW: conservative timing gate. Profile native worker latency on
# target hardware; if too slow, prewarm meshes rather than bypassing collision.
# No hovering or extending jump airtime. A late/cancelled edit aborts unchanged.
func _jump_publication_gate()->int:
	if pending_terrain.is_empty() or not pending_terrain.get("jump",false): return -1
	var cell:Vector3i=pending_terrain.cell
	if Time.get_ticks_msec()>int(pending_terrain.jump_deadline) or not _native_jump_candidate(cell) or game.hero.build_jump_serial!=int(pending_terrain.jump_serial) or selected_item!=pending_terrain.item: return -1
	var hero_at:Vector3=_world_at(game.hero.global_position)
	var clearance:float=hero_at.y-float(cell.y+1)
	var falling_margin:float=maxf(0.0,-game.hero.velocity.y)/float(Engine.physics_ticks_per_second)+0.08
	if clearance<falling_margin:
		return 0 if game.hero.velocity.y>0.0 else -1
	return 1

# Scope the new depth allowance to natural mainland, never the original
# island, authored city, camp or a legacy/native ownership seam.
func _deep_edit_allowed(world,cell:Vector3i,material:int,check_occupancy:bool=true)->bool:
	var surface:int=floori(world.surface_y_at(cell.x+0.5,cell.z+0.5))
	if not EXCAVATION.extended(cell,surface): return true
	if OS.get_environment("OUTPOST_DEEP_EXCAVATION")!="1" or not world.restoration_checkpoint or world.stream.region_cache==null or not world.contains(cell.x,cell.z) or _reserved_island_cell(cell) or not EXCAVATION.depth_allowed(cell,surface,true,true): return false
	if game.hero.swimming or game.hero.in_combat or world.pending_teleport.is_finite(): return false
	# Keep the entire authored mountain column protected at every depth.
	for offset:Vector3i in [Vector3i.ZERO,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK,Vector3i.UP,Vector3i.DOWN]:
		var p:=cell+offset
		if not world.contains(p.x,p.z) or world.underground_region(Vector3(p.x,0,p.z)) or world.source.camp_overlaps(p.x,p.z,2): return false
		if p.y<EXCAVATION.SEA+1: return false
	if not game.prop_placement.available(Vector3(cell)+Vector3.ONE*0.5,0.4): return false
	if not check_occupancy: return true
	var store=world.stream.streamer.world.voxels
	if not EXCAVATION.exposed(store,cell,material): return false
	# An actual reachable face, not merely a close cell behind another
	# solid wall. The rendered camera cutaway never grants physical reach.
	var ray_start:Vector3=game.hero.global_position+Vector3.UP*0.9
	var ray_end:Vector3=_scene_at(Vector3(cell)+Vector3.ONE*0.5)
	if not ray_end.is_finite(): return false
	var query:=PhysicsRayQueryParameters3D.create(ray_start,ray_end,1,[game.hero.get_rid()])
	var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(query)
	if material>0: return hit.is_empty()
	if hit.is_empty() or not hit.collider.get_meta("physical_voxel_section",false): return false
	var face:=FACE_TARGET.from_face(_world_at(Vector3(hit.position)),Vector3(hit.normal))
	return not face.is_empty() and face.cell==cell

func _terrain_guard(cell:Vector3i,material:int,jump_preflight:bool=false)->bool:
	if _castle_protected(cell): return false
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not mainland.initialized or mainland.edit_checkpoint_rejected or not mainland.active_overworld() or mainland.pending_teleport.is_finite():
		return false
	if (not mainland.contains(cell.x,cell.z) and not _editable_island_cell(cell)) or mainland.underground_region(Vector3(cell)) or blocks.has(cell):
		return false
	var center:=Vector3(cell)+Vector3.ONE*0.5
	if _scene_at(center).distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH:
		return false
	var island_owned:=_reserved_island_cell(cell)
	var surface:float=mainland.terrain.archipelago.terrain.height_at(cell.x,cell.z) if island_owned else mainland.surface_y_at(center.x,center.z)
	if not EXCAVATION.depth_allowed(cell,floori(surface),OS.get_environment("OUTPOST_DEEP_EXCAVATION")=="1",not island_owned): return false
	if EXCAVATION.extended(cell,floori(surface)) and not _deep_edit_allowed(mainland,cell,material): return false
	# Exact pre-edit material and origin receipt; worker preparation
	# cannot consume inventory against a different terrain revision.
	if pending_terrain.get("cell")!=cell or pending_terrain.get("material")!=material: return false
	if pending_terrain.get("origin",[])!=mainland.current_origin(): return false
	if mainland.stream.streamer.world.voxels.voxel_at(cell)!=int(pending_terrain.get("before",-1)): return false
	# Excavation keeps the conservative support/actor protection used by
	# craters. Additions instead use can_place at request AND publication;
	# the crater's extra horizontal and underfoot margins block bridges.
	if material==0 and not preload("res://scripts/world/continental_cyclops_craters.gd").permanent_actor_clearance(mainland,game,cell):
		return false
	var current:int=mainland.stream.streamer.world.voxels.voxel_at(cell)
	if material==0:
		var tool:String=pending_terrain.get("mining_tool","")
		if not tool.is_empty():
			var item:String=pending_terrain.item
			var usable:=CATALOG.available_tools(game.equipment,game.inventory,game.construction_tool_powers())
			if not MINING_IDS.has(item) or CATALOG.power(MINING_IDS[item],tool,usable)<=1.0: return false
		return current==int(DROPS.MATERIALS.get(pending_terrain.get("item",""),-1)) and drops.stacks.size()<DROPS.MAX_STACKS
	return current==0 and selected_item==pending_terrain.get("item","") and int(game.inventory.get(pending_terrain.get("item",""),0))>0 and can_place(cell,jump_preflight)

func _request_terrain(cell:Vector3i,material:int,item:String,jump_placement:bool=false,mining_tool:String="")->bool:
	if _castle_protected(cell): return false
	if jump_placement and (material<=0 or not _native_jump_candidate(cell)): return false
	if _reserved_island_cell(cell) and not _editable_island_cell(cell): return false
	if not pending_terrain.is_empty(): return false
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not mainland.initialized or mainland.edit_checkpoint_rejected or not mainland.active_overworld() or mainland.pending_teleport.is_finite(): return false
	if not mainland.contains(cell.x,cell.z) and not _editable_island_cell(cell): return false
	if mainland.underground_region(Vector3(cell)) or blocks.has(cell): return false
	if not DROPS.MATERIALS.has(item) or (material!=0 and material!=int(DROPS.MATERIALS[item])): return false
	var target:Vector3=_scene_at(Vector3(cell)+Vector3.ONE*0.5)
	if not target.is_finite() or target.distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH: return false
	var island_owned:=_reserved_island_cell(cell)
	var surface:int=int(mainland.terrain.archipelago.terrain.height_at(cell.x,cell.z)) if island_owned else floori(mainland.surface_y_at(cell.x+0.5,cell.z+0.5))
	if not EXCAVATION.depth_allowed(cell,surface,OS.get_environment("OUTPOST_DEEP_EXCAVATION")=="1",not island_owned): return false
	if EXCAVATION.extended(cell,surface) and not _deep_edit_allowed(mainland,cell,material,false): return false
	# At chunk seams an edit needs the neighbouring face colliders too.
	# Ask the same gameplay streamer for them before consuming materials.
	var needed:=EXCAVATION.halo(cell)
	if not mainland._request_sections(needed):
		game.hud.toast("Terrain is preparing. Try this block again.")
		return false
	# CODEX REVIEW: wear is part of the same checkpoint as the edit/drop.
	# Never debit on admission, worker preparation, cancellation or failure.
	var tool_receipt: String=""
	if material==0 and MINING_IDS.has(item):
		var usable:=CATALOG.available_tools(game.equipment,game.inventory,game.construction_tool_powers())
		if CATALOG.power(MINING_IDS[item],mining_tool,usable)>1.0: tool_receipt=mining_tool
	pending_terrain={"cell":cell,"material":material,"item":item,"mining_tool":tool_receipt,"before":mainland.stream.streamer.world.voxels.voxel_at(cell),"origin":mainland.current_origin().duplicate(),"water_classified":mainland.water_floor_classified(cell)}
	if not mainland.stream.player_edit_finished.is_connected(_terrain_finished):
		mainland.stream.player_edit_finished.connect(_terrain_finished)
	var accepted:bool=false
	if jump_placement:
		pending_terrain["jump"]=true
		pending_terrain["jump_serial"]=game.hero.build_jump_serial
		pending_terrain["jump_deadline"]=Time.get_ticks_msec()+JUMP_EDIT_TIMEOUT_MS
		accepted=mainland.stream.request_edits([{"position":cell,"material":material}],_terrain_guard,_jump_prepare_guard,_jump_publication_gate)
	else:
		# CODEX REVIEW: provisional 15-second deadline for deep edits;
		# profile on Android and prewarm workers rather than bypassing
		# the existing collision or inventory transaction.
		var deadline:int=Time.get_ticks_msec()+15000 if EXCAVATION.extended(cell,surface) else 0
		accepted=mainland.stream.request_edits([{"position":cell,"material":material}],_terrain_guard,Callable(),Callable(),deadline)
	if not accepted:
		pending_terrain.clear()
		return false
	preview_valid=false
	preview.hide()
	return true

func _terrain_finished(committed:bool)->void:
	if pending_terrain.is_empty(): return
	var row:=pending_terrain
	pending_terrain={}
	if not committed:
		game.hud.toast("Terrain changed before your edit was ready.")
		return
	var cell:Vector3i=row.cell
	var item:String=row.item
	# A committed replacement must never inherit damage from the old voxel.
	mining.clear(cell)
	if int(row.material)==0:
		VISUAL.fragments(self,cell,DROPS.MATERIALS[item])
		var at:=Vector3(cell)+Vector3(0.5,0.42,0.5)
		# This cell is now air; spawn inside it rather than through a wall.
		if not drops.add_drop(item,at):
			# Capacity was checked again at commit; preserve reward defensively.
			game.grant_item(item,1,true)
		game.spend_construction_tool(str(row.get("mining_tool","")))
	else:
		game.inventory[item]=int(game.inventory.get(item,0))-1
	game._save()
	range_dirty=true
	game._refresh_menu()

func break_cell(cell:Vector3i,mining_tool:String="")->bool:
	if _castle_protected(cell): return false
	if not enabled or not pending_terrain.is_empty() or not blocks.has(cell): return false
	var body:StaticBody3D=blocks[cell]
	if body.global_position.distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH: return false
	var item:String=body.get_meta("block_item","wood")
	var center:=body.global_position
	var ray:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*0.45,center-Vector3.UP*8.0,1,[body.get_rid(),game.hero.get_rid()])
	var floor_hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	var at:Vector3=Vector3(floor_hit.position)+Vector3.UP*0.32 if not floor_hit.is_empty() else center
	if not drops.add_drop(item,_world_at(at)): return false
	blocks.erase(cell)
	mining.clear(cell)
	range_dirty=true
	body.collision_layer=0
	body.hide()
	body.queue_free()
	_room_block_count=-1
	VISUAL.fragments(self,cell,DROPS.MATERIALS[item])
	var usable:=CATALOG.available_tools(game.equipment,game.inventory,game.construction_tool_powers())
	if CATALOG.power(MINING_IDS[item],mining_tool,usable)>1.0: game.spend_construction_tool(mining_tool)
	game._save()
	return true

func _spawn(cell: Vector3i,item:String="wood") -> void:
	mining.clear(cell)
	var body := StaticBody3D.new()
	body.set_meta("placed_cell",cell)
	body.set_meta("block_item",item)
	body.name = "PlacedBlock_%d_%d_%d" % [cell.x, cell.y, cell.z]
	body.position = Vector3(cell) + Vector3.ONE * 0.5
	body.collision_layer = 1
	add_child(body)
	var shape := CollisionShape3D.new()
	var cube := BoxShape3D.new()
	cube.size = Vector3.ONE
	shape.shape = cube
	body.add_child(shape)
	# Original 16px atlas; keep geometry and inventory material IDs separate.
	var palette=preload("res://scripts/voxel/voxel_palette.gd")
	var top:int={"wood":11,"stone":4,"dirt":3,"grass":0,"sand":5,"snow":4,"leaves":9}.get(item,11)
	var side:int=3 if item=="grass" else top
	var tint:=Color(1.45,1.48,1.52) if item=="snow" else Color.WHITE
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	palette.box(st,Vector3.ZERO,Vector3.ONE,top,side,side,tint)
	var mesh:MeshInstance3D=palette.as_instance(st,"VisibleBlock")
	body.add_child(mesh)
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow := MeshInstance3D.new()
	shadow.name = "BlockShadow"
	shadow.mesh = mesh.mesh
	shadow.material_override = mesh.material_override
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	body.add_child(shadow)
	blocks[cell] = body
	_room_block_count = -1
