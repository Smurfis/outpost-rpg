extends "res://scripts/debug/outpost_settlement_voxel_playtest.gd"
## First RPG rules bridge. Keeps the native terrain journal authoritative.
const CREATOR = preload("res://scripts/debug/native_creator_editor.gd")
const ADMIN_TRAVEL = preload("res://scripts/debug/native_admin_travel.gd")
var admin_travel=ADMIN_TRAVEL.new()
var creator_editor:Node3D
var creator_speed:=1.0
const SURFACE_WOLF = preload("res://scripts/world/voxel_native_wolf.gd")
const SURFACE_VIEW = preload("res://scripts/world/voxel_monster_view.gd")
const WOLF_SITES := [Vector2i(17,8),Vector2i(-18,4),Vector2i(4,17)]
var wolves:Dictionary={}
var wildlife_clock:=0.0
var conservative_startup:=OS.has_feature("mobile") or "--native-safe-startup" in OS.get_cmdline_user_args()
var native_boot_revealed:=false
var native_application_paused:=false
var native_boot_age:=0.0
var native_boot_stage:=0
const RPG_RULES = preload("res://scripts/world/voxel_rpg_rules.gd")
const PLAYER_ACTOR = preload("res://scripts/player.gd")
const EXPLORE_MAP = preload("res://scripts/world/voxel_exploration_map.gd")
const QUARTERMASTER = preload("res://scripts/world/voxel_camp_quartermaster.gd")
const PERF_SAMPLER = preload("res://scripts/debug/native_perf_sampler.gd")
const LIGHT_BUDGET = preload("res://scripts/debug/native_light_budget.gd")
const NATIVE_HUD = preload("res://scripts/ui/native_voxel_hud.gd")
const RPG_MENU = preload("res://scripts/menu.gd")
const STATION_ART = preload("res://scripts/station.gd")
const STATION_SITES := [
	{"id":"workbench","origin":Vector2i(2,-5),"size":Vector2i(3,2),"clearance":3},
	{"id":"forge","origin":Vector2i(-11,-3),"size":Vector2i(4,4),"clearance":4},
	{"id":"loom","origin":Vector2i(-4,7),"size":Vector2i(3,2),"clearance":3},
	{"id":"campfire","origin":Vector2i(5,-2),"size":Vector2i(2,2),"clearance":2},
	{"id":"campfire","origin":Vector2i(6,2),"size":Vector2i(2,2),"clearance":2},
	{"id":"campfire","origin":Vector2i(-3,-4),"size":Vector2i(2,2),"clearance":2}
]
var voxel_art_enabled := true
var hero: Node3D:
	get: return player
var rpg_stations := {}
var station_elapsed := 0.0
var quartermaster: Node3D
var talk_requested := false
var touch_enabled:=OS.has_feature("mobile") or "--native-touch" in OS.get_cmdline_user_args()
var touch_aim:=Vector2.ZERO
var touch_has_aim:=false
var touch_mine_held:=false
var touch_edge_guard:=false
var touch_actions: Array[String]=[]
var touch_place_screen:Variant=null
var world_touch_finger:=-1
var world_touch_origin:=Vector2.ZERO
var world_touch_elapsed:=0.0
var world_touch_held:=false
var world_touch_cancelled:=false
const TOUCH_HOLD_SECONDS:=0.32
const TOUCH_DRAG_LIMIT:=18.0
var bridge_clock:=0.0
var bridge_target_cell:Variant=null
var bridge_target_elapsed:=0.0
var native_torch_on:=false
var native_torch_auto:=true
const GUIDE_SITES := [Vector2i(0,3),Vector2i(3,3),Vector2i(-3,2),Vector2i(1,-3),Vector2i(-5,-1),Vector2i(7,5),Vector2i(-6,7)]
var craft_job := {}
var rpg_label: Label
var actor
var menu
var hud = null
var recipes: Array = []
var overflow_loot: Dictionary:
	get: return ledger.rpg_overflow
var death_tombstones: Dictionary:
	get: return ledger.rpg_graves
var grave_nodes := {}
var grave_clock := 0.0
var checkpoint_clock := 0.0
var safe_sample_clock := 0.0
var last_safe_position: Variant = null
var restore_elapsed := 0.0
var restore_attempted := false
var grave_requested := false
var map_sampler
var map_changes := {}
var map_revision := 0
var hud_refresh_clock := 0.0
var debug_refresh_clock := 0.0
var map_sample_clock := 0.0
var map_flush_clock := 0.0
var bag_quality: Dictionary:
	get: return ledger.rpg_bag_quality
var plants := {}
var plant_clock := 0.0
var forage_requested := false
var quick_slots: Dictionary:
	get: return ledger.rpg_quick
var quick_requested := ""
const PLANT_LIMIT := 24
const PLANT_RADIUS := 18.0
const PLANT_RETAIN := 22.0
var inventory: Dictionary:
	get: return ledger.rpg_inventory()
var equipment: Dictionary:
	get: return ledger.rpg_equipment
var crafting: Dictionary:
	get: return craft_job
var best_craft_rolls: Dictionary:
	get: return ledger.rpg_best_rolls
var last_craft_roll: Dictionary:
	get: return ledger.rpg_last_roll
var last_craft_improved: bool:
	get: return ledger.rpg_last_improved
var combat_animation := 0.0
var attack_cooldown := 0.0
const MAX_MANA := 35.0
var mana := MAX_MANA
var skill_cooldowns := {}
var skill_requested := -1
var combat_clock := 0.0
var whirlwind_ticks := 0
var whirlwind_clock := 0.0
var whirlwind_damage := 0.0
var debug_chrome := false
const HUB_PROFILE = preload("res://scripts/world/voxel_outpost_portal_profile.gd")
const HUB_GENERATOR := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_outpost_portal_profile.gd")
func _get_used_channels_mask() -> int:
	return 1
func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int) -> void:
	if lod != 0:
		out_buffer.fill(0,0)
		return
	var profile:=PROFILE.new()
	profile.fill_block(out_buffer,origin_in_voxels)
"""
var hub_enabled := "--native-hub" in OS.get_cmdline_user_args()
const PORTAL_REGISTRY = preload("res://scripts/world/native_portal_registry.gd")
var hub_portals: Dictionary={}
var hub_portal_clock:=0.0
const PORTAL_ART=preload("res://scripts/world/native_portal_art.gd")
const PORTAL_PANEL=preload("res://scripts/ui/native_portal_entry.gd")
const PORTAL_FX=preload("res://scripts/world/native_portal_channel_fx.gd")
var portal_panel:PORTAL_PANEL
var portal_channel:Dictionary={}
var portal_fx:PORTAL_FX
const NATIVE_LOD = preload("res://scripts/world/voxel_native_distant_lod.gd")
var native_lod: NATIVE_LOD
const NATIVE_WATER_FLOW = preload("res://scripts/world/voxel_water_flow.gd")
const NATIVE_WATER_SURFACE = preload("res://scripts/world/voxel_water_surface.gd")
var water_enabled := "--native-water" in OS.get_cmdline_user_args()
var native_water: NATIVE_WATER_FLOW
var native_water_surface: NATIVE_WATER_SURFACE
var native_water_clock := 0.0
var native_water_action := ""
var native_water_visits := 0
var native_water_moved := 0
var native_water_peak_usec := 0
var perf_enabled := "--native-perf" in OS.get_cmdline_user_args()
var torch_shadow_mode := LIGHT_BUDGET.mode_from_args(OS.get_cmdline_user_args())
var perf_sampler := PERF_SAMPLER.new()
var perf_label: Label
var last_notice := ""
var combat_target: Node3D

class MenuFeedback extends CanvasLayer:
	var world: Node
	var move_vector := Vector2.ZERO
	func toast(message: String) -> void:
		world.set("notice",message)

func _database_filename() -> String:
	return "outpost_rpg_hub_seed64012_v3.sqlite" if hub_enabled else "outpost_rpg_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_rpg_hub_v3" if hub_enabled else "user://voxel_tools_lab/inventory_rpg_v1"

func _create_generator():
	if not hub_enabled:
		return super._create_generator()
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	var script:=GDScript.new()
	script.source_code=HUB_GENERATOR
	if script.reload()!=OK or not script.can_instantiate():
		return null
	return script.new()

func _camp_occupies(cell: Vector3i) -> bool:
	return (hub_enabled and HUB_PROFILE.protected_cell(cell)) or super._camp_occupies(cell)

func _edit(cell: Vector3i,before: int,after: int) -> bool:
	if admin_travelling():
		return false
	# Guard before the forest subclass can start a batch tree transaction.
	if hub_enabled and HUB_PROFILE.protected_cell(cell):
		notice="Outpost is protected"
		return false
	return super._edit(cell,before,after)

func _native_lod_footprints() -> Array[Rect2i]:
	# Preserve the camp and the authored cave entrance.
	return [Rect2i(-18,-18,36,36),Rect2i(18,1,40,15)]

func _make_world() -> void:
	super._make_world()
	if failed or not "--native-distant-lod" in OS.get_cmdline_user_args():
		return
	var candidate := NATIVE_LOD.new()
	if not candidate.configure(settlement_profile,terrain,_native_lod_footprints()):
		candidate.free()
		print("NATIVE DISTANT LOD UNAVAILABLE: mesh block signals or size")
		return
	native_lod=candidate
	add_child(native_lod)
	print("NATIVE DISTANT LOD ENABLED (visual-only)")

func _ready() -> void:
	if bool(get_tree().root.get_meta("outpost_native_unified",false)):
		hub_enabled=true
		water_enabled=true
		perf_enabled=not OS.has_feature("mobile")
	if hub_enabled:
		settlement_profile=HUB_PROFILE.new()
	if conservative_startup:
		torch_shadow_mode="off"
	if touch_enabled and not OS.has_feature("mobile"):
		Input.emulate_touch_from_mouse=true
	if OS.has_feature("mobile"):
		get_tree().quit_on_go_back=false
	super._ready()
	if failed:
		return
	var file := FileAccess.open("res://data/recipes.json",FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text()) if file != null else null
	if not data is Array or not RPG_RULES.recipe_data_matches(data):
		_fail("RPG recipe contract differs from data/recipes.json")
		return
	for recipe in data:
		if recipe is Dictionary and RPG_RULES.RECIPES.has(recipe.get("id","")):
			recipes.append(recipe)
	_boot_mark("initializing RPG systems")
	_sync_tools()
	map_sampler = EXPLORE_MAP.new(terrain_query)
	if water_enabled:
		native_water=NATIVE_WATER_FLOW.new()
		native_water_surface=NATIVE_WATER_SURFACE.new()
		native_water_surface.name="NativeWaterSurface"
		add_child(native_water_surface)
		print("NATIVE RPG WATER ENABLED (session-local)")
	_boot_mark("creating HUD")
	hud = NATIVE_HUD.new()
	hud.setup(self)
	add_child(hud)
	_boot_mark("creating inventory menu")
	menu = RPG_MENU.new()
	menu.setup(self)
	add_child(menu)
	rpg_label = Label.new()
	rpg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rpg_label.position = Vector2(12,190)
	rpg_label.add_theme_color_override("font_outline_color",Color.BLACK)
	rpg_label.add_theme_constant_override("outline_size",5)
	label.get_parent().add_child(rpg_label)
	rpg_label.visible = false
	perf_label=Label.new()
	perf_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	perf_label.position=Vector2(12,120)
	perf_label.add_theme_color_override("font_outline_color",Color.BLACK)
	perf_label.add_theme_constant_override("outline_size",5)
	label.get_parent().add_child(perf_label)
	perf_label.visible=perf_enabled
	admin_travel.setup(self)
	creator_editor=CREATOR.new()
	add_child(creator_editor)
	creator_editor.setup(self,(not OS.has_feature("mobile") and (OS.get_environment("OUTPOST_GM_MODE")=="1" or "--native-gm" in OS.get_cmdline_user_args())) or OS.has_feature("voxel_admin_test"))
	if creator_editor.enabled and touch_enabled:
		hud.install_mobile_admin_button()
	_boot_mark("RPG HUD and creator ready")

func _sync_tools() -> void:
	whirlwind_ticks=0
	combat_animation=0.0
	if is_instance_valid(actor):
		actor.whirlwind_remaining=0.0
	equipped_tools = ledger.rpg_equipment.duplicate()
	tool_inventory = ledger.rpg_extra.duplicate()
	if is_instance_valid(actor):
		actor.set_weapon(current_weapon_id())
		actor.set_shield(is_equipped("shield"))
		actor.sword_mesh.visible = false
		held_visual_key = ""
		_show_held("")

func _process(delta: float) -> void:
	super._process(delta)
	if failed or not is_instance_valid(rpg_label):
		return
	_tick_native_boot_trace(delta)
	if is_instance_valid(native_lod):
		var at: Vector3=player.global_position
		var floor_cell:=Vector3i((at-Vector3.UP*0.825).floor())
		var enabled: bool=active and not quitting and not recovering_edit and not map_is_underground(floor_cell) and ledger.pending.is_empty()
		native_lod.tick(delta,at,viewer.global_position,_native_view_distance(),enabled,ledger.edited_lod_columns)
	_tick_perf(delta)
	label.visible = debug_chrome
	rpg_label.visible = debug_chrome
	hud_refresh_clock+=delta
	if hud_refresh_clock>=1.0/15.0 and is_instance_valid(hud):
		hud_refresh_clock=0.0
		hud.render_native()
	if not debug_chrome:
		return
	debug_refresh_clock+=delta
	if debug_refresh_clock<0.25:
		return
	debug_refresh_clock=0.0
	var levels: Dictionary = RPG_RULES.LEVELS.level_state(ledger.rpg_xp)
	var inv: Dictionary = ledger.rpg_inventory()
	var weight: float = bag_load()
	rpg_label.text = "RPG | HP %d/100 | Level %d | XP %d/%d | Carry %.1f/%.1f\nWoodcutting %d | Mining %d | Foraging %d\nAxe: %s | Pickaxe: %s | Iron ingots: %d\nI bag | G gear | C craft | E forage | X shield\nObjective: %s\n%s" % [
		ceili(actor.health),levels.level,levels.current,levels.required,weight,bag_capacity(),
		ledger.rpg_skills.woodcutting,ledger.rpg_skills.mining,ledger.rpg_skills.foraging,
		_tool_status("axe"),_tool_status("pickaxe"),int(inv.get("iron_ingot",0)),ledger.starter_objective(),
		"Crafting %s: %d%%" % [craft_job.id,floori(float(craft_job.elapsed)/float(craft_job.duration)*100)] if not craft_job.is_empty() else "Use workbench/forge/loom/campfire nearby"
	]

func _tool_status(item: String) -> String:
	if int(ledger.rpg_extra.get(item,0)) == 0:
		return "Not owned"
	return "Equipped" if ledger.rpg_equipment[RPG_RULES.TOOL_SLOTS[item]] == item else "In bag"

func _physics_process(delta: float) -> void:
	if admin_travelling():
		admin_travel.tick(delta)
		return
	if touch_enabled:
		_tick_world_touch(delta)
		_tick_touch_actions()
	_tick_smart_bridge(delta)
	if not active and not failed and not recovering_edit and not restore_attempted and ledger.rpg_position != null:
		if _restore_player(delta):
			return
	super._physics_process(delta)
	if not active or failed or quitting or saving or recovering_edit or not hop_state.is_empty():
		return
	if hub_enabled:
		_tick_hub_portals(delta)
		_tick_portal_channel(delta)
	if conservative_startup and bool(get_tree().root.get_meta("outpost_native_loading",false)):
		return # Let initial terrain and portal publication settle first.
	wildlife_clock+=delta
	if wildlife_clock>=0.5:
		wildlife_clock=0.0
		_spawn_surface_wildlife()
	_tick_native_water(delta)
	_tick_player_checkpoint(delta)
	_tick_exploration_map(delta)
	if failed:
		return
	grave_clock += delta
	if grave_clock>=0.5:
		grave_clock=0.0
		_update_graves()
	if grave_requested:
		grave_requested=false
		_open_nearby_grave()
	station_elapsed += delta
	if station_elapsed >= 0.25:
		station_elapsed = 0.0
		_spawn_stations()
		_spawn_quartermaster()
		_update_quartermaster_status()
	if talk_requested:
		talk_requested=false
		if not _try_nearby_hub_portal():
			_talk_quartermaster()
	if _dialogue_open() and not _quartermaster_reachable():
		hud.quest_dialogue.close_dialogue()
	_tick_craft(delta)
	plant_clock += delta
	if plant_clock >= 0.5:
		plant_clock = 0.0
		_update_plants()
	if forage_requested:
		forage_requested = false
		_forage_nearest()
	attack_cooldown = maxf(0.0,attack_cooldown-delta)
	_tick_skills(delta)
	if not quick_requested.is_empty():
		var slot:=quick_requested
		quick_requested=""
		use_quick_consumable(slot)
	if skill_requested>=0:
		var slot := skill_requested
		skill_requested = -1
		_use_native_skill(slot)
	if is_instance_valid(actor):
		actor.blocking = is_equipped("shield") and (Input.is_physical_key_pressed(KEY_X) or (touch_enabled and is_instance_valid(hud.touch_controls) and hud.touch_controls.shield_finger>=0)) and not _touch_modal()
		actor.update_combat(delta)
		actor.elapsed += delta
		combat_animation = maxf(0.0,combat_animation-delta*2.5)
		if actor.elapsed-actor.last_hit>6.0:
			actor.health=minf(100.0,actor.health+delta*2.0)
		if actor.whirlwind_remaining>0.0:
			actor.whirlwind_elapsed=minf(actor.WHIRLWIND_SPIN_DURATION,actor.whirlwind_elapsed+delta)
			actor.whirlwind_remaining=maxf(0.0,actor.WHIRLWIND_SPIN_DURATION-actor.whirlwind_elapsed)
			rig.rotation.y=actor.whirlwind_start_heading+TAU*2.0*actor.whirlwind_elapsed/actor.WHIRLWIND_SPIN_DURATION
			actor.right_arm.rotation.x=-0.36
			actor.right_arm.rotation.z=-0.94
			actor.left_arm.rotation.z=0.30
			if actor.whirlwind_remaining<=0.0:
				hand_grip.rotation=actor.whirlwind_grip_pose
				actor.left_arm.rotation.z=0.0
		elif combat_animation > 0.0:
			actor.right_arm.rotation.x = 1.75*sin(combat_animation*PI)
			actor.right_arm.rotation.z = -0.31*sin(combat_animation*PI)
		else:
			actor.right_arm.rotation.z = 0.0
			if actor.sword_mesh.visible:
				held_visual_key = ""
				_show_held("")
		if actor.blocking:
			actor.left_arm.rotation.x = 1.15

func _spawn_stations() -> void:
	for site in STATION_SITES:
		var id: String = site.id
		if rpg_stations.has(id):
			continue
		var result: Dictionary = terrain_query.sample_footprint(site.origin,site.size,12,-12,site.clearance)
		if result.status != "ground":
			continue
		var reserved: AABB = result.protected
		if id=="campfire":
			var overlaps:=false
			for area in camp_protected:
				if reserved.intersects(area):
					overlaps=true
					break
			if overlaps:
				continue
		var player_box := AABB(player.global_position-Vector3(0.36,0.76,0.36),Vector3(0.72,1.52,0.72))
		if reserved.intersects(player_box):
			continue
		var station = STATION_ART.new()
		add_child(station)
		station.position = result.center
		station.setup(id)
		var body := StaticBody3D.new()
		station.add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.8,1.1,1.6) if id == "workbench" else Vector3(2.95,1.4,2.35) if id == "forge" else Vector3(1.3,0.55,1.3) if id=="campfire" else Vector3(2.5,1.2,1.6)
		collision.shape = shape
		collision.position.y = shape.size.y*0.5
		body.add_child(collision)
		camp_protected.append(reserved)
		rpg_stations[id] = station

func _near_rpg_station(id: String) -> bool:
	if not rpg_stations.has(id):
		return false
	var station: Node3D = rpg_stations[id]
	return player.global_position.distance_to(station.global_position+Vector3.UP*0.7) <= 3.8

func _unhandled_input(event: InputEvent) -> void:
	if native_application_paused or bool(get_tree().root.get_meta("outpost_native_loading",false)):
		return
	if is_instance_valid(creator_editor) and creator_editor.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if admin_travelling():
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_M:
					hud.toggle_diorama()
				KEY_ESCAPE:
					if _diorama_open():
						hud.expanded_map.close_map()
					else:
						_save(true)
				KEY_F5:
					_save(false)
				KEY_F9:
					perf_enabled=not perf_enabled
					perf_sampler.reset()
					perf_label.visible=perf_enabled
		get_viewport().set_input_as_handled()
		return
	if _portal_modal() or not portal_channel.is_empty():
		if event is InputEventKey and event.pressed and event.physical_keycode==KEY_ESCAPE:
			_cancel_portal_entry()
		get_viewport().set_input_as_handled()
		return
	if touch_enabled and event is InputEventMouse:
		get_viewport().set_input_as_handled()
		return
	if _dialogue_open():
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE,KEY_F]:
			hud.quest_dialogue.close_dialogue()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_M:
		if is_instance_valid(hud):
			hud.toggle_diorama()
		get_viewport().set_input_as_handled()
		return
	if _diorama_open():
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_ESCAPE:
			hud.expanded_map.close_map()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if water_enabled and event.physical_keycode in [KEY_F6,KEY_F7]:
			request_native_water("drain" if event.physical_keycode==KEY_F6 else "pour")
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode==KEY_F9:
			perf_enabled=not perf_enabled
			perf_sampler.reset()
			perf_label.visible=perf_enabled
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode==KEY_F4:
			debug_chrome = not debug_chrome
			get_viewport().set_input_as_handled()
			return
		if event.alt_pressed and event.physical_keycode in [KEY_1,KEY_2,KEY_3]:
			request_skill(event.physical_keycode-KEY_1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_I,KEY_G,KEY_C,KEY_ESCAPE]:
		if is_instance_valid(menu) and (event.physical_keycode != KEY_ESCAPE or menu.visible):
			_cancel_mining()
			if event.physical_keycode == KEY_ESCAPE:
				menu.close_page()
			else:
				menu.open("bag" if event.physical_keycode == KEY_I else "equipment" if event.physical_keycode == KEY_G else "craft")
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(menu) and menu.visible:
		return
	if is_instance_valid(hud) and hud.block_wheel_open():
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE,KEY_TAB]:
			hud.close_block_wheel()
		get_viewport().set_input_as_handled()
		return
	if not touch_enabled and event is InputEventKey and event.pressed and not event.echo and native_combat_ready():
		if event.physical_keycode==KEY_TAB:
			hud.open_block_wheel()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode==KEY_SPACE:
			_request_build_jump()
			get_viewport().set_input_as_handled()
			return
	if not touch_enabled and event is InputEventMouseButton and native_combat_ready():
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			_set_build_mode(true)
			if event.ctrl_pressed:
				_request_build_jump()
			else:
				_place_face(event.position)
			get_viewport().set_input_as_handled()
			return
		if event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			_set_build_mode(false)
	if touch_enabled and event is InputEventScreenTouch:
		if event.pressed and not event.canceled and world_touch_finger<0 and native_combat_ready():
			world_touch_finger=event.index
			world_touch_origin=event.position
			world_touch_elapsed=0.0
			world_touch_held=false
			world_touch_cancelled=false
			_set_touch_aim(event.position)
		elif not event.pressed and event.index==world_touch_finger:
			_end_world_touch(event.position,event.canceled)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_L:
		_toggle_native_torch()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F:
		talk_requested=true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_Q,KEY_H]:
		quick_requested="potion" if event.physical_keycode==KEY_Q else "consumable"
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		if native_combat_ready():
			grave_requested = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if native_combat_ready():
			forage_requested = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F1,KEY_F2,KEY_F3,KEY_F6,KEY_F7]:
		if not active or failed or saving or quitting or recovering_edit or not hop_state.is_empty():
			return
		match event.physical_keycode:
			KEY_F1: _start_craft("axe")
			KEY_F2: _start_craft("pickaxe")
			KEY_F3: _start_craft("iron_ingot")
			KEY_F6: _toggle_tool("axe")
			KEY_F7: _toggle_tool("pickaxe")
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)

func _start_craft(id: String) -> void:
	begin_craft(id)

func begin_craft(id: String) -> bool:
	if admin_travelling():
		return false
	if not RPG_RULES.RECIPES.has(id) or not active or failed or saving or quitting or recovering_edit or not hop_state.is_empty():
		return false
	if not craft_job.is_empty():
		notice = "Finish your current craft"
		return false
	var recipe: Dictionary = RPG_RULES.RECIPES[id]
	if not _near_rpg_station(recipe.station):
		notice = "Move near the "+str(recipe.station)
		return false
	if ledger.rpg_craft_plan(id).is_empty():
		notice = "Missing materials, bag full or tool already owned"
		return false
	_cancel_mining()
	craft_job = {"id":id,"station":recipe.station,"elapsed":0.0,"duration":float(recipe.seconds)}
	notice = "Crafting "+id
	if is_instance_valid(menu):
		menu.on_craft_started()
	return true

func _tick_craft(delta: float) -> void:
	if craft_job.is_empty():
		return
	var station_id: String = craft_job.station
	if not _near_rpg_station(station_id):
		rpg_stations[station_id].set_activity(0.0)
		craft_job.clear()
		notice = "Craft cancelled — moved away"
		_refresh_menu()
		return
	craft_job.elapsed = float(craft_job.elapsed)+delta
	rpg_stations[station_id].set_activity(minf(1.0,float(craft_job.elapsed)/float(craft_job.duration)))
	if float(craft_job.elapsed)<float(craft_job.duration):
		return
	var id: String = craft_job.id
	rpg_stations[station_id].set_activity(0.0)
	craft_job.clear()
	if ledger.rpg_craft_plan(id).is_empty():
		notice = "Craft cancelled — materials or capacity changed"
		_refresh_menu()
		return
	if not ledger.begin_rpg_craft(id,true) or not ledger.finish():
		_fail("Craft journal failed: "+ledger.error)
		return
	_sync_tools()
	notice = "Crafted "+id.replace("_"," ")+" (+8 XP)"
	if is_instance_valid(menu):
		menu.on_craft_completed(id)

func _toggle_tool(item: String) -> void:
	equip_item(item)

func equip_item(item: String) -> bool:
	if admin_travelling():
		return false
	if not RPG_RULES.TOOL_SLOTS.has(item) or not active or failed or saving or quitting or recovering_edit:
		return false
	if int(ledger.rpg_extra.get(item,0)) == 0:
		notice = "Craft this tool first"
		return false
	if not ledger.begin_rpg_equip(item) or not ledger.finish():
		_fail("Equipment journal failed: "+ledger.error)
		return false
	_cancel_mining()
	_sync_tools()
	notice = item.capitalize()+": "+_tool_status(item)
	_refresh_menu()
	return true

func _gather_denial(id: int) -> String:
	if CATALOG.is_ore(id):
		return ""
	return "" if ledger.rpg_can_fit(RPG_RULES.item_id(id),1) else "Bag full — spend or place materials"

func _can_collect_resource(id: int,amount: int) -> bool:
	return ledger.rpg_can_fit(RPG_RULES.item_id(id),amount)

func _on_edit_committed(record: Dictionary,recovered: bool) -> void:
	super._on_edit_committed(record,recovered)
	_refresh_menu()
	if record.get("kind","edit") in ["edit","ore_drop","fall","tree_fell","creator_edit"]:
		_map_invalidate_edit(record)
	if not recovered and record.get("kind","edit")=="edit" and int(record.after)==AIR:
		_on_resource_collected(int(record.before),1)

func _on_resource_collected(id: int,amount: int) -> void:
	_refresh_menu()
	var pop := Label3D.new()
	pop.text = "+%d %s" % [amount,RPG_RULES.item_id(id).replace("_"," ").capitalize()]
	pop.font_size = 37
	pop.pixel_size = 0.005
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.no_depth_test = true
	pop.modulate = Color(0.91,0.83,0.63,0.8)
	pop.outline_size = 7
	add_child(pop)
	pop.global_position = player.global_position+Vector3.UP*1.6
	var tween := create_tween()
	tween.tween_property(pop,"position:y",pop.position.y+0.75,0.95)
	tween.parallel().tween_property(pop,"modulate:a",0.0,0.95)
	tween.finished.connect(pop.queue_free)

func _make_player() -> void:
	# Actual original actor, adapted to the evaluation world's centered
	# capsule and explicit native motion admission. Never run both controllers.
	actor = PLAYER_ACTOR.new()
	player = actor
	player.position = Vector3(0.5,14,0.5)
	add_child(player)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 19.0
	camera.far = 72.0
	camera.position = Vector3(14,18,14)
	player.add_child(camera)
	camera.look_at(player.global_position)
	camera.current = true
	actor.setup(self,null,camera)
	var torch_light_count := LIGHT_BUDGET.apply(actor.torch_mesh,torch_shadow_mode)
	print("NATIVE LIGHT BUDGET torch_shadows=",torch_shadow_mode," lights=",torch_light_count)
	actor.set_physics_process(false)
	for child in player.get_children():
		if child is CollisionShape3D:
			child.position = Vector3.ZERO
			child.shape = CapsuleShape3D.new()
			child.shape.radius = 0.32
			child.shape.height = 1.5
	actor.floor_snap_length = 0.1
	rig = actor.visual
	rig.position.y = -0.75
	rig.scale = Vector3.ONE*0.62
	limbs = [actor.left_arm,actor.right_arm,actor.left_leg,actor.right_leg]
	hand_grip = actor.weapon_grip
	actor.sword_mesh.visible = false
	hand_grip.rotation = Vector3.ZERO
	viewer = ClassDB.instantiate("VoxelViewer") as Node3D
	viewer.set("view_distance",24 if conservative_startup and bool(get_tree().root.get_meta("outpost_native_loading",false)) else _native_view_distance())
	viewer.set("requires_collisions",true)
	viewer.set("requires_visuals",true)
	player.add_child(viewer)
	_show_held("")
	_make_preview()

func _show_held(tool_id: String) -> void:
	if tool_id.is_empty() and is_instance_valid(actor) and (combat_animation>0.0 or actor.whirlwind_remaining>0.0):
		return
	if is_instance_valid(actor) and is_instance_valid(actor.sword_mesh) and is_instance_valid(hand_grip):
		actor.sword_mesh.visible = false
		hand_grip.rotation = Vector3.ZERO
	super._show_held(tool_id)

func _update_preview() -> void:
	if admin_travelling():
		preview.hide()
		return
	if is_instance_valid(creator_editor) and creator_editor.is_open():
		preview.hide()
		return
	if touch_enabled and not touch_has_aim:
		preview.hide()
		return
	if _touch_modal():
		preview.hide()
		return
	super._update_preview()

func _movement_input() -> Vector2:
	if native_application_paused:
		return Vector2.ZERO
	if is_instance_valid(creator_editor) and creator_editor.is_open():
		return Vector2.ZERO
	if not portal_channel.is_empty():
		var toward:Vector3=Vector3(portal_channel.target)-player.global_position
		toward.y=0.0
		if toward.length()<0.42:
			return Vector2.ZERO
		var right:=camera.global_basis.x
		var forward:=camera.global_basis.z
		right.y=0.0
		forward.y=0.0
		var direction:=toward.normalized()
		return Vector2(direction.dot(right.normalized()),direction.dot(forward.normalized()))*minf(0.65,toward.length())
	if _portal_modal() or (is_instance_valid(hud) and hud.block_wheel_open()):
		return Vector2.ZERO
	if _diorama_open() or _dialogue_open() or (is_instance_valid(menu) and menu.visible):
		return Vector2.ZERO
	var keys:=super._movement_input()
	if touch_enabled and is_instance_valid(hud) and is_instance_valid(hud.touch_controls):
		keys=(keys+hud.touch_controls.movement).limit_length()
	# Isometric WASD is diagonal in world coordinates. Snap held bridging
	# movement to the chosen cardinal axis, not just its placement target.
	if _bridge_held() and keys.length()>0.2 and CATALOG.full_support(selected) and not CATALOG.has_gravity(selected):
		var right:=camera.global_basis.x
		var forward:=camera.global_basis.z
		right.y=0.0
		forward.y=0.0
		right=right.normalized()
		forward=forward.normalized()
		var choice:=BUILD_TARGET.forward_cell(Vector3i.ZERO,right*keys.x+forward*keys.y)
		if not choice.is_empty():
			var direction:=Vector3(choice.offset)*minf(1.0,keys.length())
			return Vector2(direction.dot(right),direction.dot(forward))
	return keys

func _movement_speed() -> float:
	return (4.5*0.48 if bag_load()>bag_capacity() else 4.5)*(1.0 if not portal_channel.is_empty() or _bridge_held() else creator_speed)

func _horizontal_impulse(delta: float) -> Vector3:
	if not is_instance_valid(actor):
		return Vector3.ZERO
	var push: Vector3 = actor.knockback_velocity
	actor.knockback_velocity = push.move_toward(Vector3.ZERO,delta*13.0)
	return push

func _mine(delta: float) -> void:
	if _touch_modal():
		_cancel_mining()
		return
	if is_instance_valid(creator_editor) and creator_editor.is_open():
		_cancel_mining()
		return
	if _portal_modal() or not portal_channel.is_empty():
		_cancel_mining()
		return
	if _diorama_open() or _dialogue_open():
		_cancel_mining()
		return
	if whirlwind_ticks>0 or (is_instance_valid(actor) and actor.whirlwind_remaining>0.0):
		return
	if is_instance_valid(menu) and menu.visible:
		_cancel_mining()
		return
	var enemy: Node3D = _enemy_under_cursor()
	if is_instance_valid(enemy):
		mining.reset()
		_attack_enemy(enemy)
		return
	super._mine(delta)

func _refresh_menu() -> void:
	if is_instance_valid(menu) and menu.visible:
		menu.refresh()

func _recipe_by_id(id: String) -> Dictionary:
	for recipe in recipes:
		if recipe.get("id") == id:
			return recipe
	return {}

func closest_station() -> String:
	var best := "workbench"
	var distance := INF
	for id in rpg_stations:
		var d: float = player.global_position.distance_to(rpg_stations[id].global_position)
		if d < distance:
			distance = d
			best = id
	return best

func near_station(id: String) -> bool:
	return _near_rpg_station(id)

func equipped_bag_id() -> String:
	return ledger.rpg_bag()

func equipped_bag_stars() -> int:
	return ledger.rpg_bag_stars()

func bag_load() -> float:
	return RPG_RULES.CARRY.used(inventory,equipped_bag_id(),equipped_bag_stars())

func bag_capacity() -> float:
	return RPG_RULES.CARRY.capacity(equipped_bag_id(),equipped_bag_stars())

func equipment_slot(id: String) -> String:
	return str(RPG_RULES.TOOL_SLOTS.get(id,""))

func is_equipped(id: String) -> bool:
	var slot := equipment_slot(id)
	return not slot.is_empty() and equipment.get(slot,"")==id

func current_weapon_id() -> String:
	return str(equipment.get("weapon","training_blade"))

func character_level() -> int:
	return RPG_RULES.LEVELS.level_for(ledger.rpg_xp)

func owns_unique(id: String) -> bool:
	return RPG_RULES.TOOL_SLOTS.has(id) and int(inventory.get(id,0))>0

func craft_block_reason(id: String) -> String:
	if not RPG_RULES.RECIPES.has(id):
		return "Recipe unavailable"
	if not active or quitting or not hop_state.is_empty():
		return "World not ready"
	if not craft_job.is_empty() or saving or recovering_edit or failed:
		return "Another action is in progress"
	if not near_station(RPG_RULES.RECIPES[id].station):
		return "Move to the correct station"
	if ledger.rpg_craft_plan(id).is_empty():
		return "Missing materials or carry capacity"
	return ""

func can_craft(id: String) -> bool:
	return craft_block_reason(id).is_empty()

func can_discard_item(id: String) -> bool:
	return not is_equipped(id) and id not in ["training_blade","coins","copper","silver","gold","gems"] and int(inventory.get(id,0))>0

func discard_item(id: String,amount: int) -> bool:
	if failed or saving or quitting or recovering_edit or not can_discard_item(id):
		return false
	if not ledger.begin_rpg_discard(id,amount) or not ledger.finish():
		return false
	_sync_tools()
	_refresh_menu()
	return true

func claim_overflow() -> int:
	if failed or saving or quitting or recovering_edit or not ledger.begin_rpg_claim():
		return 0
	var amount: int = ledger.pending.amount
	if not ledger.finish():
		_fail("Overflow claim pending: "+ledger.error)
		return 0
	_refresh_menu()
	return amount

func tombstone_contents(id: String) -> Dictionary:
	return ledger.rpg_graves.get(id,{}).get("contents",{}).duplicate(true)

func take_tombstone_item(id: String,item: String) -> int:
	if not native_combat_ready() or not _grave_in_reach(id):
		return 0
	if not ledger.begin_rpg_grave_take(id,item):
		notice = "No room, item unavailable or already owned"
		return 0
	var amount: int = ledger.pending.amount
	if not ledger.finish():
		_fail("Tombstone recovery pending: "+ledger.error)
		return 0
	_sync_tools()
	notice = "Recovered %d %s" % [amount,item.replace("_"," ")]
	return amount

func healing_for(id: String) -> float:
	return float(RPG_RULES.HEALING.get(id,0.0))

func consume(id: String,_amount: float) -> void:
	if not native_combat_ready() or _diorama_open() or not is_instance_valid(actor):
		return
	if healing_for(id)<=0.0 or int(inventory.get(id,0))<=0 or actor.health>=99.9:
		notice="No healing item available or health already full"
		return
	if not ledger.begin_rpg_consume(id) or not ledger.finish():
		_fail("Consumable transaction failed: "+ledger.error)
		return
	var before: float=actor.health
	actor.health=minf(100.0,actor.health+healing_for(id)+crafting_bonus("ability_power"))
	notice="+%d health · %s"%[roundi(actor.health-before),id.capitalize()]
	_refresh_menu()

func set_quick_consumable(slot: String,id: String) -> bool:
	if not native_combat_ready() or not RPG_RULES.quick_allowed(slot,id) or (not id.is_empty() and int(inventory.get(id,0))<=0):
		return false
	return ledger.begin_rpg_quick(slot,id) and ledger.finish()

func available_quick_consumables(slot: String) -> Array[String]:
	var result: Array[String]=[]
	var options: Array=RPG_RULES.QUICK_POTION if slot=="potion" else RPG_RULES.QUICK_FOOD if slot=="consumable" else []
	for id in options:
		if int(inventory.get(id,0))>0:
			result.append(id)
	return result

func use_quick_consumable(slot: String) -> bool:
	if not native_combat_ready() or _diorama_open() or _dialogue_open() or actor.health>=99.9:
		return false
	var id: String=quick_slots.get(slot,"")
	if not RPG_RULES.quick_allowed(slot,id) or id.is_empty() or int(inventory.get(id,0))<=0:
		var options:=available_quick_consumables(slot)
		if options.is_empty():
			notice="No healing item in this slot"
			return false
		id=options[0]
	var before: float=actor.health
	consume(id,healing_for(id))
	return actor.health>before

func cancel_station_walk() -> void:
	if not craft_job.is_empty():
		var id: String = craft_job.station
		if rpg_stations.has(id):
			rpg_stations[id].set_activity(0.0)
		craft_job.clear()
		_refresh_menu()

func on_player_defeated(at: Vector3) -> void:
	clear_touch_input()
	if _dialogue_open():
		hud.quest_dialogue.close_dialogue()
	if _diorama_open():
		hud.expanded_map.close_map()
	# Commit the inventory transfer before the original actor teleports.
	var anchor: Vector3 = last_safe_position if last_safe_position is Vector3 and at.distance_to(last_safe_position)<8.0 else at
	anchor.y = clampf(anchor.y,-62.0,62.0)
	if not ledger.begin_rpg_death(anchor) or not ledger.finish():
		_fail("Death transaction failed; journal retained: "+ledger.error)
		return
	last_safe_position = null
	restore_attempted = true
	checkpoint_clock = 0.0
	_cancel_mining()
	if is_instance_valid(menu) and menu.visible:
		menu.close_page()
	_sync_tools()
	actor.whirlwind_remaining=0.0
	combat_animation=0.0
	whirlwind_ticks = 0
	skill_requested = -1
	mana = MAX_MANA
	combat_target = null
	cancel_station_walk()
	active = false
	elapsed = 0.0
	player.velocity = Vector3.ZERO
	notice = "Defeated — recover your items from the tombstone (T)"

func _admin_command_ready() -> bool:
	return active and not native_application_paused and not failed and not saving and not quitting and not recovering_edit and hop_state.is_empty()

func admin_travelling()->bool:
	return admin_travel.active()

func native_combat_ready() -> bool:
	return _admin_command_ready() and not admin_travelling()

func native_actor_motion_ready(at: Vector3) -> bool:
	return _probe_motion_admitted(at) and terrain.is_area_meshed(AABB(at-Vector3(1,1,1),Vector3(2,3,2)))

func native_melee_clear(from: Vector3,to: Vector3,exclude: RID) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from,to,1|PROP_LAYER,[exclude,player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Three bounded surface encounters; defeated slots are session-local
# and never refill as the player changes camera or walks away.
func _spawn_surface_wildlife() -> void:
	var planes:=camera.get_frustum()
	var inside:=camera.global_position-camera.global_basis.z*((camera.near+camera.far)*0.5)
	for site:Vector2i in WOLF_SITES:
		if wolves.has(site):
			var resident=wolves[site]
			if is_instance_valid(resident):
				var show_model:=SURFACE_VIEW.intersects(planes,inside,resident.global_position+Vector3.UP*0.6,1.8)
				resident.set_render_awake(show_model)
			continue
		var result:Dictionary=terrain_query.sample_footprint(site,Vector2i.ONE,12,-12,2)
		if result.status!="ground":
			continue
		var at:Vector3=result.center
		var distance:=player.global_position.distance_to(at)
		if distance<5.0 or distance>28.0 or absf(player.global_position.y-at.y)>4.0:
			continue
		if not native_actor_motion_ready(at) or _camp_occupies(Vector3i(at.floor())) or prop_nodes.has(Vector3i(at.floor())):
			continue
		if native_boot_revealed and native_boot_age<30.0:
			BOOT_TRACE.mark("creating surface wolf")
		var body:=SURFACE_WOLF.new()
		add_child(body)
		if not body.setup_wolf(self,player,at+Vector3.UP*0.05):
			# Fail closed rather than respawn the unwanted pig fallback.
			wolves[site]=null
			body.queue_free()
			continue
		wolves[site]=body
		body.set_render_awake(SURFACE_VIEW.intersects(planes,inside,at+Vector3.UP*0.6,1.8))
		if conservative_startup:
			return # At most one rig/animation import per tick.

func _enemy_under_cursor() -> Node3D:
	var screen := _aim_screen()
	var origin := _world_ray_origin(screen)
	var ray := PhysicsRayQueryParameters3D.create(origin,origin+camera.project_ray_normal(screen)*camera.far,1|2|PROP_LAYER,[player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var target = hit.get("collider")
	if is_instance_valid(target) and target.is_in_group("enemies") and target.alive:
		return target
	return null

func crafting_bonus(stat: String) -> float:
	var result := 0.0
	for id in equipment.values():
		result += float(best_craft_rolls.get(id,{}).get("bonuses",{}).get(stat,0))
	return result

func has_crafting_affix(affix: String) -> bool:
	for id in equipment.values():
		if best_craft_rolls.get(id,{}).get("affix","")==affix:
			return true
	return false

func _target_reachable(target, reach: float = 3.4) -> bool:
	if not is_instance_valid(target) or not target.is_in_group("enemies") or not target.alive or not target.has_method("receive_damage"):
		return false
	var at: Vector3 = target.global_position+Vector3.UP*0.55
	return player.global_position.distance_to(at)<=reach and native_melee_clear(player.global_position,at,target.get_rid())

func _closest_combat_enemy(reach: float = 3.4) -> Node3D:
	var chosen: Node3D
	var nearest := INF
	for target in get_tree().get_nodes_in_group("enemies"):
		if _target_reachable(target,reach):
			var d: float = target.global_position.distance_squared_to(player.global_position)
			if d<nearest:
				nearest=d
				chosen=target
	return chosen

func _weapon_damage() -> float:
	var weapon := current_weapon_id()
	var damage := 24.0 if weapon=="iron_blade" else 16.0 if weapon=="spear" else 8.0
	damage += crafting_bonus("damage")
	if has_crafting_affix("Brutal"):
		damage *= 1.08
	if has_crafting_affix("Titanic"):
		damage *= 1.12
	if randf()*100.0<minf(40.0,crafting_bonus("crit_chance")):
		damage *= 1.5
	return damage

func _normal_attack_delay() -> float:
	var speed := crafting_bonus("attack_speed")+(6.0 if has_crafting_affix("Swift") else 0.0)-(8.0 if has_crafting_affix("Titanic") else 0.0)
	return 0.55/maxf(0.65,1.0+speed*0.01)

func _record_mastery(amount: int) -> bool:
	var weapon := current_weapon_id()
	if not ledger.begin_rpg_mastery(weapon,amount) or not ledger.finish():
		_fail("Mastery journal failed: "+ledger.error)
		return false
	hud.set_trained_skill(weapon,int(ledger.rpg_weapon_mastery.get(weapon,0)))
	return true

func _swing_at(target) -> void:
	held_tool = ""
	_show_held("hand")
	actor.set_weapon(current_weapon_id())
	actor.sword_mesh.visible = true
	if is_instance_valid(target):
		var facing: Vector3 = target.global_position-player.global_position
		rig.rotation.y = atan2(-facing.x,-facing.z)
		combat_target = target
	actor.swing()
	combat_animation = 0.86

func _damage_enemy(target, damage: float) -> void:
	if not is_instance_valid(target) or not target.alive:
		return
	var vulnerable: bool = float(target.get_meta("native_armor_break_until",0.0))>combat_clock
	target.receive_damage(damage*(1.0+RPG_RULES.LEVELS.ARMOR_BREAK_BONUS if vulnerable else 1.0))
	if has_crafting_affix("Vampiric"):
		actor.health = minf(100.0,actor.health+2.0)
	if is_instance_valid(target):
		actor.show_weapon_hit_effect(target.global_position)

func _attack_enemy(target) -> void:
	if not native_combat_ready() or attack_cooldown>0.0 or not _target_reachable(target):
		return
	if not _record_mastery(12):
		return
	attack_cooldown = _normal_attack_delay()
	_swing_at(target)
	_damage_enemy(target,_weapon_damage())

func mana_limit() -> float:
	return MAX_MANA

func unlocked_skill_slots() -> int:
	return RPG_RULES.LEVELS.available_skill_slots(int(ledger.rpg_weapon_mastery.get(current_weapon_id(),0)))

func request_skill(slot: int) -> void:
	if native_combat_ready() and not _dialogue_open() and not _diorama_open() and not (is_instance_valid(menu) and menu.visible):
		skill_requested = slot

func _use_native_skill(slot: int) -> bool:
	if not native_combat_ready() or _dialogue_open() or _diorama_open() or (is_instance_valid(menu) and menu.visible) or slot<0 or slot>=unlocked_skill_slots() or attack_cooldown>0.0:
		return false
	var skill: String = RPG_RULES.LEVELS.skill_for_slot(slot)
	var cost := 6.0+3.0*slot
	if mana<cost or float(skill_cooldowns.get(skill,0.0))>0.0:
		notice = "Ability recovering or not enough mana"
		return false
	var target = combat_target if _target_reachable(combat_target) else _closest_combat_enemy()
	if skill=="whirlwind":
		target = _closest_combat_enemy(RPG_RULES.LEVELS.WHIRLWIND_RADIUS)
	if not is_instance_valid(target):
		notice = "No reachable enemy"
		return false
	if not _record_mastery(18):
		return false
	mana -= cost
	skill_cooldowns[skill] = RPG_RULES.LEVELS.cooldown_for_skill(skill)
	var damage := _weapon_damage()*RPG_RULES.LEVELS.multiplier_for_skill(skill)
	_swing_at(target)
	if skill=="whirlwind":
		attack_cooldown = RPG_RULES.LEVELS.WHIRLWIND_DURATION
		whirlwind_ticks = 2
		whirlwind_clock = 0.3
		whirlwind_damage = damage*0.40
		actor.play_whirlwind()
		_whirlwind_tick()
	else:
		attack_cooldown = _normal_attack_delay()
		_damage_enemy(target,damage)
		if skill=="armor_break" and is_instance_valid(target) and target.alive:
			target.set_meta("native_armor_break_until",combat_clock+RPG_RULES.LEVELS.ARMOR_BREAK_SECONDS)
	return true

func _whirlwind_tick() -> void:
	for target in get_tree().get_nodes_in_group("enemies"):
		if _target_reachable(target,RPG_RULES.LEVELS.WHIRLWIND_RADIUS):
			_damage_enemy(target,whirlwind_damage)
			if failed:
				return

func _tick_skills(delta: float) -> void:
	combat_clock += delta
	mana = minf(MAX_MANA,mana+2.5*delta)
	for skill in skill_cooldowns:
		skill_cooldowns[skill] = maxf(0.0,float(skill_cooldowns[skill])-delta)
	if is_instance_valid(menu) and menu.visible:
		whirlwind_ticks=0
	if whirlwind_ticks>0:
		whirlwind_clock -= delta
		if whirlwind_clock<=0.0:
			whirlwind_ticks -= 1
			whirlwind_clock += 0.3
			_whirlwind_tick()

func target_for_hud() -> Node3D:
	if is_instance_valid(combat_target) and combat_target.alive and combat_target.global_position.distance_to(player.global_position)<12.0:
		return combat_target
	return null

func target_frame_data(target: Node3D) -> Dictionary:
	if not is_instance_valid(target) or not target.alive:
		return {}
	var raw = target.get("hp")
	var maximum = target.get("max_hp")
	if not (raw is float or raw is int) or not (maximum is float or maximum is int):
		return {}
	var caption := str(target.get("map_label")) if "map_label" in target else "Enemy"
	var affixes: Array = []
	if float(target.get_meta("native_armor_break_until",0.0))>combat_clock:
		affixes.append({"text":"Armour Broken","color":Color("#e2b36a")})
	return {"id":target.get_instance_id(),"name":caption,"hp":raw,"max_hp":maximum,"rank":"","accent":Color("#907e71"),"name_color":Color("#f8ecdb"),"affixes":affixes}

func on_enemy_killed(_kind: String = "wolf") -> void:
	if not ledger.begin_rpg_kill() or not ledger.finish():
		_fail("Combat reward journal failed: "+ledger.error)
		return
	notice = "Enemy defeated — +12 XP, hide and coins"
	_refresh_menu()

# Plant identity is the original X/Z grid address, independent of later
# terrain edits. Validate actual native grass/support before presentation.
func _plant_root(site: Vector2i) -> Dictionary:
	var info: Vector3i = settlement_profile.column(site.x,site.y)
	if info.y!=CATALOG.GRASS:
		return {}
	var root := Vector3i(site.x,info.x,site.y)
	if absf(player.global_position.y-root.y)>5.0 or not _root_available(root):
		return {}
	var support: Dictionary = terrain_query.sample_cell(root+Vector3i.DOWN)
	if support.id!=CATALOG.GRASS or _gravity_obstructed(root) or prop_nodes.has(root):
		return {}
	return {"root":root,"kind":RPG_RULES.plant_kind(site)}

func _update_plants() -> void:
	for site in plants.keys():
		var node: Node3D = plants[site]
		if player.global_position.distance_to(node.global_position)>PLANT_RETAIN or ledger.rpg_harvested_plants.has(site) or _plant_root(site).is_empty():
			node.queue_free()
			plants.erase(site)
	if player.global_position.y < -17.0:
		return
	var center := Vector2i(floori(player.global_position.x/4.0),floori(player.global_position.z/4.0))
	var candidates: Array[Vector2i] = []
	for z in range(-5,6):
		for x in range(-5,6):
			for offset in [Vector2i(2,2),Vector2i.ZERO]:
				var site := (center+Vector2i(x,z))*4+Vector2i(offset)
				var at := Vector2(site)
				if at.length()<7.0 or at.distance_to(Vector2(player.global_position.x,player.global_position.z))>PLANT_RADIUS or plants.has(site) or ledger.rpg_harvested_plants.has(site):
					continue
				candidates.append(site)
	candidates.sort_custom(func(a:Vector2i,b:Vector2i)->bool: return Vector2(a).distance_squared_to(Vector2(player.global_position.x,player.global_position.z))<Vector2(b).distance_squared_to(Vector2(player.global_position.x,player.global_position.z)))
	var spawned := 0
	for site in candidates:
		if plants.size()>=PLANT_LIMIT or spawned>=4:
			break
		var desc := _plant_root(site)
		if desc.is_empty():
			continue
		var node := Node3D.new()
		node.name = str(desc.kind).capitalize()+"Patch"
		if desc.kind in ["fiber","berries","herbs"]:
			var art: MeshInstance3D = PROPS.bush(desc.kind=="berries")
			art.scale = Vector3.ONE*0.62
			node.add_child(art)
		elif desc.kind=="mushrooms":
			for i in range(3):
				for part in [Vector3(0.12,0.25,0.12),Vector3(0.32,0.14,0.32)]:
					var piece:=MeshInstance3D.new()
					var box:=BoxMesh.new()
					box.size=part
					piece.mesh=box
					var material:=StandardMaterial3D.new()
					material.albedo_color=Color("#c77859") if part.x>0.2 else Color("#ddc9a3")
					piece.material_override=material
					piece.position=Vector3((i-1)*0.25,0.30 if part.x>0.2 else 0.125,sin(i*2.0)*0.2)
					node.add_child(piece)
		else:
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.12,0.95,0.12)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#a6b367")
			for i in range(5):
				var blade := MeshInstance3D.new()
				blade.mesh = mesh
				blade.material_override = mat
				blade.position = Vector3((i-2)*0.14,0.48,sin(i*2.3)*0.22)
				blade.rotation.z = (i-2)*0.09
				node.add_child(blade)
		add_child(node)
		node.global_position = Vector3(desc.root)+Vector3(0.5,0,0.5)
		plants[site] = node
		spawned += 1

func _forage_nearest() -> void:
	if not native_combat_ready() or (is_instance_valid(menu) and menu.visible):
		return
	var chosen := Vector2i.ZERO
	var distance := 2.8
	var found := false
	for site in plants:
		var node: Node3D = plants[site]
		var at := node.global_position+Vector3.UP*0.45
		var d := player.global_position.distance_to(at)
		if d<distance and not _plant_root(site).is_empty() and native_melee_clear(player.global_position,at,player.get_rid()):
			chosen = site
			distance = d
			found = true
	if not found:
		notice = "No reachable forage"
		return
	var item := RPG_RULES.plant_kind(chosen)
	if not ledger.rpg_can_fit(item,RPG_RULES.plant_amount()) or int(inventory.get(item,0))+RPG_RULES.plant_amount()>LEDGER.STACK_LIMIT:
		notice = "Bag full — plant remains available"
		return
	if not ledger.begin_rpg_plant(chosen) or not ledger.finish():
		_fail("Plant journal failed: "+ledger.error)
		return
	plants[chosen].queue_free()
	plants.erase(chosen)
	actor.gather_swing("fiber")
	notice = "+%d %s" % [RPG_RULES.plant_amount(),item.capitalize()]
	_refresh_menu()

func _safe_player_position(at: Vector3) -> bool:
	if not native_actor_motion_ready(at):
		return false
	var ray := PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*1.1,1,[player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<0.65 or absf(at.y-float(hit.position.y)-0.8)>0.22:
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius=0.30
	capsule.height=1.44
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape=capsule
	query.transform=Transform3D(Basis.IDENTITY,at)
	query.collision_mask=1|PROP_LAYER
	query.exclude=[player.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _restore_player(delta: float) -> bool:
	var at: Vector3 = ledger.rpg_position
	viewer.global_position=at
	restore_elapsed += delta
	if _safe_player_position(at):
		player.global_position=at
		viewer.position=Vector3.ZERO
		player.velocity=Vector3.ZERO
		last_safe_position=at
		active=true
		restore_attempted=true
		notice="Restored saved position"
		return true
	if restore_elapsed>=20.0 or (restore_elapsed>=2.0 and native_actor_motion_ready(at)):
		# A saved floor may have been destroyed since the last checkpoint.
		# Never place a capsule inside an obstructed or unsupported cell.
		viewer.position=Vector3.ZERO
		restore_attempted=true
		elapsed=0.0
		notice="Saved position unavailable; returning to camp"
		return false
	return true

func _tick_player_checkpoint(delta: float) -> void:
	checkpoint_clock+=delta
	safe_sample_clock+=delta
	if safe_sample_clock>=0.20:
		safe_sample_clock=0.0
		if player.is_on_floor() and _safe_player_position(player.global_position):
			last_safe_position=player.global_position
	if checkpoint_clock>=30.0:
		checkpoint_clock=0.0
		_commit_player_position()

func _commit_player_position() -> void:
	if admin_travelling():
		return
	if not active or failed or recovering_edit or saving or not ledger.pending.is_empty() or not last_safe_position is Vector3:
		return
	var at: Vector3=last_safe_position
	if ledger.rpg_position is Vector3 and at.distance_to(ledger.rpg_position)<0.15:
		return
	if not ledger.begin_rpg_position(at) or not ledger.finish():
		_fail("Player position checkpoint failed: "+ledger.error)

func _save(exit_after: bool) -> void:
	if _portal_modal() or not portal_channel.is_empty():
		_cancel_portal_entry()
	# Terrain edits already own pending.bin; their completion must not
	# interleave with position writes. A normal manual/exit save may checkpoint.
	if ledger.pending.is_empty():
		_commit_player_position()
		_flush_exploration_map()
	super._save(exit_after)

func _grave_in_reach(id: String) -> bool:
	if not grave_nodes.has(id) or not ledger.rpg_graves.has(id):
		return false
	var node: Node3D=grave_nodes[id]
	return player.global_position.distance_to(node.global_position+Vector3.UP*0.6)<=3.0 and native_melee_clear(player.global_position,node.global_position+Vector3.UP*0.6,player.get_rid())

func _update_graves() -> void:
	for id in grave_nodes.keys():
		var node: Node3D=grave_nodes[id]
		if not ledger.rpg_graves.has(id) or node.global_position.distance_to(player.global_position)>34.0:
			node.queue_free()
			grave_nodes.erase(id)
	for id in ledger.rpg_graves:
		if grave_nodes.has(id) or grave_nodes.size()>=16:
			continue
		var at: Vector3=ledger.rpg_graves[id].position
		if at.distance_to(player.global_position)>28.0 or not native_actor_motion_ready(at):
			continue
		var art := Node3D.new()
		var stone := StandardMaterial3D.new()
		stone.albedo_color=Color("#555864")
		for part in [Vector3(1.0,0.22,0.76),Vector3(0.7,0.95,0.22)]:
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size=part
			mesh.mesh=box
			mesh.material_override=stone
			mesh.position.y=0.11 if part.y<0.3 else 0.65
			art.add_child(mesh)
		var title := Label3D.new()
		title.text="Your Tombstone • T"
		title.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		title.font_size=32
		title.pixel_size=0.006
		title.position.y=1.3
		art.add_child(title)
		add_child(art)
		art.global_position=at-Vector3.UP*0.8
		grave_nodes[id]=art

func _open_nearby_grave() -> void:
	var nearest := ""
	var distance := INF
	for id in grave_nodes:
		if not _grave_in_reach(id):
			continue
		var d: float=player.global_position.distance_to(grave_nodes[id].global_position)
		if d<distance:
			distance=d
			nearest=id
	if nearest.is_empty():
		notice="No reachable tombstone"
		return
	_cancel_mining()
	menu.open_storage("Your Tombstone",tombstone_contents(nearest),nearest)

func map_is_underground(cell: Vector3i) -> bool:
	# Classify relative to the natural local surface, not a global height
	# threshold or the city's projected polygon. A deep city remains
	# underground even if its chamber roof is many blocks above the player.
	var ground: Vector3i=settlement_profile.column(cell.x,cell.z)
	return cell.y < ground.x-3

func _map_visible_floor(cell: Vector3i,id: int) -> bool:
	var target:=Vector3(cell)+Vector3(0.5,CATALOG.surface_height(id,0.5,0.5)+0.6,0.5)
	var eye:=player.global_position+Vector3.UP*0.55
	if map_is_underground(cell):
		if not native_torch_on:
			return false
		if is_instance_valid(actor.torch_light):
			eye=actor.torch_light.global_position
			if eye.distance_to(target)>minf(5.0,actor.torch_light.omni_range):
				return false
	var ray:=PhysicsRayQueryParameters3D.create(eye,target,1|PROP_LAYER,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _map_value(cell: Vector3i) -> int:
	return int(map_changes.get(cell,ledger.rpg_explored.get(cell,0)))

func _map_set(cell: Vector3i,value: int) -> void:
	if _map_value(cell)==value:
		return
	map_revision+=1
	if value==int(ledger.rpg_explored.get(cell,0)):
		map_changes.erase(cell)
	else:
		map_changes[cell]=value

func _tick_exploration_map(delta: float) -> void:
	if map_sampler==null:
		return
	map_sample_clock+=delta
	map_flush_clock+=delta
	if map_sample_clock>=0.30:
		map_sample_clock=0.0
		_update_native_torch()
		var at:=player.global_position
		var ray:=PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*1.6,1,[player.get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.normal.y>0.5:
			var start:=Vector3i((Vector3(hit.position)-Vector3.UP*0.025).floor())
			if not map_is_underground(start) or native_torch_on:
				var discovered: Dictionary=map_sampler.discover(start,_map_visible_floor,map_is_underground)
				for tile in discovered:
					_map_set(tile,discovered[tile])
	if map_flush_clock>=10.0 or map_changes.size()>=256:
		map_flush_clock=0.0
		_flush_exploration_map()

func _flush_exploration_map() -> void:
	if failed or recovering_edit or saving or not ledger.pending.is_empty():
		return
	while not map_changes.is_empty():
		var batch: Dictionary={}
		for tile in map_changes:
			batch[tile]=map_changes[tile]
			if batch.size()>=256:
				break
		if not ledger.begin_rpg_map(batch) or not ledger.finish():
			_fail("Exploration checkpoint failed: "+ledger.error)
			return
		for tile in batch:
			map_changes.erase(tile)

func _map_invalidate_edit(record: Dictionary) -> void:
	map_revision+=1
	# Existing known cells are removed when the edited floor/clearance
	# changes. Newly excavated cells reveal only through local discovery.
	var edited: Array[Vector3i]=[record.cell]
	if record.get("kind","")=="fall":
		edited.append(record.destination)
	if record.get("kind","") in ["tree_fell","creator_edit"]:
		for entry in record.cells:
			edited.append(entry.cell)
	for cell in edited:
		for y in range(3):
			var tile:=cell-Vector3i.UP*y
			if _map_value(tile)!=0:
				_map_set(tile,0)

func _diorama_open() -> bool:
	return is_instance_valid(hud) and hud.map_open()

func _dialogue_open() -> bool:
	return is_instance_valid(hud) and hud.dialogue_open()

func _spawn_quartermaster() -> void:
	if is_instance_valid(quartermaster) or not rpg_stations.has("workbench") or not native_combat_ready():
		return
	for origin in GUIDE_SITES:
		var site: Dictionary=terrain_query.sample_footprint(origin,Vector2i(1,1),12,-12,3)
		if site.status!="ground":
			continue
		var reserved: AABB=site.protected
		var blocked:=false
		for area in camp_protected:
			if area.intersects(reserved):
				blocked=true
				break
		if blocked or reserved.intersects(AABB(player.global_position-Vector3(0.36,0.76,0.36),Vector3(0.72,1.52,0.72))):
			continue
		quartermaster=QUARTERMASTER.new()
		quartermaster.name="CampQuartermaster"
		add_child(quartermaster)
		quartermaster.global_position=site.center
		quartermaster.setup(player)
		camp_protected.append(reserved)
		_update_quartermaster_status()
		return

func _quartermaster_reachable() -> bool:
	if not native_combat_ready() or not is_instance_valid(quartermaster):
		return false
	var target:=quartermaster.global_position+Vector3.UP*0.75
	return player.global_position.distance_to(target)<=3.6 and native_melee_clear(player.global_position,target,player.get_rid())

func _talk_quartermaster() -> void:
	if _diorama_open() or (is_instance_valid(menu) and menu.visible):
		return
	if not _quartermaster_reachable():
		notice="Move closer to the quartermaster"
		return
	hud.open_quest_dialogue()

func apply_starter_quest(action: String) -> bool:
	if not _dialogue_open() or not _quartermaster_reachable():
		return false
	if not ledger.begin_rpg_starter_quest(action):
		return false
	if not ledger.finish():
		_fail("Quest transaction failed: "+ledger.error)
		return false
	notice="Quest accepted" if action=="accept" else "Quest complete · +20 XP · +10 coins"
	_update_quartermaster_status()
	_refresh_menu()
	return true

func _update_quartermaster_status() -> void:
	if is_instance_valid(quartermaster):
		var status:=0 if ledger.rpg_starter_stage==0 else 2 if ledger.rpg_starter_stage==1 and ledger.starter_quest_ready() else 1
		quartermaster.update_quest(status)

func _touch_modal() -> bool:
	return (is_instance_valid(hud) and hud.block_wheel_open()) or _portal_modal() or not portal_channel.is_empty() or _diorama_open() or _dialogue_open() or (is_instance_valid(menu) and menu.visible)

func _set_touch_aim(at: Vector2) -> void:
	touch_aim=at
	touch_has_aim=true
	if is_instance_valid(hud) and is_instance_valid(hud.touch_controls):
		hud.touch_controls.set_aim(at)

func _aim_screen() -> Vector2:
	return touch_aim if touch_enabled and touch_has_aim else super._aim_screen()

func _mining_input_held() -> bool:
	return touch_mine_held if touch_enabled else super._mining_input_held()

func _edge_guard_enabled() -> bool:
	return touch_edge_guard or _bridge_held() or bridge_target_cell!=null or super._edge_guard_enabled()

func clear_touch_input() -> void:
	native_water_action=""
	touch_actions.clear()
	touch_place_screen=null
	world_touch_finger=-1
	world_touch_held=false
	world_touch_cancelled=false
	world_touch_elapsed=0.0
	touch_has_aim=false
	touch_mine_held=false
	if is_instance_valid(hud) and is_instance_valid(hud.touch_controls):
		hud.touch_controls.reset()
	if mining!=null and is_instance_valid(rig):
		_cancel_mining()

func touch_mining(held: bool) -> void:
	touch_mine_held=held and touch_has_aim and not _touch_modal() and native_combat_ready() and not build_mode
	if touch_mine_held:
		mining_armed=true
	else:
		_cancel_mining()

func queue_touch_action(action: String) -> void:
	if touch_enabled and native_combat_ready() and not _touch_modal() and touch_actions.size()<8:
		touch_actions.append(action)

func _tick_touch_actions() -> void:
	if not native_combat_ready() or _touch_modal():
		touch_actions.clear()
		touch_place_screen=null
		touch_mine_held=false
		return
	if touch_mine_held and not build_mode:
		mining_armed=true
	if touch_place_screen!=null:
		var at:Vector2=touch_place_screen
		touch_place_screen=null
		if build_mode:
			_place_face(at)
			if saving:
				return
	if touch_actions.is_empty():
		return
	var action: String=touch_actions.pop_front()
	match action:
		"place":
			_set_build_mode(true)
		"break":
			_set_build_mode(false)
		"jump":
			_request_build_jump()
		"interact":
			if _try_nearby_hub_portal():
				return
			if _quartermaster_reachable():
				_talk_quartermaster()
			else:
				for id in grave_nodes:
					if _grave_in_reach(id):
						_open_nearby_grave()
						return
				_forage_nearest()
		"material":
			hud.open_block_wheel()
		"shape":
			if CATALOG.material_id(selected) in [STONE,WOOD]:
				build_form="ramp" if build_form=="cube" else "slab" if build_form=="ramp" else "cube"
				_refresh_selection()
		"rotate":
			if build_form=="ramp":
				build_rotation=posmod(build_rotation+1,4)
				_refresh_selection()
		"edge":
			touch_edge_guard=not touch_edge_guard
			notice="Bridge edge guard on" if touch_edge_guard else "Bridge edge guard off"
		"torch":
			_toggle_native_torch()
		"save":
			_cancel_mining()
			_save(false)

func _toggle_native_torch() -> void:
	if not native_combat_ready() or not is_instance_valid(actor):
		return
	native_torch_auto=false
	native_torch_on=not native_torch_on
	actor.set_torch(native_torch_on)
	notice="Torch lit" if native_torch_on else "Torch extinguished"

func _update_native_torch() -> void:
	if not native_torch_auto or not is_instance_valid(actor):
		return
	var below:=map_is_underground(Vector3i((player.global_position-Vector3.UP*0.825).floor()))
	if below!=native_torch_on:
		native_torch_on=below
		actor.set_torch(below)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED:
		native_application_paused=true
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		native_application_paused=false
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_OUT] and touch_enabled and is_instance_valid(hud):
		# Android can consume finger releases during activity transitions.
		# Never replay an old placement, mining hold or joystick movement.
		clear_touch_input()
	if native_boot_revealed and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED]:
		BOOT_TRACE.mark("application paused" if native_application_paused else "application resumed")
	if (_portal_modal() or not portal_channel.is_empty()) and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_WM_CLOSE_REQUEST]:
		_cancel_portal_entry()
		if what==NOTIFICATION_WM_GO_BACK_REQUEST:
			return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and touch_enabled:
		if bool(get_tree().root.get_meta("outpost_native_loading",false)):
			return
		if is_instance_valid(hud) and hud.block_wheel_open():
			hud.close_block_wheel()
		elif _dialogue_open():
			hud.quest_dialogue.close_dialogue()
		elif _diorama_open():
			hud.expanded_map.close_map()
		elif is_instance_valid(menu) and menu.visible:
			menu.close_page()
		elif native_combat_ready():
			clear_touch_input()
			notice="Saving your world..."
			_save(false)
		return
	super._notification(what)

func _tick_perf(delta: float) -> void:
	if not perf_enabled or not is_instance_valid(perf_label):
		return
	if not perf_sampler.sample(delta):
		return
	var stats: Dictionary=perf_sampler.summary()
	var draw_calls:=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives:=int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var process_ms:=Performance.get_monitor(Performance.TIME_PROCESS)*1000.0
	var physics_ms:=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
	var memory_mb:=Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0
	var at: Vector3=player.global_position
	var map_builds: int=hud.exploration_minimap.relief_builds if is_instance_valid(hud) else 0
	var line: String="NATIVE PERF %s | %s | n=%d p50=%.2f p95=%.2f p99=%.2f max=%.2f ms | CPU %.2f physics %.2f | draws=%d primitives=%d RAM=%.1f MiB | nodes=%d | map_builds=%d" % [
		RenderingServer.get_current_rendering_method(),str(at.snapped(Vector3.ONE)),stats.n,stats.p50,stats.p95,stats.p99,stats.max,process_ms,physics_ms,draw_calls,primitives,memory_mb,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),map_builds]
	print(line)
	var viewport := get_viewport()
	var light_stats := LIGHT_BUDGET.stats(actor.torch_mesh)
	print("NATIVE RENDER PASSES ",JSON.stringify({
		"visible_draws":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"visible_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_draws":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"torch_on":native_torch_on,"torch_shadow_mode":torch_shadow_mode,"torch":light_stats}))
	perf_label.text="FRAME p50 %.1f / p95 %.1f / p99 %.1f ms\nCPU %.1f | PHYS %.1f | DRAW %d | RAM %.0f MiB"%[stats.p50,stats.p95,stats.p99,process_ms,physics_ms,draw_calls,memory_mb]
	if native_water!=null:
		print("NATIVE WATER ",JSON.stringify({"units":native_water.total,"cells":native_water.levels.size(),"visits":native_water_visits,"moved":native_water_moved,"mesh_builds":native_water_surface.builds,"peak_tick_usec":native_water_peak_usec}))
	if is_instance_valid(native_lod):
		print("NATIVE DISTANT LOD ",JSON.stringify(native_lod.stats()))
	if terrain.has_method("get_statistics"):
		print("NATIVE STREAM radius=",_native_view_distance()," ",terrain.call("get_statistics"))

# Explicit profiling presets only. 40 keeps a margin beyond the 32-block
# city retirement radius; collision admission remains authoritative.
func _native_view_distance() -> int:
	if OS.has_feature("mobile") or "--native-low-memory" in OS.get_cmdline_user_args():
		return 32
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--native-view-distance="):
			var value:=arg.get_slice("=",1)
			if value in ["40","48","64"]:
				return int(value)
	return VIEW_DISTANCE


# Live native water: a bounded overlay over the existing physical world.
# Never write a fluid ID to SQLite, grant inventory, or authorize movement.
func _water_space(cell: Vector3i) -> int:
	if cell.y< -63 or cell.y>=63 or absi(cell.x)>=1048576 or absi(cell.z)>=1048576:
		return 0
	var sample: Dictionary=terrain_query.sample_cell(cell)
	if sample.status!="loaded":
		return -1
	if sample.solid or _camp_occupies(cell):
		return 0
	# Conservatively retain space occupied by live prop tree trunks.
	for root: Vector3i in prop_nodes:
		if cell.x==root.x and cell.z==root.z and cell.y>=root.y-1 and cell.y<root.y+3:
			return 0
	return 1

func _native_water_amount(cell: Vector3i) -> int:
	return native_water.amount(cell) if native_water!=null else 0

func _placement_error(cell: Vector3i,id: int) -> String:
	if _native_water_amount(cell)>0:
		return "Drain water before placing a block"
	return super._placement_error(cell,id)

func _hop_error(cell: Vector3i,id: int) -> String:
	if _native_water_amount(cell)>0:
		return "Drain water before placing a block"
	return super._hop_error(cell,id)

func _gravity_obstructed(cell: Vector3i) -> bool:
	return _native_water_amount(cell)>0 or super._gravity_obstructed(cell)

func request_native_water(action: String) -> void:
	if native_water!=null and native_combat_ready() and not _touch_modal() and action in ["pour","drain"]:
		native_water_action=action

func _pour_native_water(cell: Vector3i) -> bool:
	if native_water==null or not native_combat_ready() or _touch_modal() or not _in_reach(cell):
		return false
	return native_water.inject(cell,NATIVE_WATER_FLOW.CAPACITY-native_water.amount(cell),_water_space)

func _tick_native_water(delta: float) -> void:
	if native_water==null or not is_instance_valid(native_water_surface):
		return
	if _touch_modal():
		native_water_action=""
	if not native_water_action.is_empty():
		var action:=native_water_action
		native_water_action=""
		if action=="drain":
			native_water.clear()
			native_water_surface.refresh(native_water.levels,_water_space)
			notice="Session water drained"
		elif touch_enabled and not touch_has_aim:
			notice="Tap a nearby block before pouring"
		else:
			var target = _target(_aim_screen())
			if target!=null and _pour_native_water(target.previous_position):
				notice="Water poured"
			else:
				notice="No nearby empty pour cell or water budget reached"
	native_water_clock+=delta
	if native_water_clock<0.15:
		return
	native_water_clock=0.0
	if native_water.levels.is_empty() and native_water_surface.visible_levels.is_empty():
		return
	var started:=Time.get_ticks_usec()
	var result:=native_water.step(_water_space)
	native_water_visits=int(result.visits)
	native_water_moved=int(result.moved)
	native_water_surface.refresh(native_water.levels,_water_space)
	native_water_peak_usec=maxi(native_water_peak_usec,Time.get_ticks_usec()-started)

func _portal_city_available() -> bool:
	return false

func _tick_hub_portals(delta:float) -> void:
	hub_portal_clock+=delta
	if hub_portal_clock<0.25:
		return
	hub_portal_clock=0.0
	for row:Dictionary in PORTAL_REGISTRY.DESTINATIONS:
		var id:String=row.id
		var p:Vector3i=row.center
		var distance:=player.global_position.distance_to(Vector3(p)+Vector3(0.5,1.0,0.5))
		if distance>24.0:
			if hub_portals.has(id):
				hub_portals[id].hide()
				hub_portals[id].queue_free()
				hub_portals.erase(id)
			continue
		if not hub_portals.has(id):
			var half:=PORTAL_REGISTRY.half_width(row)
			var top:=PORTAL_REGISTRY.roof(row)
			if not terrain.is_area_meshed(AABB(Vector3(p-Vector3i(half,1,1)),Vector3(half*2+1,top+2,3))):
				continue
			var node:=Node3D.new()
			node.name="Portal_"+id
			add_child(node)
			node.position=Vector3(p)+Vector3(0.5,0,0.5)
			var unlocked:=PORTAL_REGISTRY.available(row,_portal_city_available())
			var art:=PORTAL_ART.new()
			node.add_child(art)
			_boot_mark("publishing portal "+id)
			art.setup(row,unlocked,conservative_startup)
			var title:=Label3D.new()
			title.name="PortalTitle"
			title.text=String(row.title)+("\nUSE / F" if unlocked else "\nLOCKED")
			title.font_size=32
			title.pixel_size=0.006
			title.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			node.add_child(title)
			title.position.y=float(top)+1.45
			hub_portals[id]=node
			if conservative_startup:
				return # One gate per scheduler tick.
		hub_portals[id].visible=distance<20.0

func _try_nearby_hub_portal() -> bool:
	if not hub_enabled or not native_combat_ready() or _touch_modal():
		return false
	var nearest:Dictionary={}
	var best:=3.2
	for row:Dictionary in PORTAL_REGISTRY.DESTINATIONS:
		if not hub_portals.has(row.id):
			continue
		var at:=Vector3(row.center)+Vector3(0.5,0.8,0.5)
		var distance:=player.global_position.distance_to(at)
		if distance<best and native_melee_clear(player.global_position,at,player.get_rid()):
			best=distance
			nearest=row
	if nearest.is_empty():
		return false
	clear_touch_input()
	if not is_instance_valid(portal_panel):
		portal_panel=PORTAL_PANEL.new()
		hud.root.add_child(portal_panel)
		portal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		portal_panel.confirmed.connect(_confirm_portal_entry)
		portal_panel.cancelled.connect(_cancel_portal_entry)
	portal_panel.show_destination(nearest,PORTAL_REGISTRY.available(nearest,_portal_city_available()))
	return true

func _portal_modal()->bool:
	return is_instance_valid(portal_panel) and portal_panel.visible

func _confirm_portal_entry(id:String)->void:
	if not _portal_modal() or portal_panel.selected_id!=id or not native_combat_ready() or not ledger.pending.is_empty():
		return
	var row:=PORTAL_REGISTRY.by_id(id)
	if not PORTAL_REGISTRY.available(row,_portal_city_available()):
		return
	var center:=Vector3(row.center)+Vector3(0.5,0.8,0.5)
	if player.global_position.distance_to(center)>=3.2 or not native_melee_clear(player.global_position,center,player.get_rid()):
		_cancel_portal_entry()
		notice="Move closer to the portal"
		return
	portal_panel.hide()
	clear_touch_input()
	# Use the native movement controller and collision admission for
	# the approach. No tween may push a capsule through a solid voxel.
	var target:=center+Vector3.BACK*0.72
	portal_channel={"id":id,"target":target,"elapsed":0.0,"hold":0.0,"health":float(actor.health)}
	portal_fx=PORTAL_FX.new()
	player.add_child(portal_fx)
	portal_fx.setup(rig)
	notice="Channeling portal..."

func _cancel_portal_entry()->void:
	if is_instance_valid(portal_panel):
		portal_panel.hide()
	portal_channel.clear()
	if is_instance_valid(portal_fx):
		portal_fx.restore()
		portal_fx.queue_free()
		portal_fx=null

func _tick_portal_channel(delta:float)->void:
	if portal_channel.is_empty():
		return
	portal_channel.elapsed=float(portal_channel.elapsed)+delta
	if not native_combat_ready() or not ledger.pending.is_empty() or actor.health<float(portal_channel.health) or float(portal_channel.elapsed)>4.0:
		_cancel_portal_entry()
		notice="Portal channel interrupted"
		return
	var target:Vector3=portal_channel.target
	var offset:=target-player.global_position
	offset.y=0.0
	if offset.length()>0.48 or not player.is_on_floor():
		portal_channel.hold=0.0
		return
	portal_channel.hold=float(portal_channel.hold)+delta
	if float(portal_channel.hold)<0.65:
		return
	var id:String=portal_channel.id
	_cancel_portal_entry()
	if not _travel_hub_portal(id):
		notice="Portal landing unavailable — follow the east road"

func _travel_hub_portal(_id:String) -> bool:
	return false

## Separate privileged edit entry point. No ordinary mining/tool inventory
## mutations, no drops, no bypass of protected hubs, live water or props.
func creator_batch(cells:Array)->String:
	if not is_instance_valid(creator_editor) or not creator_editor.enabled or not native_combat_ready() or _touch_modal() or not ledger.pending.is_empty():
		return "Editing unavailable"
	if cells.is_empty() or cells.size()>LEDGER.MAX_CREATOR_CELLS:
		return "No changes or batch too large"
	var standing:=_standing_support()
	for entry in cells:
		var p:Vector3i=entry.cell
		if not _editable(p) or not _in_reach(p) or tool.get_voxel(p)!=entry.before:
			return "Unloaded, distant or changed cell: "+str(p)
		if _creator_reserved(p) or _gravity_obstructed(p):
			return "Protected, wet or occupied cell: "+str(p)
		if not standing.is_empty() and standing.support==p:
			return "Cannot edit your standing support"
		for root:Vector3i in prop_nodes:
			if absi(root.x-p.x)<=2 and absi(root.z-p.z)<=2 and p.y>=root.y-1 and p.y<=root.y+5:
				return "Live prop occupies selection"
		for body in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(body) and body is Node3D and body.global_position.distance_to(Vector3(p)+Vector3(0.5,0.5,0.5))<2.2:
				return "Creature occupies selection"
	if not ledger.begin_creator_edit(cells):
		return "Creator journal rejected batch: "+ledger.error
	if not _apply_creator_edits(ledger.pending.cells,false):
		return "Creator write interrupted; journal retained"
	_save(false)
	return "Saving %d creator blocks" % cells.size() if saving and not failed else "Save failed; intent retained"

## Future encounter renewal can extend this policy without granting a force bypass.
func _creator_reserved(_cell:Vector3i)->bool:
	return false

## Build and break are explicit modes. A face tap never triggers an
## implicit hop. The jump action alone is allowed to rise a pillar.
func _set_build_mode(value:bool)->void:
	if build_mode==value:
		return
	_cancel_mining()
	touch_mine_held=false
	touch_place_screen=null
	build_mode=value
	notice=("Tap to place · hold MAT while moving to bridge" if touch_enabled else "Build: tap a face, jump to pillar, hold RMB to bridge") if value else ("Hold a block to mine" if touch_enabled else "Break: hold LMB")
	if touch_enabled and is_instance_valid(hud.touch_controls):
		hud.touch_controls.queue_redraw()

func select_build_material(id:int)->void:
	if not native_combat_ready() or id not in [STONE,WOOD,CATALOG.SAND,CATALOG.DIRT,CATALOG.LEAVES]:
		return
	selected=id
	build_form="cube"
	_refresh_selection()
	_set_build_mode(true)

func _preview_break_mode()->bool:
	return touch_mine_held if touch_enabled else not build_mode

func _build_target(screen:Vector2)->Dictionary:
	var hit=_target(screen)
	return {} if hit==null else {"cell":hit.previous_position,"kind":"normal"}

func _place_face(screen:Vector2)->bool:
	if not native_combat_ready() or _touch_modal() or not build_mode:
		return false
	_cancel_mining()
	var target:=_build_target(screen)
	if target.is_empty():
		notice="No block face targeted"
		return false
	return _place(target.cell,selected)

func _request_build_jump()->void:
	if not native_combat_ready() or _touch_modal() or not player.is_on_floor():
		return
	_cancel_mining()
	if build_mode:
		var standing:=_standing_support()
		if not standing.is_empty():
			var reason:=_hop_error(standing.feet,selected)
			if reason.is_empty() and not CATALOG.has_gravity(selected):
				_start_hop(standing.feet,selected)
				return
			if reason.is_empty():
				reason="Use a non-falling cube for pillars"
			notice=reason
	# Jump normally if a pillar is unavailable, including the protected hub.
	player.velocity.y=7.0
	last_jump=Time.get_ticks_msec()

func _bridge_held()->bool:
	if not build_mode or admin_travelling() or _touch_modal() or (is_instance_valid(creator_editor) and creator_editor.is_open()):
		return false
	if touch_enabled:
		return is_instance_valid(hud) and is_instance_valid(hud.touch_controls) and hud.touch_controls.bridge_held()
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not Input.is_physical_key_pressed(KEY_CTRL)

func _bridge_direction()->Vector3:
	var axes:=_movement_input()
	var right:=camera.global_basis.x
	var forward:=camera.global_basis.z
	right.y=0.0
	forward.y=0.0
	return (right.normalized()*axes.x+forward.normalized()*axes.y).limit_length()

func _bridge_collision_ready(cell:Vector3i)->bool:
	if not _editable(cell) or not CATALOG.full_support(tool.get_voxel(cell)):
		return false
	var at:=Vector3(cell)+Vector3(0.5,1.15,0.5)
	var ray:=PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*0.35,1,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.normal.y>0.65 and absf(hit.position.y-float(cell.y+1))<0.06

func _tick_smart_bridge(delta:float)->void:
	if bridge_target_cell!=null and not saving:
		bridge_target_elapsed+=delta
		if _bridge_collision_ready(bridge_target_cell) or player.global_position.distance_to(Vector3(bridge_target_cell)+Vector3.ONE*0.5)>4.0:
			bridge_target_cell=null
		elif bridge_target_elapsed>8.0:
			notice="Waiting for bridge collision; move back if needed"
	if not native_combat_ready() or not _bridge_held() or bridge_target_cell!=null or not get_window().has_focus():
		return
	bridge_clock+=delta
	if bridge_clock<0.08:
		return
	bridge_clock=0.0
	_try_extend_bridge(_bridge_direction())

func _try_extend_bridge(direction:Vector3)->bool:
	if not native_combat_ready() or not build_mode or _touch_modal() or bridge_target_cell!=null:
		return false
	var standing:=_standing_support()
	if standing.is_empty() or not CATALOG.full_support(selected) or CATALOG.has_gravity(selected):
		return false
	var choice:=BUILD_TARGET.forward_cell(standing.support,direction)
	if choice.is_empty():
		return false
	var center:=Vector3(standing.support)+Vector3(0.5,0.5,0.5)
	if (player.global_position-center).dot(Vector3(choice.offset))<0.16:
		return false
	var cell:Vector3i=choice.cell
	if _editable(cell) and tool.get_voxel(cell)==AIR and _place(cell,selected):
		bridge_target_cell=cell
		bridge_target_elapsed=0.0
		return true
	return false

func _allow_horizontal_motion(next:Vector3)->bool:
	if not _probe_motion_admitted(next):
		return false
	if not super._allow_horizontal_motion(next):
		return false
	if not _bridge_held() and bridge_target_cell==null:
		return true
	var standing:=_standing_support()
	if standing.is_empty():
		return true
	var support:Vector3i=standing.support
	for dx:float in [-0.18,0.18]:
		for dz:float in [-0.18,0.18]:
			var cell:=Vector3i(floori(next.x+dx),support.y,floori(next.z+dz))
			if cell!=support and not _bridge_collision_ready(cell):
				return false
	return true

## A short release places exactly once. Crossing the hold threshold starts
## normal mining/attack, and release can never also place a block.
func _tick_world_touch(delta:float)->void:
	if world_touch_finger<0 or world_touch_cancelled:
		return
	if _touch_modal() or not active or failed or quitting or not get_window().has_focus():
		clear_touch_input()
		return
	if saving or recovering_edit:
		return
	if world_touch_held:
		if not touch_mine_held:
			touch_mining(true)
		return
	world_touch_elapsed+=delta
	if world_touch_elapsed>=TOUCH_HOLD_SECONDS and not world_touch_held:
		world_touch_held=true
		_set_build_mode(false)
		_set_touch_aim(world_touch_origin)
		touch_mining(true)

func _end_world_touch(at:Vector2,cancelled:bool)->void:
	var place:=not cancelled and not world_touch_cancelled and not world_touch_held and world_touch_elapsed<TOUCH_HOLD_SECONDS and at.distance_to(world_touch_origin)<=TOUCH_DRAG_LIMIT and native_combat_ready() and not _touch_modal()
	world_touch_finger=-1
	world_touch_elapsed=0.0
	world_touch_held=false
	world_touch_cancelled=false
	touch_mining(false)
	if place:
		_set_build_mode(true)
		_set_touch_aim(at)
		touch_place_screen=at

## Capture the release/drag of an already-owned world finger before GUI
## controls can swallow it; never intercept a new joystick or button press.
func _input(event:InputEvent)->void:
	if not touch_enabled or world_touch_finger<0:
		return
	if event is InputEventScreenTouch and event.index==world_touch_finger and (not event.pressed or event.canceled):
		_end_world_touch(event.position,event.canceled)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index==world_touch_finger:
		if event.position.distance_to(world_touch_origin)>TOUCH_DRAG_LIMIT:
			world_touch_cancelled=true
			touch_mining(false)
		get_viewport().set_input_as_handled()

func native_reveal_startup()->void:
	native_boot_revealed=true
	native_boot_age=0.0
	native_boot_stage=0
	BOOT_TRACE.mark("revealing HUD and world")

func _tick_native_boot_trace(delta:float)->void:
	if not native_boot_revealed or native_application_paused or native_boot_stage>=3:
		return
	native_boot_age+=delta
	if native_boot_stage==0 and native_boot_age>=1.0:
		native_boot_stage=1
		BOOT_TRACE.mark("world alive after reveal (1 second)")
	if native_boot_stage==1 and native_boot_age>=4.0:
		native_boot_stage=2
		if conservative_startup and is_instance_valid(viewer):
			BOOT_TRACE.mark("expanding terrain viewer to "+str(_native_view_distance()))
			viewer.set("view_distance",_native_view_distance())
		BOOT_TRACE.mark("world alive after reveal (4 seconds)")
	if native_boot_stage==2 and native_boot_age>=30.0:
		native_boot_stage=3
		BOOT_TRACE.mark("world alive after reveal (30 seconds)")
