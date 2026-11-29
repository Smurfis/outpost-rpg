extends RefCounted
## Visual-only heightfield proxy. No occupancy, physics or scene mutations.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const TILE := 16
const FINE := 4
const COARSE := 8
const SEA := -2.82

static func _sample(source: DATA, origin: Vector2i, at: Vector2i, cache: Dictionary) -> Dictionary:
	if cache.has(at):
		return cache[at]
	var column := source.column(origin.x + at.x, origin.y + at.y)
	var h := float(column.height)
	var color := source.color_at(column)
	# Approximate the distant water surface, not a second physical ocean.
	if h < SEA:
		h = SEA
		color = Color("#526b73")
	var value := {"position": Vector3(at.x, h, at.y), "color": color}
	cache[at] = value
	return value

static func build(source: DATA, cell: Vector2i, step: int) -> Array:
	if source == null or step not in [FINE, COARSE]:
		return []
	var origin := cell * TILE
	var cache := {}
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for z in range(0, TILE, step):
		for x in range(0, TILE, step):
			@warning_ignore("integer_division")
			var half: int = step / 2
			var center := Vector2i(x + half, z + half)
			# Clockwise perimeter as viewed from above. Coarse boundary
			# edges insert the same 4-unit samples as adjacent fine tiles.
			# Interior coarse edges are shared by equal-resolution cells.
			var ring: Array[Vector2i] = [Vector2i(x, z)]
			if step == COARSE and z == 0:
				ring.append(Vector2i(x + half, z))
			ring.append(Vector2i(x + step, z))
			if step == COARSE and x + step == TILE:
				ring.append(Vector2i(x + step, z + half))
			ring.append(Vector2i(x + step, z + step))
			if step == COARSE and z + step == TILE:
				ring.append(Vector2i(x + half, z + step))
			ring.append(Vector2i(x, z + step))
			if step == COARSE and x == 0:
				ring.append(Vector2i(x, z + half))
			var a: Dictionary = _sample(source, origin, center, cache)
			for i in range(ring.size()):
				var b: Dictionary = _sample(source, origin, ring[i], cache)
				var c: Dictionary = _sample(source, origin, ring[(i + 1) % ring.size()], cache)
				var av: Vector3 = a.position
				var bv: Vector3 = b.position
				var cv: Vector3 = c.position
				# Godot uses clockwise front faces; reverse cross product
				# for an upward normal. Every triangle has nonzero XZ area.
				var normal := (cv - av).cross(bv - av).normalized()
				vertices.append_array(PackedVector3Array([av, bv, cv]))
				normals.append_array(PackedVector3Array([normal, normal, normal]))
				colors.append_array(PackedColorArray([a.color, b.color, c.color]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays
