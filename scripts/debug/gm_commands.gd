extends RefCounted
## Local developer console, disabled by default. This is not multiplayer authorization.
const MAX_TELEPORT: float = 380.0
const MAX_GIVE: int = 99
const QUALITY_BUDGET=preload("res://scripts/world/renderer_quality_budget.gd")
const FLOOR_AUDIT=preload("res://scripts/debug/renderer_floor_audit.gd")
const SECTION_GRAPH = preload("res://scripts/world/renderer_section_graph.gd")
const FRAME_SAMPLER = preload("res://scripts/debug/renderer_frame_sampler.gd")
const RENDERER_PROBE = preload("res://scripts/debug/renderer_probe.gd")
const OVERLORD = preload("res://scripts/creatures/gm_abyssal_overlord.gd")

static func enabled() -> bool:
	return OS.get_environment("OUTPOST_GM_MODE")=="1"

static func execute(game: Node, raw: String) -> String:
	if not enabled(): return "GM mode disabled. Launch with OUTPOST_GM_MODE=1."
	var words: PackedStringArray = raw.strip_edges().split(" ", false)
	if words.is_empty() or not words[0].begins_with("."):
		return "Commands begin with . — try .help"
	var cmd: String = words[0].to_lower()
	match cmd:
		".help":
			return "GM: .help  .where  .perf  .renderer  .render scale|shadows|status  .camera/.cam [zoom|rotation] lock|unlock|toggle|status  .visibility  .floors  .bench start|report|stop  .home  .mountain  .city-approach  .city-status  .city  .goblins  .cyclops  .tp X Z | X Y Z  .island 1-3  .mine status|report|ready|renew  .map islands true|false  .spawn overlord  .despawn overlord  .heal  .give ITEM [COUNT]  .time day|night|dawn|dusk  .speed 1-3  .clear"
		".mine":
			if words.size() != 2 or words[1] not in ["status","report","ready","renew"]:
				return "Mine command: .mine status | report | ready | renew"
			var island = game.terrain_surface.archipelago
			if island == null or island.mine == null:
				return "Mine unavailable."
			if words[1] == "status":
				return island.mine_auto.status(island, game)
			island.call_deferred("run_mine_command", words[1])
			return "Checking mine."
		".owner":
			var world:Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
			if not is_instance_valid(world) or not world.has_method("owner_extension_command"): return "Ownership development mode unavailable."
			return world.owner_extension_command(words)
		".bench":
			return _bench(game,words)
		".camera", ".cam":
			return _camera_command(game,words)
		".floors":
			var audit:=FLOOR_AUDIT.report(game)
			if not audit.get("available",false): return "Floor diagnostic unavailable."
			print("OUTPOST FLOOR AUDIT "+JSON.stringify(audit))
			return "Floor audit (mesh tops, not physics ray): "+str(audit.counts)+" | details in console"
		".visibility":
			return _visibility_report(game)
		".render":
			return _render_command(game,words)
		".renderer":
			return RENDERER_PROBE.describe()
		".perf":
			var report: String="FPS %d | process %.2fms | physics %.2fms | draw calls %d" % [Engine.get_frames_per_second(),Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]
			report += " | " + RENDERER_PROBE.frame_summary()
			report+=" | "+QUALITY_BUDGET.status(game.get_viewport())
			var counts:=QUALITY_BUDGET.pass_counts(game.get_viewport())
			report+=" | main viewport draws visible %d shadow %d canvas %d" % [counts.visible_draws,counts.shadow_draws,counts.canvas_draws]
			if is_instance_valid(game.camera): report+=" | camera %.1f / far %.1f / rotation lock %s / zoom lock %s" % [game.camera.size,game.camera.far,game.camera_rotation_locked,game.camera_zoom_locked]
			if is_instance_valid(game.day_night) and is_instance_valid(game.day_night.sunlight): report+=" | sun shadow %s mode %d" % [game.day_night.sunlight.shadow_enabled,game.day_night.sunlight.directional_shadow_mode]
			var world: Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
			if is_instance_valid(world) and world.initialized:
				report+=" | sections %d / pending %d" % [world.stream.visible_sections.size(),world.stream.pending_meshes.size()]
				var publisher: Variant=world.stream.publisher
				report+=" | mesh peak %.2fms / publish last %.2f peak %.2fms / rejected %d" % [world.stream.max_mesh_usec/1000.0,publisher.last_publish_usec/1000.0,publisher.peak_publish_usec/1000.0,publisher.rejected_groups]
				report+=" | worker peaks occupancy %.2f / greedy %.2f / arrays %.2fms" % [world.stream.max_occupancy_usec/1000.0,world.stream.max_greedy_usec/1000.0,world.stream.max_array_usec/1000.0]
				report+=" | native jobs %d (direct %d) / GDScript %d" % [world.stream.native_jobs,world.stream.native_packed_jobs,world.stream.gdscript_jobs]
				report+=" | macro %d / boundary-only %d" % [world.stream.macro_jobs,world.stream.macro_boundary_jobs]
				var compression: Dictionary=publisher.compression_stats()
				report+=" | compressed %d/%d / mesh payload %.2f MiB" % [compression.compressed,compression.surfaces,compression.payload_bytes/1048576.0]
				report+=" | cutaway culled %d | screen culled %d (%d pairs, %.2fms peak)" % [publisher.cutaway_culled_count(),publisher.screen_hidden,publisher.screen_pairs,publisher.screen_peak_usec/1000.0]
				if world.lod_bridge!=null and world.lod_bridge.lod!=null:
					var lod_stats: Dictionary=world.lod_bridge.lod.stats()
					report+=" | LOD r%d / %d tiles / %d instances / %d regions" % [lod_stats.visual_radius,lod_stats.visible_tiles,lod_stats.render_instances,lod_stats.region_batches]
					report+=" | camera omitted %d LOD tiles" % int(lod_stats.camera_filtered)
					report+=" | LOD build peak %.2fms worker %.2fms publish %.2fms / pending %d" % [lod_stats.peak_build_usec/1000.0,lod_stats.worker_peak_usec/1000.0,lod_stats.publish_peak_usec/1000.0,world.lod_bridge.lod.pending_count()]
				if is_instance_valid(world.encounters):
					report+=" | NPC searches %d / peak %.2fms" % [world.encounters.route_searches,float(world.encounters.route_peak_usec)/1000.0]
					if is_instance_valid(world.encounters.population):
						var actors: Dictionary=world.encounters.population.actors
						var batched:=0
						var surfaces:=0
						for actor in actors.values():
							if is_instance_valid(actor.render_batch):
								batched+=1
								surfaces+=actor.render_batch.output.mesh.get_surface_count()
						report+=" | actors %d / batched %d / surfaces %d" % [actors.size(),batched,surfaces]
			return report
		".where", ".pos":
			var p: Vector3 = game.to_local(game.hero.global_position)
			return "Position: X %.1f  Y %.1f  Z %.1f" % [p.x, p.y, p.z]
		".city-status":
			var mainland:Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
			return mainland.settlement_access_status() if is_instance_valid(mainland) else "Settlement unavailable."
		".mountain", ".city-approach", ".city", ".goblins", ".cyclops":
			return _site_destination(game,cmd)
		".home":
			var mainland: Variant = game.terrain_surface.get("continental_world") if game.terrain_surface != null else null
			if is_instance_valid(mainland):
				return "Preparing Outpost destination." if mainland.queue_teleport(Vector3(0,0.35,0)) else "Destination unavailable."
			_move(game, Vector3(0, 0.35, 0))
			return "Returned to Outpost."
		".heal":
			game.hero.health = 100.0
			game.mana = float(game.MAX_MANA)
			return "Health and mana fully restored."
		".time":
			if words.size() != 2:
				return "Usage: .time day|night|dawn|dusk"
			var phases: Dictionary = {"day": 0.5, "night": 0.95, "dawn": 0.26, "dusk": 0.74}
			var moment: String = words[1].to_lower()
			if not phases.has(moment) or game.day_night == null:
				return "Choose day, night, dawn or dusk."
			game.day_night.set_phase(float(phases[moment]))
			return "World time set to %s." % moment
		".speed":
			if words.size() != 2 or not words[1].is_valid_float():
				return "Usage: .speed 1-3 (1 resets normal speed)"
			var factor: float = words[1].to_float()
			if factor < 1.0 or factor > 3.0:
				return "Speed must be between 1 and 3."
			game.hero.gm_speed_multiplier = factor
			return "Movement speed: %.1fx" % factor
		".give":
			if words.size() < 2 or words.size() > 3:
				return "Usage: .give wood 10"
			var item_id: String = words[1].to_lower()
			if not game.inventory.has(item_id):
				return "Unknown item: %s" % item_id
			var count: int = 1
			if words.size() == 3:
				if not words[2].is_valid_int():
					return "Amount must be a whole number (1-99)."
				count = words[2].to_int()
			if count < 1 or count > MAX_GIVE:
				return "Amount must be between 1 and 99."
			var received: int = int(game.grant_item(item_id, count))
			game._refresh_menu()
			if received > 0:
				game._save()
			return "Granted %d of %s." % [received, item_id] if received > 0 else "Inventory full; nothing granted."
		".tp":
			if words.size() != 3 and words.size() != 4:
				return "Usage: .tp X Z  or  .tp X Y Z"
			for index in range(1, words.size()):
				if not words[index].is_valid_float():
					return "Teleport coordinates must be numbers."
			if game.terrain_surface==null or (game.map_service!=null and not game.map_service.in_overworld()): return "Teleport unavailable here."
			var x: float = words[1].to_float()
			var z: float = words[2].to_float() if words.size() == 3 else words[3].to_float()
			var mainland: Variant = game.terrain_surface.get("continental_world") if game.terrain_surface != null else null
			var limit: float = float(game.terrain_surface.map_world_half)-4.0 if is_instance_valid(mainland) else MAX_TELEPORT
			if not is_finite(x) or not is_finite(z) or absf(x) >= limit or absf(z) >= limit:
				return "Teleport is limited to the playable %.0fm region." % limit
			var city: Variant = game.terrain_surface.get("experimental_city") if game.terrain_surface != null else null
			if is_instance_valid(city) and city.contains_candidate(x,z):
				return "Preparing settlement destination." if city.queue_teleport(x,z) else "Settlement unavailable."
			var y: float = 0.0
			if words.size() == 4:
				y = clampf(words[2].to_float(), -8.0, 100.0)
			else:
				var biome: Node = game.terrain_surface
				var cell: Dictionary = biome.map_cell_at(floori(x), floori(z)) if biome != null else {}
				if cell.is_empty():
					return "Terrain unavailable there on this build."
				y = -3.60 if str(cell.get("zone", "")) == "water" else float(cell.get("ground_height", 0.0)) + 0.45
			if is_instance_valid(mainland):
				# Explicit Y cannot place a player inside solid generated terrain.
				if mainland.contains(x,z):
					var explicit_floor: bool = words.size()==4 and mainland.is_underground(Vector3(x,y,z))
					if not explicit_floor: y = maxf(y,mainland.surface_y_at(x,z)+0.45)
				return "Preparing destination X %.1f  Z %.1f" % [x,z] if mainland.queue_teleport(Vector3(x,y,z)) else "Destination unavailable."
			_move(game, Vector3(x, y, z))
			return "Teleported to X %.1f  Y %.1f  Z %.1f" % [x, y, z]
		".island":
			if words.size() != 2 or not words[1].is_valid_int():
				return "Usage: .island 1, .island 2 or .island 3"
			var number: int = words[1].to_int()
			var biome: Node = game.terrain_surface
			var remote: Variant = biome.get("archipelago") if biome != null else null
			if remote == null or remote.terrain == null:
				return "Exploration islands are available on the fractal feature branch."
			var islands: Array = remote.terrain.islands
			if number < 1 or number > islands.size():
				return "Choose an island from 1 to %d." % islands.size()
			var centre: Vector2i = islands[number - 1]["center"]
			var at: Vector3 = Vector3(float(centre.x), float(remote.terrain.height_at(centre.x, centre.y)) + 0.6, float(centre.y))
			_move(game, at)
			return "Island %d at X %d  Z %d." % [number, centre.x, centre.y]
		".map":
			if words.size() != 3 or words[1].to_lower() != "islands" or words[2].to_lower() not in ["true", "false"]:
				return "Usage: .map islands true|false"
			var map: Variant = game.get("world_map")
			if map == null or not map.has_method("set_island_circles_visible"):
				return "Island map markers are unavailable on this build."
			var enabled: bool = words[2].to_lower() == "true"
			if not map.set_island_circles_visible(enabled):
				return "Island map markers are unavailable on this build."
			return "Island map circles enabled." if enabled else "Island map circles hidden."
		".spawn":
			if words.size() != 2 or words[1].to_lower() != "overlord":
				return "Usage: .spawn overlord"
			if game.hero == null:
				return "No player is loaded."
			if not game.get_tree().get_nodes_in_group("gm_overlords").is_empty():
				return "A Overlord is already spawned. Use .despawn overlord first."
			var at: Vector3 = game.hero.global_position + Vector3(4.0, 0.0, 2.0)
			var biome: Node = game.terrain_surface
			if biome != null and biome.has_method("map_cell_at"):
				var cell: Dictionary = biome.map_cell_at(floori(at.x), floori(at.z))
				if str(cell.get("zone", "")) == "water":
					return "Stand on dry land to spawn the Overlord."
				at.y = float(cell.get("ground_height", at.y)) + 0.20
			var boss = OVERLORD.new()
			game.add_child(boss)
			boss.setup_gm(game, game.hero, at)
			return "Spawned Abyssal Overlord (GM-only test boss)."
		".despawn":
			if words.size() != 2 or words[1].to_lower() != "overlord":
				return "Usage: .despawn overlord"
			var removed: int = 0
			for existing in game.get_tree().get_nodes_in_group("gm_overlords"):
				existing.remove_from_group("gm_overlords")
				existing.queue_free()
				removed += 1
			return "Despawned %d Overlord boss(es)." % removed
		".clear":
			return "__CHAT_CLEAR__"
		_:
			return "Unknown GM command: %s — try .help" % cmd

# Choose a connected road approach, not the enemy capsule itself.
static func _site_destination(game: Node,cmd: String) -> String:
	var world: Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
	if not is_instance_valid(world): return "Underground city unavailable."
	return world.request_site_destination(cmd)

static func _move(game: Node, at: Vector3) -> void:
	if game.controls != null:
		game.controls.cancel()
	var biome: Node = game.terrain_surface
	if biome != null:
		var city: Variant = biome.get("experimental_city")
		if is_instance_valid(city): city.cancel_teleport()
		var remote: Variant = biome.get("archipelago")
		if remote != null and remote.terrain != null and remote.terrain.near_island(at):
			remote._queue_near(at)
			# The player's immediate collision chunk is first in the queue.
			remote._build_pending()
	game.hero.stop_interaction_move()
	game.hero.global_position = at
	game.hero.velocity = Vector3.ZERO
	game.hero.knockback_velocity = Vector3.ZERO
	game.camera_focus_smooth = Vector3.ZERO

## Sampler is attached only by explicit GM command and follows the game lifetime.
static func _bench(game: Node,words: PackedStringArray) -> String:
	if words.size()!=2 or words[1] not in ["start","report","stop"]:
		return "Usage: .bench start | report | stop"
	if not is_instance_valid(game): return "No active game."
	var sampler := game.get_node_or_null("RendererFrameSampler") as FRAME_SAMPLER
	if words[1]=="start":
		if sampler==null:
			sampler=FRAME_SAMPLER.new()
			sampler.name="RendererFrameSampler"
			game.add_child(sampler)
		sampler.start_capture()
		return "Benchmark started. Warm before capture; use .bench stop after your route."
	if sampler==null: return "No benchmark. Use .bench start."
	if words[1]=="stop": sampler.stop_capture()
	var report: String = sampler.report()+" | "+RENDERER_PROBE.identity()
	print(report)
	return report

static func _visibility_report(game: Node) -> String:
	if not is_instance_valid(game) or not is_instance_valid(game.terrain_surface): return "No active world."
	var world: Variant=game.terrain_surface.get("continental_world")
	if not is_instance_valid(world) or not world.initialized: return "No continental world."
	var publisher: Variant=world.stream.publisher
	var complete:=0
	var open:=0
	var limited:=0
	var unknown:=0
	for node: Node3D in publisher.residents.values():
		var key: String="city_visibility" if publisher.city_view_active and node.has_meta("has_city_view") else "physical_visibility"
		if not node.has_meta(key):
			unknown+=1
			continue
		var data: Dictionary=node.get_meta(key)
		if not data.complete:
			unknown+=1
			continue
		complete+=1
		var all_open:=true
		for row: int in data.rows:
			if row!=63: all_open=false
		if all_open: open+=1
		else: limited+=1
	var records: Dictionary={}
	var section_bounds: Dictionary={}
	for key: String in publisher.residents:
		var parts:=key.split(":")
		if parts.size()!=3: continue
		var section:=Vector3i(int(parts[0]),int(parts[1]),int(parts[2]))
		var node: Node3D=publisher.residents[key]
		var record: Dictionary={}
		# Ordinary shader-cutaway geometry can expose holes not represented
		# by physical occupancy. Treat it, stale and missing metadata as open.
		if not world.stream.pending_meshes.has(key) and publisher.city_view_active and node.has_meta("has_city_view"):
			record=node.get_meta("city_visibility",{})
		elif not world.is_underground(world.hero_world_position()) and not world.stream.pending_meshes.has(key):
			record=node.get_meta("physical_visibility",{})
		records[section]=record
		section_bounds[section]=node.global_transform*AABB(Vector3.ZERO,Vector3(16,16,16))
	var seeds: Array[Vector3i]=[]
	var camera:=game.get_viewport().get_camera_3d()
	if camera!=null:
		var p:=camera.global_position
		seeds.append(Vector3i(floori(p.x)>>4,floori(p.y)>>4,floori(p.z)>>4))
		var extent:=game.get_viewport().get_visible_rect().size
		var first:=camera.project_position(Vector2.ZERO,camera.near)
		var near_bounds:=AABB(first,Vector3.ZERO)
		for corner: Vector2 in [Vector2(extent.x,0),extent,Vector2(0,extent.y)]:
			near_bounds=near_bounds.expand(camera.project_position(corner,camera.near))
		for section: Vector3i in SECTION_GRAPH.seed_near_bounds(section_bounds,near_bounds):
			if not seeds.has(section): seeds.append(section)
	else:
		for section: Vector3i in records: seeds.append(section)
	var started:=Time.get_ticks_usec()
	var graph:=SECTION_GRAPH.traverse(records,seeds)
	var elapsed:=Time.get_ticks_usec()-started
	return "Visibility diagnostic only | complete %d | fully open %d | limited %d | unknown %d | graph candidates %d/%d (%dus) | no graph culling applied" % [complete,open,limited,unknown,records.size()-graph.visible.size(),records.size(),elapsed]

static func _camera_command(game: Node,words: PackedStringArray) -> String:
	var usage: String="Usage: .cam [zoom|rotation] lock|unlock|toggle|true|false|status"
	if not is_instance_valid(game.camera): return "Camera unavailable."
	var target: String="both"
	var action: String="status"
	if words.size()==2: action=words[1].to_lower()
	elif words.size()==3:
		target=words[1].to_lower()
		action=words[2].to_lower()
		if target not in ["zoom","rotation"]: return usage
	elif words.size()>3: return usage
	if action not in ["lock","unlock","toggle","true","false","status"]: return usage
	if action!="status":
		var lock: bool=action in ["lock","true"]
		if action=="toggle":
			lock=not game.camera_zoom_locked if target=="zoom" else not game.camera_rotation_locked if target=="rotation" else not game.gameplay_camera_budget
		if target in ["both","rotation"]: game.set_camera_rotation_lock(lock)
		if target in ["both","zoom"]: game.set_camera_zoom_lock(lock)
	return "Camera rotation %s | zoom %s | size %.1f | far %.1f" % ["locked" if game.camera_rotation_locked else "unlocked","locked" if game.camera_zoom_locked else "unlocked",game.camera.size,game.camera.far]

static func _render_command(game: Node,words: PackedStringArray) -> String:
	var usage: String="Usage: .render scale 50|67|75|85|90|95|100 | shadows on|off|1024|2048|4096|default | water|foliage|cutaway on|off | bias default|balanced|normal|strong|status | sun freeze|run | status"
	var vp:=game.get_viewport()
	if words.size()==1 or (words.size()==2 and words[1]=="status"): return QUALITY_BUDGET.status(vp)
	if words.size()!=3: return usage
	match words[1]:
		"bias":
			var day:Variant=game.get("day_night")
			if not is_instance_valid(day) or not is_instance_valid(day.sunlight): return "Sunlight unavailable."
			var camera_budget=preload("res://scripts/world/renderer_camera_budget.gd")
			if words[2]!="status" and not camera_budget.apply_shadow_bias(day.sunlight,words[2]): return usage
			return camera_budget.shadow_bias_status(day.sunlight)
		"sun":
			if words[2] not in ["freeze","run"]: return usage
			var day:Variant=game.get("day_night")
			if not is_instance_valid(day) or not day.has_method("set_sun_diagnostic"): return "Sunlight diagnostic unavailable."
			day.set_sun_diagnostic(words[2]=="freeze")
			return "Outdoor sun direction %s (world clock unchanged)." % ("frozen" if words[2]=="freeze" else "running")
		"foliage","cutaway":
			if words.size()!=3 or words[2] not in ["on","off"]: return usage
			var method:String="set_foliage_diagnostic" if words[1]=="foliage" else "set_cutaway_diagnostic"
			if not game.has_method(method): return "Diagnostic unavailable."
			game.call(method,words[2]=="on")
			return "Local %s %s (visual diagnostic only; physics unchanged)." % [words[1],words[2]]
		"water":
			if words[2] not in ["on","off"]: return usage
			var terrain: Variant = game.get("terrain_surface")
			if not is_instance_valid(terrain) or not terrain.has_method("_water_material"): return "Water diagnostic unavailable."
			var material: ShaderMaterial = terrain._water_material()
			if material == null: return "Water diagnostic unavailable."
			material.set_shader_parameter("diagnostic_hide_water",words[2]=="off")
			return "Water rendering %s (diagnostic; water gameplay unchanged)." % words[2]
		"scale":
			if not words[2].is_valid_int() or not QUALITY_BUDGET.set_scale(vp,words[2].to_int()): return usage
		"shadows":
			if words[2] in ["on","off"]:
				if not game.has_method("set_shadow_diagnostic"): return "Shadow diagnostic unavailable."
				game.set_shadow_diagnostic(words[2]=="on")
				return "Shadow casting %s (diagnostic; on restores the normal shadow budget)." % words[2]
			if words[2]=="default":
				if not QUALITY_BUDGET.set_atlas(vp,0): return "Shadow atlas unavailable."
			elif not words[2].is_valid_int() or words[2].to_int()==0 or not QUALITY_BUDGET.set_atlas(vp,words[2].to_int()): return usage
		_: return usage
	return QUALITY_BUDGET.status(vp)
