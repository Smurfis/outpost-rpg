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
const MATERIAL_ORDER=["wood","stone","dirt","grass","sand","snow","leaves"]
var game: Node3D
var enabled := false
var preview: MeshInstance3D
var preview_cell := Vector3i.ZERO
var preview_valid := false
var blocks: Dictionary = {}
var valid_material: StandardMaterial3D
var invalid_material: StandardMaterial3D
var preview_support: WeakRef
const ROOM_SCAN_RADIUS := 8
var _room_clock := 0.0
var _room_cell := Vector3i(99999, 99999, 99999)
var _room_block_count := -1
var _room_cells: Dictionary = {}

func _world_half()->int:
	return maxi(1024,int(game.terrain_surface.map_world_half)) if is_instance_valid(game.terrain_surface) else 1024

func setup(owner_game: Node3D, saved: Array, saved_drops:Array=[]) -> void:
	game = owner_game
	name = "ExperimentalBuilding"
	preview = MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.98
	preview.mesh = cube
	valid_material = _preview_material(Color(0.2, 0.9, 0.4, 0.45))
	invalid_material = _preview_material(Color(0.95, 0.2, 0.2, 0.45))
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(preview)
	preview.hide()
	for entry in saved.slice(0, MAX_BLOCKS):
		if entry is Array and entry.size() in [3,4] and (entry[0] is int or entry[0] is float) and (entry[1] is int or entry[1] is float) and (entry[2] is int or entry[2] is float):
			var cell := Vector3i(int(entry[0]), int(entry[1]), int(entry[2]))
			if absi(cell.x) <= _world_half() and absi(cell.z) <= _world_half() and absi(cell.y) <= 128 and not blocks.has(cell):
				var item:String=str(entry[3]) if entry.size()==4 else "wood"
				if DROPS.MATERIALS.has(item): _spawn(cell,item)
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
	enabled = value
	preview.visible = value and preview_valid

func cycle_mode()->void:
	if not enabled:
		selected_item="wood"
		set_enabled(true)
	elif MATERIAL_ORDER.find(selected_item)<MATERIAL_ORDER.size()-1:
		selected_item=MATERIAL_ORDER[MATERIAL_ORDER.find(selected_item)+1]
	else:
		set_enabled(false)
	preview_valid=false
	preview.hide()
	game.hud.toast(("Build %s (%d) • tap place / hold break" if not game.controls.desktop else "Build %s (%d) • RMB place / LMB break") % [selected_item,int(game.inventory.get(selected_item,0))] if enabled else "Building closed")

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
	var position: Vector3 = game.hero.global_position
	var head := Vector3i(floori(position.x), floori(position.y + 1.0), floori(position.z))
	if head != _room_cell or blocks.size() != _room_block_count:
		_room_cell = head
		_room_block_count = blocks.size()
		_room_cells = _enclosed_room(head)
	var view := Vector2(game.camera.global_position.x - position.x, game.camera.global_position.z - position.z).normalized()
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

func update_preview(screen: Vector2) -> void:
	preview_valid = false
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
	var point: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	if normal.length_squared() < 0.5:
		preview.hide()
		return
	# A point just beyond the face selects the adjacent world-grid cell.
	var adjacent: Vector3 = point + normal.normalized() * 0.05
	preview_cell = Vector3i(floori(adjacent.x), floori(adjacent.y), floori(adjacent.z))
	if normal.y > 0.7:
		# Starter ground is slightly below zero rather than exactly on grid.
		preview_cell.y = ceili(point.y - 0.01)
	var center := Vector3(preview_cell) + Vector3.ONE * 0.5
	preview_valid = can_place(preview_cell)
	preview.global_position = center
	preview.material_override = valid_material if preview_valid else invalid_material
	preview.show()

func can_place(cell: Vector3i) -> bool:
	if absi(cell.x)>_world_half() or absi(cell.z)>_world_half() or absi(cell.y)>128: return false
	if blocks.has(cell) or blocks.size() >= MAX_BLOCKS or int(game.inventory.get(selected_item, 0)) < 1:
		return false
	var dungeon: Node = game.get_node_or_null("Dungeons")
	if dungeon != null and dungeon.get("active_instance") != null:
		return false
	if game.terrain_surface != null and game.terrain_surface.archipelago != null:
		var caves: Variant = game.terrain_surface.archipelago.terrain.caves
		if caves.has_cave(cell.x, cell.z):
			return false
	var center := Vector3(cell) + Vector3.ONE * 0.5
	if center.distance_to(game.hero.global_position + Vector3.UP * 0.8) > MAX_REACH:
		return false
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * 0.94
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = 1 | 2 | 8
	query.collide_with_areas = true
	return game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func place_preview() -> bool:
	var support: Object = preview_support.get_ref() if preview_support != null else null
	if not enabled or not pending_terrain.is_empty() or not preview_valid or not is_instance_valid(support) or support.is_queued_for_deletion() or not can_place(preview_cell):
		return false
	var mainland:Variant=_mainland()
	if is_instance_valid(mainland) and mainland.contains(preview_cell.x,preview_cell.z):
		return _request_terrain(preview_cell,int(DROPS.MATERIALS[selected_item]),selected_item)
	game.inventory[selected_item] = int(game.inventory.get(selected_item, 0)) - 1
	_spawn(preview_cell,selected_item)
	game._save()
	preview_valid = false
	return true

func break_at(screen:Vector2)->bool:
	if not enabled or game.controls.point_over_ui(screen): return false
	var hit:Dictionary=PICKER.resolve(game,screen)
	var body:Variant=hit.get("collider")
	if not is_instance_valid(body): return false
	if body.has_meta("placed_cell"): return break_cell(body.get_meta("placed_cell"))
	if not body.get_meta("physical_voxel_section",false): return false
	var cell:=Vector3i((Vector3(hit.position)-Vector3(hit.normal)*0.05).floor())
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not mainland.stream.is_physics_ready(preload("res://scripts/world/voxel_section_store.gd").section_of(cell)): return false
	var material:int=mainland.stream.streamer.world.voxels.voxel_at(cell)
	var item:Variant=DROPS.MATERIALS.find_key(material)
	return item!=null and _request_terrain(cell,0,str(item))

func _mainland()->Variant:
	if not get_tree().root.has_meta("outpost_classic_restoration") or not is_instance_valid(game.terrain_surface):
		return null
	return game.terrain_surface.get("continental_world")

func _terrain_guard(cell:Vector3i,material:int)->bool:
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not mainland.initialized or mainland.edit_checkpoint_rejected or not mainland.active_overworld() or mainland.pending_teleport.is_finite():
		return false
	if not mainland.contains(cell.x,cell.z) or mainland.underground_region(Vector3(cell)) or blocks.has(cell):
		return false
	var center:=Vector3(cell)+Vector3.ONE*0.5
	if center.distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH:
		return false
	# First excavation pass is deliberately shallow; authored cities and
	# the original starter island are not destructive terrain.
	var surface:float=mainland.surface_y_at(center.x,center.z)
	if cell.y<floori(surface)-6 or cell.y>floori(surface)+16:
		return false
	if not is_instance_valid(mainland.craters) or not mainland.craters._clearance(cell,material==0):
		return false
	var current:int=mainland.stream.streamer.world.voxels.voxel_at(cell)
	if material==0:
		return current==int(DROPS.MATERIALS.get(pending_terrain.get("item",""),-1)) and drops.stacks.size()<DROPS.MAX_STACKS
	return current==0 and int(game.inventory.get(pending_terrain.get("item",""),0))>0 and can_place(cell)

func _request_terrain(cell:Vector3i,material:int,item:String)->bool:
	if not pending_terrain.is_empty(): return false
	var mainland:Variant=_mainland()
	if not is_instance_valid(mainland) or not mainland.initialized: return false
	pending_terrain={"cell":cell,"material":material,"item":item}
	if not mainland.stream.player_edit_finished.is_connected(_terrain_finished):
		mainland.stream.player_edit_finished.connect(_terrain_finished)
	if not mainland.stream.request_edits([{"position":cell,"material":material}],_terrain_guard):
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
	if int(row.material)==0:
		VISUAL.fragments(self,cell,DROPS.MATERIALS[item])
		var at:=Vector3(cell)+Vector3(0.5,0.42,0.5)
		# This cell is now air; spawn inside it rather than through a wall.
		if not drops.add_drop(item,at):
			# Capacity was checked again at commit; preserve reward defensively.
			game.grant_item(item,1,true)
	else:
		game.inventory[item]=int(game.inventory.get(item,0))-1
	game._save()
	game._refresh_menu()

func break_cell(cell:Vector3i)->bool:
	if not enabled or not pending_terrain.is_empty() or not blocks.has(cell): return false
	var body:StaticBody3D=blocks[cell]
	if body.global_position.distance_to(game.hero.global_position+Vector3.UP*0.8)>MAX_REACH: return false
	var item:String=body.get_meta("block_item","wood")
	var center:=body.global_position
	var ray:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*0.45,center-Vector3.UP*8.0,1,[body.get_rid(),game.hero.get_rid()])
	var floor_hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	var at:Vector3=Vector3(floor_hit.position)+Vector3.UP*0.32 if not floor_hit.is_empty() else center
	if not drops.add_drop(item,at): return false
	blocks.erase(cell)
	body.collision_layer=0
	body.hide()
	body.queue_free()
	_room_block_count=-1
	VISUAL.fragments(self,cell,DROPS.MATERIALS[item])
	game._save()
	return true

func _spawn(cell: Vector3i,item:String="wood") -> void:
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
	var mesh := MeshInstance3D.new()
	mesh.name = "VisibleBlock"
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = VISUAL.block_color(DROPS.MATERIALS[item])
	mesh.material_override = material
	body.add_child(mesh)
	var shadow := MeshInstance3D.new()
	shadow.name = "BlockShadow"
	shadow.mesh = box
	shadow.material_override = material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	body.add_child(shadow)
	blocks[cell] = body
	_room_block_count = -1
