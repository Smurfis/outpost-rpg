extends Node3D
## Main-thread publication boundary for section visuals and physical collision.
## Callers retain the old revision until the full replacement is prepared.
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const SCREEN_CULL = preload("res://scripts/world/renderer_screen_occlusion.gd")
const CUTAWAY_CULL = preload("res://scripts/world/renderer_cutaway_cull.gd")
const COMPRESSION = preload("res://scripts/world/voxel_visual_compression.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
var mesher := MESHER.new()
var native_collision:RefCounted
var revisions: Dictionary = {}
var residents: Dictionary = {}
# Explicitly enabled only by a coordinated local-world owner.
var managed_origin:Array=[]
var retained: Dictionary = {}
var material: Material
var architecture := ""
var city_view_active:=false
var city_material: Material
var compress_visuals := false
var cutaway_culling := false
var screen_occlusion := false
var screen_hidden := 0
var screen_pairs := 0
var screen_usec := 0
var screen_peak_usec := 0
var _screen_hidden_nodes: Array[MeshInstance3D]=[]
var _cutaway_active := false
var _cutaway_plane := INF
var last_publish_frame := -100
var last_publish_usec := 0
var peak_publish_usec := 0
var publish_groups := 0
var published_sections := 0
var rejected_groups := 0

func _ready() -> void:
	# Game._camera runs at default priority. Evaluate after its final orbit.
	process_priority=1000
	set_process(screen_occlusion and city_view_active)

func _restore_screen_occlusion() -> void:
	for visual in _screen_hidden_nodes:
		if is_instance_valid(visual): visual.visible=city_view_active
	_screen_hidden_nodes.clear()
	screen_hidden=0

func _process(_delta: float) -> void:
	update_screen_occlusion(get_viewport().get_camera_3d())

func _eligible_city_mesh(node: Node3D,camera: Camera3D) -> MeshInstance3D:
	if not node.is_visible_in_tree(): return null
	var visual:=node.get_node_or_null("CityVisual") as MeshInstance3D
	if visual==null or visual.mesh==null or visual.material_override!=city_material or visual.material_overlay!=null or not is_zero_approx(visual.transparency): return null
	if visual.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or (visual.layers&camera.cull_mask)==0: return null
	if visual.visibility_range_begin!=0 or visual.visibility_range_end!=0 or not visual.global_transform.basis.is_equal_approx(Basis.IDENTITY): return null
	return visual

## Only capped city visuals participate: they use an opaque non-discarding
## shader and already do not cast shadows. Physical meshes are untouched.
## Restore first; recompute synchronously after the camera moves.
func update_screen_occlusion(camera: Camera3D) -> void:
	_restore_screen_occlusion()
	screen_pairs=0
	screen_usec=0
	if not screen_occlusion or not city_view_active or not is_instance_valid(camera) or camera.projection!=Camera3D.PROJECTION_ORTHOGONAL: return
	if residents.size()>SCREEN_CULL.MAX_SECTIONS or not city_material is ShaderMaterial: return
	if city_material.shader!=preload("res://scripts/world/voxel_block_gradient.gdshader") or bool(city_material.get_shader_parameter("underground_cutaway")): return
	var started:=Time.get_ticks_usec()
	var targets: Array=[]
	var faces: Array=[]
	for node: Node3D in residents.values():
		var visual:=_eligible_city_mesh(node,camera)
		if visual==null: continue
		var bounds: AABB=visual.global_transform*visual.mesh.get_aabb()
		var target:=SCREEN_CULL.target_projection(camera,bounds)
		if not target.is_empty(): targets.append({"visual":visual,"projection":target})
		for local_face: Dictionary in node.get_meta("screen_faces",[]):
			var projected:=SCREEN_CULL.face_projection(camera,local_face,visual.global_transform)
			if not projected.is_empty(): faces.append({"visual":visual,"projection":projected})
	# Near-to-far proof ensures a hidden occluder itself has an even nearer
	# covering face. No cycles can hide mutually dependent sections.
	for target: Dictionary in targets:
		for face: Dictionary in faces:
			if screen_pairs>=SCREEN_CULL.MAX_PAIRS: break
			if target.visual==face.visual: continue
			screen_pairs+=1
			if SCREEN_CULL.covers(target.projection,face.projection):
				var visual: MeshInstance3D=target.visual
				visual.visible=false
				_screen_hidden_nodes.append(visual)
				break
		if screen_pairs>=SCREEN_CULL.MAX_PAIRS: break
	screen_hidden=_screen_hidden_nodes.size()
	screen_usec=Time.get_ticks_usec()-started
	screen_peak_usec=maxi(screen_peak_usec,screen_usec)

func set_city_view(enabled: bool) -> void:
	if city_view_active==enabled: return
	_restore_screen_occlusion()
	city_view_active=enabled
	set_process(screen_occlusion and enabled)
	for node: Node3D in residents.values(): _apply_view(node)

func _apply_view(node: Node3D) -> void:
	var has_city:=node.has_meta("has_city_view")
	var ordinary:=node.get_node_or_null("PhysicalVisual") as MeshInstance3D
	var sliced:=node.get_node_or_null("CityVisual") as MeshInstance3D
	if ordinary!=null:
		var hidden:=false
		if cutaway_culling and _cutaway_active and ordinary.is_inside_tree() and ordinary.mesh!=null and ordinary.material_override==material and material is ShaderMaterial:
			if material.shader==preload("res://scripts/world/voxel_block_gradient.gdshader") and bool(material.get_shader_parameter("underground_cutaway")):
				hidden=CUTAWAY_CULL.fully_above(ordinary.mesh.get_aabb(),ordinary.global_transform,_cutaway_plane)
		ordinary.set_meta("cutaway_culled",hidden)
		ordinary.visible=not (has_city and city_view_active) and not hidden
	if sliced!=null: sliced.visible=city_view_active

## Called after shader uniforms are updated. No physics, navigation, retention
## or actor changes. Capped city visuals are intentionally never culled.
func sync_cutaway_culling(active: bool,plane: float) -> void:
	if not cutaway_culling: return
	var enabled:=active and is_finite(plane)
	if _cutaway_active==enabled and (not enabled or _cutaway_plane==plane): return
	_cutaway_active=enabled
	_cutaway_plane=plane if enabled else INF
	for node: Node3D in residents.values(): _apply_view(node)

func cutaway_culled_count() -> int:
	var count:=0
	for node: Node3D in residents.values():
		var ordinary:=node.get_node_or_null("PhysicalVisual") as MeshInstance3D
		if ordinary!=null and bool(ordinary.get_meta("cutaway_culled",false)) and not (city_view_active and node.has_meta("has_city_view")): count+=1
	return count

func set_revision(key: String, revision: int) -> void:
	if screen_hidden>0: _restore_screen_occlusion()
	revisions[key] = revision

func set_retained(keys: Array[String]) -> void:
	retained.clear()
	for key in keys: retained[key] = true

# A coordinated owner supplies every independent movable actor/camera
# root. Validate the whole shift before touching any resident transform.
# Logical keys, revisions, meshes, shapes and occupancy never change.
func rebase_origin(previous:Array,next:Array,anchors:Array[Node3D])->bool:
	if not is_inside_tree() or not global_transform.is_equal_approx(Transform3D.IDENTITY): return false
	if not LOGICAL.valid_cell(previous) or not LOGICAL.valid_cell(next): return false
	if previous!=LOGICAL.region_origin(previous) or next!=LOGICAL.region_origin(next): return false
	if not managed_origin.is_empty() and managed_origin!=previous: return false
	var targets:Dictionary={}
	for key:String in residents:
		var node:Node3D=residents[key]
		if not is_instance_valid(node): return false
		var parts:PackedStringArray=key.split(":")
		if parts.size()!=3: return false
		var cell:Array=[int(parts[0])*STORE.SIZE,int(parts[1])*STORE.SIZE,int(parts[2])*STORE.SIZE]
		var old:Vector3=LOGICAL.local_position(cell,previous)
		var shifted:Vector3=LOGICAL.local_position(cell,next)
		if not old.is_finite() or not shifted.is_finite() or not node.position.is_equal_approx(old): return false
		targets[node]=shifted
	for anchor:Node3D in anchors:
		if not is_instance_valid(anchor) or not anchor.is_inside_tree() or anchor.get_world_3d()!=get_world_3d() or anchor==self or is_ancestor_of(anchor) or anchor.is_ancestor_of(self) or targets.has(anchor): return false
		for other:Node3D in anchors:
			if is_instance_valid(other) and other!=anchor and (other.is_ancestor_of(anchor) or anchor.is_ancestor_of(other)): return false
		var shifted:Vector3=LOGICAL.shifted_position(anchor.global_position,previous,next)
		if not shifted.is_finite(): return false
		targets[anchor]=shifted
	_restore_screen_occlusion()
	for node:Node3D in targets:
		node.global_position=targets[node]
		node.reset_physics_interpolation()
	managed_origin=next.duplicate()
	for node:Node3D in residents.values(): _apply_view(node)
	return true

## Build mesh and shape before touching the tree; reject stale prepared results.
## Call from a main-thread physics synchronization point, never from workers.
func publish(data: Dictionary, revision: int, origin: Variant = null) -> bool:
	return publish_batch([{"data":data,"revision":revision}],origin)

## Validate and allocate every replacement before changing any resident.
## An invalid or stale member leaves the entire previous group untouched.
func publish_batch(entries: Array, origin: Variant = null) -> bool:
	var started:=Time.get_ticks_usec()
	if origin==null: origin=managed_origin if not managed_origin.is_empty() else Vector3i.ZERO
	if not managed_origin.is_empty() and (not origin is Array or origin!=managed_origin):
		rejected_groups+=1
		return false
	if not _preflight(entries):
		rejected_groups+=1
		return false
	var ok:=_publish_validated(entries,origin)
	last_publish_frame=Engine.get_physics_frames()
	last_publish_usec=Time.get_ticks_usec()-started
	peak_publish_usec=maxi(peak_publish_usec,last_publish_usec)
	if ok:
		publish_groups+=1
		published_sections+=entries.size()
	else: rejected_groups+=1
	return ok

# Reject a stale/duplicate member before allocating ANY mesh or collider.
func _preflight(entries: Array) -> bool:
	if entries.is_empty(): return false
	var seen: Dictionary={}
	for entry: Dictionary in entries:
		if not entry.has("data") or not entry.has("revision"): return false
		var data: Dictionary=entry.data
		if not data.has("section") or not data.has("quads"): return false
		var coords: Array=data.section
		if coords.size()!=3: return false
		var key:=STORE.section_key(int(coords[0]),int(coords[1]),int(coords[2]))
		if seen.has(key) or int(revisions.get(key,-1))!=int(entry.revision): return false
		seen[key]=true
	return true

## Prepare off-tree replacements for an external terrain-owner handoff.
## Caller must explicitly commit or discard; no physics or scene ownership
## changes while preparation is in progress.
func prepare_owner_handoff(entries: Array, origin: Variant = null) -> Dictionary:
	if origin == null: origin = managed_origin if not managed_origin.is_empty() else Vector3i.ZERO
	if not managed_origin.is_empty() and (not origin is Array or origin != managed_origin): return {}
	if not _preflight(entries): return {}
	var prepared := {}
	for entry: Dictionary in entries:
		var replacement := _prepare(entry.data,int(entry.revision),origin)
		if replacement.is_empty() or prepared.has(replacement.key):
			if not replacement.is_empty(): replacement.node.free()
			discard_owner_handoff(prepared)
			return {}
		prepared[replacement.key] = replacement
	return prepared

func discard_owner_handoff(prepared: Dictionary) -> void:
	for item: Dictionary in prepared.values():
		if is_instance_valid(item.get("node")) and not item.node.is_inside_tree(): item.node.free()
	prepared.clear()

## All safety/occupancy/topology checks must be repeated by guard immediately
## before this call. Old nodes and replacements exchange ownership without an
## await; this function does not infer actor safety or discover legacy nodes.
func commit_owner_handoff(prepared: Dictionary, retire_nodes: Array, guard: Callable) -> bool:
	if prepared.is_empty() or not guard.is_valid() or not guard.call(): return false
	var seen := {}
	for key in prepared:
		var item: Dictionary = prepared[key]
		if int(revisions.get(key,-1)) != int(item.get("revision",-2)) or not is_instance_valid(item.get("node")) or item.node.is_inside_tree() or residents.has(key): return false
	for node in retire_nodes:
		if not is_instance_valid(node) or node.get_parent() == null or node.is_queued_for_deletion() or seen.has(node): return false
		seen[node] = true
	if screen_hidden > 0: _restore_screen_occlusion()
	for node in retire_nodes:
		node.get_parent().remove_child(node)
		node.queue_free()
	for key in prepared:
		var replacement: Node3D = prepared[key].node
		add_child(replacement)
		residents[key] = replacement
		if cutaway_culling: _apply_view(replacement)
	prepared.clear()
	return true

func _publish_validated(entries: Array,origin: Variant) -> bool:
	var prepared: Dictionary = {}
	for entry in entries:
		var data: Dictionary = entry.data
		var revision := int(entry.revision)
		var replacement := _prepare(data,revision,origin)
		if replacement.is_empty() or prepared.has(replacement.key):
			if not replacement.is_empty(): replacement.node.free()
			for old in prepared.values(): old.node.free()
			return false
		prepared[replacement.key] = replacement
	for key: String in prepared:
		if int(revisions.get(key,-1)) != int(prepared[key].revision):
			for old in prepared.values(): old.node.free()
			return false
	if screen_hidden>0: _restore_screen_occlusion()
	# No awaits or physics steps occur between these swaps.
	for key: String in prepared:
		var replacement: Node3D = prepared[key].node
		var old: Node3D = residents.get(key)
		add_child(replacement)
		residents[key] = replacement
		if cutaway_culling: _apply_view(replacement)
		if is_instance_valid(old):
			remove_child(old)
			old.queue_free()
	return true

## Off-tree resources only. The caller must not use this as a live
## garden commit: authoritative shape state and checkpoint are not wired.
## Existing publish_batch / owner handoff APIs are intentionally unchanged.
func prepare_garden_replacements(batch:Dictionary)->Dictionary:
	var entries:Variant=batch.get("prepared")
	if not entries is Dictionary or entries.is_empty() or entries.size()>4 or batch.get("origin",[])!=managed_origin: return {}
	var prepared:Dictionary={}
	var origin:Variant=managed_origin if not managed_origin.is_empty() else Vector3i.ZERO
	for key:Variant in entries:
		var data:Variant=entries[key]
		if not key is String or not data is Dictionary or not data.get("section") is Array or data.section.size()!=3 or not data.get("revision") is int:
			discard_owner_handoff(prepared)
			return {}
		var revision:int=data.revision
		var section:Array=data.section
		var valid:=true
		for value:Variant in section:
			if not value is int or absi(value)>(LOGICAL.LIMIT>>4): valid=false
		if not valid or key!=STORE.section_key(section[0],section[1],section[2]) or int(revisions.get(key,-1))!=revision:
			discard_owner_handoff(prepared)
			return {}
		var replacement:Dictionary={}
		if data.get("mode","")=="greedy" and data.get("greedy_data") is Dictionary and data.greedy_data.get("section",[])==section and data.greedy_data.has("quads"):
			replacement=_prepare(data.greedy_data,revision,origin)
		elif data.get("mode","")=="mixed":
			replacement=_prepare_mixed_garden(data,revision,origin,key)
		if replacement.is_empty():
			discard_owner_handoff(prepared)
			return {}
		prepared[key]=replacement
	return prepared

func _prepare_mixed_garden(data:Dictionary,revision:int,origin:Variant,key:String)->Dictionary:
	var section:Array=data.section
	var local:Vector3
	if origin is Array:
		local=LOGICAL.local_position([section[0]*16,section[1]*16,section[2]*16],origin)
	else:
		local=Vector3(section[0]*16-origin.x,section[1]*16-origin.y,section[2]*16-origin.z)
	if not local.is_finite(): return {}
	var resources:=preload("res://scripts/world/gardening_section_resources.gd").build(data,material,architecture)
	if resources.is_empty(): return {}
	var node:=Node3D.new()
	node.name="Section_%s"%key.replace(":","_")
	node.position=local
	node.set_meta("mixed_shape_candidate",true)
	if resources.mesh!=null:
		var visual:=MeshInstance3D.new()
		visual.name="PhysicalVisual"
		visual.mesh=resources.mesh
		# Preserve per-surface material, do not apply a full-cube override.
		node.add_child(visual)
		var body:=StaticBody3D.new()
		body.set_meta("physical_voxel_section",true)
		body.set_meta("voxel_tools_collision",false)
		body.collision_layer=1
		body.collision_mask=0
		var collider:=CollisionShape3D.new()
		collider.shape=resources.collision
		body.add_child(collider)
		node.add_child(body)
	return {"key":key,"revision":revision,"node":node}

func _prepare(data: Dictionary, revision: int, origin: Variant) -> Dictionary:
	if not data.has("section") or not data.has("quads"): return {}
	var section: Array = data.section
	if section.size() != 3: return {}
	var key := STORE.section_key(int(section[0]),int(section[1]),int(section[2]))
	if int(revisions.get(key,-1)) != revision: return {}
	var local:Vector3
	if origin is Array:
		for value in section:
			if not value is int or absi(value)>(LOGICAL.LIMIT>>4): return {}
		local=LOGICAL.local_position([int(section[0])*STORE.SIZE,int(section[1])*STORE.SIZE,int(section[2])*STORE.SIZE],origin)
		if not local.is_finite(): return {}
	elif origin is Vector3i:
		local=Vector3(int(section[0])*STORE.SIZE-origin.x,int(section[1])*STORE.SIZE-origin.y,int(section[2])*STORE.SIZE-origin.z)
	else: return {}

	var mesh: ArrayMesh
	var shape: ConcavePolygonShape3D
	if compress_visuals and not data.quads.is_empty():
		var arrays:=mesher.section_arrays(data,architecture)
		if not arrays.is_empty():
			shape=COMPRESSION.exact_collision(arrays)
			if shape!=null: mesh=COMPRESSION.compress_arrays(arrays)
	# Fail open to the original exact geometry if compression is unsupported.
	if mesh==null:
		mesh=mesher.publish_mesh(data,architecture)
		shape=mesher.publish_collision(mesh) if mesh!=null else null
	var island_visual: ArrayMesh
	if data.has("island_top_tiles") and mesh != null:
		island_visual=preload("res://scripts/world/island_atlas_mesh.gd").build(data)
		if island_visual == null: return {}
	# Exactly one physical collider is published. A native mismatch or
	# absent extension leaves the original collision geometry authoritative.
	var native_used:bool=false
	if native_collision!=null and mesh!=null and data.has("native_collision_snapshot"):
		var native_shape:ConcavePolygonShape3D=native_collision.build_collision(data.native_collision_snapshot,data.quads)
		if native_shape!=null:
			shape=native_shape
			native_used=true
	if not data.quads.is_empty() and mesh==null: return {}
	if mesh != null and shape == null: return {}
	var replacement := Node3D.new()
	replacement.name = "Section_%s" % key.replace(":","_")
	if data.has("visibility"): replacement.set_meta("physical_visibility",data.visibility)
	if data.has("city_view") and data.city_view.has("visibility"): replacement.set_meta("city_visibility",data.city_view.visibility)
	replacement.position = local
	if mesh != null:
		var visual := MeshInstance3D.new()
		visual.name="PhysicalVisual"
		# Shape came from unquantized CPU vertices (or the original fallback).
		visual.mesh = island_visual if island_visual != null else mesh
		visual.material_override = preload("res://scripts/voxel/greedy_mesher.gd").material() if island_visual != null else material
		replacement.add_child(visual)
		var body := StaticBody3D.new()
		body.set_meta("physical_voxel_section",true)
		body.set_meta("voxel_tools_collision",native_used)
		body.collision_layer = 1
		body.collision_mask = 0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		replacement.add_child(body)
	if data.has("city_view"):
		replacement.set_meta("has_city_view",true)
		if screen_occlusion: replacement.set_meta("screen_faces",SCREEN_CULL.faces_for(data.city_view.quads))
		var sliced_mesh: ArrayMesh
		if compress_visuals and not data.city_view.quads.is_empty():
			var arrays:=mesher.section_arrays(data.city_view,architecture)
			if not arrays.is_empty(): sliced_mesh=COMPRESSION.compress_arrays(arrays)
		if sliced_mesh==null: sliced_mesh=mesher.publish_mesh(data.city_view,architecture)
		if sliced_mesh!=null:
			if city_material==null:
				# No global-Y fragment clip on the capped city mesh.
				city_material=material.duplicate()
				if city_material is ShaderMaterial: city_material.set_shader_parameter("underground_cutaway",false)
			var sliced:=MeshInstance3D.new()
			sliced.name="CityVisual"
			sliced.mesh=sliced_mesh
			sliced.material_override=city_material
			sliced.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			replacement.add_child(sliced)
		_apply_view(replacement)
	return {"key":key,"revision":revision,"node":replacement}

## An occupied section is retained until its owner explicitly releases it.
func unload(key: String) -> bool:
	if retained.has(key): return false
	var old: Node3D = residents.get(key)
	if not is_instance_valid(old): return false
	if screen_hidden>0: _restore_screen_occlusion()
	residents.erase(key)
	remove_child(old)
	old.queue_free()
	return true

## Bounded on-demand accounting of both retained physical/capped visuals.
func compression_stats() -> Dictionary:
	var compressed:=0
	var surfaces:=0
	var bytes:=0
	for node: Node3D in residents.values():
		for child_name: String in ["PhysicalVisual","CityVisual"]:
			var visual:=node.get_node_or_null(child_name) as MeshInstance3D
			if visual==null or not visual.mesh is ArrayMesh: continue
			var mesh:=visual.mesh as ArrayMesh
			surfaces+=1
			if COMPRESSION.is_compressed(mesh): compressed+=1
			bytes+=COMPRESSION.payload_bytes(mesh)
	return {"compressed":compressed,"surfaces":surfaces,"payload_bytes":bytes}
