extends Control
const REGISTRY=preload("res://scripts/world/native_portal_registry.gd")
signal confirmed(id:String)
signal cancelled
var selected_id:=""
var heading:Label
var rarity:Label
var detail:Label
var enter_button:Button

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color(0.025,0.02,0.045,0.72)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame:=PanelContainer.new()
	frame.custom_minimum_size=Vector2(530,0)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#24212e")
	style.border_color=Color("#c5a36a")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left=24
	style.content_margin_right=24
	style.content_margin_top=18
	style.content_margin_bottom=18
	frame.add_theme_stylebox_override("panel",style)
	center.add_child(frame)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",12)
	frame.add_child(stack)
	heading=Label.new()
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",30)
	stack.add_child(heading)
	rarity=Label.new()
	rarity.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	rarity.add_theme_font_size_override("font_size",23)
	stack.add_child(rarity)
	detail=Label.new()
	detail.custom_minimum_size=Vector2(480,90)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(detail)
	var actions:=HBoxContainer.new()
	actions.add_theme_constant_override("separation",12)
	stack.add_child(actions)
	var back:=Button.new()
	back.text="BACK"
	back.custom_minimum_size=Vector2(180,56)
	back.pressed.connect(func()->void:cancelled.emit())
	actions.add_child(back)
	enter_button=Button.new()
	enter_button.text="ENTER PORTAL"
	enter_button.custom_minimum_size=Vector2(280,56)
	enter_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	enter_button.pressed.connect(func()->void:confirmed.emit(selected_id))
	actions.add_child(enter_button)
	hide()

func show_destination(row:Dictionary,available:bool)->void:
	selected_id=String(row.id)
	heading.text=String(row.title)
	rarity.text=REGISTRY.stars(int(row.tier))+"  "+REGISTRY.RARITY.quality_name(int(row.tier)).to_upper()
	rarity.modulate=REGISTRY.tint(int(row.tier))
	detail.text=String(row.description)+("\nUntimed exploration • physical surface approach" if available else "\nLocked • destination not available yet")
	if row.get("class")=="grand":
		detail.text+="\nPlanned timed expedition and scaled affixes."
	enter_button.disabled=not available
	enter_button.text="ENTER PORTAL" if available else "LOCKED"
	show()
	move_to_front()
