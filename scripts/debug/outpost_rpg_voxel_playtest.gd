extends "res://scripts/debug/outpost_settlement_voxel_playtest.gd"
## First RPG rules bridge. Keeps the native terrain journal authoritative.
const RPG_RULES = preload("res://scripts/world/voxel_rpg_rules.gd")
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
	_sync_tools()
	rpg_label = Label.new()
	rpg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rpg_label.position = Vector2(12,190)
	rpg_label.add_theme_color_override("font_outline_color",Color.BLACK)
	rpg_label.add_theme_constant_override("outline_size",5)
	label.get_parent().add_child(rpg_label)

func _sync_tools() -> void:
	equipped_tools = ledger.rpg_equipment.duplicate()
	tool_inventory = ledger.rpg_extra.duplicate()

func _process(delta: float) -> void:
	super._process(delta)
	if failed or not is_instance_valid(rpg_label):
		return
	var levels: Dictionary = RPG_RULES.LEVELS.level_state(ledger.rpg_xp)
	var inv: Dictionary = ledger.rpg_inventory()
	var weight: float = RPG_RULES.CARRY.used(inv)
	rpg_label.text = "RPG | Level %d | XP %d/%d | Carry %.1f/%.1f\nWoodcutting %d | Mining %d | Foraging %d\nAxe: %s | Pickaxe: %s | Iron ingots: %d\nF1 craft axe | F2 craft pickaxe | F3 smelt iron | F6/F7 toggle tools\n%s" % [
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
	if not craft_job.is_empty():
		notice = "Finish your current craft"
		return
	var recipe: Dictionary = RPG_RULES.RECIPES[id]
	if not _near_rpg_station(recipe.station):
		notice = "Move near the "+str(recipe.station)
		return
	if RPG_RULES.craft_plan(id,ledger.state.counts,ledger.rpg_extra).is_empty():
		notice = "Missing materials, bag full or tool already owned"
		return
	_cancel_mining()
	craft_job = {"id":id,"station":recipe.station,"elapsed":0.0,"duration":float(recipe.seconds)}
	notice = "Crafting "+id

func _tick_craft(delta: float) -> void:
	if craft_job.is_empty():
		return
	var station_id: String = craft_job.station
	if not _near_rpg_station(station_id):
		rpg_stations[station_id].set_activity(0.0)
		craft_job.clear()
		notice = "Craft cancelled — moved away"
		return
	craft_job.elapsed = float(craft_job.elapsed)+delta
	rpg_stations[station_id].set_activity(minf(1.0,float(craft_job.elapsed)/float(craft_job.duration)))
	if float(craft_job.elapsed)<float(craft_job.duration):
		return
	var id: String = craft_job.id
	rpg_stations[station_id].set_activity(0.0)
	craft_job.clear()
	if RPG_RULES.craft_plan(id,ledger.state.counts,ledger.rpg_extra).is_empty():
		notice = "Craft cancelled — materials or capacity changed"
		return
	if not ledger.begin_rpg_craft(id) or not ledger.finish():
		_fail("Craft journal failed: "+ledger.error)
		return
	_sync_tools()
	notice = "Crafted "+id.replace("_"," ")+" (+8 XP)"

func _toggle_tool(item: String) -> void:
	if int(ledger.rpg_extra.get(item,0)) == 0:
		notice = "Craft this tool first"
		return
	if not ledger.begin_rpg_equip(item) or not ledger.finish():
		_fail("Equipment journal failed: "+ledger.error)
		return
	_cancel_mining()
	_sync_tools()
	notice = item.capitalize()+": "+_tool_status(item)

func _gather_denial(id: int) -> String:
	if CATALOG.is_ore(id):
		return ""
	return "" if RPG_RULES.CARRY.can_fit(ledger.rpg_inventory(),RPG_RULES.item_id(id),1) else "Bag full — spend or place materials"

func _can_collect_resource(id: int,amount: int) -> bool:
	return RPG_RULES.CARRY.can_fit(ledger.rpg_inventory(),RPG_RULES.item_id(id),amount)

func _on_edit_committed(record: Dictionary,recovered: bool) -> void:
	super._on_edit_committed(record,recovered)
	if not recovered and record.get("kind","edit")=="edit" and int(record.after)==AIR:
		_on_resource_collected(int(record.before),1)

func _on_resource_collected(id: int,amount: int) -> void:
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
