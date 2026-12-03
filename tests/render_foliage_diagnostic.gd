extends SceneTree
const COMMANDS=preload("res://scripts/debug/gm_commands.gd")
const QUALITY=preload("res://scripts/world/renderer_quality_budget.gd")
const RESOURCE=preload("res://scripts/resource_node.gd")

class Game:
	extends Node
	var foliage := true
	var cutaway := true
	func set_foliage_diagnostic(value: bool) -> void: foliage=value
	func set_cutaway_diagnostic(value: bool) -> void: cutaway=value

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game:=Game.new()
	root.add_child(game)
	for value in [85,90,95,100]:
		if not QUALITY.set_scale(root,value) or not is_equal_approx(root.scaling_3d_scale,float(value)/100.0):
			_fail("3D resolution scale rejected"); return
	for command in ["foliage","cutaway"]:
		COMMANDS._render_command(game,PackedStringArray([".render",command,"off"]))
		if (game.foliage if command=="foliage" else game.cutaway):
			_fail("Diagnostic did not turn off"); return
		COMMANDS._render_command(game,PackedStringArray([".render",command,"on"]))
		if not (game.foliage if command=="foliage" else game.cutaway):
			_fail("Diagnostic did not turn on"); return
	var resource:=RESOURCE.new()
	root.add_child(resource)
	resource.kind="wood"
	var mesh:=MeshInstance3D.new()
	resource.add_child(mesh)
	resource._mesh_scales[mesh]=Vector3.ONE
	var body:=StaticBody3D.new()
	body.collision_layer=1
	resource.add_child(body)
	resource.set_diagnostic_foliage_visible(false)
	if mesh.visible or body.collision_layer!=1 or not resource.visible:
		_fail("Foliage diagnostic changed the gameplay owner"); return
	resource.set_diagnostic_foliage_visible(true)
	if not mesh.visible: _fail("Foliage did not restore"); return
	resource.queue_free()
	game.queue_free()
	print("RENDER FOLIAGE DIAGNOSTIC PASS")
	quit(0)

func _fail(reason: String) -> void:
	push_error("RENDER FOLIAGE DIAGNOSTIC FAIL: "+reason)
	quit(1)
