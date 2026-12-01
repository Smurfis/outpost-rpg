extends "res://scripts/debug/outpost_rpg_voxel_playtest.gd"
var slot:=""
var clock:=0.0

func _database_filename()->String:
	return "hub_fixture_"+slot+".sqlite"
func _journal_folder()->String:
	return "user://voxel_tools_lab/hub_fixture_"+slot
func _ready()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hub-test-slot="):
			slot=arg.get_slice("=",1)
	if not slot.is_valid_identifier():
		get_tree().quit(1)
		return
	hub_enabled=true
	super._ready()
func _spawn_surface_wildlife()->void:
	pass
func _physics_process(delta:float)->void:
	super._physics_process(delta)
	clock+=delta
	if failed or clock>90.0:
		push_error("VOXEL NATIVE HUB TEST FAILED: "+notice+" stations="+str(rpg_stations.keys())+" guide="+str(is_instance_valid(quartermaster))+" portals="+str(hub_portals.keys()))
		get_tree().quit(1)
		return
	if not active or saving or not rpg_stations.has("workbench") or not rpg_stations.has("forge") or not rpg_stations.has("loom") or not is_instance_valid(quartermaster) or hub_portals.size()!=PORTAL_REGISTRY.DESTINATIONS.size():
		return
	var wall:=Vector3i(13,0,5)
	var gate:=Vector3i(13,0,0)
	var portal:=HUB_PROFILE.PORTAL_CENTER+Vector3i(1,1,0)
	if not _editable(wall) or not _editable(gate) or not _editable(portal) or not terrain.is_area_meshed(AABB(Vector3(wall),Vector3.ONE)):
		return
	var old:int=tool.get_voxel(wall)
	var seq:int=ledger.state.seq
	if old!=HUB_PROFILE.hub_voxel(wall) or tool.get_voxel(gate)!=AIR or tool.get_voxel(portal)!=HUB_PROFILE.hub_voxel(portal) or not _camp_occupies(portal) or not _camp_occupies(gate):
		push_error("VOXEL NATIVE HUB TEST FAILED: layout")
		get_tree().quit(1)
		return
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(wall)+Vector3(0.5,4.5,0.5),Vector3(wall)+Vector3(0.5,-0.1,0.5),1,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.position.y<1.9:
		return
	if _edit(wall,old,AIR) or _placement_error(gate,STONE).is_empty() or ledger.state.seq!=seq or tool.get_voxel(wall)!=old or _camp_occupies(Vector3i(15,0,0)):
		push_error("VOXEL NATIVE HUB TEST FAILED: protection")
		get_tree().quit(1)
		return
	# All five physical gates have their bounded decorative art; the
	# RPG-only world must never enable City transport.
	for id in hub_portals:
		var node:Node3D=hub_portals[id]
		if node.get_child_count()!=2:
			push_error("VOXEL NATIVE HUB TEST FAILED: portal art")
			get_tree().quit(1)
			return
	print("VOXEL NATIVE HUB TEST PASS")
	get_tree().quit(0)
