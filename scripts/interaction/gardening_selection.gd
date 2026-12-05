extends RefCounted
## One explicit world selection gesture. Input routing owns the pointer
## until its actual release even after cancellation. Never reinterpret
## a cancelled garden drag as a move, attack, camera swipe or placement.
const STATE=preload("res://scripts/world/gardening_state.gd")
const NONE:=-1
const MOUSE:=-2
var pointer:int=NONE
var blocked:=false
var first:Variant=null
var last:Variant=null
var cells:Array[Vector3i]=[]
var generation:=0

func begin(id:int,cell:Variant)->bool:
	if pointer!=NONE or (id<0 and id!=MOUSE): return false
	pointer=id
	blocked=not STATE.valid_cell(cell)
	first=cell if not blocked else null
	last=first
	cells.clear()
	generation+=1
	return true

func update(id:int,cell:Variant,resolve:Callable)->bool:
	if pointer!=id: return false
	cells.clear()
	last=null
	if blocked or not STATE.valid_cell(first) or not STATE.valid_cell(cell): return true
	last=cell
	cells=STATE.drag(Vector2i(first.x,first.z),Vector2i(last.x,last.z),resolve)
	return true

func release(id:int,cancelled:bool)->bool:
	if pointer!=id: return false
	pointer=NONE
	if blocked or cancelled or last==null: cells.clear()
	first=null
	last=null
	blocked=false
	return true

func cancel(keep_pointer:bool=true)->void:
	generation+=1
	cells.clear()
	first=null
	last=null
	blocked=keep_pointer and pointer!=NONE
	if not keep_pointer: pointer=NONE

func owns(id:int)->bool:
	return pointer==id and id!=NONE
