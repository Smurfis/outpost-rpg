extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"
var fixture_slot := ""
var fixture_phase := 0
var fixture_elapsed := 0.0
var death_at := Vector3.ZERO
var grave_id := ""
var original_xp := 0
var before_quest_position := Vector3.ZERO

class SkillDummy extends CharacterBody3D:
	var alive := true
	var hp := 1000.0
	var max_hp := 1000.0
	var map_label := "Training dummy"
	var hit_count := 0
	func receive_damage(amount: float) -> void:
		hp -= amount
		hit_count += 1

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

func _spawn_surface_wildlife() -> void:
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
			if not _exercise_native_abilities():
				push_error("VOXEL RPG NATIVE ABILITIES TEST FAILED: "+notice)
				get_tree().quit(1)
				return
			if not _exercise_native_consumables():
				push_error("VOXEL RPG NATIVE CONSUMABLE TEST FAILED: "+notice)
				get_tree().quit(1)
				return
			if touch_enabled and not _exercise_touch_bridge():
				push_error("Native touch input bridge failed")
				get_tree().quit(1)
				return
			if touch_enabled:
				print("VOXEL RPG NATIVE TOUCH PASS")
			print("VOXEL RPG NATIVE CONSUMABLE PASS")
			print("VOXEL RPG NATIVE ABILITIES PASS")
			print("VOXEL RPG NATIVE FORAGE PASS")
			fixture_phase=9
		9:
			if not is_instance_valid(quartermaster):
				return
			var feet:=Vector3i(quartermaster.global_position.floor())
			for dx in [-2,-1,1,2]:
				for dz in [-2,-1,1,2]:
					var at:=Vector3(feet+Vector3i(int(dx),0,int(dz)))+Vector3(0.5,0.8,0.5)
					if not _safe_player_position(at) or at.distance_to(quartermaster.global_position+Vector3.UP*0.75)>3.6 or not native_melee_clear(at,quartermaster.global_position+Vector3.UP*0.75,player.get_rid()):
						continue
					before_quest_position=player.global_position
					player.global_position=at
					player.velocity=Vector3.ZERO
					_talk_quartermaster()
					if not _dialogue_open() or not apply_starter_quest("accept") or apply_starter_quest("claim"):
						push_error("Native quest acceptance failed")
						get_tree().quit(1)
						return
					if not ledger.begin_rpg_craft("spear",true) or not ledger.finish() or not ledger.begin_rpg_kill() or not ledger.finish():
						push_error("Native quest prerequisites failed")
						get_tree().quit(1)
						return
					hud.quest_dialogue.refresh()
					var xp: int=ledger.rpg_xp
					if hud.quest_dialogue.action_id!="claim" or not apply_starter_quest("claim") or ledger.rpg_xp!=xp+20 or apply_starter_quest("claim"):
						push_error("Native quest reward failed")
						get_tree().quit(1)
						return
					hud.quest_dialogue.close_dialogue()
					player.global_position=before_quest_position
					player.velocity=Vector3.ZERO
					print("VOXEL RPG NATIVE QUEST PASS")
					fixture_phase=6
					return
		6:
			if not _safe_player_position(player.global_position):
				return
			death_at=player.global_position
			last_safe_position=death_at
			_commit_player_position()
			if not ledger.rpg_position is Vector3 or death_at.distance_to(ledger.rpg_position)>0.15:
				push_error("Native position checkpoint not committed")
				get_tree().quit(1)
				return
			# Exercise saved-position admission without restarting the runtime.
			active=false
			restore_attempted=false
			restore_elapsed=0.0
			player.global_position=Vector3(0.5,14,0.5)
			fixture_phase=7
		7:
			if player.global_position.distance_to(death_at)>0.25:
				push_error("Native saved position not restored")
				get_tree().quit(1)
				return
			original_xp=ledger.rpg_xp
			actor.take_hit(10000.0)
			if ledger.rpg_graves.size()!=1 or int(inventory.get("axe",0))!=0 or ledger.rpg_position!=null:
				push_error("Native death did not commit grave transfer")
				get_tree().quit(1)
				return
			grave_id=str(ledger.rpg_graves.keys()[0])
			fixture_phase=8
		8:
			if not _safe_player_position(death_at):
				return
			player.global_position=death_at
			player.velocity=Vector3.ZERO
			_update_graves()
			if not grave_nodes.has(grave_id):
				return
			_open_nearby_grave()
			if not menu.visible or menu.current_page!="storage" or take_tombstone_item(grave_id,"axe")!=1:
				push_error("Native tombstone storage recovery failed")
				get_tree().quit(1)
				return
			var reopened := LEDGER.new()
			if not reopened.open(_journal_folder(),false) or int(reopened.rpg_inventory().get("axe",0))!=1 or reopened.rpg_xp!=original_xp or reopened.rpg_graves[grave_id].contents.has("axe"):
				push_error("Native grave replay mismatch")
				get_tree().quit(1)
				return
			print("VOXEL RPG NATIVE DEATH PASS")
			print("VOXEL RPG NATIVE TEST PASS")
			get_tree().quit(0)

func _exercise_native_abilities() -> bool:
	var dummy := SkillDummy.new()
	add_child(dummy)
	dummy.add_to_group("enemies")
	var found := false
	for offset in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
		dummy.global_position=player.global_position+offset*1.3-Vector3.UP*0.3
		if _target_reachable(dummy):
			found=true
			break
	if not found:
		return false
	var ok := unlocked_skill_slots()==1 and not _use_native_skill(1)
	combat_target=dummy
	var initial := dummy.hp
	ok = ok and _use_native_skill(0) and dummy.hp<initial
	ok = ok and is_equal_approx(mana,29.0) and skill_cooldowns.power_strike==7.0
	ok = ok and not _use_native_skill(0) and is_equal_approx(mana,29.0)
	attack_cooldown=0.0
	# Seed the real mastery journal through its normal hit receipt path.
	for i in range(19):
		ok = ok and _record_mastery(12)
	ok = ok and unlocked_skill_slots()==3
	ok = ok and _use_native_skill(1) and is_equal_approx(mana,20.0)
	ok = ok and float(dummy.get_meta("native_armor_break_until",0.0))>combat_clock
	var before := dummy.hp
	_damage_enemy(dummy,10.0)
	ok = ok and is_equal_approx(before-dummy.hp,12.5)
	attack_cooldown=0.0
	var hits := dummy.hit_count
	ok = ok and _use_native_skill(2) and is_equal_approx(mana,8.0)
	_tick_skills(0.3)
	_tick_skills(0.3)
	ok = ok and dummy.hit_count==hits+3 and whirlwind_ticks==0
	hud.render_native()
	ok = ok and is_equal_approx(hud.mana_bar.value,mana) and hud.quick_buttons["skill_3"].disabled
	var reopened := LEDGER.new()
	ok = ok and reopened.open(_journal_folder(),false) and int(reopened.rpg_weapon_mastery.training_blade)==282
	dummy.queue_free()
	return ok

func _exercise_native_consumables() -> bool:
	# Seed ingredients through real persistent harvest receipts; this test
	# exercises the actual crafting journal and HUD consumption paths.
	for site in [Vector2i(120,0),Vector2i(6,122)]:
		if not ledger.begin_rpg_plant(site) or not ledger.finish():
			return false
	if not ledger.begin_rpg_craft("meal",true) or not ledger.finish():
		return false
	if not set_quick_consumable("consumable","meal"):
		return false
	actor.health=100.0
	if use_quick_consumable("consumable") or int(inventory.get("meal",0))!=1:
		return false
	actor.health=35.0
	if not use_quick_consumable("consumable") or not is_equal_approx(actor.health,75.0) or int(inventory.get("meal",0))!=0:
		return false
	hud.render_native()
	return hud.quick_buttons["consumable"].disabled and quick_slots.consumable=="meal"

func _exercise_touch_bridge() -> bool:
	if not is_instance_valid(hud.touch_controls):
		return false
	var controls= hud.touch_controls
	hud.render_native()
	var at: Vector2=get_viewport().get_visible_rect().size*0.5
	_set_touch_aim(at)
	controls.movement=Vector2(0.5,-0.5)
	var ok:=_movement_input().distance_to(Vector2(0.5,-0.5))<0.01 and _aim_screen()==at
	touch_mining(true)
	ok=ok and mining_armed and _mining_input_held()
	touch_mining(false)
	ok=ok and not mining_armed and not _mining_input_held()
	var original:=selected
	queue_touch_action("material")
	_tick_touch_actions()
	ok=ok and hud.block_wheel_open()
	hud.close_block_wheel()
	select_build_material(WOOD if CATALOG.material_id(original)!=WOOD else STONE)
	ok=ok and selected!=original and build_mode
	queue_touch_action("break")
	_tick_touch_actions()
	ok=ok and not build_mode
	selected=original
	_refresh_selection()
	var previous_guard:=touch_edge_guard
	queue_touch_action("edge")
	_tick_touch_actions()
	ok=ok and touch_edge_guard!=previous_guard
	touch_edge_guard=previous_guard
	hud.toggle_diorama()
	ok=ok and _movement_input()==Vector2.ZERO and not touch_has_aim and not touch_mine_held
	queue_touch_action("place")
	ok=ok and touch_actions.is_empty()
	hud.toggle_diorama()
	clear_touch_input()
	return ok
