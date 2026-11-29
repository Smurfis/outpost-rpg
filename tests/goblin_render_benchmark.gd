extends SceneTree
## Sequential GL Compatibility test; each count starts from an empty scene.
const MODEL := preload("res://assets/third_party/yair_goblin_faction/goblin-grunt.bbmodel")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Graphical renderer required")
		quit(1)
		return
	var stage := Node3D.new()
	root.add_child(stage)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#354955")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	environment.environment = env
	stage.add_child(environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 32.0
	camera.position = Vector3(12,20,26)
	stage.add_child(camera)
	camera.look_at(Vector3(12,0,5),Vector3.UP)
	camera.current = true
	for count in [1,10,25,50]:
		var memory_before := Performance.get_monitor(Performance.MEMORY_STATIC)
		var group := Node3D.new()
		stage.add_child(group)
		for i in count:
			var actor := MODEL.instantiate() as Node3D
			actor.position = Vector3((i % 10)*2.5,0,(i / 10)*2.5)
			group.add_child(actor)
			var player := actor.find_child("AnimationPlayer",true,false) as AnimationPlayer
			player.play("walk")
		for i in 20: await process_frame
		var samples: Array[float] = []
		for i in 40:
			var start := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			samples.append(float(Time.get_ticks_usec()-start)/1000.0)
		samples.sort()
		print("GOBLIN RENDER count=%d draw_calls=%d objects=%d static_memory_delta_mib=%.2f cpu_frame_wait_p50=%.2f p95=%.2f worst=%.2f ms" % [count,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),(Performance.get_monitor(Performance.MEMORY_STATIC)-memory_before)/1048576.0,samples[19],samples[37],samples[39]])
		group.queue_free()
		for i in 3: await process_frame
	stage.queue_free()
	await process_frame
	quit(0)
