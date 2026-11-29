extends SceneTree
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const PLAN = preload("res://scripts/world/continental_ecology_plan.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var source := DATA.new(64012,DATA.OUTPOST_PROFILE)
	var other := DATA.new(64012,DATA.OUTPOST_PROFILE)
	var legacy := DATA.new(64012,DATA.OUTPOST_PROFILE_V1)
	var ids: Dictionary = {}
	var counts: Dictionary = {}
	var changed := false
	for cz in range(30,35):
		for cx in range(-2,3):
			var entries := PLAN.plan(source,cx,cz)
			check(entries==PLAN.plan(other,cx,cz),"Non-deterministic ecology plan")
			check(entries.size()<=16,"Column population exceeded budget")
			for entry in entries:
				var at: Vector3 = entry.position
				var x := floori(at.x)
				var z := floori(at.z)
				var sample := source.column(x,z)
				check((x>>4)==cx and (z>>4)==cz,"Candidate outside owning column")
				check(not ids.has(entry.id),"Duplicate candidate across columns")
				ids[entry.id] = true
				check(int(sample.height)==roundi(at.y) and at.y>DATA.SEA+1,"Candidate on invalid surface")
				check(sample.biome!="ocean","Ocean ecology candidate")
				check(float(entry.size)>0.0,"Invalid resource scale")
				if entry.kind=="wood":
					check(int(entry.species)>=0 and int(entry.species)<=4,"Invalid woodland species")
					check(float(entry.size)>=1.15 and float(entry.size)<=1.85,"Invalid tree scale")
				counts[entry.kind] = int(counts.get(entry.kind,0))+1
				if sample.height!=legacy.column(x,z).height: changed = true
	check(counts.get("wood",0)>0,"Mainland forest contains no trees")
	check(counts.size()>1,"Mainland ecology lacks variety")
	check(changed,"Revised profile did not change sampled relief")
	check(int(source.column(0,96).height)==-5,"Protected coast seam shifted")
	print("CONTINENTAL ECOLOGY RESULT: %d failures | %s" % [failures,str(counts)])
	quit(0 if failures==0 else 1)
