extends SceneTree
const PAGES=preload("res://scripts/world/voxel_region_pages.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")

func _initialize()->void:
	call_deferred("_run")

func _fail(reason:String)->void:
	push_error("REGIONAL VOXEL PAGES FAIL: "+reason)
	quit(1)

func _run()->void:
	var directory:String="user://region-page-test-"+str(Time.get_ticks_usec())
	var sx:int=-62500000001
	var sz:int=62500000000
	var region:Array=PAGES.region_for_section(sx,sz)
	var rx:int=region[0]
	var rz:int=region[1]
	if PAGES.region_for_section(-1,-16)!=[-1,-1] or PAGES.region_for_section(-17,16)!=[-2,1]:
		_fail("Negative boundary floor division")
		return
	var store=STORE.new()
	store.set_generated_uniform_xyz(sx,0,sz,3)
	var x:int=sx*16+2
	var z:int=sz*16+4
	store.set_edit_xyz(x,5,z,0)
	store.set_edit_xyz(x+1,5,z,7)
	var original:Array=store.serialise_edits()
	var hash_a:String=PAGES.save_page(directory,rx,rz,original)
	var reversed:Array=original.duplicate()
	reversed.reverse()
	if hash_a.is_empty() or PAGES.save_page(directory,rx,rz,reversed)!=hash_a:
		_fail("Immutable page not deterministic")
		return
	var page:Dictionary=PAGES.load_page(directory,rx,rz,hash_a)
	var restored=STORE.new()
	restored.set_generated_uniform_xyz(sx,0,sz,3)
	if page.is_empty() or not restored.load_edits(page.records) or restored.serialise_edits()!=original or restored.voxel_at_xyz(x,5,z)!=0 or restored.voxel_at_xyz(x+1,5,z)!=7:
		_fail("Far-coordinate excavation and construction did not round trip")
		return
	# Loading or evicting a page must never erase edits in another region.
	var neighbour_x:int=x+256
	restored.set_generated_uniform_xyz(sx+16,0,sz,3)
	restored.set_edit_xyz(neighbour_x,5,z,8)
	var neighbour:Array=restored.serialise_region_edits(rx+1,rz)
	if neighbour.size()!=1 or restored.serialise_region_edits(rx,rz)!=original:
		_fail("Scoped edit snapshot crossed a region boundary")
		return
	if restored.replace_region_edits(rx,rz,neighbour) or restored.serialise_region_edits(rx,rz)!=original:
		_fail("Invalid region load changed existing edits")
		return
	restored.take_dirty()
	if not restored.replace_region_edits(rx,rz,[]) or restored.voxel_at_xyz(x,5,z)!=3 or restored.voxel_at_xyz(neighbour_x,5,z)!=8:
		_fail("Region eviction lost generated occupancy or another region")
		return
	if not restored.take_dirty().has(STORE.section_key(sx,0,sz)):
		_fail("Region eviction failed to invalidate physical geometry")
		return
	if not restored.replace_region_edits(rx,rz,page.records) or restored.voxel_at_xyz(x,5,z)!=0 or restored.voxel_at_xyz(neighbour_x,5,z)!=8 or restored.serialise_region_edits(rx+1,rz)!=neighbour:
		_fail("Reloading a region lost local or neighbouring edits")
		return
	if PAGES.save_page(directory,rx+1,rz,original)!="" or PAGES.save_page(directory,rx,rz,[original[0],original[0]])!="":
		_fail("Foreign region or duplicate cell accepted")
		return
	if not PAGES.load_page(directory,rx+1,rz,hash_a).is_empty() or not PAGES.load_page(directory,rx,rz,"../invalid").is_empty():
		_fail("Foreign or invalid page reference accepted")
		return
	store.set_edit_xyz(x,5,z,3)
	var hash_b:String=PAGES.save_page(directory,rx,rz,store.serialise_edits())
	var empty_hash:String=PAGES.save_page(directory,rx,rz,[])
	if hash_b.is_empty() or hash_b==hash_a or empty_hash.is_empty() or PAGES.load_page(directory,rx,rz,empty_hash).get("records",null)!=[]:
		_fail("Replacement or valid empty page failed")
		return
	if PAGES.load_page(directory,rx,rz,hash_a).get("records",[])!=original:
		_fail("New checkpoint overwrote previous immutable page")
		return
	var file:=FileAccess.open(PAGES._page_path(directory,rx,rz,hash_b),FileAccess.WRITE)
	if file==null:
		_fail("Could not prepare corrupt page fixture")
		return
	file.store_string("truncated")
	file.close()
	if not PAGES.load_page(directory,rx,rz,hash_b).is_empty() or PAGES.load_page(directory,rx,rz,hash_a).get("records",[])!=original:
		_fail("Corruption accepted or previous page lost")
		return
	# Checkpoint inventory and immutable region references must recover
	# together. A corrupt latest page must recover the previous full save.
	var progress=preload("res://scripts/world/continental_progress.gd")
	var slot:String=directory.path_join("progress.json")
	var checkpoint:Dictionary={"version":5,"inventory":{"wood":7},"player_voxel_edits":original}
	if not progress.save_progress(slot,checkpoint) or not progress.save_progress(slot,checkpoint,true):
		_fail("Legacy save migration to regional manifest failed")
		return
	var disk:Variant=JSON.parse_string(FileAccess.get_file_as_string(slot))
	if not disk is Dictionary or int(disk.get("version",0))!=6 or disk.has("player_voxel_edits"):
		_fail("Regional checkpoint still stores monolithic edits")
		return
	var loaded:Dictionary=progress.load_progress(slot)
	if loaded.get("player_voxel_edits",[])!=original or int(loaded.get("inventory",{}).get("wood",0))!=7:
		_fail("Migrated checkpoint did not restore terrain and inventory")
		return
	checkpoint.inventory={"wood":6}
	checkpoint.player_voxel_edits=store.serialise_edits()
	if not progress.save_progress(slot,checkpoint):
		_fail("Regional checkpoint could not save another revision")
		return
	disk=JSON.parse_string(FileAccess.get_file_as_string(slot))
	var reference:Array=disk.player_voxel_region_manifest.pages[0]
	var bad:=FileAccess.open(PAGES._page_path(slot+".regions",int(reference[0]),int(reference[1]),reference[2]),FileAccess.WRITE)
	if bad==null:
		_fail("Could not create corrupt checkpoint fixture")
		return
	bad.store_string("corrupt latest page")
	bad.close()
	loaded=progress.load_progress(slot)
	if loaded.get("player_voxel_edits",[])!=original or int(loaded.get("inventory",{}).get("wood",0))!=7:
		_fail("Backup recovery mixed inventory with a different terrain revision")
		return
	print("REGIONAL INVENTORY CHECKPOINT RECOVERY PASS")
	# Load only a requested region; save a changed page on eviction and
	# preserve another region without keeping its edit data resident.
	var cache_script=preload("res://scripts/world/voxel_region_cache.gd")
	var cache=cache_script.new()
	var cache_store=STORE.new()
	cache_store.set_generated_uniform_xyz(sx,0,sz,3)
	cache_store.set_generated_uniform_xyz(sx+16,0,sz,3)
	if not cache_store.load_edits(original) or not cache.configure(directory.path_join("cache-slot.json"),cache_store):
		_fail("Could not configure region residency from legacy edit list")
		return
	if not cache_store.edits.is_empty() or not cache.ensure_sections([[sx,0,sz]]) or cache_store.voxel_at_xyz(x,5,z)!=0:
		_fail("Region cache did not lazily restore original edits")
		return
	cache_store.set_edit_xyz(x,5,z,6)
	cache.mark_cell(x,z)
	if not cache.ensure_sections([[sx+16,0,sz]]) or not cache.retain_sections([[sx+16,0,sz]]) or cache.resident.size()!=1 or not cache_store.edits.is_empty():
		_fail("Departing region did not flush and retire")
		return
	if not cache.ensure_sections([[sx,0,sz]]) or cache_store.voxel_at_xyz(x,5,z)!=6:
		_fail("Retired page did not restore its newest edit")
		return
	var cache_manifest:Dictionary=cache.checkpoint_manifest()
	var cached_checkpoint:Dictionary={"version":5,"inventory":{"wood":5},"player_voxel_region_manifest":cache_manifest}
	var cache_slot:String=directory.path_join("cache-slot.json")
	if cache_manifest.is_empty() or not progress.save_progress(cache_slot,cached_checkpoint,true):
		_fail("Could not commit cache manifest with inventory")
		return
	var lazy:Dictionary=progress.load_progress(cache_slot,false)
	var next_store=STORE.new()
	next_store.set_generated_uniform_xyz(sx,0,sz,3)
	var next_cache=cache_script.new()
	if lazy.is_empty() or lazy.has("player_voxel_edits") or not next_cache.configure(cache_slot,next_store,lazy.player_voxel_region_manifest) or not next_store.edits.is_empty():
		_fail("Continue eagerly loaded regional edit data")
		return
	if not next_cache.ensure_sections([[sx,0,sz]]) or next_store.voxel_at_xyz(x,5,z)!=6:
		_fail("Continue did not restore the newest resident region")
		return
	# Round-trip a position beyond Float32 and Vector2i world precision,
	# including a negative fractional cell and a neighbouring origin.
	var logical=preload("res://scripts/world/logical_world_coordinates.gd")
	var origin:Array=[-1000000000000,0,1000000000000]
	var local:=Vector3(-0.75,5.25,255.875)
	var exact:Dictionary=logical.encode_position(local,origin)
	var roundtrip:Variant=JSON.parse_string(JSON.stringify(exact))
	if exact.get("cell")!=["-1000000000001","5","1000000000255"] or not logical.position_in_frame(roundtrip,origin).is_equal_approx(local):
		_fail("Exact player position lost signed cell or fractional offset")
		return
	var shifted:Array=[origin[0]-256,0,origin[2]+256]
	if not logical.position_in_frame(roundtrip,shifted).is_equal_approx(local+Vector3(256,0,-256)):
		_fail("Exact player position moved during origin shift")
		return
	if not logical.decode_position({"cell":exact.cell,"fraction":[1.0,0.25,0.875]}).is_empty() or logical.position_in_frame(roundtrip,[0,0,0]).is_finite():
		_fail("Unsafe fraction or distant absolute float position accepted")
		return
	print("REGIONAL EXACT POSITION CODEC PASS")
	# Cross a signed trillion-block region seam with the same swept
	# footprint before and after rebasing; never narrow section addresses.
	var seam_origin:Array=[-1000000000000,0,1000000000000]
	var seam_a:=Vector3(255.8,5.0,2.5)
	var seam_b:=Vector3(256.2,5.0,2.5)
	var sections:Array=logical.swept_sections(seam_a,seam_b,seam_origin)
	var rebased_origin:Array=[seam_origin[0]+256,0,seam_origin[2]]
	if sections.size()!=2 or not sections.has([(seam_origin[0]+240)>>4,0,seam_origin[2]>>4]) or not sections.has([(seam_origin[0]+256)>>4,0,seam_origin[2]>>4]) or logical.swept_sections(seam_a-Vector3(256,0,0),seam_b-Vector3(256,0,0),rebased_origin)!=sections:
		_fail("Far signed swept collision sections changed across region seam")
		return
	if not logical.swept_sections(seam_a,seam_a+Vector3(100,0,0),seam_origin).is_empty():
		_fail("Unbounded motion footprint accepted")
		return
	print("REGIONAL EXACT SEAM FOOTPRINT PASS")
	print("REGIONAL BOUNDED RESIDENCY PASS")
	print("REGIONAL VOXEL PAGES PASS")
	quit(0)
