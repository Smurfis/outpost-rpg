extends "res://scripts/debug/outpost_city_voxel_playtest.gd"
var fixture_slot := ""
var fixture_elapsed := 0.0
var fixture_phase := 0
var encounter_feet := Vector3.INF

func _database_filename() -> String:
	return "city_native_"+fixture_slot+".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/city_native_"+fixture_slot+"_ledger"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--city-native-slot="):
			fixture_slot = arg.get_slice("=",1)
	if not fixture_slot.is_valid_identifier():
		push_error("City native test requires an isolated slot")
		get_tree().quit(1)
		return
	super._ready()

func _spawn_surface_wildlife() -> void:
	pass

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	fixture_elapsed += delta
	if failed or fixture_elapsed>120.0:
		push_error("VOXEL CITY NATIVE TEST FAILED: "+notice)
		get_tree().quit(1)
		return
	if not active or saving:
		return
	var gate := Vector3i(CITY_PLAN.GATE_X,city_snapshot.gate_floor,CITY_PLAN.GATE_Z)
	var at := Vector3(gate)+Vector3(0.5,1.8,0.5)
	if fixture_phase==0:
		viewer.global_position = at
		fixture_phase = 1
		return
	if fixture_phase==1:
		if not terrain.is_area_meshed(AABB(at-Vector3(2,2,2),Vector3(4,4,4))) or not _editable(gate):
			return
		var expected: int = city_snapshot.cells.get(gate,0)
		if expected==0 or tool.get_voxel(gate)!=expected or tool.get_voxel(gate+Vector3i.UP)!=0:
			push_error("Native gate cells differ from WFC snapshot")
			get_tree().quit(1)
			return
		var ray := PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*2.5,1,[player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or absf(hit.position.y-float(gate.y+1))>0.15:
			return
		player.global_position=at
		player.velocity=Vector3.ZERO
		viewer.position=Vector3.ZERO
		fixture_phase=2
		return
	if fixture_phase==2:
		_update_cutaway()
		if "--native-distant-lod" in OS.get_cmdline_user_args():
			if not is_instance_valid(native_lod):
				push_error("Native LOD signals unavailable")
				get_tree().quit(1)
				return
			var floor_cell:=Vector3i((player.global_position-Vector3.UP*0.825).floor())
			native_lod.tick(0.2,player.global_position,viewer.global_position,_native_view_distance(),not map_is_underground(floor_cell),ledger.edited_lod_columns)
			if not native_lod.nodes.is_empty() or not map_is_underground(floor_cell):
				push_error("Native distant terrain visible underground")
				get_tree().quit(1)
				return
			print("VOXEL CITY NATIVE LOD UNDERGROUND PASS")
		var screen := get_viewport().get_visible_rect().size*0.5
		if not cut_active or _world_ray_origin(screen).y>cut_y+0.01:
			push_error("Native city cutaway/pick origin mismatch")
			get_tree().quit(1)
			return
		if local_cutaway:
			var ray := camera.project_ray_normal(screen)
			var outside := Vector3(aperture_center.x+aperture_radius+2.0,cut_y,aperture_center.y)-ray*10.0
			if CAMERA_APERTURE.hides(outside,true,true,aperture_direction,cut_y,aperture_center,aperture_radius) or CAMERA_APERTURE.pick_origin(outside,ray,true,true,cut_y,aperture_center,aperture_radius)!=outside:
				push_error("Local cutaway hid or skipped distant overburden")
				get_tree().quit(1)
				return
			if not bool(cut_material.get_shader_parameter("cutaway_local")):
				push_error("Local cutaway shader was not enabled")
				get_tree().quit(1)
				return
			print("VOXEL CITY LOCAL CUTAWAY PASS")
		if water_enabled:
			if native_water==null or not is_instance_valid(native_water_surface):
				push_error("Native City water controller missing")
				get_tree().quit(1)
				return
			var wet:=gate+Vector3i.UP
			var counts: Dictionary=ledger.state.counts.duplicate()
			var sequence: int=ledger.state.seq
			if not _pour_native_water(wet) or _native_water_amount(wet)!=NATIVE_WATER_FLOW.CAPACITY or _pour_native_water(gate):
				push_error("City water did not respect actual gate terrain")
				get_tree().quit(1)
				return
			if _placement_error(wet,STONE)!="Drain water before placing a block" or _hop_error(wet,STONE)!="Drain water before placing a block" or not _gravity_obstructed(wet):
				push_error("Wet cell placement guards failed")
				get_tree().quit(1)
				return
			_tick_native_water(0.2)
			var sum:=0
			for cell: Vector3i in native_water.levels:
				sum+=native_water.amount(cell)
				if not _editable(cell) or tool.get_voxel(cell)!=AIR:
					push_error("Water changed or occupied solid native terrain")
					get_tree().quit(1)
					return
			if sum!=NATIVE_WATER_FLOW.CAPACITY or native_water_surface.mesh==null or not bool(native_water_surface.water_material.get_shader_parameter("cutaway_enabled")) or bool(native_water_surface.water_material.get_shader_parameter("cutaway_local"))!=local_cutaway or ledger.state.seq!=sequence or ledger.state.counts!=counts:
				push_error("Water mesh, cutaway, conservation or inventory failed")
				get_tree().quit(1)
				return
			request_native_water("drain")
			_tick_native_water(0.2)
			if native_water.total!=0 or native_water_surface.mesh!=null:
				push_error("Native City water drain failed")
				get_tree().quit(1)
				return
			print("VOXEL CITY NATIVE WATER PASS")
		cut_requested=false
		_update_cutaway()
		if cut_active or tool.get_voxel(gate)!=city_snapshot.cells.get(gate):
			push_error("Cutaway changed actual voxel data")
			get_tree().quit(1)
			return
		# Real underground floor discovery, independent of cutaway state.
		# Extinguishing the torch stops newly visible underground samples.
		native_torch_auto=false
		native_torch_on=false
		actor.set_torch(false)
		if _map_visible_floor(gate,int(tool.get_voxel(gate))):
			push_error("Dark underground floor revealed with torch off")
			get_tree().quit(1)
			return
		native_torch_auto=true
		_tick_exploration_map(0.31)
		_flush_exploration_map()
		if not native_torch_on:
			push_error("Automatic underground torch did not light")
			get_tree().quit(1)
			return
		if int(ledger.rpg_explored.get(gate,0))<EXPLORE_MAP.UNDERGROUND or ledger.rpg_explored.has(gate+Vector3i(20,0,0)):
			push_error("Native underground exploration revealed wrong strata or distant fog")
			get_tree().quit(1)
			return
		var map = hud.exploration_minimap
		map._process(0.4)
		map._process(0.4)
		if not map.underground or map.texture==null:
			push_error("Native Diorama minimap failed underground mode")
			get_tree().quit(1)
			return
		var builds: int=map.relief_builds
		for i in range(10):
			map._process(0.4)
		if map.relief_builds!=builds:
			push_error("Stationary minimap rebuilt unchanged texture")
			get_tree().quit(1)
			return
		print("VOXEL CITY NATIVE MINIMAP CACHE PASS")
		print("VOXEL CITY NATIVE MINIMAP PASS")
		hud.toggle_diorama()
		var expanded= hud.expanded_map
		if not hud.map_open() or not expanded.local.has(gate) or expanded.geometry.is_empty() or _movement_input()!=Vector2.ZERO:
			push_error("Native expanded Diorama map failed")
			get_tree().quit(1)
			return
		var known_count: int=expanded.known.size()
		if not expanded.tunnel.has(gate):
			push_error("Native X-ray did not select the current tunnel")
			get_tree().quit(1)
			return
		var focused: Dictionary=expanded.tunnel.duplicate()
		var camera_focus: Vector3=expanded.focus
		expanded.step_floor(1)
		var rendered: Dictionary={}
		for tile in expanded.geometry:
			rendered[tile.cell]=true
		for cell in focused:
			if not rendered.has(cell):
				push_error("Focused tunnel clipped away")
				get_tree().quit(1)
				return
		if expanded.focus!=camera_focus:
			push_error("Clipping translated the Diorama camera")
			get_tree().quit(1)
			return
		expanded.toggle_overview()
		expanded.rotate_map()
		expanded.step_floor(1)
		if expanded.known.size()!=known_count or expanded.overview:
			push_error("Diorama floor selection changed discovery")
			get_tree().quit(1)
			return
		hud.toggle_diorama()
		if hud.map_open():
			push_error("Diorama map failed to close")
			get_tree().quit(1)
			return
		print("VOXEL CITY NATIVE DIORAMA PASS")
		if city_population.rows.is_empty():
			push_error("Native city has no supported population markers")
			get_tree().quit(1)
			return
		var closest := INF
		for marker in city_population.rows:
			var feet := Vector3(CITY_PLAN.ORIGIN)+Vector3(marker.position)+Vector3(0.5,0,0.5)
			var distance := feet.distance_to(player.global_position)
			if distance<closest:
				closest=distance
				encounter_feet=feet
		viewer.global_position=encounter_feet
		fixture_phase=3
		return
	if fixture_phase==3:
		if not native_actor_motion_ready(encounter_feet):
			return
		var origin := Vector3i(encounter_feet.floor())
		for x in range(-5,6):
			for z in range(-5,6):
				if absi(x)+absi(z)<3 or absi(x)+absi(z)>6:
					continue
				for dy in [0,-1,1,-2,2]:
					var cell := origin+Vector3i(x,dy,z)
					if not city_navigation.walkable(cell):
						continue
					var feet := Vector3(cell)+Vector3(0.5,0,0.5)
					if not native_actor_motion_ready(feet):
						continue
					var ray := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.2,feet-Vector3.UP*0.3,1,[player.get_rid()])
					var hit := get_world_3d().direct_space_state.intersect_ray(ray)
					if hit.is_empty() or absf(hit.position.y-feet.y)>0.15:
						continue
					player.global_position=feet+Vector3.UP*0.8
					player.velocity=Vector3.ZERO
					viewer.position=Vector3.ZERO
					fixture_phase=4
					return
		return
	if fixture_phase==4:
		for id in city_population.actors:
			var goblin = city_population.actors[id]
			if not is_instance_valid(goblin) or not goblin.admitted or not goblin.alive:
				continue
			if is_instance_valid(goblin.render_batch):
				var batch=goblin.render_batch
				batch.sync_pose()
				var writes: int=batch.pose_writes
				var skips: int=batch.pose_skips
				batch.sync_pose()
				if batch.pose_writes!=writes or batch.pose_skips<=skips:
					push_error("Unchanged goblin pose was rewritten")
					get_tree().quit(1)
					return
				print("VOXEL CITY NATIVE POSE CACHE PASS")
			var xp: int = ledger.rpg_xp
			goblin.receive_damage(goblin.hp+1.0)
			if not ledger.rpg_defeated_city.has(id) or ledger.rpg_xp!=xp+12 or ledger.begin_rpg_kill(id):
				push_error("Native goblin defeat receipt failed")
				get_tree().quit(1)
				return
			var reopened := LEDGER.new()
			if not reopened.open(_journal_folder(),false) or not reopened.rpg_defeated_city.has(id) or reopened.rpg_xp!=xp+12:
				push_error("Native goblin defeat not replayed")
				get_tree().quit(1)
				return
			print("VOXEL CITY NATIVE POPULATION PASS id=",id)
			print("VOXEL CITY NATIVE TEST PASS")
			get_tree().quit(0)
			return
