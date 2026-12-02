extends Control
## Restoration-only, bounded explored passage map. No depth-band paging,
## terrain meshes, viewport rendering or unvisited cave geometry.
var service:Node
var visible_cells:Array[Vector3i]=[]
var focus:=Vector3i.ZERO
var last_revision:=-1
var last_foot:=Vector3i.MAX
var clock:=0.0
const RADIUS:=24
const LIMIT:=1600

func setup(owner:Node)->void:
	service=owner
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_process(false)

func follow_player()->void:
	last_revision=-1
	_refresh()
	set_process(true)

func _notification(what:int)->void:
	if what==NOTIFICATION_VISIBILITY_CHANGED:
		set_process(is_visible_in_tree())
		if is_visible_in_tree() and is_instance_valid(service): follow_player()

func _process(delta:float)->void:
	if not is_visible_in_tree(): return
	clock+=delta
	if clock<0.25: return
	clock=0.0
	_refresh()

func _refresh()->void:
	if not is_instance_valid(service) or not is_instance_valid(service.game.hero): return
	var at:Vector3=service.game.hero.global_position
	var foot:=Vector3i(floori(at.x),floori(at.y+0.15),floori(at.z))
	var revision:int=service.underground_map.revision
	if revision==last_revision and foot==last_foot: return
	last_revision=revision
	last_foot=foot
	focus=foot
	visible_cells.clear()
	for p:Vector3i in service.underground_map.cells:
		if absi(p.x-foot.x)>RADIUS or absi(p.z-foot.z)>RADIUS: continue
		visible_cells.append(p)
	# Draw remote elevations first; prefer nearest and current passage if
	# the budget is exhausted. No discovery is performed by this view.
	visible_cells.sort_custom(func(a:Vector3i,b:Vector3i)->bool:
		var da:int=absi(a.y-foot.y)
		var db:int=absi(b.y-foot.y)
		if da!=db: return da<db
		return a.distance_squared_to(foot)<b.distance_squared_to(foot)
	)
	if visible_cells.size()>LIMIT: visible_cells.resize(LIMIT)
	visible_cells.reverse()
	queue_redraw()

func _cell_size()->float:
	return maxf(1.0,minf(size.x,maxf(1.0,size.y-80.0))/float(RADIUS*2+3))

func _project(p:Vector3i)->Vector2:
	var s:float=_cell_size()
	return size*0.5+Vector2(p.x-focus.x,p.z-focus.z)*s

func destination_at(point:Vector2)->Vector3:
	var best:=Vector3.INF
	var score:float=144.0
	for p:Vector3i in visible_cells:
		var distance:float=_project(p).distance_squared_to(point)+float(absi(p.y-focus.y))*4.0
		if distance<score:
			score=distance
			best=Vector3(p)+Vector3(0.5,0.45,0.5)
	return best

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#182229"))
	var font:=ThemeDB.fallback_font
	var s:float=_cell_size()
	for p:Vector3i in visible_cells:
		var shade:float=clampf(1.0-float(absi(p.y-focus.y))*0.075,0.28,1.0)
		draw_rect(Rect2(_project(p)-Vector2.ONE*s*0.5,Vector2.ONE*maxf(1.0,s-0.5)),Color("#b8ac87").darkened(1.0-shade))
	draw_circle(size*0.5,5.0,Color("#f7db80"))
	draw_string(font,Vector2(16,28),"EXPLORED PASSAGES",HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color("#f1d49a"))
	draw_string(font,Vector2(16,48),"Current passage highlighted • other known depths dimmed",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#c2cbd0"))
	if visible_cells.is_empty():
		draw_string(font,Vector2(16,72),"Explore tunnels to reveal them.",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#a4b5bb"))
