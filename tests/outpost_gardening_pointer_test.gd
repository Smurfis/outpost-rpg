extends SceneTree
## Actual restored adventure pointer adapter test. Requires a graphical
## viewport and a genuinely reachable, published, natural mainland plot.
## Synthetic viewport events are not a physical Windows/Android test.
var game
var world
var garden
var pointer
var failures:=0
var touch_mode:=false

func _initialize()->void:
	OS.set_environment("OUTPOST_GARDENING","1")
	OS.set_environment("OUTPOST_WASHED_ASHORE","0")
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",true)
	touch_mode="touch" in OS.get_cmdline_user_args()
	call_deferred("_run")

func fail(message:String)->void:
	push_error("GARDEN POINTER: "+message)
	quit(1)

func wait_until(predicate:Callable,seconds:float=60.0)->bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await physics_frame
	return false

func point_event(screen:Vector2,pressed:bool,index:int=0,cancelled:bool=false)->void:
	if touch_mode:
		var event:=InputEventScreenTouch.new()
		event.index=index
		event.position=screen
		event.pressed=pressed
		event.canceled=cancelled
		root.push_input(event,true)
	else:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=screen
		event.global_position=screen
		event.pressed=pressed
		event.canceled=cancelled
		root.push_input(event,true)

func motion(screen:Vector2)->void:
	if touch_mode:
		var event:=InputEventScreenDrag.new()
		event.index=0
		event.position=screen
		root.push_input(event,true)
	else:
		var event:=InputEventMouseMotion.new()
		event.position=screen
		event.global_position=screen
		event.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(event,true)

func screen_at(p:Vector3i)->Vector2:
	var height:=0.9 if world.stream.surface_shape(p)!="" else 1.0
	return game.camera.unproject_position(world.scene_position(Vector3(p)+Vector3(0.5,height,0.5)))

func choose_plot()->Array[Vector3i]:
	var at:Vector3=world.hero_world_position()
	for dz:int in range(-4,5):
		for dx:int in range(-4,5):
			var x:=floori(at.x)+dx
			var z:=floori(at.z)+dz
			var p:=Vector3i(x,floori(world.surface_cell_y_at(x,z))-1,z)
			var q:=Vector3i(x+1,floori(world.surface_cell_y_at(x+1,z))-1,z)
			if garden._probe(p,"till").is_empty() or garden._probe(q,"till").is_empty(): continue
			var a:=screen_at(p)
			var b:=screen_at(q)
			if pointer._pick(a)!=p or pointer._pick(b)!=q: continue
			if touch_mode and (not game.hud._can_start_camera_drag(a) or not game.hud._can_start_camera_drag(b)): continue
			return [p,q]
	return []

func _run()->void:
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path="user://garden-pointer-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	game.get_node("Dungeons").save_path=game.save_path+".dungeons"
	root.add_child(game)
	world=game.terrain_surface.continental_world
	garden=game.gardening
	pointer=game.controls.garden_input
	if not is_instance_valid(garden) or not is_instance_valid(pointer):
		fail("Garden coordinator not installed"); return
	if not await wait_until(func()->bool: return not game.travel_pending(),180):
		fail("Startup travel timed out"); return
	game.inventory.hoe=1
	game.inventory.berry_seeds=2
	if not game.select_quick_tool("hoe"):
		fail("Hoe selection failed"); return
	var plot:Array[Vector3i]=[]
	# Search a few dry natural mainland neighbourhoods without seeding
	# terrain or overriding the actual reach/prop/ownership guard.
	for x:int in [430,450,470,510,550,610]:
		var z:=420
		var h:float=world.surface_cell_y_at(x,z)
		if h<=world.SEA+1.0: continue
		if not world.queue_teleport(Vector3(x+0.5,h+0.08,z+0.5)): continue
		if not await wait_until(func()->bool: return not game.travel_pending(),45): continue
		game.controls.set_desktop(not touch_mode)
		for tick:int in range(120):
			await physics_frame
			plot=choose_plot()
			if plot.size()==2: break
		if plot.size()==2: break
	if plot.size()!=2:
		fail("No real two-cell reachable plot found; inspect camera/terrain fixture"); return
	var a:=screen_at(plot[0])
	var b:=screen_at(plot[1])
	game.hud.open_build_material_wheel()
	var wheel=game.hud.build_material_wheel
	if not wheel.garden_entry or wheel.choices()!=8:
		fail("Hoe did not expose garden action page"); return
	# Wheel option picking is separate from world pointer routing.
	wheel._pick(wheel.size*0.5+Vector2.from_angle(-PI*0.5+TAU*7.0/8.0)*wheel._radius()*0.7)
	if not wheel.garden_page or not wheel.visible:
		fail("Garden page not entered"); return
	wheel._pick(wheel.size*0.5+Vector2.UP*wheel._radius()*0.7)
	if not pointer.active() or game.building.enabled:
		fail("Garden mode did not exclude block construction"); return
	point_event(a,true)
	await physics_frame
	motion(b)
	await physics_frame
	point_event(b,false)
	await physics_frame
	await physics_frame
	if pointer.selection.cells.size()!=2 or not pointer.valid or not garden.state.rows.is_empty():
		fail("Drag did not select exactly two cells without mutation"); return
	game.select_quick_tool("training_blade")
	await physics_frame
	if pointer.enabled or not garden.state.rows.is_empty():
		fail("Tool switch committed or retained a selection"); return
	if not game.select_quick_tool("hoe") or not pointer.select_action(0):
		fail("Garden mode could not reopen"); return
	point_event(a,true)
	await physics_frame
	motion(b)
	await physics_frame
	point_event(b,false)
	await physics_frame
	await physics_frame
	if not pointer.valid:
		fail("Selection could not be recreated"); return
	game.smart_interact()
	game.smart_interact() # Duplicate confirmation must not duplicate work.
	if not await wait_until(func()->bool: return garden.state.rows.size()==2 and not garden.busy()):
		fail("Confirmed till did not publish"); return
	for p:Vector3i in plot:
		if world.stream.surface_shape(p) not in ["soil_dry","soil_moist"]:
			fail("Confirmed selection did not lower real terrain"); return
	if not pointer.select_action(3):
		fail("Berry seed action not selectable"); return
	point_event(screen_at(plot[0]),true)
	await physics_frame
	motion(screen_at(plot[1]))
	await physics_frame
	point_event(screen_at(plot[1]),false)
	await physics_frame
	await physics_frame
	if not pointer.valid or int(game.inventory.berry_seeds)!=2:
		fail("Seed selection spent inventory before confirmation"); return
	game.smart_interact()
	game.smart_interact()
	if not await wait_until(func()->bool: return int(game.inventory.berry_seeds)==0 and not garden.busy()):
		fail("Seed confirmation did not debit exactly two"); return
	for p:Vector3i in plot:
		if garden.state.rows[p].crop!="berry":
			fail("Selected crop state missing"); return
	if not game._save(false):
		fail("Combined player checkpoint refused"); return
	print("OUTPOST GARDEN POINTER PASS touch=",touch_mode)
	game.queue_free()
	await process_frame
	quit(0)
