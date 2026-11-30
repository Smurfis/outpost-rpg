extends SceneTree
const C=preload("res://scripts/world/renderer_screen_occlusion.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var face: Dictionary={"pixels":PackedVector2Array([Vector2(0,0),Vector2(100,0),Vector2(100,100),Vector2(0,100)]),"near":10.0,"far":12.0}
	var target: Dictionary={"pixels":PackedVector2Array([Vector2(20,20),Vector2(80,20),Vector2(80,80),Vector2(20,80)]),"near":14.0,"far":20.0}
	check(C.covers(target,face),"Fully covered target")
	target.near=12.0
	check(not C.covers(target,face),"Depth overlap")
	target.near=14.0
	target.pixels[0]=Vector2(1,20)
	check(not C.covers(target,face),"Edge margin")
	target.pixels[0]=Vector2(-20,20)
	check(not C.covers(target,face),"Outside polygon")
	var nested: Array=[[Vector3i(4,15,0),0,0,16,16],[Vector3i(0,0,0),0,0,1,1]]
	var flat:=PackedInt32Array([4,15,0,0,0,16,16,0,0,0,0,0,1,1])
	check(C.faces_for(nested)==C.faces_for(flat) and C.faces_for(flat).size()==1,"Native/legacy face proof parity")
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(384,256)
	root.add_child(viewport)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=20
	camera.position=Vector3(8,8,40)
	viewport.add_child(camera)
	camera.make_current()
	var projected:=C.face_projection(camera,C.faces_for(flat)[0],Transform3D.IDENTITY)
	var bounds:=AABB(Vector3(6,6,0),Vector3(4,4,2))
	check(C.covers(C.target_projection(camera,bounds),projected),"Real camera covered mesh bounds")
	camera.position=Vector3(8,8,-40)
	camera.rotation_degrees=Vector3(0,180,0)
	check(C.face_projection(camera,C.faces_for(flat)[0],Transform3D.IDENTITY).is_empty(),"Backface must not occlude")
	viewport.queue_free()
	await process_frame
	print("RENDERER SCREEN RESULT: %d failures" % failures)
	quit(1 if failures else 0)
