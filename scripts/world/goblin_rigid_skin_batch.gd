extends Node3D
## Render rigid imported Blockbench parts with one skinned mesh per actor.
## AnimationPlayer still drives the original scene tree. The render-only
## skeleton mirrors those transforms, so hit timing and collision are unchanged.
static var cache: Dictionary={}
const MAX_PARTS:=128
var rig: Node3D
var parts: Array[MeshInstance3D]=[]
var skeleton: Skeleton3D
var output: MeshInstance3D
var original_layers: Array[int]=[]
var poses: Array[Transform3D]=[]
var pose_visible: Array[bool]=[]
var pose_initialized: Array[bool]=[]
var observer: Node3D
var pose_elapsed:=0.0
var pose_writes:=0
var pose_skips:=0
var render_awake:=true

static func _scan(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.mesh!=null: result.append(node)
	for child in node.get_children(): _scan(child,result)

static func _make_asset(root: Node3D,meshes: Array[MeshInstance3D]) -> Dictionary:
	var groups: Dictionary={}
	var skin:=Skin.new()
	var paths: Array[NodePath]=[]
	var inverse:=root.global_transform.affine_inverse()
	var bounds:=AABB()
	var bounds_set:=false
	for i in meshes.size():
		var part:=meshes[i]
		if part.skin!=null: return {}
		var mesh: Mesh=part.mesh
		var at:=inverse*part.global_transform
		var box:=at*mesh.get_aabb()
		bounds=box if not bounds_set else bounds.merge(box)
		bounds_set=true
		paths.append(root.get_path_to(part))
		skin.add_bind(i,Transform3D.IDENTITY)
		for j in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(j)!=Mesh.PRIMITIVE_TRIANGLES: return {}
			var a:=mesh.surface_get_arrays(j)
			var vertices: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			if vertices.is_empty(): continue
			var normals: PackedVector3Array=a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
			var uvs: PackedVector2Array=a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
			var colors: PackedColorArray=a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
			if normals.size()!=vertices.size(): return {}
			var material:=part.get_active_material(j)
			# The faction uses albedo atlases. Leave unusual material pipelines
			# on their original meshes rather than dropping tangent data.
			if material is BaseMaterial3D and material.normal_enabled: return {}
			if not groups.has(material): groups[material]={"v":PackedVector3Array(),"n":PackedVector3Array(),"uv":PackedVector2Array(),"c":PackedColorArray(),"bones":PackedInt32Array(),"w":PackedFloat32Array(),"ix":PackedInt32Array()}
			var row: Dictionary=groups[material]
			var base: int=row.v.size()
			var uv_copy:=uvs
			if uv_copy.size()!=vertices.size():
				uv_copy=PackedVector2Array()
				uv_copy.resize(vertices.size())
			var color_copy:=colors
			if color_copy.size()!=vertices.size():
				color_copy=PackedColorArray()
				color_copy.resize(vertices.size())
				color_copy.fill(Color.WHITE)
			var bones:=PackedInt32Array()
			var weights:=PackedFloat32Array()
			bones.resize(vertices.size()*4)
			weights.resize(vertices.size()*4)
			for k in vertices.size():
				bones[k*4]=i
				weights[k*4]=1.0
			var indices: PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			var shifted:=PackedInt32Array()
			if indices.is_empty():
				shifted.resize(vertices.size())
				for k in vertices.size(): shifted[k]=base+k
			else:
				shifted.resize(indices.size())
				for k in indices.size(): shifted[k]=base+indices[k]
			row.v.append_array(vertices)
			row.n.append_array(normals)
			row.uv.append_array(uv_copy)
			row.c.append_array(color_copy)
			row.bones.append_array(bones)
			row.w.append_array(weights)
			row.ix.append_array(shifted)
	var result:=ArrayMesh.new()
	for material in groups:
		var row: Dictionary=groups[material]
		var arrays: Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=row.v
		arrays[Mesh.ARRAY_NORMAL]=row.n
		arrays[Mesh.ARRAY_TEX_UV]=row.uv
		arrays[Mesh.ARRAY_COLOR]=row.c
		arrays[Mesh.ARRAY_BONES]=row.bones
		arrays[Mesh.ARRAY_WEIGHTS]=row.w
		arrays[Mesh.ARRAY_INDEX]=row.ix
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		result.surface_set_material(result.get_surface_count()-1,material)
	if result.get_surface_count()==0: return {}
	return {"mesh":result,"skin":skin,"paths":paths,"bounds":bounds.grow(2.0)}

func configure(root: Node3D,id: String) -> bool:
	if not root.is_inside_tree(): return false
	rig=root
	if not cache.has(id):
		var meshes: Array[MeshInstance3D]=[]
		_scan(root,meshes)
		if meshes.is_empty() or meshes.size()>MAX_PARTS: return false
		var asset:=_make_asset(root,meshes)
		if asset.is_empty(): return false
		cache[id]=asset
	var asset: Dictionary=cache[id]
	for path: NodePath in asset.paths:
		var part:=root.get_node_or_null(path) as MeshInstance3D
		if part==null: return false
		parts.append(part)
	skeleton=Skeleton3D.new()
	skeleton.name="RigidRenderSkeleton"
	add_child(skeleton)
	for i in parts.size():
		skeleton.add_bone("Part%d" % i)
		skeleton.set_bone_rest(i,Transform3D.IDENTITY)
		poses.append(Transform3D.IDENTITY)
		pose_visible.append(false)
		pose_initialized.append(false)
	output=MeshInstance3D.new()
	output.name="BatchedGoblin"
	output.mesh=asset.mesh
	output.skin=asset.skin
	output.skeleton=NodePath("../RigidRenderSkeleton")
	output.custom_aabb=asset.bounds
	output.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(output)
	root.add_child(self)
	process_priority=100
	# Layers are visual-only and do not break visibility animation tracks.
	for part in parts:
		original_layers.append(part.layers)
		part.layers=0
	sync_pose()
	return true

func sync_pose() -> void:
	if not is_instance_valid(rig) or not is_instance_valid(skeleton): return
	var inverse:=rig.global_transform.affine_inverse()
	for i in parts.size():
		var part:=parts[i]
		if not is_instance_valid(part): continue
		var at:=inverse*part.global_transform
		var part_visible:=part.is_visible_in_tree()
		if pose_initialized[i] and pose_visible[i]==part_visible and poses[i].is_equal_approx(at):
			pose_skips+=1
			continue
		var scale_by:=at.basis.get_scale()
		if not part_visible: scale_by=Vector3.ONE*0.0001
		skeleton.set_bone_pose_position(i,at.origin)
		skeleton.set_bone_pose_rotation(i,at.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(i,scale_by)
		poses[i]=at
		pose_visible[i]=part_visible
		pose_initialized[i]=true
		pose_writes+=1

func set_render_awake(value: bool) -> void:
	if render_awake==value:
		return
	render_awake=value
	if is_instance_valid(output):
		output.visible=value
	if value:
		pose_elapsed=0.0
		# Force the first visible pose through the normal render update.
		pose_initialized.fill(false)
	set_process(value)

func _process(delta: float) -> void:
	# Only the render mirror is throttled; source animation and attack
	# timing remain unchanged. Close actors retain full-rate poses.
	if is_instance_valid(observer) and is_instance_valid(rig) and observer.global_position.distance_squared_to(rig.global_position)>14.0*14.0:
		pose_elapsed+=delta
		if pose_elapsed<0.05:
			return
	pose_elapsed=0.0
	sync_pose()
