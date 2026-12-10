extends RefCounted
## Original island sea-plane contract for the conservative dry-owner lane.
## Not a flood generator: submerged excavation and wet cave transfer remain
## unsupported. Query actual ready native occupancy; unknown is not dry.
const SEA:float=-2.82
const SEA_CELL:int=-3
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const BEDROCK:int=-7
enum State { UNKNOWN, DRY, WET }

## The original ocean only covers naturally exposed coastal columns.
## Require a clear vertical connection to the sea surface from the sample.
## A below-sea enclosed air cell is UNKNOWN, not an invented dry cave.
static func classify(point:Vector3,original_height:float,known:Callable,material:Callable)->int:
	if not point.is_finite() or not is_finite(original_height) or not known.is_valid() or not material.is_valid(): return State.UNKNOWN
	if point.y>=SEA: return State.DRY
	var cell:=Vector3i(point.floor())
	if cell.y<BEDROCK: return State.UNKNOWN
	for y:int in range(cell.y,SEA_CELL+1):
		var p:=Vector3i(cell.x,y,cell.z)
		if not known.call(p): return State.UNKNOWN
		if int(material.call(p))!=STORE.AIR:
			return State.DRY if y==cell.y else State.UNKNOWN
	if original_height>SEA: return State.UNKNOWN
	# A roof/block at the next voxel cannot be an original open ocean
	# source. The sea plane itself lies inside cell -3, not at y=-3.
	var above:=Vector3i(cell.x,SEA_CELL+1,cell.z)
	if not known.call(above) or int(material.call(above))!=STORE.AIR: return State.UNKNOWN
	return State.WET

## Look for actual support within a single existing swimming step.
## Check support, feet and head, not the old generated surface height.
static func shore_target(current_y:float,column:Vector2i,step_height:float,known:Callable,material:Callable)->float:
	var baseline:=SEA-0.78
	if not is_finite(current_y) or not is_finite(step_height) or step_height<0.0 or not known.is_valid() or not material.is_valid(): return baseline
	var bottom:=maxi(BEDROCK+1,ceili(current_y-0.30))
	var top:=floori(current_y+step_height+0.30)
	for foot:int in range(top,bottom-1,-1):
		var p:=Vector3i(column.x,foot,column.y)
		if not known.call(p+Vector3i.DOWN) or not known.call(p) or not known.call(p+Vector3i.UP): continue
		if int(material.call(p+Vector3i.DOWN))!=STORE.AIR and int(material.call(p))==STORE.AIR and int(material.call(p+Vector3i.UP))==STORE.AIR:
			return maxf(baseline,float(foot)+0.16)
	return baseline

## Original dry cave policy: no below-sea cave span in the full source
## apron. Surface beach/ocean columns remain supported by legacy water.
## Reject a source that requires interior water connectivity simulation.
static func dry_cave_source(source,area:Rect2i,apron:int)->bool:
	if source==null or apron<1 or area.size!=Vector2i(48,48): return false
	var padded:=area.grow(apron)
	for cell:Vector2i in source.caves.floors:
		if not padded.has_point(cell): continue
		var floor_y:int=source.caves.floor_at(cell.x,cell.y)
		if float(floor_y)<=SEA+1.0 or not source.is_solid(cell.x,floor_y-1,cell.y): return false
	return true
