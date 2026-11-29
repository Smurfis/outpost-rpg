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
		color = water_color(h, float(column.height))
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

## Depth tint only: no transparent water plane or extra render surface.
static func water_color(surface: float, seabed: float) -> Color:
	var depth := maxf(0.0,surface-seabed)
	return Color("#789b99").lerp(Color("#405e71"),smoothstep(0.0,5.0,depth))

## Optional vertical visual curtains on explicitly confirmed natural physical
## neighbours. Side bits: north=1, east=2, south=4, west=8.
## Extend down to the lowest sampled adjacent voxel surface, never into its
## horizontal footprint. This masks below-proxy gaps, not upper cliff mismatch.
static func append_skirts(source: DATA,cell: Vector2i,arrays: Array,mask: int) -> int:
	if arrays.is_empty() or mask == 0: return 0
	var origin := cell*TILE
	var cache := {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var triangles := 0
	for side in range(4):
		if (mask & (1 << side)) == 0: continue
		var outward: Vector2i = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][side]
		var normal := Vector3(outward.x,0,outward.y)
		for k in range(0,TILE,FINE):
			# Follow the clockwise top perimeter.
			var p := Vector2i(k,0)
			var q := Vector2i(k+FINE,0)
			match side:
				1:
					p = Vector2i(TILE,k)
					q = Vector2i(TILE,k+FINE)
				2:
					p = Vector2i(TILE-k,TILE)
					q = Vector2i(TILE-k-FINE,TILE)
				3:
					p = Vector2i(0,TILE-k)
					q = Vector2i(0,TILE-k-FINE)
			var a: Dictionary = _sample(source,origin,p,cache)
			var b: Dictionary = _sample(source,origin,q,cache)
			var av: Vector3 = a.position
			var bv: Vector3 = b.position
			# Physical voxel on the opposite side of the edge. For the
			# positive side, coordinate 16 is already in that neighbour.
			var offset := Vector2i(mini(outward.x,0),mini(outward.y,0))
			var low := minf(av.y,bv.y)-1.0
			for j in range(FINE):
				var direction := (q-p)/FINE
				var along := p+direction*j
				if direction.x<0 or direction.y<0: along += direction
				var adjacent := origin+along+offset
				var sample := source.column(adjacent.x,adjacent.y)
				low = minf(low,maxf(float(sample.height),SEA)-0.25)
			var bottom_a := Vector3(av.x,low,av.z)
			var bottom_b := Vector3(bv.x,low,bv.z)
			for v: Vector3 in [av,bottom_b,bv,av,bottom_a,bottom_b]:
				vertices.append(v)
				normals.append(normal)
				var color: Color = a.color if v.x==av.x and v.z==av.z else b.color
				colors.append(color.darkened(0.16))
			triangles += 2
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return triangles
