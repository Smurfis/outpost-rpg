extends Node
## Shared exploration/marker truth. Camera movement never reveals cells.
signal changed
const UNDERGROUND = preload("res://scripts/map/underground_map_data.gd")
var underground_map := UNDERGROUND.new()
const CACHE = preload("res://scripts/map/overworld_map_cache.gd")
const ZONES = preload("res://scripts/world/outpost_zone_names.gd")
const RARITY = preload("res://scripts/dungeons/dungeon_rarity.gd")
const CELL: int = 4
const REVEAL_RADIUS: float = 18.0
const LIVE_RADIUS: float = 24.0
const DISCOVERY_PAGE:int=64 # 256 world blocks per side, 512 bytes per explored region
var game: Node
var biome: Node
var cache: RefCounted
var world_id: String
var discovered: Dictionary = {}
var known: Dictionary = {}
var scenery: Dictionary = {}
var chunk_versions: Dictionary = {}
var creatures: Array[Dictionary] = []
var resources: Array[Dictionary] = []
var preferences: Dictionary = {"mobs": true, "stations": true, "portals": true, "zones": true, "resources": false, "resource_type": "all"}
var revision: int = 0
var clock: float = 0.0
var save_clock: float = 0.0
var dirty: bool = false

func setup(owner_game: Node) -> void:
	game = owner_game
	biome = game.get_node_or_null("VoxelAtmosphere")
	if biome == null:
		return
	world_id = ("underground-v1:%s" if OS.get_environment("OUTPOST_UNDERGROUND_CITY")=="1" else "continental-v2:%s") % str(biome.world_seed) if is_instance_valid(biome.get("continental_world")) else "fields:%s" % str(biome.world_seed)
	if bool(get_tree().root.get_meta("outpost_classic_restoration",false)):
		world_id="restored-archipelago-v1:%s"%str(biome.world_seed)
	cache = CACHE.new(biome)

func in_overworld() -> bool:
	var dungeon: Node = game.get_node_or_null("Dungeons")
	return dungeon == null or dungeon.active_instance == null

# Map records remain logical coordinates even if the live physical
# scene is rebased. Map UI callers can obtain a logical hero position here.
func world_position(scene_at:Vector3)->Vector3:
	var mainland:Variant=biome.get("continental_world") if is_instance_valid(biome) else null
	return mainland.world_position(scene_at) if is_instance_valid(mainland) else scene_at

func hero_world_position()->Vector3:
	return world_position(game.hero.global_position)

func cell_at(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.z / CELL))

func inside(point: Vector3) -> bool:
	return point.is_finite() and biome != null and absf(point.x) < biome.map_world_half and absf(point.z) < biome.map_world_half

func visibility_at(point: Vector3) -> int:
	if not inside(point) or not discovered.has(cell_at(point)):
		return 0
	if in_overworld() and Vector2(point.x - hero_world_position().x, point.z - hero_world_position().z).length() <= REVEAL_RADIUS:
		return 2
	return 1

func _process(delta: float) -> void:
	if biome == null or game.hero == null:
		return
	if game.has_method("travel_pending") and game.travel_pending():
		creatures.clear()
		resources.clear()
		return
	clock += delta
	save_clock += delta
	if clock >= 0.5:
		clock = 0.0
		if in_overworld():
			observe_player()
			if underground_active():
				creatures.clear()
				resources.clear()
			else: refresh_entities()
		else:
			creatures.clear()
			resources.clear()
	if dirty and save_clock >= 10.0:
		save_clock = 0.0
		game._save()

func underground_active() -> bool:
	var world: Variant = biome.get("continental_world") if is_instance_valid(biome) else null
	if not is_instance_valid(game.hero): return false
	var at:Vector3=hero_world_position()
	if bool(get_tree().root.get_meta("outpost_classic_restoration",false)):
		if game.hero.swimming: return false
		var islands:Variant=biome.get("archipelago") if is_instance_valid(biome) else null
		if is_instance_valid(world) and world.native_cave_owner_at(at):
			return is_instance_valid(islands) and at.y<float(islands.height_at(floori(at.x),floori(at.z)))-1.8
		if is_instance_valid(islands) and islands.has_chunk_at(at.x,at.z) and islands.terrain.caves.has_cave(floori(at.x),floori(at.z)):
			if at.y<islands.height_at(floori(at.x),floori(at.z))-0.8: return true
	return is_instance_valid(world) and world.is_underground(at)

func observe_player() -> void:
	# A shifted root during travel can place the old actor far from the
	# destination. Only reveal ground after actual collision admission.
	if game.has_method("travel_pending") and game.travel_pending(): return
	var point: Vector3 = hero_world_position()
	if not point.is_finite(): return
	if underground_active():
		var discovered_floor:bool=false
		if bool(get_tree().root.get_meta("outpost_classic_restoration",false)):
			if game.hero.is_on_floor():
				var foot:=Vector3i(floori(point.x),floori(point.y+0.15),floori(point.z))
				var world:Variant=biome.get("continental_world")
				# Preserve legacy cave discovery, but a transferred/native
				# floor requires current permanent physical readiness.
				var physical:bool=is_instance_valid(world) and (world.contains(point.x,point.z) or world.native_cave_owner_at(point))
				if not physical or world.native_navigation_cell_ready(foot):
					discovered_floor=underground_map.record_visited(foot)
		else:
			discovered_floor=underground_map.observe(biome.continental_world,point)
		if discovered_floor:
			dirty=true
			changed.emit()
		return
	if not inside(point):
		return
	var center := cell_at(point)
	var added := false
	for z in range(-5, 6):
		for x in range(-5, 6):
			var cell := center + Vector2i(x, z)
			var at := Vector3((cell.x + 0.5) * CELL, 0, (cell.y + 0.5) * CELL)
			if not inside(at) or Vector2(at.x - point.x, at.z - point.z).length() > REVEAL_RADIUS:
				continue
			if not discovered.has(cell):
				discovered[cell] = true
				_touch_chunk(at)
				added = true
	var zone: String = ZONES.resolve(point, biome)
	remember("zone:" + zone, zone, "zones", point)
	var mainland:Variant=biome.get("continental_world")
	if is_instance_valid(mainland) and mainland.source.camps_enabled:
		var camp:Dictionary=mainland.source.camp_at(floori(point.x),floori(point.z))
		if not camp.is_empty():
			var address:Array=camp.cell
			var camp_at:=Vector3(address[0]+0.5,address[1],address[2]+0.5)
			remember(camp.id,"Goblin Encampment","zones",camp_at)
	if added:
		revision += 1
		dirty = true
		changed.emit()

func remember(id: String, label: String, category: String, point: Vector3, extra: Dictionary = {}) -> void:
	if known.has(id) or visibility_at(point) == 0:
		return
	var record := {"id": id, "label": label, "category": category, "position": point}
	record.merge(extra)
	known[id] = record
	_touch_chunk(point)
	# POIs change map-only geometry and must invalidate the relief schedule
	# even when the player has not moved or revealed a new terrain cell.
	revision += 1
	dirty = true
	changed.emit()

func _touch_chunk(point: Vector3) -> void:
	var key := Vector2i(floori(point.x / CACHE.CHUNK_SIZE), floori(point.z / CACHE.CHUNK_SIZE))
	chunk_versions[key] = int(chunk_versions.get(key, 0)) + 1

# Rebuild only the affected map chunks, including previously explored
# water cells cached before a dynamically generated settlement appeared.
func invalidate_terrain_region(bounds: Rect2i) -> void:
	if cache == null or bounds.size.x <= 0 or bounds.size.y <= 0: return
	var first := Vector2i(floori(float(bounds.position.x)/CACHE.CHUNK_SIZE),floori(float(bounds.position.y)/CACHE.CHUNK_SIZE))
	var last := Vector2i(floori(float(bounds.end.x-1)/CACHE.CHUNK_SIZE),floori(float(bounds.end.y-1)/CACHE.CHUNK_SIZE))
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var key := Vector2i(x,z)
			cache.invalidate(key)
			chunk_versions[key] = int(chunk_versions.get(key,0))+1
	revision += 1
	changed.emit()

func refresh_entities() -> void:
	creatures.clear()
	resources.clear()
	var city: Variant = biome.get("experimental_city")
	if is_instance_valid(city):
		var marker: Dictionary = city.map_marker()
		if not marker.is_empty():
			remember(marker.id,marker.label,"zones",marker.position)
	for id in game.stations:
		var station: Node3D = game.stations[id]
		remember("station:" + id, str(id).capitalize(), "stations", world_position(station.global_position))
	var dungeon: Node = game.get_node_or_null("Dungeons")
	if dungeon != null:
		for id in dungeon.entrances:
			var portal: Node3D = dungeon.entrances[id]
			remember("portal:" + id, portal.dungeon_title, "portals", world_position(portal.global_position), {"quality": portal.quality})
	# Only currently loaded client entities are eligible. No seed-spawned mobs.
	for entity in get_tree().get_nodes_in_group("map_creatures"):
		if not entity.has_method("map_record"):
			continue
		var record: Dictionary = entity.map_record()
		if record.get("dimension", "") != "overworld" or not record.get("alive", false) or not record.get("visible_on_radar", false):
			continue
		var at: Vector3 = world_position(record.position)
		record["position"]=at
		if visibility_at(at) != 2 or at.distance_to(hero_world_position()) > LIVE_RADIUS:
			continue
		record["entity"] = weakref(entity)
		creatures.append(record)
		if creatures.size() >= 64:
			break
	var scenery_changed := false
	for resource in get_tree().get_nodes_in_group("resources"):
		var at: Vector3 = world_position(resource.global_position)
		if visibility_at(at) != 2:
			continue
		var id: String = "%s:%d:%d" % [resource.kind, roundi(at.x * 10), roundi(at.z * 10)]
		if not resource.active:
			if scenery.erase(id):
				_touch_chunk(at)
				scenery_changed = true
			continue
		resources.append({"id": id, "position": at, "label": str(resource.kind).capitalize(), "category": "resources", "kind": resource.kind})
		if resource.kind not in ["wood", "stone", "iron", "coal", "clay"] or scenery.has(id):
			continue
		var dimensions := Vector3.ONE
		if resource.resource_body != null and resource.resource_body.get_child_count() > 0:
			dimensions = resource.resource_body.visual_dimensions * resource.global_basis.get_scale()
		scenery[id] = {"position": at, "kind": resource.kind, "size": dimensions}
		_touch_chunk(at)
		scenery_changed = true
	if scenery_changed:
		revision += 1
		dirty = true
		changed.emit()

func markers(close_zoom: bool = true) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in known.values():
		if preferences.get(entry.category, true) and visibility_at(entry.position) > 0:
			result.append(entry)
	if close_zoom and preferences.mobs:
		for record in creatures:
			var entity: Node = record.entity.get_ref()
			if entity == null or not entity.is_inside_tree() or entity.is_queued_for_deletion(): continue
			var live: Dictionary = entity.map_record()
			if live.alive and live.visible_on_radar and live.dimension == "overworld":
				live.position=world_position(live.position)
				if visibility_at(live.position)==2 and Vector3(live.position).distance_to(hero_world_position())<=LIVE_RADIUS:
					result.append(live)
	if close_zoom and preferences.resources:
		for entry in resources:
			if preferences.resource_type == "all" or entry.kind == preferences.resource_type:
				result.append(entry)
	return result

func search(query: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in known.values():
		if visibility_at(entry.position) > 0 and query.to_lower() in str(entry.label).to_lower():
			result.append(entry)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.label) < str(b.label))
	return result

# Preserve all explored terrain beyond the old 65,536-cell import
# limit. Negative cells use signed region origins and positive bit indices.
# Keep the legacy list for small maps and migrate large maps without
# changing the original fog/discovery runtime contract.
func _pack_discovery_pages()->Array:
	var pages:Dictionary={}
	for cell:Vector2i in discovered:
		var region:=Vector2i(cell.x>>6,cell.y>>6)
		if not pages.has(region):
			var empty:=PackedByteArray()
			empty.resize(512)
			pages[region]=empty
		var bits:PackedByteArray=pages[region]
		var index:int=(cell.y&63)*DISCOVERY_PAGE+(cell.x&63)
		bits[index>>3]=bits[index>>3]|(1<<(index&7))
		pages[region]=bits
	var result:Array=[]
	for region:Vector2i in pages:
		result.append([region.x,region.y,Marshalls.raw_to_base64(pages[region])])
	return result

func _restore_discovery_pages(raw:Variant)->void:
	if not raw is Array: return
	var extent:int=ceili(float(biome.map_world_half)/float(CELL*DISCOVERY_PAGE))
	var seen:Dictionary={}
	for row in raw:
		if not row is Array or row.size()!=3 or not row[2] is String or row[2].length()!=684: continue
		var valid:bool=true
		for axis:int in [0,1]:
			var value:Variant=row[axis]
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floorf(float(value)) or absi(int(value))>extent:
				valid=false
		if not valid: continue
		var region:=Vector2i(int(row[0]),int(row[1]))
		if seen.has(region): continue
		var bits:=Marshalls.base64_to_raw(row[2])
		if bits.size()!=512: continue
		seen[region]=true
		for byte_index:int in range(bits.size()):
			if bits[byte_index]==0: continue
			for bit:int in range(8):
				if (bits[byte_index]&(1<<bit))==0: continue
				var index:int=byte_index*8+bit
				var cell:=region*DISCOVERY_PAGE+Vector2i(index&63,index>>6)
				var at:=Vector3((cell.x+0.5)*CELL,0,(cell.y+0.5)*CELL)
				if inside(at): discovered[cell]=true

func export_state() -> Dictionary:
	var cells: Array = []
	var pages:Array=[]
	if discovered.size()>32768 and world_id.begins_with("restored-archipelago-v1:"):
		pages=_pack_discovery_pages()
	else:
		for cell in discovered:
			cells.append([cell.x, cell.y])
	var pins: Array = []
	for entry in known.values():
		var saved: Dictionary = entry.duplicate()
		var point: Vector3 = entry.position
		saved.position = [point.x, point.y, point.z]
		pins.append(saved)
	var objects: Array = []
	for id in scenery:
		var entry: Dictionary = scenery[id]
		objects.append({"id": id, "kind": entry.kind, "position": [entry.position.x, entry.position.y, entry.position.z], "size": [entry.size.x, entry.size.y, entry.size.z]})
	return {"schema": 1, "world_id": world_id, "cells": cells, "discovery_pages":pages, "known": pins, "scenery": objects, "preferences": preferences.duplicate(), "underground_cells": underground_map.export_cells()}

func import_state(data: Variant) -> void:
	underground_map.import_cells([])
	discovered.clear()
	known.clear()
	scenery.clear()
	chunk_versions.clear()
	if not data is Dictionary or data.get("schema") != 1 or data.get("world_id") != world_id:
		revision += 1
		changed.emit()
		return
	if world_id.begins_with("underground-v1:") or bool(get_tree().root.get_meta("outpost_classic_restoration",false)):
		underground_map.import_cells(data.get("underground_cells",[]),int(biome.map_world_half))
	if data.get("cells") is Array:
		for entry in data.cells.slice(0, 65536):
			if entry is Array and entry.size() == 2 and (entry[0] is int or entry[0] is float) and (entry[1] is int or entry[1] is float):
				var cell := Vector2i(int(entry[0]), int(entry[1]))
				var at := Vector3((float(cell.x) + 0.5) * CELL, 0.0, (float(cell.y) + 0.5) * CELL)
				# Never let malformed/off-island save cells enter relief.schedule:
				# a chunk outside the finite biome cannot ever finish sampling.
				if inside(at):
					discovered[cell] = true
	if world_id.begins_with("restored-archipelago-v1:"):
		_restore_discovery_pages(data.get("discovery_pages",[]))
	for list_id in ["known", "scenery"]:
		if not data.get(list_id) is Array:
			continue
		for entry in data[list_id].slice(0, 4096):
			if not entry is Dictionary or not entry.get("position") is Array or entry.position.size() != 3:
				continue
			var record: Dictionary = entry.duplicate()
			record.position = Vector3(float(entry.position[0]), float(entry.position[1]), float(entry.position[2]))
			if visibility_at(record.position) == 0:
				continue
			if list_id == "known" and record.get("category", "") in ["zones", "stations", "portals"] and record.get("label") is String:
				known[str(record.get("id", ""))] = record
			elif list_id == "scenery" and record.get("size") is Array and record.size.size() == 3 and record.get("kind", "") in ["wood", "stone", "iron", "coal", "clay"]:
				record.size = Vector3(float(record.size[0]), float(record.size[1]), float(record.size[2])).clamp(Vector3.ONE * 0.1, Vector3.ONE * 20)
				scenery[str(record.get("id", ""))] = record
	if data.get("preferences") is Dictionary:
		for key in preferences:
			if key == "resource_type":
				preferences[key] = str(data.preferences.get(key, "all"))
			elif data.preferences.get(key) is bool:
				preferences[key] = data.preferences[key]
	revision += 1
	changed.emit()
