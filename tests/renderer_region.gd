extends SceneTree
const REGION=preload("res://scripts/world/distant_terrain_region.gd")
const LOD=preload("res://scripts/world/distant_terrain_lod.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const BUILDER=preload("res://scripts/world/distant_terrain_lod_mesh.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var region:=Vector2i(-5,15)
	check(REGION.region_of(Vector2i(-9,31))==region,"Negative region floor")
	var source:=DATA.new(64012,DATA.OUTPOST_PROFILE)
	var tiles: Dictionary={}
	for z in 2:
		for x in 2:
			var cell:=region*2+Vector2i(x,z)
			tiles[cell]=BUILDER.build(source,cell,BUILDER.FINE if x==0 else BUILDER.COARSE)
	var arrays:=REGION.combine(region,tiles)
	check(not arrays.is_empty(),"Region geometry missing")
	if not arrays.is_empty():
		var cells:=tiles.keys()
		cells.sort()
		var cursor:=0
		for cell: Vector2i in cells:
			var local: Array=tiles[cell]
			var offset:=cell-region*2
			for i in local[Mesh.ARRAY_VERTEX].size():
				check(arrays[Mesh.ARRAY_VERTEX][cursor]==local[Mesh.ARRAY_VERTEX][i]+Vector3(offset.x*16,0,offset.y*16),"World position changed")
				check(arrays[Mesh.ARRAY_NORMAL][cursor]==local[Mesh.ARRAY_NORMAL][i] and arrays[Mesh.ARRAY_COLOR][cursor]==local[Mesh.ARRAY_COLOR][i],"Attributes changed")
				cursor+=1
		check(cursor==arrays[Mesh.ARRAY_VERTEX].size(),"Lost geometry")
	var lod:=LOD.new()
	root.add_child(lod)
	check(lod.configure(64012,DATA.OUTPOST_PROFILE,false,false,true),"Configure")
	var at:=Vector3(-135.5,10,512.5)
	var excluded: Array[Vector2i]=[]
	for i in LOD.MAX_TILES+64: lod.tick(at,excluded)
	var s:=lod.stats()
	check(s.visible_tiles==LOD.MAX_TILES and s.region_batches>0 and s.render_instances<s.visible_tiles,"Batching not effective")
	print("LOD REGION BENCHMARK tiles=%d instances=%d groups=%d peak_us=%d" % [s.visible_tiles,s.render_instances,s.region_batches,s.region_peak_usec])
	var target: Vector2i=lod._regions.values()[0].cells[0]
	var group:=REGION.region_of(target)
	var peers: Array=lod._regions[group].cells.duplicate()
	lod.retire_column(target)
	check(not lod._regions.has(group) and not lod.visible_cells().has(target),"Stale region after synchronous retirement")
	for cell: Vector2i in peers:
		if cell!=target: check(lod._nodes[cell].visible,"Surviving tile hidden")
	excluded.append(target)
	lod.tick(at,excluded,true,false)
	check(not lod._regions.has(group),"Budget pause built region")
	check(lod.set_haze(true),"Haze")
	for entry: Dictionary in lod._regions.values(): check(entry.node.material_override is ShaderMaterial,"Region haze stale")
	lod.tick(Vector3(700,10,-700),[],true,false)
	check(lod.stats().region_batches==0 and lod.visible_cells().is_empty(),"Teleport leaked old regions")
	lod.tick(at,[],false)
	check(lod.get_child_count()==0 and lod._region_sources.is_empty() and lod._region_dirty.is_empty(),"Clear leaked state")
	lod.queue_free()
	await process_frame
	print("RENDERER REGION RESULT: %d failures" % failures)
	quit(1 if failures else 0)
