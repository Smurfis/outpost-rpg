extends RefCounted
## Stable IDs in the existing SQLite worlds. Never reorder or reuse these IDs.
## Shape and physical behaviour are independent of material/tool suitability.
const AIR := 0
const STONE := 1
const WOOD := 2
const SAND := 3
const DIRT := 4
const IDS := [STONE, WOOD, SAND, DIRT]
const BLOCKS := {
	STONE: {"name": "Stone", "hardness": 2.4, "tool": "pickaxe", "color": Color("#819368"), "shape": "cube", "gravity": false},
	WOOD: {"name": "Wood", "hardness": 1.3, "tool": "axe", "color": Color("#ba8c56"), "shape": "cube", "gravity": false},
	SAND: {"name": "Sand", "hardness": 0.5, "tool": "", "color": Color("#dfc18a"), "shape": "cube", "gravity": true},
	DIRT: {"name": "Dirt", "hardness": 0.8, "tool": "", "color": Color("#8b6546"), "shape": "cube", "gravity": false}
}

static func is_placeable(id: int) -> bool:
	return BLOCKS.has(id)

static func display_name(id: int) -> String:
	return str(BLOCKS.get(id, {}).get("name", "Unknown"))

static func hardness(id: int) -> float:
	return float(BLOCKS.get(id, {}).get("hardness", 0.0))

static func tint(id: int) -> Color:
	return BLOCKS.get(id, {}).get("color", Color.WHITE)

static func preferred_tool(id: int) -> String:
	return str(BLOCKS.get(id, {}).get("tool", ""))

static func choose_tool(id: int, smart: bool, available: Dictionary) -> String:
	var preferred := preferred_tool(id)
	return preferred if smart and not preferred.is_empty() and float(available.get(preferred, 0.0)) > 0.0 else ""

static func power(id: int, equipped: String, available: Dictionary) -> float:
	if equipped.is_empty() or equipped != preferred_tool(id):
		return 1.0
	return maxf(1.0, float(available.get(equipped, 0.0)))

## Read the existing Outpost equipment slot names. The caller owns inventory
## and balancing; this adapter never invents a tool the player does not own.
static func available_tools(equipment: Dictionary, inventory: Dictionary, powers: Dictionary) -> Dictionary:
	var result := {}
	for tool_id in ["axe", "pickaxe"]:
		var slot := "tool_wood" if tool_id == "axe" else "tool_mining"
		if str(equipment.get(slot, "")) == tool_id and int(inventory.get(tool_id, 0)) > 0:
			var value := float(powers.get(tool_id, 0.0))
			if value > 0.0:
				result[tool_id] = value
	return result

static func has_gravity(id: int) -> bool:
	return bool(BLOCKS.get(id, {}).get("gravity", false))
