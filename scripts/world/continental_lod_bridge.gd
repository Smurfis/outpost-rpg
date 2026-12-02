extends RefCounted
## Visual-only ownership adapter. Never publishes physical state or map data.
const LOD = preload("res://scripts/world/distant_terrain_lod.gd")
const ADAPTIVE = preload("res://scripts/world/renderer_adaptive_distance.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var world
var lod: LOD
var site_columns: Dictionary = {}
var surface_sections: Dictionary = {}
var camera_budget_enabled:=false
var vegetation := false
var skirts := false
var adaptive: ADAPTIVE
var profile_name := "legacy"
var last_focus := Vector2i(99999,99999)

func configure(owner,seed_value: int,profile: String) -> bool:
	world=owner
	profile_name=OS.get_environment("OUTPOST_GRAPHICS_PROFILE")
	if profile_name.is_empty(): profile_name="legacy"
	camera_budget_enabled=OS.get_environment("OUTPOST_CAMERA_LOD")=="1"
	vegetation=OS.get_environment("OUTPOST_LOD_VEGETATION")=="1"
	skirts=OS.get_environment("OUTPOST_LOD_CURTAINS")=="1"
	lod=LOD.new()
	lod.name="DistantTerrainLOD"
	lod.half_extent=world.half_extent
	if not lod.configure(seed_value,profile,vegetation,skirts,OS.get_environment("OUTPOST_LOD_REGIONS")=="1",OS.get_environment("OUTPOST_ASYNC_LOD")=="1"):
		lod.free()
		lod=null
		return false
	var initial:=3 if profile_name=="performance" else 4 if profile_name=="balanced" else 5
	lod.set_visual_radius(initial)
	if OS.get_environment("OUTPOST_ADAPTIVE_DISTANCE")=="1":
		adaptive=ADAPTIVE.new()
		var target:=int(OS.get_environment("OUTPOST_TARGET_FPS"))
		adaptive.configure(target if target>0 else 30,initial)
	world.add_child(lod)
	world.stream.section_requested.connect(_on_section_requested)
	if OS.get_environment("OUTPOST_LOD_HAZE")=="1": lod.set_haze(true)
	return true

func _on_section_requested(section: Vector3i) -> void:
	lod.retire_column(Vector2i(section.x,section.z))

## Site planners MUST reserve their full world-cell rectangle before any
## structure is requested or rendered. Reservations persist until released.
func reserve_site(id: String,bounds: Rect2i) -> bool:
	if id.is_empty() or bounds.size.x<=0 or bounds.size.y<=0 or bounds.size.x>2048 or bounds.size.y>2048: return false
	var extent:int=world.half_extent
	if bounds.position.x< -extent or bounds.position.y< -extent or bounds.end.x>extent or bounds.end.y>extent: return false
	var cells: Array[Vector2i]=[]
	for z in range(bounds.position.y>>4,((bounds.end.y-1)>>4)+1):
		for x in range(bounds.position.x>>4,((bounds.end.x-1)>>4)+1):
			var cell:=Vector2i(x,z)
			cells.append(cell)
			lod.retire_column(cell)
	site_columns[id]=cells
	return true

func release_site(id: String) -> void:
	site_columns.erase(id)

static func _column_key(key: String) -> Vector2i:
	var parts:=key.split(":")
	return Vector2i(int(parts[0]),int(parts[2]))

func _non_natural() -> Dictionary:
	var result: Dictionary={}
	for key: String in world.stream.streamer.world.voxels.edits:
		result[_column_key(key)]=true
	for key: String in world.stream.streamer.world.voxels.temporary_air:
		result[_column_key(key)]=true
	if not world.stream.staged_edit.is_empty():
		for key: String in world.stream.staged_edit.keys_set:
			result[_column_key(key)]=true
	for cells: Array in site_columns.values():
		for cell: Vector2i in cells: result[cell]=true
	return result

func exclusions() -> Array[Vector2i]:
	var result:=_non_natural()
	for group: Dictionary in [world.wanted,world.motion_required,world.stream.visible_sections,world.stream.actor_sections,world.stream.pending_meshes]:
		for key: String in group:
			result[_column_key(key)]=true
	var cells: Array[Vector2i]=[]
	for cell: Vector2i in result: cells.append(cell)
	return cells

func _hidden_trees() -> Dictionary:
	var hidden: Dictionary={}
	var now:=Time.get_ticks_msec()
	for id: String in world.ecology.history:
		var state: Dictionary=world.ecology.history[id]
		if not bool(state.active) and int(state.until)>now: _hide_id(hidden,id)
	for entry: Dictionary in world.ecology.columns.values():
		var parent: Node3D=entry.root
		for node in parent.get_children():
			if node.kind=="wood" and not node.active and node.cooldown>0.0 and node.has_meta("natural_id"):
				_hide_id(hidden,str(node.get_meta("natural_id")))
	return hidden

static func _hide_id(hidden: Dictionary,id: String) -> void:
	var parts:=id.split(":")
	if parts.size()!=3 or parts[0]!="natural": return
	var cell:=Vector2i(int(parts[1])>>4,int(parts[2])>>4)
	if not hidden.has(cell): hidden[cell]=[]
	hidden[cell].append(id)

func _ready_natural(focus: Vector3) -> Array[Vector2i]:
	var ready: Array[Vector2i]=[]
	var blocked:=_non_natural()
	var columns: Dictionary={}
	var center:=Vector2i(floori(focus.x)>>4,floori(focus.z)>>4)
	for section: Vector3i in world.stream.visible_sections.values():
		var cell:=Vector2i(section.x,section.z)
		if maxi(absi(cell.x-center.x),absi(cell.y-center.y))<=LOD.RADIUS and not blocked.has(cell):
			# Every generated vertical section carries the same natural levels.
			# No second 256-column terrain sampling pass on the game thread.
			var key:=STORE.section_key(section.x,section.y,section.z)
			var snapshot: Dictionary=world.stream.streamer.world.voxels.generated.get(key,{})
			var levels: PackedInt32Array=snapshot.get("surface_levels",PackedInt32Array())
			if not levels.is_empty(): columns[cell]=levels
	for cell: Vector2i in surface_sections.keys():
		if not columns.has(cell): surface_sections.erase(cell)
	# Unknown metadata fails open: skip the optional curtain, never assume
	# a physical neighbour is ready from a corner-height approximation.
	for cell: Vector2i in columns:
		surface_sections[cell]=columns[cell]
		var complete:=true
		for sy: int in surface_sections[cell]:
			if not world.stream.is_physics_ready(Vector3i(cell.x,sy,cell.y)):
				complete=false
				break
		if complete: ready.append(cell)
	return ready

func clear() -> void:
	if lod!=null: lod.clear()
	surface_sections.clear()
	last_focus=Vector2i(99999,99999)
	if adaptive!=null: adaptive.reset_window()

func tick(focus: Vector3,active: bool) -> void:
	if lod==null: return
	if not active:
		clear()
		return
	var cell:=Vector2i(floori(focus.x)>>4,floori(focus.z)>>4)
	if adaptive!=null:
		var jumped: bool=last_focus!=Vector2i(99999,99999) and (cell-last_focus).length_squared()>4
		var eligible: bool=not jumped and world.stream.pending_meshes.is_empty() and lod.pending_count()==0 and DisplayServer.get_name()!="headless"
		if adaptive.sample(Time.get_ticks_msec(),float(Engine.get_frames_per_second()),eligible): lod.set_visual_radius(adaptive.radius)
	last_focus=cell
	var hidden:=_hidden_trees() if vegetation else {}
	var natural: Array[Vector2i]=[]
	if skirts: natural=_ready_natural(focus)
	# Physical generation/publication gets first refusal on CPU time.
	var publisher: Node=world.stream.publisher
	var recent_expensive: bool=Engine.get_physics_frames()-int(publisher.last_publish_frame)<=1 and int(publisher.last_publish_usec)>4000
	var camera: Camera3D=null
	if camera_budget_enabled and is_instance_valid(world.game) and world.game.gameplay_camera_budget:
		camera=world.game.camera
	lod.tick(focus,exclusions(),true,world.stream.pending_meshes.is_empty() and not recent_expensive,hidden,natural,camera)
