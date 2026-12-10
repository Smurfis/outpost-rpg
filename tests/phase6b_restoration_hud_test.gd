extends SceneTree
## Actual restored RPG HUD, not a substitute mock. Use an isolated slot.
## Headless geometry checks are not graphical or device acceptance.
const CURRENCY=preload("res://scripts/inventory/currency.gd")
const SAVE:="user://phase6b-hud-player.json"
var failures:=0
var game:Node

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6B HUD: "+message)

func _initialize()->void:
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_GOBLIN_ENCOUNTERS","0")
	OS.set_environment("OUTPOST_WASHED_ASHORE","0")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",true)
	call_deferred("_run")

func touch_wallet(hud)->void:
	var pos:Vector2=hud.wallet_collapse.get_global_rect().get_center()
	var event:=InputEventScreenTouch.new()
	event.index=4
	event.position=pos
	event.pressed=true
	check(hud._handle_top_chrome_input(event),"wallet did not consume touch press")
	event.pressed=false
	check(hud._handle_top_chrome_input(event),"wallet did not consume matching touch release")
	var echo:=InputEventMouseButton.new()
	echo.device=-1
	echo.button_index=MOUSE_BUTTON_LEFT
	echo.position=pos
	echo.pressed=true
	check(hud._handle_top_chrome_input(echo),"compatibility mouse echo was not consumed")
	echo.pressed=false
	check(hud._handle_top_chrome_input(echo),"compatibility release was not consumed")

func verify_layout(hud,screen:Vector2,opened:bool)->void:
	var toggle:Rect2=hud.wallet_collapse.get_global_rect()
	var bag:Rect2=hud.wallet_bag.get_global_rect()
	var portrait:Rect2=hud.hero_portrait_art.get_global_rect()
	var xp:Rect2=hud.xp_bar.get_global_rect()
	check(hud.wallet_open==opened,"wallet state differs from request")
	check(hud.wallet_frame.get_theme_stylebox("panel") is StyleBoxEmpty,"wallet background became opaque")
	check(hud.wallet_collapse.visible and not hud.wallet_collapse.disabled,"wallet control unavailable")
	check(not toggle.intersects(bag) and not toggle.intersects(portrait),"wallet toggle overlaps Bag or portrait")
	check(toggle.position.x>=0 and toggle.end.x<=screen.x+1,"wallet toggle outside screen")
	check(game.controls.point_over_ui(toggle.get_center()),"wallet control admitted world picks")
	check(absf(portrait.size.x-portrait.size.y)<1.5 and hud.hero_portrait_art.texture!=null and hud.hero_portrait_art.material is ShaderMaterial,"round face portrait missing")
	check(hud.xp_bar.visible and hud.xp_level_label.visible and absf(xp.position.x)<1.0 and absf(xp.end.x-screen.x)<1.5 and absf(xp.end.y-screen.y)<1.5,"full-width numerical XP strip missing")
	for id:String in ["gold","silver","copper","gems"]:
		var label:Label=hud.wallet_currency_rows[id]
		var art:TextureRect=hud.wallet_currency_icons[id]
		var visible:=opened or id=="gems"
		check(label.visible==visible and art.visible==visible,"currency visibility wrong: "+id)
		check(label.tooltip_text=="%s: %d"%[id.capitalize(),CURRENCY.balance(game.inventory,id)],"exact currency amount lost: "+id)
		if visible:
			var rect:=label.get_global_rect()
			check(not rect.intersects(toggle) and not rect.intersects(bag) and not rect.intersects(portrait) and rect.end.x<=screen.x+1,"currency overlaps chrome: "+id)
			check(art.texture!=null,"currency artwork missing: "+id)
	var level:Dictionary=game.level_state()
	check(hud.xp_level_label.text=="%d / %d"%[int(level.current),int(level.required)],"XP numbers no longer reflect real progression")

func _run()->void:
	if FileAccess.file_exists(SAVE):
		check(false,"use a fresh isolated APPDATA/XDG slot")
		quit(1)
		return
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=SAVE
	game.get_node("Dungeons").save_path="user://phase6b-hud-dungeons.json"
	root.add_child(game)
	await process_frame
	var hud=game.hud
	if not is_instance_valid(hud):
		check(false,"restored HUD failed to initialize")
		quit(1)
		return
	var deadline:=Time.get_ticks_msec()+120000
	while game.travel_pending() and Time.get_ticks_msec()<deadline: await physics_frame
	if game.travel_pending():
		check(false,"restoration startup never reached admitted gameplay")
		quit(1)
		return
	game.inventory["gold"]=12345
	game.inventory["silver"]=2
	game.inventory["coins"]=47
	game.inventory["copper"]=3
	game.inventory["gems"]=0
	game.experience=137
	hud.status_text_modes["xp"]="text"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for screen:Vector2i in [Vector2i(1280,720),Vector2i(1600,720)]:
		root.size=screen
		await process_frame
		await process_frame
		var visible:Vector2=root.get_visible_rect().size
		check(visible.distance_to(Vector2(screen))<2.0,"requested landscape viewport unavailable")
		hud._layout_touch_hud()
		hud.render_status(game.hero.health,game.inventory,game.experience,game.kills,game.current_weapon_id(),"","")
		hud.wallet_open=true
		hud._apply_wallet_layout()
		await process_frame
		verify_layout(hud,visible,true)
		var before:Dictionary=game.inventory.duplicate(true)
		touch_wallet(hud)
		await process_frame
		verify_layout(hud,visible,false)
		check(game.inventory==before,"wallet toggle changed inventory")
		# Direct mouse input after the compatibility-echo interval.
		hud.top_chrome_ignore_mouse_until=0
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=hud.wallet_collapse.get_global_rect().get_center()
		click.pressed=true
		check(hud._handle_top_chrome_input(click),"mouse wallet press not routed")
		click.pressed=false
		check(hud._handle_top_chrome_input(click),"mouse wallet release not routed")
		await process_frame
		verify_layout(hud,visible,true)
	check(is_instance_valid(game.world_map) and is_instance_valid(game.world_map.mini_camera),"original Diorama unavailable")
	if is_instance_valid(game.world_map):
		check(game.world_map.underground_view.get_script()==preload("res://scripts/ui/classic_explored_cave_view.gd"),"old cave map component selected in restoration")
		check(not game.world_map.gm_teleport,"map teleport enabled by default")
	if "capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(image!=null and image.save_png("user://phase6b-restored-hud.png")==OK,"renderer HUD capture failed")
	print("PHASE6B HUD: ",failures," failures")
	quit(0 if failures==0 else 1)
