extends SceneTree
const SURFACE = preload("res://scripts/world/voxel_water_surface.gd")
const FLOW = preload("res://scripts/world/voxel_water_flow.gd")
var blocked: Dictionary={}
var unavailable: Dictionary={}

func _space(cell: Vector3i) -> int:
	if unavailable.has(cell):
		return -1
	return 0 if blocked.has(cell) else 1

func _vertices(surface: MeshInstance3D) -> int:
	if surface.mesh==null:
		return 0
	return surface.mesh.surface_get_array_len(0)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var surface:=SURFACE.new()
	root.add_child(surface)
	var cell:=Vector3i(0,-10,0)
	var levels: Dictionary={cell:FLOW.CAPACITY}
	var neighbor:=cell+Vector3i.RIGHT
	blocked[neighbor]=true
	surface.refresh(levels,_space)
	var ok:=_vertices(surface)==24 and surface.builds==1
	surface.refresh(levels,_space)
	ok=ok and surface.builds==1
	blocked.erase(neighbor)
	surface.refresh(levels,_space)
	ok=ok and _vertices(surface)==30 and surface.builds==2
	unavailable[neighbor]=true
	surface.refresh(levels,_space)
	ok=ok and _vertices(surface)==24 and surface.builds==3
	unavailable[cell]=true
	surface.refresh(levels,_space)
	ok=ok and surface.mesh==null and surface.visible_levels.is_empty()
	unavailable.clear()
	surface.refresh(levels,_space)
	ok=ok and _vertices(surface)==30 and surface.builds==4
	surface.set_cutaway(true,true,-8.0,Vector2(1,2),Vector3.DOWN,8.0)
	ok=ok and bool(surface.water_material.get_shader_parameter("cutaway_enabled")) and surface.water_material.get_shader_parameter("cutaway_y")==-8.0
	surface.set_cutaway(false,false,64.0,Vector2.ZERO,Vector3.DOWN,8.0)
	ok=ok and not bool(surface.water_material.get_shader_parameter("cutaway_enabled"))
	surface.refresh({},_space)
	ok=ok and surface.mesh==null
	if not ok:
		push_error("VOXEL WATER SURFACE TEST FAILED")
		quit(1)
		return
	print("VOXEL WATER SURFACE TEST PASS")
	quit(0)
