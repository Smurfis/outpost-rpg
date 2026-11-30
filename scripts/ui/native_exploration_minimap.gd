extends Control
## North-up, rectangular clipped map. No projected terrain meshes,
## diamond masks, shader transitions or second world camera.
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const PIXELS := 5.0
const RADIUS := 19
var game
var center := Vector2.ZERO
var initialized := false
var underground := false
var layer_y := 0
var transition_clock := 0.0
var redraw_clock := 0.0
var requested_mode := false

func setup(world) -> void:
	game=world
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true

func _process(delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.player):
		return
	var at: Vector3=game.player.global_position
	var next := Vector2(at.x,at.z)
	if not initialized or center.distance_to(next)>12.0:
		center=next
		initialized=true
	else:
		center=center.lerp(next,1.0-exp(-delta*16.0))
	var mode: bool=game.map_is_underground(Vector3i(at.floor()))
	if mode!=requested_mode:
		requested_mode=mode
		transition_clock=0.0
	else:
		transition_clock+=delta
	if transition_clock>=0.35:
		underground=requested_mode
	layer_y=floori(at.y-0.8+0.15)
	redraw_clock+=delta
	if redraw_clock>=0.05:
		redraw_clock=0.0
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#151b20e8"))
	if not initialized or not is_instance_valid(game):
		return
	var scale_px:=minf(size.x,size.y)*0.5/float(RADIUS)
	var origin:=size*0.5
	var explored: Dictionary=game.ledger.rpg_explored
	var changes: Dictionary=game.map_changes
	# Scan only the bounded viewport, not the entire exploration journal.
	var base:=Vector2i(center.floor())
	var tiles: Array[Dictionary]=[]
	for z in range(base.y-RADIUS,base.y+RADIUS+1):
		for x in range(base.x-RADIUS,base.x+RADIUS+1):
			var closest:=999
			var best:=0
			var best_y:=0
			for y in range(layer_y-6,layer_y+7):
				var cell:=Vector3i(x,y,z)
				var value: int=changes.get(cell,explored.get(cell,0))
				if value==0 or (value>=EXPLORE.UNDERGROUND)!=underground:
					continue
				var distance:=absi(y-layer_y)
				if distance<closest:
					closest=distance
					best=value
					best_y=y
			if best!=0:
				tiles.append({"xz":Vector2(x,z),"y":best_y,"value":best})
	for tile in tiles:
		var p: Vector2=origin+(tile.xz-center)*scale_px
		var depth: int=tile.y-layer_y
		var id: int=tile.value%EXPLORE.UNDERGROUND
		var tint:=CATALOG.tint(id)
		if underground:
			tint=Color("#b9b6a1") if depth==0 else Color("#709cac") if depth<0 else Color("#a58d69")
			tint=tint.darkened(minf(0.55,absf(depth)*0.08))
		draw_rect(Rect2(p,Vector2.ONE*(scale_px+0.35)),tint)
	# Only mark tombstones whose floor has actually been explored.
	for id in game.ledger.rpg_graves:
		var at: Vector3=game.ledger.rpg_graves[id].position
		var cell:=Vector3i(floori(at.x),floori(at.y-0.8),floori(at.z))
		var known: int=changes.get(cell,explored.get(cell,0))
		if known==0 or (known>=EXPLORE.UNDERGROUND)!=underground or absi(cell.y-layer_y)>3:
			continue
		var p:=origin+(Vector2(at.x,at.z)-center)*scale_px
		if Rect2(Vector2(8,8),size-Vector2(16,16)).has_point(p):
			draw_circle(p,4.0,Color("#ed9e86"))
			draw_line(p-Vector2(2,0),p+Vector2(2,0),Color("#422a26"),1.5)
	var player_at: Vector3=game.player.global_position
	var p:=origin+(Vector2(player_at.x,player_at.z)-center)*scale_px
	var heading: Vector3=-game.rig.global_basis.z
	var direction:=Vector2(heading.x,heading.z).normalized()
	if direction.is_zero_approx():
		direction=Vector2.UP
	var side:=Vector2(-direction.y,direction.x)
	draw_colored_polygon(PackedVector2Array([p+direction*7.0,p-direction*4.0+side*4.5,p-direction*4.0-side*4.5]),Color("#fff3cf"))
	draw_rect(Rect2(Vector2.ZERO,size),Color("#927e58"),false,2.0)
	var font:=ThemeDB.fallback_font
	draw_string(font,Vector2(8,16),"N  •  "+("UNDERGROUND" if underground else "SURFACE"),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f4e4c1"))
	draw_string(font,Vector2(8,size.y-7),"Y %d" % layer_y,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f4e4c1"))
