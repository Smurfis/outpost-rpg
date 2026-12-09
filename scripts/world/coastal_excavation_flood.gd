extends RefCounted
## Bounded, local ocean connectivity. Derived from committed occupancy;
## no water edits, duplicate terrain or global fluid simulation.
const SEA_Y:=-3
const RADIUS:=7
const DEPTH:=12
const BUDGET:=180
const MAX_SPREAD:=4
const DIRECTIONS:Array[Vector3i]=[Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]
var wet:Dictionary={}
var next_wet:Dictionary={}
var levels:Dictionary={}
var next_levels:Dictionary={}
var queue:Array[Vector3i]=[]
var cursor:=0
var center:=Vector2i.MAX
var running:=false
var air:Callable
var ocean:Callable
var connected_preview:=false
var complete:=false

func clear()->void:
	wet={}
	next_wet={}
	levels={}
	next_levels={}
	queue.clear()
	cursor=0
	center=Vector2i.MAX
	running=false
	complete=false

func begin(at:Vector2i,air_cell:Callable,ocean_column:Callable,connected:bool=false)->void:
	connected_preview=connected
	center=at
	air=air_cell
	ocean=ocean_column
	next_wet={}
	next_levels={}
	queue=[]
	cursor=0
	running=true
	complete=false
	for z:int in range(at.y-RADIUS,at.y+RADIUS+1):
		for x:int in range(at.x-RADIUS,at.x+RADIUS+1):
			var p:=Vector3i(x,SEA_Y,z)
			if ocean.call(x,z) and air.call(p):
				next_wet[p]=Vector3.ZERO
				next_levels[p]=0
				queue.append(p)

func _inside(p:Vector3i)->bool:
	return p.y<=SEA_Y and p.y>=SEA_Y-DEPTH and absi(p.x-center.x)<=RADIUS and absi(p.z-center.y)<=RADIUS

## At most BUDGET cells each tick. Publish one complete connected result,
## not partially computed water. Unknown/unpublished cells are sealed.
func advance()->bool:
	if not running: return false
	var stop:int=mini(cursor+BUDGET,queue.size())
	while cursor<stop:
		var p:Vector3i=queue[cursor]
		cursor+=1
		var steps:Array[Vector3i]=DIRECTIONS
		if connected_preview: steps=[Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK,Vector3i.UP]
		for step:Vector3i in steps:
			var target:=p+step
			var level:int=0 if connected_preview or step==Vector3i.DOWN else int(next_levels[p])+1
			if level>MAX_SPREAD or not _inside(target) or not air.call(target): continue
			if next_levels.has(target) and int(next_levels[target])<=level: continue
			next_levels[target]=level
			next_wet[target]=Vector3.ZERO if connected_preview else Vector3(step)
			queue.append(target)
	if cursor<queue.size(): return false
	wet=next_wet
	levels=next_levels
	next_wet={}
	next_levels={}
	queue.clear()
	running=false
	complete=true
	return true

# Water uses fractional heights, not solid ramp IDs. A falling column
# resets horizontal reach; horizontal flow cannot climb or create sources.
func cell_height(p:Vector3i)->float:
	if not levels.has(p): return 0.0
	if connected_preview or wet.has(p+Vector3i.UP): return 1.0
	var full:float=0.18 if p.y==SEA_Y else 1.0
	return full*(1.0-float(levels[p])/float(MAX_SPREAD+1))

func corner_height(p:Vector3i,dx:int,dz:int)->float:
	var height:float=0.0
	for x:int in [dx-1,dx]:
		for z:int in [dz-1,dz]:
			height=maxf(height,cell_height(p+Vector3i(x,0,z)))
	return height

func top_corners(p:Vector3i)->PackedFloat32Array:
	return PackedFloat32Array([corner_height(p,0,0),corner_height(p,0,1),corner_height(p,1,1),corner_height(p,1,0)])

func surface_at(point:Vector3)->float:
	var p:=Vector3i(point.floor())
	if not wet.has(p): return -INF
	var corners:PackedFloat32Array=top_corners(p)
	var local:Vector3=point-Vector3(p)
	return p.y+preload("res://scripts/world/voxel_shape_mesh.gd").top_height(corners,local.x,local.z)

func contains(point:Vector3)->bool:
	return point.y<(-2.0 if connected_preview else -2.82) and point.y<surface_at(point)

func current_at(point:Vector3)->Vector3:
	if not contains(point): return Vector3.ZERO
	return Vector3(wet[Vector3i(point.floor())])*0.75
