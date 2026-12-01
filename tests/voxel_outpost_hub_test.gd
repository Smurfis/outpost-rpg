extends SceneTree
const HUB = preload("res://scripts/world/voxel_outpost_hub_profile.gd")
const VIEW = preload("res://scripts/world/voxel_monster_view.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

class Buffer extends RefCounted:
	var size:=Vector3i(16,16,16)
	var cells:Dictionary={}
	func get_size()->Vector3i:
		return size
	func fill(id:int,_channel:int)->void:
		cells.clear()
		if id!=0:
			fill_area(id,Vector3i.ZERO,size,0)
	func fill_area(id:int,lo:Vector3i,hi:Vector3i,_channel:int)->void:
		for z in range(lo.z,hi.z):
			for x in range(lo.x,hi.x):
				for y in range(lo.y,hi.y):
					set_voxel(id,x,y,z,0)
	func set_voxel(id:int,x:int,y:int,z:int,_channel:int)->void:
		cells[Vector3i(x,y,z)]=id

func _initialize() -> void:
	var ok:=true
	var profile:=HUB.new()
	ok=ok and HUB.protected_cell(Vector3i(0,-1,0)) and HUB.protected_cell(Vector3i(13,8,10))
	ok=ok and not HUB.protected_cell(Vector3i(14,0,0)) and not HUB.protected_cell(Vector3i(0,-6,0))
	ok=ok and HUB.hub_voxel(Vector3i(13,0,0))==CATALOG.AIR and HUB.hub_voxel(Vector3i(13,0,5))!=CATALOG.AIR
	ok=ok and HUB.hub_voxel(HUB.PORTAL_CENTER+Vector3i(2,2,0))!=CATALOG.AIR
	ok=ok and HUB.hub_voxel(HUB.PORTAL_CENTER+Vector3i(0,2,0))==CATALOG.AIR
	ok=ok and profile.column(0,0).x==0 and profile.column(-11,-3).x==0
	for origin: Vector3i in [Vector3i(-16,-16,-16),Vector3i(0,-16,0),Vector3i(-16,0,0),Vector3i(0,0,-16)]:
		var buf:=Buffer.new()
		profile.fill_block(buf,origin)
		for p: Vector3i in buf.cells:
			if HUB.protected_cell(origin+p):
				ok=ok and int(buf.cells[p])==HUB.hub_voxel(origin+p)
	# Frustum half-space fixture with known inside point; accepts padded
	# edge intersections and rejects fully outside spheres.
	var planes:Array[Plane]=[Plane(Vector3.RIGHT,5.0),Plane(Vector3.LEFT,5.0),Plane(Vector3.UP,5.0),Plane(Vector3.DOWN,5.0)]
	ok=ok and VIEW.intersects(planes,Vector3.ZERO,Vector3.ZERO,1.0)
	ok=ok and VIEW.intersects(planes,Vector3.ZERO,Vector3(5.5,0,0),1.0)
	ok=ok and not VIEW.intersects(planes,Vector3.ZERO,Vector3(7,0,0),1.0)
	if not ok:
		push_error("VOXEL OUTPOST HUB TEST FAILED")
		quit(1)
		return
	print("VOXEL OUTPOST HUB TEST PASS")
	quit(0)
