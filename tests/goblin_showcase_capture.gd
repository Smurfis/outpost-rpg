extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Graphical renderer required")
		quit(1)
		return
	var scene := load("res://scenes/goblin_faction_showcase.tscn") as PackedScene
	var showcase := scene.instantiate()
	root.add_child(showcase)
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("user://goblin-showcase.png")
	showcase.call("_select",6)
	showcase.set("focused",true)
	showcase.call("_update_camera")
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var close_result := root.get_texture().get_image().save_png("user://goblin-scout-close.png")
	showcase.queue_free()
	await process_frame
	print("GOBLIN SHOWCASE CAPTURE: ", result)
	quit(0 if result == OK and close_result == OK else 1)
