extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"
## Native WFC/BSP city. Legacy city plan is translated into the generator,
## not instantiated as a competing mesh/collision world.
const BAKED=preload("res://scripts/debug/native_baked_probe.gd")
const CITY_POPULATION = preload("res://scripts/world/goblin_city_combat_population.gd")
const ROUTE_BUDGET = preload("res://scripts/debug/native_city_route_budget.gd")
const CITY_NAVIGATION = preload("res://scripts/world/voxel_native_city_navigation.gd")
const CITY_PLAN = preload("res://scripts/world/voxel_native_city_plan.gd")
const MONSTER_VIEW = preload("res://scripts/world/voxel_monster_view.gd")
const CAMERA_APERTURE = preload("res://scripts/world/voxel_native_camera_aperture.gd")
const CITY_GENERATOR := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
var city_snapshot
func _get_used_channels_mask() -> int:
	return 1
func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int) -> void:
	if lod != 0:
		out_buffer.fill(0,0)
		return
	var size: Vector3i=out_buffer.get_size()
	if not city_snapshot.fully_overrides(origin_in_voxels,size):
		var profile := PROFILE.new()
		profile.fill_block(out_buffer,origin_in_voxels)
	if city_snapshot.intersects(origin_in_voxels,size):
		city_snapshot.fill_block(out_buffer,origin_in_voxels)
"""
const CUT_SHADER := """shader_type spatial;
render_mode cull_back;
uniform bool cutaway_enabled = false;
uniform float cutaway_y = 64.0;
uniform bool cutaway_local = false;
uniform vec2 cutaway_center = vec2(0.0);
uniform vec3 cutaway_direction = vec3(0.0,-1.0,0.0);
uniform float cutaway_radius = 8.0;
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (cutaway_enabled && world_position.y > cutaway_y) {
		if (!cutaway_local) {
			discard;
		} else if (cutaway_direction.y < -0.0001) {
			vec3 at_plane = world_position + cutaway_direction *
				((cutaway_y - world_position.y) / cutaway_direction.y);
			vec2 offset = at_plane.xz - cutaway_center;
			if (dot(offset,offset) <= cutaway_radius * cutaway_radius) {
				discard;
			}
		}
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
var published_cut_y := INF
var published_cut_active := false
var cut_published := false
var local_cutaway := "--native-local-cutaway" in OS.get_cmdline_user_args()
var aperture_center := Vector2.ZERO
var aperture_direction := Vector3.DOWN
var aperture_radius := CAMERA_APERTURE.ENTRY_RADIUS
var published_aperture_center := Vector2(INF,INF)
var published_aperture_direction := Vector3.INF
var published_aperture_radius := -1.0
var city_label: Label
var city_sample_clock := 0.0
var city_population
var city_navigation
var city_route_budget:=ROUTE_BUDGET.new()
var city_perf_clock:=0.0
var city_pose_clock:=0.0
var city_render_visible:=0
var city_render_culled:=0
var city_actor_state := {}
var city_registered := {}

func _native_lod_footprints() -> Array[Rect2i]:
	var result := super._native_lod_footprints()
	result.append(Rect2i(Vector2i(CITY_PLAN.CITY_MIN.x,CITY_PLAN.CITY_MIN.z),Vector2i(CITY_PLAN.CITY_MAX.x-CITY_PLAN.CITY_MIN.x,CITY_PLAN.CITY_MAX.z-CITY_PLAN.CITY_MIN.z)))
	result.append(Rect2i(CITY_PLAN.ENTRY_X,-3,CITY_PLAN.GATE_X-CITY_PLAN.ENTRY_X,7))
	return result

func _database_filename() -> String:
	if _stream_only_probe():
		return "outpost_city_baked_probe_seed64012_v1.sqlite"
	return "outpost_city_hub_seed64012_v3.sqlite" if hub_enabled else "outpost_city_seed64012_v1.sqlite"

func _journal_folder() -> String:
	if _stream_only_probe():
		return "user://voxel_tools_lab/inventory_city_baked_probe_v1"
	return "user://voxel_tools_lab/inventory_city_hub_v3" if hub_enabled else "user://voxel_tools_lab/inventory_city_v1"

func _make_terrain_material() -> Material:
	var shader := Shader.new()
	shader.code = CUT_SHADER
	cut_material = ShaderMaterial.new()
	cut_material.shader = shader
	cut_material.set_shader_parameter("cutaway_local",local_cutaway)
	return cut_material

func _create_generator():
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	_boot_mark("building city blueprint")
	var start := Time.get_ticks_usec()
	if not city_snapshot.build(settlement_profile):
		push_error("Native WFC blueprint failed validation")
		return null
	print("NATIVE WFC PLAN READY cells=",city_snapshot.cells.size()," prepass_ms=",float(Time.get_ticks_usec()-start)/1000.0)
	_boot_mark("compiling native city generator")
	var script := GDScript.new()
	script.source_code = CITY_GENERATOR.replace("voxel_settlement_profile.gd","voxel_outpost_portal_profile.gd") if hub_enabled else CITY_GENERATOR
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
	city_navigation = CITY_NAVIGATION.new(terrain_query)
	_boot_mark("creating city population controller")
	city_population = CITY_POPULATION.new()
	add_child(city_population)
	var hooks := {"register":_city_register,"unregister":_city_unregister,"admit":_city_admit,"route":_city_route,"spawn_ready":_city_spawn_ready,"segment_ready":_city_segment_ready,"restore_state":_city_restore,"retire_state":_city_retire,"is_defeated":_city_defeated,"death":_city_death}
	if not city_population.configure("goblin",city_snapshot.markers,Vector3(CITY_PLAN.ORIGIN),player,hooks):
		_fail("Native city population setup failed")

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if failed or not active:
		return
	city_pose_clock+=delta
	if city_pose_clock>=0.2 and is_instance_valid(city_population):
		city_pose_clock=0.0
		var planes:=camera.get_frustum()
		var inside:=camera.global_position-camera.global_basis.z*((camera.near+camera.far)*0.5)
		city_render_visible=0
		city_render_culled=0
		for body in city_population.actors.values():
			if not is_instance_valid(body) or not body.admitted or not is_instance_valid(body.visual):
				continue
			var center: Vector3=body.global_position+Vector3.UP*float(body.body_height)*0.5
			# Pad for animation bounds and imminent screen entry. Keep
			# attack warnings/projectiles and authoritative AI untouched.
			var radius: float=maxf(2.0,float(body.body_height)+1.0)
			var show_model: bool=MONSTER_VIEW.intersects(planes,inside,center,radius)
			if is_instance_valid(body.render_batch):
				body.render_batch.observer=player
				body.render_batch.set_render_awake(show_model)
			body.visual.visible=show_model
			if show_model:
				city_render_visible+=1
			else:
				city_render_culled+=1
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
	if not cut_published or published_cut_active!=cut_active:
		cut_material.set_shader_parameter("cutaway_enabled",cut_active)
		published_cut_active=cut_active
	if not cut_published or published_cut_y!=cut_y:
		cut_material.set_shader_parameter("cutaway_y",cut_y)
		published_cut_y=cut_y
	if cut_active and local_cutaway:
		aperture_direction=-camera.global_basis.z.normalized()
		aperture_center=CAMERA_APERTURE.plane_point(at,aperture_direction,cut_y)
		aperture_radius=CAMERA_APERTURE.CITY_RADIUS if inside else CAMERA_APERTURE.ENTRY_RADIUS
		if aperture_center!=published_aperture_center:
			cut_material.set_shader_parameter("cutaway_center",aperture_center)
			published_aperture_center=aperture_center
		if aperture_direction!=published_aperture_direction:
			cut_material.set_shader_parameter("cutaway_direction",aperture_direction)
			published_aperture_direction=aperture_direction
		if aperture_radius!=published_aperture_radius:
			cut_material.set_shader_parameter("cutaway_radius",aperture_radius)
			published_aperture_radius=aperture_radius
	if is_instance_valid(native_water_surface):
		native_water_surface.set_cutaway(cut_active,local_cutaway,cut_y,aperture_center,aperture_direction,aperture_radius)
	cut_published=true
	if is_instance_valid(city_label):
		city_label.visible=debug_chrome
		if not city_label.visible:
			return
		city_label.text = "Goblin city entrance: X18 Z0 → east | F8 cutaway: %s" % ("ON" if cut_active else "armed" if cut_requested else "OFF")

func _world_ray_origin(screen: Vector2) -> Vector3:
	var origin := super._world_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	return CAMERA_APERTURE.pick_origin(origin,direction,cut_active,local_cutaway,cut_y,aperture_center,aperture_radius)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F8:
		cut_requested = not cut_requested
		if active and not failed:
			_update_cutaway()
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)

func _city_register(body: CharacterBody3D,radius: float,height: float) -> bool:
	if not _city_spawn_ready(body.global_position):
		return false
	city_registered[body.get_instance_id()] = Vector2(radius,height)
	return true

func _city_unregister(body: CharacterBody3D) -> void:
	city_registered.erase(body.get_instance_id())

func _city_spawn_ready(at: Vector3) -> bool:
	if not native_combat_ready() or at.distance_to(player.global_position)<2.0:
		return false
	var cell := Vector3i(at.floor())
	if not city_navigation.walkable(cell) or not native_actor_motion_ready(at):
		return false
	var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.25,at-Vector3.UP*0.3,1,[player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and absf(hit.position.y-at.y)<0.15

func _city_admit(body: CharacterBody3D,motion: Vector3) -> bool:
	if not native_combat_ready() or not city_registered.has(body.get_instance_id()) or body.global_position.distance_to(player.global_position)>32.0:
		return false
	var dimensions: Vector2 = city_registered[body.get_instance_id()]
	var at := body.global_position+motion
	if at.y<CITY_PLAN.CITY_MIN.y or at.y>=CITY_PLAN.CEILING_Y:
		return false
	var radius := dimensions.x+0.4
	return terrain.is_area_meshed(AABB(at-Vector3(radius,1.1,radius),Vector3(radius*2,dimensions.y+2.2,radius*2)))

func _city_route(body: CharacterBody3D,goal: Vector3) -> Variant:
	var empty: Array[Vector3i] = []
	if not _city_admit(body,Vector3.ZERO):
		return empty
	if not city_route_budget.request(Engine.get_physics_frames()):
		return null # Deferred, not unreachable. Actor retains its existing route.
	var from := Vector3i(body.global_position.floor())
	var to := Vector3i(goal.floor())
	# The native player capsule is centered, unlike goblin feet origins.
	if goal.distance_to(player.global_position)<0.2:
		to.y=floori(goal.y-0.70+0.12)
	for dy in [0,-1,1]:
		var candidate: Vector3i = to+Vector3i.UP*dy
		if city_navigation.walkable(candidate):
			var start_us:=Time.get_ticks_usec()
			var path: Array[Vector3i]=city_navigation.route(from,candidate)
			city_route_budget.record(Time.get_ticks_usec()-start_us,city_navigation.last_visits,city_navigation.last_samples,city_navigation.last_cache_hits)
			return path
	return empty

func _city_segment_ready(from: Vector3,to: Vector3) -> bool:
	if not native_combat_ready():
		return false
	var lo := from.min(to)-Vector3.ONE*0.3
	var hi := from.max(to)+Vector3.ONE*0.3
	return terrain.is_area_meshed(AABB(lo,hi-lo))

func _city_restore(id: String) -> Dictionary:
	return city_actor_state.get(id,{})

func _city_retire(id: String,record: Dictionary) -> void:
	if not ledger.rpg_defeated_city.has(id) and record.get("alive",false):
		city_actor_state[id] = record.duplicate()

func _city_defeated(id: String) -> bool:
	return ledger.rpg_defeated_city.has(id)

func _city_death(id: String) -> void:
	if ledger.rpg_defeated_city.has(id):
		return
	if not ledger.begin_rpg_kill(id) or not ledger.finish():
		_fail("City encounter reward journal failed: "+ledger.error)
		return
	city_actor_state.erase(id)
	notice = "Goblin defeated — +12 XP, hide and coins"
	_refresh_menu()

func _tick_perf(delta: float) -> void:
	super._tick_perf(delta)
	if not perf_enabled or not is_instance_valid(city_population):
		return
	city_perf_clock+=delta
	if city_perf_clock>=2.0:
		city_perf_clock=0.0
		print("NATIVE CITY RENDER visible=",city_render_visible," culled=",city_render_culled)
		var writes:=0
		var skips:=0
		for body in city_population.actors.values():
			if is_instance_valid(body) and is_instance_valid(body.render_batch):
				writes+=int(body.render_batch.pose_writes)
				skips+=int(body.render_batch.pose_skips)
				body.render_batch.pose_writes=0
				body.render_batch.pose_skips=0
		print("NATIVE CITY AI ",city_route_budget.take_stats()," actors=",city_population.actors.size()," shots=",city_population.projectiles.get_child_count()," pose_writes=",writes," pose_skips=",skips)

func _portal_city_available() -> bool:
	return true

func _travel_hub_portal(id:String) -> bool:
	# A short, explicit route to the physical surface approach, not a
	# separate dungeon instance or blind underground teleport.
	if id!="goblin_approach" or not hub_enabled or not native_combat_ready() or not ledger.pending.is_empty():
		return false
	var row:=PORTAL_REGISTRY.by_id(id)
	if player.global_position.distance_to(Vector3(row.center)+Vector3(0.5,0.8,0.5))>=3.2:
		return false
	var surface:Dictionary=terrain_query.sample_ground(16,0,12,-12)
	if surface.status!="ground":
		return false
	var at:=Vector3(16.5,float(surface.height)+0.8,0.5)
	if not _safe_player_position(at):
		return false
	clear_touch_input()
	player.global_position=at
	player.velocity=Vector3.ZERO
	last_safe_position=at
	_commit_player_position()
	notice="Goblin Mineshaft approach — follow the descent"
	return not failed

func _creator_reserved(cell:Vector3i)->bool:
	if cell.x>=CITY_PLAN.CITY_MIN.x and cell.x<CITY_PLAN.CITY_MAX.x and cell.z>=CITY_PLAN.CITY_MIN.z and cell.z<CITY_PLAN.CITY_MAX.z and cell.y>=CITY_PLAN.CITY_MIN.y and cell.y<=CITY_PLAN.CEILING_Y:
		return true
	return cell.x>=CITY_PLAN.ENTRY_X and cell.x<CITY_PLAN.GATE_X and absi(cell.z)<=3 and cell.y<=12

func _stream_only_probe()->bool:
	return hub_enabled and BAKED.enabled()

func _prepare_stream_probe(path:String)->String:
	if not _stream_only_probe():
		return ""
	_boot_mark("loading precomputed terrain seed")
	if not city_snapshot.build(settlement_profile):
		return "Native city blueprint failed validation"
	return BAKED.copy_seed(path)

func _terrain_bounds()->AABB:
	return BAKED.BOUNDS if _stream_only_probe() else super._terrain_bounds()

func _probe_motion_admitted(at:Vector3)->bool:
	return not _stream_only_probe() or BAKED.admits(at)
