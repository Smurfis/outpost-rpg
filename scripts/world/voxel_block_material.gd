extends RefCounted
const GRADIENT = preload("res://scripts/world/voxel_block_gradient.gdshader")
static func create(strength: float = 0.17) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = GRADIENT
	result.set_shader_parameter("gradient_strength",strength)
	return result
