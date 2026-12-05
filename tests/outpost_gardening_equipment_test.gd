extends SceneTree
## Actual RPG bench/recipe/gear fixture, separate from the isolated
## shape publication tests. Always use an isolated save slot.
var failures:=0

func _initialize()->void:
	root.set_meta("outpost_new_adventure",true)
	if "restored" in OS.get_cmdline_user_args():
		root.set_meta("outpost_classic_restoration",true)
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN EQUIPMENT: "+message)

func craft(game,id:String)->bool:
	if not game.begin_craft(id): return false
	game._update_crafting(5.0)
	return game.crafting.is_empty()

func _run()->void:
	var game=load("res://scenes/main.tscn").instantiate()
	game.save_path="user://garden-equipment-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	game.get_node("Dungeons").save_path=game.save_path+".dungeons"
	root.add_child(game)
	var deadline:=Time.get_ticks_msec()+180000
	while Time.get_ticks_msec()<deadline and game.travel_pending():
		await physics_frame
	if game.travel_pending() or not game.stations.has("gardening"):
		check(false,"Adventure or original gardening bench unavailable")
		quit(1); return
	check(game.inventory.has("hoe") and game.inventory.has("berry_seeds") and game.inventory.has("herb_seeds"),"Seed/hoe inventory not registered")
	var recipe:Dictionary=game._recipe_by_id("hoe")
	check(recipe.get("ingredients")=={"wood":3,"stone":2} and recipe.get("station")=="gardening","Original hoe recipe changed")
	game.hero.global_position=game.to_global(game.station_positions.gardening+Vector3(0,0.35,1.6))
	await physics_frame
	check(game.near_station("gardening"),"Bench not reachable as an actual crafting station")
	for key:String in game.inventory: game.inventory[key]=0
	game.inventory.wood=3
	game.inventory.stone=2
	game.inventory.berries=1
	game.inventory.herbs=1
	check(craft(game,"hoe") and game.inventory.hoe==1 and game.inventory.wood==0 and game.inventory.stone==0,"Hoe craft or ingredient accounting failed")
	check(game.equipment.get("tool_gardening")=="hoe","Existing gear path did not equip hoe")
	check(game.select_quick_tool("hoe") and game.hero.held_tool_id=="hoe" and is_instance_valid(game.hero.tool_mesh),"Hoe not visible through existing held-tool path")
	check(craft(game,"berry_seeds") and game.inventory.berry_seeds==2 and game.inventory.berries==0,"Original berry seed recipe changed")
	check(craft(game,"herb_seeds") and game.inventory.herb_seeds==2 and game.inventory.herbs==0,"Original herb seed recipe changed")
	check(game._save(false),"Normal RPG checkpoint rejected garden equipment")
	var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
	check(saved is Dictionary and saved.get("equipment",{}).get("tool_gardening")=="hoe" and saved.get("inventory",{}).get("herb_seeds")==2,"Normal checkpoint lost garden items or equipment")
	check(game.equip_item("hoe") and game.active_quick_tool!="hoe" and game.equipment.tool_gardening=="","Unequipping did not restore held-tool state")
	print("OUTPOST GARDEN EQUIPMENT: ",failures," failures")
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
