extends Control
## Separate, read-only elevation map. Uses revealed physical floor keys.
var service: Node
var selected_band:=0
var follows_player:=true
var plot_origin:=Vector2.ZERO
var plot_min:=Vector2.ZERO
var plot_scale:=0.0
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

func destination_at(point: Vector2) -> Vector3:
	if plot_scale<=0.0: return Vector3.INF
	var xz: Vector2=plot_min+(point-plot_origin)/plot_scale
	var best:=Vector3.INF
	var distance:=0.75
	for p: Vector3i in service.underground_map.display_cells():
		if service.underground_map.band(p.y)!=selected_band: continue
		var d:=Vector2(p.x+0.5,p.z+0.5).distance_squared_to(xz)
		if d<distance:
			distance=d
			best=Vector3(p)+Vector3(0.5,0.45,0.5)
	return best

func _draw() -> void:
	plot_scale=0.0
	if service==null or not is_instance_valid(service.game.hero): return
	draw_rect(Rect2(Vector2.ZERO,size),Color("#172027"))
	var font:=ThemeDB.fallback_font
	draw_string(font,Vector2(16,26),"SKELETAL CITY  |  Y %d to %d" % [selected_band*8,selected_band*8+7],HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#f1d49a"))
	var cells: Array[Vector3i]=[]
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	for p: Vector3i in service.underground_map.display_cells():
		if service.underground_map.band(p.y)!=selected_band: continue
		cells.append(p)
		var xy:=Vector2(p.x,p.z)
		lo=lo.min(xy)
		hi=hi.max(xy)
	if cells.is_empty():
		draw_string(font,Vector2(16,58),"No explored passages on this level.",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#a4b5bb"))
		return
	var span:=hi-lo+Vector2.ONE
	var area:=Vector2(maxf(1.0,size.x-32),maxf(1.0,size.y-72))
	var scale_by:=minf(16.0,minf(area.x/span.x,area.y/span.y))
	var origin:=Vector2(16,40)+(area-span*scale_by)*0.5
	plot_origin=origin
	plot_min=lo
	plot_scale=scale_by
	for p in cells:
		var pixel:=origin+(Vector2(p.x,p.z)-lo)*scale_by
		var tint:=Color("#968c70").lerp(Color("#d9bd84"),float(posmod(p.y,8))/7.0)
		draw_rect(Rect2(pixel,Vector2.ONE*scale_by),tint)
	var at: Vector3=service.game.hero.global_position
	if current_band()==selected_band:
		var pixel:=origin+(Vector2(at.x,at.z)-lo)*scale_by
		draw_circle(pixel,5,Color("#fdf3c4"))
	draw_string(font,Vector2(16,size.y-10),"Explored passages only  |  North up",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#a4b5bb"))
