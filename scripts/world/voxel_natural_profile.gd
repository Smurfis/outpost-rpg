extends RefCounted
## Immutable world-coordinate terrain formula. Each generation job constructs
## its own noise resources. No shared mutable cache or scene-tree access.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const SEED := 64012
var broad := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var climate := FastNoiseLite.new()

func _init() -> void:
	broad.seed = SEED
	broad.frequency = 0.008
	broad.fractal_octaves = 4
	detail.seed = SEED + 1
	detail.frequency = 0.045
	detail.fractal_octaves = 3
	climate.seed = SEED + 2
	climate.frequency = 0.006

func column(x: int, z: int) -> Vector3i:
	var distance := Vector2(x, z).length()
	# A level starter camp, with a smooth transition into rolling land.
	var blend := smoothstep(12.0, 36.0, distance)
	var height := floori(lerpf(0.0, 5.0 + broad.get_noise_2d(x, z) * 21.0 + detail.get_noise_2d(x, z) * 5.0, blend))
	height = clampi(height, -16, 35)
	var dry := blend > 0.99 and climate.get_noise_2d(x, z) > 0.28
	var rocky := blend > 0.99 and height > 14
	var surface := CATALOG.SAND if dry else CATALOG.STONE if rocky else CATALOG.GRASS
	var subsoil := CATALOG.SAND if dry else CATALOG.STONE if rocky else CATALOG.DIRT
	return Vector3i(height, surface, subsoil)

func material_at(x: int, y: int, z: int) -> int:
	var info := column(x, z)
	if y >= info.x:
		return CATALOG.AIR
	if y == info.x - 1:
		return info.y
	if y >= info.x - 4:
		return info.z
	return CATALOG.STONE

## Prepass once per column, then fill contiguous vertical intervals.
## The generator contract uses max-exclusive local buffer coordinates.
func fill_block(buffer, origin: Vector3i) -> void:
	var size: Vector3i = buffer.get_size()
	_fill_natural_columns(buffer,origin,size,_column_prepass(origin,size))

func _column_prepass(origin: Vector3i,size: Vector3i) -> PackedVector3Array:
	var columns := PackedVector3Array()
	columns.resize(size.x*size.z)
	for z in range(size.z):
		for x in range(size.x):
			columns[x+z*size.x]=Vector3(column(origin.x+x,origin.z+z))
	return columns

func _fill_natural_columns(buffer,origin: Vector3i,size: Vector3i,columns: PackedVector3Array) -> void:
	buffer.fill(CATALOG.AIR, 0)
	for z in range(size.z):
		for x in range(size.x):
			var info := Vector3i(columns[x+z*size.x])
			_fill_column(buffer, x, z, 0, clampi(info.x - 4 - origin.y, 0, size.y), CATALOG.STONE)
			_fill_column(buffer, x, z, clampi(info.x - 4 - origin.y, 0, size.y), clampi(info.x - 1 - origin.y, 0, size.y), info.z)
			_fill_column(buffer, x, z, clampi(info.x - 1 - origin.y, 0, size.y), clampi(info.x - origin.y, 0, size.y), info.y)

func _fill_column(buffer, x: int, z: int, lo: int, hi: int, id: int) -> void:
	if hi > lo:
		buffer.fill_area(id, Vector3i(x, lo, z), Vector3i(x + 1, hi, z + 1), 0)
