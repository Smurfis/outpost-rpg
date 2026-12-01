extends Control
## Minimal camp dialogue; all decisions are validated by the world journal.
var game
var title_label: Label
var body_label: Label
var action_button: Button
var action_id: String=""

func setup(world) -> void:
	game=world
	mouse_filter=Control.MOUSE_FILTER_STOP
	hide()

func _ready() -> void:
	var shade:=ColorRect.new()
	shade.color=Color(0,0,0,0.40)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var outer:=CenterContainer.new()
	add_child(outer)
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var panel:=PanelContainer.new()
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#252820")
	style.border_color=Color("#9c8051")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left=20
	style.content_margin_right=20
	style.content_margin_top=16
	style.content_margin_bottom=16
	panel.add_theme_stylebox_override("panel",style)
	outer.add_child(panel)
	var stack:=VBoxContainer.new()
	stack.custom_minimum_size=Vector2(320,0)
	stack.add_theme_constant_override("separation",12)
	panel.add_child(stack)
	title_label=Label.new()
	title_label.text="Quartermaster"
	title_label.add_theme_font_size_override("font_size",22)
	title_label.add_theme_color_override("font_color",Color("#e9cb87"))
	stack.add_child(title_label)
	body_label=Label.new()
	body_label.custom_minimum_size=Vector2(320,100)
	body_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	body_label.add_theme_font_size_override("font_size",17)
	stack.add_child(body_label)
	var buttons:=HBoxContainer.new()
	buttons.alignment=BoxContainer.ALIGNMENT_END
	stack.add_child(buttons)
	action_button=Button.new()
	action_button.focus_mode=Control.FOCUS_NONE
	action_button.pressed.connect(_act)
	buttons.add_child(action_button)
	var close:=Button.new()
	close.text="Close"
	close.focus_mode=Control.FOCUS_NONE
	close.pressed.connect(close_dialogue)
	buttons.add_child(close)

func open_dialogue() -> void:
	refresh()
	show()

func close_dialogue() -> void:
	hide()

func refresh() -> void:
	var stage: int=game.ledger.rpg_starter_stage
	action_id=""
	if stage==0:
		body_label.text="Welcome to Outpost. Make a spear or iron blade at the crafting stations, then defeat a wild wolf or a goblin in the underground city. Return when you are ready.\n\nReward: 20 XP and 10 coins."
		action_id="accept"
		action_button.text="Accept"
	elif stage==1:
		if game.ledger.starter_quest_ready():
			body_label.text="Well done. You have proven you can survive here. Take your reward."
			action_id="claim"
			action_button.text="Claim reward"
		else:
			body_label.text="Establish your camp:\n"+game.ledger.starter_objective()+"\n\nReward: 20 XP and 10 coins."
	else:
		body_label.text="Your camp is established. Explore deeper caves, improve your equipment and build a place of your own."
	action_button.visible=not action_id.is_empty()

func _act() -> void:
	if not action_id.is_empty() and game.apply_starter_quest(action_id):
		refresh()
