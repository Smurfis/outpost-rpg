extends "res://scripts/world/voxel_forest_profile.gd"
## Versioned mixed vegetation and surface POI profile. All descriptors are
## generated from world coordinates; no mutable inter-worker state.
const SITE_SPACING := 96
const SITE_RADIUS := 12

func site_descriptor(region: Vector2i) -> Dictionary:
	var grid := Vector3i(region.x,0,region.y)
	var center := region * SITE_SPACING + Vector2i(40 + _hash(grid,210)%16,40 + _hash(grid,211)%16)
	# Nearby showcase candidate, outside the camp and cave entrance.
	if region == Vector2i.ZERO:
		center = Vector2i(-30,24)
	var info := column(center.x,center.y)
	if info.x < -12 or info.x > 30:
		return {}
	var low := info.x
	var high := info.x
	for z in [-10,-5,0,5,10]:
		for x in [-10,-5,0,5,10]:
			var h := column(center.x+x,center.y+z).x
			low = mini(low,h)
			high = maxi(high,h)
	if high-low > 8:
		return {}
	var root := Vector3i(center.x,high,center.y)
	return {"owner":region,"root":root,"minimum":root-Vector3i(10,12,10),
		"maximum":root+Vector3i(11,12,11)}

func sites_for_block(origin: Vector3i,size: Vector3i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	# The showcase has a nonstandard owner coordinate. Include it exactly once.
	var regions := PLAN.regions(origin,size,SITE_SPACING,SITE_RADIUS)
	if not regions.has(Vector2i.ZERO):
		regions.append(Vector2i.ZERO)
	for region in regions:
		var site := site_descriptor(region)
		if not site.is_empty() and not PLAN.clip(site.minimum,site.maximum,origin,size).is_empty():
			result.append(site)
	return result

func _near_site(root: Vector3i) -> bool:
	return not sites_for_block(Vector3i(root.x-4,-64,root.z-4),Vector3i(9,128,9)).is_empty()

func _is_prop(region: Vector2i) -> bool:
	return _hash(Vector3i(region.x,0,region.y),219)%3 == 0

func tree_descriptor(region: Vector2i) -> Dictionary:
	var desc := super.tree_descriptor(region)
	if desc.is_empty() or _is_prop(region) or _near_site(desc.root):
		return {}
	return desc

func prop_descriptor(region: Vector2i) -> Dictionary:
	if not _is_prop(region):
		return {}
	var desc := super.tree_descriptor(region)
	if desc.is_empty() or _near_site(desc.root):
		return {}
	desc["pine"] = _hash(Vector3i(region.x,0,region.y),220)%2 == 0
	return desc

## A courtyard and watchtower, with a doorway and crenellated top.
## AIR is an intentional carve; -1 leaves pre-existing terrain untouched.
func structure_voxel(site: Dictionary,p:Vector3i) -> int:
	var rel := p-Vector3i(site.root)
	var ax := absi(rel.x)
	var az := absi(rel.z)
	if ax > 10 or az > 10 or rel.y < -12 or rel.y >= 12:
		return -1
	if rel.y < 0:
		return CATALOG.STONE if rel.y >= -10 else -1
	if ax <= 3 and az <= 3:
		if rel.y == 8:
			return CATALOG.AIR if rel.x == -2 and rel.z == 2 else CATALOG.WOOD
		if rel.y == 9:
			return CATALOG.STONE if maxi(ax,az)==3 else CATALOG.AIR
		if rel.y == 10:
			return CATALOG.STONE if maxi(ax,az)==3 and posmod(rel.x+rel.z,2)==0 else CATALOG.AIR
		if rel.y > 10:
			return CATALOG.AIR
		if maxi(ax,az)==3:
			if rel.z == -3 and ax <= 1 and rel.y <= 2:
				return CATALOG.AIR
			if rel.y in [3,4] and ((ax==3 and az==0) or (az==3 and ax==0)):
				return CATALOG.AIR
			return CATALOG.STONE
		# A compact voxel staircase climbs the inside perimeter. Each
		# tread rises by one block; a roof opening leads to the deck.
		var stair := [Vector2i(2,-1),Vector2i(2,0),Vector2i(2,1),Vector2i(2,2),Vector2i(1,2),Vector2i(0,2),Vector2i(-1,2),Vector2i(-2,2)]
		for i in range(stair.size()):
			if Vector2i(rel.x,rel.z)==stair[i] and rel.y==i:
				return CATALOG.WOOD
		return CATALOG.AIR
	if maxi(ax,az)==10 and rel.y <= 1 and not (rel.z==-10 and ax<=2):
		return CATALOG.STONE
	return CATALOG.AIR if rel.y <= 4 else -1

func fill_block(buffer,origin:Vector3i) -> void:
	super.fill_block(buffer,origin)
	var size: Vector3i = buffer.get_size()
	for site in sites_for_block(origin,size):
		var clipped := PLAN.clip(site.minimum,site.maximum,origin,size)
		var lo:Vector3i = clipped.lo
		var hi:Vector3i = clipped.hi
		for z in range(lo.z,hi.z):
			for x in range(lo.x,hi.x):
				for y in range(lo.y,hi.y):
					var p := Vector3i(x,y,z)
					var id := structure_voxel(site,p)
					if id >= 0:
						var local := p-origin
						buffer.set_voxel(id,local.x,local.y,local.z,0)
