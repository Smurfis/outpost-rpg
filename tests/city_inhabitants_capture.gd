extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A graphical renderer is required")
		quit(1)
		return
	var city = (load("res://scenes/terrain_city_lab.tscn") as PackedScene).instantiate()
	root.add_child(city)
	if not city.city_ready or not city.inhabitant_save_safe or city.inhabitants.markers.is_empty():
		push_error("City inhabitants unavailable")
		quit(1)
		return
	var marker: Dictionary = city.inhabitants.markers[0]
	city.inhabitants.phases[marker.id] = 0.95
	city.inhabitants._position(marker)
	var npc: Node3D = city.inhabitants.nodes[marker.id]
	city.player.position = npc.position
	var door: Vector2i = marker.door
	var inside: Vector3i = marker.position
	city.angle = atan2(float(door.y-inside.z),float(door.x-inside.x))
	city.zoom = 12.0
	city._update_camera()
	for child in city.get_children():
		if child is CanvasLayer: child.visible = false
	for frame in 8: await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("user://city-inhabitant.png")
	city.queue_free()
	await process_frame
	print("CITY INHABITANT GRAPHICAL CAPTURE: ",result)
	quit(0 if result == OK else 1)
