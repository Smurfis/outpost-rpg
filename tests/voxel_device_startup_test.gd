extends SceneTree
## Exercise the configured entry scene, not a hard-coded alternate scene.
var elapsed:=0.0
var phase:=0
var cell:=Vector3i.ZERO
var original_stone:=0
var world
func _initialize()->void:
	call_deferred("_start")

func _start()->void:
	var path:=String(ProjectSettings.get_setting("application/run/main_scene",""))
	if path!="res://scenes/outpost_native_device_playtest.tscn" or change_scene_to_file(path)!=OK:
		_fail("Wrong configured startup: "+path)

func _fail(message:String)->void:
	push_error("VOXEL DEVICE STARTUP TEST FAILED: "+message)
	quit(1)

func _physics_process(delta:float)->bool:
	elapsed+=delta
	if elapsed>120.0:
		_fail("Timed out in phase "+str(phase))
		return false
	if current_scene==null:
		return false
	world=current_scene
	if bool(world.failed):
		_fail(String(world.notice))
		return false
	if not world.active or world.saving or world.recovering_edit:
		return false
	match phase:
		0:
			if not world.hub_enabled or not world.water_enabled or not is_instance_valid(world.device_badge) or not is_instance_valid(world.hud.water_panel) or not is_instance_valid(world.city_population):
				_fail("Native startup missing required systems")
				return false
			if world.hub_portals.size()!=5 or get_nodes_in_group("wild_wolves").is_empty():
				return false
			for body in get_nodes_in_group("wild_wolves"):
				if body.kill_kind!="wolf" or not is_instance_valid(body.avatar) or not is_instance_valid(body.avatar.animator) or not body.avatar.animation_names.has("walk"):
					_fail("Wolf asset or animations missing")
					return false
			for id in world.hub_portals:
				if world.hub_portals[id].get_child_count()!=2:
					_fail("New portal art not present")
					return false
			for z in range(-5,6):
				var surface:Dictionary=world.terrain_query.sample_ground(16,z,12,-12)
				if surface.status!="ground":
					continue
				var at:=Vector3(16.5,float(surface.height)+0.8,float(z)+0.5)
				if not world._safe_player_position(at):
					continue
				world.player.global_position=at
				world.player.velocity=Vector3.ZERO
				for offset:Vector3i in [Vector3i.RIGHT,Vector3i.BACK,Vector3i.FORWARD]:
					var p:Vector3i=Vector3i(at.floor())+offset
					if not world._placement_error(p,world.STONE).is_empty():
						continue
					cell=p
					original_stone=world.ledger.count(world.STONE)
					if not world._place(cell,world.STONE):
						_fail("Native build: "+String(world.notice))
						return false
					phase=1
					return false
			return false
		1:
			if world.tool.get_voxel(cell)!=world.STONE or world.ledger.count(world.STONE)!=original_stone-1:
				_fail("Build did not commit")
				return false
			if not world._edit(cell,world.STONE,world.AIR):
				_fail("Native break: "+String(world.notice))
				return false
			phase=2
		2:
			if world.tool.get_voxel(cell)!=world.AIR or world.ledger.count(world.STONE)!=original_stone:
				_fail("Break did not commit")
				return false
			if not world._pour_native_water(cell):
				_fail("Native water: "+String(world.notice))
				return false
			world._tick_native_water(0.2)
			if world.native_water.total<=0 or world.native_water_surface.mesh==null:
				_fail("Water not simulated/render mesh missing")
				return false
			for enemy:Node in get_nodes_in_group("wild_boars"):
				if is_instance_valid(enemy):
					_fail("Prototype boar spawned in native world")
					return false
			print("VOXEL DEVICE STARTUP TEST PASS")
			quit(0)
	return false
