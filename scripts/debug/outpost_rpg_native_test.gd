extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"
var fixture_slot := ""
var fixture_phase := 0
var fixture_elapsed := 0.0

func _database_filename() -> String:
	return "rpg_native_"+fixture_slot+".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/rpg_native_"+fixture_slot+"_ledger"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rpg-native-slot="):
			fixture_slot = arg.get_slice("=",1)
	if not fixture_slot.is_valid_identifier():
		push_error("Native RPG test requires an isolated slot")
		get_tree().quit(1)
		return
	super._ready()

func _spawn_boars() -> void:
	pass # This fixture isolates the menu/crafting and native world.

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	fixture_elapsed += delta
	if failed or fixture_elapsed > 100.0:
		push_error("VOXEL RPG NATIVE TEST FAILED: "+notice)
		get_tree().quit(1)
		return
	if not active or saving or not rpg_stations.has("workbench"):
		return
	match fixture_phase:
		0:
			if ledger.state.seq != 0:
				push_error("Use a fresh RPG fixture slot")
				get_tree().quit(1)
				return
			var bench: Node3D = rpg_stations.workbench
			player.global_position = bench.global_position+Vector3(0,0.8,2.2)
			player.velocity = Vector3.ZERO
			menu.open("craft")
			if not begin_craft("axe"):
				push_error("Could not start native workbench craft: "+notice)
				get_tree().quit(1)
				return
			fixture_phase = 1
		1:
			if not craft_job.is_empty():
				return
			if int(inventory.get("axe",0))!=1 or not is_equipped("axe") or ledger.rpg_xp!=8:
				push_error("Native craft did not commit")
				get_tree().quit(1)
				return
			menu.open("bag")
			fixture_phase = 2
		2:
			if not menu.inventory_window.visible:
				push_error("Original bag window did not open")
				get_tree().quit(1)
				return
			menu.open("equipment")
			fixture_phase = 3
		3:
			if not menu.inventory_window.visible or not equip_item("axe") or is_equipped("axe"):
				push_error("Original equipment window or toggle failed")
				get_tree().quit(1)
				return
			menu.close_page()
			fixture_phase = 4
		4:
			if not rpg_stations.has("loom") or plants.is_empty():
				return
			for site in plants.keys():
				var plant: Node3D = plants[site]
				var root := Vector3i(plant.global_position.floor())
				for offset in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
					var feet := root+Vector3i(offset)
					if not _root_available(feet) or _camp_occupies(feet) or prop_nodes.has(feet):
						continue
					var at := Vector3(feet)+Vector3(0.5,0.8,0.5)
					if not native_actor_motion_ready(at):
						continue
					var ray := PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*1.2,1,[player.get_rid()])
					var hit := get_world_3d().direct_space_state.intersect_ray(ray)
					if hit.is_empty() or absf(hit.position.y-feet.y)>0.15:
						continue
					player.global_position=at
					player.velocity=Vector3.ZERO
					var xp: int = ledger.rpg_xp
					_forage_nearest()
					if ledger.rpg_xp!=xp+6 or ledger.rpg_harvested_plants.size()!=1:
						push_error("Native plant harvest failed: "+notice)
						get_tree().quit(1)
						return
					_save(false)
					fixture_phase=5
					return
		5:
			print("VOXEL RPG NATIVE FORAGE PASS")
			print("VOXEL RPG NATIVE TEST PASS")
			get_tree().quit(0)
