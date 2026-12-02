extends Control
## Separate, read-only elevation map. Uses revealed physical floor keys.
var service: Node
var map:Node
var selected_band:=0
var follows_player:=true
var redraw_clock:=0.0

func setup(map_service: Node) -> void:
	service=map_service
	mouse_filter=Control.MOUSE_FILTER_IGNORE

func current_band() -> int:
	return service.underground_map.band(floori(service.game.hero.global_position.y+0.15))

func select_floor(direction: int) -> void:
	var floors: Array[int]=service.underground_map.floors()
	if floors.is_empty(): return
	var index:=floors.find(selected_band)
	if index<0: index=0
	selected_band=floors[clampi(index+direction,0,floors.size()-1)]
	follows_player=false
	queue_redraw()

func follow_player() -> void:
	follows_player=true
	selected_band=current_band()
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or service==null: return
	redraw_clock+=delta
	if redraw_clock<0.1: return
	redraw_clock=0.0
	if follows_player: selected_band=current_band()
	queue_redraw()

func destination_at(point:Vector2)->Vector3:
	if not is_instance_valid(map): return Vector3.INF
	var best:=Vector3.INF
	var score:=144.0
	for p:Vector3i in service.underground_map.display_cells():
		if service.underground_map.band(p.y)!=selected_band: continue
		var at:=Vector3(p)+Vector3(0.5,0,0.5)
		if Vector2(at.x-service.game.hero.global_position.x,at.z-service.game.hero.global_position.z).length()>64.0: continue
		var distance:float=map.project(at).distance_squared_to(point)
		if distance<score:
			score=distance
			best=at+Vector3.UP*0.45
	return best

func _draw()->void:
	if service==null or not is_instance_valid(service.game.hero) or not is_instance_valid(map): return
	var font:=ThemeDB.fallback_font
	draw_rect(Rect2(0,0,size.x,40),Color("#172027"))
	draw_string(font,Vector2(16,26),"CAVE LAYERS  |  Y %d to %d" % [selected_band*8,selected_band*8+7],HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#f1d49a"))
	var at:Vector3=service.game.hero.global_position
	if current_band()==selected_band:
		var pixel:Vector2=map.project(at)
		draw_circle(pixel,6,Color("#172027"))
		draw_circle(pixel,4,Color("#fdf3c4"))
	if map.cave_full.mesh==null:
		draw_string(font,Vector2(16,58),"No explored passages on this level nearby.",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#a4b5bb"))
	draw_rect(Rect2(0,size.y-26,size.x,26),Color("#172027"))
	draw_string(font,Vector2(16,size.y-8),"Drag down: deeper  |  Drag up: higher  |  Explored tunnels only",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#a4b5bb"))
