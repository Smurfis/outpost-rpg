extends Node3D
## Visual-only break stages. No collision or occupancy authority.
const MESH=preload("res://scripts/world/city_lab_mesher.gd")

static func _line(st: SurfaceTool,a: Vector2,b: Vector2,width: float) -> void:
	var normal: Vector2=(b-a).normalized().orthogonal()*width
	for v: Vector2 in [a+normal,b+normal,b-normal,a+normal,b-normal,a-normal]:
		st.add_vertex(Vector3(v.x,0.0,v.y))

static func crack(cell: Vector3i) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center:=Vector2(0.49,0.52)
	# One irregular branching fracture pattern, on the exposed top face.
	for end: Vector2 in [Vector2(0.03,0.24),Vector2(0.30,0.02),Vector2(0.88,0.03),Vector2(0.98,0.67),Vector2(0.35,0.98)]:
		var mid:=center.lerp(end,0.54)+Vector2(0.065,-0.035)
		_line(st,center,mid,0.018)
		_line(st,mid,end,0.013)
		_line(st,mid,mid.lerp(Vector2(0.72,0.78),0.48),0.009)
	var visual:=MeshInstance3D.new()
	visual.name="VoxelCrack"
	visual.mesh=st.commit()
	var material:=StandardMaterial3D.new()
	material.albedo_color=Color("#302a25")
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	visual.material_override=material
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.position=Vector3(cell)+Vector3.UP*1.014
	return visual

static func block_color(material_id: int) -> Color:
	var mesher:=MESH.new()
	mesher.set_architecture("terrain")
	return mesher.palette[clampi(material_id-1,0,6)]

static func cube(material_id: int,width: float) -> MeshInstance3D:
	var visual:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=Vector3.ONE*width
	var material:=StandardMaterial3D.new()
	material.albedo_color=block_color(material_id)
	visual.mesh=mesh
	visual.material_override=material
	return visual

static func fragments(owner: Node3D,cell: Vector3i,material_id: int) -> void:
	var root:=Node3D.new()
	root.name="VoxelBreakFragments"
	owner.add_child(root)
	root.position=Vector3(cell)+Vector3(0.5,0.8,0.5)
	for i in 5:
		var part:=cube(material_id,0.11+float(i%3)*0.035)
		root.add_child(part)
		var angle:=TAU*float(i)/5.0
		var spread:=Vector3(cos(angle),0.0,sin(angle))*0.36
		var tween:=root.create_tween()
		tween.tween_property(part,"position",spread+Vector3.UP*0.43,0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(part,"rotation",Vector3(angle,angle*0.5,1.0),0.16)
		tween.tween_property(part,"position",spread-Vector3.UP*0.65,0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(part,"scale",Vector3.ZERO,0.24)
	root.get_tree().create_timer(0.48).timeout.connect(root.queue_free)
