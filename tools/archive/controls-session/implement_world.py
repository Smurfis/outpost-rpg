from pathlib import Path
import json

ROOT = Path(__file__).parent / 'diablo-controls'
def edit(path, transform):
    p = ROOT / path
    p.write_text(transform(p.read_text(encoding='utf-8')), encoding='utf-8', newline='\n')
def function(text, name, body):
    start = text.index('func ' + name + '(')
    end = text.find('\nfunc ', start + 5)
    return text[:start] + body.rstrip() + '\n\n' + (text[end+1:] if end >= 0 else '')

def game(text):
    text = function(text, '_mesh_asset', '''func _mesh_asset(id: String, where: Vector3, size_factor: float = 1.0, angle: float = 0.0) -> void:
	if id in ["oak_tree", "rock_deposit"]:
		spawn_resource(self, "wood" if id == "oak_tree" else "stone", where, 1, true)
		return
	if not prop_placement.available(where, 0.8):
		return
	var chest = WORLD_OBJECT.new()
	add_child(chest)
	chest.position = where
	var art: MeshInstance3D = VOXEL_PROPS.crate()
	art.scale = Vector3.ONE * size_factor
	art.rotation.y = angle
	chest.setup(self, "camp_crate_%s_%s" % [where.x, where.z], "Supply chest", "chest", art, {"wood": 2, "fiber": 2})
	prop_placement.reserve(where, 0.8, chest)
''')
    # All starter resource paths go through the same footprint allocator.
    begin = text.index('func _resources()')
    end = text.index('\nfunc _enemies()', begin)
    section = text[begin:end]
    import re
    section = re.sub(r'\t\tvar (tree|rock|bush|berry) = NODE.new\(\)\n\t\tadd_child\(\1\)\n\t\t\1.position = pos\n\t\t\1.setup\("(\w+)"\)', lambda m: '\t\tspawn_resource(self, "'+m[2]+'", pos, 1, true)', section)
    section = section.replace('\t\t\tvar node = NODE.new()\n\t\t\tadd_child(node)\n\t\t\tnode.position = pos\n\t\t\tnode.setup(str(item_id))', '\t\t\tspawn_resource(self, str(item_id), pos, 1, true)')
    section = section[:section.index('\n\t# The wider Fields')]
    text = text[:begin] + section + '\n' + text[end:]
    begin = text.index('\t# Decorative shrubs and wildflowers')
    end = text.index('\t# Details: timber palisade', begin)
    text = text[:begin] + '''\t# Every visible bush is now a harvestable, spaced against all other props.
	var rng := RandomNumberGenerator.new()
	rng.seed = 512309
	for i in range(20):
		var site := Vector3(rng.randf_range(-21.0, 21.0), 0, rng.randf_range(-21.0, 21.0))
		if absf(site.x) > 6.0 or absf(site.z) > 6.0:
			spawn_resource(self, "herbs" if i % 4 == 0 else "fiber", site)
''' + text[end:]
    # Replace overlapping decorative fence/crate piles with deliberate resource bundles.
    begin = text.index('\t# Details: timber palisade')
    end = text.index('\t# Make the Fields truly walkable.', begin)
    text = text[:begin] + '''\t# Deliberate counted timber/stone bundles replace untracked overlapping props.
	spawn_resource(self, "wood", Vector3(-10, 0, 7), 3, true)
	spawn_resource(self, "stone", Vector3(3, 0, 11), 2, true)
	# A real NPC demonstrates the same range-checked world interaction contract.
	var guide = WORLD_OBJECT.new()
	add_child(guide)
	guide.position = Vector3(0, 0, 4.5)
	var guide_art := Node3D.new()
	for part_id in ["adventurer_torso", "adventurer_head"]:
		var piece: MeshInstance3D = preload("res://scripts/voxel/voxel_character.gd").create_part(part_id)
		if piece != null:
			if part_id == "adventurer_head":
				piece.position.y = 1.89
			guide_art.add_child(piece)
	guide.setup(self, "camp_guide", "Outpost guide", "npc", guide_art)
	guide.message = "Gather fibre, craft a Shrimp net at the Workbench, then fish coastal pools. Cook shrimp at the Campfire."
	prop_placement.reserve(guide.position, 0.6, guide)
''' + text[end:]
    # Shelter remains a structure, but can be inspected directly.
    text = text.replace('\t\tadd_child(shelter)', '''\t\tvar shelter_object = WORLD_OBJECT.new()
	\tadd_child(shelter_object)
	\tshelter_object.position = shelter.position
	\tshelter.position = Vector3.ZERO
	\tshelter_object.setup(self, "camp_shelter", "Camp shelter", "inspect", shelter)
	\tshelter_object.message = "Outpost shelter. Nearby stations craft equipment and cook food."''', 1)
    text = text.replace('site.y = terrain_surface._tile_height(floori(site.x), floori(site.z)) + 0.055', 'site.y = -2.78 if kind == "shrimp" else terrain_surface._tile_height(floori(site.x), floori(site.z)) + 0.055')
    text = text.replace('"quick_slots": quick_slots}', '"quick_slots": quick_slots, "opened_world_objects": opened_world_objects}')
    text = text.replace('\tmana = clampf(float(data.get("mana", MAX_MANA)), 0.0, MAX_MANA)', '\tif data.get("opened_world_objects", {}) is Dictionary:\n\t\topened_world_objects = data["opened_world_objects"].duplicate(true)\n\tmana = clampf(float(data.get("mana", MAX_MANA)), 0.0, MAX_MANA)')
    text = text.replace('else ["meal", "stew"])', 'else FOOD_IDS)')
    text = text.replace('if active_quick_tool not in QUICK_TOOL_IDS or ', 'if (active_quick_tool not in QUICK_TOOL_IDS and active_quick_tool != "shrimp_net") or ')
    return text
edit('scripts/game.gd', game)

def biome(text):
    text = function(text, '_spawn_chunk_interactables', '''func _spawn_chunk_interactables(chunk_x: int, chunk_z: int) -> Node3D:
	var game: Node = get_parent()
	if game == null or not game.has_method("spawn_resource"):
		return null
	var container := Node3D.new()
	container.name = "ChunkInteractables_%d_%d" % [chunk_x, chunk_z]
	add_child(container)
	var kinds: Array[String] = ["wood", "wood", "stone", "fiber", "berries", "iron", "coal", "clay", "herbs", "mushrooms", "reeds"]
	# Global six-metre cells have enough separation even across chunk borders.
	# Coordinate-derived seeds mean stream/load order never changes candidates.
	for x in range(chunk_x + 3, chunk_x + CHUNK_SIZE, 6):
		for z in range(chunk_z + 3, chunk_z + CHUNK_SIZE, 6):
			if maxf(absf(x), absf(z)) < 27.0 or _coast_margin(x, z) < SAND_GRASS_BAND:
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = absi(world_seed * 43 + x * 2257 + z * 4861)
			var site := Vector3(x + rng.randf_range(-0.25, 0.25), 0, z + rng.randf_range(-0.25, 0.25))
			var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
			var count: int = rng.randi_range(2, 3) if rng.randf() < 0.20 else 1
			# Reserve the possible portal footprint regardless of load order.
			var center := Vector2(chunk_x + CHUNK_SIZE * 0.5, chunk_z + CHUNK_SIZE * 0.5)
			var has_gate: bool = posmod((chunk_x + 101) * 37 + (chunk_z + 101) * 43 + world_seed, 13) == 0
			if has_gate and Vector2(site.x, site.z).distance_to(center) < 3.5 + game.PLACEMENT.radius_for(kind, count):
				continue
			game.spawn_resource(container, kind, site, count)
	# One shallow, shore-reachable pool per coastal chunk. Shrimp are the
	# first fish; deep ocean never spawns an unreachable fishing target.
	var pool_placed: bool = false
	if stream_enabled:
		for x in range(chunk_x + 1, chunk_x + CHUNK_SIZE - 1):
			for z in range(chunk_z + 1, chunk_z + CHUNK_SIZE - 1):
				var margin: float = _coast_margin(x + 0.5, z + 0.5)
				if margin < -1.2 or margin > -0.1 or pool_placed:
					continue
				var node = game.spawn_resource(container, "shrimp", Vector3(x + 0.5, SEA_LEVEL, z + 0.5))
				pool_placed = node != null
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed + chunk_x * 731 + chunk_z * 193)
	var hero = game.get("hero")
	var center := Vector3(chunk_x + 6, 0, chunk_z + 6)
	if hero != null and rng.randf() < 0.19 and maxf(absf(center.x), absf(center.z)) > 32 and _coast_margin(center.x, center.z) >= SAND_GRASS_BAND and game.prop_placement.available(center, 0.7):
		var boar = WILD_BOAR.new()
		container.add_child(boar)
		center.y = _tile_height(floori(center.x), floori(center.z)) + 0.08
		boar.setup(game, hero, center)
	if container.get_child_count() == 0:
		container.queue_free()
		return null
	return container
''')
    text = function(text, '_chunk_decoration', '''func _chunk_decoration(_chunk_x: int, _chunk_z: int) -> MeshInstance3D:
	# Resource-shaped scenery now belongs to the harvestable population.
	return null
''')
    text = function(text, '_chunk_foliage', '''func _chunk_foliage(_chunk_x: int, _chunk_z: int) -> MeshInstance3D:
	# Avoid a second, unharvestable copy of visible trees.
	return null
''')
    text = function(text, '_make_fields_scenery', '''func _make_fields_scenery() -> void:
	for x in range(-48, 48, CHUNK_SIZE):
		for z in range(-48, 48, CHUNK_SIZE):
			_spawn_chunk_interactables(x, z)
''')
    return text
edit('scripts/voxel/voxel_biome.gd', biome)

p = ROOT / 'data/recipes.json'
recipes = json.loads(p.read_text())
recipes += [dict(id='shrimp_net', name='Shrimp Net', result='shrimp_net', amount=1, station='workbench', seconds=2.0, strokes=3, category='Tools', desc='Your first fishing net. Equip it to catch shrimp in coastal pools.', ingredients={'fiber': 6}), dict(id='cooked_shrimp', name='Cook Shrimp', result='cooked_shrimp', amount=1, station='campfire', seconds=1.8, strokes=3, category='Food', desc='Cook your first fish. Restores 30 HP; assign to the Food slot.', ingredients={'shrimp': 2})]
p.write_text(json.dumps(recipes, indent=2)+'\n', encoding='utf-8')
p = ROOT / 'data/resources.json'
resources = json.loads(p.read_text())
resources.append(dict(id='shrimp', display='Raw shrimp', rarity='Common', harvest='Shrimp net', station='campfire'))
p.write_text(json.dumps(resources, indent=2)+'\n', encoding='utf-8')

edit('scripts/inventory/carry_capacity.gd', lambda t: t.replace('"meal":0.65,', '"shrimp":0.15, "cooked_shrimp":0.20, "shrimp_net":0.8,\n\t"meal":0.65,'))
edit('scripts/menu.gd', lambda t: t.replace('"meal", "tonic", "stew"', '"meal", "tonic", "stew", "cooked_shrimp"').replace('var item_ids: Array = [', 'var item_ids: Array = ["shrimp", "shrimp_net", "cooked_shrimp", '))
edit('scripts/ui/albion_inventory_window.gd', lambda t: t.replace('"tool_forage"]', '"tool_forage", "tool_fishing"]').replace('"tool_forage":"FORAGING"', '"tool_fishing":"FISHING", "tool_forage":"FORAGING"').replace('"tool_forage": "satchel"', '"tool_forage": "satchel", "tool_fishing": "shrimp_net"').replace('"meal", "tonic", "stew"', '"meal", "tonic", "stew", "cooked_shrimp"').replace('var amount: float = 65.0 if selected_id == "tonic" else 75.0 if selected_id == "stew" else 40.0', 'var amount: float = game.healing_for(selected_id)').replace('var heading: String = label + "  ×%d" % quantity', 'var heading: String = preload("res://scripts/interaction/inspection.gd").item(game, id)').replace('result += "\\nTap to inspect"', 'result += "\\nSelect to inspect or assign"'))

print('World, spacing, recipes, inventory and save adapters updated.')
