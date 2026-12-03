extends SceneTree
const ART=preload("res://scripts/world/native_portal_art.gd")
const REGISTRY=preload("res://scripts/world/native_portal_registry.gd")

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	if DisplayServer.get_name()=="headless":
		push_error("Portal capture requires a graphical renderer")
		quit(1)
		return
	root.size=Vector2i(640,480)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=8.0
	camera.position=Vector3(0,3,10)
	camera.look_at(Vector3(0,2.2,0))
	camera.current=true
	var anchor:=Node3D.new()
	root.add_child(anchor)
	var portal:=ART.new()
	anchor.add_child(portal)
	portal.setup(REGISTRY.by_id("ember_crown"),true)
	for view in ["front","reverse","facing"]:
		var side:=1 if view=="front" else -1
		camera.position=Vector3(0,3,10*side)
		camera.look_at(Vector3(0,2.2,0))
		portal.set_process(view!="reverse")
		for frame in 40:
			if view!="reverse": portal._process(0.04)
			await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png("user://portal-"+view+".png")!=OK:
			push_error("Portal capture failed")
			quit(1)
			return
		if view!="reverse" and absf(angle_difference(portal.rotation.y,0.0 if side==1 else PI))>0.15:
			push_error("Portal did not face camera")
			quit(1)
			return
	print("PORTAL PRESENTATION CAPTURE PASS")
	anchor.queue_free()
	camera.queue_free()
	await process_frame
	quit(0)
