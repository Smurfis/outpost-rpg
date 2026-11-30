extends RefCounted
## Fog of exploration: only loaded, visible, reachable floor samples.
## Keys retain their true Y so stacked passages never overwrite one another.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const UNDERGROUND := 100
const RADIUS := 5
const MAX_VISITS := 96
const DIRECTIONS := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]
var query

func _init(source = null) -> void:
	query = source

func floor_id(cell: Vector3i) -> int:
	var floor_sample: Dictionary = query.sample_cell(cell)
	if floor_sample.get("status")!="loaded" or not floor_sample.get("solid",false):
		return 0
	for y in [1,2]:
		var above: Dictionary = query.sample_cell(cell+Vector3i.UP*y)
		if above.get("status")!="loaded" or above.get("solid",true):
			return 0
	return int(floor_sample.id)

func discover(start: Vector3i, visible_floor: Callable, underground_at: Callable) -> Dictionary:
	var result := {}
	if floor_id(start)==0:
		return result
	var frontier: Array[Vector3i] = [start]
	var tested := {start:true}
	var visits := 0
	while not frontier.is_empty() and visits<MAX_VISITS:
		var cell: Vector3i=frontier.pop_front()
		visits+=1
		var id := floor_id(cell)
		if id==0 or (cell!=start and not bool(visible_floor.call(cell,id))):
			continue
		result[cell]=id+(UNDERGROUND if bool(underground_at.call(cell)) else 0)
		for direction in DIRECTIONS:
			for dy in [0,-1,1]:
				var next: Vector3i=cell+direction+Vector3i.UP*dy
				if tested.has(next) or absi(next.x-start.x)+absi(next.z-start.z)>RADIUS or absi(next.y-start.y)>RADIUS:
					continue
				tested[next]=true
				if floor_id(next)>0:
					frontier.append(next)
	return result

static func valid_value(value: Variant) -> bool:
	if typeof(value)!=TYPE_INT:
		return false
	if value==0:
		return true
	var id: int=value-UNDERGROUND if value>=UNDERGROUND else value
	return CATALOG.is_placeable(id)
