extends RefCounted
## Bounded, local ocean connectivity. Derived from committed occupancy;
## no water edits, duplicate terrain or global fluid simulation.
const SEA_Y:=-3
const RADIUS:=7
const DEPTH:=12
const BUDGET:=180
const DIRECTIONS:Array[Vector3i]=[Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK,Vector3i.UP]
var wet:Dictionary={}
var next_wet:Dictionary={}
var queue:Array[Vector3i]=[]
var cursor:=0
var center:=Vector2i.MAX
var running:=false
var air:Callable
var ocean:Callable

func clear()->void:
	wet.clear()
	next_wet.clear()
	queue.clear()
	cursor=0
	center=Vector2i.MAX
	running=false

func begin(at:Vector2i,air_cell:Callable,ocean_column:Callable)->void:
	center=at
	air=air_cell
	ocean=ocean_column
	next_wet={}
	queue=[]
	cursor=0
	running=true
	for z:int in range(at.y-RADIUS,at.y+RADIUS+1):
		for x:int in range(at.x-RADIUS,at.x+RADIUS+1):
			var p:=Vector3i(x,SEA_Y,z)
			if ocean.call(x,z) and air.call(p):
				next_wet[p]=Vector3.ZERO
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
		for step:Vector3i in DIRECTIONS:
			var target:=p+step
			if not _inside(target) or next_wet.has(target) or not air.call(target): continue
			next_wet[target]=Vector3(step)
			queue.append(target)
	if cursor<queue.size(): return false
	wet=next_wet
	next_wet={}
	queue.clear()
	running=false
	return true

func contains(point:Vector3)->bool:
	return point.y<-2.82 and wet.has(Vector3i(point.floor()))

func current_at(point:Vector3)->Vector3:
	if not contains(point): return Vector3.ZERO
	return Vector3(wet[Vector3i(point.floor())])*0.75
