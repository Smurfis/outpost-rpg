extends RefCounted
## One immutable snapshot of the existing validated WFC/BSP plan.
## Legacy material 0 is NOT air; every authored cell has an explicit mapping.
const PLAN = preload("res://scripts/world/terrain_city_lab_plan.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const CLIP = preload("res://scripts/world/voxel_structure_plan.gd")
const ORIGIN := Vector3i(64,-44,-44)
const CITY_MIN := ORIGIN-Vector3i(0,3,0)
const CITY_MAX := Vector3i(152,-15,44)
const CEILING_Y := -18
const ENTRY_X := 18
const GATE_X := 64
const GATE_Z := 0
var cells: Dictionary = {}
var approach: Dictionary = {}
var markers: Array[Dictionary] = []
var gate_floor := -38
var ready := false

func build(profile) -> bool:
	var plan := PLAN.new()
	if not plan.generate(64012,0,0,"goblin"):
		return false
	var output := {}
	for local in plan.blocks:
		var id: int = plan.blocks[local]
		var p: Vector3i = ORIGIN+local
		if id < 0 or id > 6 or p.y < CITY_MIN.y+1 or p.y >= CEILING_Y:
			return false
		output[p] = CATALOG.CITY_IDS[id]
	gate_floor = ORIGIN.y+plan.height_at(Vector2i(0,44))
	var start_floor: int = profile.column(ENTRY_X,GATE_Z).x-1
	if absi(gate_floor-start_floor)>GATE_X-ENTRY_X:
		return false
	var entry_columns := {}
	for x in range(ENTRY_X,GATE_X):
		var t := float(x-ENTRY_X)/float(GATE_X-ENTRY_X)
		var next_t := float(x+1-ENTRY_X)/float(GATE_X-ENTRY_X)
		var floor_y := roundi(lerpf(start_floor,gate_floor,t))
		var next_y := roundi(lerpf(start_floor,gate_floor,next_t))
		var floor_id := CATALOG.model_id(CATALOG.STONE,"ramp",3) if next_y<floor_y else CATALOG.STONE
		entry_columns[x] = Vector2i(floor_y,floor_id)
	output.make_read_only()
	entry_columns.make_read_only()
	cells = output
	approach = entry_columns
	for marker in plan.population_markers:
		markers.append(marker.duplicate(true))
	ready = true
	return true

func intersects(origin: Vector3i,size:Vector3i) -> bool:
	return not CLIP.clip(CITY_MIN,CITY_MAX,origin,size).is_empty() or not CLIP.clip(Vector3i(ENTRY_X,-64,-2),Vector3i(GATE_X,35,3),origin,size).is_empty()

func fully_overrides(origin: Vector3i,size: Vector3i) -> bool:
	var end:=origin+size
	return ready and size.x>0 and size.y>0 and size.z>0 and origin.x>=CITY_MIN.x and origin.y>=CITY_MIN.y and origin.z>=CITY_MIN.z and end.x<=CITY_MAX.x and end.y<=CITY_MAX.y and end.z<=CITY_MAX.z

func fill_block(buffer,origin: Vector3i) -> void:
	if not ready:
		return
	var size: Vector3i = buffer.get_size()
	var city := CLIP.clip(CITY_MIN,CITY_MAX,origin,size)
	if not city.is_empty():
		var lo: Vector3i = city.lo
		var hi: Vector3i = city.hi
		# Fill the chamber with air and publish solid foundation/roof as
		# rectangular spans. Only actual authored cells need individual writes.
		buffer.fill_area(CATALOG.AIR,lo-origin,hi-origin,0)
		if lo.y==CITY_MIN.y:
			buffer.fill_area(CATALOG.STONE,lo-origin,Vector3i(hi.x,lo.y+1,hi.z)-origin,0)
		if hi.y>CEILING_Y:
			buffer.fill_area(CATALOG.STONE,Vector3i(lo.x,maxi(lo.y,CEILING_Y),lo.z)-origin,hi-origin,0)
		for z in range(lo.z,hi.z):
			for x in range(lo.x,hi.x):
				for y in range(maxi(lo.y,CITY_MIN.y+1),mini(hi.y,CEILING_Y)):
					var p:=Vector3i(x,y,z)
					var id: int=cells.get(p,CATALOG.AIR)
					if id!=CATALOG.AIR:
						var local:=p-origin
						buffer.set_voxel(id,local.x,local.y,local.z,0)
	var entry := CLIP.clip(Vector3i(ENTRY_X,-64,-2),Vector3i(GATE_X,35,3),origin,size)
	if entry.is_empty():
		return
	var lo: Vector3i = entry.lo
	var hi: Vector3i = entry.hi
	for x in range(lo.x,hi.x):
		var column: Vector2i = approach[x]
		for z in range(lo.z,hi.z):
			for y in range(maxi(lo.y,column.x-1),mini(hi.y,column.x+5)):
				var local := Vector3i(x,y,z)-origin
				var id: int = CATALOG.STONE if y<column.x else column.y if y==column.x else CATALOG.AIR
				buffer.set_voxel(id,local.x,local.y,local.z,0)
