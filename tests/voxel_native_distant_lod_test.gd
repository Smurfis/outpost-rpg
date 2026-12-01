extends SceneTree
const LOD = preload("res://scripts/world/voxel_native_distant_lod.gd")
const PROFILE = preload("res://scripts/world/voxel_settlement_profile.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

class FakeTerrain extends Node3D:
	signal mesh_block_entered(position: Vector3i)
	signal mesh_block_exited(position: Vector3i)
	var mesh_block_size := 32

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok:=true
	var profile:=PROFILE.new()
	var a:=LOD.mesh_arrays(profile,Vector2i(-1,0))
	var b:=LOD.mesh_arrays(profile,Vector2i.ZERO)
	var av: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var bv: PackedVector3Array=b[Mesh.ARRAY_VERTEX]
	ok=ok and av.size()==25 and a[Mesh.ARRAY_INDEX].size()==96
	for z in range(5):
		ok=ok and av[z*5+4]-Vector3(16,0,0)==bv[z*5]
	ok=ok and LOD.tile_at(-0.1,-16.1)==Vector2i(-1,-2)
	var native:=FakeTerrain.new()
	root.add_child(native)
	var lod:=LOD.new()
	root.add_child(lod)
	var footprints: Array[Rect2i]=[Rect2i(96,0,16,16)]
	ok=ok and lod.configure(profile,native,footprints)
	# Two Y blocks share all four X/Z tiles; unloading one cannot
	# release a column still occupied by the other.
	var tile:=Vector2i(6,2)
	var block:=Vector3i(3,-1,1)
	var request:=LOD.requested_rect(Vector3.ZERO,40,32)
	ok=ok and not lod._blocked(tile,request,{})
	lod._build(tile)
	native.mesh_block_entered.emit(block)
	ok=ok and not lod.nodes.has(tile) and lod.resident.size()==4
	native.mesh_block_entered.emit(block+Vector3i.UP)
	native.mesh_block_exited.emit(block)
	ok=ok and lod._blocked(tile,request,{})
	native.mesh_block_exited.emit(block+Vector3i.UP)
	ok=ok and not lod.resident.has(tile)
	ok=ok and lod._blocked(Vector2i(6,0),request,{})
	ok=ok and lod._blocked(tile,request,{tile:true})
	ok=ok and lod._blocked(Vector2i(3,0),request,{})
	lod.tick(0.2,Vector3.ZERO,Vector3.ZERO,40,true,{})
	ok=ok and lod.nodes.size()==1
	for key: Vector2i in lod.nodes:
		ok=ok and not lod._blocked(key,request,{})
		ok=ok and lod.nodes[key].get_child_count()==0
	lod.tick(0.2,Vector3.ZERO,Vector3(100,0,0),40,true,{})
	ok=ok and lod.nodes.is_empty()
	lod.tick(0.2,Vector3.ZERO,Vector3.ZERO,40,true,{})
	lod.tick(0.2,Vector3.ZERO,Vector3.ZERO,40,false,{})
	ok=ok and lod.nodes.is_empty()
	var folder:="user://voxel_tools_lab/tests/lod_%d_%d" % [Time.get_ticks_usec(),OS.get_process_id()]
	var ledger:=LEDGER.new()
	ok=ok and ledger.open(folder,true)
	var edited:=Vector3i(-1,-5,32)
	ok=ok and ledger.begin(edited,0,CATALOG.STONE) and ledger.finish()
	var reopened:=LEDGER.new()
	ok=ok and reopened.open(folder,false) and reopened.edited_lod_columns.has(Vector2i(-1,2))
	var dir:=DirAccess.open(folder)
	if dir!=null:
		for name in dir.get_files():
			dir.remove(name)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	if not ok:
		push_error("VOXEL NATIVE DISTANT LOD TEST FAILED")
		quit(1)
		return
	print("VOXEL NATIVE DISTANT LOD TEST PASS")
	quit(0)
