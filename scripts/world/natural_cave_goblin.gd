extends "res://scripts/world/mine_goblin.gd"
## Combat, pursuit and death effects are shared with the physical mine.
var encounter_id: String
const NATIVE_NAV=preload("res://scripts/world/voxel_section_navigation.gd")
var native_world:Variant
var island_root:Variant
# Match the original Guardian capsule, rather than underestimating it.
var body_radius:float=0.46
var body_height:float=1.56
var native_reserved:=false
var route:Array[Vector3i]=[]
var route_goal:=Vector3i.MAX
var route_retry_msec:=0
var nav:=NATIVE_NAV.new()

func _logical(at:Vector3)->Vector3:
	return island_root.to_local(at) if is_instance_valid(island_root) else at

func _native_at(at:Vector3)->bool:
	return is_instance_valid(native_world) and native_world.native_cave_owner_at(at)

func _touches_owner(at:Vector3,to:Vector3)->bool:
	if not is_instance_valid(island_root): return false
	return preload("res://scripts/world/island_ownership_reservations.gd").blocks_motion(island_root.owned_areas,at,to,body_radius)

func _foot(at:Vector3)->Vector3i:
	return Vector3i(floori(at.x),floori(at.y+0.15),floori(at.z))

func _ready_cell(cell:Vector3i)->bool:
	return _native_at(Vector3(cell)+Vector3(0.5,0.05,0.5)) and native_world.native_navigation_cell_ready(cell)

func _release_native()->void:
	if native_reserved and is_instance_valid(native_world): native_world.release_npc(self)
	native_reserved=false

func admit_guardian_motion(motion:Vector3)->bool:
	var at:=_logical(global_position)
	var to:=_logical(global_position+motion)
	if not at.is_finite() or not to.is_finite(): return false
	if not _touches_owner(at,to):
		_release_native()
		return true
	# First policy: keep pursuit inside admitted native terrain. Do not
	# cross a mixed native/legacy seam until its route parity is accepted.
	if not _native_at(at) or not _native_at(to) or not native_world.admit_npc(self,motion): return false
	native_reserved=true
	return true

func _underground()->bool:
	if not is_instance_valid(hero) or terrain==null: return false
	var p:=_logical(hero.global_position)
	if _native_at(p):
		return _ready_cell(_foot(p)) and p.y+1<terrain.height_at(floori(p.x),floori(p.z))
	var cell:=Vector2i(floori(p.x),floori(p.z))
	var floor_y:int=terrain.caves.floor_at(cell.x,cell.y)
	return absf(p.y-floor_y)<1.75 and p.y+1<terrain.height_at(cell.x,cell.y)

func melee_visible()->bool:
	if not is_instance_valid(hero): return false
	var at:=_logical(global_position)
	var target:=_logical(hero.global_position)
	if _touches_owner(at,target):
		if not native_reserved or not _ready_cell(_foot(at)) or not _ready_cell(_foot(target)): return false
	return super.melee_visible()

func pursuit_direction(to_player:Vector3)->Vector3:
	if not _underground(): return Vector3.ZERO
	var at:=_logical(global_position)
	var target:=_logical(hero.global_position)
	if not _touches_owner(at,target):
		# Original graph, in logical coordinates after a floating rebase.
		var from:=Vector2i(floori(at.x),floori(at.z))
		var to:=Vector2i(floori(target.x),floori(target.z))
		if from!=last_from or to!=last_to:
			last_from=from
			last_to=to
			waypoints=CAVE_PATH._branch_path(terrain.caves,from,to,target)
		if waypoints.is_empty(): return Vector3.ZERO
		var step:=waypoints[0]-at
		step.y=0
		return step.normalized() if from!=to else to_player.normalized()
	var foot:=_foot(at)
	var goal:=_foot(target)
	if not _ready_cell(foot) or not _ready_cell(goal): return Vector3.ZERO
	if foot==goal: return to_player.normalized()
	# Short bounded native route; no graph fallback for a blocked edge.
	# Re-evaluate the next actual swept edge even on a cached route.
	while route.size()>1 and route[0]!=foot and route[1]==foot: route.pop_front()
	var now:=Time.get_ticks_msec()
	if goal!=route_goal or route.is_empty() or route[0]!=foot or (route.size()>1 and not native_world.native_navigation_edge_ready(foot,route[1])):
		route.clear()
		if now<route_retry_msec: return Vector3.ZERO
		route_retry_msec=now+250
		route_goal=goal
		route=nav.route_local(native_world.stream.streamer.world.voxels,foot,goal,_ready_cell,3500,native_world.native_navigation_voxel_ready)
	if route.size()<2 or not native_world.native_navigation_edge_ready(foot,route[1]): return Vector3.ZERO
	var next:=Vector3(route[1])+Vector3(0.5,0,0.5)
	var direction:=next-at
	direction.y=0
	return direction.normalized()

func population_target_ready()->bool:
	var at:=_logical(global_position)
	if not _touches_owner(at,at): return true
	return native_reserved and _ready_cell(_foot(at))

func _exit_tree()->void:
	_release_native()
	super._exit_tree()

func receive_damage(amount: float) -> void:
	if not alive:
		return
	super.receive_damage(amount)
	var game = hero.game
	game.natural_cave_encounters[encounter_id] = maxf(0.0, hp)
	if alive:
		game._save()
	else:
		_release_native()
		game.on_enemy_killed("goblin")
