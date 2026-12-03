shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.6,0.3,0.9,1.0);
uniform bool unlocked = true;
void fragment(){
	vec2 p=UV*2.0-1.0;
	float r=length(p);
	float a=atan(p.y,p.x);
	// Integer cycles over Godot's default 3600-second TIME rollover.
	float t=TIME*(6.283185307179586*372.0/3600.0);
	float spiral=0.5+0.5*sin(a*3.0-r*14.0+t);
	float rim=smoothstep(0.58,0.98,r);
	vec3 gold=vec3(1.0,0.75,0.35);
	ALBEDO=mix(tint.rgb*0.25,tint.rgb,spiral);
	ALBEDO=mix(ALBEDO,gold,rim*0.58);
	ALPHA=(unlocked?0.85:0.28)*(1.0-smoothstep(0.91,1.02,r));
}
