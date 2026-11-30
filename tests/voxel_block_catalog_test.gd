extends SceneTree
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")

func _initialize() -> void:
	var tools := {"axe": 2.0, "pickaxe": 3.0}
	var ok := CATALOG.AIR == 0 and CATALOG.STONE == 1 and CATALOG.WOOD == 2
	ok = ok and CATALOG.choose_tool(1, true, tools) == "pickaxe"
	ok = ok and CATALOG.choose_tool(2, true, tools) == "axe"
	ok = ok and CATALOG.choose_tool(1, false, tools) == ""
	ok = ok and CATALOG.choose_tool(1, true, {"axe": 2.0}) == ""
	ok = ok and CATALOG.choose_tool(0, true, tools) == ""
	ok = ok and CATALOG.power(1, "pickaxe", tools) == 3.0
	ok = ok and CATALOG.power(1, "axe", tools) == 1.0
	ok = ok and CATALOG.power(2, "", tools) == 1.0
	ok = ok and not CATALOG.is_placeable(0) and not CATALOG.is_placeable(999)
	var equipment := {"tool_wood": "axe", "tool_mining": "pickaxe"}
	var owned := CATALOG.available_tools(equipment, {"axe": 1, "pickaxe": 0}, tools)
	ok = ok and owned.size() == 1 and owned.has("axe")
	ok = ok and CATALOG.available_tools({"tool_wood": ""}, {"axe": 1}, tools).is_empty()
	ok = ok and CATALOG.IDS == [1, 2, 3, 4]
	ok = ok and CATALOG.has_gravity(3) and not CATALOG.has_gravity(4)
	ok = ok and CATALOG.hardness(3) == 0.5 and CATALOG.hardness(4) == 0.8
	if not ok:
		push_error("VOXEL BLOCK CATALOG TEST FAILED")
		quit(1)
		return
	print("VOXEL BLOCK CATALOG TEST PASS")
	quit(0)
