extends Node3D
## Non-colliding decorative overlay on the protected native voxel shell.
## Three bounded batches: frame/crest, energy and small relic/tread details.
const REGISTRY=preload("res://scripts/world/native_portal_registry.gd")
const SEGMENTS:=32
const GOLD:=Color("#d6ad60")
const DARK:=Color("#64513d")
const ENERGY_SHADER=preload("res://assets/shaders/native_portal_energy.gdshader")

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

func setup(row:Dictionary,unlocked:bool,conservative:bool=false)->void:
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh(frame_mesh(row),mat)
	var energy:Material
	if conservative:
		# Keep the same oval, stars and interaction; avoid the extra
		# procedural fragment shader on conservative Android startup.
		var simple:=StandardMaterial3D.new()
		simple.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		simple.cull_mode=BaseMaterial3D.CULL_DISABLED
		simple.albedo_color=REGISTRY.tint(int(row.tier)).darkened(0.35 if unlocked else 0.70)
		energy=simple
	else:
		var animated:=ShaderMaterial.new()
		animated.shader=ENERGY_SHADER
		animated.set_shader_parameter("tint",REGISTRY.tint(int(row.tier)))
		animated.set_shader_parameter("unlocked",unlocked)
		energy=animated
	_mesh(_energy_mesh(row),energy)
	# Shallow ornamental treads and planted sword are visual details,
	# not replacement collision or new terrain cells.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half:float=dimensions(row).x
	for i in range(3):
		_box(st,Vector3(0,0.012+0.012*i,1.35-0.25*i),Vector3(half*1.65,0.024+0.024*i,0.25),Color("#93897a"))
		_box(st,Vector3(0,0.029+0.024*i,1.46-0.25*i),Vector3(half*1.65,0.012,0.025),GOLD)
	# Sword anchored beside the portal, outside the travel centre.
	_box(st,Vector3(-half*0.95,0.12,1.05),Vector3(0.34,0.24,0.32),DARK)
	_box(st,Vector3(-half*0.95,0.42,1.05),Vector3(0.075,0.68,0.045),Color("#c2c8d4"))
	_box(st,Vector3(-half*0.95,0.77,1.05),Vector3(0.28,0.065,0.09),GOLD)
	_box(st,Vector3(-half*0.95,0.89,1.05),Vector3(0.07,0.20,0.07),Color("#503d37"))
	_mesh(st.commit(),mat)

static func _box(st:SurfaceTool,center:Vector3,size:Vector3,color:Color)->void:
	var h:=size*0.5
	var corners:Array[Vector3]=[Vector3(-h.x,-h.y,-h.z),Vector3(h.x,-h.y,-h.z),Vector3(h.x,h.y,-h.z),Vector3(-h.x,h.y,-h.z),Vector3(-h.x,-h.y,h.z),Vector3(h.x,-h.y,h.z),Vector3(h.x,h.y,h.z),Vector3(-h.x,h.y,h.z)]
	for face:Array in [[0,1,2,3],[4,7,6,5],[0,4,5,1],[3,2,6,7],[0,3,7,4],[1,5,6,2]]:
		for index:int in [face[0],face[1],face[2],face[0],face[2],face[3]]:
			st.set_color(color)
			st.add_vertex(center+corners[index])
