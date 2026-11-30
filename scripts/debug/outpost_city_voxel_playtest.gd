extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"
## Native WFC/BSP city. Legacy city plan is translated into the generator,
## not instantiated as a competing mesh/collision world.
const CITY_PLAN = preload("res://scripts/world/voxel_native_city_plan.gd")
const CITY_GENERATOR := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
var city_snapshot
func _get_used_channels_mask() -> int:
	return 1
func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int) -> void:
	if lod != 0:
		out_buffer.fill(0,0)
		return
	var profile := PROFILE.new()
	profile.fill_block(out_buffer,origin_in_voxels)
	if city_snapshot.intersects(origin_in_voxels,out_buffer.get_size()):
		city_snapshot.fill_block(out_buffer,origin_in_voxels)
"""
const CUT_SHADER := """shader_type spatial;
render_mode cull_back;
uniform bool cutaway_enabled = false;
uniform float cutaway_y = 64.0;
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (cutaway_enabled && world_position.y > cutaway_y) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""
var city_snapshot := CITY_PLAN.new()
var cut_material: ShaderMaterial
var cut_requested := true
var cut_active := false
var cut_y := 64.0
var city_label: Label
var city_sample_clock := 0.0

func _database_filename() -> String:
	return "outpost_city_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_city_v1"

func _make_terrain_material() -> Material:
	var shader := Shader.new()
	shader.code = CUT_SHADER
	cut_material = ShaderMaterial.new()
	cut_material.shader = shader
	return cut_material

func _create_generator():
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	var start := Time.get_ticks_usec()
	if not city_snapshot.build(settlement_profile):
		push_error("Native WFC blueprint failed validation")
		return null
	print("NATIVE WFC PLAN READY cells=",city_snapshot.cells.size()," prepass_ms=",float(Time.get_ticks_usec()-start)/1000.0)
	var script := GDScript.new()
	script.source_code = CITY_GENERATOR
	if script.reload()!=OK or not script.can_instantiate():
		return null
	var generator = script.new()
	generator.city_snapshot = city_snapshot
	return generator

func _ready() -> void:
	super._ready()
	if failed:
		return
	city_label = Label.new()
	city_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	city_label.position = Vector2(12,315)
	city_label.add_theme_color_override("font_outline_color",Color.BLACK)
	city_label.add_theme_constant_override("outline_size",5)
	label.get_parent().add_child(city_label)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if failed or not active:
		return
	city_sample_clock += delta
	if city_sample_clock>=0.1:
		city_sample_clock=0.0
		_update_cutaway()

func _update_cutaway() -> void:
	var at := player.global_position
	var inside := at.x>=CITY_PLAN.CITY_MIN.x and at.x<CITY_PLAN.CITY_MAX.x and at.z>=CITY_PLAN.CITY_MIN.z and at.z<CITY_PLAN.CITY_MAX.z and at.y<CITY_PLAN.CEILING_Y
	var entry := at.x>=CITY_PLAN.ENTRY_X and at.x<CITY_PLAN.GATE_X and absf(at.z)<3.0 and at.y<-2.0
	cut_active = cut_requested and (inside or entry)
	# Keep the floor and two-plus blocks of headroom. This is a render
	# plane only: native mesh/collider and SQLite cells are untouched.
	cut_y = floorf(at.y)+3.0 if cut_active else 64.0
	cut_material.set_shader_parameter("cutaway_enabled",cut_active)
	cut_material.set_shader_parameter("cutaway_y",cut_y)
	if is_instance_valid(city_label):
		city_label.text = "Goblin city entrance: X18 Z0 → east | F8 cutaway: %s" % ("ON" if cut_active else "armed" if cut_requested else "OFF")

func _world_ray_origin(screen: Vector2) -> Vector3:
	var origin := super._world_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	if cut_active and origin.y>cut_y and direction.y<-0.0001:
		origin += direction*((cut_y-origin.y)/direction.y+0.003)
	return origin

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F8:
		cut_requested = not cut_requested
		if active and not failed:
			_update_cutaway()
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)
