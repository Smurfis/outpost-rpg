extends "res://scripts/hud.gd"
## Reuse production action art, meters, portrait, XP divisions, skill orb
## and enemy frame. Do not start legacy world-map, co-op or touch handlers
## until those controllers have a native terrain adapter.
const EXPLORATION_MINIMAP = preload("res://scripts/ui/native_exploration_minimap.gd")
const DIORAMA_MAP = preload("res://scripts/ui/native_diorama_world_map.gd")
const QUEST_DIALOGUE = preload("res://scripts/ui/native_quest_dialogue.gd")
const TOUCH_CONTROLS = preload("res://scripts/ui/native_touch_controls.gd")
const BLOCK_WHEEL = preload("res://scripts/ui/native_block_wheel.gd")
var block_wheel:Control
var native_wallet:HBoxContainer
var native_wallet_counts:Dictionary={}
var native_wallet_snapshot:Dictionary={}
var mobile_water_tools:=false
var touch_controls: Control
var native_map_button: Button
var native_admin_button:Button
var water_panel: HBoxContainer
var touch_layout_active:=false
var quest_dialogue: Control
var exploration_minimap: Control
var expanded_map: Control
var carry_text: Label
var notice_text: Label
var notice_cache := ""
var notice_left := 0.0
var block_text: Label
var skill_clock := 0.0

func _ready() -> void:
	root = Control.new()
	root.name = "NativeOutpostHUD"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait := TextureRect.new()
	portrait.texture = load("res://assets/ui/icons/hero_portrait_v2.svg") as Texture2D
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask := ShaderMaterial.new()
	mask.shader = load("res://assets/ui/icons/portrait_circle.gdshader") as Shader
	portrait.material = mask
	root.add_child(portrait)
	_anchors(portrait,0.016,0.025,0.087,0.129)
	status = _label("Adventurer",20,SKIN.GOLD,0.095,0.018,0.30,0.052)
	_make_native_wallet()
	health_bar = _meter(0.095,0.052,0.28,0.078,Color("#d74c43"))
	health_bar.name = "PlayerHealthBar"
	health_numbers = _label("",14,Color("#fff1db"),0.095,0.052,0.28,0.078)
	health_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mana_bar = _meter(0.095,0.085,0.28,0.111,Color("#417cdb"))
	mana_bar.name = "PlayerManaBar"
	mana_numbers = _label("",14,Color("#d8e6ff"),0.095,0.085,0.28,0.111)
	mana_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_level_badge = _label("1",18,SKIN.GOLD,0.027,0.117,0.071,0.151)
	xp_level_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	carry_text = _label("",14,Color("#f0e5ca"),0.095,0.116,0.32,0.151)
	xp_bar = _meter(0,0.976,1,1,Color(0.71,0.46,0.86,0.68))
	xp_bar.name = "CharacterLevelXP"
	xp_bar_divisions = XP_DIVISIONS.new()
	xp_bar.add_child(xp_bar_divisions)
	xp_bar_divisions.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp_level_label = _label("",12,Color("#f0e5ca"),0.30,0.976,0.70,1.0)
	xp_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trained_skill_orb = SKILL_XP_ORB.new()
	root.add_child(trained_skill_orb)
	_anchors(trained_skill_orb,0.29,0.043,0.333,0.12)
	enemy_target_frame = TARGET_FRAME.new()
	root.add_child(enemy_target_frame)
	_anchors(enemy_target_frame,0.35,0.017,0.65,0.10)
	exploration_minimap = EXPLORATION_MINIMAP.new()
	exploration_minimap.name = "NativeExplorationMinimap"
	exploration_minimap.setup(game)
	root.add_child(exploration_minimap)
	exploration_minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	exploration_minimap.offset_left=-220
	exploration_minimap.offset_right=-12
	exploration_minimap.offset_top=12
	exploration_minimap.offset_bottom=220
	quest = _label("",16,Color("#f8e4b9"),0.74,0.12,0.98,0.25)
	quest.anchor_top=0.0
	quest.anchor_bottom=0.0
	quest.offset_top=232
	quest.offset_bottom=320
	quest.name = "NativeQuestTracker"
	for i in range(3):
		var key := "skill_%d" % (i+1)
		var left := 0.365+i*0.072
		quick_buttons[key] = _action(key,["HEROIC","BREAK","WHIRL"][i],left,0.854,left+0.066,0.963,"round")
		var shortcut := _label("Alt+%d" % (i+1),12,SKIN.GOLD,left,0.822,left+0.066,0.853)
		shortcut.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		shortcut.visible=not game.touch_enabled
	for slot in ["potion","consumable"]:
		var left:=0.24 if slot=="potion" else 0.30
		var button:=_action(slot,"Q" if slot=="potion" else "H",left,0.86,left+0.058,0.96,"round")
		quick_buttons[slot]=button
		button.pressed.connect(_request_heal.bind(slot))
	var bag := _action("bag","BAG",0.80,0.86,0.86,0.96,"round")
	bag.tooltip_text="Inventory (I)"
	var gear := _action("gear","GEAR",0.865,0.86,0.925,0.96,"round")
	gear.tooltip_text="Equipment (G)"
	var craft := Button.new()
	craft.text="CRAFT"
	craft.focus_mode=Control.FOCUS_NONE
	SKIN.apply_button(craft,"wood")
	root.add_child(craft)
	_anchors(craft,0.93,0.88,0.99,0.95)
	craft.pressed.connect(_craft)
	block_text = _label("",14,Color("#f0e5ca"),0.015,0.86,0.33,0.96)
	notice_text = _label("",16,Color("#f0e5ca"),0.25,0.72,0.75,0.78)
	notice_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	notice_text.hide()
	var map_button:=Button.new()
	native_map_button=map_button
	map_button.text="Map" if game.touch_enabled else "M  Map"
	SKIN.apply_button(map_button,"wood")
	map_button.focus_mode=Control.FOCUS_NONE
	root.add_child(map_button)
	map_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_button.offset_left=-84
	map_button.offset_right=-12
	map_button.offset_top=212
	map_button.offset_bottom=236
	map_button.pressed.connect(toggle_diorama)
	if game.touch_enabled:
		touch_controls=TOUCH_CONTROLS.new()
		touch_controls.setup(game)
		root.add_child(touch_controls)
		touch_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.resized.connect(_layout_touch)
		_layout_touch()
	if game.water_enabled:
		water_panel=HBoxContainer.new()
		root.add_child(water_panel)
		water_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		water_panel.offset_left=-104
		water_panel.offset_right=104
		water_panel.offset_top=126
		water_panel.offset_bottom=166
		for action: String in ["pour","drain"]:
			var button:=Button.new()
			button.text=action.to_upper()
			button.custom_minimum_size=Vector2(100,40)
			button.focus_mode=Control.FOCUS_NONE
			water_panel.add_child(button)
			button.pressed.connect(game.request_native_water.bind(action))
	expanded_map=DIORAMA_MAP.new()
	expanded_map.setup(game)
	root.add_child(expanded_map)
	expanded_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	block_wheel=BLOCK_WHEEL.new()
	block_wheel.setup(game)
	root.add_child(block_wheel)
	block_wheel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quest_dialogue=QUEST_DIALOGUE.new()
	quest_dialogue.setup(game)
	root.add_child(quest_dialogue)
	quest_dialogue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func render_native() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.actor):
		return
	_update_native_wallet()
	var levels: Dictionary = ACTION_SKILL_LEVELS.level_state(game.ledger.rpg_xp)
	health_bar.value=game.actor.health
	health_numbers.text="HP %d / 100" % ceili(game.actor.health)
	mana_bar.max_value=game.mana_limit()
	mana_bar.value=game.mana
	mana_numbers.text="MP %d / %d" % [ceili(game.mana),int(game.mana_limit())]
	xp_level_badge.text=str(levels.level)
	xp_bar.value=100.0*float(levels.current)/float(levels.required)
	xp_level_label.text="%d / %d XP" % [levels.current,levels.required]
	carry_text.text="BAG %.1f / %.1f" % [game.bag_load(),game.bag_capacity()]
	carry_text.modulate=Color("#e99075") if game.bag_load()>game.bag_capacity() else Color.WHITE
	var objective:String=game.ledger.starter_quest_text()
	if game.touch_enabled:
		objective=objective.replace(" (F)","").replace(" (E)","").replace(" (T)","")
	quest.text="OBJECTIVE\n"+objective
	if is_instance_valid(touch_controls):
		var allowed: bool=not game._touch_modal() and game.active and not game.failed and not game.quitting and not game.recovering_edit and not game.admin_travel.returning
		touch_controls.set_travel_mode(game.admin_travelling())
		if touch_controls.visible and not allowed:
			game.clear_touch_input()
		touch_controls.visible=allowed
	if is_instance_valid(native_admin_button):
		native_admin_button.visible=not game._touch_modal() and game._admin_command_ready() and game.creator_editor.enabled
	if is_instance_valid(water_panel):
		water_panel.visible=(not game.touch_enabled or mobile_water_tools) and not game._touch_modal() and not game.admin_travelling()
		for button: Button in water_panel.get_children():
			button.disabled=not game.native_combat_ready()
	block_text.text="%s ×%d | %s\nTab materials · V shape · B smart tool\nF4 diagnostics · E forage · T grave" % [game.CATALOG.display_name(game.selected),game.ledger.count(game.selected),"SMART ON" if game.smart_tool else "SMART OFF"]
	if game.admin_travelling():
		block_text.text="GM "+game.admin_travel.status()+("\nHold UP / DOWN · GM Tools" if game.touch_enabled else "\nSpace up · Ctrl down · M admin panel")
	elif game.touch_enabled:
		block_text.text="%s ×%d  ·  Tap build / hold mine"%[game.CATALOG.display_name(game.selected),game.ledger.count(game.selected)]
	_update_enemy_target_frame()
	for i in range(3):
		var button: Button=quick_buttons["skill_%d" % (i+1)]
		var unlocked: bool=i<game.unlocked_skill_slots()
		var skill:=ACTION_SKILL_LEVELS.skill_for_slot(i)
		var remaining: float=game.skill_cooldowns.get(skill,0.0)
		button.disabled=not unlocked or remaining>0.0 or game.mana<6.0+3.0*i or game.attack_cooldown>0.0 or not game.native_combat_ready() or (is_instance_valid(game.menu) and game.menu.visible)
		button.get_node("ActionLabel").text=("LV %d" % ACTION_SKILL_LEVELS.unlock_level_for_slot(i)) if not unlocked else ("%ds" % ceili(remaining)) if remaining>0 else ["HEROIC","BREAK","WHIRL"][i]
		button.get_node("CooldownRing").set_cooldown(remaining,ACTION_SKILL_LEVELS.cooldown_for_skill(skill))
		button.tooltip_text="%s | %d MP" % [ACTION_SKILL_LEVELS.skill_name_for_slot(i),6+3*i]
	for slot in ["potion","consumable"]:
		var button: Button=quick_buttons[slot]
		var options: Array=game.available_quick_consumables(slot)
		var id: String=game.quick_slots.get(slot,"")
		if id not in options:
			id=str(options[0]) if not options.is_empty() else ""
		var count: int=int(game.inventory.get(id,0))
		button.get_node("ActionLabel").text=("%s ×%d"%[("POTION" if slot=="potion" else "FOOD") if game.touch_enabled else ("Q" if slot=="potion" else "H"),count])
		button.disabled=count<=0 or game.actor.health>=99.9 or not game.native_combat_ready() or map_open()
		button.tooltip_text="No item available" if id.is_empty() else "%s · +%d HP"%[id.capitalize(),game.healing_for(id)]
	if game.notice!=notice_cache:
		notice_cache=game.notice
		notice_left=2.2
		notice_text.text=notice_cache
		notice_text.visible=not notice_cache.is_empty()

func _process(delta: float) -> void:
	notice_left=maxf(0.0,notice_left-delta)
	if is_instance_valid(notice_text):
		notice_text.visible=notice_left>0.0
		notice_text.modulate.a=minf(1.0,notice_left*2.0)

func _input(event: InputEvent) -> void:
	if not visible or bool(get_tree().root.get_meta("outpost_native_loading",false)):
		return
	if game.world_touch_finger>=0 and (event is InputEventScreenTouch or event is InputEventScreenDrag) and event.index==game.world_touch_finger:
		game._input(event)
		return
	if is_instance_valid(touch_controls) and not game._touch_modal() and touch_controls.handle_event(event):
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_PAUSED:
		move_vector=Vector2.ZERO
		if is_instance_valid(touch_controls) and is_instance_valid(game):
			game.clear_touch_input()

func _use_skill(index: int) -> void:
	game.request_skill(index)

func _bag() -> void:
	if game.admin_travelling():
		return
	game._cancel_mining()
	game.menu.open("bag")

func _gear() -> void:
	if game.admin_travelling():
		return
	game._cancel_mining()
	game.menu.open("equipment")

func _craft() -> void:
	if game.admin_travelling():
		return
	game._cancel_mining()
	game.menu.open("craft")

func toast(message: String) -> void:
	game.notice=message

func map_open() -> bool:
	return is_instance_valid(expanded_map) and expanded_map.visible

func toggle_diorama() -> void:
	close_block_wheel()
	if map_open():
		expanded_map.close_map()
		return
	if not game._admin_command_ready() or dialogue_open():
		return
	if is_instance_valid(game.menu) and game.menu.visible:
		game.menu.close_page()
	game.clear_touch_input()
	game._cancel_mining()
	game.skill_requested=-1
	game.forage_requested=false
	game.grave_requested=false
	game.quick_requested=""
	move_vector=Vector2.ZERO
	expanded_map.open_map()

func _request_heal(slot: String) -> void:
	if game.native_combat_ready() and not map_open() and not dialogue_open():
		game.quick_requested=slot

func dialogue_open() -> bool:
	return is_instance_valid(quest_dialogue) and quest_dialogue.visible

func open_quest_dialogue() -> void:
	game.clear_touch_input()
	game._cancel_mining()
	game.quick_requested=""
	game.skill_requested=-1
	game.forage_requested=false
	game.grave_requested=false
	move_vector=Vector2.ZERO
	quest_dialogue.open_dialogue()

func _layout_touch() -> void:
	if not is_instance_valid(root):
		return
	var side:=clampf(root.size.y*0.23,84.0,166.0)
	exploration_minimap.offset_left=-side-8.0
	exploration_minimap.offset_right=-8.0
	exploration_minimap.offset_top=8.0
	exploration_minimap.offset_bottom=side+8.0
	native_map_button.offset_top=side+8.0
	native_map_button.offset_bottom=side+35.0
	native_map_button.offset_left=-side-8.0
	native_map_button.offset_right=-8.0
	quest.anchor_left=0.70
	quest.anchor_right=0.98
	var extra:=38.0 if is_instance_valid(native_admin_button) else 0.0
	if is_instance_valid(native_admin_button):
		native_admin_button.offset_top=native_map_button.offset_bottom+4
		native_admin_button.offset_bottom=native_map_button.offset_bottom+38
	quest.offset_top=side+37.0+extra
	quest.offset_bottom=side+81.0+extra
	quest.add_theme_font_size_override("font_size",12)
	block_text.anchor_left=0.02
	block_text.anchor_right=0.43
	block_text.anchor_top=0.47
	block_text.anchor_bottom=0.52
	block_text.add_theme_font_size_override("font_size",13)

func install_mobile_admin_button()->void:
	if not game.touch_enabled or not game.creator_editor.enabled or is_instance_valid(native_admin_button):
		return
	native_admin_button=Button.new()
	native_admin_button.text="GM Tools"
	SKIN.apply_button(native_admin_button,"wood")
	native_admin_button.focus_mode=Control.FOCUS_NONE
	root.add_child(native_admin_button)
	native_admin_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	native_admin_button.offset_left=-110
	native_admin_button.offset_right=-12
	native_admin_button.offset_top=native_map_button.offset_bottom+4
	native_admin_button.offset_bottom=native_map_button.offset_bottom+38
	native_admin_button.pressed.connect(_open_mobile_admin)
	_layout_touch()

func _open_mobile_admin()->void:
	if not game.creator_editor.enabled or not game._admin_command_ready() or game._touch_modal():
		return
	toggle_diorama()
	if map_open() and not expanded_map.admin_panel.visible:
		expanded_map._toggle_admin_panel()

func block_wheel_open()->bool:
	return is_instance_valid(block_wheel) and block_wheel.visible

func open_block_wheel()->void:
	if not game.native_combat_ready() or game._touch_modal():
		return
	game.clear_touch_input()
	block_wheel.show()
	block_wheel.queue_redraw()

func close_block_wheel()->void:
	if is_instance_valid(block_wheel):
		block_wheel.hide()

func _make_native_wallet()->void:
	native_wallet=HBoxContainer.new()
	native_wallet.name="TransparentNativeWallet"
	native_wallet.mouse_filter=Control.MOUSE_FILTER_IGNORE
	native_wallet.add_theme_constant_override("separation",10)
	native_wallet.alignment=BoxContainer.ALIGNMENT_CENTER
	root.add_child(native_wallet)
	_anchors(native_wallet,0.34,0.10,0.68,0.16)
	for id in ["gold","silver","copper","gems"]:
		var cell:=HBoxContainer.new()
		cell.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override("separation",3)
		native_wallet.add_child(cell)
		var icon:=TextureRect.new()
		icon.texture=load("res://assets/icons/"+id+".svg") as Texture2D
		icon.custom_minimum_size=Vector2(19,19)
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		var amount:=Label.new()
		amount.text="0"
		amount.mouse_filter=Control.MOUSE_FILTER_IGNORE
		amount.add_theme_font_size_override("font_size",15)
		amount.add_theme_color_override("font_color",SKIN.CREAM)
		amount.add_theme_color_override("font_outline_color",Color("#18151b"))
		amount.add_theme_constant_override("outline_size",3)
		cell.add_child(amount)
		native_wallet_counts[id]=amount

func _update_native_wallet()->void:
	var inv:Dictionary=game.inventory
	for id in native_wallet_counts:
		var balance:=CURRENCY.balance(inv,id)
		if native_wallet_snapshot.get(id,-1)!=balance:
			native_wallet_snapshot[id]=balance
			var amount:Label=native_wallet_counts[id]
			amount.text=_short_currency(balance)
			amount.tooltip_text=id.capitalize()+": "+str(balance)
