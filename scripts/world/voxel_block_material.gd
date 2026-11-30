extends RefCounted
const GRADIENT = preload("res://scripts/world/voxel_block_gradient.gdshader")
static func create(strength: float = 0.35) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = GRADIENT
	result.set_shader_parameter("gradient_strength",strength)
	# Optional A/B profile: preserve gradient, AO, palette and cutaway.
	if OS.get_environment("OUTPOST_LOW_COST_TERRAIN")=="1": result.set_shader_parameter("grain_strength",0.0)
	return result
