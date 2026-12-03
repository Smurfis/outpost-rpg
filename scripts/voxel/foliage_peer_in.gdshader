shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D foliage_atlas : source_color, filter_nearest, repeat_disable;
uniform bool peer_enabled = false;
uniform vec3 hero_feet;
uniform vec3 camera_direction = vec3(0.0,0.6,0.8);
uniform float camera_distance = 32.0;
varying flat float hidden_block;
void vertex() {
	hidden_block = 0.0;
	if (peer_enabled && abs(normalize(camera_direction).y) < 0.999) {
		vec3 center = CUSTOM0.xyz;
		vec3 half_size = CUSTOM1.xyz;
		vec3 local_foot = (inverse(MODEL_MATRIX) * vec4(hero_feet, 1.0)).xyz;
		bool supports_player = abs(local_foot.x-center.x) <= half_size.x && abs(local_foot.z-center.z) <= half_size.z && local_foot.y >= center.y-half_size.y && local_foot.y <= center.y+half_size.y+0.15;
		vec3 ray = normalize(camera_direction);
		vec3 up = normalize(vec3(0.0,1.0,0.0)-ray*ray.y);
		vec3 right = normalize(cross(up,ray));
		vec3 relative = (MODEL_MATRIX * vec4(center,1.0)).xyz-hero_feet;
		vec3 ax = (MODEL_MATRIX * vec4(half_size.x,0.0,0.0,0.0)).xyz;
		vec3 ay = (MODEL_MATRIX * vec4(0.0,half_size.y,0.0,0.0)).xyz;
		vec3 az = (MODEL_MATRIX * vec4(0.0,0.0,half_size.z,0.0)).xyz;
		float rx = abs(dot(ax,right))+abs(dot(ay,right))+abs(dot(az,right));
		float ry = abs(dot(ax,up))+abs(dot(ay,up))+abs(dot(az,up));
		float vertical = dot(relative,up);
		float body = clamp(vertical,0.0,1.75*up.y);
		float depth = body*ray.y/max(up.y,0.001);
		if (!supports_player && dot(relative,ray)>depth+0.12 && dot(relative,ray)<camera_distance && abs(dot(relative,right))<rx+0.38 && abs(vertical-body)<ry+0.15) hidden_block = 1.0;
	}
}
void fragment() {
	// The padded atlas uses tiles 4–10 for leaves/needles. Bark, branch
	// and log-end faces retain the same depth test and never disappear.
	vec2 tile_xy = floor(UV * vec2(80.0,60.0) / 20.0);
	float tile_id = tile_xy.x + tile_xy.y * 4.0;
	bool canopy = tile_id >= 4.0 && tile_id <= 10.0;
	if (canopy && hidden_block > 0.5) {
		discard;
	}
	vec4 leaf = texture(foliage_atlas,UV);
	if (leaf.a < 0.5) discard;
	ALBEDO = leaf.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
}
