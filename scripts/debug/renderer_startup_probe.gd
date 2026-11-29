extends SceneTree
## Startup capability probe only. No world, save or game scene instantiated.
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	var method:=RenderingServer.get_current_rendering_method()
	var driver:=RenderingServer.get_current_rendering_driver_name()
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(32,32)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera:=Camera3D.new()
	camera.position=Vector3(0,0,4)
	viewport.add_child(camera)
	camera.make_current()
	var cube:=MeshInstance3D.new()
	cube.mesh=BoxMesh.new()
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color.RED
	cube.material_override=material
	viewport.add_child(cube)
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var img:=viewport.get_texture().get_image()
	if img==null or img.is_empty():
		quit(3)
		return
	var pixel:=img.get_pixel(16,16)
	if pixel.r<0.5 or pixel.g>0.2 or pixel.b>0.2:
		quit(4)
		return
	var marker: String="OUTPOST_RENDERER_PROBE_OK %s %s" % [method,driver]
	var path:=OS.get_environment("OUTPOST_RENDERER_PROBE_MARKER")
	if not path.is_empty():
		var file:=FileAccess.open(path,FileAccess.WRITE)
		if file==null:
			quit(5)
			return
		file.store_string(marker)
		file.close()
	print(marker)
	quit(0)
