extends RefCounted
## Seeded regional route planning over the existing terrain. No voxel
## mutation, no new scene, no replacement of a cave or coastline.
const DIRS:Array[Vector2i]=[Vector2i.RIGHT,Vector2i.DOWN]
const MAX_SPAN:=112

static func surface_floor(terrain,cell:Vector2i)->int:
	var top:int=terrain.height_at(cell.x,cell.y)
	if top< -2: return -99999
	# A surface hole is not a traversable roof. The floor can only count
	# when the actual opening is a shallow, walkable lip.
	var floor_y:int=terrain.caves.floor_at(cell.x,cell.y)
	if floor_y!=terrain.caves.INVALID_FLOOR:
		var ceiling:int=terrain.caves.ceiling_at(cell.x,cell.y,floor_y)
		if ceiling>=top:
			if absi(top-floor_y)>1 or floor_y< -2: return -99999
			return floor_y
		if top-ceiling<1: return -99999
	if not terrain.is_solid(cell.x,top-1,cell.y): return -99999
	return top

static func route(terrain,start:Vector2i,goal:Vector2i,roads:Dictionary={},protected:Dictionary={}) -> Array[Vector2i]:
	var result:Array[Vector2i]=[]
	var lo:=Vector2i(mini(start.x,goal.x)-12,mini(start.y,goal.y)-12)
	var hi:=Vector2i(maxi(start.x,goal.x)+13,maxi(start.y,goal.y)+13)
	if hi.x-lo.x>MAX_SPAN or hi.y-lo.y>MAX_SPAN: return result
	var graph:=AStar3D.new()
	var ids:Dictionary={}
	var heights:Dictionary={}
	for z in range(lo.y,hi.y):
		for x in range(lo.x,hi.x):
			var cell:=Vector2i(x,z)
			if protected.has(cell): continue
			var y:=surface_floor(terrain,cell)
			if y==-99999: continue
			var id:=graph.get_available_point_id()
			ids[cell]=id
			heights[cell]=y
			graph.add_point(id,Vector3(x,y,z),1.0 if roads.has(cell) else 1.25)
	if not ids.has(start) or not ids.has(goal): return result
	for cell:Vector2i in ids:
		for d:Vector2i in DIRS:
			var next:=cell+d
			if ids.has(next) and absi(int(heights[cell])-int(heights[next]))<=1:
				graph.connect_points(ids[cell],ids[next])
	var points:PackedVector3Array=graph.get_point_path(ids[start],ids[goal])
	for p:Vector3 in points: result.append(Vector2i(roundi(p.x),roundi(p.z)))
	return result

static func landing(terrain,index:int)->Vector2i:
	var island:Dictionary=terrain.islands[index]
	var center:Vector2i=island.center
	# Existing east-side terraced shore is deliberately walkable.
	for distance in range(ceili(float(island.radius)),0,-1):
		var cell:=center+Vector2i(distance,0)
		if surface_floor(terrain,cell)>=-1: return cell
	return center

static func plan(terrain,index:int,targets:Dictionary,protected:Dictionary={}) -> Dictionary:
	var roads:Dictionary={}
	var routes:Dictionary={}
	var start:=landing(terrain,index)
	for id:String in targets:
		var goal:Vector2i=targets[id]
		var path:=route(terrain,start,goal,roads,protected)
		if path.is_empty(): continue
		routes[id]=path
		for cell:Vector2i in path:
			roads[cell]=surface_floor(terrain,cell)
	return {"landing":start,"routes":routes,"roads":roads}
