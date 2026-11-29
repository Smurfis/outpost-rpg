extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Graphical renderer required")
		quit(1)
		return
	var stage := Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#6d91a4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d9e6ed")
	env.ambient_light_energy = 0.8
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-30,0)
	stage.add_child(sun)
	var stream := STREAM.new()
	stage.add_child(stream)
	stream.configure(64012)
	var x := -7172
	var z := -8228
	var height: int = stream.streamer.world.terrain.column(x,z).height
	var section := Vector3i(x>>4,(height-1)>>4,z>>4)
	stream.show_section(section)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 28.0
	camera.position = Vector3(x+20,height+28,z+20)
	stage.add_child(camera)
	camera.look_at(Vector3(x,height,z),Vector3.UP)
	camera.current = true
	for i in 300:
		if stream.is_published(section): break
		await create_timer(0.05).timeout
	if not stream.is_published(section):
		push_error("Physical section timed out")
		stage.queue_free()
		await process_frame
		quit(1)
		return
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png("user://physical-section.png")
	print("VOXEL PHYSICAL CAPTURE: ",err," worker_ms=",stream.max_mesh_usec/1000.0," publication_ms=",stream.max_publication_usec/1000.0)
	stage.queue_free()
	await process_frame
	quit(0 if err == OK else 1)
