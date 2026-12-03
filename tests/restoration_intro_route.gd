extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var path := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if path != "res://scenes/ui/company_splash.tscn" or change_scene_to_file(path) != OK:
		push_error("RESTORATION INTRO FAIL: project does not start with the studio ident")
		quit(1)
		return
	while current_scene == null:
		await process_frame
	current_scene.set("auto_advance", false)
	current_scene.call("_go_next")
	await create_timer(1.0).timeout
	if current_scene == null or current_scene.scene_file_path != "res://scenes/ui/native_outpost_title.tscn":
		push_error("RESTORATION INTRO FAIL: ident did not reach the restoration title")
		quit(1)
		return
	print("RESTORATION INTRO PASS")
	quit(0)
