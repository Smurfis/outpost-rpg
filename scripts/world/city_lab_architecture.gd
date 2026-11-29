extends RefCounted
## Deterministic, bounded detailing of an already validated WFC/BSP city.
## Existing material IDs remain compatible with the Creator and prefab formats.
const STYLES := ["goblin","dwarven","skeletal"]
const LOT := 8
const SIZE := 88

func apply(plan, style: String) -> void:
	if not style in STYLES: return
	_paint_roads(plan)
	for lot: Vector2i in plan.districts:
		var kind: String = plan.districts[lot]
		if kind == "house" or kind == "tower" or kind == "ruin":
			_facade(plan,lot,kind,style)
		if kind == "house":
			_interior(plan,lot,style)
		if kind == "market":
			_market(plan,lot,style)
		if plan.entrances.has(lot):
			_approach(plan,lot)
	# Give the central keep a readable processional floor without blocking BSP doors.
	for i in range(33,55):
		_pave(plan,Vector2i(44,i),1)
		_pave(plan,Vector2i(i,44),1)

func _pave(plan,p: Vector2i,material: int) -> void:
	if p.x < 0 or p.y < 0 or p.x >= SIZE or p.y >= SIZE: return
	if plan.walkable(p):
		plan.blocks[Vector3i(p.x,plan.height_at(p),p.y)] = material

func _paint_roads(plan) -> void:
	# Keep reserved road lots walkable but paint a narrower connected street.
	# Gate approaches are wider; unused shoulders retain the local ground palette.
	for lot: Vector2i in plan.region.road_lots:
		var wide := lot.x == 5 or lot.y == 5
		var radius := 2 if wide else 1
		for z in range(LOT):
			for x in range(LOT):
				var local := Vector2i(x,z)
				var center := Vector2i(4,4)
				var delta := local-center
				var street := absi(delta.x)<=radius and absi(delta.y)<=radius
				for d: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
					var next := lot+d
					var linked: bool = plan.region.road_lots.has(next)
					if lot in [Vector2i(5,3),Vector2i(5,7),Vector2i(3,5),Vector2i(7,5)] and plan.region.is_keep(next):
						linked = true
					if (next.x<0 or next.y<0 or next.x>=11 or next.y>=11) and wide:
						linked = true
					if not linked: continue
					if d.x!=0 and delta.x*d.x>=0 and absi(delta.y)<=radius: street = true
					if d.y!=0 and delta.y*d.y>=0 and absi(delta.x)<=radius: street = true
				_pave(plan,lot*LOT+local,1 if street else 0)

func _approach(plan,lot: Vector2i) -> void:
	var door: Vector2i = plan.entrances[lot]
	var origin := lot*LOT
	var local := door-origin
	var d := Vector2i.ZERO
	if local.x == 1: d = Vector2i.LEFT
	elif local.x == 6: d = Vector2i.RIGHT
	elif local.y == 1: d = Vector2i.UP
	elif local.y == 6: d = Vector2i.DOWN
	if d == Vector2i.ZERO: return
	for i in range(8):
		_pave(plan,door+d*i,1)
	_pave(plan,door-d,1)

func _facade(plan,lot: Vector2i,kind: String,style: String) -> void:
	var origin := lot*LOT
	var h: int = int(plan.prefabs[kind]["height"])
	for z in range(1,7):
		for x in range(1,7):
			if x != 1 and x != 6 and z != 1 and z != 6: continue
			var p := origin+Vector2i(x,z)
			var y: int = plan.height_at(p)
			# Never close sockets or ruined corners.
			if not plan.blocks.has(Vector3i(p.x,y+1,p.y)): continue
			var corner := (x == 1 or x == 6) and (z == 1 or z == 6)
			plan.blocks[Vector3i(p.x,y+1,p.y)] = 2
			for dy in range(2,h+1):
				var v := Vector3i(p.x,y+dy,p.y)
				if not plan.blocks.has(v): continue
				if corner:
					plan.blocks[v] = 3 if style != "goblin" else 4
				elif dy == h:
					plan.blocks[v] = 3
				elif style == "skeletal" and posmod(x+z+dy,3)==0:
					plan.blocks[v] = 4
				elif style == "dwarven":
					plan.blocks[v] = 2
				elif posmod(x+z+dy,4)==0:
					plan.blocks[v] = 3
			# Recessed high window and roof trim. Keep interiors open to the isometric camera.
			if kind != "ruin" and h >= 3:
				if not corner and (x == 4 or z == 4):
					plan.blocks.erase(Vector3i(p.x,y+h,p.y))
				else:
					plan.blocks[Vector3i(p.x,y+h+1,p.y)] = 6 if style == "goblin" else 3
			if kind == "house" and corner and style == "goblin" and (x+z)%3==0:
				plan.blocks[Vector3i(p.x,y+h+2,p.y)] = 4
			if kind == "tower" and corner:
				plan.blocks[Vector3i(p.x,y+h+2,p.y)] = 6

func _interior(plan,lot: Vector2i,style: String) -> void:
	var origin := lot*LOT
	for z in range(2,6):
		for x in range(2,6):
			_pave(plan,origin+Vector2i(x,z),4 if style=="goblin" else 2)
	# Deterministic residential/workshop/storage roles; the central cross stays clear.
	var digest := ("%d:%d:%d:%d:%d:purpose" % [plan.region.seed_value,plan.region.region_x,plan.region.region_z,lot.x,lot.y]).sha256_buffer()
	var role: int = int(digest[0])%3
	var positions: Array[Vector2i] = [Vector2i(2,2),Vector2i(5,5)] if role != 1 else [Vector2i(2,5),Vector2i(5,5)]
	for local: Vector2i in positions:
		var p := origin+local
		var y: int = plan.height_at(p)
		if not plan.walkable(p): continue
		plan.blocks[Vector3i(p.x,y+1,p.y)] = 3 if role==1 else 4
		if role==2 or (role==1 and local==positions[0]):
			plan.blocks[Vector3i(p.x,y+2,p.y)] = 6 if role==1 else 4

func _market(plan,lot: Vector2i,style: String) -> void:
	var origin := lot*LOT
	for z in range(2,6):
		for x in range(2,6):
			var p := origin+Vector2i(x,z)
			_pave(plan,p,1)
			var v := Vector3i(p.x,plan.height_at(p)+3,p.y)
			if plan.blocks.get(v,-1)==6 and (x+z)%2==0:
				plan.blocks[v] = 4 if style=="goblin" else 2
