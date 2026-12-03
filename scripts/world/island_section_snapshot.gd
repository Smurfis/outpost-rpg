extends RefCounted
## Convert original island occupancy into the existing section representation.
## The source owns cave layout and path/top-tile decisions. The returned atlas
## metadata is deliberately separate from editable material IDs.
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const ISLAND = preload("res://scripts/world/fractal_archipelago_data.gd")
const STONE := 3
const GRASS := 1
const SAND := 4
const NATURAL = preload("res://scripts/world/natural_cave_network.gd")

## Capture from the already validated live island after mine and natural-cave
## loading. Do not share its mutable cave objects with a worker thread.
static func capture_caves(source) -> Dictionary:
	return {"floors": source.caves.floors.duplicate(true), "ceilings": source.caves.natural.ceilings.duplicate(true) if source.caves.natural != null else {}}

static func apply_caves(source, snapshot: Dictionary) -> bool:
	if not snapshot.get("floors") is Dictionary or not snapshot.get("ceilings") is Dictionary: return false
	for key in snapshot.floors:
		if not key is Vector2i or not snapshot.floors[key] is int: return false
	for key in snapshot.ceilings:
		if not key is Vector2i or not snapshot.ceilings[key] is int or not snapshot.floors.has(key) or int(snapshot.ceilings[key]) <= int(snapshot.floors[key]): return false
	source.caves.floors = snapshot.floors.duplicate(true)
	if not snapshot.ceilings.is_empty():
		source.caves.natural = NATURAL.new()
		source.caves.natural.ceilings = snapshot.ceilings.duplicate(true)
	else:
		source.caves.natural = null
	return true

static func prepare(source, sx: int, sy: int, sz: int) -> Dictionary:
	var bottom := sy * STORE.SIZE
	var columns := PackedInt64Array()
	var tiles := PackedInt32Array()
	var heights := PackedInt32Array()
	var levels := {}
	columns.resize(STORE.SIZE * STORE.SIZE)
	tiles.resize(STORE.SIZE * STORE.SIZE)
	heights.resize(STORE.SIZE * STORE.SIZE)
	for z in STORE.SIZE:
		for x in STORE.SIZE:
			var wx := sx * STORE.SIZE + x
			var wz := sz * STORE.SIZE + z
			var i := z * STORE.SIZE + x
			columns[i] = source.solid_column(wx, wz)
			tiles[i] = source.top_tile(wx, wz)
			heights[i] = source.height_at(wx, wz)
			levels[(heights[i] - 1) >> 4] = true
	var cells := PackedByteArray()
	cells.resize(STORE.VOLUME)
	var first := -1
	var uniform := true
	for y in STORE.SIZE:
		var world_y := bottom + y
		for z in STORE.SIZE:
			for x in STORE.SIZE:
				var col := z * STORE.SIZE + x
				var bit := world_y - ISLAND.BEDROCK
				var material := STORE.AIR
				if bit >= 0 and bit < 63 and (columns[col] & (1 << bit)) != 0:
					material = STONE
					# The height was already sampled for this exact column above.
					if world_y == heights[col] - 1:
						if tiles[col] in [0, 1, 2]: material = GRASS
						elif tiles[col] in [16, 17, 18, 19]: material = SAND
				var index := (y * STORE.SIZE + z) * STORE.SIZE + x
				cells[index] = material
				if first < 0: first = material
				elif material != first: uniform = false
	var surface_levels := PackedInt32Array(levels.keys())
	surface_levels.sort()
	var result := {"surface_levels": surface_levels, "island_top_tiles": tiles, "island_heights": heights}
	if uniform: result["uniform"] = first
	else: result["data"] = cells
	return result
