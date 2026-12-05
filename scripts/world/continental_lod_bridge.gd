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
const DISTANCE_PREFS="user://outpost_graphics.cfg"
const DISTANCES={"Low":4,"Medium":6,"High":7}
var distance_preset:="Medium"

func configure(owner,seed_value: int,profile: String) -> bool:
	world=owner
	profile_name=OS.get_environment("OUTPOST_GRAPHICS_PROFILE")
	if profile_name.is_empty(): profile_name="legacy"
	camera_budget_enabled=OS.get_environment("OUTPOST_CAMERA_LOD")=="1"
	# Until felling, occlusion and handoff are ready, only original live resource trees populate the restored adventure by default.
	vegetation=OS.get_environment("OUTPOST_LOD_VEGETATION")=="1"
	skirts=OS.get_environment("OUTPOST_LOD_CURTAINS")=="1"
	lod=LOD.new()
	lod.name="DistantTerrainLOD"
	lod.half_extent=world.half_extent
	if world.restoration_checkpoint: lod.radius_limit=LOD.EXTENDED_RADIUS
	# CODEX REVIEW: keep the restored adventure's silhouette blocky without
	# modifying its generator or collision. Smooth is an A/B diagnostic,
	# not a different world or an alternative save format.
	var stepped:bool=world.restoration_checkpoint and OS.get_environment("OUTPOST_SMOOTH_DISTANT_LOD")!="1"
	if not lod.configure(seed_value,profile,vegetation,skirts,OS.get_environment("OUTPOST_LOD_REGIONS")=="1",world.restoration_checkpoint or OS.get_environment("OUTPOST_ASYNC_LOD")=="1",world.source.legacy_ocean_half,stepped):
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
	if world.restoration_checkpoint:
		world.stream.section_published.connect(_on_section_published)
		var config:=ConfigFile.new()
		config.load(DISTANCE_PREFS)
		var saved:String=str(config.get_value("graphics","distance","Medium"))
		set_distance_preset(saved if DISTANCES.has(saved) else "Medium",false)
	if OS.get_environment("OUTPOST_LOD_HAZE")=="1": lod.set_haze(true)
	return true

func set_distance_preset(value:String,persist:bool=true)->bool:
	if not world.restoration_checkpoint or not DISTANCES.has(value) or lod==null: return false
	distance_preset=value
	adaptive=null # Explicit user distance must not be silently changed.
	lod.set_visual_radius(int(DISTANCES[value]))
	if persist:
		var config:=ConfigFile.new()
		config.load(DISTANCE_PREFS)
		config.set_value("graphics","distance",value)
		return config.save(DISTANCE_PREFS)==OK
	return true

func _on_section_requested(section: Vector3i) -> void:
	if not world.restoration_checkpoint:
		lod.retire_column(Vector2i(section.x,section.z))

func _on_section_published(section:Vector3i)->void:
	var node:Node=world.stream.publisher.residents.get(STORE.section_key(section.x,section.y,section.z))
	if is_instance_valid(node) and node.get_node_or_null("PhysicalVisual")!=null:
		lod.retire_column(Vector2i(section.x,section.z))

func _pending_handoff()->Dictionary:
	var pending:Dictionary={}
	if not world.restoration_checkpoint: return pending
	var blocked:=_non_natural()
	var published:Dictionary={}
	for key:String in world.stream.visible_sections:
		var cell:=_column_key(key)
		var node:Node=world.stream.publisher.residents.get(key)
		if is_instance_valid(node) and node.get_node_or_null("PhysicalVisual")!=null:
			published[cell]=true
		elif world.stream.pending_meshes.has(key) and not blocked.has(cell):
			pending[cell]=true
	for cell in published: pending.erase(cell)
	return pending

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
	if world.restoration_checkpoint:
		var at:Vector3=world.hero_world_position()
		var focus:Vector2i=Vector2i(floori(at.x)>>4,floori(at.z)>>4)
		for dz in range(-lod.visual_radius(),lod.visual_radius()+1):
			for dx in range(-lod.visual_radius(),lod.visual_radius()+1):
				var cell:=focus+Vector2i(dx,dz)
				if not world.contains(cell.x*16+8,cell.y*16+8): result[cell]=true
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
		if maxi(absi(cell.x-center.x),absi(cell.y-center.y))<=lod.visual_radius() and not blocked.has(cell):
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
	if camera_budget_enabled and world.current_origin()==[0,0,0] and is_instance_valid(world.game) and world.game.gameplay_camera_budget:
		camera=world.game.camera
	var allow_lod:bool=not recent_expensive and (world.stream.pending_meshes.is_empty() or (world.restoration_checkpoint and lod._async_enabled and Engine.get_physics_frames()%4==0))
	lod.tick(focus,exclusions(),true,allow_lod,hidden,natural,camera,_pending_handoff())
