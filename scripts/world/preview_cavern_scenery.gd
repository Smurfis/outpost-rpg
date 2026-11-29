extends RefCounted
## Original low-poly cave dressing. One shared atlas mesh per occupied
## chunk, no physics bodies or individual lights for each crystal.
const PALETTE = preload("res://scripts/voxel/voxel_palette.gd")

static func build(terrain,key: Vector2i,size: int) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	var bounds:=Rect2i(key,Vector2i.ONE*size)
	for chamber in terrain.preview_cave_chambers:
		for p: Vector2i in chamber["scenery"]:
			if not bounds.has_point(p): continue
			var spec: Dictionary=chamber["scenery"][p]
			var at:=Vector3(p.x-key.x+0.5,float(spec["height"]),p.y-key.y+0.5)
			var variant: int=spec["variant"]
			if spec["kind"]=="crystal":
				PALETTE.box(st,at+Vector3(0,0.1,0),Vector3(0.75,0.2,0.7),4,4)
				for n in range(3):
					var h:=0.45+float(posmod(n+variant,3))*0.28
					var offset:=Vector3(float(n-1)*0.22,0.2+h/2.0,float(n%2)*0.19)
					PALETTE.box(st,at+offset,Vector3(0.2,h,0.22),13,13,13,Color("#addfff"))
					PALETTE.box(st,at+offset+Vector3.UP*(h/2.0+0.07),Vector3(0.12,0.14,0.13),13,13)
			else:
				PALETTE.box(st,at+Vector3(0,0.05,0),Vector3(0.7,0.1,0.7),7,7)
				for n in range(3):
					var h:=0.26+float(posmod(n+variant,3))*0.11
					var offset:=Vector3(float(n-1)*0.23,0,float(n%2)*0.22)
					PALETTE.box(st,at+offset+Vector3.UP*h/2.0,Vector3(0.1,h,0.1),12,12)
					PALETTE.box(st,at+offset+Vector3.UP*h,Vector3(0.28,0.14,0.27),13,13,13,Color("#c3f1ad"))
			count+=1
	if count==0: return null
	var art:=PALETTE.as_instance(st,"CavernDressing_%d_%d" % [key.x,key.y])
	art.position=Vector3(key.x,0,key.y)
	art.set_meta("cavern_dressing_count",count)
	return art
