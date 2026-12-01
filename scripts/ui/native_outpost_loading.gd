extends "res://scripts/ui/world_loading.gd"
## Use original art and crest. The native world must actually publish
## its collider, safe spawn and nearby hub gates before revealing.
const NATIVE_WORLD:="res://scenes/outpost_city_voxel_playtest.tscn"
const NATIVE_TITLE:="res://scenes/ui/native_outpost_title.tscn"
const STARTUP_LOG:="user://native_startup.txt"
var _load_clock:=0.0
var _checkpoint:=""

func _ready()->void:
	get_tree().quit_on_go_back=false
	_log("loader entered")
	super._ready()

func _log(message:String)->void:
	if message==_checkpoint:
		return
	_checkpoint=message
	print("NATIVE STARTUP: ",message)
	var f:=FileAccess.open(STARTUP_LOG,FileAccess.WRITE)
	if f!=null:
		f.store_string(message+"\n"+Time.get_datetime_string_from_system())
		f.flush()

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
	get_tree().root.remove_meta("outpost_native_loading")
	get_tree().root.remove_meta("outpost_native_unified")
	get_tree().change_scene_to_file(NATIVE_TITLE)

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(_cancel_button):
		_cancel_to_title()

func _begin_world_generation()->void:
	if _started or _cancel_requested:
		return
	_started=true
	get_tree().root.set_meta("outpost_native_loading",true)
	await get_tree().process_frame
	await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	_stage.text="Preparing your world..."
	_detail.text="Loading native terrain resources"
	_progress.value=5.0
	_log("requesting native scene")
	var err:=ResourceLoader.load_threaded_request(NATIVE_WORLD,"PackedScene",false)
	if err!=OK:
		_error("Cannot request native world: "+str(err))
		return
	while not _cancel_requested and is_inside_tree():
		var progress:Array=[]
		var state:=ResourceLoader.load_threaded_get_status(NATIVE_WORLD,progress)
		if state==ResourceLoader.THREAD_LOAD_LOADED:
			break
		if state!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_error("Native world resource failed")
			return
		_progress.value=5.0+clampf(float(progress[0]) if not progress.is_empty() else 0.0,0.0,1.0)*20.0
		await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	var packed:=ResourceLoader.load_threaded_get(NATIVE_WORLD) as PackedScene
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
		if _loaded_world.active and not _loaded_world.recovering_edit:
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
	await get_tree().process_frame
	if not is_instance_valid(_loaded_world) or not is_inside_tree():
		return
	get_tree().root.remove_meta("outpost_native_loading")
	if is_instance_valid(_loaded_world.hud):
		_loaded_world.hud.show()
	get_tree().current_scene=_loaded_world
	_log("world revealed")
	queue_free()

func _error(message:String)->void:
	_log("ERROR: "+message)
	_stage.text="Could not start the world"
	_detail.text=message
	_cancel_button.disabled=false
