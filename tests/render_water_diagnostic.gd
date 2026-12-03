extends SceneTree
const COMMANDS = preload("res://scripts/debug/gm_commands.gd")

class Terrain:
	extends Node
	var material := ShaderMaterial.new()
	func _init() -> void:
		material.shader = load("res://scripts/voxel/coastal_water.gdshader")
	func _water_material() -> ShaderMaterial:
		return material

class Game:
	extends Node
	var terrain_surface: Node

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := Game.new()
	root.add_child(game)
	var terrain := Terrain.new()
	game.terrain_surface=terrain
	game.add_child(terrain)
	var off := COMMANDS._render_command(game,PackedStringArray([".render","water","off"]))
	if not bool(terrain.material.get_shader_parameter("diagnostic_hide_water")) or not off.contains("off"):
		_fail("Water-off diagnostic failed"); return
	COMMANDS._render_command(game,PackedStringArray([".render","water","invalid"]))
	if not bool(terrain.material.get_shader_parameter("diagnostic_hide_water")):
		_fail("Invalid command changed state"); return
	var on := COMMANDS._render_command(game,PackedStringArray([".render","water","on"]))
	if bool(terrain.material.get_shader_parameter("diagnostic_hide_water")) or not on.contains("on"):
		_fail("Water-on diagnostic failed"); return
	if OS.get_environment("OUTPOST_CAPTURE_WATER") == "1" and DisplayServer.get_name() != "headless":
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.position=Vector3(0,5,0)
		camera.look_at(Vector3.ZERO,Vector3(0,0,-1))
		camera.current=true
		var water := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size=Vector2(8,8)
		water.mesh=plane
		water.material_override=terrain.material
		root.add_child(water)
		await process_frame
		await RenderingServer.frame_post_draw
		var before := root.get_texture().get_image()
		COMMANDS._render_command(game,PackedStringArray([".render","water","off"]))
		await process_frame
		await RenderingServer.frame_post_draw
		var after := root.get_texture().get_image()
		var center := Vector2i(before.get_width()/2,before.get_height()/2)
		if before.get_pixelv(center).is_equal_approx(after.get_pixelv(center)):
			_fail("Graphical water diagnostic did not change center pixel"); return
		before.save_png("user://water-diagnostic-on.png")
		after.save_png("user://water-diagnostic-off.png")
		water.queue_free()
		camera.queue_free()
	print("RENDER WATER DIAGNOSTIC PASS")
	game.queue_free()
	quit(0)

func _fail(reason: String) -> void:
	push_error("RENDER WATER DIAGNOSTIC FAIL: "+reason)
	quit(1)
