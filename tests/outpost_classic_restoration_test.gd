extends SceneTree
## Exercise the real classic world and HUD from the combined title.
var elapsed:=0.0
var phase:=0
var saw_loading:=false
var returning:=false
var expected_wood:=0
var expected_drop_count:=0
var mainland_test_at:=Vector3.INF
var origin_test_shift_count:int=0
var native_test_cell:=Vector3i.ZERO
var native_test_wood:=0
var seam_start:=Vector3.INF
var seam_east:=Vector3.INF
var seam_west:=Vector3.INF
var seam_previous:=Vector3.INF
var seam_origin:Array=[]
var seam_shifts:int=0
var seam_clock:float=0.0
var seam_inventory:Dictionary={}

func _initialize()->void:
	call_deferred("_start")

func _check_macro_geology()->bool:
	var store_script=preload("res://scripts/world/voxel_section_store.gd")
	var mesher_script=preload("res://scripts/world/voxel_section_mesher.gd")
	var generator=preload("res://scripts/world/expansion_terrain_data.gd")
	var world_script=preload("res://scripts/world/expansion_voxel_world.gd")
	var store=store_script.new()
	var mesher=mesher_script.new()
	store.set_generated_uniform(Vector3i.ZERO,3)
	for d:Vector3i in mesher_script.NORMALS:
		store.set_generated_uniform(d,0)
	var macro:Dictionary=mesher.build_data(store,Vector3i.ZERO)
	var reference:Dictionary=mesher._greedy(mesher._padded(store,0,0,0))
	if not macro.get("macro_mesh",false) or macro.quads!=reference.quads or macro.exposed!=1536:
		_fail("Macro rock exterior differs from exact greedy geometry")
		return false
	for d:Vector3i in mesher_script.NORMALS:
		store.set_generated_uniform(d,3)
	macro=mesher.build_data(store,Vector3i.ZERO)
	if not macro.get("macro_mesh",false) or not macro.quads.is_empty():
		_fail("Buried homogeneous rock emitted geometry")
		return false
	var block:=Vector3i(8,8,8)
	store.set_edit(block,0)
	var carved:Dictionary=mesher.build_data(store,Vector3i.ZERO)
	reference=mesher._greedy(mesher._padded(store,0,0,0))
	if carved.get("macro_mesh",false) or carved.quads!=reference.quads or carved.exposed!=6 or store.voxel_at(block)!=0:
		_fail("Destruction did not refine the solid macro section exactly")
		return false
	store.set_edit(block,3)
	if not mesher.build_data(store,Vector3i.ZERO).get("macro_mesh",false):
		_fail("Restored macro block failed to consolidate")
		return false
	store.set_temporary(Vector3i(16,8,8),true)
	var edge:Dictionary=mesher.build_data(store,Vector3i.ZERO)
	if edge.get("macro_mesh",false) or not edge.get("macro_boundary",false) or edge.exposed!=1 or edge.quads!=mesher._greedy(mesher._padded(store,0,0,0)).quads:
		_fail("Neighbour destruction did not refine the shared boundary")
		return false
	var source=generator.new(64012,generator.UNDERGROUND_PROFILE)
	var deep:Dictionary=world_script.prepare_snapshot(source,192,-12,-192)
	var high:Dictionary=world_script.prepare_snapshot(source,192,12,-192)
	if deep.get("uniform",-1)!=3 or high.get("uniform",-1)!=0 or source._section_columns.size()!=1 or deep.surface_levels!=high.surface_levels:
		_fail("Vertical generation did not reuse the same horizontal geology")
		return false
	for i in range(20): source.section_columns(192+i,-192)
	if source._section_columns.size()>generator.COLUMN_CACHE_LIMIT:
		_fail("Vertical generation cache exceeded its bound")
		return false
	var aperture_script=preload("res://scripts/world/underground_aperture.gd")
	var aperture:Node3D=aperture_script.new()
	root.add_child(aperture)
	var material=preload("res://scripts/world/voxel_block_material.gd").create()
	var unknown=store_script.new()
	unknown.set_generated_uniform(Vector3i(0,-1,0),3)
	var opened:bool=aperture.refresh(unknown,material,Vector3i(8,0,8),0.0,0)
	aperture.free()
	if opened:
		_fail("Cutaway accepted ungenerated air")
		return false
	print("CLASSIC MACRO GEOLOGY PASS")
	return true

func _check_orbit_cutaway()->bool:
	var store=preload("res://scripts/world/voxel_section_store.gd").new()
	var aperture_script=preload("res://scripts/world/underground_aperture.gd")
	var aperture:Node3D=aperture_script.new()
	root.add_child(aperture)
	var material=preload("res://scripts/world/voxel_block_material.gd").create()
	store.set_generated_uniform(Vector3i.ZERO,3)
	# Narrow east-west passage, plus a separate chamber behind solid rock.
	for x in range(4,13):
		for y in range(4,7):
			store.set_edit(Vector3i(x,y,8),0)
			store.set_edit(Vector3i(x,y,11),0)
	var foot:=Vector3i(8,4,8)
	var floor_hit:=Vector3(8.5,4,8.5)
	var south_wall:=Vector3(8.5,4.5,9)
	var north_wall:=Vector3(8.5,4.5,8)
	var separate_wall:=Vector3(8.5,4.5,11)
	var valid:bool=aperture.refresh(store,material,foot,0.0,1)
	valid=valid and aperture.hides(south_wall,Vector3.FORWARD) and not aperture.hides(north_wall,Vector3.BACK)
	valid=valid and not aperture.hides(floor_hit,Vector3.UP) and aperture.hides(separate_wall,Vector3.BACK)
	valid=valid and aperture.refresh(store,material,foot,PI,1)
	valid=valid and aperture.hides(north_wall,Vector3.BACK) and not aperture.hides(south_wall,Vector3.FORWARD)
	valid=valid and not aperture.hides(floor_hit,Vector3.UP)
	# Camera presentation cannot destroy terrain or its support.
	valid=valid and store.voxel_at(foot+Vector3i.DOWN)==3 and store.voxel_at(foot+Vector3i.BACK)==3
	aperture.free()
	if not valid:
		_fail("Orbit aperture did not reveal the foreground feet while preserving the floor, rear wall and isolated chamber")
		return false
	print("CLASSIC ORBIT FOOT CLEARANCE PASS")
	return true

func _check_connected_room()->bool:
	var store=preload("res://scripts/world/voxel_section_store.gd").new()
	var flood=preload("res://scripts/world/connected_room_cells.gd")
	var aperture_script=preload("res://scripts/world/underground_aperture.gd")
	# A chamber extends beyond the previous 4-block focus and 9-block
	# flood radius. A second chamber is entirely disconnected.
	for sx in [0,1]:
		store.set_generated_uniform(Vector3i(sx,0,0),3)
	for x in range(3,21):
		for z in range(3,9):
			for y in range(4,7): store.set_edit(Vector3i(x,y,z),0)
	for z in range(11,14):
		for y in range(4,7): store.set_edit(Vector3i(8,y,z),0)
	var foot:=Vector3i(5,4,5)
	var corner:=Vector3i(17,4,8)
	var isolated:=Vector3i(8,4,12)
	var cells:Array[Vector3i]=flood.collect(store,foot,14,4,640)
	if not cells.has(corner) or cells.has(isolated) or flood.collect(store,foot,14,4,12).size()!=12:
		_fail("Connected room exceeds old camera focus or leaks through wall")
		return false
	var aperture:Node3D=aperture_script.new()
	root.add_child(aperture)
	var material=preload("res://scripts/world/voxel_block_material.gd").create()
	var valid:bool=aperture.refresh(store,material,foot,0.0,1)
	var floor_hit:=Vector3(corner)+Vector3(0.5,0,0.5)
	valid=valid and aperture.room_cells.has(corner) and not aperture.hides(floor_hit,Vector3.UP)
	valid=valid and aperture.hides(Vector3(isolated)+Vector3(0.5,0,0.5),Vector3.UP)
	valid=valid and aperture.refresh(store,material,foot,PI,1) and aperture.room_cells==cells
	aperture.free()
	if not valid:
		_fail("Room aperture lost distant floor or revealed unrelated chamber during orbit")
		return false
	var foliage=preload("res://scripts/voxel/foliage_renderer.gd")
	var peer:ShaderMaterial=foliage.peer_material()
	foliage.update_peer(Vector3.ZERO,Vector3(0,20,26),Vector3(0,20,26).normalized(),true)
	if peer.get_shader_parameter("peer_enabled")!=true or peer.get_shader_parameter("foliage_atlas")!=foliage.material().albedo_texture:
		_fail("Foliage aperture lost original atlas or camera state")
		return false
	# CODEX REVIEW: the former peer_hides_point API belonged to per-point
	# clipping. Exercise the real whole-leaf-cuboid metadata used by both
	# the shader and picker; do not restore the obsolete point approximation.
	var picker=preload("res://scripts/interaction/world_picker.gd")
	var tree:=Node3D.new()
	root.add_child(tree)
	var model:MeshInstance3D=foliage.tree(foliage.OAK)
	tree.add_child(model)
	picker.attach(tree,"resource")
	var area:Area3D=tree.get_node("WorldPickGeometry") as Area3D
	var arrays:=model.mesh.surface_get_arrays(0)
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	var centers:PackedFloat32Array=arrays[Mesh.ARRAY_CUSTOM0]
	var extents:PackedFloat32Array=arrays[Mesh.ARRAY_CUSTOM1]
	var first_leaf:=-1
	var bark:=-1
	for face in int(model.mesh.get_faces().size()/3):
		if foliage.is_leaf_pick(area,{"shape":0,"face_index":face}):
			if first_leaf<0: first_leaf=face
		elif bark<0: bark=face
	if first_leaf<0 or bark<0:
		tree.free()
		_fail("Foliage mesh lacks classified leaf or bark faces")
		return false
	var vertex:int=indices[first_leaf*3] if not indices.is_empty() else first_leaf*3
	var i:=vertex*3
	if i+2>=centers.size() or i+2>=extents.size():
		tree.free()
		_fail("Foliage mesh lacks whole-block metadata")
		return false
	var center:=Vector3(centers[i],centers[i+1],centers[i+2])
	var half:=Vector3(extents[i],extents[i+1],extents[i+2])
	var leaf_hit:Dictionary={"shape":0,"face_index":first_leaf}
	var bark_hit:Dictionary={"shape":0,"face_index":bark}
	var foliage_ok:=true
	for direction:Vector3 in [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT]:
		var view:Vector3=(direction*26.0+Vector3.UP*20.0).normalized()
		foliage.update_peer(Vector3.ZERO,view*32.0,view,true)
		tree.position=view*4.0-center
		for face in range(first_leaf,first_leaf+12):
			foliage_ok=foliage_ok and foliage.peer_hides_leaf_hit(area,{"shape":0,"face_index":face})
		foliage_ok=foliage_ok and not foliage.peer_hides_leaf_hit(area,bark_hit)
		var head:=Vector3.UP*1.75
		tree.position=head+view*2.0-center
		foliage_ok=foliage_ok and foliage.peer_hides_leaf_hit(area,leaf_hit)
		tree.position=head-view*0.5-center
		foliage_ok=foliage_ok and not foliage.peer_hides_leaf_hit(area,leaf_hit)
		tree.position=-view*4.0-center
		foliage_ok=foliage_ok and not foliage.peer_hides_leaf_hit(area,leaf_hit)
		tree.position=Vector3(20,0,20)-center
		foliage_ok=foliage_ok and not foliage.peer_hides_leaf_hit(area,leaf_hit)
		tree.position=-center+Vector3(0,-half.y,0)
		foliage_ok=foliage_ok and not foliage.peer_hides_leaf_hit(area,leaf_hit)
		tree.position=view*4.0-center
		foliage.update_peer(Vector3.ZERO,view*32.0,view,false)
		foliage_ok=foliage_ok and not foliage.peer_hides_leaf_hit(area,leaf_hit)
	foliage.update_peer(Vector3.ZERO,Vector3.ZERO,Vector3.BACK,false)
	tree.free()
	if not foliage_ok:
		_fail("Whole-leaf aperture disagrees with visible foreground, support, bark or orbit contract")
		return false
	print("CLASSIC CONNECTED ROOM AND FOLIAGE CONTRACT PASS")
	return true

func _check_placement_clearance()->bool:
	var clearance=preload("res://scripts/interaction/voxel_placement_clearance.gd")
	# The native capsule stands centered on a pillar whose top is y=10.
	# Test all four adjacent support-level cells and the cell above them.
	var foot:=Vector3(0.5,10.0,0.5)
	var native:=foot+Vector3.UP*0.75
	var classic:=foot+Vector3.UP*0.88
	for offset:Vector3i in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		var bridge:=Vector3i(0,9,0)+offset
		if clearance.capsule_overlaps_cell(bridge,native,0.32,1.5) or clearance.capsule_overlaps_cell(bridge,classic,0.38,1.75):
			_fail("Centered pillar must allow side bridging")
			return false
		if clearance.capsule_overlaps_cell(bridge+Vector3i.UP,native,0.32,1.5):
			_fail("Centered player rejected adjacent clear cell")
			return false
	if not clearance.capsule_overlaps_cell(Vector3i(0,10,0),native,0.32,1.5) or not clearance.capsule_overlaps_cell(Vector3i(0,10,0),classic,0.38,1.75):
		_fail("Placement inside player accepted")
		return false
	if not clearance.capsule_overlaps_cell(Vector3i(1,10,0),Vector3(0.85,10.75,0.5),0.32,1.5):
		_fail("Actual side overlap must still reject placement")
		return false
	if clearance.capsule_overlaps_cell(Vector3i(1,9,0),Vector3(0.85,10.75,0.5),0.32,1.5):
		_fail("Underfoot side extension incorrectly blocked")
		return false
	var actor:=CharacterBody3D.new()
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=0.38
	capsule.height=1.75
	shape.shape=capsule
	actor.add_child(shape)
	root.add_child(actor)
	actor.global_position=classic
	actor.rotation.y=PI*0.37
	var yaw_ok:bool=not clearance.actor_overlaps_cell(Vector3i(1,9,0),actor) and clearance.actor_overlaps_cell(Vector3i(0,10,0),actor)
	actor.free()
	if not yaw_ok:
		_fail("Upright yaw rotation incorrectly blocks side placement")
		return false
	print("CLASSIC AND NATIVE PILLAR BRIDGE CLEARANCE CONTRACT PASS")
	return true

func _check_field_harvest_and_footprints()->bool:
	var placement=preload("res://scripts/world/prop_placement.gd").new()
	var owner:=Node3D.new()
	root.add_child(owner)
	placement.reserve(Vector3.ZERO,1.0,owner)
	var valid: bool=not placement.available(Vector3.ZERO,1.0)
	root.remove_child(owner)
	valid=valid and placement.available(Vector3.ZERO,1.0)
	owner.free()
	if not valid:
		_fail("Detached prop still occupies placement footprint")
		return false
	var biome=preload("res://scripts/voxel/voxel_biome.gd").new()
	root.add_child(biome)
	biome.map_half=96
	root.set_meta("outpost_classic_restoration",true)
	var resource=preload("res://scripts/resource_node.gd")
	var first=resource.new()
	biome.add_child(first)
	first.position=Vector3(42.25,0,-36.0)
	first.setup("fiber",1)
	biome._restore_field_resource(first)
	first.hits_left=1
	biome._remember_field_resource(first)
	var saved: Dictionary=biome.export_field_harvest()
	first.free()
	var second=resource.new()
	biome.add_child(second)
	second.position=Vector3(42.25,0,-36.0)
	second.setup("fiber",1)
	valid=biome.import_field_harvest(saved)
	biome._restore_field_resource(second)
	valid=valid and second.hits_left==1 and second.active
	second.hits_left=0
	second.active=false
	second.cooldown=12.0
	biome._remember_field_resource(second)
	saved=biome.export_field_harvest()
	second.free()
	var third=resource.new()
	biome.add_child(third)
	third.position=Vector3(42.25,0,-36.0)
	third.setup("fiber",1)
	valid=valid and biome.import_field_harvest(saved)
	biome._restore_field_resource(third)
	valid=valid and not third.active and not third.visible and third.cooldown>0.0 and third.cooldown<=12.0
	valid=valid and not biome.import_field_harvest({"fiber:999999:0":{"hits":1,"until":0}})
	biome.free()
	root.remove_meta("outpost_classic_restoration")
	if not valid:
		_fail("Streamed original island resource lost partial hits or regrowth state")
		return false
	print("CLASSIC FIELD HARVEST AND PROP FOOTPRINT CONTRACT PASS")
	return true

func _check_castle_storage_contract()->bool:
	var contract=preload("res://scripts/inventory/castle_storage.gd")
	var bag:Dictionary={"wood":1000000}
	var chest:Dictionary={}
	if contract.deposit(bag,chest,"wood",1000000)!=1000000 or int(bag.wood)!=0:
		_fail("Storage stack transfer failed")
		return false
	for i:int in range(29):
		var id:String="fixture_%d"%i
		bag[id]=1
		if contract.deposit(bag,chest,id,1)!=1:
			_fail("Storage rejected a free slot")
			return false
	bag["extra"]=1
	bag["wood"]=5
	if contract.deposit(bag,chest,"extra",1)!=0 or contract.deposit(bag,chest,"wood",5)!=5 or chest.size()!=30:
		_fail("Storage slot limit or existing stack merge failed")
		return false
	if contract.withdraw(bag,chest,"wood",1000005,7)!=7 or int(chest.wood)!=999998 or int(bag.wood)!=7:
		_fail("Storage withdrawal ignored bag fitting")
		return false
	if not bool(contract.decode(JSON.parse_string(JSON.stringify(chest))).ok):
		_fail("Storage JSON round trip failed")
		return false
	print("CLASSIC CASTLE STORAGE CONTRACT PASS")
	return true

func _check_coastal_flood()->bool:
	var flood=preload("res://scripts/world/coastal_excavation_flood.gd").new()
	# A submerged entrance and a shaft leading to one excavated chamber;
	# a second chamber is below sea level but has no water connection.
	var air:Dictionary={}
	for p:Vector3i in [Vector3i(0,-3,0),Vector3i(0,-4,0),Vector3i(1,-4,0),Vector3i(2,-4,0),Vector3i(2,-5,0),Vector3i(4,-5,0),Vector3i(5,-5,0)]:
		air[p]=true
	var source=func(x:int,z:int)->bool: return x==0 and z==0
	var ready_air=func(p:Vector3i)->bool: return air.has(p)
	flood.begin(Vector2i.ZERO,ready_air,source)
	for i:int in range(32):
		if flood.advance(): break
	if flood.running or not flood.contains(Vector3(2.5,-4.5,0.5)) or flood.contains(Vector3(4.5,-4.5,0.5)) or flood.contains(Vector3(0.5,-2.7,0.5)):
		_fail("Flood filled disconnected cave or missed breached tunnel")
		return false
	if flood.current_at(Vector3(2.5,-4.5,0.5)).y>=0.0:
		_fail("Water does not flow down excavated shaft")
		return false
	air.erase(Vector3i(1,-4,0))
	flood.clear()
	flood.begin(Vector2i.ZERO,ready_air,source)
	for i:int in range(32):
		if flood.advance(): break
	if flood.contains(Vector3(2.5,-4.5,0.5)) or not flood.contains(Vector3(0.5,-3.5,0.5)):
		_fail("Sealed breach still floods disconnected excavation")
		return false
	# A straight shelf spreads four cells, then stops. A lower shelf
	# receives a renewed falling flow, without climbing its far wall.
	air.clear()
	air[Vector3i(0,-3,0)]=true
	for x:int in range(7): air[Vector3i(x,-4,0)]=true
	air[Vector3i(4,-5,0)]=true
	air[Vector3i(5,-5,0)]=true
	air[Vector3i(6,-5,0)]=true
	flood.clear()
	flood.begin(Vector2i.ZERO,ready_air,source)
	for i:int in range(32):
		if flood.advance(): break
	if flood.running or int(flood.levels.get(Vector3i(4,-4,0),-1))!=4 or flood.wet.has(Vector3i(5,-4,0)) or int(flood.levels.get(Vector3i(4,-5,0),-1))!=0 or not flood.wet.has(Vector3i(6,-5,0)):
		_fail("Water range, gravity reset, or no-uphill propagation failed")
		return false
	var first:Vector3i=Vector3i(1,-4,0)
	var second:Vector3i=Vector3i(2,-4,0)
	var near:float=flood.surface_at(Vector3(1.1,-3.8,0.5))
	var far:float=flood.surface_at(Vector3(1.9,-3.8,0.5))
	var edge_a:PackedFloat32Array=flood.top_corners(first)
	var edge_b:PackedFloat32Array=flood.top_corners(second)
	if near<=far or not is_equal_approx(edge_a[2],edge_b[1]) or not is_equal_approx(edge_a[3],edge_b[0]):
		_fail("Flow slope is flat or cracks across shared edges")
		return false
	if flood.contains(Vector3(4.8,-3.05,0.5)):
		_fail("Water membership ignored partial height")
		return false
	# Unknown/unready cells are excluded by the authoritative air callback.
	print("CLASSIC COASTAL FLOOD CONNECTIVITY PASS")
	print("CLASSIC LIMITED WATER SLOPE PASS")
	return true

func _check_resource_ecology()->bool:
	var fixture:=Node3D.new()
	root.add_child(fixture)
	root.set_meta("outpost_classic_restoration",true)
	var script=preload("res://scripts/resource_node.gd")
	var tree=script.new()
	fixture.add_child(tree)
	tree.position=Vector3(42.5,0,36.5)
	tree.setup("wood",1)
	var ore=script.new()
	fixture.add_child(ore)
	ore.position=Vector3(48.5,0,36.5)
	ore.setup("iron",1)
	var ok:bool=tree.ecology_enabled and ore.ecology_enabled and tree.recovery>=60.0 and ore.recovery>=90.0 and tree.resource_rarity==script.rarity_for("wood",tree.global_position)
	for node in [tree,ore]:
		node.cooldown=node.recovery
		node.show_depleted()
		ok=ok and not node.active and node.visible and node.hits_left==0 and is_instance_valid(node.recovery_art) and node.recovery_art.visible
		ok=ok and node.harvest()==""
		node._process(node.recovery+1.0)
		ok=ok and node.active and not node.recovery_art.visible and node.hits_left==node.max_hits
	var portal=preload("res://scripts/dungeons/dungeon_portal.gd").new()
	fixture.add_child(portal)
	portal.configure("fixture:0","fixture",2)
	ok=ok and portal.entrance_id=="fixture:0" and portal.quality==2 and portal.get_meta("oval_portal",false) and portal.get_node_or_null("RarityOvalPortal")!=null and portal.get_node_or_null("RarityGate")==null
	fixture.free()
	root.remove_meta("outpost_classic_restoration")
	if not ok:
		_fail("Original resource recovery stages or oval portal identity failed")
		return false
	print("CLASSIC RESOURCE ECOLOGY AND OVAL PORTAL PASS")
	return true

func _check_original_archipelago_geometry()->bool:
	var data=preload("res://scripts/world/fractal_archipelago_data.gd")
	var legacy=data.new(64012,false)
	var extended=data.new(64012,true)
	if legacy.islands.size()!=3 or extended.islands.size()!=6:
		_fail("Original archipelago count changed")
		return false
	for i:int in range(3):
		if legacy.islands[i]!=extended.islands[i] or legacy.caves.routes[i]!=extended.caves.routes[i] or legacy.caves.entrances[i]!=extended.caves.entrances[i] or legacy.caves.chests[i]!=extended.caves.chests[i]:
			_fail("Expanded island generation changed an original island or cave address")
			return false
		var center:Vector2i=legacy.islands[i].center
		var radius:int=int(legacy.islands[i].radius)
		for dz:int in range(-radius-4,radius+5,4):
			for dx:int in range(-radius-4,radius+5,4):
				var at:Vector2i=center+Vector2i(dx,dz)
				if legacy.height_at(at.x,at.y)!=extended.height_at(at.x,at.y) or legacy.solid_column(at.x,at.y)!=extended.solid_column(at.x,at.y):
					_fail("Expanded archipelago changed original island surface or cave occupancy")
					return false
	print("CLASSIC ORIGINAL ARCHIPELAGO GEOMETRY PASS")
	return true

func _check_archipelago_mainland_blend()->bool:
	var source_script=preload("res://scripts/world/expansion_terrain_data.gd")
	var original=source_script.new(64012,source_script.UNDERGROUND_PROFILE)
	var blended=source_script.new(64012,source_script.UNDERGROUND_PROFILE)
	blended.legacy_ocean_half=384
	# Every outer edge has a submerged entry to the new world. The
	# original island ownership and original far-inland city are unchanged.
	for n:int in range(-384,384,12):
		for p:Vector2i in [Vector2i(-385,n),Vector2i(384,n),Vector2i(n,-385),Vector2i(n,384)]:
			var column:Dictionary=blended.column(p.x,p.y)
			if int(column.height)>-3 or column.biome!="ocean":
				_fail("Archipelago mainland seam starts on dry terrain")
				return false
	for p:Vector2i in [Vector2i(640,708),Vector2i(-900,1100),Vector2i(1200,-780)]:
		if original.column(p.x,p.y)!=blended.column(p.x,p.y):
			_fail("Coastline blend changes distant established terrain")
			return false
	print("CLASSIC ARCHIPELAGO MAINLAND BLEND CONTRACT PASS")
	return true

func _check_logical_world_origin()->bool:
	var logical=preload("res://scripts/world/logical_world_coordinates.gd")
	# The live RPG compatibility adapter must preserve fractions and
	# reject addresses it cannot represent rather than wrap them.
	var bridge_origin:Array=[4096,0,-8192]
	var scene_at:=Vector3(-0.25,5.125,16.75)
	var world_at:Vector3=logical.legacy_world_position(scene_at,bridge_origin)
	if world_at!=Vector3(4095.75,5.125,-8175.25) or logical.legacy_local_position(world_at,bridge_origin)!=scene_at:
		_fail("Legacy RPG logical/scene adapter lost signed location or fraction")
		return false
	if logical.legacy_world_position(scene_at,[1000000000000,0,0]).is_finite() or logical.legacy_local_position(Vector3(32767,0,0),bridge_origin).is_finite():
		_fail("Legacy adapter accepted unsupported distant scene address")
		return false
	print("CLASSIC LOGICAL SCENE ADAPTER PASS")
	var cell:Array=[1000000000003,4,-1000000000001]
	var origin:Array=logical.region_origin(cell)
	var local:Vector3=logical.local_position(cell,origin)+Vector3(0.25,0.5,0.75)
	var next_origin:Array=[origin[0]+256,0,origin[2]-256]
	var shifted:Vector3=logical.shifted_position(local,origin,next_origin)
	if logical.logical_cell(shifted,next_origin)!=cell or not (shifted-shifted.floor()).is_equal_approx(Vector3(0.25,0.5,0.75)) or logical.decode_cell(JSON.parse_string(JSON.stringify(logical.encode_cell(cell))))!=cell:
		_fail("Exact logical location changed across region shift or JSON checkpoint")
		return false
	# Exercise the actual visual/collider publisher with section keys far
	# beyond Vector3i, but locally precise render and physics transforms.
	var store=preload("res://scripts/world/voxel_section_store.gd").new()
	var mesher=preload("res://scripts/world/voxel_section_mesher.gd").new()
	store.set_generated_uniform(Vector3i.ZERO,0)
	for direction:Vector3i in mesher.NORMALS: store.set_generated_uniform(direction,0)
	store.set_edit(Vector3i(4,4,4),3)
	var data:Dictionary=mesher.build_data(store,Vector3i.ZERO)
	var section:Array=[62500000001,0,-62500000001]
	data.section=section
	var key:String="%d:%d:%d"%section
	var publisher=preload("res://scripts/world/voxel_section_publication.gd").new()
	publisher.architecture="terrain"
	publisher.material=preload("res://scripts/world/voxel_block_material.gd").create()
	root.add_child(publisher)
	publisher.set_revision(key,1)
	var ok:bool=publisher.publish(data,1,[1000000000000,0,-1000000000000])
	if ok:
		var resident:Node3D=publisher.residents[key]
		ok=resident.position.is_equal_approx(Vector3(16,0,-16)) and resident.find_children("*","StaticBody3D",true,false).size()==1
	publisher.free()
	if not ok:
		_fail("Far logical section lost precise local physical publication")
		return false
	# Unlike the synthetic publisher fixture above, actually generate,
	# edit and mesh the distant address using the live RPG generator.
	var far_world=preload("res://scripts/world/expansion_voxel_world.gd").new(64012,"outpost_underground_v1")
	var sx:int=62500000001
	var sz:int=-62500000001
	var x:int=sx*16+8
	var z:int=sz*16+8
	var height:int=int(far_world.terrain.column(x,z).height)
	var sy:int=(height-1)>>4
	var far_data:Dictionary=far_world.prepare_mesh_data_xyz(sx,sy,sz)
	var alias_x:int=sx+4294967296
	var original_columns:Array=far_world.terrain.section_columns(sx,sz)
	var alias_columns:Array=far_world.terrain.section_columns(alias_x,sz)
	if far_world.terrain._section_columns.size()>far_world.terrain.COLUMN_CACHE_LIMIT or not far_world.terrain._section_columns.has(far_world.terrain.chunk_key(sx,sz)) or not far_world.terrain._section_columns.has(far_world.terrain.chunk_key(alias_x,sz)) or alias_columns[0]!=far_world.terrain.column(alias_x*16,sz*16) or original_columns[0]!=far_world.terrain.column(sx*16,sz*16):
		_fail("Exact far-world terrain cache aliased a different region")
		return false
	if far_data.section!=[sx,sy,sz] or far_world.voxel_at_xyz(x,height-1,z)==0:
		_fail("Distant procedural voxel generation lost its surface or address")
		return false
	if not far_world.set_edit_xyz(x,height-1,z,0) or far_world.voxel_at_xyz(x,height-1,z)!=0:
		_fail("Distant edit did not address the generated world")
		return false
	var records:Array=far_world.voxels.serialise_edits()
	var revisit=preload("res://scripts/world/expansion_voxel_world.gd").new(64012,"outpost_underground_v1")
	if not revisit.voxels.load_edits(records) or revisit.voxel_at_xyz(x,height-1,z)!=0:
		_fail("Distant edit was lost when regenerating the original seed")
		return false
	var far_pub=preload("res://scripts/world/voxel_section_publication.gd").new()
	far_pub.architecture="terrain"
	far_pub.material=preload("res://scripts/world/voxel_block_material.gd").create()
	root.add_child(far_pub)
	var far_key:String="%d:%d:%d"%[sx,sy,sz]
	far_pub.set_revision(far_key,1)
	var far_ok:bool=far_pub.publish(far_data,1,logical.region_origin([x,0,z]))
	if far_ok:
		var expected:Vector3=logical.local_position([sx*16,sy*16,sz*16],logical.region_origin([x,0,z]))
		far_ok=far_pub.residents[far_key].position.is_equal_approx(expected) and far_pub.residents[far_key].find_children("*","StaticBody3D",true,false).size()==1
	far_pub.free()
	if not far_ok:
		_fail("Actual distant generated section did not publish a local collider")
		return false
	print("CLASSIC FAR PROCEDURAL TERRAIN AND EDIT ROUNDTRIP PASS")
	print("CLASSIC LOGICAL WORLD ORIGIN CONTRACT PASS")
	return true

func _check_procedural_camps()->bool:
	var data_script=preload("res://scripts/world/expansion_terrain_data.gd")
	var camp_script=preload("res://scripts/world/procedural_goblin_camp.gd")
	var world_script=preload("res://scripts/world/expansion_voxel_world.gd")
	var world=world_script.new(64012,data_script.UNDERGROUND_PROFILE)
	var source:Variant=world.terrain
	source.camps_enabled=true
	var plans:Array=[]
	for region:Array in [[6,5],[7,5],[9,10],[9,12]]:
		var camp:Dictionary=source.camp_plan_at(region[0],region[1])
		if not camp.is_empty(): plans.append(camp)
	if plans.size()<2 or plans[0].id==plans[1].id:
		_fail("Repeatable camps did not generate independent site identities")
		return false
	for rx in range(-4,4):
		for rz in range(-4,4):
			if not source.camp_plan_at(rx,rz).is_empty():
				_fail("Procedural camps entered protected original Outpost region")
				return false
	var camp:Dictionary=plans[0]
	var cell:Array=camp.cell
	var x:int=cell[0]
	var y:int=cell[1]
	var z:int=cell[2]
	if world.voxel_at_xyz(x+5,y,z+5)!=7 or world.voxel_at_xyz(x+5,y+1,z+5)!=7 or world.voxel_at_xyz(x+5,y,z)!=0 or world.voxel_at_xyz(x,y-1,z)==0:
		_fail("Camp generated occupancy lost timber walls, entrance or ground")
		return false
	for marker:Dictionary in camp.markers:
		var p:Array=marker.cell
		if world.voxel_at_xyz(p[0],p[1],p[2])!=0 or world.voxel_at_xyz(p[0],p[1]-1,p[2])==0:
			_fail("Camp actor post is not on clear physical ground")
			return false
	if not world.set_edit_xyz(x+5,y,z+5,0) or world.voxel_at_xyz(x+5,y,z+5)!=0:
		_fail("Procedural camp wall is not editable")
		return false
	var regenerated=world_script.new(64012,data_script.UNDERGROUND_PROFILE)
	regenerated.terrain.camps_enabled=true
	if not regenerated.voxels.load_edits(world.voxels.serialise_edits()) or regenerated.terrain.camp_at(x,z)!=camp or regenerated.voxel_at_xyz(x+5,y,z+5)!=0:
		_fail("Camp baseline or player wall edit failed to regenerate")
		return false
	var far:Dictionary={}
	for region:Array in [[-7812499999,7812500001],[-7812499998,7812500006]]:
		far=source.camp_plan_at(region[0],region[1])
		if not far.is_empty(): break
	if far.is_empty() or absi(far.cell[0])<100000000000 or absi(far.cell[2])<100000000000 or source.camp_at(far.cell[0],far.cell[2])!=far:
		_fail("Far signed camp identity did not regenerate")
		return false
	if source._camp_plans.size()>64:
		_fail("Camp planning cache exceeded its resident bound")
		return false
	print("CLASSIC REPEATABLE EDITABLE GOBLIN CAMPS PASS")
	return true

# Small synthetic geography exercises the exact live incremental planner
# without depending on which randomly seeded portal pair happens to exist.
class TrailFixtureGame extends RefCounted:
	var prop_placement=preload("res://scripts/world/prop_placement.gd").new()
	var map_service:Node=null

class TrailFixtureWorld extends RefCounted:
	var game:=TrailFixtureGame.new()
	var source=preload("res://scripts/world/expansion_terrain_data.gd").new()
	func contains(_x:float,_z:float)->bool: return true
	func mainland_gate_site(_region:Vector2i)->Vector3: return Vector3.INF
	func surface_y_at(x:float,z:float)->float:
		if int(x)==-598 and int(z)!=-597: return -5.0
		if int(x)==-595 and int(z)!=-597: return 4.0
		return 0.0

func _check_mainland_trails()->bool:
	var trail=preload("res://scripts/world/mainland_trails.gd").new()
	trail.world=TrailFixtureWorld.new()
	var region:=Vector2i(-10,-10)
	trail.regions[region]={"roads":{},"pairs":[]}
	var a:=Vector2i(-602,-600)
	var b:=Vector2i(-592,-600)
	trail._start(region,[a,b])
	for i:int in range(300):
		if trail.job.is_empty(): break
		trail._advance()
	var valid:bool=trail.roads.has(a) and trail.roads.has(b) and trail.roads.has(Vector2i(-598,-597)) and trail.roads.has(Vector2i(-595,-597))
	for p:Vector2i in trail.roads:
		if int(trail.world.surface_y_at(p.x,p.y))!=0: valid=false
	var original:Dictionary=trail.roads.duplicate()
	# A loaded tree may reserve the only dry opening. Route generation
	# must still produce the same seed-owned trail after an unload/reload.
	trail.world.game.prop_placement.reserve(Vector3(-597.5,0,-596.5),2.0)
	trail.roads.clear()
	trail.regions[region].roads.clear()
	trail._start(region,[a,b])
	for i:int in range(300):
		if trail.job.is_empty(): break
		trail._advance()
	valid=valid and trail.roads==original
	trail.free()
	if not valid:
		_fail("Mainland trail did not route through dry walkable openings deterministically")
		return false
	print("CLASSIC MAINLAND TRAIL ROUTING PASS")
	return true

func _start()->void:
	if not _check_mainland_trails(): return
	if not _check_procedural_camps(): return
	if not _check_logical_world_origin(): return
	if not _check_original_archipelago_geometry(): return
	if not _check_archipelago_mainland_blend(): return
	if not _check_resource_ecology(): return
	if not _check_coastal_flood(): return
	if not _check_castle_storage_contract(): return
	if not _check_field_harvest_and_footprints(): return
	if not _check_placement_clearance(): return
	if not _check_macro_geology(): return
	if not _check_orbit_cutaway(): return
	if not _check_connected_room(): return
	if change_scene_to_file("res://scenes/ui/native_outpost_title.tscn")!=OK:
		_fail("Title unavailable")

func _fail(message:String)->void:
	push_error("CLASSIC RESTORATION FAIL: "+message)
	quit(1)

func _physics_process(delta:float)->bool:
	elapsed+=delta
	if elapsed>180.0:
		_fail("Timeout phase "+str(phase))
		return false
	if current_scene==null:
		return false
	match phase:
		0:
			if current_scene.name!="NativeOutpostTitle":
				_fail("Wrong initial title")
				return false
			var play_button:Button=current_scene._canvas.get_node_or_null("PlayButton")
			if not is_instance_valid(play_button) or not play_button.is_visible_in_tree() or play_button.disabled:
				_fail("Original Play button unavailable")
				return false
			current_scene.call("_open_adventure_panel",true)
			for button:Button in current_scene._adventure_panel.find_children("*","Button",true,false):
				if button.text.begins_with("NATIVE TERRAIN") and button.visible:
					_fail("Standalone voxel demo exposed in player title")
					return false
			current_scene._adventure_panel.hide()
			current_scene._adventure_dim.hide()
			phase=1
			play_button.pressed.emit()
			print("CLASSIC ORIGINAL PLAY BUTTON PASS")
		1:
			if current_scene.scene_file_path=="res://scenes/ui/world_loading.tscn":
				saw_loading=true
				return false
			if current_scene.scene_file_path!="res://scenes/main.tscn":
				return false
			if not saw_loading or not root.has_meta("outpost_classic_restoration") or root.has_meta("outpost_native_unified"):
				_fail("Classic loading or mode boundary missing")
				return false
			var world:=current_scene
			if OS.get_environment("OUTPOST_CAPTURE_RESTORATION")=="1" and DisplayServer.get_name()!="headless":
				var capture:=root.get_texture().get_image()
				if capture==null or capture.save_png("user://classic-restoration-play.png")!=OK:
					_fail("Could not capture the visible RPG after Play")
					return false
			if not is_instance_valid(world.get("hero")) or not is_instance_valid(world.get("terrain_surface")) or not is_instance_valid(world.get("menu")) or not is_instance_valid(world.get_node_or_null("Dungeons")):
				_fail("Original RPG components missing")
				return false
			var intro_world:Variant=world.terrain_surface.continental_world
			if intro_world.pending_teleport.is_finite(): return false
			if OS.get_environment("OUTPOST_WASHED_ASHORE")!="0":
				var shore:Vector3=world.washed_ashore_site()
				if not world.washed_ashore_pending or intro_world.hero_world_position().distance_to(shore)>2.0:
					_fail("First Play did not start the original washed-ashore adventure")
					return false
				print("CLASSIC FIRST PLAY BEACH INTRO PASS")
				# Subsequent restoration fixtures begin at the established
				# starter camp. Complete the intro using its actual quest gate.
				if world._complete_washed_ashore():
					_fail("Beach start completed the quest before discovering Outpost")
					return false
				world.hero.global_position=Vector3(0,0.35,0)
				if not world._complete_washed_ashore() or world.washed_ashore_pending:
					_fail("Castle arrival did not complete and save the actual quest")
					return false
				print("CLASSIC FIND OUTPOST QUEST PASS")
			var portal_biome: Node = world.terrain_surface
			var gate_count: int = 0
			for x in range(-portal_biome.map_half, portal_biome.map_half, portal_biome.CHUNK_SIZE):
				for z in range(-portal_biome.map_half, portal_biome.map_half, portal_biome.CHUNK_SIZE):
					var site: Vector3 = portal_biome.streamed_portal_site(x,z)
					if not site.is_finite():
						continue
					gate_count += 1
					var manager:Node=world.get_node("Dungeons")
					var key:String="fields_%d_%d"%[x,z]
					var already_registered:bool=manager.chunks.has(key)
					portal_biome._register_streamed_portal(x,z)
					var gate:Node3D=manager.entrances.get(key+":0")
					if not is_instance_valid(gate) or not gate.get_meta("oval_portal",false) or not gate.global_position.is_equal_approx(site):
						_fail("Old home island did not receive the new oval gate")
						return false
					if not already_registered: portal_biome._unregister_streamed_portal(Vector2i(x,z))

					if site != portal_biome.streamed_portal_site(x,z) or maxf(absf(site.x),absf(site.z)) < 32.0:
						_fail("Streamed portal placement is not deterministic or outside camp")
						return false
					for dx in range(-3,3):
						for dz in range(-2,2):
							if absf(portal_biome._tile_height(floori(site.x)+dx,floori(site.z)+dz)+0.055-site.y) > 0.08:
								_fail("Streamed portal is not supported by a level foundation")
								return false
			if gate_count == 0:
				_fail("No discoverable home island portal sites")
				return false
			for id in world.get_node("Dungeons").entrances:
				if str(id).begins_with("preview_"):
					_fail("Restored adventure spawned a fixed test-arena portal")
					return false
			var adventure: Button = world.hud.root.get_node_or_null("AdventureModeButton") as Button
			if not is_instance_valid(adventure):
				_fail("Missing direct return to adventure mode")
				return false
			world.building.set_enabled(true)
			adventure.pressed.emit()
			if world.building.enabled:
				_fail("Adventure mode did not restore ordinary movement inputs")
				return false
			print("CLASSIC SURFACE PORTALS AND ADVENTURE MODE CONTRACT PASS")
			var mainland:Variant=world.terrain_surface.get("continental_world")
			if not world.continuous_world_enabled or not is_instance_valid(mainland) or not mainland.initialized or mainland.source.underground_site==null or not is_instance_valid(mainland.lod_bridge) or not world.experimental_building_enabled:
				_fail("Original continental streamer, cities, distant terrain or construction missing")
				return false
			if mainland.half_extent!=32768 or world.terrain_surface.map_world_half!=32768 or mainland.lod_bridge.lod.half_extent!=32768:
				_fail("Expanded world, map and LOD disagree")
				return false
			if not mainland.contains(3072.0,-3072.0) or not mainland.contains(4096.0,0.0) or not mainland.contains(-16384.0,16384.0) or mainland.contains(32768.0,0.0) or mainland.contains(0.0,0.0):
				_fail("Expanded bounds or protected home regression")
				return false
			if mainland.map_cell_at(3072,-3072).is_empty() or not world.map_service.inside(Vector3(3072,0,-3072)):
				_fail("Expanded map sampling failed")
				return false
			var lod_script=preload("res://scripts/world/distant_terrain_lod.gd")
			var far_tiles:Dictionary=lod_script.plan(Vector2i(192,-192),{},5,4096)
			if far_tiles.is_empty() or far_tiles.size()>lod_script.MAX_TILES or not lod_script.plan(Vector2i(192,-192),{},5).is_empty():
				_fail("Expanded LOD plan or bounded legacy plan regression")
				return false
			if mainland.stream.MAX_VISIBLE!=32 or not mainland.lod_bridge.reserve_site("expansion_test",Rect2i(3072,-3072,32,32)):
				_fail("Stream budget or distant site reservation regression")
				return false
			mainland.lod_bridge.release_site("expansion_test")
			if mainland.queue_teleport(Vector3(32768,10,0)):
				_fail("Out-of-bounds teleport accepted")
				return false
			var high_tiles:Dictionary=lod_script.plan(Vector2i(192,-192),{},7,4096,7)
			if high_tiles.size()!=216 or not mainland.lod_bridge.set_distance_preset("High",false) or mainland.lod_bridge.lod.visual_radius()!=7:
				_fail("High distance planning or preset failed")
				return false
			if not mainland.lod_bridge.set_distance_preset("Low",false) or mainland.lod_bridge.lod.visual_radius()!=4 or not mainland.lod_bridge.set_distance_preset("Medium",false) or mainland.lod_bridge.lod.visual_radius()!=6:
				_fail("Low/medium distance setting failed")
				return false
			var harvest=preload("res://scripts/world/continental_harvest_state.gd")
			var fixture={"natural:3074:-3070":{"hits":1,"active":true,"until":0}}
			var packed:Dictionary=harvest.pack(fixture,64012,mainland.source.profile,0,100,4096)
			var loaded:Dictionary=harvest.unpack(packed,64012,mainland.source.profile,0,100,4096)
			if not loaded.get("ok",false) or not loaded.history.has("natural:3074:-3070"):
				_fail("Expanded harvest state lost")
				return false
			# Same generator and bounded local LOD at distant coordinates.
			var far_point:=Vector2i(16400,-16400)
			if not world.map_service.inside(Vector3(far_point.x,0,far_point.y)) or mainland.map_cell_at(far_point.x,far_point.y).is_empty():
				_fail("Map cannot sample beyond former world boundary")
				return false
			var far_source=preload("res://scripts/world/expansion_terrain_data.gd").new(64012,mainland.source.profile)
			far_source.legacy_ocean_half=mainland.source.legacy_ocean_half
			if far_source.column(far_point.x,far_point.y)!=mainland.source.column(far_point.x,far_point.y):
				_fail("Distant generation differs across source instances")
				return false
			# Same exact mainland height cache, without a 32-bit address alias.
			var exact_x:int=1000000000000
			var exact_z:int=-1000000000000
			for sample_x:int in [exact_x,exact_x+4294967296]:
				if mainland.surface_cell_y_at(sample_x,exact_z)!=float(mainland.source.column(sample_x,exact_z).height) or not mainland._surface_cache.has("%d:%d"%[sample_x,exact_z]):
					_fail("Mainland exact height cache lost a far logical address")
					return false
			print("CLASSIC EXACT MAINLAND HEIGHT CACHE PASS")
			var remote_tiles:Dictionary=lod_script.plan(Vector2i(1025,-1025),{},5,32768)
			if remote_tiles.is_empty() or remote_tiles.size()>lod_script.MAX_TILES:
				_fail("Distant LOD exceeds local streaming budget")
				return false
			var remote_history={"natural:16402:-16402":{"hits":1,"active":true,"until":0}}
			var remote_packed:Dictionary=harvest.pack(remote_history,64012,mainland.source.profile,0,100,32768)
			var remote_loaded:Dictionary=harvest.unpack(remote_packed,64012,mainland.source.profile,0,100,32768)
			if not remote_loaded.get("ok",false) or not remote_loaded.history.has("natural:16402:-16402"):
				_fail("Distant resource save rejected")
				return false
			print("CLASSIC EXTENDED PROCEDURAL WORLD PASS")
			# Independent synchronous visual-only fixture: no physics or worker.
			var fixture_lod:Node3D=lod_script.new()
			root.add_child(fixture_lod)
			if not fixture_lod.configure(64012,mainland.source.profile):
				fixture_lod.free()
				_fail("LOD handoff fixture configuration failed")
				return false
			var empty_columns:Array[Vector2i]=[]
			fixture_lod.tick(Vector3(400,0,400),empty_columns)
			if fixture_lod._nodes.is_empty():
				fixture_lod.free()
				_fail("LOD handoff fixture failed to publish a proxy")
				return false
			var tile:Vector2i=fixture_lod._nodes.keys()[0]
			var requested:Array[Vector2i]=[tile]
			var previous:Node3D=fixture_lod._nodes[tile]
			fixture_lod.tick(Vector3(400,0,400),requested,true,false,{},empty_columns,null,{tile:true})
			var retained:bool=fixture_lod._nodes.get(tile)==previous
			fixture_lod.retire_column(tile)
			var retired:bool=not fixture_lod._nodes.has(tile)
			fixture_lod.free()
			if not retained or not retired:
				_fail("LOD proxy was removed early or survived publication")
				return false
			print("CLASSIC EXPANDED WORLD BOUNDS PASS")
			var islands:Node=world.terrain_surface.archipelago
			if not is_instance_valid(islands) or islands.mine==null or islands.mine_load_failed or islands.terrain.islands.size()!=6 or mainland.contains(172,62) or mainland.contains(18,232) or mainland.contains(-200,-58) or not mainland.contains(640,708):
				_fail("Legacy island/mine ownership not restored or city overwritten")
				return false
			# Codex geography is the reference, not the lab map. The three
			# original island centers/radii survive the expanded population.
			var original_centers:Array[Vector2i]=[Vector2i(172,62),Vector2i(-200,-58),Vector2i(18,232)]
			var original_radii:Array[float]=[36.0,44.0,46.0]
			for i:int in range(3):
				if islands.terrain.islands[i].center!=original_centers[i] or not is_equal_approx(float(islands.terrain.islands[i].radius),original_radii[i]):
					_fail("Original Codex archipelago moved")
					return false
			if OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION")=="1":
				var mine_end:Vector3=islands.terrain.caves.chests[0]
				var mine_key:Vector2i=islands._cell_at(mine_end)
				var members:Array=islands._build_chunk_geometry(mine_key,islands.terrain)
				var native_body:StaticBody3D
				for member:Node in members:
					if member is StaticBody3D: native_body=member
				var native_ok:bool=is_instance_valid(native_body) and bool(native_body.get_meta("voxel_tools_collision",false)) and native_body.has_meta("island_roof_shape_index")
				if native_ok:
					var roof:int=int(native_body.get_meta("island_roof_shape_index"))
					native_ok=roof>=0 and roof<native_body.get_child_count()
				for member:Node in members: member.free()
				if not native_ok:
					_fail("Physical Goblin mine did not use native occupancy collision with original roof picking")
					return false
				print("CLASSIC NATIVE GOBLIN MINE COLLISION PASS")
			var biome:Node=world.terrain_surface
			if not is_instance_valid(biome._distant_ocean) or biome.ocean_mask_half!=384 or biome._island_ocean_mask!=null or biome.ocean_water_rects.is_empty():
				_fail("Exact texture-free restored ocean horizon missing")
				return false
			var mask_script=preload("res://scripts/world/island_ocean_mask.gd")
			var dry:PackedByteArray=mask_script.sample(islands.terrain,384,biome.SEA_LEVEL)
			var coverage:=PackedByteArray()
			coverage.resize(768*768)
			coverage.fill(0)
			for rect:Rect2i in biome.ocean_water_rects:
				if not Rect2i(-384,-384,768,768).encloses(rect):
					_fail("Ocean geometry escapes reserved sea")
					return false
				for z in range(rect.position.y,rect.end.y):
					for x in range(rect.position.x,rect.end.x):
						var i: int=(z+384)*768+x+384
						if coverage[i]!=0:
							_fail("Ocean rectangles overlap")
							return false
						coverage[i]=1
			for z in range(-384,384):
				for x in range(-384,384):
					var i:int=(z+384)*768+x+384
					var expected:bool=dry[i]==0 and not Rect2i(-96,-96,192,192).has_point(Vector2i(x,z))
					if (coverage[i]!=0)!=expected:
						_fail("Water coverage differs from original island mask")
						return false
			if biome._distant_ocean.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()!=biome.ocean_water_rects.size()*6 or biome._water_material().get_shader_parameter("island_land_mask_enabled")!=false:
				_fail("Ocean horizon mesh or shader state mismatch")
				return false
			print("CLASSIC EXACT OCEAN GEOMETRY PASS")
			# Each original remote island has a deterministic, dry dungeon
			# entrance independent of the physical cave/mine registry.
			for index:int in range(islands.terrain.islands.size()):
				var gate:Vector3=islands.terrain.portal_site(index)
				if not gate.is_finite() or gate!=islands.terrain.portal_site(index):
					_fail("Missing stable remote island portal: "+str(index))
					return false
				var gate_x:int=floori(gate.x)
				var gate_z:int=floori(gate.z)
				for dx:int in range(-1,2):
					for dz:int in range(-1,2):
						if absf(float(islands.terrain.height_at(gate_x+dx,gate_z+dz))+0.055-gate.y)>0.08 or islands.terrain.caves.has_cave(gate_x+dx,gate_z+dz):
							_fail("Remote portal footprint crosses an unsupported or cave cell")
							return false
				var gate_key:Vector2i=islands._cell_at(gate)
				var dungeon_manager:Node=world.get_node("Dungeons")
				var gate_id:String=islands._remote_portal_key(index)
				# Exercise the stream registration contract without teleporting
				# the player or forcing a distant chunk into the physics window.
				islands._sync_remote_portal(gate_key,true)
				if not dungeon_manager.entrances.has(gate_id+":0") or not dungeon_manager.entrances[gate_id+":0"].get_meta("oval_portal",false):
					_fail("Remote portal not registered by its owning chunk")
					return false
				islands._sync_remote_portal(gate_key,false)
				if dungeon_manager.entrances.has(gate_id+":0"):
					_fail("Remote portal survived chunk retirement")
					return false
			print("CLASSIC REMOTE ISLAND PORTAL CONTRACT PASS")
			# Use the real harvest factory on the restored remote island.
			# Do not build geometry in this unit-style contract; actual
			# streamed collision, tap routing and visuals remain device gates.
			var resource_groups:Array=[]
			var island_center:Vector2i=islands.terrain.islands[0].center
			var resource_count:int=0
			for dx:int in [-12,0,12]:
				for dz:int in [-12,0,12]:
					var key:Vector2i=islands._cell_at(Vector3(island_center.x+dx,0,island_center.y+dz))
					islands._populate_surface_resources(key,world,resource_groups)
			for group:Node3D in resource_groups:
				for node:Node3D in group.get_children():
					if not node.is_in_group("resources") or node.get_script().resource_path!="res://scripts/resource_node.gd":
						_fail("Remote island did not reuse original resource gameplay")
						return false
					var at:Vector3=node.global_position
					if node.kind!="shrimp" and absf(at.y-islands.terrain.height_at(floori(at.x),floori(at.z))-0.055)>0.08:
						_fail("Remote island resource not grounded at actual island height")
						return false
					resource_count+=1
				group.free()
			if resource_count==0:
				_fail("No original gathering resources on remote island")
				return false
			print("CLASSIC REMOTE ISLAND RESOURCE CONTRACT PASS")

			var path_planner=preload("res://scripts/world/intentional_island_paths.gd")
			islands.terrain.plan_trails(0)
			var mine_route:Array=islands.terrain.planned_routes.get("island_0_cave",[])
			if mine_route.size()<2 or mine_route.back()!=Vector2i(floori(islands.mine.entrance.x),floori(islands.mine.entrance.z)):
				_fail("No intentional route to original Goblin mine")
				return false
			for i in range(1,mine_route.size()):
				var a:Vector2i=mine_route[i-1]
				var b:Vector2i=mine_route[i]
				if absi(a.x-b.x)+absi(a.y-b.y)!=1 or absi(path_planner.surface_floor(islands.terrain,a)-path_planner.surface_floor(islands.terrain,b))>1:
					_fail("Intentional mine route crosses an unsafe step")
					return false
			if islands.terrain.caves.natural==null:
				_fail("Original natural cave and sinkhole were not enabled")
				return false
			var natural:Variant=islands.terrain.caves.natural
			var shaft_open:=false
			for cell:Vector2i in natural.shaft:
				var top:int=islands.terrain.height_at(cell.x,cell.y)
				if not islands.terrain.is_solid(cell.x,top-1,cell.y): shaft_open=true
			if not shaft_open:
				_fail("Natural cave shaft never intersects surface occupancy")
				return false
			print("CLASSIC INTENTIONAL CAVE ROUTE PASS")
			print("CLASSIC ARCHIPELAGO AND OCEAN PASS")
			var hud:Node=world.get("hud")
			if not is_instance_valid(hud) or hud.get_script().resource_path!="res://scripts/hud.gd":
				_fail("Original HUD was not mounted")
				return false
			# Keep the original mobile radial HUD and exercise explicit focus
			# through the actual RPG, not a separate prototype controller.
			var was_desktop:bool=world.controls.desktop
			world.controls.set_desktop(false)
			if hud.desktop_mode or hud.smart_button.get_global_rect().get_center().x<world.get_viewport().get_visible_rect().size.x*0.75:
				_fail("Mobile Interact did not retain its original right-side radial location")
				return false
			# Exercise the actual original movement touch handler, not just
			# the presence of a decorative stick on the left.
			var old_floating:bool=hud.floating_joystick_enabled
			var old_adaptive:bool=hud.adaptive_joystick_enabled
			var old_sticky:bool=hud.sticky_movement_enabled
			hud.floating_joystick_enabled=false
			hud.adaptive_joystick_enabled=false
			hud.sticky_movement_enabled=false
			hud._reset_touch()
			hud._position_stick()
			var stick_center:Vector2=hud.joystick.get_global_rect().get_center()
			var viewport_size:Vector2=world.get_viewport().get_visible_rect().size
			if not hud.joystick.is_visible_in_tree() or stick_center.x>=viewport_size.x*0.35 or stick_center.y<=viewport_size.y*0.5:
				_fail("Original fixed movement joystick lost its lower-left location")
				return false
			var stick_down:=InputEventScreenTouch.new()
			stick_down.index=0
			stick_down.position=stick_center
			stick_down.pressed=true
			hud._input(stick_down)
			var stick_drag:=InputEventScreenDrag.new()
			stick_drag.index=0
			stick_drag.position=stick_center+Vector2(hud.joystick.size.x*0.25,0)
			hud._input(stick_drag)
			if hud.finger!=0 or hud.move_vector.x<=0.2 or absf(hud.move_vector.y)>0.02:
				_fail("Original joystick drag did not generate movement input")
				return false
			var stick_up:=InputEventScreenTouch.new()
			stick_up.index=0
			stick_up.position=stick_drag.position
			stick_up.pressed=false
			hud._input(stick_up)
			if hud.finger!=-1 or not hud.move_vector.is_zero_approx():
				_fail("Original joystick release left movement stuck")
				return false
			hud.floating_joystick_enabled=old_floating
			hud.adaptive_joystick_enabled=old_adaptive
			hud.sticky_movement_enabled=old_sticky
			hud._reset_touch()
			hud._position_stick()
			print("CLASSIC ORIGINAL MOVEMENT JOYSTICK PASS")
			# The mobile wallet must use the approved unframed pixel icons,
			# not the old dark strip or a second native-lab HUD.
			if not hud.wallet_frame.get_theme_stylebox("panel") is StyleBoxEmpty or hud.wallet_frame.mouse_filter!=Control.MOUSE_FILTER_IGNORE or not hud.wallet_collapse.visible or hud.wallet_collapse.disabled or not hud.wallet_open or hud.wallet_collapse.text!="<":
				_fail("Original mobile transparent currency backing or expanded toggle regressed")
				return false
			for currency:String in ["gold","silver","copper","gems"]:
				var number:Label=hud.wallet_currency_rows[currency]
				var icon:TextureRect=hud.wallet_currency_icons[currency]
				if not number.is_visible_in_tree() or not icon.is_visible_in_tree() or icon.texture==null or number.mouse_filter!=Control.MOUSE_FILTER_IGNORE or icon.mouse_filter!=Control.MOUSE_FILTER_IGNORE:
					_fail("Missing original mobile currency: "+currency)
					return false
			print("CLASSIC TRANSPARENT MOBILE WALLET PASS")
			var chosen_resource:Node3D
			for resource:Node3D in get_nodes_in_group("resources"):
				if resource.kind=="wood" and world.target_available(resource) and resource.global_position.distance_to(world.hero.global_position)<32.0:
					chosen_resource=resource
					break
			if not is_instance_valid(chosen_resource) or not world.set_interaction_focus(chosen_resource):
				_fail("Original harvestable tree cannot be explicitly focused")
				return false
			if world.smart_context().kind!="gather" or world.smart_context().icon!="axe" or world.focus_target!=null:
				_fail("Explicit resource focus did not override automatic combat context")
				return false
			var original_at:Vector3=world.hero.global_position
			world.hero.global_position=chosen_resource.global_position+Vector3(0,0,1.8)
			var old_hits:int=chosen_resource.hits_left
			world.gather_delay=0.0
			world.smart_interact()
			if chosen_resource.hits_left!=old_hits-1:
				_fail("Multi-interact ignored the selected original tree")
				return false
			world.controls.navigating=true
			world.controls.target=chosen_resource
			world.controls.route_age=2.0
			if not world.controls.approach(chosen_resource) or not is_equal_approx(world.controls.route_age,2.0):
				_fail("Repeated focused Interact reset active movement route")
				return false
			world.controls.cancel()
			world.clear_interaction_focus()
			world.hero.global_position=original_at
			world.controls.set_desktop(was_desktop)
			print("CLASSIC MOBILE HUD AND EXPLICIT RESOURCE FOCUS PASS")
			world.hero._update_oxygen(3.0,true)
			if not is_equal_approx(world.hero.oxygen,17.0) or not is_instance_valid(hud.oxygen_label) or not hud.oxygen_label.visible:
				_fail("Submerged oxygen indicator or consumption failed")
				return false
			world.hero._update_oxygen(4.0,false)
			if not is_equal_approx(world.hero.oxygen,20.0) or hud.oxygen_label.visible:
				_fail("Surface oxygen recovery failed")
				return false
			print("CLASSIC OXYGEN HUD CONTRACT PASS")
			var castle:Node3D=world.get("starter_castle")
			if not is_instance_valid(castle) or castle.walls.size()<40 or not is_instance_valid(castle.get_node_or_null("CastleBattlements")) or not is_instance_valid(castle.get_node_or_null("CastleCollision")):
				_fail("Demo castle not restored")
				return false
			for gate:Vector2 in [Vector2(-12.5,0.5),Vector2(13.5,1.0),Vector2(0.5,-9.5),Vector2(0.5,10.5)]:
				if castle.blocks_navigation(gate):
					_fail("Original path gate obstructed")
					return false
			if not castle.blocks_navigation(Vector2(13.5,6.5)):
				_fail("Castle wall is not a navigation obstacle")
				return false
			# Gardening uses the original crafting station and bag, not a parallel inventory.
			if not world.stations.has("gardening") or not world.station_positions.has("gardening"):
				_fail("Gardening Bench missing from restored castle")
				return false
			for item:String in ["hoe","berry_seeds","herb_seeds"]:
				var recipe:Dictionary=world._recipe_by_id(item)
				if recipe.get("station","")!="gardening" or recipe.get("result","")!=item or item not in world.menu.item_ids:
					_fail("Gardening recipe or bag registration missing: "+item)
					return false
				var item_icon:TextureRect=world.menu._icon(item)
				var icon_valid:bool=item_icon.texture!=null and item_icon.texture.resource_path=="res://assets/icons/"+item+".svg"
				item_icon.free()
				if not icon_valid or world.menu._bag_type(item)!=("EQUIPMENT" if item=="hoe" else "MATERIAL"):
					_fail("Gardening bag icon or filter missing: "+item)
					return false
			var terrain_art=preload("res://scripts/voxel/greedy_mesher.gd")
			var garden_texture:Texture2D=terrain_art.material().get_shader_parameter("gardening_texture") as Texture2D
			if garden_texture==null or garden_texture.get_size()!=Vector2(32,32):
				_fail("Cultivated soil atlas missing or incorrect size")
				return false
			for art_tile:int in [5,16,19,20,21,22,23]:
				var soil_mesh:=SurfaceTool.new()
				soil_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
				terrain_art.tiled_quad(soil_mesh,Vector3.ZERO,Vector3.BACK,Vector3(1,0,1),Vector3.RIGHT,art_tile,"top")
				var soil_arrays:Array=soil_mesh.commit().surface_get_arrays(0)
				var soil_uvs:PackedVector2Array=soil_arrays[Mesh.ARRAY_TEX_UV2]
				if soil_uvs.size()!=6 or int(soil_uvs[0].x)!=art_tile:
					_fail("Terrain art art_tile ID not preserved: "+str(art_tile))
					return false
			var trees=preload("res://scripts/voxel/foliage_renderer.gd")
			var tree_art:StandardMaterial3D=trees.material()
			var tree_image:Image=tree_art.albedo_texture.get_image()
			if tree_image==null or tree_image.get_size()!=Vector2i(80,60) or tree_art.transparency!=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				_fail("Cutout tree atlas or alpha scissor missing")
				return false
			var holes:int=0
			var solid:int=0
			for y:int in range(22,38):
				for x:int in range(2,18):
					if tree_image.get_pixel(x,y).a<0.5: holes+=1
					else: solid+=1
			if holes==0 or solid==0 or tree_image.get_pixel(2,2).a<0.99 or tree_image.get_pixel(69,49).a<0.99:
				_fail("Leaf holes or opaque log art missing")
				return false
			var water_art:ShaderMaterial=world.terrain_surface._water_material()
			if water_art.shader == null or not water_art.shader.code.contains("ocean_shallow") or water_art.shader.code.contains("ALPHA ="):
				_fail("Original opaque shallow-water shader is missing")
				return false
			print("CLASSIC CUTOUT FOLIAGE AND WATER MATERIAL CONTRACT PASS")
			print("CLASSIC GARDENING STATION AND BAG REGISTRATION PASS")
			var station_path=preload("res://scripts/navigation/crafting_station_path.gd")
			for id:String in world.station_positions:
				var station:Node3D=world.stations.get(id)
				var at:Vector3=world.station_positions[id]
				if not is_instance_valid(station) or not station.global_position.is_equal_approx(at) or castle.blocks_navigation(Vector2(at.x,at.z),1.7):
					_fail("Original crafting station missing or inside masonry: "+id)
					return false
				var route:PackedVector3Array=station_path.plan(Vector3(0,0.35,15),id,world.station_positions,world.terrain_surface)
				if route.is_empty():
					_fail("No route to original crafting station: "+id)
					return false
				for point:Vector3 in route:
					if castle.blocks_navigation(Vector2(point.x,point.z)):
						_fail("Station route crosses castle wall: "+id)
						return false
			var guide:Node3D=world.get_node_or_null("CampGuideNPC")
			if not is_instance_valid(guide) or not is_instance_valid(world.restored_guide_art) or world.restored_guide_art.player!=world.hero or guide.position.x>=0.0 or world.station_positions.campfire.x<=0.0 or absf(guide.position.z-world.station_positions.campfire.z)>0.1:
				_fail("Path-side campfire and modular guide missing")
				return false
			var storage:Node3D=world.castle_storage_chest
			if not is_instance_valid(storage) or not world.castle_excludes_actor(storage.global_position):
				_fail("Protected storage chest missing")
				return false
			world.hero.global_position=storage.global_position+Vector3(0,0.3,1.5)
			world.inventory["wood"]=4
			world.interact_target(storage)
			if not world.menu.visible or not world.menu.inventory_window.castle_storage_mode:
				_fail("Chest interaction did not open real inventory storage")
				return false
			if world.castle_storage_transfer("wood",4,true)!=4 or int(world.inventory.wood)!=0:
				_fail("Live chest deposit failed")
				return false
			if world.castle_storage_transfer("wood",2,false)!=2 or int(world.castle_storage.wood)!=2:
				_fail("Live chest withdrawal failed")
				return false
			world.menu.close_page()
			print("CLASSIC STARTER CASTLE PASS")
			var arrival:Vector3=world.washed_ashore_site()
			if not arrival.is_finite() or arrival.y<=world.terrain_surface.SEA_LEVEL or arrival.z<28.0 or world.castle_excludes_actor(arrival):
				_fail("Washed ashore preview has no dry original-island start outside the castle")
				return false
			print("CLASSIC WASHED ASHORE SITE PASS")
			var diorama:Node=world.world_map
			if not world.diorama_map_enabled or diorama.get_script().resource_path!="res://scripts/ui/world_map.gd" or not diorama.open_map():
				_fail("Original tilted Diorama unavailable")
				return false
			if absf(diorama.map_camera.position.x-diorama.focus.x)<1.0 or diorama.underground_panel.visible or diorama.uncharted.island_count!=6:
				_fail("Surface map is flat, has stale underground overlay, or lost island silhouettes")
				return false
			world.map_service.observe_player()
			var discovered_before:int=world.map_service.discovered.size()
			diorama.pan(Vector2(100,100))
			diorama.zoom_by(0.8)
			if world.map_service.discovered.size()!=discovered_before:
				_fail("Map camera revealed unexplored terrain")
				return false
			diorama.close_map()
			if diorama.is_open() or diorama.underground_panel.visible:
				_fail("Map did not return to original controls")
				return false
			var survey=world.map_service.underground_map
			survey.record_visited(Vector3i(600,-9,700))
			survey.record_visited(Vector3i(601,-8,700))
			survey.record_visited(Vector3i(-700,-8,-700))
			var local:Array=survey.nearby_cells(Vector3i(600,-9,700),14,600)
			if local.size()!=2 or local.back()!=Vector3i(600,-9,700):
				_fail("Explored passage index lost stair depth or included remote passages")
				return false
			print("CLASSIC REAL DIORAMA AND EXPLORED PASSAGES PASS")

			var building:Node3D=world.building
			building.set_enabled(true)
			building.selected_item="wood"
			world.inventory["wood"]=2
			if building.can_place(Vector3i(2,0,2)) or not building._castle_protected(Vector3i(2,30,2)) or not building._castle_protected(Vector3i(2,-20,2)):
				_fail("Castle protection can be bypassed")
				return false
			for creature in get_nodes_in_group("enemies"):
				if creature is Node3D and world.castle_excludes_actor(creature.global_position):
					_fail("Creature inside restored starter castle")
					return false
			var gate_registry:Node=world.get_node("Dungeons")
			gate_registry.register_chunk("protected_hub_regression",Rect2(-10,-10,20,20),0,[Vector3.ZERO],true)
			gate_registry.register_chunk("preview_regression",Rect2(-10,-10,20,20),0,[Vector3.ZERO],true)
			if gate_registry.entrances.has("protected_hub_regression:0") or gate_registry.entrances.has("preview_regression:0"):
				_fail("Portal registry accepted a forbidden hub or preview gate")
				return false
			print("CLASSIC PROTECTED PORTAL REGISTRY PASS")
			for gate_node in world.get_node("Dungeons").entrances.values():
				if is_instance_valid(gate_node) and world.castle_excludes_actor(gate_node.global_position):
					_fail("Portal inside restored starter castle")
					return false
			world.hero.global_position=Vector3(0.5,0.35,16.5)
			world.hero.swimming=true
			if building.can_place(Vector3i(0,1,18)):
				_fail("Construction accepted while swimming")
				return false
			world.hero.swimming=false

			world.inventory["wood"]=0
			var chosen:=Vector3i.ZERO
			var found:=false
			for x in range(-4,5):
				for z in range(13,21):
					var cell:=Vector3i(x,0,z)
					if building.can_place(cell):
						_fail("Construction accepted missing inventory")
						return false
					world.inventory["wood"]=2
					if building.can_place(cell):
						chosen=cell
						found=true
						break
					world.inventory["wood"]=0
				if found: break
			if not found:
				_fail("No legal placement near starting hero")
				return false
			building.preview_cell=chosen
			building.preview_valid=true
			building.preview_support=weakref(world.get_node("Terrain"))
			if not building.place_preview() or int(world.inventory.wood)!=1 or not building.blocks.has(chosen):
				_fail("Inventory-backed placement failed")
				return false
			var placed_art:MeshInstance3D=building.blocks[chosen].get_node_or_null("VisibleBlock") as MeshInstance3D
			if not is_instance_valid(placed_art) or placed_art.material_override!=preload("res://scripts/voxel/voxel_palette.gd").get_material():
				_fail("Placed wood does not use original pixel atlas")
				return false
			if not building.break_cell(chosen) or building.blocks.has(chosen) or int(world.inventory.wood)!=1 or building.drops.stacks.size()!=1:
				_fail("Break failed or instantly granted inventory")
				return false
			var drop_at:Vector3=building.drops.stacks[0].at
			if not building.drops.add_drop("wood",drop_at,2) or building.drops.stacks.size()!=1 or int(building.drops.stacks[0].amount)!=3:
				_fail("Identical drops did not merge exactly")
				return false
			if not building.drops.add_drop("stone",drop_at,1) or building.drops.stacks.size()!=2:
				_fail("Different materials merged")
				return false
			expected_wood=1
			expected_drop_count=4
			phase=2
			world.call("save_and_return_to_title")
		2:
			if current_scene.name!="NativeOutpostTitle":
				return false
			if root.has_meta("outpost_classic_restoration") or not current_scene.call("_has_valid_save"):
				_fail("Classic return/save boundary failed")
				return false
			var saved:=preload("res://scripts/world/continental_progress.gd").load_progress("user://outpost_restored_archipelago_progress_v1.json")
			var amount:=0
			for row in saved.get("block_drops",[]): amount+=int(row[4])
			if int(saved.get("inventory",{}).get("wood",-1))!=expected_wood or amount!=expected_drop_count or not saved.has("player_voxel_edits") or int(saved.get("castle_storage",{}).get("wood",-1))!=2:
				_fail("Inventory, terrain and drop checkpoint mismatch")
				return false
			# Continue the same saved RPG, not a second voxel-lab game.
			phase=3
			current_scene.call("_begin_continue")
		3:
			if current_scene.scene_file_path!="res://scenes/main.tscn": return false
			var world:=current_scene
			if int(world.castle_storage.get("wood",-1))!=2 or int(world.inventory.get("wood",-1))!=expected_wood or not world.map_service.underground_map.cells.has(Vector3i(600,-9,700)):
				_fail("Real Continue lost castle storage, inventory or explored passages")
				return false
			print("CLASSIC CONTINUE SAME RPG PASS")
			if OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION")!="1" and OS.get_environment("OUTPOST_REGIONAL_SAVES")!="1":
				print("CLASSIC RESTORATION PASS")
				quit(0)
				return false
			var mainland:Variant=world.terrain_surface.continental_world
			# Deterministically find a dry level clearing beyond the archipelago.
			for x:int in range(456,584,8):
				if mainland_test_at.is_finite(): break
				for z:int in range(72,200,8):
					var h:float=mainland.surface_y_at(x,z)
					if h<=0.0 or h>=24.0 or posmod(int(h),16)>12: continue
					if mainland.surface_y_at(x+2,z)!=h or mainland.surface_y_at(x,z+2)!=h: continue
					mainland_test_at=Vector3(x+0.5,h+0.05,z+0.5)
					break
			if not mainland_test_at.is_finite() or not mainland.queue_teleport(mainland_test_at):
				_fail("Could not prepare dry mainland playtest")
				return false
			# A queued destination must not overwrite the last admitted
			# inventory checkpoint or allow Save & Exit before arrival.
			var save_before:String=FileAccess.get_file_as_string(world.save_path)
			if world._save() or FileAccess.get_file_as_string(world.save_path)!=save_before:
				_fail("Pending travel modified the last safe checkpoint")
				return false
			print("CLASSIC PENDING ARRIVAL SAVE PROTECTION PASS")
			var health_before:float=world.hero.health
			var discovered_before:int=world.map_service.discovered.size()
			var inventory_before:Dictionary=world.inventory.duplicate(true)
			if not world.travel_pending() or not world.controls.modal_open() or mainland.arrival_status().is_empty():
				_fail("Travel did not expose actual readiness and block world input")
				return false
			if world.controls.move_to(world.hero.global_position+Vector3.RIGHT) or world.use_weapon_skill(0) or world.use_quick_consumable("potion"):
				_fail("World input accepted a movement or combat action during travel")
				return false
			world.hero.take_hit(5.0,Vector3.ZERO,true)
			world.map_service.observe_player()
			if world.hero.health!=health_before or world.map_service.discovered.size()!=discovered_before or world.inventory!=inventory_before:
				_fail("Travel modified health, inventory or fog before admission")
				return false
			print("CLASSIC TRAVEL INPUT AND MAP GUARD PASS")
			phase=4
		4:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.pending_teleport.is_finite(): return false
			if mainland.hero_world_position().distance_to(mainland_test_at)>2.0:
				_fail("Original RPG actor failed mainland arrival")
				return false
			var section:=preload("res://scripts/world/voxel_section_store.gd").section_of(Vector3i((mainland_test_at-Vector3.UP*0.2).floor()))
			if not mainland.stream.is_physics_ready(section): return false
			var key:String=mainland._key(section)
			var resident:Node3D=mainland.stream.publisher.residents.get(key)
			if not is_instance_valid(resident): return false
			var native_count:int=0
			for body:Node in resident.find_children("*","StaticBody3D",true,false):
				if body.get_meta("voxel_tools_collision",false): native_count+=1
			if OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION")=="1" and native_count!=1:
				_fail("Real RPG mainland ground did not use a single native collider")
				return false
			if not world.hero.is_on_floor(): return false
			if OS.get_environment("OUTPOST_FLOATING_ORIGIN")=="1":
				if not mainland.floating_origin_preview or mainland.current_origin()==[0,0,0] or absf(world.hero.global_position.x)>=320.0 or absf(world.hero.global_position.z)>=320.0:
					_fail("Original actor did not arrive in a shifted local physics frame")
					return false
				if not resident.global_position.is_equal_approx(mainland.scene_position(Vector3(section*16))):
					_fail("Physical terrain used a different origin than the player")
					return false
				print("CLASSIC REAL RPG ORIGIN ARRIVAL PASS")
			var building:Node3D=world.building
			building.set_enabled(true)
			building.selected_item="wood"
			world.inventory["wood"]=2
			native_test_wood=2
			var foot:=Vector3i(mainland_test_at.floor())
			var found:bool=false
			for d:Vector3i in [Vector3i(2,0,0),Vector3i(0,0,2),Vector3i(-2,0,0),Vector3i(0,0,-2)]:
				var cell:Vector3i=foot+d
				var store:Variant=mainland.stream.streamer.world.voxels
				if not mainland.stream.is_physics_ready(preload("res://scripts/world/voxel_section_store.gd").section_of(cell)) or store.voxel_at(cell)!=0 or store.voxel_at(cell+Vector3i.DOWN)==0: continue
				if building.can_place(cell) and building._request_terrain(cell,int(building.DROPS.MATERIALS["wood"]),"wood"):
					native_test_cell=cell
					found=true
					break
			if not found:
				_fail("No legal original inventory-backed native terrain placement")
				return false
			phase=5
		5:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if not world.building.pending_terrain.is_empty(): return false
			if int(world.inventory.wood)!=native_test_wood-1 or mainland.stream.streamer.world.voxels.voxel_at(native_test_cell)!=int(world.building.DROPS.MATERIALS["wood"]):
				_fail("Native mainland construction did not commit inventory and occupancy together")
				return false
			var section:=preload("res://scripts/world/voxel_section_store.gd").section_of(native_test_cell)
			if not mainland.stream.is_physics_ready(section): return false
			var resident:Node3D=mainland.stream.publisher.residents.get(mainland._key(section))
			var native_count:int=0
			for body:Node in resident.find_children("*","StaticBody3D",true,false):
				if body.get_meta("voxel_tools_collision",false): native_count+=1
			if OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION")=="1" and native_count!=1:
				_fail("Native edited terrain lost its single collider")
				return false
			if not world._save():
				_fail("Native mainland edit did not save in original RPG checkpoint")
				return false
			print("CLASSIC REAL RPG NATIVE MAINLAND EDIT PASS")
			if OS.get_environment("OUTPOST_REGIONAL_SAVES")=="1":
				if mainland.stream.region_cache==null or mainland.checkpoint_surface_cell().is_empty():
					_fail("Mainland surface or region cache unavailable for Continue")
					return false
				phase=6
				world.call("save_and_return_to_title")
				return false
			print("CLASSIC RESTORATION PASS")
			quit(0)
		6:
			if current_scene.name!="NativeOutpostTitle": return false
			var disk:Variant=JSON.parse_string(FileAccess.get_file_as_string("user://outpost_restored_archipelago_progress_v1.json"))
			if not disk is Dictionary or int(disk.get("version",0))!=6 or not disk.has("mainland_surface_cell") or disk.has("player_voxel_edits"):
				_fail("Mainland checkpoint not saved as regional pages and logical position")
				return false
			var logical_codec=preload("res://scripts/world/logical_world_coordinates.gd")
			var saved_exact:Dictionary=logical_codec.decode_position(disk.get("mainland_logical_position",{}))
			if saved_exact.is_empty() or logical_codec.encode_cell(saved_exact.cell)!=disk.mainland_surface_cell:
				_fail("Regional checkpoint lost exact safe landing address")
				return false
			print("CLASSIC LOGICAL LANDING CHECKPOINT PASS")
			phase=7
			current_scene.call("_begin_continue")
		7:
			if current_scene.scene_file_path!="res://scenes/main.tscn": return false
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.pending_teleport.is_finite(): return false
			if mainland.hero_world_position().distance_to(mainland_test_at)>2.0:
				_fail("Continue did not return the original hero to saved mainland")
				return false
			var section:=preload("res://scripts/world/voxel_section_store.gd").section_of(native_test_cell)
			if not mainland.stream.is_physics_ready(section): return false
			if mainland.stream.streamer.world.voxels.voxel_at(native_test_cell)!=int(world.building.DROPS.MATERIALS["wood"]) or int(world.inventory.wood)!=native_test_wood-1:
				_fail("Continue lost regional terrain or matching inventory")
				return false
			print("CLASSIC REGIONAL MAINLAND CONTINUE PASS")
			if mainland.floating_origin_preview:
				var previous:Array=mainland.current_origin()
				var displaced:Array=[previous[0]+512,0,previous[2]]
				var route_world:Vector3=mainland.hero_world_position()+Vector3.RIGHT*2.0
				var route_scene:Vector3=mainland.scene_position(route_world)
				world.hero.move_along_station_path(PackedVector3Array([route_scene]))
				world.controls.navigating=true
				world.controls.destination=route_scene
				world.controls.last_position=world.hero.global_position
				if not mainland._shift_scene_origin(displaced):
					_fail("Could not prepare displaced live RPG frame")
					return false
				if not world.hero.interaction_moving or not world.controls.navigating or world.hero.station_waypoints.size()!=1 or not mainland.world_position(world.hero.interaction_target).is_equal_approx(route_world) or not mainland.world_position(world.controls.destination).is_equal_approx(route_world) or not mainland.world_position(world.hero.station_waypoints[0]).is_equal_approx(route_world):
					_fail("Origin shift cancelled or displaced active click-to-move route")
					return false
				print("CLASSIC ACTIVE ROUTE REBASE PASS")
				world.controls.cancel()
				origin_test_shift_count=mainland.origin_shift_count
				phase=9
				return false
			phase=9
		9:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.floating_origin_preview:
				if mainland.origin_shift_count<=origin_test_shift_count: return false
				if mainland.current_origin()!=mainland._target_origin(mainland_test_at) or mainland.hero_world_position().distance_to(mainland_test_at)>2.0:
					_fail("Automatic rebase moved the original RPG logical player")
					return false
				var section:=preload("res://scripts/world/voxel_section_store.gd").section_of(native_test_cell)
				if not mainland.stream.is_physics_ready(section) or not world.hero.is_on_floor(): return false
				if mainland.stream.streamer.world.voxels.voxel_at(native_test_cell)!=7 or int(world.inventory.wood)!=native_test_wood-1:
					_fail("Automatic rebase lost terrain or inventory")
					return false
				print("CLASSIC REAL RPG AUTOMATIC ORIGIN PASS")
				# Find a naturally level, dry corridor around a real 256-block
				# region seam. Teleport only to the initial fixture; both
				# crossings below are ordinary CharacterBody3D movement.
				for seam_x:int in [512,768,1024,1280,1536,1792,2048]:
					if seam_start.is_finite(): break
					for z:int in range(64,768,4):
						var h:float=mainland.surface_y_at(seam_x,z)
						if h<=0.0 or h>=24.0 or not mainland.source.camp_at(seam_x,z).is_empty(): continue
						var flat:bool=true
						for x:int in range(seam_x-12,seam_x+13):
							if mainland.surface_y_at(x,z)!=h or mainland.surface_y_at(x,z+1)!=h:
								flat=false
								break
						if not flat: continue
						seam_start=Vector3(seam_x-2.5,h+0.05,z+0.5)
						seam_east=Vector3(seam_x+10.5,h+0.05,z+0.5)
						seam_west=Vector3(seam_x-10.5,h+0.05,z+0.5)
						break
				if not seam_start.is_finite() or not mainland.queue_teleport(seam_start):
					_fail("No natural region seam corridor for continuous movement")
					return false
				phase=12
				return false
			phase=14
		12:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.pending_teleport.is_finite() or not world.hero.is_on_floor(): return false
			if mainland.hero_world_position().distance_to(seam_start)>1.0:
				_fail("Seam fixture arrived at the wrong logical location")
				return false
			seam_origin=mainland.current_origin().duplicate()
			seam_shifts=mainland.origin_shift_count
			seam_inventory=world.inventory.duplicate(true)
			seam_previous=mainland.hero_world_position()
			seam_clock=0.0
			world.hero.move_along_station_path(PackedVector3Array([mainland.scene_position(seam_east)]))
			phase=13
		13,15:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			var at:Vector3=mainland.hero_world_position()
			seam_clock+=delta
			if mainland.pending_teleport.is_finite() or not at.is_finite() or at.distance_to(seam_previous)>1.5 or world.inventory!=seam_inventory or mainland.stream.visible_sections.size()>mainland.stream.MAX_VISIBLE:
				_fail("Walking seam produced a teleport, logical jump, inventory change or unbounded streaming")
				return false
			seam_previous=at
			if seam_clock>35.0:
				_fail("Continuous walking stalled at region seam phase "+str(phase))
				return false
			var target:Vector3=seam_east if phase==13 else seam_west
			if Vector2(at.x-target.x,at.z-target.z).length()>0.45 or not world.hero.is_on_floor(): return false
			if mainland.origin_shift_count<=seam_shifts or mainland.current_origin()==seam_origin or mainland.current_origin()!=mainland._target_origin(target):
				_fail("Normal character movement did not trigger the expected origin shift")
				return false
			if phase==13:
				print("CLASSIC CONTINUOUS EAST REGION WALK PASS")
				seam_origin=mainland.current_origin().duplicate()
				seam_shifts=mainland.origin_shift_count
				seam_clock=0.0
				world.hero.move_along_station_path(PackedVector3Array([mainland.scene_position(seam_west)]))
				phase=15
				return false
			print("CLASSIC CONTINUOUS WEST REGION WALK PASS")
			phase=14
		14:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.source.camps_enabled:
				var camp:Dictionary={}
				for region:Array in [[6,5],[7,5],[9,10],[9,12]]:
					camp=mainland.source.camp_plan_at(region[0],region[1])
					if not camp.is_empty(): break
				if camp.is_empty() or not mainland.queue_teleport(Vector3(camp.cell[0]+0.5,camp.cell[1]+0.05,camp.cell[2]+0.5)):
					_fail("Real RPG camp arrival unavailable")
					return false
				phase=8
				return false
			print("CLASSIC RESTORATION PASS")
			quit(0)
		8:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.pending_teleport.is_finite(): return false
			var at:Vector3=mainland.hero_world_position()
			var camp:Dictionary=mainland.source.camp_at(floori(at.x),floori(at.z))
			if camp.is_empty() or not mainland.stream.streamer.world.terrain.camps_enabled:
				_fail("Real RPG camp and worker profile disagree")
				return false
			var wall:=Vector3i(camp.cell[0]+5,camp.cell[1],camp.cell[2]+5)
			var section:=preload("res://scripts/world/voxel_section_store.gd").section_of(wall)
			if not mainland.stream.is_physics_ready(section): return false
			if mainland.stream.streamer.world.voxels.voxel_at(wall)!=7:
				_fail("Real RPG camp failed physical wall publication")
				return false
			var encounters:Variant=mainland.encounters
			if not is_instance_valid(encounters.population) or encounters.active_site!=camp.id or encounters.population.actors.is_empty(): return false
			for actor in encounters.population.actors.values():
				if is_instance_valid(actor) and actor.admitted:
					print("CLASSIC REAL RPG PROCEDURAL GOBLIN CAMP PASS")
					if mainland.floating_origin_preview:
						if not mainland.queue_teleport(Vector3(0,0.35,0)):
							_fail("Unable to return to original Outpost after shifted mainland exploration")
							return false
						phase=10
						return false
					print("CLASSIC RESTORATION PASS")
					quit(0)
					return false
		10:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.pending_teleport.is_finite(): return false
			if mainland.current_origin()!=[0,0,0] or world.hero.global_position.distance_to(Vector3(0,0.35,0))>2.0 or not is_instance_valid(world.starter_castle) or not is_instance_valid(world.hud):
				_fail("Return from shifted mainland did not restore original Outpost frame")
				return false
			if not world.hero.is_on_floor(): return false
			print("CLASSIC REAL RPG RETURN TO OUTPOST FRAME PASS")
			if not mainland.queue_teleport(mainland_test_at):
				_fail("Could not prepare recovery regression")
				return false
			mainland.resume_seconds=mainland.ARRIVAL_TIMEOUT+1.0
			phase=11
			return false
		11:
			var world:=current_scene
			var mainland:Variant=world.terrain_surface.continental_world
			if mainland.pending_teleport.is_finite(): return false
			if mainland.hero_world_position().distance_to(Vector3(0,0.35,0))>2.0 or mainland.current_origin()!=[0,0,0]:
				_fail("Timed-out travel did not recover to actual Outpost")
				return false
			if not world.hero.is_on_floor(): return false
			print("CLASSIC SAFE TRAVEL RECOVERY PASS")
			print("CLASSIC RESTORATION PASS")
			quit(0)
	return false
