extends SceneTree
const MAP = preload("res://scripts/world/voxel_diorama_map.gd")
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

func _initialize() -> void:
	# A right-angle descending passage plus overlapping floors.
	var entry:=Vector3i(0,2,0)
	var first:=Vector3i(1,1,0)
	var turn:=Vector3i(1,0,1)
	var lower:=Vector3i(1,-1,2)
	var deep:=Vector3i(1,-20,2)
	var undiscovered:=Vector3i(2,-1,2)
	var stone:=CATALOG.STONE+EXPLORE.UNDERGROUND
	var ramp:=CATALOG.model_id(CATALOG.STONE,"ramp",3)+EXPLORE.UNDERGROUND
	var known: Dictionary={entry:CATALOG.GRASS,first:ramp,turn:stone,lower:stone,deep:stone}
	var delta: Dictionary={entry:0}
	var merged:=MAP.snapshot(known,delta)
	var ok:=known.has(entry) and not merged.has(entry) and merged.size()==4
	var region:=MAP.local_tiles(known,Vector2.ZERO)
	ok=ok and region.size()==5 and MAP.levels(region)==[2,1,0,-1,-20]
	var slice:=MAP.visible_tiles(region,0,false)
	ok=ok and slice.has(turn) and slice.has(lower) and not slice.has(first) and not slice.has(deep)
	ok=ok and not slice.has(undiscovered) and MAP.visible_tiles(region,0,true).size()==5
	var lower_view:=MAP.visible_tiles(region,-20,false)
	ok=ok and lower_view.size()==1 and lower_view.has(deep)
	var slope:=MAP.surface_corners(first,ramp)
	ok=ok and slope.size()==4 and not is_equal_approx(slope[0].y,slope[1].y)
	var a:=MAP.project(Vector3(lower),Vector3.ZERO,0,10)
	var b:=MAP.project(Vector3(deep),Vector3.ZERO,0,10)
	ok=ok and is_equal_approx(a.x,b.x) and b.y>a.y
	ok=ok and MAP.project(Vector3(first),Vector3.ZERO,0,10)!=MAP.project(Vector3(turn),Vector3.ZERO,0,10)
	# The selected tunnel is NEVER clipped by the terrain plane.
	var remote:=Vector3i(2,-1,2)
	var separate:=Vector3i(1,-5,2)
	var xray_known:=known.duplicate()
	xray_known[remote]=stone
	xray_known[separate]=stone
	var component:=MAP.tunnel_component(xray_known,first)
	ok=ok and component.size()==4 and component.has(first) and component.has(turn) and component.has(lower) and component.has(remote)
	ok=ok and not component.has(entry) and not component.has(deep) and not component.has(separate)
	ok=ok and MAP.nearby_tunnel(xray_known,entry)==first
	var clipped:=MAP.xray_tiles({entry:CATALOG.GRASS,separate:stone},component,-30,false)
	ok=ok and clipped.size()==5 and not clipped.has(entry) and clipped.has(first) and clipped.has(remote) and clipped.has(separate)
	ok=ok and not clipped.has(deep)
	ok=ok and MAP.xray_tiles({entry:CATALOG.GRASS},component,2,false).has(entry)
	# Only the player's current underground floor selects a cave.
	ok=ok and MAP.current_tunnel(xray_known,first,true)==first
	ok=ok and MAP.current_tunnel(xray_known,first,false)==null
	ok=ok and MAP.current_tunnel(xray_known,Vector3i(3,-1,2),true)==null
	ok=ok and MAP.current_tunnel(xray_known,Vector3i(1,-4,2),true)==separate
	if not ok:
		push_error("VOXEL DIORAMA MAP TEST FAILED")
		quit(1)
		return
	print("VOXEL DIORAMA MAP TEST PASS")
	quit(0)
