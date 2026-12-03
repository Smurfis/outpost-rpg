extends SceneTree
const RES = preload("res://scripts/world/island_ownership_reservations.gd")
const REG = preload("res://scripts/dungeons/world_site_registry.gd")

func _initialize() -> void:
	var id := "fractal_physical_goblin_mine_1_64012"
	var seed := REG.cycle_seed(64012,id,0,"initial")
	var caves := {"floors":{Vector2i(2,3):0,Vector2i(1,4):1},"ceilings":{Vector2i(1,4):4}}
	var roads := {Vector2i(8,9):5,Vector2i(7,9):4}
	var binding := {"site_id":id,"world_seed":64012,"cycle":0,"layout_seed":seed,"caves":caves}
	var record := {"version":2,"world_seed":64012,"site_id":id,"cycle":0,"layout_seed":seed,"generator_version":REG.GENERATOR_VERSION,"topology_digest":RES.topology_digest(caves),"roads_digest":RES.roads_digest(roads),"areas":[[144,48]]}
	if not RES.matches_binding(record,binding,roads): _fail("Valid binding rejected"); return
	for name in ["site_id","cycle","layout_seed","generator_version","topology_digest","roads_digest"]:
		var bad := record.duplicate(true)
		match name:
			"site_id": bad.site_id="wrong"
			"cycle": bad.cycle=0.5
			"layout_seed": bad.layout_seed=1
			"generator_version": bad.generator_version=999
			"topology_digest": bad.topology_digest="0".repeat(64)
			"roads_digest": bad.roads_digest="0".repeat(64)
		if RES.matches_binding(bad,binding,roads): _fail("Accepted mismatch "+name); return
	var changed := caves.duplicate(true)
	changed.floors[Vector2i(2,3)]=2
	var different := binding.duplicate(true)
	different.caves=changed
	if RES.matches_binding(record,different,roads): _fail("Changed cave accepted"); return
	var reversed := {Vector2i(7,9):4,Vector2i(8,9):5}
	if RES.roads_digest(reversed)!=record.roads_digest: _fail("Road order changes digest"); return
	print("ISLAND RECOVERY VALIDATION PASS")
	quit(0)

func _fail(reason: String) -> void:
	push_error("ISLAND RECOVERY VALIDATION FAIL: "+reason)
	quit(1)
