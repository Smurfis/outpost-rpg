extends RefCounted
## Privileged local inspection only. Walking and flight share the original
## physical player; noclip alone disables collision and never saves its position.
var game:Node
var mode:="walk"
var anchor:Vector3
var original_layer:=0
var original_mask:=0
var returning:=false
var return_clock:=0.0

func setup(world:Node)->void:
	game=world

func active()->bool:
	return mode!="walk"

func authorized()->bool:
	return is_instance_valid(game) and is_instance_valid(game.creator_editor) and game.creator_editor.enabled

func status()->String:
	return ("RETURNING TO GROUND" if returning else mode.to_upper())+"  |  %.1fx"%float(game.creator_speed)

func command(action:String,argument:String="")->String:
	if not authorized() or not game._admin_command_ready():
		return "GM travel disabled or world busy"
	if returning and action!="cancel":
		return "Return in progress; .admin cancel to stop"
	match action:
		"speed":
			var factor:float=game.creator_editor.RULES.speed(argument)
			if factor<0.0:
				return "Speed must be between 1 and 10"
			game.creator_speed=factor
			return "Movement speed: %.1fx"%factor
		"fly","noclip":
			if argument not in ["","on","off"]:
				return "Usage: ."+action+" on|off"
			var desired:bool=argument=="on" or (argument=="" and (mode=="walk" if action=="fly" else mode!="noclip"))
			if not desired:
				if action=="noclip":
					if mode!="noclip":
						return "Noclip already off"
					if not _clearance(game.player.global_position):
						return "Move out of solid terrain before disabling noclip"
					_restore_collision()
					mode="fly"
					return "Noclip off; flight retained"
				return _land()
			return _enable(action)
		"land":
			return _land()
		"return":
			if not active():
				return "Already walking"
			returning=true
			return_clock=0.0
			game.player.velocity=Vector3.ZERO
			game.viewer.global_position=anchor
			return "Streaming your grounded return point"
		"cancel":
			if not returning:
				return "No return in progress"
			_cancel_return()
			return "Return cancelled; travel retained"
	return "Movement: .fly on|off, .noclip on|off, .speed 1-10, .admin land|return|cancel"

func _enable(target:String)->String:
	if mode==target:
		return target.capitalize()+" already on"
	var at:Vector3=game.player.global_position
	if mode=="walk":
		if not game.craft_job.is_empty() or not game.ledger.pending.is_empty():
			return "Finish crafting or saving before travel"
		if not _clearance(at) or not game._safe_player_position(at):
			return "Stand on loaded, clear ground before enabling travel"
		# Commit the safe position before any ghost movement. A crash,
		# close or ordinary save during travel can only resume here.
		anchor=at
		game.last_safe_position=at
		game._commit_player_position()
		if game.failed:
			return "Could not save grounded return point"
		original_layer=game.player.collision_layer
		original_mask=game.player.collision_mask
		game.clear_touch_input()
		game.skill_requested=-1
		game.quick_requested=""
		game.forage_requested=false
		game.grave_requested=false
		game.talk_requested=false
		game.whirlwind_ticks=0
		game.actor.whirlwind_remaining=0.0
		game.actor.blocking=false
		game.actor.knockback_velocity=Vector3.ZERO
		game.combat_target=null
	elif target=="fly" and not _clearance(at):
		return "Move out of solid terrain before restoring collision"
	game.player.velocity=Vector3.ZERO
	if target=="noclip":
		game.player.collision_layer=0
		game.player.collision_mask=0
	else:
		_restore_collision()
	mode=target
	return target.capitalize()+" on | WASD, Space up, Ctrl down"

func _restore_collision()->void:
	game.player.collision_layer=original_layer
	game.player.collision_mask=original_mask

func _within_bounds(at:Vector3)->bool:
	return at.is_finite() and absf(at.x)<1048500.0 and absf(at.z)<1048500.0 and at.y>=-52.0 and at.y<=60.0

func _loaded_path(start:Vector3,finish:Vector3)->bool:
	if not _within_bounds(start) or not _within_bounds(finish) or not game._probe_motion_admitted(start) or not game._probe_motion_admitted(finish):
		return false
	var lo:=start.min(finish)-Vector3(0.4,0.8,0.4)
	var hi:=start.max(finish)+Vector3(0.4,0.8,0.4)
	var box:=AABB(lo,hi-lo)
	return game.tool.is_area_editable(box) and game.terrain.is_area_meshed(box)

func _clearance(at:Vector3)->bool:
	if not _loaded_path(at,at):
		return false
	# Refuse any potential voxel-body intersection, even if a collider
	# rebuild is still pending. Slabs/ramps conservatively count as solid.
	var lo:=Vector3i((at-Vector3(0.32,0.735,0.32)).floor())
	var hi:=Vector3i((at+Vector3(0.32,0.735,0.32)).floor())
	for y in range(lo.y,hi.y+1):
		for z in range(lo.z,hi.z+1):
			for x in range(lo.x,hi.x+1):
				var sample:Dictionary=game.terrain_query.sample_cell(Vector3i(x,y,z))
				if sample.status!="loaded" or sample.solid:
					return false
	var capsule:=CapsuleShape3D.new()
	capsule.radius=0.30
	capsule.height=1.44
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=capsule
	query.transform=Transform3D(Basis.IDENTITY,at)
	query.collision_mask=1|game.PROP_LAYER|2
	query.exclude=[game.player.get_rid()]
	return game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _finish_land(at:Vector3)->bool:
	if not _clearance(at) or not game._safe_player_position(at):
		return false
	game.player.global_position=at
	_restore_collision()
	game.player.velocity=Vector3.ZERO
	game.actor.knockback_velocity=Vector3.ZERO
	game.viewer.position=Vector3.ZERO
	mode="walk"
	returning=false
	game.last_safe_position=at
	game._commit_player_position()
	return not game.failed

func _land()->String:
	if not active():
		return "Already walking"
	var at:Vector3=game.player.global_position
	if not _clearance(at):
		return "Move clear of terrain or use .admin return"
	if _finish_land(at):
		return "Landed; normal collision restored"
	# Only descend through already-loaded empty space to a real floor.
	var ray:=PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*12.0,1,[game.player.get_rid()])
	var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.normal.y>=0.65:
		var target:Vector3=hit.position+Vector3.UP*0.8
		if _loaded_path(at,target) and _finish_land(target):
			return "Landed; normal collision restored"
	return "No safe floor within 12 blocks; descend or .admin return"

func _cancel_return()->void:
	returning=false
	game.viewer.position=Vector3.ZERO
	game.player.velocity=Vector3.ZERO

## Used by the controller and by the real native physics fixture.
func move(motion:Vector3)->bool:
	if not authorized() or not active() or returning or not game._admin_command_ready():
		return false
	if not motion.is_finite() or motion.length()>2.5:
		return false
	var start:Vector3=game.player.global_position
	if not _loaded_path(start,start+motion):
		return false
	if mode=="noclip":
		game.player.global_position=start+motion
	else:
		game.player.move_and_collide(motion)
	game.player.velocity=Vector3.ZERO
	return true

func tick(delta:float)->void:
	if not active() or not game._admin_command_ready():
		return
	game.player.velocity=Vector3.ZERO
	if returning:
		game.viewer.global_position=anchor
		return_clock+=delta
		if _finish_land(anchor):
			game.notice="Returned to grounded start"
		elif return_clock>25.0:
			_cancel_return()
			game.notice="Return point unavailable; travel retained"
		return
	if not authorized() or game._touch_modal() or game.creator_editor.is_open() or not game.get_window().has_focus():
		return
	var keys:=Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	var right:Vector3=game.camera.global_basis.x
	var forward:Vector3=game.camera.global_basis.z
	right.y=0.0
	forward.y=0.0
	var vertical:=float(Input.is_physical_key_pressed(KEY_SPACE))-float(Input.is_physical_key_pressed(KEY_CTRL))
	if game.touch_enabled and is_instance_valid(game.hud.touch_controls):
		var controls=game.hud.touch_controls
		keys=(keys+controls.movement).limit_length()
		vertical=clampf(vertical+controls.travel_vertical(),-1.0,1.0)
	var direction:Vector3=(right.normalized()*keys.x+forward.normalized()*keys.y+Vector3.UP*vertical).limit_length()
	if direction.length_squared()>0.0001:
		move(direction*4.5*clampf(float(game.creator_speed),1.0,10.0)*minf(delta,0.05))
