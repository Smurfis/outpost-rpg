extends MeshInstance3D
## One batched water surface, no physics body or per-voxel node.
const FLOW = preload("res://scripts/world/voxel_water_flow.gd")
var visible_levels := {}
var builds := 0

func _ready() -> void:
	var water := StandardMaterial3D.new()
	water.albedo_color=Color(0.14,0.48,0.72,0.76)
	water.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness=0.25
	material_override=water
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	if loaded==visible_levels:
		return
	visible_levels=loaded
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
		for offset: Vector3i in FLOW.DIRECTIONS:
			var next:=cell+offset
			# Don't expose water faces toward unloaded or solid cells.
			if int(space.call(next))!=1:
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
