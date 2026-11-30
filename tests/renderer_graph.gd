extends SceneTree
const G=preload("res://scripts/world/renderer_section_graph.gd")
const V=preload("res://scripts/world/voxel_section_visibility.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var records: Dictionary={}
	var closed: Dictionary={"complete":true,"rows":PackedInt32Array([0,0,0,0,0,0])}
	var open: Dictionary={"complete":true,"rows":V.open_rows()}
	# Fully surrounded center: all exterior shell sections are visible
	# as potential first-hit surfaces; center need not be reached.
	for z in range(-1,2):
		for y in range(-1,2):
			for x in range(-1,2): records[Vector3i(x,y,z)]=closed
	records[Vector3i.ZERO]=open
	var seeds: Array[Vector3i]=[]
	var result:=G.traverse(records,seeds)
	check(result.complete and result.visible.size()==26 and not result.visible.has(Vector3i.ZERO),"Sealed shell candidate")
	seeds.append(Vector3i.ZERO)
	check(G.traverse(records,seeds).visible.size()==27,"Camera seed opens interior")
	seeds.clear()
	records[Vector3i.RIGHT]=open
	check(G.traverse(records,seeds).visible.has(Vector3i.ZERO),"Open corridor")
	records[Vector3i.RIGHT]={}
	check(G.traverse(records,seeds).visible.has(Vector3i.ZERO),"Unknown section fails open")
	records[Vector3i.RIGHT]=closed
	records.erase(Vector3i.RIGHT)
	check(G.traverse(records,seeds).visible.has(Vector3i.ZERO),"Missing neighbor seeds boundary")
	check(G.traverse(records,seeds,0).visible.size()==records.size(),"Budget fail open")
	var malformed: Dictionary={"complete":true,"rows":PackedInt32Array([1,3,0,0,0,0])}
	check(G.rows_for(malformed)==V.open_rows(),"Asymmetric mask fail open")
	var bounds: Dictionary={Vector3i.ZERO:AABB(Vector3.ZERO,Vector3(16,16,16)),Vector3i.RIGHT:AABB(Vector3(16,0,0),Vector3(16,16,16)),Vector3i.LEFT:AABB(Vector3(-16,0,0),Vector3(16,16,16))}
	var near:=G.seed_near_bounds(bounds,AABB(Vector3(8,4,4),Vector3(16,0,8)))
	check(near.has(Vector3i.ZERO) and near.has(Vector3i.RIGHT) and not near.has(Vector3i.LEFT),"Orthographic near rectangle crosses sections")
	check(G.seed_near_bounds(bounds,AABB(Vector3.INF,Vector3.ZERO)).size()==3,"Invalid near bounds fail open")
	print("RENDERER GRAPH RESULT: %d failures" % failures)
	quit(1 if failures else 0)
