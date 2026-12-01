extends "res://scripts/ui/world_loading.gd"
## Use original art and crest. The native world must actually publish
## its collider, safe spawn and nearby hub gates before revealing.
const NATIVE_WORLD:="res://scenes/outpost_city_voxel_playtest.tscn"
const NATIVE_TITLE:="res://scenes/ui/native_outpost_title.tscn"
const BOOT=preload("res://scripts/debug/native_startup_trace.gd")
var painted_loading:=false
var _load_clock:=0.0
var _checkpoint:=""

func _ready()->void:
	get_tree().quit_on_go_back=false
	BOOT.begin()
	_log("loader entered")
	super._ready()

func _log(message:String)->void:
	if message==_checkpoint:
		return
	_checkpoint=message
	print("NATIVE STARTUP: ",message)
	BOOT.mark(message)

func _cancel_to_title()->void:
	if _cancel_requested or _progress.value>=100.0:
		return
	if is_instance_valid(_loaded_world) and (_loaded_world.saving or _loaded_world.recovering_edit):
		_detail.text="Finishing a pending terrain save before returning"
		return
	_cancel_requested=true
	_cancel_button.disabled=true
	_stage.text="Returning to title..."
	if is_instance_valid(_loaded_world):
		_loaded_world.queue_free()
		_loaded_world=null
	# Release streamed scene before constructing another title.
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var tree:=get_tree()
	for key in ["outpost_native_loading","outpost_native_unified"]:
		if tree.root.has_meta(key):
			tree.root.remove_meta(key)
	var result:=tree.change_scene_to_file(NATIVE_TITLE)
	if result!=OK:
		_cancel_requested=false
		_error("Could not return to title: "+error_string(result))

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(_cancel_button):
		_cancel_to_title()

func _begin_world_generation()->void:
	if _started or _cancel_requested:
		return
	_started=true
	get_tree().root.set_meta("outpost_native_loading",true)
	# Do not mistake process frames for presented frames. Give the original
	# loading art time to reach the display before touching native resources.
	await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		if _cancel_requested or not is_inside_tree():
			return
		await RenderingServer.frame_post_draw
		if _cancel_requested or not is_inside_tree():
			return
	painted_loading=true
	_log("loading screen painted")
	await get_tree().create_timer(0.8,true,false,true).timeout
	if _cancel_requested or not is_inside_tree():
		return
	_stage.text="Preparing your world..."
	_detail.text="Loading native terrain resources"
	_progress.value=5.0
	_log("requesting native scene")
	# On the phone keep resource import/scene initialization on the main
	# thread; the voxel engine still streams terrain on its own workers.
	# The desktop uses the same path in the regression to catch export issues.
	var packed:=ResourceLoader.load(NATIVE_WORLD,"PackedScene") as PackedScene
	if _cancel_requested or not is_inside_tree():
		return
	if packed==null:
		_error("Native world is missing")
		return
	_log("creating native world")
	_stage.text="Generating your world..."
	_detail.text="Preparing terrain and collision"
	_progress.value=30.0
	await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
	if _cancel_requested or not is_inside_tree():
		return
	_loaded_world=packed.instantiate() as Node3D
	if _loaded_world==null:
		_error("Could not create native world")
		return
	# Keep world visible to the streaming/physics systems, covered by the
	# original opaque loading artboard. Hide native HUD and block world input.
	get_tree().root.add_child(_loaded_world)
	_log("world initialized; waiting for terrain")
	if is_instance_valid(_loaded_world.get("hud")):
		_loaded_world.hud.hide()
	while not _cancel_requested and is_inside_tree():
		if not is_instance_valid(_loaded_world):
			_error("World disappeared")
			return
		if _loaded_world.failed:
			_error(str(_loaded_world.notice))
			return
		if _loaded_world.active and not _loaded_world.recovering_edit and not _loaded_world.saving:
			var at:Vector3=_loaded_world.player.global_position
			var near_hub:bool=Vector2(at.x,at.z).length()<15.0
			_progress.value=85.0
			_detail.text="Preparing your first steps..."
			if _loaded_world.native_actor_motion_ready(at) and (not near_hub or _loaded_world.hub_portals.size()==5):
				break
		else:
			_detail.text="Streaming terrain • waiting for collision"
			_progress.value=55.0
		await get_tree().process_frame
		_load_clock+=get_process_delta_time()
		if _load_clock>120.0:
			_error("Terrain not ready after 120 seconds")
			return
	if _cancel_requested or not is_inside_tree():
		return
	_log("world ready")
	_progress.value=100.0
	_stage.text="Welcome to Outpost!"
	_detail.text="Your adventure is ready."
	_cancel_button.disabled=true
	await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		if _cancel_requested or not is_inside_tree():
			return
		await RenderingServer.frame_post_draw
		if _cancel_requested or not is_inside_tree():
			return
	if not is_inside_tree():
		return
	if not is_instance_valid(_loaded_world):
		_error("World disappeared before reveal")
		return
	if _loaded_world.failed:
		_error(str(_loaded_world.notice))
		return
	get_tree().root.remove_meta("outpost_native_loading")
	_loaded_world.native_reveal_startup()
	if is_instance_valid(_loaded_world.hud):
		_loaded_world.hud.show()
	get_tree().current_scene=_loaded_world
	_log("world revealed")
	queue_free()

func _error(message:String)->void:
	_log("ERROR: "+message)
	_stage.text="Could not start the world"
	# Cancellation must remain reachable even after the 100% reveal pause.
	_progress.value=minf(_progress.value,99.0)
	_detail.text=message
	_cancel_button.disabled=false
