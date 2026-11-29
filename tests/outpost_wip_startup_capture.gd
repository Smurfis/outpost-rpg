extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("user://wip-outpost-startup.png")
	print("WIP STARTUP CAPTURE: ", result)
	scene.queue_free()
	await process_frame
	quit(0 if result == OK else 1)
