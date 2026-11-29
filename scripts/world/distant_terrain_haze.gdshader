shader_type spatial;
render_mode diffuse_lambert, specular_disabled, fog_disabled;

// Visual proxy material only. Integration owner must match the near world's
// fog/sky palette and camera distances; never modify its WorldEnvironment.
uniform vec4 haze_color : source_color = vec4(0.57, 0.65, 0.70, 1.0);
uniform float haze_start = 35.0;
uniform float haze_end = 110.0;
uniform float haze_strength : hint_range(0.0, 1.0) = 0.65;

void fragment() {
	float amount = smoothstep(haze_start, max(haze_end, haze_start + 1.0), length(VERTEX)) * haze_strength;
	ALBEDO = COLOR.rgb * (1.0 - amount);
	EMISSION = haze_color.rgb * amount;
	ROUGHNESS = 1.0;
}
