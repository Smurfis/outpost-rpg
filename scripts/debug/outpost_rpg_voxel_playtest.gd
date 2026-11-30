extends "res://scripts/debug/outpost_settlement_voxel_playtest.gd"
## First RPG rules bridge. Keeps the native terrain journal authoritative.
const RPG_RULES = preload("res://scripts/world/voxel_rpg_rules.gd")
const PLAYER_ACTOR = preload("res://scripts/player.gd")
const RPG_MENU = preload("res://scripts/menu.gd")
const STATION_ART = preload("res://scripts/station.gd")
const STATION_SITES := [
	{"id":"workbench","origin":Vector2i(2,-5),"size":Vector2i(3,2),"clearance":3},
	{"id":"forge","origin":Vector2i(-11,-3),"size":Vector2i(4,4),"clearance":4}
]
var voxel_art_enabled := true
var hero: Node3D:
	get: return player
var rpg_stations := {}
var station_elapsed := 0.0
var craft_job := {}
var rpg_label: Label
var actor
var menu
var hud: CanvasLayer = null
var recipes: Array = []
var overflow_loot := {}
var death_tombstones := {}
var bag_quality := {}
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

func _database_filename() -> String:
	return "outpost_rpg_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_rpg_v1"

func _ready() -> void:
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
	_sync_tools()
	menu = RPG_MENU.new()
	menu.setup(self)
	add_child(menu)
	rpg_label = Label.new()
	rpg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rpg_label.position = Vector2(12,190)
	rpg_label.add_theme_color_override("font_outline_color",Color.BLACK)
	rpg_label.add_theme_constant_override("outline_size",5)
	label.get_parent().add_child(rpg_label)

func _sync_tools() -> void:
	equipped_tools = ledger.rpg_equipment.duplicate()
	tool_inventory = ledger.rpg_extra.duplicate()
	if is_instance_valid(actor):
		actor.set_weapon(current_weapon_id())
		actor.set_shield(is_equipped("shield"))
		actor.sword_mesh.visible = false

func _process(delta: float) -> void:
	super._process(delta)
	if failed or not is_instance_valid(rpg_label):
		return
	var levels: Dictionary = RPG_RULES.LEVELS.level_state(ledger.rpg_xp)
	var inv: Dictionary = ledger.rpg_inventory()
	var weight: float = RPG_RULES.CARRY.used(inv)
	rpg_label.text = "RPG | Level %d | XP %d/%d | Carry %.1f/%.1f\nWoodcutting %d | Mining %d | Foraging %d\nAxe: %s | Pickaxe: %s | Iron ingots: %d\nI inventory | G gear | C craft | F1/F2 tools | F3 smelt\n%s" % [
		levels.level,levels.current,levels.required,weight,RPG_RULES.CARRY.BASE_CAPACITY,
		ledger.rpg_skills.woodcutting,ledger.rpg_skills.mining,ledger.rpg_skills.foraging,
		_tool_status("axe"),_tool_status("pickaxe"),int(inv.get("iron_ingot",0)),
		"Crafting %s: %d%%" % [craft_job.id,floori(float(craft_job.elapsed)/float(craft_job.duration)*100)] if not craft_job.is_empty() else "Use workbench/forge nearby"
	]

func _tool_status(item: String) -> String:
	if int(ledger.rpg_extra.get(item,0)) == 0:
		return "Not owned"
	return "Equipped" if ledger.rpg_equipment[RPG_RULES.TOOL_SLOTS[item]] == item else "In bag"

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not active or failed or quitting or saving or recovering_edit:
		return
	station_elapsed += delta
	if station_elapsed >= 0.25:
		station_elapsed = 0.0
		_spawn_stations()
	_tick_craft(delta)
	if is_instance_valid(actor):
		actor.update_combat(delta)
		actor.elapsed += delta
		combat_animation = maxf(0.0,combat_animation-delta*2.5)
		if combat_animation > 0.0:
			actor.right_arm.rotation.x = 1.75*sin(combat_animation*PI)
			actor.right_arm.rotation.z = -0.31*sin(combat_animation*PI)
		else:
			actor.right_arm.rotation.z = 0.0

func _spawn_stations() -> void:
	for site in STATION_SITES:
		var id: String = site.id
		if rpg_stations.has(id):
			continue
		var result: Dictionary = terrain_query.sample_footprint(site.origin,site.size,12,-12,site.clearance)
		if result.status != "ground":
			continue
		var reserved: AABB = result.protected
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
		shape.size = Vector3(2.8,1.1,1.6) if id == "workbench" else Vector3(2.95,1.4,2.35)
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
	if not RPG_RULES.RECIPES.has(id) or not active or failed or saving or quitting or recovering_edit or not hop_state.is_empty():
		return false
	if not craft_job.is_empty():
		notice = "Finish your current craft"
		return false
	var recipe: Dictionary = RPG_RULES.RECIPES[id]
	if not _near_rpg_station(recipe.station):
		notice = "Move near the "+str(recipe.station)
		return false
	if RPG_RULES.craft_plan(id,ledger.state.counts,ledger.rpg_extra,true).is_empty():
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
	if RPG_RULES.craft_plan(id,ledger.state.counts,ledger.rpg_extra,true).is_empty():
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
	return "" if RPG_RULES.CARRY.can_fit(ledger.rpg_inventory(),RPG_RULES.item_id(id),1) else "Bag full — spend or place materials"

func _can_collect_resource(id: int,amount: int) -> bool:
	return RPG_RULES.CARRY.can_fit(ledger.rpg_inventory(),RPG_RULES.item_id(id),amount)

func _on_edit_committed(record: Dictionary,recovered: bool) -> void:
	super._on_edit_committed(record,recovered)
	_refresh_menu()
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
	viewer.set("view_distance",VIEW_DISTANCE)
	viewer.set("requires_collisions",true)
	viewer.set("requires_visuals",true)
	player.add_child(viewer)
	_show_held("")
	_make_preview()

func _show_held(tool_id: String) -> void:
	if is_instance_valid(actor):
		actor.sword_mesh.visible = false
		hand_grip.rotation = Vector3.ZERO
	super._show_held(tool_id)

func _movement_input() -> Vector2:
	if is_instance_valid(menu) and menu.visible:
		return Vector2.ZERO
	return super._movement_input()

func _horizontal_impulse(delta: float) -> Vector3:
	if not is_instance_valid(actor):
		return Vector3.ZERO
	var push: Vector3 = actor.knockback_velocity
	actor.knockback_velocity = push.move_toward(Vector3.ZERO,delta*13.0)
	return push

func _mine(delta: float) -> void:
	if is_instance_valid(menu) and menu.visible:
		_cancel_mining()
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
	return ""

func equipped_bag_stars() -> int:
	return 0

func bag_load() -> float:
	return RPG_RULES.CARRY.used(inventory)

func bag_capacity() -> float:
	return RPG_RULES.CARRY.BASE_CAPACITY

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
	if not craft_job.is_empty() or saving or recovering_edit or failed:
		return "Another action is in progress"
	if not near_station(RPG_RULES.RECIPES[id].station):
		return "Move to the correct station"
	if RPG_RULES.craft_plan(id,ledger.state.counts,ledger.rpg_extra,true).is_empty():
		return "Missing materials or carry capacity"
	return ""

func can_craft(id: String) -> bool:
	return craft_block_reason(id).is_empty()

func can_discard_item(id: String) -> bool:
	return not is_equipped(id) and id!="training_blade" and int(inventory.get(id,0))>0

func discard_item(id: String,amount: int) -> bool:
	if failed or saving or quitting or recovering_edit or not can_discard_item(id):
		return false
	if not ledger.begin_rpg_discard(id,amount) or not ledger.finish():
		return false
	_sync_tools()
	_refresh_menu()
	return true

func claim_overflow() -> int:
	return 0

func tombstone_contents(_id: String) -> Dictionary:
	return {}

func take_tombstone_item(_id: String,_item: String) -> int:
	return 0

func healing_for(_id: String) -> float:
	return 0.0

func consume(_id: String,_amount: float) -> void:
	pass # No consumable recipes exposed by this bridge.

func set_quick_consumable(_slot: String,_id: String) -> bool:
	return false

func cancel_station_walk() -> void:
	if not craft_job.is_empty():
		var id: String = craft_job.station
		if rpg_stations.has(id):
			rpg_stations[id].set_activity(0.0)
		craft_job.clear()
		_refresh_menu()

func on_player_defeated(_at: Vector3) -> void:
	cancel_station_walk()
	active = false
	elapsed = 0.0
	player.velocity = Vector3.ZERO
	notice = "Respawning at camp"
