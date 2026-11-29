extends Node3D
## Integration-owned, explicit tick; deliberately has no automatic processing.
## Attach under an identity-transform world node, never under a moving actor.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const BUILDER = preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const TREES = preload("res://scripts/world/distant_terrain_lod_trees.gd")
const HALF := 1024
const NEAR := 1
const RADIUS := 5
const FINE_RADIUS := 3
const MAX_TILES := 112 # (2*5+1)^2 - (2*1+1)^2
const TILE := BUILDER.TILE

var _source: DATA
var _vegetation := false
var _tree_counts: Dictionary = {}
var _builds := 0
var _peak_build_usec := 0
var _total_build_usec := 0
var _material: StandardMaterial3D
var _wanted: Dictionary = {}
var _nodes: Dictionary = {}
var _steps: Dictionary = {}
var _pending: Array[Vector2i] = []
var _excluded: Dictionary = {}
var _center := Vector2i(99999, 99999)

func configure(seed_value: int, terrain_profile: String = DATA.OUTPOST_PROFILE, vegetation: bool = false) -> bool:
	clear()
	_source = null
	_vegetation = false
	_builds = 0
	_peak_build_usec = 0
	_total_build_usec = 0
	if terrain_profile not in [DATA.OUTPOST_PROFILE, DATA.OUTPOST_PROFILE_V1]:
		return false
	_source = DATA.new(seed_value, terrain_profile)
	_vegetation = vegetation and terrain_profile == DATA.OUTPOST_PROFILE
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 1.0
	return true

static func _in_mainland(cell: Vector2i) -> bool:
	var x := cell.x * TILE
	var z := cell.y * TILE
	if x < -HALF or z < -HALF or x + TILE > HALF or z + TILE > HALF:
		return false
	# HOME_HALF and HALF are exact multiples of TILE.
	return x < -DATA.HOME_HALF or x >= DATA.HOME_HALF or z < -DATA.HOME_HALF or z >= DATA.HOME_HALF

static func plan(center: Vector2i, excluded: Dictionary) -> Dictionary:
	var result := {}
	for dz in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			var distance := maxi(absi(dx), absi(dz))
			if distance <= NEAR:
				continue
			var cell := center + Vector2i(dx, dz)
			if not _in_mainland(cell) or excluded.has(cell):
				continue
			result[cell] = BUILDER.FINE if distance <= FINE_RADIUS else BUILDER.COARSE
	return result

func _remove(cell: Vector2i) -> void:
	if _nodes.has(cell):
		var node: MeshInstance3D = _nodes[cell]
		# Detach immediately, even if queued deletion waits for frame end.
		remove_child(node)
		node.queue_free()
		_nodes.erase(cell)
	_steps.erase(cell)
	_tree_counts.erase(cell)

func clear() -> void:
	for cell: Vector2i in _nodes.keys():
		_remove(cell)
	_wanted.clear()
	_pending.clear()
	_excluded.clear()
	_center = Vector2i(99999, 99999)

func _replan(center: Vector2i, excluded: Dictionary) -> void:
	_center = center
	_excluded = excluded
	_wanted = plan(center, excluded)
	for cell: Vector2i in _nodes.keys():
		if not _wanted.has(cell):
			_remove(cell)
	_pending.clear()
	for cell: Vector2i in _wanted:
		if not _nodes.has(cell) or _steps[cell] != _wanted[cell]:
			_pending.append(cell)
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := (a - center).length_squared()
		var db := (b - center).length_squared()
		if da != db:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x
	)

## Call once per integration physics tick, AFTER finalizing the physical
## ownership set. Supply every requested/published/retained/edited or site
## column that must not contain a base-terrain proxy. X/Z section coordinates,
## not world positions. No dependency on the shared streamer implementation.
## A single tile may be built/replaced per call; no background jobs survive
## a teleport, reseed or inactive overworld. Set build_tile=false during
## expensive physical publication: exclusions still take effect immediately.
func tick(focus: Vector3, physical_columns: Array[Vector2i], active: bool = true, build_tile: bool = true) -> void:
	if not active or _source == null or not focus.is_finite() or focus.x < -HALF or focus.x >= HALF or focus.z < -HALF or focus.z >= HALF:
		clear()
		return
	var center := Vector2i(floori(focus.x) >> 4, floori(focus.z) >> 4)
	var excluded := {}
	for cell in physical_columns:
		if maxi(absi(cell.x - center.x), absi(cell.y - center.y)) <= RADIUS:
			excluded[cell] = true
	if center != _center or excluded != _excluded:
		_replan(center, excluded)
	if not build_tile or _pending.is_empty():
		return
	var cell: Vector2i = _pending.pop_front()
	var step: int = _wanted[cell]
	var started := Time.get_ticks_usec()
	var arrays := BUILDER.build(_source, cell, step)
	if arrays.is_empty():
		return
	var trees := TREES.append_trees(_source, cell, arrays) if _vegetation else 0
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = "LOD_%d_%d" % [cell.x, cell.y]
	node.position = Vector3(cell.x * TILE, 0, cell.y * TILE)
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# MeshInstance3D only: no StaticBody, collision layer, pickable Area,
	# map publication, resource spawning, or occupancy modifications.
	_remove(cell)
	add_child(node)
	_nodes[cell] = node
	_steps[cell] = step
	_tree_counts[cell] = trees
	var elapsed := Time.get_ticks_usec()-started
	_builds += 1
	_total_build_usec += elapsed
	_peak_build_usec = maxi(_peak_build_usec,elapsed)

## Cumulative timings since configure; CPU wall-clock, not GPU/frame time.
func stats() -> Dictionary:
	var tree_count := 0
	for count: int in _tree_counts.values(): tree_count += count
	return {"visible_tiles":_nodes.size(),"pending_tiles":_pending.size(),"visible_trees":tree_count,"builds":_builds,"peak_build_usec":_peak_build_usec,"mean_build_usec":float(_total_build_usec)/maxi(1,_builds),"vegetation_enabled":_vegetation}

func visible_cells() -> Dictionary:
	return _steps.duplicate()

func pending_count() -> int:
	return _pending.size()

func wanted_count() -> int:
	return _wanted.size()
