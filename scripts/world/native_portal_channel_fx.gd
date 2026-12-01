extends Node3D
## Cosmetic portal channel. Overlay respects the original rig/materials;
## no invulnerability, collider changes, or hit/damage authority.
var originals:Dictionary={}
var overlay:ShaderMaterial
const RIM:="shader_type spatial; render_mode unshaded, cull_back, depth_draw_never; void fragment(){ float edge=pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),2.0); vec3 c=mix(vec3(0.15,0.55,1.0),vec3(1.0,0.20,0.28),0.5+0.5*sin(TIME*3.0)); ALBEDO=c; ALPHA=0.12+edge*0.65; }"

func setup(rig:Node3D)->void:
	var shader:=Shader.new()
	shader.code=RIM
	overlay=ShaderMaterial.new()
	overlay.shader=shader
	_scan(rig)

func _scan(node:Node)->void:
	if node is MeshInstance3D and node.mesh!=null:
		originals[node]=node.material_overlay
		node.material_overlay=overlay
	for child:Node in node.get_children():
		_scan(child)

func restore()->void:
	for node in originals:
		if is_instance_valid(node) and node.material_overlay==overlay:
			node.material_overlay=originals[node]
	originals.clear()

func _exit_tree()->void:
	restore()
