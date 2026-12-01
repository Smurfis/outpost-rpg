extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"

var slot:=""
var clock:=0.0
var phase:=0
var cell_a:=Vector3i.ZERO
var cell_b:=Vector3i.ZERO
var counts:Dictionary={}
var xp:=0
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
			print("VOXEL CREATOR NATIVE TEST PASS")
			get_tree().quit(0)
