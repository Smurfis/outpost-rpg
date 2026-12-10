extends SceneTree
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const REG=preload("res://scripts/dungeons/world_site_registry.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")

func _initialize() -> void:
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",not ("exchange_reload" in OS.get_cmdline_user_args() or "resume" in OS.get_cmdline_user_args() or "full" in OS.get_cmdline_user_args() or "interrupt" in OS.get_cmdline_user_args() or "corrupt" in OS.get_cmdline_user_args()))
	call_deferred("_run")

func _run() -> void:
	var corrupt := "corrupt" in OS.get_cmdline_user_args()
	var full := "full" in OS.get_cmdline_user_args()
	var interrupt := "interrupt" in OS.get_cmdline_user_args()
	var resume := "resume" in OS.get_cmdline_user_args() or full or interrupt or corrupt
	var path := "user://recovery-v2-player.json"
	if corrupt:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var rows: Array = raw.get("player_voxel_region_manifest",{}).get("pages",[])
		if rows.is_empty(): _fail("No regional page to corrupt"); return
		var row: Array = rows[0]
		var page: String = (path+".regions").path_join("%s_%s" % [row[0],row[1]]).path_join(str(row[2])+".json")
		var file := FileAccess.open(page,FileAccess.WRITE)
		if file == null: _fail("Could not corrupt isolated page"); return
		file.store_string("invalid page")
		file.close()
	var before := FileAccess.get_file_as_string(path)
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_path=path
	game.get_node("Dungeons").save_path="user://recovery-v2-dungeons.json"
	root.add_child(game)
	if corrupt:
		if not game.island_recovery_invalid or is_instance_valid(game.terrain_surface) or FileAccess.get_file_as_string(path) != before:
			_fail("Invalid regional data did not preserve a closed recovery"); return
		print("OUTPOST RECOVERY V2 PASS corrupt (expected error above)")
		game.queue_free()
		await process_frame
		quit(0)
		return
	var island = game.terrain_surface.archipelago
	var mainland = game.terrain_surface.continental_world
	if "exchange" in OS.get_cmdline_user_args() or "exchange_reload" in OS.get_cmdline_user_args():
		for tick in 1200:
			if not mainland.pending_teleport.is_finite(): break
			await physics_frame
		var trial := Rect2i(288,-192,48,48)
		var start := Vector3(284.5,island.terrain.height_at(284,-186)+0.1,-185.5)
		game.hero.global_position=start
		island.prepare_arrival(start)
		var retained := []
		for key: Vector2i in island._loaded:
			if not trial.has_point(key): continue
			for node: Node in island._loaded[key]:
				if not (str(node.name).begins_with("IslandRock_") or str(node.name).begins_with("IslandShadow_") or str(node.name).begins_with("IslandCollision_")): retained.append(node)
		for tick in 1000:
			if retained.is_empty() and not mainland.island_handoff_plan.is_empty():
				for key: Vector2i in mainland.island_handoff_plan.members_by_chunk:
					for member: Node in island._loaded[key]:
						if member not in mainland.island_handoff_plan.retire: retained.append(member)
			if mainland.island_recovery_native_ready: break
			await physics_frame
		if not mainland.island_recovery_native_ready:
			print("HANDOFF DIAG safe=",mainland.island_handoff_actor_safe(trial)," plan=",mainland.island_handoff_plan.keys()," owned=",island.owned_areas," ready=",mainland.stream.owner_handoff_ready()," coverage=",island.section_handoff_coverage(trial,mainland.stream).keys()," position=",game.hero.global_position)
			_fail("Live exchange did not reopen"); return
		if "kill_after_release" in OS.get_cmdline_user_args():
			print("INJECTED TERMINATION AFTER RELEASE")
			OS.kill(OS.get_process_id())
			return
		for node in retained:
			if not is_instance_valid(node) or not node.is_inside_tree(): _fail("Live exchange lost a prop"); return
		for key: Vector2i in island._loaded:
			if not trial.has_point(key): continue
			for node: Node in island._loaded[key]:
				if str(node.name).begins_with("IslandCollision_"): _fail("Duplicate legacy collider"); return
		if not await _walk_boundary(game,island,trial): _fail("Live exchange crossing failed"); return
		if "stream_trip" in OS.get_cmdline_user_args():
			game.hero.global_position=Vector3(-0.5,1,79.5)
			for tick in 500:
				if not mainland.island_recovery_native_ready and mainland.island_recovery_coverage.is_empty(): break
				await physics_frame
			if mainland.island_recovery_native_ready or not is_instance_valid(island.recovery_barrier): _fail("Departed exchange stayed open"); return
			for node: Node in mainland.stream.publisher.residents.values():
				if trial.has_point(Vector2i(floori(node.position.x),floori(node.position.z))): _fail("Departed resident retained"); return
			game.hero.global_position=start
			for tick in 1400:
				if mainland.island_recovery_native_ready: break
				await physics_frame
			if not mainland.island_recovery_native_ready or not await _walk_boundary(game,island,trial): _fail("Streamed exchange failed return crossing"); return
		if "edit_crash" in OS.get_cmdline_user_args():
			await _edit_crash(game,island,mainland)
			return
		if not game._save(false): _fail("Post-exchange save failed"); return
		var border := Vector3i(trial.position.x,14,trial.position.y+5)
		var visible_count: int = mainland.stream.visible_sections.size()
		if not game.building._reserved_island_cell(border) or game.building._reserved_island_cell(border+Vector3i.LEFT) or game.building.can_place(border) or game.building._request_terrain(border,0,"stone") or mainland.stream.visible_sections.size()!=visible_count:
			_fail("Reserved edge admitted legacy placement or requested foreign sections"); return
		if game.building._island_edit_blocker(border+Vector3i.LEFT)!=&"outside_owner" or game.building._island_edit_blocker(border)!=(&"column_coverage" if mainland.column_recovery!=null else &"owner_boundary"):
			_fail("Ownership rejection receipt did not identify the actual boundary"); return
		if "build_controls" in OS.get_cmdline_user_args():
			if not await _build_controls(game): _fail("Build mode / wheel input failed"); return
		if "build_touch" in OS.get_cmdline_user_args():
			if not await _build_touch_controls(game): _fail("Touch construction controls failed"); return
		if "build_jump" in OS.get_cmdline_user_args():
			if not await _build_jump(game): _fail("Construction-only jump failed"); return
		if "bridge_side" in OS.get_cmdline_user_args():
			if not await _bridge_side(game,island,mainland): _fail("Face bridge / no-auto-support regression"); return
		if "jump_place" in OS.get_cmdline_user_args() or "jump_place_cancel" in OS.get_cmdline_user_args():
			if not await _jump_place(game,island,mainland,"jump_place_cancel" in OS.get_cmdline_user_args()): _fail("Native underfoot jump placement failed"); return
		if "tool_wear_reload" in OS.get_cmdline_user_args():
			if game.construction_tool_remaining("pickaxe")!=2: _fail("Construction tool condition failed reload"); return
		if "placed_mining" in OS.get_cmdline_user_args() or "placed_tool_mining" in OS.get_cmdline_user_args():
			if not await _placed_mining(game,island,mainland,"placed_tool_mining" in OS.get_cmdline_user_args()): _fail("Placed block hardness / cancellation failed"); return
		if "pointer" in OS.get_cmdline_user_args():
			if not await _pointer_edit(game,island): _fail("Desktop pointer edit failed"); return
		if "edit" in OS.get_cmdline_user_args():
			var cell := Vector3i(290,island.terrain.height_at(290,-187),-187)
			var store = mainland.stream.streamer.world.voxels
			var item := "wood" if "wood" in OS.get_cmdline_user_args() else "dirt" if "dirt" in OS.get_cmdline_user_args() else "stone"
			var id:int=game.building.DROPS.MATERIALS[item]
			game.building.selected_item=item
			if "load_block" not in OS.get_cmdline_user_args():
				game.inventory[item]=3
				if not game.building._request_terrain(cell,id,item): _fail("Owned placement rejected"); return
				for tick in 300:
					if game.building.pending_terrain.is_empty(): break
					await physics_frame
			if store.voxel_at(cell)!=id or game.inventory[item]!=2: _fail("Placement did not commit inventory and voxel"); return
			await physics_frame
			await physics_frame
			var center := Vector3(cell)+Vector3(0.5,0,0.5)
			var ray := PhysicsRayQueryParameters3D.create(center+Vector3.UP*3,center-Vector3.UP*2,1)
			var hit := root.world_3d.direct_space_state.intersect_ray(ray)
			if hit.is_empty() or not hit.collider.get_meta("physical_voxel_section",false) or absf(hit.position.y-cell.y-1)>0.01: _fail("Placed block missing native pick surface"); return
			if "save_block" in OS.get_cmdline_user_args():
				if not game._save(false): _fail("Block checkpoint failed"); return
				print("OWNED BLOCK CHECKPOINT PASS ",cell)
				game.queue_free()
				await process_frame
				quit()
				return
			var before_break := _material_total(game,item)
			if not game.building._request_terrain(cell,0,item): _fail("Owned break rejected"); return
			for tick in 300:
				if game.building.pending_terrain.is_empty(): break
				await physics_frame
			if store.voxel_at(cell)!=0 or _material_total(game,item)!=before_break+1: _fail("Break did not remove voxel and drop stone"); return
			await physics_frame
			await physics_frame
			hit = root.world_3d.direct_space_state.intersect_ray(ray)
			if hit.is_empty() or absf(hit.position.y-cell.y)>0.01: _fail("Broken block retained a collider"); return
			print("OWNED BUILD BREAK PASS ",cell)
		print("LIVE EXCHANGE PASS retained=",retained.size())
		game.queue_free()
		await process_frame
		quit()
		return
	var surface := "surface" in OS.get_cmdline_user_args()
	if surface: OS.set_environment("OUTPOST_RECOVERY_RELEASE","1")
	var area := Rect2i(144,48,48,48)
	if surface:
		area.position = Vector2i(288,-192)
	var edit_cell := Vector3i(area.position.x+16,5,area.position.y+12)
	var edit_section := Vector3i(edit_cell.x >> 4,edit_cell.y >> 4,edit_cell.z >> 4)
	var edit_key: String = mainland._key(edit_section)
	if resume:
		if not game.island_recovery_validated or island.recovery_areas != [area] or not is_instance_valid(island.recovery_barrier):
			_fail("Restart did not validate and retain reservation"); return
		if mainland.stream.region_cache == null or mainland.stream.island_topology_binding.is_empty() or not mainland.stream.island_topology_current():
			_fail("Regional edit source and topology were not attached"); return
		if not mainland.island_recovery_pages_ready.has(area.position) or not mainland.stream.streamer.world.voxels.edits.has(edit_key):
			_fail("Required regional edit page was not admitted at startup"); return
		var coverage: Array[Vector3i] = mainland.island_recovery_sections(area)
		if coverage.size() < 18 or coverage.size() > mainland.stream.MAX_VISIBLE or edit_section not in coverage:
			_fail("Recovery footprint omitted saved edit or surface sections"); return
		if interrupt:
			var count := 0
			for tick in 900:
				count=mainland.stream.publisher.residents.size()
				if count>0 and count<coverage.size(): break
				await physics_frame
			if count<=0 or count>=coverage.size() or not is_instance_valid(island.recovery_barrier):
				_fail("Could not observe partial recovery behind barrier"); return
			print("OUTPOST RECOVERY V2 PASS interrupt after ",count," sections")
			game.queue_free()
			await process_frame
			quit(0)
			return
		if full:
			for tick in 1800:
				if mainland.island_recovery_collision_complete(): break
				await physics_frame
			if not mainland.island_recovery_collision_complete() or mainland.island_recovery_coverage.size() != coverage.size() or not is_instance_valid(island.recovery_barrier):
				_fail("Complete native recovery coverage did not become ready behind barrier"); return
			if not mainland.island_recovery_coverage_current():
				_fail("Complete recovery failed fresh footprint validation"); return
			var missing_key: String = mainland._key(coverage[0])
			var saved_pin = mainland.stream.recovery_pins[missing_key]
			mainland.stream.recovery_pins.erase(missing_key)
			if mainland.island_recovery_coverage_current():
				_fail("Missing recovery pin passed fresh validation"); return
			mainland.stream.recovery_pins[missing_key] = saved_pin
			var saved_coverage = mainland.island_recovery_coverage[missing_key]
			mainland.island_recovery_coverage.erase(missing_key)
			if mainland.island_recovery_coverage_current():
				_fail("Incomplete recovery footprint passed fresh validation"); return
			mainland.island_recovery_coverage[missing_key] = saved_coverage
			if not mainland.island_recovery_coverage_current():
				_fail("Restored recovery footprint did not validate"); return
			if mainland.stream.hide_section(coverage[0]):
				_fail("Ordinary streaming evicted a pinned recovery section"); return
			if surface:
				var approach := Vector3(area.position.x-8,5,area.position.y+12)
				mainland._plan_window(approach)
				if not mainland.island_recovery_native_ready or is_instance_valid(island.recovery_barrier) or not island._recovery_blocks_chunk(area.position):
					print("release safety=",mainland.island_handoff_actor_safe(area)," coverage=",mainland.island_recovery_coverage_current()," pending=",mainland.pending_teleport," cave_count=",island.terrain.caves.floors.keys().filter(func(p): return area.grow(3).has_point(p)).size()," navigating=",game.controls.navigating," velocity=",game.hero.velocity); _fail("Eligible surface footprint did not release safely"); return
				mainland._plan_window(Vector3.ZERO)
				if mainland.island_recovery_native_ready or not is_instance_valid(island.recovery_barrier) or not mainland.stream.recovery_pins.is_empty():
					_fail("Departed footprint did not close before eviction"); return
				for section: Vector3i in coverage:
					if mainland.stream.publisher.residents.has(mainland._key(section)):
						_fail("Stream-out retained an owned resident"); return
				mainland._plan_window(approach)
				for tick in 1800:
					if mainland.island_recovery_collision_complete(): break
					await physics_frame
				mainland._plan_window(approach)
				if not mainland.island_recovery_native_ready or mainland.stream.streamer.world.voxels.voxel_at(edit_cell) != 3:
					_fail("Stream-in lost the saved edit or failed to reopen"); return
				if "walk" in OS.get_cmdline_user_args():
					var crossed: bool = await _walk_boundary(game, island, area)
					if not crossed:
						_fail("Player did not cross recovered land boundary"); return
					if not game._save(false):
						_fail("Post-release checkpoint failed"); return
					var saved := PROGRESS.load_progress(path,false)
					if not RES.decode(saved.get("island_ownership")).ok:
						_fail("Post-release checkpoint lost ownership"); return
			print("RECOVERY FULL SECTION COUNT ",coverage.size())
			print("OUTPOST RECOVERY V2 PASS full")
			game.queue_free()
			await process_frame
			quit(0)
			return
		# Exercise the real stream while the pending barrier remains intact.
		mainland.set_physics_process(false)
		var section := Vector3i(10,0,3)
		if not mainland.stream.show_section(section,1000):
			_fail("Recovery section was not admitted"); return
		for tick in 600:
			if mainland.stream.is_physics_ready(section): break
			await physics_frame
		if not mainland.stream.is_physics_ready(section) or mainland.stream.streamer.world.voxels.voxel_at(Vector3i(160,5,60)) != 3:
			_fail("Saved regional edit was not replayed before publication"); return
		var resident: Node = mainland.stream.publisher.residents.get("10:0:3")
		var bodies := resident.find_children("*","StaticBody3D",true,false) if resident != null else []
		var visual := resident.get_node_or_null("PhysicalVisual") as MeshInstance3D if resident != null else null
		if bodies.size()!=1 or not bodies[0].get_meta("voxel_tools_collision",false) or visual == null or visual.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_fail("Native collision or shadow-casting visual missing"); return
		if mainland._home_ready(Vector3(140,2,60),Vector3(200,2,60)):
			_fail("Validated reservation was released without collision"); return
	else:
		var binding: Dictionary = island.capture_section_topology(game.get_node("Dungeons"))
		if binding.is_empty(): _fail("No validated site binding"); return
		game.island_recovery_record={"version":2,"world_seed":binding.world_seed,"site_id":binding.site_id,"cycle":binding.cycle,"layout_seed":binding.layout_seed,"generator_version":REG.GENERATOR_VERSION,"topology_digest":RES.topology_digest(binding.caves),"roads_digest":RES.roads_digest(island.terrain.planned_roads),"areas":[[area.position.x,area.position.y]]}
		var cache = mainland.stream.region_cache
		if cache == null or not cache.ensure_sections([[edit_section.x,edit_section.y,edit_section.z]]): _fail("Could not admit edit region"); return
		if not mainland.stream.streamer.world.voxels.set_edit(edit_cell,3): _fail("Could not prepare saved edit"); return
		cache.mark_cell(edit_cell.x,edit_cell.z)
		mainland.pending_teleport=Vector3.INF
		var wrote: bool = game._save(false,"transaction" in OS.get_cmdline_user_args())
		var saved: Dictionary = PROGRESS.load_progress(path,false)
		if not wrote or not RES.decode(saved.get("island_ownership")).ok:
			print("V2 DIAGNOSTIC wrote=",wrote," record=",game.island_recovery_record," saved=",saved.get("island_ownership"))
			_fail("Could not write isolated recovery record"); return
	print("OUTPOST RECOVERY V2 PASS ","resume" if resume else "prepare")
	game.queue_free()
	await process_frame
	quit(0)

func _edit_crash(game,island,mainland) -> void:
	var args := OS.get_cmdline_user_args()
	var cell := Vector3i(290,island.terrain.height_at(290,-187),-187)
	var store = mainland.stream.streamer.world.voxels
	var placing := "place" in args
	var after := "after" in args
	# CODEX REVIEW: optional stone_tool variant proves that tool wear shares
	# the existing terrain/inventory/drop checkpoint. Sand remains unchanged.
	var with_tool:bool="stone_tool" in args
	var item:String="stone" if with_tool else "sand"
	var material:int=int(game.building.DROPS.MATERIALS[item]) if placing else 0
	game.building.selected_item=item
	if "verify" in args:
		var oracle := FileAccess.open("user://edit-crash-oracle.json",FileAccess.READ)
		if oracle==null: _fail("Missing oracle"); return
		var state: Dictionary = JSON.parse_string(oracle.get_as_text())
		var drop_total := 0
		for row in game.building.drops.stacks:
			if row.item==item: drop_total+=int(row.amount)
		var expected := int(state.total) + (1 if after and not placing else -1 if after else 0)
		if store.voxel_at(cell)!=(material if after else int(state.voxel)) or int(game.inventory.get(item,0))+drop_total!=expected:
			_fail("Recovery mismatch for "+str(args)); return
		if with_tool and game.construction_tool_remaining("pickaxe")!=int(state.condition)-(1 if after and not placing else 0):
			_fail("Tool wear diverged from terrain checkpoint for "+str(args)); return
		print("EDIT CRASH VERIFY PASS ",args)
		game.queue_free()
		await process_frame
		quit()
		return
	var initial_id:int = store.voxel_at(cell)
	if initial_id != (0 if placing else int(game.building.DROPS.MATERIALS[item])):
		_fail("Crash fixture requires an empty placement cell or the matching saved material"); return
	if placing: game.inventory[item]=3
	if with_tool:
		game.inventory.pickaxe=1
		game.equipment.tool_mining="pickaxe"
		game.construction_tool_condition["pickaxe"]=3
	var count := int(game.inventory.get(item,0))
	for row in game.building.drops.stacks:
		if row.item==item: count+=int(row.amount)
	if not game._save(false): _fail("Crash baseline save failed"); return
	var oracle := FileAccess.open("user://edit-crash-oracle.json",FileAccess.WRITE)
	oracle.store_string(JSON.stringify({"voxel":store.voxel_at(cell),"total":count,"condition":game.construction_tool_remaining("pickaxe")}))
	oracle.close()
	if "published" in args:
		mainland.stream.edit_published.connect(func(_cell,_id):
			if game._save(false): _fail("Partial transaction could save"); return
			_interrupt_edit("published"),CONNECT_ONE_SHOT)
	if not game.building._request_terrain(cell,material,item,false,"pickaxe" if with_tool and not placing else ""): _fail("Crash edit rejected"); return
	if "staged" in args:
		if game._save(false): _fail("Staged edit allowed a partial save"); return
		_interrupt_edit("staged")
		return
	if after:
		for tick in 300:
			await physics_frame
			if game.building.pending_terrain.is_empty() and store.voxel_at(cell)==material:
				_interrupt_edit("after")
				return
	await create_timer(3).timeout
	_fail("Did not reach edit termination point")

func _interrupt_edit(stage:String) -> void:
	print("EDIT TERMINATING ",stage)
	OS.kill(OS.get_process_id())

# Isolated restored-RPG test using the real keyboard router and material wheel.
# Separate from pointer/terrain assertions: does not edit terrain.
func _touch_button(index:int, point:Vector2, down:bool, cancelled:bool=false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	event.canceled = cancelled
	root.push_input(event,true)

func _build_touch_controls(game) -> bool:
	game.controls.set_desktop(false)
	game.building.set_enabled(false)
	await process_frame
	await process_frame
	var button:Button = game.hud.mobile_build_button
	if not button.is_visible_in_tree(): return false
	var point := button.get_global_rect().get_center()
	_touch_button(1,point,true)
	_touch_button(1,point,false,true)
	if game.building.enabled or game.hud.build_touch_finger != -1: return false
	_touch_button(1,point,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = point + Vector2(32,0)
	root.push_input(drag,true)
	_touch_button(1,point,false)
	if game.building.enabled: return false
	_touch_button(1,point,true)
	_touch_button(2,point,true)
	_touch_button(2,point,false)
	if game.hud.build_touch_finger != 1 or game.building.enabled: return false
	_touch_button(1,point,false)
	if not game.building.enabled: return false
	_touch_button(1,point,true)
	if game.hud.build_touch_finger!=1:
		print("TOUCH hold missed press rect=",button.get_global_rect()," point=",point," modal=",game.controls.modal_open()); return false
	var pressed_at:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-pressed_at < 450: await process_frame
	print("TOUCH hold finger=",game.hud.build_touch_finger," rect=",button.get_global_rect()," point=",point," cancelled=",game.hud.build_touch_cancelled," modal=",game.controls.modal_open())
	_touch_button(1,point,false)
	if not game.hud.build_wheel_open() or not game.controls.modal_open(): return false
	var wheel:Control=game.hud.build_material_wheel
	var stone_index:int=wheel.ITEMS.find("stone")
	var angle:float=-PI*0.5+TAU*stone_index/wheel.ITEMS.size()
	var choice:=wheel.size*0.5+Vector2.from_angle(angle)*float(wheel._radius())*0.69
	var mouse_release:=InputEventMouseButton.new()
	mouse_release.button_index=MOUSE_BUTTON_LEFT
	mouse_release.position=choice
	root.push_input(mouse_release,true)
	if not wheel.visible: return false
	_touch_button(3,choice,true)
	_touch_button(4,choice,true)
	_touch_button(4,choice,false)
	if not wheel.visible or wheel.pointer!=3: return false
	_touch_button(3,choice,false,true)
	if not wheel.visible or wheel.pointer!=-1: return false
	_touch_button(3,choice,true)
	_touch_button(3,choice,false)
	if wheel.visible or game.building.selected_item!="stone": return false
	print("BUILD TOUCH PASS: cancel, drag, independent finger, tap and hold")
	return true

func _build_controls(game) -> bool:
	game.controls.set_desktop(true)
	game.building.set_enabled(false)
	var key := InputEventKey.new()
	key.keycode=KEY_B
	key.physical_keycode=KEY_B
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)
	if not game.building.enabled or game.hud.build_wheel_open(): return false
	var selected:String=game.building.selected_item
	key.pressed=true
	root.push_input(key,true)
	await create_timer(0.45).timeout
	key.pressed=false
	root.push_input(key,true)
	if not game.hud.build_wheel_open() or not game.controls.modal_open(): return false
	var wheel=game.hud.build_material_wheel
	var stone_index:int=wheel.ITEMS.find("stone")
	var angle:float=-PI*0.5+TAU*float(stone_index)/wheel.ITEMS.size()
	var point:Vector2=wheel.size*0.5+Vector2.from_angle(angle)*wheel._radius()*0.69
	await process_frame
	if wheel._choice(point)!=stone_index: return false
	var amount:int=game.inventory.get("stone",0)
	wheel._pick(point)
	if game.hud.build_wheel_open() or not game.building.enabled or game.building.selected_item!="stone" or game.inventory.get("stone",0)!=amount: return false
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)
	if game.building.enabled or game.hud.build_wheel_open() or game.building.selected_item!="stone": return false
	game.building.selected_item=selected
	print("BUILD CONTROLS PASS: tap, held wheel, selection, toggle off")
	return true

# Verifies a genuine physical jump rather than a synthetic floor/lift.
# The fixture needs a dry, flat position away from combat and overhead props.
func _build_jump(game) -> bool:
	game.controls.set_desktop(true)
	game.building.set_enabled(false)
	for tick in 90:
		await physics_frame
		if game.hero.is_on_floor(): break
	if game.hero.request_build_jump(): return false
	game.building.set_enabled(true)
	if not game.hero.can_build_jump(): return false
	var start:Vector3=game.hero.global_position
	var event:=InputEventKey.new()
	event.keycode=KEY_SPACE
	event.physical_keycode=KEY_SPACE
	event.pressed=true
	root.push_input(event,true)
	event.pressed=false
	root.push_input(event,true)
	var rise:=0.0
	var landed:=false
	for tick in 150:
		await physics_frame
		rise=maxf(rise,game.hero.global_position.y-start.y)
		if rise>0.5 and game.hero.is_on_floor():
			landed=true
			break
	game.building.set_enabled(false)
	print("BUILD JUMP rise=",rise," landed=",landed)
	return landed and rise>1.05 and not game.hero.request_build_jump()

# Seed a single legacy placed block outside the transferred reservation.
# The input and drop/reward path are real; this is not an ownership test.
func _placed_mining(game,island,mainland,smart_tool:bool=false) -> bool:
	game.controls.set_desktop(true)
	game.building.set_enabled(true)
	game.building.selected_item="stone"
	game.inventory.stone=3
	game.active_quick_tool="training_blade"
	game.building.smart_mining=smart_tool
	if smart_tool:
		game.equipment.tool_mining="pickaxe"
		game.inventory.pickaxe=1
		game.construction_tool_condition["pickaxe"]=3
	var hero:Vector3=game.hero.global_position
	for x in range(284,288):
		for z in range(floori(hero.z)-2,floori(hero.z)+3):
			var cell:=Vector3i(x,island.terrain.height_at(x,z),z)
			if mainland.contains(x,z) or game.building._reserved_island_cell(cell) or not game.building.can_place(cell): continue
			# Fixture setup: the baseline includes one pre-existing placed block.
			game.building._spawn(cell,"stone")
			await physics_frame
			await physics_frame
			var world_point:=Vector3(cell)+Vector3(0.5,1,0.5)
			var screen:Vector2=game.camera.unproject_position(world_point)
			var target:Dictionary=game.building.break_target_at(screen)
			if target.get("kind")!="placed" or target.get("cell")!=cell:
				var body:StaticBody3D=game.building.blocks[cell]
				game.building.blocks.erase(cell)
				body.collision_layer=0
				body.queue_free()
				continue
			var before:=_material_total(game,"stone")
			var press:=InputEventMouseButton.new()
			press.button_index=MOUSE_BUTTON_LEFT
			press.position=screen
			press.global_position=screen
			press.pressed=true
			root.push_input(press,true)
			if game.building.mining_target!=target: return false
			for tick in 8:
				await physics_frame
				if not game.building.blocks.has(cell): return false
			press.pressed=false
			root.push_input(press,true)
			if not game.building.mining_target.is_empty() or game.building.mining_cracks.visible: return false
			if _material_total(game,"stone")!=before or not game.building.blocks.has(cell): return false
			var progress:float=game.building.mining.progress_at(cell,game.building.CATALOG.STONE)
			if progress<=0.0 or progress>=1.0: return false
			if smart_tool and game.construction_tool_remaining("pickaxe")!=3: return false
			if not await _hold_mine(game,world_point,55 if smart_tool else 125,80 if smart_tool else 155): return false
			if game.building.blocks.has(cell) or _material_total(game,"stone")!=before+1: return false
			if smart_tool and (game.construction_tool_remaining("pickaxe")!=2 or game.active_quick_tool!="training_blade" or not game._save(false)): return false
			if game.building.mining.progress_at(cell,game.building.CATALOG.STONE)!=0.0: return false
			print("PLACED MINING PASS: short hold retained damage, release hid cracks, full hold rewarded once")
			return true
	print("PLACED MINING: no visible eligible legacy fixture cell near ",hero)
	return false

# CODEX REVIEW: exercises the real native publication guard and physical
# jump, but invokes the explicit placement entry directly. Also test the
# actual pointer and mobile two-finger timing in a graphical playtest.
func _jump_place(game,island,mainland,cancel:bool) -> bool:
	game.controls.set_desktop(true)
	game.building.set_enabled(true)
	game.building.selected_item="stone"
	game.inventory.stone=3
	var store=mainland.stream.streamer.world.voxels
	var cell:=Vector3i(290,island.terrain.height_at(290,-187),-187)
	if store.voxel_at(cell)!=0 or store.voxel_at(cell+Vector3i.DOWN)==0: return false
	if not game.building._editable_island_cell(cell): return false
	game.controls.cancel()
	game.hero.global_position=Vector3(cell)+Vector3(0.5,0.05,0.5)
	game.hero.velocity=Vector3.ZERO
	for tick in 90:
		await physics_frame
		if game.hero.is_on_floor(): break
	if not game.hero.can_build_jump() or game.building.can_place(cell): return false
	var id:int=game.building.DROPS.MATERIALS.stone
	if game.building._request_terrain(cell,id,"stone",true): return false
	var via_pointer := "jump_pointer" in OS.get_cmdline_user_args()
	var via_touch := "jump_touch" in OS.get_cmdline_user_args()
	var jump_point:=Vector2.ZERO
	if via_touch:
		game.controls.set_desktop(false)
		game.building.single_tap=true
		await process_frame
		await process_frame
		jump_point=game.hud.mobile_build_jump_button.get_global_rect().get_center()
	if via_pointer:
		var key:=InputEventKey.new()
		key.keycode=KEY_SPACE
		key.physical_keycode=KEY_SPACE
		key.pressed=true
		root.push_input(key,true)
		key.pressed=false
		root.push_input(key,true)
	elif via_touch:
		_touch_button(1,jump_point,true)
		if game.hud.build_jump_finger!=1: return false
	elif not game.hero.request_build_jump(): return false
	for tick in 30:
		await physics_frame
		if game.hero.build_jump_active: break
	if not game.hero.build_jump_active or game.hero.build_jump_origin!=cell: return false
	if store.voxel_at(cell)!=0 or int(game.inventory.stone)!=3: return false
	if via_pointer:
		var screen:Vector2=game.camera.unproject_position(Vector3(cell)+Vector3(0.5,0,0.5))
		_mouse_click(MOUSE_BUTTON_RIGHT,screen)
	elif via_touch:
		var screen:Vector2=game.camera.unproject_position(Vector3(cell)+Vector3(0.5,0,0.5))
		_touch_button(2,screen,true)
		_touch_button(2,screen,false)
		if game.hud.build_jump_finger!=1: return false
		_touch_button(1,jump_point,false)
	else:
		if not game.building._request_terrain(cell,id,"stone",true): return false
	if game.building.pending_terrain.is_empty() or game._save(false): return false
	var start_usec := Time.get_ticks_usec()
	var publication := {}
	mainland.stream.player_edit_finished.connect(func(ok:bool):
		publication.success=ok
		publication.elapsed_ms=(Time.get_ticks_usec()-start_usec)/1000.0,CONNECT_ONE_SHOT)
	var initial_y:float=game.hero.global_position.y
	var rise:float=initial_y
	if cancel: game.building.set_enabled(false)
	for tick in 300:
		await physics_frame
		rise=maxf(rise,game.hero.global_position.y)
		if game.building.pending_terrain.is_empty() and game.hero.is_on_floor(): break
	print("JUMP EDIT publication ",publication)
	if publication.get("success") != (not cancel): return false
	if not game.building.pending_terrain.is_empty() or not mainland.stream.staged_edit.is_empty(): return false
	if not game.hero.is_on_floor(): return false
	if cancel:
		return store.voxel_at(cell)==0 and int(game.inventory.stone)==3 and absf(game.hero.global_position.y-cell.y)<0.12
	if rise<float(cell.y)+1.05 or store.voxel_at(cell)!=id or int(game.inventory.stone)!=2: return false
	if absf(game.hero.global_position.y-float(cell.y+1))>0.12: return false
	await physics_frame
	var at:=Vector3(cell)+Vector3(0.5,0,0.5)
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*3,at-Vector3.UP*2,1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not hit.collider.get_meta("physical_voxel_section",false) or absf(hit.position.y-cell.y-1)>0.01: return false
	print("JUMP PLACE PASS ",cell," rise=",rise," landed=",game.hero.global_position.y)
	return game._save(false)

# CODEX REVIEW: seed a native two-block pillar, then stand on it and use
# the real desktop side-face pointer path. Neither an extra support nor
# an upward stair is permitted. Run separately on a fresh isolated save.
func _bridge_side(game,island,mainland)->bool:
	game.controls.set_desktop(true)
	game.building.set_enabled(true)
	game.building.selected_item="stone"
	game.inventory.stone=6
	var store=mainland.stream.streamer.world.voxels
	var base:=Vector3i(290,island.terrain.height_at(290,-187),-187)
	var top:=base+Vector3i.UP
	var id:int=game.building.DROPS.MATERIALS.stone
	for cell:Vector3i in [base,top]:
		if store.voxel_at(cell)!=0 or not game.building.can_place(cell): return false
		if not game.building._request_terrain(cell,id,"stone"): return false
		for tick in 300:
			await physics_frame
			if game.building.pending_terrain.is_empty(): break
		if store.voxel_at(cell)!=id: return false
		await physics_frame
	if int(game.inventory.stone)!=4: return false
	game.controls.cancel()
	game.hero.global_position=Vector3(top)+Vector3(0.5,1.05,0.5)
	game.hero.velocity=Vector3.ZERO
	for tick in 90:
		await physics_frame
		if game.hero.is_on_floor(): break
	if not game.hero.is_on_floor(): return false
	await process_frame
	for direction:Vector3i in [Vector3i.RIGHT,Vector3i.LEFT,Vector3i.FORWARD,Vector3i.BACK]:
		var adjacent:=top+direction
		if store.voxel_at(adjacent)!=0 or store.voxel_at(adjacent+Vector3i.DOWN)!=0 or store.voxel_at(adjacent+Vector3i.UP)!=0: continue
		if not game.building._editable_island_cell(adjacent): continue
		var center:=Vector3(top)+Vector3.ONE*0.5
		var point:=center+Vector3(direction)*0.5
		var screen:Vector2=game.camera.unproject_position(point)
		game.building.update_preview(screen)
		if not game.building.preview_valid or game.building.preview_cell!=adjacent or not game.building.selection_outline.visible: continue
		if game.building.selection_outline.global_position.distance_to(center)>0.01: continue
		_mouse_click(MOUSE_BUTTON_RIGHT,screen)
		for tick in 300:
			await physics_frame
			if game.building.pending_terrain.is_empty(): break
		if store.voxel_at(adjacent)!=id or store.voxel_at(adjacent+Vector3i.DOWN)!=0 or store.voxel_at(adjacent+Vector3i.UP)!=0: return false
		if int(game.inventory.stone)!=3 or store.voxel_at(top)!=id: return false
		await physics_frame
		var at:=Vector3(adjacent)+Vector3(0.5,0,0.5)
		var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*3,at-Vector3.UP*2,1,[game.hero.get_rid()])
		var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or not hit.collider.get_meta("physical_voxel_section",false) or absf(hit.position.y-adjacent.y-1)>0.01: return false
		print("SIDE BRIDGE PASS ",top," -> ",adjacent," without support generation")
		return game._save(false)
	print("SIDE BRIDGE: no visible eligible side face at ",top)
	return false

func _mouse_click(button:MouseButton, screen:Vector2) -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index=button
		event.position=screen
		event.global_position=screen
		event.pressed=pressed
		root.push_input(event,true)

# Optional desktop acceptance mode. Deliver button events to the game window
# from Windows (or click manually). Always verify the ordinary gameplay result.
func _window_pointer(action:String,screen:Vector2) -> void:
	var client:=Vector2i(root.get_final_transform()*screen)
	print("WINDOW POINTER ",action," ",OS.get_process_id()," ",client.x," ",client.y)

func _hold_mine(game,world_point:Vector3,min_frames:int,max_frames:int) -> bool:
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.position=game.camera.unproject_position(world_point)
	button.global_position=button.position
	button.pressed=true
	var native_input := "windows_mouse" in OS.get_cmdline_user_args()
	# CODEX REVIEW: a projected world point is not the real window cursor.
	# Align synthetic graphical input with the OS cursor so unsolicited
	# mouse motion cannot target the prior preview position. Do not warp
	# headless or Windows-message input, which exercises its own OS route.
	var graphical_synthetic:bool=not native_input and DisplayServer.get_name()!="headless"
	if graphical_synthetic:
		root.warp_mouse(button.position)
		await process_frame
		await physics_frame
		button.position=game.camera.unproject_position(world_point)
		button.global_position=button.position
		root.warp_mouse(button.position)
	if native_input:
		_window_pointer("hold",button.position)
		for frame in 360:
			await physics_frame
			if not game.building.mining_target.is_empty(): break
	else: root.push_input(button,true)
	if game.building.mining_target.is_empty():
		print("MINING HOLD did not acquire target ",game.building.break_target_at(button.position)," world ",world_point," screen ",button.position)
		button.pressed=false
		root.push_input(button,true)
		return false
	var acquired:Dictionary=game.building.mining_target.duplicate()
	if not native_input:
		# Rejected compatibility events must not steal a desktop hold.
		var old_screen:Vector2=game.building.mining_screen
		var ignored_motion:=InputEventMouseMotion.new()
		ignored_motion.device=-1
		ignored_motion.position=Vector2.ZERO
		ignored_motion.global_position=Vector2.ZERO
		game.controls._input(ignored_motion)
		var ignored_release:=InputEventMouseButton.new()
		ignored_release.device=-1
		ignored_release.button_index=MOUSE_BUTTON_LEFT
		ignored_release.pressed=false
		game.controls._input(ignored_release)
		if game.building.mining_target!=acquired or game.building.mining_screen!=old_screen:
			print("MINING HOLD compatibility event stole target ",game.building.mining_last_stop)
			button.pressed=false
			root.push_input(button,true)
			return false
	var frames:=0
	var saw_damage := false
	var last_stage := 0
	var stages_monotonic := true
	while not game.building.mining_target.is_empty() and frames<240:
		await physics_frame
		frames+=1
		if game.building.mining_cracks.visible:
			saw_damage=true
			var stage:int=game.building.mining_crack_stage
			stages_monotonic=stages_monotonic and stage>=last_stage and stage<=4
			last_stage=stage
		var move:=InputEventMouseMotion.new()
		move.position=game.camera.unproject_position(world_point)
		move.global_position=move.position
		if not native_input:
			if graphical_synthetic and root.get_mouse_position().distance_to(move.position)>1.0:
				root.warp_mouse(move.position)
			root.push_input(move,true)
	button.pressed=false
	if native_input: _window_pointer("release",button.position)
	else: root.push_input(button,true)
	print("MINING HOLD frames ",frames," damage=",saw_damage," last_stage=",last_stage," stop=",game.building.mining_last_stop)
	# Preserve the original duration/crack assertions and demand actual
	# edit admission, not just a release at the expected frame count.
	return frames>=min_frames and frames<=max_frames and saw_damage and stages_monotonic and not game.building.mining_cracks.visible and game.building.mining_last_stop.get("reason")=="edit_accepted"

func _native_floor_matches(game,cell:Vector3i) -> bool:
	var top:=Vector3(cell)+Vector3(0.5,1,0.5)
	var ray:=PhysicsRayQueryParameters3D.create(top+Vector3.UP*0.4,top-Vector3.UP*0.4,1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	if hit.is_empty() or absf(hit.position.y-top.y)>0.01 or not hit.collider.get_meta("voxel_tools_collision",false): return false
	var visual:=hit.collider.get_parent().get_node_or_null("PhysicalVisual") as MeshInstance3D
	return visual!=null and visual.is_visible_in_tree() and visual.mesh!=null and visual.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and visual.material_override==preload("res://scripts/voxel/greedy_mesher.gd").material()

func _capture(game,label:String) -> void:
	if "capture" not in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var path:String="user://phase4-"+label+".png"
	var result:Error=game.get_viewport().get_texture().get_image().save_png(path)
	if result!=OK: push_error("Capture failed "+path)

func _pointer_edit(game,island) -> bool:
	game.building.set_enabled(true)
	game.building.smart_mining=false
	game.construction_tool_condition["pickaxe"]=3
	game.controls.set_desktop(true)
	game.building.selected_item="stone"
	game.inventory.stone=3
	var store = game.terrain_surface.continental_world.stream.streamer.world.voxels
	for x in range(289,293):
		for z in range(-190,-182):
			var cell := Vector3i(x,island.terrain.height_at(x,z)-1,z)
			var screen:Vector2=game.camera.unproject_position(Vector3(cell)+Vector3(0.5,1.0,0.5))
			var picked:Dictionary=game.building.break_target_at(screen)
			if picked.get("cell")!=cell: continue
			game.building.update_preview(screen)
			if not game.building.preview_valid or game.building.preview_cell!=cell+Vector3i.UP or not game.building.selection_outline.visible: continue
			if cell.y%16!=15 or store.voxel_at(cell)!=3: continue
			var material:int=store.voxel_at(cell)
			if "capture" in OS.get_cmdline_user_args():
				# Let camera follow and the desktop hover router settle on the same
				# face that will receive the click before recording visual evidence.
				var aligned:=false
				for frame in 90:
					screen=game.camera.unproject_position(Vector3(cell)+Vector3(0.5,1,0.5))
					root.warp_mouse(screen)
					var hover:=InputEventMouseMotion.new()
					hover.position=screen
					hover.global_position=screen
					root.push_input(hover,true)
					await RenderingServer.frame_post_draw
					var outline=game.building.selection_outline
					aligned=game.building.preview_valid and game.building.preview_cell==cell+Vector3i.UP and outline.visible and outline.global_position.distance_to(Vector3(cell)+Vector3.ONE*0.5)<0.01 and root.get_mouse_position().distance_to(screen)<3
					if aligned and frame>=3: break
				if not aligned:
					print("PREVIEW ALIGNMENT failed screen=",screen," cursor=",root.get_mouse_position()," target=",cell," preview=",game.building.preview_cell)
					return false
				var error:=root.get_texture().get_image().save_png("user://phase4-preview.png")
				if error!=OK: return false
			await physics_frame
			screen=game.camera.unproject_position(Vector3(cell)+Vector3(0.5,1,0.5))
			if "windows_mouse" in OS.get_cmdline_user_args():
				_window_pointer("place",screen)
				for frame in 360:
					await physics_frame
					if not game.building.pending_terrain.is_empty() or game.inventory.stone!=3: break
			else: _mouse_click(MOUSE_BUTTON_RIGHT,screen)
			for tick in 300:
				await physics_frame
				if game.building.pending_terrain.is_empty(): break
			if game.inventory.stone!=2 or store.voxel_at(cell+Vector3i.UP)!=3:
				print("POINTER PLACE FAIL cell=",cell+Vector3i.UP," voxel=",store.voxel_at(cell+Vector3i.UP)," count=",game.inventory.stone," preview=",game.building.preview_cell," valid=",game.building.preview_valid," over_ui=",game.controls.point_over_ui(screen)," pending=",game.building.pending_terrain)
				return false
			await physics_frame
			await physics_frame
			if not _native_floor_matches(game,cell+Vector3i.UP): return false
			await _capture(game,"placed")
			await physics_frame
			game.active_quick_tool="training_blade"
			if not await _hold_mine(game,Vector3(cell)+Vector3(0.5,2,0.5),135,155): return false
			for tick in 300:
				await physics_frame
				if game.building.pending_terrain.is_empty(): break
			if store.voxel_at(cell+Vector3i.UP)!=0: return false
			await physics_frame
			var floor_selected := false
			for tick in 30:
				await physics_frame
				screen=game.camera.unproject_position(Vector3(cell)+Vector3(0.5,1,0.5))
				if game.building.break_target_at(screen).get("cell")==cell:
					floor_selected=true
					break
			if not floor_selected:
				print("Floor pick after break ",game.building.break_target_at(screen)," expected ",cell)
				return false
			var item:String=game.building.DROPS.MATERIALS.find_key(material)
			var before:int=game.inventory.get(item,0)
			for row in game.building.drops.stacks:
				if row.item==item: before+=int(row.amount)
			game.equipment.tool_mining="pickaxe"
			game.inventory.pickaxe=1
			game.active_quick_tool="pickaxe"
			if not await _hold_mine(game,Vector3(cell)+Vector3(0.5,1,0.5),65,80): return false
			for tick in 300:
				await physics_frame
				if game.building.pending_terrain.is_empty(): break
			print("POINTER EDIT ",cell," natural material ",material," remaining ",store.voxel_at(cell))
			var after:int=game.inventory.get(item,0)
			for row in game.building.drops.stacks:
				if row.item==item: after+=int(row.amount)
			await physics_frame
			var ray:=PhysicsRayQueryParameters3D.create(Vector3(cell)+Vector3(0.5,3,0.5),Vector3(cell)+Vector3(0.5,-2,0.5),1,[game.hero.get_rid()])
			var floor_hit:=root.world_3d.direct_space_state.intersect_ray(ray)
			await physics_frame
			if not _native_floor_matches(game,cell+Vector3i.DOWN): return false
			await _capture(game,"broken")
			return after==before+1 and game.construction_tool_remaining("pickaxe")==2 and store.voxel_at(cell)==0 and not floor_hit.is_empty() and absf(floor_hit.position.y-cell.y)<0.01
	return false

func _material_total(game,item) -> int:
	var total := int(game.inventory.get(item,0))
	for row in game.building.drops.stacks:
		if row.item == item: total += int(row.amount)
	return total

func _walk_boundary(game, island, area: Rect2i) -> bool:
	var x := area.position.x
	for z in range(area.position.y+2,area.end.y-2):
		var h: int = island.terrain.height_at(x,z)
		if h < 1: continue
		var level := true
		for dx in range(-3,4):
			if island.terrain.height_at(x+dx,z) != h: level = false
		if not level: continue
		var start := Vector3(x-2.5,h+0.05,z+0.5)
		var end := Vector3(x+2.5,h+0.05,z+0.5)
		game.hero.global_position=start
		island.prepare_arrival(start)
		for tick in 180:
			island._build_pending()
			if island.has_chunk_at(start.x,start.z) and island.has_chunk_at(end.x,end.z): break
			await physics_frame
		for tick in 5: await physics_frame
		if not game.controls.move_to(end):
			print("Route rejected ",game.hero.global_position," -> ",end)
			return false
		for tick in 240:
			await physics_frame
			if game.hero.global_position.x>x+1.5 and absf(game.hero.global_position.y-h)<0.6:
				print("RECOVERY CROSSING ",start," -> ",game.hero.global_position)
				var exit_point := Vector3(x-1,h,roundi(start.z))
				var floor_ray := PhysicsRayQueryParameters3D.create(exit_point+Vector3.UP*4,exit_point-Vector3.UP*4,1,[game.hero.get_rid()])
				var ground := root.world_3d.direct_space_state.intersect_ray(floor_ray)
				if ground.is_empty(): return false
				exit_point = ground.position
				if not game.controls.move_to(exit_point): return false
				for back_tick in 240:
					await physics_frame
					if game.hero.global_position.x<x-0.55 and absf(game.hero.global_position.y-exit_point.y)<0.6:
						game.controls.cancel()
						return true
				return false
		print("Route stopped ", game.hero.global_position," destination ",end," navigating ",game.controls.navigating," ready ",game.terrain_surface.continental_world._home_ready(start,end))
		return false
	return false

func _fail(reason: String) -> void:
	push_error("OUTPOST RECOVERY V2 FAIL: "+reason)
	quit(1)
