shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D foliage_atlas : source_color, filter_nearest, repeat_disable;
uniform bool peer_enabled = false;
uniform vec3 hero_feet;
uniform vec3 camera_direction = vec3(0.0,0.6,0.8);
uniform float camera_distance = 32.0;
varying vec3 world_point;
void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	// Camera-space column covering the player's feet through head. This
	// affects foliage art only, never terrain, collision, or harvesting.
	vec3 ray = normalize(camera_direction);
	vec3 up = normalize(vec3(0.0,1.0,0.0) - ray*ray.y);
	vec3 right = normalize(cross(up,ray));
	vec3 relative = world_point - hero_feet;
	float ahead = dot(relative,ray);
	float lateral = dot(relative,right);
	float vertical = dot(relative,up);
	// Rounded aperture around the full projected avatar, rather than a
	// narrow vertical slit. Keep the rest of the tree visible.
	vec2 projected = vec2(lateral, vertical - clamp(vertical,0.0,1.45));
	if (peer_enabled && ahead > 0.12 && ahead < camera_distance &&
		dot(projected,projected) < 1.35 * 1.35) {
		discard;
	}
	ALBEDO = texture(foliage_atlas,UV).rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
}
