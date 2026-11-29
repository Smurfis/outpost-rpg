extends Node3D
## Isolated physical destruction fixture using Outpost's existing section store
## and mesher. No stream, journal, game/player edits or release integration.
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const IMPACT = preload("res://scripts/world/goblin_temporary_terrain_impact.gd")
const MATERIAL = preload("res://scripts/world/voxel_block_material.gd")
const SECTIONS: Array[Vector3i] = [Vector3i(0,-1,0),Vector3i(1,-1,0)]
var base := STORE.new()
var effective := STORE.new()
var mesher := MESHER.new()
var service := IMPACT.new()
var residents := {}
var protected := {Vector3i(16,-1,8):true}
var occupied: Callable
var initialized := false
var material := MATERIAL.create()

func setup(occupancy_guard: Callable) -> bool:
	if initialized or not occupancy_guard.is_valid(): return false
	occupied = occupancy_guard
	for section in SECTIONS:
		var dense := PackedByteArray()
		dense.resize(STORE.VOLUME)
		for z in 16:
			for x in 16:
				dense[STORE.local_index(Vector3i(x,14,z))] = 4
				dense[STORE.local_index(Vector3i(x,15,z))] = 1
		if not base.set_generated_dense(section,dense): return false
	effective.generated = base.generated.duplicate(true)
	if not _replace(effective,SECTIONS): return false
	initialized = service.configure(_read_surface,_publish)
	return initialized

func _read_surface(x: int,z: int) -> Dictionary:
	var p := Vector3i(x,-1,z)
	return {"position":p,"material":base.voxel_at(p),"revision":1,"eligible":x>0 and x<31 and z>0 and z<15 and not protected.has(p) and base.voxel_at(p)!=STORE.AIR}

func impact(id: String,at: Vector3,radius: float,depth: int,recovery: float) -> bool:
	return initialized and service.impact(id,at,radius,depth,recovery)

func _physics_process(delta: float) -> void:
	if initialized: service.tick(delta)

func _publish(rows: Array) -> bool:
	var candidate := STORE.new()
	candidate.generated = base.generated.duplicate(true)
	candidate.edits = effective.edits.duplicate(true)
	var dirty: Array[Vector3i] = []
	for row in rows:
		var p: Vector3i = row.position
		if row.revision!=1 or protected.has(p) or base.voxel_at(p)!=row.material: return false
		if not row.remove and bool(occupied.call(p)): return false
		if not candidate.set_edit(p,STORE.AIR if row.remove else row.material): return false
		# Include adjacent sections for seam faces. Fixed two-section fixture.
		for section in SECTIONS:
			if not dirty.has(section): dirty.append(section)
	if not _replace(candidate,dirty): return false
	effective = candidate
	return true

func _replace(candidate, sections: Array[Vector3i]) -> bool:
	var staged := {}
	for section in sections:
		var data := mesher.build_data(candidate,section)
		var mesh := mesher.publish_mesh(data,"goblin")
		if mesh == null: return false
		var collider := mesher.publish_collision(mesh)
		if collider == null: return false
		staged[section] = {"mesh":mesh,"shape":collider}
	# Everything is prepared before swapping existing mesh and shape resources.
	# Physics server observes replacement on its next synchronization boundary.
	for section in staged:
		if not residents.has(section):
			var visual := MeshInstance3D.new()
			visual.position = Vector3(section*16)
			visual.material_override = material
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var shape := CollisionShape3D.new()
			body.add_child(shape)
			visual.add_child(body)
			visual.mesh = staged[section].mesh
			shape.shape = staged[section].shape
			add_child(visual)
			residents[section] = {"visual":visual,"shape":shape}
		else:
			residents[section].visual.mesh = staged[section].mesh
			residents[section].shape.shape = staged[section].shape
	return true

func foot_height(x: int,z: int) -> int:
	# Navigation/picking callers read the same effective occupancy as meshing.
	if effective.voxel_at(Vector3i(x,-1,z))!=STORE.AIR: return 0
	if effective.voxel_at(Vector3i(x,-2,z))!=STORE.AIR: return -1
	return -99
