extends Node3D
## The native demo's battlement footprint, rendered with the original
## Outpost atlas on the original flat starter clearing. No second terrain
## generator, portal placeholders, inventory or quest implementation.
const HUB=preload("res://scripts/world/voxel_outpost_portal_profile.gd")
const PALETTE=preload("res://scripts/voxel/voxel_palette.gd")
const STATIONS={
	"workbench":Vector3(-8,0,-5.5),
	"forge":Vector3(9,0,-5.5),
	"loom":Vector3(-9,0,5.5),
	"campfire":Vector3(3.2,0,4.4),
	"enchanting":Vector3(9,0,5.5),
	"gardening":Vector3(-4,0,-5.5)
}
const GUIDE_POSITION:=Vector3(-3.2,0,4.4)
var walls:Dictionary={}

static func layout()->Dictionary:
	var result:Dictionary={}
	for z in range(HUB.HUB_MIN.z,HUB.HUB_MAX.z):
		for x in range(HUB.HUB_MIN.x,HUB.HUB_MAX.x):
			if absi(x)!=13 and absi(z)!=10: continue
			# Reuse the actual demo's four open gates and wall heights.
			var height:=0
			for y in range(4):
				if HUB.hub_voxel(Vector3i(x,y,z))!=HUB.CATALOG.CITY_IDS[2]: break
				height+=1
			if height>0: result[Vector2i(x,z)]=height
	return result

static func reserve_layout(placement)->void:
	placement.reserve(GUIDE_POSITION,0.9)
	for cell:Vector2i in layout():
		placement.reserve(Vector3(cell.x+0.5,0,cell.y+0.5),0.76)
	# Keep the four existing approach paths through the gates clear.
	for gate:Vector3 in [Vector3(0.5,0,-9.5),Vector3(0.5,0,10.5),Vector3(-12.5,0,0.5),Vector3(13.5,0,1.0)]:
		placement.reserve(gate,1.5)

func setup()->void:
	name="StarterCastle"
	walls=layout()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body:=StaticBody3D.new()
	body.name="CastleCollision"
	body.collision_layer=1
	body.collision_mask=0
	add_child(body)
	for cell:Vector2i in walls:
		var height:int=walls[cell]
		for y in range(height):
			PALETTE.box(st,Vector3(cell.x+0.5,y+0.5,cell.y+0.5),Vector3.ONE,4,12,4)
		var collider:=CollisionShape3D.new()
		var shape:=BoxShape3D.new()
		shape.size=Vector3(1,height,1)
		collider.shape=shape
		collider.position=Vector3(cell.x+0.5,height*0.5,cell.y+0.5)
		body.add_child(collider)
	var art:=PALETTE.as_instance(st,"CastleBattlements")
	add_child(art)

func blocks_navigation(point:Vector2,margin:float=0.4)->bool:
	var x:=floori(point.x)
	var z:=floori(point.y)
	for dz in range(-1,2):
		for dx in range(-1,2):
			var cell:=Vector2i(x+dx,z+dz)
			if not walls.has(cell): continue
			if absf(point.x-cell.x-0.5)<0.5+margin and absf(point.y-cell.y-0.5)<0.5+margin:
				return true
	return false

# Protected land extends one block beyond the walls. Vertical edits must
# not bypass the hub protection by pillaring above or digging below it.
static func protected_ground(x:float,z:float)->bool:
	return x>=-14.0 and x<15.0 and z>=-11.0 and z<12.0

func excludes_actor(at:Vector3)->bool:
	return protected_ground(at.x,at.z)
