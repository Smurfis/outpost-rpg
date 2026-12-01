extends Control
## Diorama-inspired circular relief, backed by explored world-aligned
## floor tiles. No second camera, projected diamond or shape transition.
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const RADIUS := 19
const PAD := 2
const TILES := (RADIUS+PAD)*2+1
const PIXELS := 4
const RIM := Color("#cba668")
const DARK_WOOD := Color("#382719")
var game
var center := Vector2.ZERO
var initialized := false
var underground := false
var layer_y := 0
var transition_clock := 0.0
var refresh_clock := 0.0
var requested_mode := false
var sample_origin := Vector2i.ZERO
var sampled_y := -999
var sampled_mode := false
var relief: Image
var texture: ImageTexture

func setup(world) -> void:
	game=world
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents=true
	relief=Image.create(TILES*PIXELS,TILES*PIXELS,false,Image.FORMAT_RGBA8)
	relief.fill(Color("#182321"))
	texture=ImageTexture.create_from_image(relief)

var sampled_revision:=-1
var last_floor:=Vector3i(0,-999,0)
var last_draw_center:=Vector2(INF,INF)
var last_heading:=Vector3.ZERO
var last_seq:=-1
var relief_builds:=0

func _process(delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.player):
		return
	var at: Vector3=game.player.global_position
	var next:=Vector2(at.x,at.z)
	if not initialized or center.distance_to(next)>12.0:
		center=next
		initialized=true
	else:
		center=center.lerp(next,1.0-exp(-delta*16.0))
	var floor_cell:=Vector3i((at-Vector3.UP*0.825).floor())
	if floor_cell!=last_floor:
		last_floor=floor_cell
		var mode: bool=game.map_is_underground(floor_cell)
		if mode!=requested_mode:
			requested_mode=mode
			transition_clock=0.0
	transition_clock+=delta
	if transition_clock>=0.35:
		underground=requested_mode
	layer_y=floor_cell.y
	refresh_clock+=delta
	var desired:=Vector2i(center.floor())-Vector2i.ONE*(RADIUS+PAD)
	var shift:=desired-sample_origin
	var moved:=absi(shift.x)>1 or absi(shift.y)>1
	var revision: int=game.map_revision
	var geometry_dirty:=sampled_y!=layer_y or sampled_mode!=underground or moved
	if geometry_dirty or (sampled_revision!=revision and refresh_clock>=0.20):
		_refresh_relief(desired)
		sampled_revision=revision
		refresh_clock=0.0
		queue_redraw()
	var heading: Vector3=-game.rig.global_basis.z
	var seq: int=game.ledger.state.get("seq",0)
	if center.distance_squared_to(last_draw_center)>0.0004 or heading.distance_squared_to(last_heading)>0.0004 or seq!=last_seq:
		last_draw_center=center
		last_heading=heading
		last_seq=seq
		queue_redraw()

func _refresh_relief(origin: Vector2i) -> void:
	relief_builds+=1
	sample_origin=origin
	sampled_y=layer_y
	sampled_mode=underground
	var explored: Dictionary=game.ledger.rpg_explored
	var changes: Dictionary=game.map_changes
	relief.fill(Color("#182321") if not underground else Color("#17191e"))
	for z in range(TILES):
		for x in range(TILES):
			var wx:=origin.x+x
			var wz:=origin.y+z
			var best:=0
			var best_y:=0
			# Nearest first; lower elevation wins ties as before.
			for offset in [0,-1,1,-2,2,-3,3,-4,4,-5,5,-6,6]:
				var y: int=layer_y+int(offset)
				var cell:=Vector3i(wx,y,wz)
				var value: int=changes.get(cell,explored.get(cell,0))
				if value==0 or (value>=EXPLORE.UNDERGROUND)!=underground:
					continue
				best=value
				best_y=y
				break
			if best==0:
				continue
			var depth:=best_y-layer_y
			var tint:=CATALOG.tint(best%EXPLORE.UNDERGROUND)
			if underground:
				tint=Color("#b9b6a1") if depth==0 else Color("#709cac") if depth<0 else Color("#a58d69")
				tint=tint.darkened(minf(0.55,absf(depth)*0.08))
			else:
				tint=tint.darkened(clampf(-depth*0.035,0.0,0.35))
			# Small beveled pixels preserve the old voxel relief aesthetic
			# without reprojecting terrain into a viewport.
			var px:=x*PIXELS
			var py:=z*PIXELS
			relief.fill_rect(Rect2i(px,py,PIXELS,PIXELS),tint)
			relief.fill_rect(Rect2i(px,py,PIXELS,1),tint.lightened(0.12))
			relief.fill_rect(Rect2i(px,py+PIXELS-1,PIXELS,1),tint.darkened(0.20))
	texture.update(relief)

func _draw() -> void:
	var origin:=size*0.5
	var radius:=minf(size.x,size.y)*0.5-7.0
	if radius<=12.0:
		return
	draw_circle(origin+Vector2(0,2),radius+5,Color("#211a15"))
	draw_circle(origin,radius+3,DARK_WOOD)
	draw_circle(origin,radius+1,RIM)
	draw_circle(origin,radius-3,Color("#17191e"))
	if not initialized or not is_instance_valid(game):
		return
	var interior:=radius-4
	var scale_px:=interior/float(RADIUS)
	var uv_center:=(center-Vector2(sample_origin))/float(TILES)
	var points:=PackedVector2Array()
	var uvs:=PackedVector2Array()
	for i in range(80):
		var direction:=Vector2.from_angle(float(i)*TAU/80.0)
		points.append(origin+direction*interior)
		uvs.append(uv_center+direction*float(RADIUS)/float(TILES))
	draw_polygon(points,PackedColorArray([Color.WHITE]),uvs,texture)
	# Fixed circular clipping for both surface and underground.
	for id in game.ledger.rpg_graves:
		var at: Vector3=game.ledger.rpg_graves[id].position
		var cell:=Vector3i((at-Vector3.UP*0.825).floor())
		var known: int=game.map_changes.get(cell,game.ledger.rpg_explored.get(cell,0))
		if known==0 or (known>=EXPLORE.UNDERGROUND)!=underground or absi(cell.y-layer_y)>3:
			continue
		var p:=origin+(Vector2(at.x,at.z)-center)*scale_px
		if p.distance_to(origin)<interior-7:
			draw_circle(p,5.0,DARK_WOOD)
			draw_circle(p,3.5,Color("#ed9e86"))
			draw_line(p-Vector2(2,0),p+Vector2(2,0),Color("#422a26"),1.5)
	var player_at: Vector3=game.player.global_position
	var p:=origin+(Vector2(player_at.x,player_at.z)-center)*scale_px
	var heading: Vector3=-game.rig.global_basis.z
	var direction:=Vector2(heading.x,heading.z).normalized()
	if direction.is_zero_approx():
		direction=Vector2.UP
	var side:=Vector2(-direction.y,direction.x)
	draw_colored_polygon(PackedVector2Array([p+direction*8.0,p-direction*5.0+side*5.5,p-direction*5.0-side*5.5]),DARK_WOOD)
	draw_colored_polygon(PackedVector2Array([p+direction*6.0,p-direction*3.0+side*3.5,p-direction*3.0-side*3.5]),Color("#fff3cf"))
	draw_arc(origin,interior,0,TAU,80,RIM,1.4,true)
	for i in range(4):
		var tick:=Vector2.from_angle(float(i)*TAU/4.0)
		draw_line(origin+tick*(radius-3),origin+tick*(radius+2),RIM,2.0)
	var font:=ThemeDB.fallback_font
	draw_string(font,origin+Vector2(-5,-interior+15),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#fff3cc"))
	var legend:=("CAVE" if underground else "SURFACE")+"  Y %d"%layer_y
	var width:=font.get_string_size(legend,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	draw_rect(Rect2(origin+Vector2(-width*0.5-4,interior-21),Vector2(width+8,16)),Color("#221d18db"))
	draw_string(font,origin+Vector2(-width*0.5,interior-9),legend,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#fff3cc"))
