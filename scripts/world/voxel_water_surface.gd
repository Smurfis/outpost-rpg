extends MeshInstance3D
## One batched water surface, no physics body or per-voxel node.
const FLOW = preload("res://scripts/world/voxel_water_flow.gd")
var visible_levels := {}
var visible_sides := {}
var cut_state: Array=[]
var water_material: ShaderMaterial
var builds := 0

const WATER_SHADER := """shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform bool cutaway_enabled = false;
uniform bool cutaway_local = false;
uniform float cutaway_y = 64.0;
uniform vec2 cutaway_center = vec2(0.0);
uniform vec3 cutaway_direction = vec3(0.0,-1.0,0.0);
uniform float cutaway_radius = 8.0;
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	if (cutaway_enabled && world_position.y > cutaway_y) {
		if (!cutaway_local) {
			discard;
		} else if (cutaway_direction.y < -0.0001) {
			vec3 at_plane = world_position + cutaway_direction *
				((cutaway_y - world_position.y) / cutaway_direction.y);
			vec2 offset = at_plane.xz - cutaway_center;
			if (dot(offset,offset) <= cutaway_radius * cutaway_radius) {
				discard;
			}
		}
	}
	ALBEDO = vec3(0.14,0.48,0.72);
	ROUGHNESS = 0.25;
	ALPHA = 0.76;
}
"""

func _ready() -> void:
	var shader:=Shader.new()
	shader.code=WATER_SHADER
	water_material=ShaderMaterial.new()
	water_material.shader=shader
	material_override=water_material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_cutaway(enabled: bool,local: bool,height: float,center: Vector2,direction: Vector3,radius: float) -> void:
	var next: Array=[enabled,local,height,center,direction,radius]
	if next==cut_state:
		return
	cut_state=next
	water_material.set_shader_parameter("cutaway_enabled",enabled)
	water_material.set_shader_parameter("cutaway_local",local)
	water_material.set_shader_parameter("cutaway_y",height)
	water_material.set_shader_parameter("cutaway_center",center)
	water_material.set_shader_parameter("cutaway_direction",direction)
	water_material.set_shader_parameter("cutaway_radius",radius)

static func _quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3) -> void:
	# Godot's visible front faces use clockwise winding.
	var second:=b
	var fourth:=d
	if (b-a).cross(c-a).dot(n)>0.0:
		second=d
		fourth=b
	for vertex: Vector3 in [a,second,c,a,c,fourth]:
		surface.set_normal(n)
		surface.add_vertex(vertex)

func refresh(levels: Dictionary,space: Callable) -> void:
	var loaded := {}
	for cell: Vector3i in levels:
		if int(space.call(cell))==1:
			loaded[cell]=levels[cell]
	# Neighbor occupancy can change without changing fluid levels:
	# mined walls and streamed-in air must invalidate exposed sides.
	var sides: Dictionary={}
	for cell: Vector3i in loaded:
		var mask:=0
		for i in range(FLOW.DIRECTIONS.size()):
			var offset: Vector3i=FLOW.DIRECTIONS[i]
			if int(space.call(cell+offset))==1:
				mask|=1<<i
		sides[cell]=mask
	if loaded==visible_levels and sides==visible_sides:
		return
	visible_levels=loaded
	visible_sides=sides
	if loaded.is_empty():
		mesh=null
		return
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces:=0
	for cell: Vector3i in loaded:
		var p:=Vector3(cell)
		var height:=float(loaded[cell])/FLOW.CAPACITY
		if not loaded.has(cell+Vector3i.UP):
			_quad(surface,p+Vector3(0,height,0),p+Vector3(1,height,0),p+Vector3(1,height,1),p+Vector3(0,height,1),Vector3.UP)
			faces+=1
		for i in range(FLOW.DIRECTIONS.size()):
			var offset: Vector3i=FLOW.DIRECTIONS[i]
			var next:=cell+offset
			if (int(sides[cell]) & (1<<i))==0:
				continue
			var low:=float(loaded.get(next,0))/FLOW.CAPACITY
			if low>=height:
				continue
			var normal:=Vector3(offset)
			var tangent:=Vector3.UP.cross(normal)
			var edge:=p+Vector3(0.5,0,0.5)+normal*0.5-tangent*0.5
			_quad(surface,edge+Vector3.UP*low,edge+tangent+Vector3.UP*low,edge+tangent+Vector3.UP*height,edge+Vector3.UP*height,normal)
			faces+=1
	mesh=surface.commit() if faces>0 else null
	builds+=1
