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
const HAZE = preload("res://scripts/world/distant_terrain_haze.gdshader")
const CACHE_LIMIT := 32
const REGION = preload("res://scripts/world/distant_terrain_region.gd")
const SIDES := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]

var _radius := RADIUS
var _planned_radius := -1
var _region_enabled := false
var _regions: Dictionary = {}
var _region_sources: Dictionary = {}
var _region_dirty: Dictionary = {}
var _region_builds := 0
var _region_peak_usec := 0
var _source: DATA
var _vegetation := false
var _skirts := false
var _cache: Dictionary = {}
var _cache_hits := 0
var _hidden: Dictionary = {}
var _masks: Dictionary = {}
var _variants: Dictionary = {}
var _tree_counts: Dictionary = {}
var _builds := 0
var _peak_build_usec := 0
var _total_build_usec := 0
var _material: Material
var _wanted: Dictionary = {}
var _nodes: Dictionary = {}
var _steps: Dictionary = {}
var _pending: Array[Vector2i] = []
var _excluded: Dictionary = {}
var _center := Vector2i(99999, 99999)

func configure(seed_value: int, terrain_profile: String = DATA.OUTPOST_PROFILE, vegetation: bool = false, skirts: bool = false, region_batching: bool = false) -> bool:
	clear()
	_source = null
	_vegetation = false
	_skirts = skirts
	_radius = RADIUS
	_region_enabled = region_batching
	_region_builds = 0
	_region_peak_usec = 0
	_cache.clear()
	_cache_hits = 0
	_builds = 0
	_peak_build_usec = 0
	_total_build_usec = 0
	if terrain_profile not in [DATA.OUTPOST_PROFILE, DATA.OUTPOST_PROFILE_V1, DATA.UNDERGROUND_PROFILE]:
		return false
	_source = DATA.new(seed_value, terrain_profile)
	_vegetation = vegetation and _source.has_v2_relief()
	_material = _standard_material()
	return true

static func _standard_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return material

## Optional proxy-only atmosphere. Keep disabled unless calibrated against
## the actual scene environment. Reusing geometry does not require rebaking.
func set_haze(enabled: bool,color: Color = Color("#91a6b3"),start: float = 35.0,end: float = 110.0,strength: float = 0.65) -> bool:
	if enabled and (not is_finite(start) or not is_finite(end) or not is_finite(strength) or start<0.0 or end<=start): return false
	if enabled:
		var material := ShaderMaterial.new()
		material.shader = HAZE
		material.set_shader_parameter("haze_color",color)
		material.set_shader_parameter("haze_start",start)
		material.set_shader_parameter("haze_end",end)
		material.set_shader_parameter("haze_strength",clampf(strength,0.0,1.0))
		_material = material
	else:
		_material = _standard_material()
	for node: MeshInstance3D in _nodes.values(): node.material_override = _material
	for entry: Dictionary in _regions.values(): entry.node.material_override = _material
	return true

static func _in_mainland(cell: Vector2i) -> bool:
	var x := cell.x * TILE
	var z := cell.y * TILE
	if x < -HALF or z < -HALF or x + TILE > HALF or z + TILE > HALF:
		return false
	# HOME_HALF and HALF are exact multiples of TILE.
	return x < -DATA.HOME_HALF or x >= DATA.HOME_HALF or z < -DATA.HOME_HALF or z >= DATA.HOME_HALF

static func plan(center: Vector2i, excluded: Dictionary, radius: int=RADIUS) -> Dictionary:
	var result := {}
	radius=clampi(radius,3,RADIUS)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var distance := maxi(absi(dx), absi(dz))
			if distance <= NEAR:
				continue
			var cell := center + Vector2i(dx, dz)
			if not _in_mainland(cell) or excluded.has(cell):
				continue
			result[cell] = BUILDER.FINE if distance <= mini(FINE_RADIUS,radius-1) else BUILDER.COARSE
	return result

func _remove(cell: Vector2i) -> void:
	if _region_enabled and _nodes.has(cell):
		_invalidate_region(REGION.region_of(cell))
		_region_sources.erase(cell)
	if _nodes.has(cell):
		var node: MeshInstance3D = _nodes[cell]
		# Detach immediately, even if queued deletion waits for frame end.
		remove_child(node)
		node.queue_free()
		_nodes.erase(cell)
		if _region_enabled:
			var region:=REGION.region_of(cell)
			var remaining:=false
			for z in 2:
				for x in 2:
					if _nodes.has(region*2+Vector2i(x,z)): remaining=true
			if not remaining: _region_dirty.erase(region)
	_steps.erase(cell)
	_tree_counts.erase(cell)
	_variants.erase(cell)

## Synchronous ownership transfer before a physical request is admitted.
## Does not build a tile or advance the explicit tick.
func retire_column(cell: Vector2i) -> void:
	_remove(cell)
	_wanted.erase(cell)
	_pending.erase(cell)
	# Force next tick to replan even if the requested exclusion set is unchanged.
	_center = Vector2i(99999,99999)

func clear() -> void:
	for cell: Vector2i in _nodes.keys():
		_remove(cell)
	_region_dirty.clear()
	_region_sources.clear()
	_wanted.clear()
	_pending.clear()
	_excluded.clear()
	_hidden.clear()
	_masks.clear()
	_cache.clear()
	_center = Vector2i(99999, 99999)
	_planned_radius=-1

func set_visual_radius(radius: int) -> void:
	_radius=clampi(radius,3,RADIUS)

func visual_radius() -> int:
	return _radius

# Canonical, bounded per-column suppression; ignore unrelated IDs.
static func _hidden_for(cell: Vector2i, supplied: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	if not supplied.has(cell): return result
	var ids: Variant = supplied[cell]
	if not (ids is Array or ids is PackedStringArray): return result
	for z in range(2,TILE,4):
		for x in range(2,TILE,4):
			var id := "natural:%d:%d" % [cell.x*TILE+x,cell.y*TILE+z]
			if ids.has(id): result.append(id)
	return result

func _variant(cell: Vector2i) -> String:
	var ids: PackedStringArray = _hidden.get(cell,PackedStringArray())
	return "%d:%s" % [int(_masks.get(cell,0)),",".join(ids)]

func _cache_key(cell: Vector2i,step: int) -> String:
	return "%d:%d:%d:%s" % [cell.x,cell.y,step,_variant(cell)]

func _cache_store(key: String,entry: Dictionary) -> void:
	_cache.erase(key)
	_cache[key] = entry
	while _cache.size()>CACHE_LIMIT: _cache.erase(_cache.keys()[0])

func _replan(center: Vector2i, excluded: Dictionary) -> void:
	_center = center
	_excluded = excluded
	_planned_radius=_radius
	_wanted = plan(center, excluded,_radius)
	for cell: Vector2i in _nodes.keys():
		if not _wanted.has(cell) or _variants.get(cell,"") != _variant(cell):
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
func tick(focus: Vector3, physical_columns: Array[Vector2i], active: bool = true, build_tile: bool = true, hidden_trees: Dictionary = {}, natural_ready: Array[Vector2i] = []) -> void:
	if not active or _source == null or not focus.is_finite() or focus.x < -HALF or focus.x >= HALF or focus.z < -HALF or focus.z >= HALF:
		clear()
		return
	var center := Vector2i(floori(focus.x) >> 4, floori(focus.z) >> 4)
	var excluded := {}
	for cell in physical_columns:
		if maxi(absi(cell.x - center.x), absi(cell.y - center.y)) <= RADIUS:
			excluded[cell] = true
	var hidden := {}
	var masks := {}
	# Ready columns are a subset of excluded columns, supplied by caller
	# only for confirmed natural unedited physical surface neighbours.
	var ready := {}
	if _skirts:
		for cell: Vector2i in natural_ready:
			if excluded.has(cell): ready[cell]=true
	if _vegetation or _skirts:
		for cell: Vector2i in plan(center,excluded,_radius):
			if _vegetation:
				var ids := _hidden_for(cell,hidden_trees)
				if not ids.is_empty(): hidden[cell]=ids
			if _skirts:
				var mask := 0
				for side in range(SIDES.size()):
					if ready.has(cell+SIDES[side]): mask |= 1 << side
				if mask!=0: masks[cell]=mask
	if _planned_radius!=_radius or center != _center or excluded != _excluded or hidden != _hidden or masks != _masks:
		_hidden = hidden
		_masks = masks
		_replan(center, excluded)
	if not build_tile: return
	if _pending.is_empty():
		if _region_enabled: _build_one_region()
		return
	var cell: Vector2i = _pending.pop_front()
	var step: int = _wanted[cell]
	var started := Time.get_ticks_usec()
	var key := _cache_key(cell,step)
	var mesh: ArrayMesh
	var region_arrays: Array=[]
	var trees := 0
	var hit := _cache.has(key)
	if hit:
		var entry: Dictionary = _cache[key]
		mesh = entry.mesh
		if _region_enabled: region_arrays=entry.get("arrays",[])
		trees = int(entry.trees)
		_cache_store(key,entry)
		_cache_hits += 1
	else:
		var arrays := BUILDER.build(_source, cell, step)
		if arrays.is_empty(): return
		var ids: PackedStringArray = _hidden.get(cell,PackedStringArray())
		trees = TREES.append_trees(_source,cell,arrays,ids) if _vegetation else 0
		BUILDER.append_skirts(_source,cell,arrays,int(_masks.get(cell,0)))
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		if _region_enabled: region_arrays=arrays
		_cache_store(key,{"mesh":mesh,"trees":trees,"arrays":region_arrays})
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
	if _region_enabled:
		_region_sources[cell]=region_arrays
		_invalidate_region(REGION.region_of(cell))
	_steps[cell] = step
	_tree_counts[cell] = trees
	_variants[cell] = _variant(cell)
	if hit: return
	var elapsed := Time.get_ticks_usec()-started
	_builds += 1
	_total_build_usec += elapsed
	_peak_build_usec = maxi(_peak_build_usec,elapsed)

## Cumulative timings since configure; CPU wall-clock, not GPU/frame time.
func stats() -> Dictionary:
	var batched_tiles := 0
	for entry: Dictionary in _regions.values(): batched_tiles+=entry.cells.size()
	var tree_count := 0
	for count: int in _tree_counts.values(): tree_count += count
	return {"visual_radius":_radius,"visible_tiles":_nodes.size(),"region_enabled":_region_enabled,"region_batches":_regions.size(),"region_batched_tiles":batched_tiles,"render_instances":_nodes.size()-batched_tiles+_regions.size(),"region_pending":_region_dirty.size(),"region_builds":_region_builds,"region_peak_usec":_region_peak_usec,"pending_tiles":_pending.size(),"visible_trees":tree_count,"builds":_builds,"peak_build_usec":_peak_build_usec,"mean_build_usec":float(_total_build_usec)/maxi(1,_builds),"vegetation_enabled":_vegetation,"skirts_enabled":_skirts,"cache_entries":_cache.size(),"cache_hits":_cache_hits}

func visible_cells() -> Dictionary:
	return _steps.duplicate()

func pending_count() -> int:
	return _pending.size()

func wanted_count() -> int:
	return _wanted.size()

# Any tile retirement/replacement synchronously detaches its old region and
# restores all remaining tiles BEFORE the caller transfers physical ownership.
func _invalidate_region(region: Vector2i) -> void:
	if _regions.has(region):
		var entry: Dictionary=_regions[region]
		for cell: Vector2i in entry.cells:
			if _nodes.has(cell): _nodes[cell].visible=true
		var node: MeshInstance3D=entry.node
		remove_child(node)
		node.queue_free()
		_regions.erase(region)
	_region_dirty[region]=true

# Only run when all individual tile work is settled and the owner permits
# a build. One region per tick; unsupported/missing data stays visible.
func _build_one_region() -> void:
	if _region_dirty.is_empty(): return
	var region: Vector2i=_region_dirty.keys()[0]
	_region_dirty.erase(region)
	var sources: Dictionary={}
	for z in 2:
		for x in 2:
			var cell:=region*2+Vector2i(x,z)
			if _nodes.has(cell) and _region_sources.has(cell): sources[cell]=_region_sources[cell]
	if sources.size()<2: return
	var started:=Time.get_ticks_usec()
	var arrays:=REGION.combine(region,sources)
	if arrays.is_empty(): return
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new()
	node.name="LODRegion_%d_%d" % [region.x,region.y]
	node.position=Vector3(region.x*2*TILE,0,region.y*2*TILE)
	node.mesh=mesh
	node.material_override=_material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var cells:=sources.keys()
	for cell: Vector2i in cells: _nodes[cell].visible=false
	_regions[region]={"node":node,"cells":cells}
	_region_builds+=1
	_region_peak_usec=maxi(_region_peak_usec,Time.get_ticks_usec()-started)
