extends SceneTree
const TX=preload("res://scripts/world/gardening_transaction.gd")
const STATE=TX.STATE
var tx:=TX.new()
var ground:Dictionary={}
var revisions:Dictionary={}
var blocked:Dictionary={}
var water_available:=true
var fail_publish:=false
var fail_checkpoint:=false
var checkpoint:Dictionary={}
var inventory:Dictionary={"hoe":1,"berry_seeds":2,"herb_seeds":2,"oak_sapling":1,"dirt":2,"grass":1,"berries":0,"herbs":0}
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDENING STATE: "+message)

func resolve(p:Vector2i)->Vector3i:
	return Vector3i(p.x,4,p.y)

func probe(cell:Vector3i,_action:String)->Dictionary:
	var kind:String=ground.get(cell,"air")
	return {"ready":ground.has(cell),"allowed":not blocked.has(cell),"above_clear":true,"dry_land":true,"material":"dirt" if kind in ["dirt","soil_dry","soil_moist"] else "grass","surface":kind,"revision":int(revisions.get(cell,0)),"water_available":water_available}

func publish(changes:Dictionary,_receipt:Dictionary)->bool:
	if fail_publish: return false
	for cell:Vector3i in changes:
		if ground.get(cell)!=changes[cell].before: return false
	for cell:Vector3i in changes:
		ground[cell]=changes[cell].after
		revisions[cell]=int(revisions.get(cell,0))+1
	return true

func save_fixture()->bool:
	if fail_checkpoint: return false
	# One payload, same ownership and inventory snapshot. No separate
	# garden file; a real checkpoint writer is tested after live wiring.
	checkpoint={"inventory":inventory.duplicate(true),"gardening":tx.state.export_state()}
	return true

func apply(cells:Array,action:String,item:String="",equipped:String="hoe")->bool:
	return tx.prepare(cells,action,item,inventory,equipped,probe) and tx.commit(inventory,equipped,probe,publish,save_fixture)

func advance(seconds:int)->bool:
	if not tx.advance(seconds): return false
	# The integration refreshes the visual moisture variant without
	# altering its 0.9 collision shape. The isolated probe mirrors that.
	for cell:Vector3i in tx.state.rows:
		ground[cell]=tx.state.surface(cell,ground.get(cell,"air"))
	return true

func _initialize()->void:
	var span:=STATE.drag(Vector2i(16,-4),Vector2i(15,-5),resolve)
	check(span.size()==4 and STATE.halo(span).size()==2,"Reversed cross-section drag did not select the complete rectangle")
	check(STATE.drag(Vector2i.ZERO,Vector2i(4,4),resolve).is_empty(),"Oversized drag was silently clipped")
	if span.size()!=4: quit(1); return
	for cell:Vector3i in span: ground[cell]="grass"
	var a:Vector3i=span[0]
	var b:Vector3i=span[1]
	var c:Vector3i=span[2]
	var d:Vector3i=span[3]
	blocked[b]=true
	check(not tx.prepare(span,"till","",inventory,"hoe",probe),"Protected cell was skipped rather than rejecting drag")
	blocked.clear()
	check(not tx.prepare(span,"till","",inventory,"",probe),"Unequipped hoe admitted")
	check(not tx.prepare([a,a],"till","",inventory,"hoe",probe),"Duplicate cell admitted")
	check(tx.prepare(span,"till","",inventory,"hoe",probe),"Valid drag rejected")
	check(tx.state.rows.is_empty() and ground[a]=="grass" and not tx.advance(1),"Preparation mutated terrain or clock")
	check(tx.cancel() and tx.state.rows.is_empty(),"Cancelled drag mutated state")
	check(tx.prepare(span,"till","",inventory,"hoe",probe),"Reprepare rejected")
	revisions[b]=1
	check(not tx.commit(inventory,"hoe",probe,publish,save_fixture) and ground[a]=="grass","Stale terrain receipt published")
	check(tx.prepare(span,"till","",inventory,"hoe",probe),"Prepare before failure rejected")
	fail_publish=true
	check(not tx.commit(inventory,"hoe",probe,publish,save_fixture) and tx.state.rows.is_empty(),"Failed publication committed state")
	fail_publish=false
	check(apply(span,"till"),"Valid till failed")
	check(ground[a]=="soil_moist" and tx.state.rows.size()==4 and inventory.hoe==1,"Till did not retain one equipped hoe")
	check(tx.state.edge_mask(a,func(p:Vector3i)->String: return ground.get(p,"air"))==6,"Connected N/E/S/W soil mask incorrect")
	check(not tx.prepare([a,b,c],"plant","berry_seeds",inventory,"hoe",probe),"Insufficient seeds allowed partial planting")
	check(apply([a,b],"plant","berry_seeds") and inventory.berry_seeds==0,"Seed debit not exact")
	check(apply([c,d],"plant","herb_seeds") and inventory.herb_seeds==0,"Herb planting failed")
	check(not tx.prepare([a],"restore","dirt",inventory,"hoe",probe),"Plant destroyed by a restore action")
	check(not tx.prepare([a],"harvest","",inventory,"hoe",probe),"Immature harvest admitted")
	check(advance(90) and tx.state.stage(c)==4 and tx.state.stage(a)<4,"Lazy crop maturity incorrect")
	var full:=inventory.duplicate(true)
	full["stone"]=200
	check(not tx.prepare([c,d],"harvest","",full,"hoe",probe),"Harvest ignored carry capacity")
	check(apply([c,d],"harvest") and inventory.herbs==4 and tx.state.stage(c)==0,"Herb harvest not exactly once")
	check(not tx.prepare([c],"harvest","",inventory,"hoe",probe),"Repeated herb harvest accepted")
	check(advance(30) and tx.state.stage(a)==4,"Berry maturity incorrect")
	fail_checkpoint=true
	check(tx.prepare([a,b],"harvest","",inventory,"hoe",probe),"Mature berry harvest rejected")
	check(not tx.commit(inventory,"hoe",probe,publish,save_fixture) and tx.checkpoint_pending and inventory.berries==6,"Failed checkpoint did not retain exactly one in-memory reward")
	check(not tx.prepare([a],"harvest","",inventory,"hoe",probe) and not tx.advance(1),"Uncheckpointed mutation admitted another operation")
	fail_checkpoint=false
	check(tx.retry_checkpoint(save_fixture) and inventory.berries==6 and not tx.busy(),"Checkpoint retry replayed reward or stayed blocked")
	check(not tx.retry_checkpoint(save_fixture),"Completed checkpoint replayed")
	check(tx.state.stage(a)==1,"Berry bush did not begin regrowth")
	check(advance(120) and ground[a]=="soil_dry","Moisture did not expire")
	var partial:int=tx.state.settled(tx.state.rows[a]).growth
	check(partial==60 and advance(60) and tx.state.settled(tx.state.rows[a]).growth==partial,"Dry plot continued growing")
	water_available=false
	check(not tx.prepare([a],"water","",inventory,"hoe",probe),"Water created without a source")
	water_available=true
	check(apply([a],"water") and advance(60) and tx.state.stage(a)==4,"Rewatering did not resume growth")
	check(apply([c],"restore","dirt") and ground[c]=="grass" and inventory.dirt==1,"Lowered soil did not restore to full grass with one debit")
	var original_path:=Vector3i(18,4,-4)
	ground[original_path]="path"
	check(not tx.prepare([original_path],"till","",inventory,"hoe",probe),"Original path erased by hoe")
	check(not tx.prepare([original_path],"restore","wood",inventory,"hoe",probe),"Unrelated material silently consumed")
	check(apply([original_path],"restore","grass") and inventory.grass==0 and tx.state.surface(original_path,"path")=="grass","Original lowered path restore failed")
	check(apply([d],"water") and apply([d],"plant","oak_sapling") and advance(180) and tx.state.stage(d)==4,"Persistent sapling did not reach promotion-ready stage")
	check(not tx.prepare([d],"harvest","",inventory,"hoe",probe),"Sapling bypassed original tree ownership")
	var raw:=tx.state.export_state()
	var decoded:Variant=JSON.parse_string(JSON.stringify(raw))
	var restored:=STATE.new()
	check(restored.import_state(decoded) and restored.export_state()==raw and restored.stage(d)==4,"Garden state changed after JSON round-trip")
	var invalid:=raw.duplicate(true)
	invalid.plots.append(invalid.plots[0].duplicate())
	check(not restored.import_state(invalid) and restored.export_state()==raw,"Invalid duplicate row replaced a valid save")
	invalid=raw.duplicate(true)
	invalid.plots[0][4]="unknown"
	check(not restored.import_state(invalid),"Unknown crop accepted")
	check(checkpoint.inventory.berries==6,"Shared checkpoint lost harvest inventory")
	print("GARDENING STATE: ",failures," failures")
	quit(0 if failures==0 else 1)
