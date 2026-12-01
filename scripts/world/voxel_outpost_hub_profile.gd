extends "res://scripts/world/voxel_settlement_profile.gd"
## Versioned native starter hub. This overlay runs inside the terrain
## generator, not in a second terrain/collider scene.
const HUB_MIN := Vector3i(-13,-5,-10)
const HUB_MAX := Vector3i(14,9,11)
const PORTAL_CENTER := Vector3i(8,0,-7)

static func protected_cell(p: Vector3i) -> bool:
	return p.x>=HUB_MIN.x and p.x<HUB_MAX.x and p.y>=HUB_MIN.y and p.y<HUB_MAX.y and p.z>=HUB_MIN.z and p.z<HUB_MAX.z

static func hub_voxel(p: Vector3i) -> int:
	if not protected_cell(p):
		return -1
	if p.y< -1:
		return CATALOG.CITY_IDS[3]
	if p.y==-1:
		return CATALOG.CITY_IDS[1] if absi(p.x)<=2 or absi(p.z)<=2 else CATALOG.GRASS
	var wall:=absi(p.x)==13 or absi(p.z)==10
	var gate:=(absi(p.x)==13 and absi(p.z)<=2) or (absi(p.z)==10 and absi(p.x)<=2)
	if wall and not gate:
		var corner:=absi(p.x)>=12 and absi(p.z)>=9
		if p.y< (4 if corner else 2) or (p.y==2 and posmod(p.x+p.z,2)==0):
			return CATALOG.CITY_IDS[2]
	# Portal monument shell is actual terrain, not editable prop geometry.
	# Unbound until the native encounter registry owns safe destinations.
	var rel:=p-PORTAL_CENTER
	if rel.z==0 and absi(rel.x)<=2 and rel.y<=4:
		if absi(rel.x)==2 or rel.y==4:
			return CATALOG.CITY_IDS[2] if rel.y<4 else CATALOG.CITY_IDS[6]
	return CATALOG.AIR

func column(x: int,z: int) -> Vector3i:
	if protected_cell(Vector3i(x,-1,z)):
		return Vector3i(0,hub_voxel(Vector3i(x,-1,z)),CATALOG.CITY_IDS[3])
	return super.column(x,z)

func fill_block(buffer,origin: Vector3i) -> void:
	super.fill_block(buffer,origin)
	var clipped:=PLAN.clip(HUB_MIN,HUB_MAX,origin,buffer.get_size())
	if clipped.is_empty():
		return
	var lo:Vector3i=clipped.lo
	var hi:Vector3i=clipped.hi
	for z in range(lo.z,hi.z):
		for x in range(lo.x,hi.x):
			for y in range(lo.y,hi.y):
				var p:=Vector3i(x,y,z)
				var local:=p-origin
				buffer.set_voxel(hub_voxel(p),local.x,local.y,local.z,0)
