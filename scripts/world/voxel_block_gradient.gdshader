shader_type spatial;
render_mode cull_back, diffuse_lambert;

// RGB is the palette; alpha is voxel corner accessibility; UV2.x is profile.
uniform int visual_mode : hint_range(0, 4) = 4;
uniform float gradient_strength : hint_range(0.0, 0.6) = 0.35;
uniform float ao_strength : hint_range(0.0, 0.9) = 0.45;
uniform float color_variation : hint_range(0.0, 0.5) = 0.25;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.008;
uniform float lighting_strength : hint_range(0.0, 0.5) = 0.16;
uniform vec3 sun_direction = vec3(-0.5, 0.8, -0.35);
uniform vec3 warm_tint : source_color = vec3(1.0, 0.965, 0.88);
uniform vec3 cool_tint : source_color = vec3(0.83, 0.91, 1.0);
uniform int debug_view : hint_range(0, 3) = 0;
uniform bool classic_atlas_enabled = false;
uniform sampler2D classic_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D classic_coast_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D classic_tree_atlas : source_color, filter_nearest, repeat_disable;

// Only the physical section publisher enables this for integer local meshes.
uniform bool section_grid_snap = false;
uniform bool underground_cutaway = false;
uniform bool room_cutaway = false;
uniform sampler2D room_mask : filter_nearest, repeat_disable;
uniform sampler2D room_air_band : filter_nearest, repeat_disable;
uniform vec3 mask_origin;
uniform float cutaway_y = 0.0;
uniform vec2 cutaway_focus = vec2(0.0);
uniform vec2 cutaway_direction = vec2(0.0, 1.0);
varying vec3 world_voxel_position;
varying vec4 voxel_color;
varying vec3 voxel_normal;
varying float voxel_material;

void vertex() {
	if (section_grid_snap) {
		VERTEX = round(VERTEX);
		NORMAL = round(NORMAL);
		UV = round(UV);
		UV2 = round(UV2);
	}
	world_voxel_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	voxel_color = COLOR;
	voxel_normal = NORMAL;
	voxel_material = UV2.x;
}

void fragment() {
	// Visual cross-section only; collider and occupancy remain unchanged.
	if (underground_cutaway && room_cutaway) {
		vec3 cell = floor(world_voxel_position - normalize(voxel_normal)*0.015) - mask_origin;
		vec2 size = vec2(textureSize(room_mask, 0));
		vec3 air = floor(world_voxel_position + normalize(voxel_normal)*0.015) - mask_origin;
		if (any(lessThan(air.xz,vec2(0.0))) || any(greaterThanEqual(air.xz,size))) discard;
		vec2 band = round(texture(room_air_band,(air.xz+vec2(0.5))/size).rg*255.0);
		if (air.y < band.x || air.y >= band.y) discard;
		if (all(greaterThanEqual(cell.xz,vec2(0.0))) && all(lessThan(cell.xz,size))) {
			float limit = round(texture(room_mask,(cell.xz+vec2(0.5))/size).r*255.0);
			if (limit < 255.0 && cell.y >= limit) discard;
		}
	} else if (underground_cutaway) {
		if (world_voxel_position.y > cutaway_y) discard;
		vec2 offset = world_voxel_position.xz - cutaway_focus;
		float ahead = dot(offset, cutaway_direction);
		float lateral = abs(offset.x * cutaway_direction.y - offset.y * cutaway_direction.x);
		// Lower foreground walls; keep floor and rear/side context.
		if (normalize(voxel_normal).y <= 0.7 && world_voxel_position.y > cutaway_y - 1.37 && ahead >= -0.18 && ahead < 9.0 && lateral < 2.25) discard;
	}
	vec3 n = normalize(voxel_normal);
	float material = voxel_material;
	bool water = material > 13.5 && material < 14.5;
	float face_profile = 1.0;
	if (material > 11.5 && material < 12.5) face_profile = 0.43;
	else if (material > 9.5 && material < 10.5) face_profile = 0.62;
	else if (material > 12.5 && material < 13.5) face_profile = 0.40;
	else if (material > 10.5 && material < 11.5) face_profile = 1.15;
	else if (material > 3.5 && material < 4.5) face_profile = 0.85;
	// Broad palette variation carries horizontal surfaces; avoid a tiled checkerboard.
	float face_ramp = abs(n.y) > 0.5 ? 0.0 : ((UV.y - 0.5) * 0.80);
	float ao = clamp(voxel_color.a, 0.0, 1.0);
	float contact = mix(1.0 - ao_strength * face_profile * 0.72, 1.0, smoothstep(0.0, 1.0, ao));
	float sun = max(dot(n, normalize(sun_direction)), 0.0);
	vec3 light_tint = mix(cool_tint, warm_tint, sun);
	vec3 color = voxel_color.rgb;
	if (visual_mode == 1 || visual_mode == 4) color *= 1.0 + face_ramp * gradient_strength * face_profile;
	if (visual_mode == 2 || visual_mode == 4) color *= water ? 1.0 : contact;
	if (visual_mode == 3 || visual_mode == 4) {
		float chroma = max(color.r, max(color.g, color.b)) - min(color.r, min(color.g, color.b));
		color = mix(vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), color, 0.85 + color_variation * 0.6 + chroma * 0.1);
	}
	if (visual_mode != 0) {
		color *= mix(vec3(1.0), light_tint * (0.92 + sun * 0.12), lighting_strength);
		if (grain_strength > 0.0) {
			float grain = fract(sin(dot(vec3(floor(UV * 12.0), 0.0) + voxel_color.rgb * 8.0, vec3(12.9898, 78.233, 37.719))) * 43758.5453) - 0.5;
			color += grain * grain_strength;
		}
	}
	// World aligned 16px texture repeats per block, including greedy quads.
	// Only the restored terrain profile enables the original atlas.
	if (classic_atlas_enabled && material >= 7.5 && material < 16.0 && !water) {
		float tile = 4.0;
		if (material < 8.5) {
			// The original fields alternate grass patches on top and
			// exposed brown soil on terrace sides, rather than green cliffs.
			vec2 cell = floor(world_voxel_position.xz - n.xz*0.015);
			float patch = mod(cell.x*17.0+cell.y*31.0,13.0);
			tile = n.y > 0.5 ? (patch < 2.0 ? 2.0 : patch < 5.0 ? 1.0 : 0.0) : 3.0;
		}
		else if (material < 9.5) tile = 3.0;
		else if (material < 10.5) tile = 5.0; // Sand profile samples coastal atlas below.
		else if (material < 11.5) tile = 4.0;
		else if (material < 12.5) tile = 4.0;
		else if (material < 13.5) tile = 2.0;
		else if (material > 14.5) tile = 8.0;
		vec2 face = abs(n.y)>0.5 ? world_voxel_position.xz : abs(n.x)>0.5 ? vec2(world_voxel_position.z,-world_voxel_position.y) : vec2(world_voxel_position.x,-world_voxel_position.y);
		vec2 pixel = floor(fract(face)*16.0)+vec2(0.5);
		vec2 origin = vec2(mod(tile,4.0),floor(tile/4.0))*16.0;
		vec3 art = texture(classic_atlas,(origin+pixel)/64.0).rgb;
		// Native terrain uses profile 10 for sand, not the legacy path ID.
		if (material > 9.5 && material < 10.5) {
			art = texture(classic_coast_atlas,pixel/32.0).rgb;
		}
		// Native wood: opaque bark sides and growth rings on horizontal ends.
		if (material > 14.5) {
			vec2 tree_origin = abs(n.y)>0.5 ? vec2(62.0,42.0) : vec2(2.0,2.0);
			art = texture(classic_tree_atlas,(tree_origin+pixel)/vec2(80.0,60.0)).rgb;
		}
		// Profile 13 also represents forest ground: never alpha-cut it here.
		// Keep a subtle contribution from the current biome lighting,
		// but do not tint away the identity of the authored atlas.
		color = art * (0.75+0.25*clamp(ao,0.0,1.0));
		if (material > 11.5 && material < 12.5) color=mix(color,vec3(0.89,0.93,0.95),0.72);
	}
	if (debug_view == 1) color = vec3(ao);
	if (debug_view == 2) color = n * 0.5 + 0.5;
	if (debug_view == 3) color = vec3(fract(material * 0.23), fract(material * 0.47), fract(material * 0.69));
	if (room_cutaway && underground_cutaway) {
		float depth = smoothstep(3.0,18.0,distance(world_voxel_position.xz,cutaway_focus));
		color *= mix(vec3(0.87,0.80,0.72),vec3(0.21,0.23,0.29),depth);
	}
	ALBEDO = clamp(color, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
}
