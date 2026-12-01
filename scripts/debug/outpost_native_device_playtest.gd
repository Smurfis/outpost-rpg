extends "res://scripts/debug/outpost_city_voxel_playtest.gd"
## Device proof build: no legacy world scene or title routing.
var device_badge:Label

func _ready()->void:
	hub_enabled=true
	water_enabled=true
	perf_enabled=true
	touch_enabled=OS.has_feature("mobile") or "--native-touch" in OS.get_cmdline_user_args()
	super._ready()
	if failed:
		return
	device_badge=Label.new()
	device_badge.name="NativeBuildIdentity"
	device_badge.text="NATIVE 02 • LOADING VOXELS"
	device_badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	device_badge.add_theme_color_override("font_color",Color("#ffe5a5"))
	device_badge.add_theme_color_override("font_outline_color",Color.BLACK)
	device_badge.add_theme_constant_override("outline_size",4)
	device_badge.add_theme_font_size_override("font_size",19)
	device_badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.root.add_child(device_badge)
	device_badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	device_badge.offset_left=-280
	device_badge.offset_right=280
	device_badge.offset_top=6
	device_badge.offset_bottom=36
	print("OUTPOST NATIVE 02: DIRECT WORLD STARTUP")

func _physics_process(delta:float)->void:
	super._physics_process(delta)
	if not active or failed or not is_instance_valid(device_badge):
		return
	var at:=Vector3i(player.global_position.floor())
	device_badge.text="NATIVE 02 • PROTECTED OUTPOST" if HUB_PROFILE.protected_cell(at) else "NATIVE 02 • EDITABLE WILDERNESS"
