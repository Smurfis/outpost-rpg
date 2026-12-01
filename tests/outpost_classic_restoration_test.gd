extends SceneTree
## Exercise the real classic world and HUD from the combined title.
var elapsed:=0.0
var phase:=0
var saw_loading:=false
var returning:=false

func _initialize()->void:
	call_deferred("_start")

func _start()->void:
	if change_scene_to_file("res://scenes/ui/native_outpost_title.tscn")!=OK:
		_fail("Title unavailable")

func _fail(message:String)->void:
	push_error("CLASSIC RESTORATION FAIL: "+message)
	quit(1)

func _physics_process(delta:float)->bool:
	elapsed+=delta
	if elapsed>180.0:
		_fail("Timeout phase "+str(phase))
		return false
	if current_scene==null:
		return false
	match phase:
		0:
			if current_scene.name!="NativeOutpostTitle":
				_fail("Wrong initial title")
				return false
			current_scene.call("_open_adventure_panel",true)
			if not is_instance_valid(current_scene._classic_entry) or not current_scene._classic_entry.is_visible_in_tree():
				_fail("Classic entry unavailable")
				return false
			phase=1
			current_scene._classic_entry.pressed.emit()
		1:
			if current_scene.scene_file_path=="res://scenes/ui/world_loading.tscn":
				saw_loading=true
				return false
			if current_scene.scene_file_path!="res://scenes/main.tscn":
				return false
			if not saw_loading or not root.has_meta("outpost_classic_restoration") or root.has_meta("outpost_native_unified"):
				_fail("Classic loading or mode boundary missing")
				return false
			var world:=current_scene
			if not is_instance_valid(world.get("hero")) or not is_instance_valid(world.get("terrain_surface")) or not is_instance_valid(world.get("menu")) or not is_instance_valid(world.get_node_or_null("Dungeons")):
				_fail("Original RPG components missing")
				return false
			var mainland:Variant=world.terrain_surface.get("continental_world")
			if not world.continuous_world_enabled or not is_instance_valid(mainland) or not mainland.initialized or mainland.source.underground_site==null or not is_instance_valid(mainland.lod_bridge) or not world.experimental_building_enabled:
				_fail("Original continental streamer, cities, distant terrain or construction missing")
				return false
			var hud:Node=world.get("hud")
			if not is_instance_valid(hud) or hud.get_script().resource_path!="res://scripts/hud.gd":
				_fail("Original HUD was not mounted")
				return false
			phase=2
			world.call("save_and_return_to_title")
		2:
			if current_scene.name!="NativeOutpostTitle":
				return false
			if root.has_meta("outpost_classic_restoration") or not current_scene.call("_has_valid_save"):
				_fail("Classic return/save boundary failed")
				return false
			print("CLASSIC RESTORATION PASS")
			quit(0)
	return false
