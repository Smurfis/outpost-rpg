extends SceneTree
const Scene = preload("res://scenes/voxel_shader_lab.tscn")
const Data = preload("res://scripts/world/expansion_terrain_data.gd")

func _initialize() -> void:
	call_deferred("_run")

func _shot(label: String) -> bool:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png("user://"+label+".png") == OK

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Shader Lab capture needs GL Compatibility graphics")
		quit(1)
		return
	var lab: Node3D = Scene.instantiate()
	root.add_child(lab)
	for biome in [0,1,2,3,4]:
		lab.call("select_biome",biome)
		lab.call("set_preset",0)
		if not await _shot("voxel-lab-%d-baseline" % biome):
			quit(1)
			return
		lab.call("set_preset",4)
		if not await _shot("voxel-lab-%d-candidate" % biome):
			quit(1)
			return
		if biome == 2:
			var material: ShaderMaterial = lab.get("material")
			material.set_shader_parameter("debug_view",1)
			if not await _shot("voxel-lab-2-ao-debug"):
				quit(1)
				return
			material.set_shader_parameter("debug_view",0)
	var second_seed := Data.new(64013)
	lab.set("data",second_seed)
	lab.set("biome_sites",{})
	lab.call("_find_sites")
	lab.call("select_biome",0)
	lab.call("set_preset",4)
	if not await _shot("voxel-lab-seed-64013-grass"):
		quit(1)
		return
	lab.queue_free()
	await process_frame
	print("VOXEL SHADER LAB CAPTURE RESULT: 0 failures")
	quit(0)
