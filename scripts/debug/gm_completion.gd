extends RefCounted
## Local command completion only: never executes or grants permissions.
const COMMANDS=preload("res://scripts/debug/gm_commands.gd")
const NAMES=[".cam",".camera",".city",".cyclops",".clear",".bench",".despawn",".floors",".give",".heal",".help",".home",".island",".map",".mine",".mountain",".perf",".pos",".renderer",".render",".spawn",".speed",".time",".tp",".visibility",".where"]
const CAMERA_ACTIONS=["lock","unlock","toggle","status","true","false"]

static func options(command: String,args: PackedStringArray,game: Node) -> Array:
	if args.is_empty():
		match command:
			".cam", ".camera": return CAMERA_ACTIONS+["zoom","rotation"]
			".render": return ["status","scale","shadows","water","foliage","cutaway"]
			".bench": return ["start","report","stop"]
			".mine": return ["status","report","ready","renew"]
			".map": return ["islands"]
			".spawn", ".despawn": return ["overlord"]
			".time": return ["day","night","dawn","dusk"]
			".speed", ".island": return ["1","2","3"]
			".give":
				if not is_instance_valid(game): return []
				var items: Array=game.inventory.keys()
				items.sort()
				return items
	elif args.size()==1:
		if command in [".cam",".camera"] and args[0] in ["zoom","rotation"]: return CAMERA_ACTIONS
		if command==".render" and args[0]=="scale": return ["100","95","90","85","75","67","50"]
		if command==".render" and args[0]=="shadows": return ["on","off","default","4096","2048","1024"]
		if command==".render" and args[0]=="water": return ["on","off"]
		if command==".render" and args[0] in ["foliage","cutaway"]: return ["on","off"]
		if command==".map" and args[0]=="islands": return ["true","false"]
		if command==".give" and is_instance_valid(game) and game.inventory.has(args[0]): return ["1","5","10","20","50","99"]
	return []

## Return only the untyped suffix. Exact command names lead directly to
## their arguments, while partial command names offer name matches.
static func suffixes(raw: String,game: Node) -> PackedStringArray:
	var result:=PackedStringArray()
	if not COMMANDS.enabled() or not raw.begins_with(".") or raw.length()>180: return result
	var words:=raw.to_lower().split(" ",false)
	if words.is_empty(): return result
	var trailing:=raw.ends_with(" ")
	var command:=words[0]
	if words.size()==1 and not trailing and not NAMES.has(command):
		for name: String in NAMES:
			if name.begins_with(command): result.append(name.substr(command.length()))
		return result
	if not NAMES.has(command): return result
	var previous:=PackedStringArray()
	var prefix: String=""
	var separator: String=""
	if words.size()==1 and not trailing:
		separator=" "
	else:
		for i in range(1,words.size() if trailing else words.size()-1): previous.append(words[i])
		if not trailing: prefix=words[words.size()-1]
	for candidate in options(command,previous,game):
		var value:=str(candidate)
		if value.begins_with(prefix) and value.length()>prefix.length():
			var suffix:=separator+value.substr(prefix.length())
			if raw.length()+suffix.length()<=180: result.append(suffix)
	# An exact subcommand can suggest its next argument without requiring
	# an extra space, e.g. .cam zoom -> .cam zoom lock.
	if not trailing and words.size()>1 and options(command,previous,game).has(prefix):
		previous.append(prefix)
		var next:=PackedStringArray()
		for candidate in options(command,previous,game):
			var suffix: String=" "+str(candidate)
			if raw.length()+suffix.length()<=180: next.append(suffix)
		if not next.is_empty(): return next
	return result
