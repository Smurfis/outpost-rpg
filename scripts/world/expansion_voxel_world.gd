extends RefCounted
## Adapter from continuous macro geography to compact 3D sections. A section
## is generated once from the immutable seed; player edits are separate.
const CAMPS=preload("res://scripts/world/procedural_goblin_camp.gd")
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const ISLAND_SNAPSHOT = preload("res://scripts/world/island_section_snapshot.gd")
var terrain: DATA
var voxels := STORE.new()
var mesher := MESHER.new()
var island_source
## Negative preserves the isolated all-island fixture; a nonnegative value
## selects the aligned original archipelago footprint for mixed snapshots.
var island_region_half := -1

static func section_uses_island(sx: int, sz: int, half: int) -> bool:
	if half < 0: return true
	return sx * STORE.SIZE >= -half and (sx + 1) * STORE.SIZE <= half and sz * STORE.SIZE >= -half and (sz + 1) * STORE.SIZE <= half

## Explicit staging entry point. The island's current owner remains in charge
## until its textured renderer, collision and cave caches can swap together.
static func prepare_island_snapshot(source, sx: int, sy: int, sz: int) -> Dictionary:
	return ISLAND_SNAPSHOT.prepare(source, sx, sy, sz)

func _init(seed_value: int = 64012, terrain_profile: String = "") -> void:
	terrain = DATA.new(seed_value,terrain_profile)

func ensure_section(section: Vector3i) -> void:
	ensure_section_xyz(section.x, section.y, section.z)

func ensure_section_xyz(sx: int, sy: int, sz: int) -> void:
	if voxels.generated.has(STORE.section_key(sx, sy, sz)):
		return
	var snapshot := prepare_island_snapshot(island_source,sx,sy,sz) if island_source != null and section_uses_island(sx,sz,island_region_half) else prepare_snapshot(terrain,sx,sy,sz)
	publish_snapshot(sx, sy, sz, snapshot)

func publish_snapshot(sx: int, sy: int, sz: int, snapshot: Dictionary) -> void:
	var key:=STORE.section_key(sx,sy,sz)
	if snapshot.has("city_floors"): voxels.city_floors[key]=snapshot.city_floors
	if snapshot.has("uniform"):
		voxels.set_generated_uniform_xyz(sx, sy, sz, int(snapshot["uniform"]))
	else:
		voxels.set_generated_dense_xyz(sx, sy, sz, snapshot["data"])
	# Immutable visual-only metadata; lifetime follows the generated section.
	if snapshot.has("surface_levels") and voxels.generated.has(key):
		voxels.generated[key]["surface_levels"]=snapshot.surface_levels
	if snapshot.has("island_top_tiles") and voxels.generated.has(key):
		voxels.generated[key]["island_top_tiles"]=snapshot.island_top_tiles
		voxels.generated[key]["island_heights"]=snapshot.island_heights

static func prepare_snapshot(source: DATA, sx: int, sy: int, sz: int) -> Dictionary:
	var snapshot := _natural_snapshot(source,sx,sy,sz)
	if source.underground_site != null and DATA.UNDERGROUND.intersects(sx,sy,sz):
		if source.underground_site.build(source.geography.world_seed,func(x: int,z: int)->int: return int(source.column(x,z).height)):
			var levels: PackedInt32Array=snapshot.surface_levels
			snapshot=source.underground_site.apply(snapshot,sx,sy,sz)
			snapshot["surface_levels"]=levels
			var floors: PackedInt32Array=source.underground_site.presentation_floors(sx,sz)
			if not floors.is_empty(): snapshot["city_floors"]=floors
			return snapshot
	if source.camps_enabled:
		var camp:Dictionary=source.camp_at(sx*STORE.SIZE,sz*STORE.SIZE)
		if not camp.is_empty():
			snapshot=_apply_camp(snapshot,camp,sx,sy,sz)
	return snapshot

static func _apply_camp(snapshot:Dictionary,camp:Dictionary,sx:int,sy:int,sz:int)->Dictionary:
	var cell:Array=camp.cell
	var x0:int=sx*STORE.SIZE
	var y0:int=sy*STORE.SIZE
	var z0:int=sz*STORE.SIZE
	if cell[0]+CAMPS.RADIUS<x0 or cell[0]-CAMPS.RADIUS>=x0+STORE.SIZE or cell[2]+CAMPS.RADIUS<z0 or cell[2]-CAMPS.RADIUS>=z0+STORE.SIZE or cell[1]+1<y0 or cell[1]>=y0+STORE.SIZE: return snapshot
	var cells:PackedByteArray
	if snapshot.has("uniform"):
		cells.resize(STORE.VOLUME)
		cells.fill(int(snapshot.uniform))
	else: cells=snapshot.data
	for z in range(maxi(z0,cell[2]-CAMPS.RADIUS),mini(z0+STORE.SIZE,cell[2]+CAMPS.RADIUS+1)):
		for x in range(maxi(x0,cell[0]-CAMPS.RADIUS),mini(x0+STORE.SIZE,cell[0]+CAMPS.RADIUS+1)):
			for y in range(maxi(y0,cell[1]),mini(y0+STORE.SIZE,cell[1]+2)):
				var material:int=CAMPS.material_at(camp,x,y,z)
				if material!=STORE.AIR:
					var index:int=((y-y0)*STORE.SIZE+(z-z0))*STORE.SIZE+x-x0
					if cells[index]==STORE.AIR: cells[index]=material
	return {"data":cells,"surface_levels":snapshot.surface_levels}

static func _natural_snapshot(source: DATA, sx: int, sy: int, sz: int) -> Dictionary:
	var bottom := sy * STORE.SIZE
	var top := bottom + STORE.SIZE
	var columns: Array = source.section_columns(sx,sz)
	var levels: Dictionary={}
	var minimum := 9223372036854775807
	var maximum := -9223372036854775807
	for sample:Dictionary in columns:
		levels[(int(sample.height)-1)>>4]=true
		minimum = mini(minimum, int(sample["height"]))
		maximum = maxi(maximum, int(sample["height"]))
	var surface_levels:=PackedInt32Array(levels.keys())
	surface_levels.sort()
	if bottom >= maximum:
		return {"uniform": STORE.AIR,"surface_levels":surface_levels}
	if top <= minimum - (3 if source.has_v2_relief() else 2):
		return {"uniform": 3,"surface_levels":surface_levels} # Deep rock.
	var cells := PackedByteArray()
	cells.resize(STORE.VOLUME)
	for z in STORE.SIZE:
		for x in STORE.SIZE:
			var sample: Dictionary = columns[z * STORE.SIZE + x]
			var height: int = int(sample["height"])
			var surface_id := _surface_material(str(sample["biome"]))
			if source.is_outpost_profile():
				if sample.biome == "mountains": surface_id = 3
				elif sample.biome == "ocean": surface_id = 4 if height >= -5 else 3
				elif source.has_v2_relief() and sample.biome in ["forest","dense_forest"]: surface_id = 6
			for y in STORE.SIZE:
				var global_y := bottom + y
				if global_y < height:
					cells[(y * STORE.SIZE + z) * STORE.SIZE + x] = surface_id if global_y == height - 1 else 2 if global_y >= height - 3 else 3
	return {"data": cells,"surface_levels":surface_levels}

static func _surface_material(biome: String) -> int:
	if biome in ["desert", "coast"]:
		return 4
	if biome in ["snowy_highlands", "tundra"]:
		return 5
	return 1

func voxel_at(block: Vector3i) -> int:
	return voxel_at_xyz(block.x, block.y, block.z)

func voxel_at_xyz(x: int, y: int, z: int) -> int:
	ensure_section_xyz(x >> 4, y >> 4, z >> 4)
	return voxels.voxel_at_xyz(x, y, z)

func set_edit(block: Vector3i, material_id: int) -> bool:
	return set_edit_xyz(block.x, block.y, block.z, material_id)

func set_edit_xyz(x: int, y: int, z: int, material_id: int) -> bool:
	ensure_section_xyz(x >> 4, y >> 4, z >> 4)
	return voxels.set_edit_xyz(x, y, z, material_id)

func prepare_mesh_data(section: Vector3i) -> Dictionary:
	return prepare_mesh_data_xyz(section.x, section.y, section.z)

func prepare_mesh_data_xyz(sx: int, sy: int, sz: int) -> Dictionary:
	ensure_section_xyz(sx, sy, sz)
	# A one-section halo guarantees cross-section faces are culled even when
	# the neighbour has not yet been streamed visually.
	for direction in MESHER.NORMALS:
		ensure_section_xyz(sx + direction.x, sy + direction.y, sz + direction.z)
	return mesher.build_data_xyz(voxels, sx, sy, sz)
