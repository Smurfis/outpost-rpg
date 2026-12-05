extends SceneTree
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const OLD=preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const PROXY=preload("res://scripts/world/distant_terrain_voxel_proxy.gd")
const LOD=preload("res://scripts/world/distant_terrain_lod.gd")
const TREES=preload("res://scripts/world/distant_terrain_lod_trees.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("VOXEL PROXY: "+message)

func _validate(arrays:Array)->void:
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	check(vertices.size()==normals.size() and vertices.size()==colors.size(),"Attribute length mismatch")
	check(vertices.size()>=96 and vertices.size()<=PROXY.MAX_TRIANGLES*3,"Invalid bounded triangle count")
	for i in range(0,vertices.size(),3):
		var a:=vertices[i]
		var b:=vertices[i+1]
		var c:=vertices[i+2]
		var n:=normals[i]
		check(n in [Vector3.UP,Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD],"Sloped triangle normal")
		check((c-a).cross(b-a).normalized().dot(n)>0.99,"Winding or degenerate face")
		check(normals[i+1]==n and normals[i+2]==n and colors[i]==colors[i+1] and colors[i]==colors[i+2],"Face interpolates attributes")
		for point:Vector3 in [a,b,c]:
			check(point.is_finite() and point.x>=0 and point.x<=16 and point.z>=0 and point.z<=16,"Out-of-tile geometry")
		if n==Vector3.UP:
			check(a.y==b.y and a.y==c.y,"Smooth slope leaked into plateau")

func _boundary_wall_area(arrays:Array,side:int)->float:
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var result:=0.0
	var direction:Vector2i=PROXY.SIDES[side]
	var n:=Vector3(direction.x,0,direction.y)
	var axis:=0 if side in [1,3] else 2
	var edge:=16.0 if side in [1,2] else 0.0
	for i in range(0,vertices.size(),3):
		if normals[i]!=n or not is_equal_approx(vertices[i][axis],edge): continue
		result+=(vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i]).length()*0.5
	return result

func _geometry()->void:
	var source:=DATA.new(64012,DATA.OUTPOST_PROFILE)
	for cell:Vector2i in [Vector2i(-9,32),Vector2i(27,26),Vector2i(-35,-40)]:
		for step:int in [OLD.FINE,OLD.COARSE]:
			var arrays:=PROXY.build(source,cell,step)
			check(arrays==PROXY.build(source,cell,step),"Nondeterministic proxy")
			_validate(arrays)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			for z in range(0,16,4):
				for x in range(0,16,4):
					var center:=Vector2i(x+2,z+2)
					if step==OLD.COARSE and x in [4,8] and z in [4,8]: center=Vector2i(8,8)
					var world:=cell*16+center
					var height:=maxf(float(source.column(world.x,world.y).height),OLD.SEA)
					check(is_equal_approx(TREES.height_at(vertices,Vector2(x+2,z+2)),height),"Plateau or tree anchor diverged from source")
			var no_edges:=PROXY.build(source,cell,step,0,0)
			for side in range(4):
				check(is_zero_approx(_boundary_wall_area(no_edges,side)),"Wall remained in an excluded physical/site column seam")
			for other_step:int in [OLD.FINE,OLD.COARSE]:
				for side in range(4):
					var direction:Vector2i=PROXY.SIDES[side]
					var other:=PROXY.build(source,cell+direction,other_step)
					var expected:=0.0
					for offset in range(0,16,4):
						var local:=Vector2i(offset,0)
						match side:
							1: local=Vector2i(12,offset)
							2: local=Vector2i(offset,12)
							3: local=Vector2i(0,offset)
						var a:=cell*16+local+Vector2i(2,2)
						var b:=a+direction*4
						var ha:=maxf(float(source.column(a.x,a.y).height),OLD.SEA)
						var hb:=maxf(float(source.column(b.x,b.y).height),OLD.SEA)
						expected+=absf(ha-hb)*4.0
					var actual:=_boundary_wall_area(arrays,side)+_boundary_wall_area(other,(side+2)%4)
					check(is_equal_approx(actual,expected),"Fine/coarse tile seam has missing or duplicated cliff area")
			var curtains:=PROXY.build(source,cell,step,0,15)
			_validate(curtains)
			for side in range(4):
				check(is_zero_approx(_boundary_wall_area(curtains,side)),"Physical curtain overlaps native face plane")
	check(PROXY.build(source,Vector2i.ZERO,3).is_empty(),"Invalid stride accepted")

func _settle(lod:LOD,at:Vector3,excluded:Array[Vector2i])->bool:
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		lod.tick(at,excluded)
		if lod.pending_count()==0: return true
		await create_timer(0.001).timeout
	return false

func _run()->void:
	_geometry()
	var sync:=LOD.new()
	var worker:=LOD.new()
	root.add_child(sync)
	root.add_child(worker)
	check(sync.configure(64012,DATA.OUTPOST_PROFILE,true,false,true,false,DATA.HOME_HALF,true),"Sync configure")
	check(worker.configure(64012,DATA.OUTPOST_PROFILE,true,false,true,true,DATA.HOME_HALF,true),"Async configure")
	sync.set_visual_radius(3)
	worker.set_visual_radius(3)
	var at:=Vector3(-135.5,60,512.5)
	var excluded:Array[Vector2i]=[]
	sync.tick(at,excluded)
	worker.tick(at,excluded)
	if sync.visible_cells().is_empty():
		check(false,"No initial sync mesh")
		quit(1)
		return
	var first:Vector2i=sync.visible_cells().keys()[0]
	excluded.append(first)
	worker.retire_column(first)
	sync.retire_column(first)
	check(await _settle(sync,at,excluded),"Sync settle")
	check(await _settle(worker,at,excluded),"Async settle")
	check(worker.stats().stepped_voxel_proxy and worker.stats().async_discarded>=1,"Stepped async result not gated by exclusion")
	check(sync.visible_cells()==worker.visible_cells() and not worker.visible_cells().has(first),"Async ownership mismatch")
	for cell:Vector2i in worker.visible_cells():
		check(worker._nodes[cell].mesh.surface_get_arrays(0)==sync._nodes[cell].mesh.surface_get_arrays(0),"Async stepped mesh mismatch")
		check(worker._nodes[cell].get_child_count()==0,"Proxy acquired gameplay children")
	worker.clear()
	check(worker.visible_cells().is_empty(),"Clear left visual terrain")
	print("STEPPED DISTANT VOXEL LOD: ",failures," failures")
	worker.queue_free()
	sync.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
