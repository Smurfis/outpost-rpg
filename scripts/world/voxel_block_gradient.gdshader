shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform float gradient_strength : hint_range(0.0, 0.4) = 0.17;
uniform float grain_strength : hint_range(0.0, 0.15) = 0.045;
varying vec3 block_position;
varying vec3 block_normal;
varying vec4 block_color;

void vertex() {
	block_position = VERTEX;
	block_normal = NORMAL;
	block_color = COLOR;
}

void fragment() {
	vec3 n = normalize(block_normal);
	// Bias inward at exact face boundaries. Local integer meshes repeat across sections.
	vec3 cell = fract(block_position - n * 0.001);
	float vertical = smoothstep(0.04, 0.96, cell.y);
	float top = 0.5 * (cell.x + cell.z);
	float shade = mix(vertical, top, abs(n.y));
	// Soft per-block gradient, not a black voxel outline.
	float grain = sin(dot(floor(cell * 8.0), vec3(12.9898, 78.233, 37.719)));
	ALBEDO = clamp(block_color.rgb * (1.0 + (shade - 0.5) * gradient_strength * 2.0 + grain * grain_strength), 0.0, 1.0);
	ROUGHNESS = 1.0;
}
