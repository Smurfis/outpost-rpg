extends SceneTree
const WORLD=preload("res://scripts/world/expansion_voxel_world.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	for profile: String in [DATA.OUTPOST_PROFILE,DATA.UNDERGROUND_PROFILE]:
		var world:=WORLD.new(64012,profile)
		for cell: Vector2i in [Vector2i(-9,32),Vector2i(45,45),Vector2i(0,8)]:
			var expected: Dictionary={}
			for z in 16:
				for x in 16: expected[(int(world.terrain.column(cell.x*16+x,cell.y*16+z).height)-1)>>4]=true
			var levels:=PackedInt32Array(expected.keys())
			levels.sort()
			for sy in [-4,0,2,10]:
				var snapshot:=WORLD.prepare_snapshot(world.terrain,cell.x,sy,cell.y)
				check(snapshot.surface_levels==levels,"Exact natural surface levels parity")
				world.publish_snapshot(cell.x,sy,cell.y,snapshot)
				var key:=STORE.section_key(cell.x,sy,cell.y)
				check(world.voxels.generated[key].surface_levels==levels,"Publication metadata missing")
				world.voxels.remove_generated_xyz(cell.x,sy,cell.y)
				check(not world.voxels.generated.has(key),"Metadata outlived section")
	print("RENDERER SURFACE LEVELS RESULT: %d failures" % failures)
	quit(1 if failures else 0)
