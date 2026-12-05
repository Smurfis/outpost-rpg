extends RefCounted
## One in-flight gardening operation. The terrain owner supplies the
## same-boundary publication callback; the existing save coordinator
## supplies the single full RPG checkpoint. No sidecar garden save.
const STATE=preload("res://scripts/world/gardening_state.gd")
var state:=STATE.new()
var pending:Dictionary={}
var checkpoint_pending:=false
var faulted:=false

func busy()->bool:
	return faulted or checkpoint_pending or not pending.is_empty()

func advance(seconds:int)->bool:
	return not busy() and state.advance(seconds)

func prepare(cells:Array,action:String,item:String,inventory:Dictionary,equipped:String,probe:Callable,bag:String="",stars:int=0)->bool:
	if busy(): return false
	var plan:=state.plan(cells,action,item,inventory,equipped,probe,bag,stars)
	if plan.is_empty(): return false
	pending=plan
	return true

func shape_changes()->Dictionary:
	var changes:Dictionary={}
	if pending.is_empty(): return changes
	for cell:Vector3i in pending.changes:
		var row:Dictionary=pending.changes[cell]
		var next:String=row.kind
		if next=="soil": next="soil_moist" if state.clock<int(row.moist_until) else "soil_dry"
		var previous:String=pending.receipts[cell].surface
		if previous!=next:
			changes[cell]={"before":previous,"after":next}
	return changes

func cancel()->bool:
	if pending.is_empty() or checkpoint_pending or faulted: return false
	pending={}
	return true

## CODEX REVIEW: invoke only at the physical owner's existing guarded
## publication boundary. publish must be an atomic, no-yield operation
## using prepared shape geometry, authoritative occupancy and revision
## receipts; false MUST leave the old scene/store intact. This adapter
## cannot make a partial or asynchronous publisher atomic on its own.
## Ordinary game saves must refuse while prepare is pending. On durable
## checkpoint failure keep the new state in memory and retry the exact
## full snapshot; do not replay seeds, harvest or terrain operations.
func commit(inventory:Dictionary,equipped:String,probe:Callable,publish:Callable,checkpoint:Callable,bag:String="",stars:int=0)->bool:
	if pending.is_empty() or faulted or checkpoint_pending or not publish.is_valid() or not checkpoint.is_valid(): return false
	if not state.validate_plan(pending,inventory,equipped,probe,bag,stars):
		pending={}
		return false
	var receipt:=pending.duplicate(true)
	if not publish.call(shape_changes(),receipt):
		pending={}
		return false
	if not state.accept_published(receipt):
		# The external publisher broke the no-yield/no-mutation contract.
		# Do not try to invent a rollback after physical publication.
		faulted=true
		return false
	for item:String in receipt.inventory_delta:
		inventory[item]=int(inventory.get(item,0))+int(receipt.inventory_delta[item])
	pending={}
	checkpoint_pending=true
	if checkpoint.call(): checkpoint_pending=false
	return not checkpoint_pending

func retry_checkpoint(checkpoint:Callable)->bool:
	if faulted or not checkpoint_pending or not pending.is_empty() or not checkpoint.is_valid(): return false
	if not checkpoint.call(): return false
	checkpoint_pending=false
	return true
