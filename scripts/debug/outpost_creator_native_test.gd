extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"

var slot:=""
var clock:=0.0
var phase:=0
var cell_a:=Vector3i.ZERO
var cell_b:=Vector3i.ZERO
var counts:Dictionary={}
var xp:=0
var travel_anchor:=Vector3.ZERO
var travel_layer:=0
var travel_mask:=0
var travel_health:=0.0
var travel_seq:=0
var pillar:=Vector3i.ZERO
var bridge_cell:=Vector3i.ZERO
var bridge_direction:=Vector3.ZERO
var build_count:=0
func _database_filename()->String:
	return "creator_fixture_"+slot+".sqlite"
func _journal_folder()->String:
	return "user://voxel_tools_lab/creator_fixture_"+slot
func _ready()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--creator-test-slot="):
			slot=arg.get_slice("=",1)
	if not slot.is_valid_identifier():
		get_tree().quit(1)
		return
	hub_enabled=true
	super._ready()

func _spawn_surface_wildlife()->void:
	pass

func _error(message:String)->void:
	push_error("VOXEL CREATOR NATIVE TEST FAILED: "+message+" / "+notice)
	get_tree().quit(1)

func _physics_process(delta:float)->void:
	super._physics_process(delta)
	clock+=delta
	if failed or clock>100.0:
		_error("timeout or runtime failure")
		return
	if not active or saving or recovering_edit:
		return
	match phase:
		0:
			if not creator_editor.enabled:
				_error("GM authorization")
				return
			if not creator_editor.execute(".speed 10").contains("10.0x") or creator_speed!=10.0 or not creator_editor.execute(".speed 11").contains("between") or creator_speed!=10.0 or not creator_editor.execute(".speed 1").contains("1.0x"):
				_error("speed limit or reset")
				return
			# From spawn, attempt a nearby protected cell without mutation.
			var protected:=Vector3i(0,0,0)
			if not _editable(protected):
				return
			var old:int=tool.get_voxel(protected)
			var seq:int=ledger.state.seq
			var denied:=creator_batch([{"cell":protected,"before":old,"after":STONE if old==AIR else AIR}])
			if denied.begins_with("Saving ") or ledger.state.seq!=seq or tool.get_voxel(protected)!=old:
				_error("hub protection")
				return
			# Candidate floor cells outside the courtyard. Use a real ray and
			# native capsule admission, not an arbitrary unchecked teleport.
			for z in range(-7,8):
				var ray:=PhysicsRayQueryParameters3D.create(Vector3(16.5,12,z+0.5),Vector3(16.5,-12,z+0.5),1,[player.get_rid()])
				var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
				if hit.is_empty():
					continue
				var at:Vector3=hit.position+Vector3.UP*0.8
				if not _safe_player_position(at):
					continue
				var old_pos:Vector3=player.global_position
				player.global_position=at
				player.velocity=Vector3.ZERO
				var feet:=Vector3i((at-Vector3.UP*0.75).floor())
				for dz in [-3,3,-2,2]:
					var a:=feet+Vector3i(0,1,dz)
					var b:=a+Vector3i.RIGHT
					if not _editable(a) or not _editable(b) or tool.get_voxel(a)!=AIR or tool.get_voxel(b)!=AIR:
						continue
					creator_editor.captured=a
					creator_editor.execute(".edit pos1")
					creator_editor.captured=b
					creator_editor.execute(".edit pos2")
					if creator_editor.first!=a or creator_editor.second!=b or not creator_editor.region_marker.visible:
						_error("selection")
						return
					counts=ledger.state.counts.duplicate()
					xp=ledger.rpg_xp
					var reply:String=creator_editor.execute(".edit fill 100%stone")
					if not reply.begins_with("Saving "):
						continue
					cell_a=a
					cell_b=b
					phase=1
					return
				player.global_position=old_pos
			return
		1:
			if tool.get_voxel(cell_a)!=STONE or tool.get_voxel(cell_b)!=STONE or ledger.state.counts!=counts or ledger.rpg_xp!=xp or ledger.pending.size()!=0:
				_error("committed fill/inventory")
				return
			if not creator_editor.execute(".edit undo").begins_with("Saving "):
				_error("undo rejected")
				return
			phase=2
		2:
			if tool.get_voxel(cell_a)!=AIR or tool.get_voxel(cell_b)!=AIR or ledger.state.counts!=counts or ledger.rpg_xp!=xp:
				_error("committed undo/inventory")
				return
			var reopened:=LEDGER.new()
			if not reopened.open(_journal_folder(),false) or not reopened.has_terrain_edits or reopened.state.counts!=counts:
				_error("journal reload")
				return
			# The normal fixture has already edited and undone two real cells.
			# Start travel on the physically admitted ground near those cells.
			if not _safe_player_position(player.global_position):
				return
			creator_editor.enabled=false
			if not creator_editor.execute(".fly on").contains("disabled") or not admin_travel.command("noclip","on").contains("disabled") or admin_travelling():
				_error("unauthorized travel")
				return
			creator_editor.enabled=true
			if not is_instance_valid(hud.expanded_map.admin_toggle) or hud.expanded_map.admin_panel.visible:
				_error("hidden map GM panel")
				return
			travel_anchor=player.global_position
			travel_layer=player.collision_layer
			travel_mask=player.collision_mask
			travel_health=actor.health
			if touch_enabled:
				hud._open_mobile_admin()
			else:
				hud.toggle_diorama()
			if not hud.expanded_map.visible:
				_error("map open")
				return
			if not hud.expanded_map.admin_panel.visible:
				hud.expanded_map._toggle_admin_panel()
			if not hud.expanded_map.admin_panel.visible or not creator_editor.map_admin_action("fly","on").begins_with("Fly on"):
				_error("map flight toggle")
				return
			hud.expanded_map.close_map()
			if not admin_travelling() or admin_travel.mode!="fly" or native_combat_ready() or player.collision_mask!=travel_mask:
				_error("flight collision and combat")
				return
			travel_seq=ledger.state.seq
			phase=3
		3:
			if touch_enabled:
				hud.render_native()
				var controls=hud.touch_controls
				if not controls.travel_mode or not controls.buttons.has("ascend"):
					_error("mobile flight controls")
					return
				controls.held_buttons[17]="ascend"
				if controls.travel_vertical()!=1.0:
					_error("mobile ascend")
					return
				controls.reset()
			if not admin_travel.move(Vector3.UP*0.6):
				return
			if player.global_position.y<travel_anchor.y+0.45:
				_error("fly ascent")
				return
			# Flying downward must stop at the original physical floor.
			if not admin_travel.move(Vector3.DOWN*1.7):
				_error("fly loaded path")
				return
			if player.global_position.y<travel_anchor.y-0.2:
				_error("flight crossed floor")
				return
			if not creator_editor.execute(".noclip on").begins_with("Noclip on") or player.collision_mask!=0 or player.collision_layer!=0:
				_error("noclip enable")
				return
			if not admin_travel.move(Vector3.DOWN*1.2) or player.global_position.y>travel_anchor.y-0.9:
				_error("noclip did not cross floor")
				return
			if not creator_editor.execute(".noclip off").contains("solid terrain") or admin_travel.mode!="noclip":
				_error("unsafe collision restore")
				return
			actor.take_hit(99.0)
			_commit_player_position()
			if actor.health!=travel_health or ledger.state.seq!=travel_seq or not ledger.rpg_position is Vector3 or Vector3(ledger.rpg_position).distance_to(travel_anchor)>0.16:
				_error("combat or airborne checkpoint")
				return
			if not creator_editor.execute(".admin return").begins_with("Streaming"):
				_error("ground return")
				return
			phase=4
		4:
			if admin_travel.returning:
				return
			if admin_travelling() or player.collision_mask!=travel_mask or player.collision_layer!=travel_layer or player.global_position.distance_to(travel_anchor)>0.2 or not native_combat_ready():
				_error("safe ground return/collision")
				return
			if touch_enabled:
				hud.render_native()
				if not is_instance_valid(hud.native_admin_button) or not hud.native_admin_button.visible:
					_error("mobile GM shortcut")
					return
			print("VOXEL ADMIN TRAVEL TEST PASS")
			phase=5
		5:
			if not player.is_on_floor():
				return
			var standing:=_standing_support()
			if standing.is_empty():
				_error("construction requires cube floor")
				return
			select_build_material(STONE)
			pillar=standing.feet
			build_count=ledger.count(STONE)
			if not _hop_error(pillar,STONE).is_empty():
				_error("pillar admission")
				return
			# Native jump path must move the capsule before placing any block.
			_request_build_jump()
			if hop_state!="rise" or tool.get_voxel(pillar)!=AIR or ledger.count(STONE)!=build_count:
				_error("jump wrote before rising")
				return
			phase=6
		6:
			if not hop_state.is_empty() or not player.is_on_floor():
				return
			if tool.get_voxel(pillar)!=STONE or ledger.count(STONE)!=build_count-1 or player.global_position.y<float(pillar.y)+1.6:
				_error("pillar material or physical elevation")
				return
			var standing:=_standing_support()
			if standing.is_empty() or standing.support!=pillar:
				return
			for direction in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
				var next:=BUILD_TARGET.forward_cell(pillar,direction)
				if not _editable(next.cell) or tool.get_voxel(next.cell)!=AIR or not _placement_error(next.cell,STONE).is_empty():
					continue
				var old:Vector3=player.global_position
				# Move a small physical distance toward the selected edge.
				player.move_and_collide(direction*0.22)
				if _try_extend_bridge(direction):
					bridge_cell=next.cell
					bridge_direction=direction
					phase=7
					return
				player.global_position=old
			_error("no valid bridge target after pillar")
		7:
			if bridge_target_cell!=null:
				return
			if tool.get_voxel(bridge_cell)!=STONE or bridge_cell.y!=pillar.y or ledger.count(STONE)!=build_count-2 or not _bridge_collision_ready(bridge_cell):
				_error("horizontal bridge placement")
				return
			# Walk onto the physical new block rather than teleport across it.
			var toward:=Vector3(bridge_cell)+Vector3(0.5,1.75,0.5)-player.global_position
			toward.y=0.0
			if toward.length()>0.08:
				player.move_and_collide(toward.limit_length(0.12))
				return
			if absf(player.global_position.y-(float(pillar.y)+1.75))>0.15:
				_error("bridge changed elevation")
				return
			_set_build_mode(false)
			if build_mode or _try_extend_bridge(bridge_direction):
				_error("destruction mode did not disable construction")
				return
			print("VOXEL SMART BUILD TEST PASS")
			print("VOXEL CREATOR NATIVE TEST PASS")
			get_tree().quit(0)
