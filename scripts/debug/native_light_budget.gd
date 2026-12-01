extends RefCounted
## Opt-in local-light shadow experiment. Never change illumination,
## discovery distance, collision, terrain visibility or the shared player.
static func mode_from_args(args: PackedStringArray) -> String:
	var mode := "default"
	for arg in args:
		if arg.begins_with("--native-torch-shadows="):
			var requested := arg.get_slice("=",1)
			if requested in ["default","off"]:
				mode = requested
	return mode

static func lights_in(root: Node) -> Array[Light3D]:
	var result: Array[Light3D] = []
	if not is_instance_valid(root):
		return result
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is Light3D:
			result.append(node as Light3D)
		for child in node.get_children():
			pending.append(child)
	return result

static func apply(root: Node, mode: String) -> int:
	var lights := lights_in(root)
	if mode == "off":
		for light in lights:
			light.shadow_enabled = false
	return lights.size()

static func stats(root: Node) -> Dictionary:
	var result := {"lights":0,"shadow_enabled":0,"visible_lights":0,"visible_shadow_lights":0}
	for light in lights_in(root):
		result.lights += 1
		if light.shadow_enabled:
			result.shadow_enabled += 1
		if light.is_visible_in_tree():
			result.visible_lights += 1
			if light.shadow_enabled:
				result.visible_shadow_lights += 1
	return result
