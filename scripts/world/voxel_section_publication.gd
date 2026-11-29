extends Node3D
## Main-thread publication boundary for section visuals and physical collision.
## Callers retain the old revision until the full replacement is prepared.
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var mesher := MESHER.new()
var revisions: Dictionary = {}
var residents: Dictionary = {}
var retained: Dictionary = {}
var material: Material
var architecture := ""
var city_view_active:=false
var city_material: Material

func set_city_view(enabled: bool) -> void:
	if city_view_active==enabled: return
	city_view_active=enabled
	for node: Node3D in residents.values(): _apply_view(node)

func _apply_view(node: Node3D) -> void:
	if not node.has_meta("has_city_view"): return
	var ordinary:=node.get_node_or_null("PhysicalVisual") as MeshInstance3D
	var sliced:=node.get_node_or_null("CityVisual") as MeshInstance3D
	if ordinary!=null: ordinary.visible=not city_view_active
	if sliced!=null: sliced.visible=city_view_active

func set_revision(key: String, revision: int) -> void:
	revisions[key] = revision

func set_retained(keys: Array[String]) -> void:
	retained.clear()
	for key in keys: retained[key] = true

## Build mesh and shape before touching the tree; reject stale prepared results.
## Call from a main-thread physics synchronization point, never from workers.
func publish(data: Dictionary, revision: int, origin: Vector3i = Vector3i.ZERO) -> bool:
	return publish_batch([{"data":data,"revision":revision}],origin)

## Validate and allocate every replacement before changing any resident.
## An invalid or stale member leaves the entire previous group untouched.
func publish_batch(entries: Array, origin: Vector3i = Vector3i.ZERO) -> bool:
	if entries.is_empty(): return false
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
	# No awaits or physics steps occur between these swaps.
	for key: String in prepared:
		var replacement: Node3D = prepared[key].node
		var old: Node3D = residents.get(key)
		add_child(replacement)
		residents[key] = replacement
		if is_instance_valid(old):
			remove_child(old)
			old.queue_free()
	return true

func _prepare(data: Dictionary, revision: int, origin: Vector3i) -> Dictionary:
	if not data.has("section") or not data.has("quads"): return {}
	var section: Array = data.section
	if section.size() != 3: return {}
	var key := STORE.section_key(int(section[0]),int(section[1]),int(section[2]))
	if int(revisions.get(key,-1)) != revision: return {}
	var mesh: ArrayMesh = mesher.publish_mesh(data,architecture)
	if not data.quads.is_empty() and mesh == null: return {}
	var shape: ConcavePolygonShape3D = mesher.publish_collision(mesh) if mesh != null else null
	if mesh != null and shape == null: return {}
	var replacement := Node3D.new()
	replacement.name = "Section_%s" % key.replace(":","_")
	replacement.position = Vector3(int(section[0])*STORE.SIZE-origin.x,int(section[1])*STORE.SIZE-origin.y,int(section[2])*STORE.SIZE-origin.z)
	if mesh != null:
		var visual := MeshInstance3D.new()
		visual.name="PhysicalVisual"
		visual.mesh = mesh
		visual.material_override = material
		replacement.add_child(visual)
		var body := StaticBody3D.new()
		body.set_meta("physical_voxel_section",true)
		body.collision_layer = 1
		body.collision_mask = 0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		replacement.add_child(body)
	if data.has("city_view"):
		replacement.set_meta("has_city_view",true)
		var sliced_mesh: ArrayMesh=mesher.publish_mesh(data.city_view,architecture)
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
	residents.erase(key)
	remove_child(old)
	old.queue_free()
	return true
