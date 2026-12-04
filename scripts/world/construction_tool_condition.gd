extends RefCounted
## Construction-specific condition for the RPG's existing unique tool IDs.
## CODEX REVIEW: provisional balance and storage model. The existing RPG
## tracks quality per tool ID, not per item instance; use the same scope
## for condition until a proper instance inventory is implemented.
## Do not destroy tools or affect adventure harvesting at zero condition.
## Paid crafting/reforging restores the construction condition.
const MAX_USES := {"axe":100,"pickaxe":100}

static func maximum(tool:String)->int:
	return int(MAX_USES.get(tool,0))

static func remaining(ledger:Dictionary,tool:String)->int:
	var limit:=maximum(tool)
	if limit<=0: return 0
	var raw:Variant=ledger.get(tool,limit)
	if typeof(raw) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(raw)) or float(raw)!=floorf(float(raw)):
		return 0
	return int(clampf(float(raw),0.0,float(limit)))

static func decode(raw:Variant)->Dictionary:
	var result:Dictionary={}
	if raw is Dictionary:
		for tool:String in MAX_USES:
			if raw.has(tool): result[tool]=remaining(raw,tool)
	return result

# Mutate only at the successful block-break callback. No damage, UI event
# or pending native publication is allowed to spend condition.
static func spend(ledger:Dictionary,tool:String)->bool:
	var left:=remaining(ledger,tool)
	if left<=0: return false
	ledger[tool]=left-1
	return true

static func restore(ledger:Dictionary,tool:String)->void:
	if MAX_USES.has(tool): ledger.erase(tool)
