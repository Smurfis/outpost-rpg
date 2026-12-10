extends RefCounted
## Reusable atlas-safe greedy surface material for Fields and future biomes.
## UV encodes world tile-repeat coordinates; UV2.x encodes atlas tile index.
const PIXELS = preload("res://scripts/voxel/voxel_palette.gd")
const SHADER = preload("res://scripts/voxel/greedy_atlas.gdshader")
const GARDEN_ATLAS = preload("res://assets/voxel/gardening_terrain_16px.svg")
const TILE_HOED_SOIL: int = 20
const TILE_HOED_SOIL_CROSS: int = 21
const TILE_MOIST_SOIL: int = 22
const TILE_MOIST_SOIL_CROSS: int = 23
static var _material: ShaderMaterial

static func material() -> ShaderMaterial:
	if _material != null:
		return _material
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter("atlas_texture", PIXELS.get_material().albedo_texture)
	result.set_shader_parameter("coast_texture", PIXELS.coast_texture())
	result.set_shader_parameter("gardening_texture", GARDEN_ATLAS)
	# Explicit initial state also survives the headless rendering backend.
	result.set_shader_parameter("native_room_enabled", false)
	_material = result
	return result

static func tiled_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tile: int, axes: String) -> void:
	var points: Array[Vector3] = [a, b, c, d]
	for index in [0, 1, 2, 0, 2, 3]:
		var at: Vector3 = points[index]
		var uv: Vector2 = Vector2(at.x, at.z)
		if axes == "x":
			uv = Vector2(at.z, at.y)
		elif axes == "z":
			uv = Vector2(at.x, at.y)
		st.set_uv(uv)
		st.set_uv2(Vector2(float(clampi(tile, 0, 23)), -9999.0 if axes == "top" else maxf(maxf(a.y, b.y), maxf(c.y, d.y))))
		st.add_vertex(at)
