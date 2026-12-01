extends RefCounted
## Finite, session-local fluid volume. Never writes to the terrain tool.
## Query contract: -1 unavailable, 0 blocked, 1 loaded empty cell.
const CAPACITY := 8
const MAX_CELLS := 256
const MAX_UNITS := 2048
const MAX_VISITS := 32
const DIRECTIONS := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]
var levels: Dictionary={}
var cursor := 0
var tick_index := 0
var total := 0

func amount(cell: Vector3i) -> int:
	return int(levels.get(cell,0))

func inject(cell: Vector3i,units: int,space: Callable) -> bool:
	if units<=0 or amount(cell)+units>CAPACITY or total+units>MAX_UNITS:
		return false
	if (not levels.has(cell) and levels.size()>=MAX_CELLS) or int(space.call(cell))!=1:
		return false
	levels[cell]=amount(cell)+units
	total+=units
	return true

func _transfer(from: Vector3i,to: Vector3i,units: int) -> int:
	var moved:=mini(units,mini(amount(from),CAPACITY-amount(to)))
	if moved<=0 or (not levels.has(to) and levels.size()>=MAX_CELLS and moved<amount(from)):
		return 0
	var remaining:=amount(from)-moved
	if remaining==0:
		levels.erase(from)
	else:
		levels[from]=remaining
	levels[to]=amount(to)+moved
	return moved

func step(space: Callable,budget: int=MAX_VISITS) -> Dictionary:
	var keys: Array=levels.keys()
	var visits:=mini(clampi(budget,0,MAX_VISITS),keys.size())
	var moved:=0
	if keys.is_empty():
		cursor=0
		return {"visits":0,"moved":0}
	var start:=posmod(cursor,keys.size())
	for i in range(visits):
		var cell: Vector3i=keys[(start+i)%keys.size()]
		if amount(cell)==0 or int(space.call(cell))!=1:
			continue
		var below:=cell+Vector3i.DOWN
		var below_state:=int(space.call(below))
		# Defer at an unknown boundary; never assume support or air.
		if below_state<0:
			continue
		if below_state==1 and amount(below)<CAPACITY:
			moved+=_transfer(cell,below,amount(cell))
			continue
		# Gravity first. On support, move half the difference sideways.
		# Rotate the first direction so no cardinal direction is privileged.
		for j in range(DIRECTIONS.size()):
			var offset: Vector3i=DIRECTIONS[posmod(tick_index+i+j,DIRECTIONS.size())]
			var next:=cell+offset
			if int(space.call(next))!=1:
				continue
			var difference:=amount(cell)-amount(next)
			if difference>=2:
				moved+=_transfer(cell,next,difference/2)
	cursor=start+visits
	tick_index+=1
	return {"visits":visits,"moved":moved}

func clear() -> void:
	levels.clear()
	cursor=0
	tick_index=0
	total=0
