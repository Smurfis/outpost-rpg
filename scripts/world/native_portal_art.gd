extends Node3D
## Non-colliding decorative overlay on the protected native voxel shell.
## Two bounded batches: oval frame/rarity crest and energy surface.
const REGISTRY=preload("res://scripts/world/native_portal_registry.gd")
const SEGMENTS:=32
const GOLD:=Color("#d6ad60")
const DARK:=Color("#64513d")
const ENERGY_SHADER=preload("res://assets/shaders/native_portal_energy.gdshader")
const TURN_SPEED:=6.0
static var _frames:Dictionary={}
static var _energy_meshes:Dictionary={}
static var _energy_materials:Dictionary={}
static var _frame_material:StandardMaterial3D
var interaction_shape:CollisionShape3D

static func star_points(center:Vector2,radius:float)->PackedVector2Array:
	var points:=PackedVector2Array()
	for i in range(10):
		var angle:float=-PI*0.5+TAU*float(i)/10.0
		points.append(center+Vector2(cos(angle),sin(angle))*radius*(1.0 if i%2==0 else 0.43))
	return points

static func dimensions(row:Dictionary)->Vector2:
	return Vector2(1.53,2.48) if row.get("class")=="grand" else Vector2(0.93,1.48) if row.get("class")=="standard" else Vector2(0.86,1.14)

static func _vertex(st:SurfaceTool,p:Vector2,z:float,color:Color)->void:
	st.set_color(color)
	st.set_normal(Vector3.BACK)
	st.add_vertex(Vector3(p.x,p.y,z))

static func _triangle(st:SurfaceTool,a:Vector2,b:Vector2,c:Vector2,z:float,color:Color)->void:
	for p:Vector2 in [a,b,c]:
		_vertex(st,p,z,color)

static func _ring(st:SurfaceTool,center:Vector2,r:Vector2,inner:float,z:float,color:Color)->void:
	for i in range(SEGMENTS):
		var a:=Vector2.from_angle(TAU*float(i)/SEGMENTS)
		var b:=Vector2.from_angle(TAU*float(i+1)/SEGMENTS)
		var a0:=center+a*r
		var b0:=center+b*r
		var a1:=center+a*r*inner
		var b1:=center+b*r*inner
		_triangle(st,a0,b0,b1,z,color)
		_triangle(st,a0,b1,a1,z,color)

static func frame_mesh(row:Dictionary)->ArrayMesh:
	var r:=dimensions(row)
	var center:=Vector2(0,r.y+0.12)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(st,center,r,0.76,0.53,DARK)
	_ring(st,center,r*0.96,0.82,0.56,GOLD)
	_ring(st,center,r*0.81,0.95,0.58,Color("#ffe4a1"))
	_ring(st,center,r,0.76,0.55,DARK)
	_ring(st,center,r*0.96,0.82,0.52,GOLD)
	_ring(st,center,r*0.81,0.95,0.50,Color("#ffe4a1"))
	var tint:=REGISTRY.tint(int(row.tier))
	for i in range(5):
		var a:=PI*0.17+PI*0.66*float(i)/4.0
		var p:=center+Vector2(cos(a)*r.x*1.17,sin(a)*r.y*1.06)
		var radius:=0.22 if i==2 else 0.16
		if row.get("class")=="grand":
			radius*=1.4
		var points:=star_points(p,radius)
		var fill:=tint if i<=int(row.tier) else Color("#49434d")
		for j in range(10):
			_triangle(st,p,points[j],points[(j+1)%10],0.61,fill)
		var edge:=star_points(p,radius*1.14)
		for j in range(10):
			_triangle(st,edge[j],edge[(j+1)%10],points[(j+1)%10],0.60,GOLD)
			_triangle(st,edge[j],points[(j+1)%10],points[j],0.60,GOLD)
			_triangle(st,p,points[j],points[(j+1)%10],0.47,fill)
			_triangle(st,edge[j],edge[(j+1)%10],points[(j+1)%10],0.48,GOLD)
			_triangle(st,edge[j],points[(j+1)%10],points[j],0.48,GOLD)
	return st.commit()

static func _energy_mesh(row:Dictionary)->ArrayMesh:
	var r:=dimensions(row)
	var center:=Vector2(0,r.y+0.12)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(SEGMENTS):
		for uv:Vector2 in [Vector2.ZERO,Vector2.from_angle(TAU*float(i)/SEGMENTS),Vector2.from_angle(TAU*float(i+1)/SEGMENTS)]:
			st.set_uv(uv*0.5+Vector2(0.5,0.5))
			st.add_vertex(Vector3(center.x+uv.x*r.x*0.76,center.y+uv.y*r.y*0.76,0.54))
	return st.commit()

func _mesh(mesh:Mesh,material:Material)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func setup(row:Dictionary,unlocked:bool,_conservative:bool=false)->void:
	if _frame_material==null:
		_frame_material=StandardMaterial3D.new()
		_frame_material.vertex_color_use_as_albedo=true
		_frame_material.cull_mode=BaseMaterial3D.CULL_DISABLED
		_frame_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var shape_key:=str(row.get("class","minor"))
	var frame_key:="%s:%d" % [shape_key,int(row.tier)]
	var energy_key:="%d:%s" % [int(row.tier),str(unlocked)]
	if not _frames.has(frame_key): _frames[frame_key]=frame_mesh(row)
	if not _energy_meshes.has(shape_key): _energy_meshes[shape_key]=_energy_mesh(row)
	if not _energy_materials.has(energy_key):
		var animated:=ShaderMaterial.new()
		animated.shader=ENERGY_SHADER
		animated.set_shader_parameter("tint",REGISTRY.tint(int(row.tier)))
		animated.set_shader_parameter("unlocked",unlocked)
		_energy_materials[energy_key]=animated
	_mesh(_frames[frame_key],_frame_material)
	_mesh(_energy_meshes[shape_key],_energy_materials[energy_key])

func _process(delta:float)->void:
	var camera:=get_viewport().get_camera_3d()
	var parent:=get_parent() as Node3D
	if not is_instance_valid(camera) or not is_instance_valid(parent): return
	var world_direction:=camera.global_basis.z if camera.projection==Camera3D.PROJECTION_ORTHOGONAL else camera.global_position-global_position
	var local_direction:=parent.global_basis.inverse()*world_direction
	local_direction.y=0.0
	if local_direction.length_squared()<0.000001: return
	var target:=atan2(local_direction.x,local_direction.z)
	rotation.y=lerp_angle(rotation.y,target,1.0-exp(-TURN_SPEED*delta))
	if is_instance_valid(interaction_shape): interaction_shape.rotation.y=rotation.y
