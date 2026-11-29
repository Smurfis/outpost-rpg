extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Graphical renderer required")
		quit(1)
		return
	var label := OS.get_environment("OUTPOST_CAPTURE_MODE")
	if label not in ["baseline", "combined"]:
		push_error("Set OUTPOST_CAPTURE_MODE to baseline or combined")
		quit(1)
		return
	var scene := load("res://scenes/goblin_faction_showcase.tscn") as PackedScene
	var showcase := scene.instantiate()
	root.add_child(showcase)
	showcase.set("focused",true)
	for i in 9:
		showcase.call("_select",i)
		var players: Array = showcase.get("players")
		var player: AnimationPlayer = players[i]
		var name := "attack_1" if player.has_animation("attack_1") else "attack"
		player.play(name)
		player.seek(player.get_animation(name).length * 0.45,true)
		player.pause()
		for frame in 3: await process_frame
		await RenderingServer.frame_post_draw
		var path := "user://goblin-%s-%d.png" % [label,i]
		if root.get_texture().get_image().save_png(path) != OK:
			push_error("Capture failed: " + path)
			quit(1)
			return
	showcase.queue_free()
	await process_frame
	print("GOBLIN OPTIMISATION CAPTURES ",label,": 0 failures")
	quit(0)
