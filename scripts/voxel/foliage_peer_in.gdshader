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
	// The padded atlas uses tiles 4–10 for leaves/needles. Bark, branch
	// and log-end faces retain the same depth test and never disappear.
	vec2 tile_xy = floor(UV * vec2(80.0,60.0) / 20.0);
	float tile_id = tile_xy.x + tile_xy.y * 4.0;
	bool canopy = tile_id >= 4.0 && tile_id <= 10.0;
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
	float body_height = clamp(vertical,0.0,1.75*up.y);
	float avatar_depth = body_height*ray.y/max(up.y,0.001);
	vec2 projected = vec2(lateral, vertical-body_height);
	if (peer_enabled && canopy && ahead > avatar_depth+0.12 && ahead < camera_distance &&
		dot(projected,projected) < 0.65 * 0.65) {
		discard;
	}
	vec4 leaf = texture(foliage_atlas,UV);
	if (leaf.a < 0.5) discard;
	ALBEDO = leaf.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
}
