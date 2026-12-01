extends "res://scripts/world/voxel_cave_profile.gd"
const PLAN = preload("res://scripts/world/voxel_structure_plan.gd")
const TREE_SPACING := 12

func tree_descriptor(region: Vector2i) -> Dictionary:
	var grid := Vector3i(region.x, 0, region.y)
	if _hash(grid, 151) % 5 == 0:
		return {}
	var x := region.x * TREE_SPACING + 3 + _hash(grid,152) % 6
	var z := region.y * TREE_SPACING + 3 + _hash(grid,153) % 6
	if Vector2(x,z).length() < 18.0 or (x >= 18 and x <= 57 and absi(z - 8) <= 6):
		return {}
	var base := column(x,z)
	if base.y != CATALOG.GRASS or base.x < -12 or base.x > 32:
		return {}
	for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		if absi(column(x+offset.x,z+offset.y).x-base.x) > 1:
			return {}
	var height := 4 + _hash(grid,154) % 4
	var root := Vector3i(x,base.x,z)
	return {"owner":region, "root":root, "height":height,
		"minimum":root-Vector3i(3,0,3), "maximum":root+Vector3i(4,height+3,4)}

func tree_voxel(descriptor: Dictionary, p: Vector3i) -> int:
	var rel := p - Vector3i(descriptor.root)
	var height: int = descriptor.height
	if rel.x == 0 and rel.z == 0 and rel.y >= 0 and rel.y < height:
		return CATALOG.LOG
	if rel.y < height-3 or rel.y > height+1:
		return CATALOG.AIR
	var radius := 2 if rel.y < height else 1
	if rel.y == height-2:
		radius = 3
	if absi(rel.x) <= radius and absi(rel.z) <= radius and absi(rel.x)+absi(rel.z) <= radius*2-1:
		return CATALOG.LEAVES
	return CATALOG.AIR

func fill_block(buffer, origin: Vector3i) -> void:
	super.fill_block(buffer,origin)
	var size: Vector3i = buffer.get_size()
	# A wholly underground chunk cannot contain a tree.
	if origin.y + size.y <= -16:
		return
	for region in PLAN.regions(origin,size,TREE_SPACING,3):
		var desc := tree_descriptor(region)
		if desc.is_empty():
			continue
		var clipped := PLAN.clip(desc.minimum,desc.maximum,origin,size)
		if clipped.is_empty():
			continue
		var lo: Vector3i = clipped.lo
		var hi: Vector3i = clipped.hi
		for z in range(lo.z,hi.z):
			for x in range(lo.x,hi.x):
				var ground := column(x,z).x
				for y in range(maxi(lo.y,ground),hi.y):
					var p := Vector3i(x,y,z)
					var id := tree_voxel(desc,p)
					if id != CATALOG.AIR:
						var local := p-origin
						buffer.set_voxel(id,local.x,local.y,local.z,0)
