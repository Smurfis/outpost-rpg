extends RefCounted
## Shortest walkable 2-D grid route to a crafting station's usable perimeter.
## Designed for the streamed voxel outpost: graph built only when the player
## taps a station, not every frame. Dynamic controls always override walking.
const GRID_STEP: float = 1.0
const APPROACH_RADIUS: float = 2.65
const STATION_SOLID_RADIUS: float = 1.70
const WORLD_PADDING: int = 7
const VOXEL_NAV = preload("res://scripts/world/voxel_section_navigation.gd")
const VOXEL_STORE = preload("res://scripts/world/voxel_section_store.gd")
const CAVE_PATH = preload("res://scripts/navigation/fractal_cave_path.gd")

static func _ground(surface: Node, x: float, z: float) -> float:
	if surface != null and surface.has_method("surface_y_at"):
		return float(surface.call("surface_y_at", x, z))
	return -0.055

static func plan(start: Vector3, station_id: String, stations: Dictionary, surface: Node = null) -> PackedVector3Array:
	var output := PackedVector3Array()
	if not stations.has(station_id):
		return output
	var target: Vector3 = stations[station_id]
	var start_cell := Vector2i(roundi(start.x), roundi(start.z))
	var target_cell := Vector2i(roundi(target.x), roundi(target.z))
	var minimum := Vector2i(mini(start_cell.x, target_cell.x) - WORLD_PADDING, mini(start_cell.y, target_cell.y) - WORLD_PADDING)
	var maximum := Vector2i(maxi(start_cell.x, target_cell.x) + WORLD_PADDING + 1, maxi(start_cell.y, target_cell.y) + WORLD_PADDING + 1)
	# No multi-thousand-cell world graph: an interaction only needs this route.
	if maximum.x - minimum.x > 90 or maximum.y - minimum.y > 90:
		return output
	var graph := AStarGrid2D.new()
	graph.region = Rect2i(minimum, maximum - minimum)
	graph.cell_size = Vector2.ONE * GRID_STEP
	graph.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	graph.update()
	var castle:Node3D=null
	if is_instance_valid(surface) and is_instance_valid(surface.get_parent()) and "starter_castle" in surface.get_parent():
		castle=surface.get_parent().starter_castle
	for x in range(minimum.x, maximum.x):
		for z in range(minimum.y, maximum.y):
			var cell := Vector2i(x, z)
			var horizontal := Vector2(float(x), float(z))
			if is_instance_valid(castle) and castle.blocks_navigation(horizontal):
				graph.set_point_solid(cell)
				continue
			# Crafting stations are obstacles, not the place the avatar should
			# walk through. Approach the accessible perimeter instead.
			for key in stations:
				var position: Vector3 = stations[key]
				if horizontal.distance_to(Vector2(position.x, position.z)) < STATION_SOLID_RADIUS:
					graph.set_point_solid(cell)
					break
			# Avoid steep terraces which the character's auto-step cannot climb.
			if not graph.is_point_solid(cell) and surface != null:
				var height: float = _ground(surface, float(x), float(z))
				if absf(height - _ground(surface, float(x + 1), float(z))) > 1.1 and absf(height - _ground(surface, float(x - 1), float(z))) > 1.1:
					graph.set_point_solid(cell)
				elif absf(height - _ground(surface, float(x), float(z + 1))) > 1.1 and absf(height - _ground(surface, float(x), float(z - 1))) > 1.1:
					graph.set_point_solid(cell)
	graph.set_point_solid(start_cell, false)
	var shortest: float = INF
	# Sample eight approach angles rather than walking into the station. A*
	# chooses the least-cost reachable route around the surrounding props.
	for index in range(8):
		var angle: float = TAU * float(index) / 8.0
		var destination := Vector2i(roundi(target.x + cos(angle) * APPROACH_RADIUS), roundi(target.z + sin(angle) * APPROACH_RADIUS))
		if not graph.is_in_boundsv(destination) or graph.is_point_solid(destination):
			continue
		var id_path: Array[Vector2i] = graph.get_id_path(start_cell, destination)
		if id_path.is_empty():
			continue
		var distance: float = 0.0
		for j in range(1, id_path.size()):
			distance += Vector2(id_path[j]).distance_to(Vector2(id_path[j - 1]))
		if distance >= shortest:
			continue
		shortest = distance
		output.clear()
		for j in range(1, id_path.size()):
			var point: Vector2i = id_path[j]
			output.append(Vector3(float(point.x), _ground(surface, float(point.x), float(point.y)) + 0.35, float(point.y)))
	return output

static func uses_native_route(game:Node3D,start:Vector3,target:Vector3)->bool:
	var mainland:Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
	return is_instance_valid(mainland) and (mainland.native_navigation_at(mainland.world_position(start)) or mainland.native_navigation_at(mainland.world_position(target)))

## Shared physical line-of-sight for planning AND actual interaction.
## A resource's own body can terminate the ray; a solid terrain face,
## other prop or unrelated actor cannot. Never use camera cutaway rays.
static func interaction_visible(game:Node3D,start:Vector3,point:Vector3,entity:Node3D=null)->bool:
	if not start.is_finite() or not point.is_finite() or not is_instance_valid(game.hero): return false
	var ray:=PhysicsRayQueryParameters3D.create(start+Vector3.UP*0.9,point+Vector3.UP*0.5,1,[game.hero.get_rid()])
	var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return true
	var body:Node=hit.get("collider")
	if not is_instance_valid(body) or not is_instance_valid(entity): return false
	if body.get_meta("physical_voxel_section",false) or body.get_meta("visual_cut_edge",false): return false
	return body==entity or entity.is_ancestor_of(body) or body.get_meta("world_target",null)==entity

static func _native_plan(game:Node3D,mainland,start:Vector3,target:Vector3,reach:float,entity:Node3D=null)->PackedVector3Array:
	var result:=PackedVector3Array()
	var a_world:Vector3=mainland.world_position(start)
	var b_world:Vector3=mainland.world_position(target)
	var a:=Vector3i(floori(a_world.x),floori(a_world.y+0.15),floori(a_world.z))
	var b:=Vector3i(floori(b_world.x),floori(b_world.y+0.15),floori(b_world.z))
	var goals:Dictionary={}
	if reach<=0.0:
		goals[b]=true
	else:
		# An enemy or interactable need not occupy a walkable voxel.
		# Consider bounded dry perimeter floors with unobstructed reach.
		var radius:=clampi(ceili(reach),1,6)
		for z:int in range(b.z-radius,b.z+radius+1):
			for x:int in range(b.x-radius,b.x+radius+1):
				for y:int in range(b.y-radius,b.y+radius+1):
					var p:=Vector3i(x,y,z)
					var at:Vector3=mainland.scene_position(Vector3(p)+Vector3(0.5,0.05,0.5))
					if not at.is_finite() or at.distance_to(target)>=reach-0.15: continue
					if not mainland.native_navigation_cell_ready(p): continue
					if interaction_visible(game,at,target,entity): goals[p]=true
	var store:VOXEL_STORE=mainland.stream.streamer.world.voxels
	var path:=VOXEL_NAV.new().route_to_any(store,a,goals,mainland.native_navigation_cell_ready,VOXEL_NAV.MAX_SEARCH,mainland.native_navigation_voxel_ready)
	if path.is_empty(): return result
	# Keep the original centred floor destination even for a same-cell
	# click. Do not append an unchecked fractional point in a voxel wall.
	for i:int in range(1 if path.size()>1 else 0,path.size()):
		result.append(mainland.scene_position(Vector3(path[i])+Vector3(0.5,0.0,0.5)))
	return result

static func plan_world(game: Node3D, start: Vector3, target: Vector3, reach: float = 0.0, force_native:bool=false,entity:Node3D=null) -> PackedVector3Array:
	var mainland: Variant=game.terrain_surface.get("continental_world") if game.terrain_surface!=null else null
	if force_native or uses_native_route(game,start,target):
		if not is_instance_valid(mainland): return PackedVector3Array()
		return _native_plan(game,mainland,start,target,reach,entity)
	# Use the actual carved 3D floor when both ends are within a cavern.
	# A sky-down physics ray would otherwise pick the mountain roof.
	var cavern: Dictionary = CAVE_PATH.try_plan(game, start, target, reach) if not is_instance_valid(mainland) or mainland.current_origin()==[0,0,0] else {}
	if cavern.get("applicable", false):
		return cavern.get("path", PackedVector3Array())
	# Reuse the station grid/perimeter model, but validate each edge against
	# actual loaded voxel/dungeon colliders (including cliffs and walls).
	var result := PackedVector3Array()
	# Owned surface voxels occupy [cell,cell+1). Integer-grid rays can
	# land exactly on a native section seam, and the rounded final node
	# may lie in the neighbouring owner even when the click is inside.
	# Use cell centres for routes touching durable island ownership;
	# preserve the established grid for ordinary legacy/station routes.
	var centered:=false
	if is_instance_valid(mainland) and mainland.column_recovery!=null and mainland.column_recovery.active:
		var logical_start:Vector3=mainland.world_position(start)
		var logical_target:Vector3=mainland.world_position(target)
		centered=mainland.column_recovery.touches(logical_start,logical_target,0.4)
		if reach<=0.0 and not is_instance_valid(entity):
			centered=mainland.column_recovery.ground_route_near_owner(logical_start,logical_target)
	var offset_xz:float=0.5 if centered else 0.0
	var first := Vector2i(floori(start.x),floori(start.z)) if centered else Vector2i(roundi(start.x),roundi(start.z))
	var last := Vector2i(floori(target.x),floori(target.z)) if centered else Vector2i(roundi(target.x),roundi(target.z))
	var minimum := Vector2i(mini(first.x, last.x) - WORLD_PADDING, mini(first.y, last.y) - WORLD_PADDING)
	var maximum := Vector2i(maxi(first.x, last.x) + WORLD_PADDING, maxi(first.y, last.y) + WORLD_PADDING)
	if maximum.x - minimum.x > 70 or maximum.y - minimum.y > 70:
		return result
	var graph := AStar3D.new()
	var cells: Dictionary = {}
	var excluded: Array[RID] = [game.hero.get_rid()]
	for enemy in game.get_tree().get_nodes_in_group("enemies"):
		if enemy is CollisionObject3D:
			excluded.append(enemy.get_rid())
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var top: float = maxf(start.y, target.y) + 5.0
	var archipelago: Variant = game.terrain_surface.get("archipelago") if game.terrain_surface != null else null
	var closed_access = null
	if archipelago != null and archipelago.mine != null and archipelago.mine.access.closed:
		closed_access = archipelago.mine.access
	for x in range(minimum.x, maximum.x + 1):
		for z in range(minimum.y, maximum.y + 1):
			var cell := Vector2i(x, z)
			var ray_top: float = top
			var ray_bottom: float = minf(start.y, target.y) - 6.0
			# Inside a roofed fractal cave the highest solid surface is the
			# mountain roof. A ray from above will select that roof as a
			# walking node, making clicks in the tunnel impossible to route.
			# Sample from inside the carved air column down to its true floor.
			if archipelago != null and archipelago.terrain != null:
				var logical_cell:Vector3=game.to_local(Vector3(x+offset_xz,0,z+offset_xz))
				var floor_y: int = archipelago.terrain.caves.floor_at(floori(logical_cell.x),floori(logical_cell.z))
				if floor_y != -99999 and (closed_access == null or not closed_access.roofed.has(Vector2i(floori(logical_cell.x),floori(logical_cell.z)))):
					ray_top = float(floor_y) + 1.60
					ray_bottom = float(floor_y) - 2.0
			var query := PhysicsRayQueryParameters3D.create(Vector3(x+offset_xz,ray_top,z+offset_xz),Vector3(x+offset_xz,ray_bottom,z+offset_xz),1,excluded)
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
				continue
			var point: Vector3 = hit.position
			if closed_access != null and closed_access.blocks_destination(game.to_local(point)):
				continue
			# Click routes stay on dry loaded ground. Manual swimming is retained.
			if absf(game.to_local(point).x) < 100.0 and absf(game.to_local(point).z) < 100.0 and point.y < -2.7:
				continue
			if cell != first and not game.prop_placement.available(game.to_local(point), 0.35):
				continue
			var id: int = graph.get_available_point_id()
			graph.add_point(id, point + Vector3.UP * 0.08)
			cells[cell] = id
	if not cells.has(first):
		return result
	for cell in cells:
		for offset in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			var next: Vector2i = cell + offset
			if not cells.has(next):
				continue
			var a: Vector3 = graph.get_point_position(cells[cell])
			var b: Vector3 = graph.get_point_position(cells[next])
			if absf(a.y - b.y) > game.hero.max_auto_step_height:
				continue
			if offset.x != 0 and offset.y != 0:
				var side_a: Vector2i = cell + Vector2i(offset.x, 0)
				var side_b: Vector2i = cell + Vector2i(0, offset.y)
				if not cells.has(side_a) or not cells.has(side_b):
					continue
				if absf(graph.get_point_position(cells[side_a]).y - a.y) > game.hero.max_auto_step_height or absf(graph.get_point_position(cells[side_b]).y - a.y) > game.hero.max_auto_step_height:
					continue
			# Capsule-width corridor checks keep routes away from dungeon walls.
			var blocked: bool = false
			var side: Vector3 = Vector3(b.z - a.z, 0, a.x - b.x).normalized() * 0.4
			for shift in [Vector3.ZERO, side, -side]:
				var height := Vector3.UP * (maxf(a.y, b.y) + 0.65)
				var ray := PhysicsRayQueryParameters3D.create(Vector3(a.x, 0, a.z) + height + shift, Vector3(b.x, 0, b.z) + height + shift, 1, excluded)
				if not space.intersect_ray(ray).is_empty():
					blocked = true
					break
			if not blocked:
				graph.connect_points(cells[cell], cells[next])
	var candidates: Array[Vector2i] = []
	if reach <= 0.0:
		if cells.has(last):
			candidates.append(last)
	else:
		for cell in cells:
			var point: Vector3 = graph.get_point_position(cells[cell])
			if point.distance_to(target) < reach - 0.25:
				candidates.append(cell)
	var best: float = INF
	for cell in candidates:
		var path: PackedVector3Array = graph.get_point_path(cells[first], cells[cell])
		if path.is_empty():
			continue
		var length: float = 0.0
		for i in range(1, path.size()):
			length += path[i - 1].distance_to(path[i])
		if length < best:
			best = length
			result = path
	if result.size() > 1:
		result.remove_at(0)
	if reach <= 0.0 and not result.is_empty():
		# Preserve the real raycast point instead of rounding the final click.
		result.append(target + Vector3.UP * 0.08)
	return result
