extends "res://scripts/world/voxel_natural_profile.gd"
## New generation identity. Independent worker instances, no shared mutable
## maps. Coarse noise samples and vein descriptors are local to each request.
const LATTICE := 4
const VEIN_GRID := 12
var cave_noise := FastNoiseLite.new()
var tunnel_noise := FastNoiseLite.new()
var lattice_cache := {}

func _init() -> void:
	cave_noise.seed = SEED + 31
	cave_noise.frequency = 0.057
	cave_noise.fractal_octaves = 2
	tunnel_noise.seed = SEED + 32
	tunnel_noise.frequency = 0.039
	tunnel_noise.fractal_octaves = 2

func _lattice_sample(grid: Vector3i) -> Vector2:
	if not lattice_cache.has(grid):
		var p := grid * LATTICE
		lattice_cache[grid] = Vector2(cave_noise.get_noise_3d(p.x,p.y,p.z), tunnel_noise.get_noise_3d(p.x,p.y,p.z))
	return lattice_cache[grid]

func interpolated_noise(p: Vector3i) -> Vector2:
	var scaled := Vector3(p) / float(LATTICE)
	var base := Vector3i(scaled.floor())
	var f := scaled - Vector3(base)
	var a := _lattice_sample(base).lerp(_lattice_sample(base + Vector3i.RIGHT), f.x)
	var b := _lattice_sample(base + Vector3i.UP).lerp(_lattice_sample(base + Vector3i(1,1,0)), f.x)
	var c := _lattice_sample(base + Vector3i.BACK).lerp(_lattice_sample(base + Vector3i(1,0,1)), f.x)
	var d := _lattice_sample(base + Vector3i(0,1,1)).lerp(_lattice_sample(base + Vector3i.ONE), f.x)
	return a.lerp(b, f.y).lerp(c.lerp(d, f.y), f.z)

func is_cave(p: Vector3i, height: int, entrance_y: float) -> bool:
	# Fixed discoverable walk-in tunnel near the camp. Descends through
	# world-space terrain rather than a chunk-owned entrance prefab.
	if p.x >= 24 and p.x <= 51 and absf(float(p.z) - 8.0) < 2.2:
		var center_y := entrance_y - float(p.x - 24) * 0.42
		if Vector2(float(p.y) + 0.5 - center_y, float(p.z) + 0.5 - 8.0).length() < 2.1:
			return true
	if p.y <= -62 or height - p.y < 6:
		return false
	var n := interpolated_noise(p)
	return (absf(n.x) < 0.095 and absf(n.y) < 0.16) or n.x > 0.48

func _hash(p: Vector3i, salt: int) -> int:
	# Mask inputs before multiplication to keep signed arithmetic bounded.
	var h := (p.x & 0xfffff) * 73856093 ^ (p.y & 0xfffff) * 19349663 ^ (p.z & 0xfffff) * 83492791 ^ (SEED + salt)
	h = (h ^ (h >> 13)) & 0x7fffffff
	return h

func vein_descriptor(grid: Vector3i) -> Dictionary:
	var h := _hash(grid, 71)
	if h % 4 == 0:
		return {}
	var center := grid * VEIN_GRID + Vector3i(2 + _hash(grid, 72) % 8, 2 + _hash(grid, 73) % 8, 2 + _hash(grid, 74) % 8)
	var id := CATALOG.COAL_ORE
	if center.y < -12 and h % 3 == 0:
		id = CATALOG.IRON_ORE
	elif h % 3 == 1:
		id = CATALOG.COPPER_ORE
	var radii := Vector3(2.5 + float(h % 3), 1.6 + float(_hash(grid, 75) % 2), 2.0 + float(_hash(grid, 76) % 3))
	return {"center": center, "radii": radii, "id": id}

func veins_for_block(origin: Vector3i, size: Vector3i) -> Array[Dictionary]:
	var low := Vector3i((Vector3(origin - Vector3i.ONE * 5) / float(VEIN_GRID)).floor())
	var high := Vector3i((Vector3(origin + size + Vector3i.ONE * 5) / float(VEIN_GRID)).floor())
	var result: Array[Dictionary] = []
	for z in range(low.z, high.z + 1):
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var descriptor := vein_descriptor(Vector3i(x,y,z))
				if not descriptor.is_empty():
					var center := Vector3(descriptor.center)
					var radii := Vector3(descriptor.radii)
					var bounds := AABB(center - radii, radii * 2.0 + Vector3.ONE * 0.001)
					if bounds.intersects(AABB(Vector3(origin), Vector3(size))):
						result.append(descriptor)
	return result

func ore_at(p: Vector3i, veins: Array[Dictionary]) -> int:
	for vein in veins:
		if ((Vector3(p - Vector3i(vein.center))) / Vector3(vein.radii)).length_squared() <= 1.0:
			return int(vein.id)
	return CATALOG.STONE

func fill_block(buffer, origin: Vector3i) -> void:
	super.fill_block(buffer, origin)
	var size: Vector3i = buffer.get_size()
	var veins := veins_for_block(origin, size)
	var entrance_y := float(column(24, 8).x) + 0.25
	lattice_cache.clear()
	for z in range(size.z):
		for x in range(size.x):
			var wx := origin.x + x
			var wz := origin.z + z
			var height := column(wx,wz).x
			for y in range(size.y):
				var p := origin + Vector3i(x,y,z)
				if p.y >= height:
					continue
				if is_cave(p, height, entrance_y):
					buffer.set_voxel(CATALOG.AIR, x,y,z,0)
				elif p.y < height - 4:
					var ore := ore_at(p, veins)
					if ore != CATALOG.STONE:
						buffer.set_voxel(ore,x,y,z,0)
