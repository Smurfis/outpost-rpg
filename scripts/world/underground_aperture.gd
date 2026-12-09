extends Node3D
## The mask stores the lowest hidden voxel in each column. Its footprint
## follows camera rays from connected, supported air on the occupied level.
const Store = preload("res://scripts/world/voxel_section_store.gd")
const SIZE := 96
const ROOM=preload("res://scripts/world/connected_room_cells.gd")
const RADIUS := 14
const ROOM_BUDGET:=640
const GEOLOGY_RADIUS := 16
const REACH := 30
const FOOT_CLEARANCE_LENGTH:=6.0
const FOOT_CLEARANCE_WIDTH:=2.5
const ORBIT_SLOPE:=20.0/26.25
const NONE := 255
const DIRECTIONS := [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]
var mask := PackedByteArray()
var air_band := PackedByteArray()
var air_texture: ImageTexture
var origin := Vector3i.ZERO
var texture: ImageTexture
var last_cell := Vector3i.MAX
var last_heading := -1
var last_revision := -1
var edges := MeshInstance3D.new()
var blocker := StaticBody3D.new()
var shape := CollisionShape3D.new()
var rebuilds := 0
var peak_usec := 0
var room_cells:Array[Vector3i]=[]
var room_seed:=Vector3i.MAX
var room_revision:=-1

func _ready() -> void:
	add_child(edges)
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.vertex_color_is_srgb = true
	rock.roughness = 1.0
	edges.material_override = rock
	edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blocker.collision_layer = 16
	blocker.collision_mask = 0
	blocker.set_meta("visual_cut_edge",true)
	add_child(blocker)
	blocker.add_child(shape)

func close() -> void:
	if last_cell == Vector3i.MAX: return
	edges.mesh = null
	shape.shape = null
	last_cell = Vector3i.MAX
	mask.clear()
	air_band.clear()
	room_cells.clear()
	room_seed=Vector3i.MAX

func hides(point: Vector3, normal: Vector3) -> bool:
	if mask.is_empty(): return false
	var air := Vector3i((point+normal*0.015).floor())-origin
	if not normal.is_zero_approx():
		if air.x<0 or air.x>=SIZE or air.z<0 or air.z>=SIZE: return true
		var band := 2*(air.z*SIZE+air.x)
		if air.y<air_band[band] or air.y>=air_band[band+1]: return true
	var cell := Vector3i((point-normal*0.015).floor())-origin
	if cell.x<0 or cell.x>=SIZE or cell.z<0 or cell.z>=SIZE or mask.is_empty(): return false
	var limit := int(mask[cell.z*SIZE+cell.x])
	return limit!=NONE and cell.y>=limit

func _walkable(store: Store, p: Vector3i) -> bool:
	for dy in [-1,0,1]:
		if not store.generated.has(Store.section_key_at(p.x,p.y+dy,p.z)): return false
	return store.voxel_at(p+Vector3i.DOWN)!=0 and store.voxel_at(p)==0 and store.voxel_at(p+Vector3i.UP)==0

# Keep the existing mountain aperture, but lower the near foreground to
# foot level. The ramp follows camera yaw rather than a fixed world axis.
# Rear and distant rock keep the previous four-block contextual rim.
static func foreground_rim(offset:Vector2,direction:Vector2)->int:
	var ahead:=offset.dot(direction)
	var lateral:=absf(offset.cross(direction))
	if ahead<0.0 or ahead>FOOT_CLEARANCE_LENGTH or lateral>FOOT_CLEARANCE_WIDTH: return 4
	return clampi(floori(maxf(0.0,ahead-1.0)*ORBIT_SLOPE),0,4)

# Native island callers supply a committed-publication footprint predicate.
# No generated-only halo can become a connected room. No artificial caps
# are emitted into a transferred island until their atlas parity is proven.
func refresh(store: Store, material: ShaderMaterial, foot: Vector3i, yaw: float, revision: int, accept:Callable=Callable(), build_edges:bool=true) -> bool:
	var heading := posmod(roundi(yaw*32.0/TAU),32)
	if foot==last_cell and heading==last_heading and revision==last_revision: return not mask.is_empty()
	var seed:=foot
	if not _walkable(store,seed) or (accept.is_valid() and not accept.call(seed)):
		for dy in [-1,1,-2]:
			if _walkable(store,foot+Vector3i.UP*int(dy)) and (not accept.is_valid() or accept.call(foot+Vector3i.UP*int(dy))):
				seed=foot+Vector3i.UP*int(dy)
				break
	if not _walkable(store,seed) or (accept.is_valid() and not accept.call(seed)):
		close()
		return false
	var started := Time.get_ticks_usec()
	last_cell=foot
	last_heading=heading
	last_revision=revision
	origin=foot-Vector3i(SIZE/2,16,SIZE/2)
	mask.resize(SIZE*SIZE)
	mask.fill(NONE)
	air_band.resize(2*SIZE*SIZE)
	air_band.fill(0)
	var direction := Vector2(sin(heading*TAU/32.0),cos(heading*TAU/32.0))
	if room_seed!=seed or room_revision!=revision:
		room_cells=ROOM.collect(store,seed,RADIUS,4,ROOM_BUDGET,accept)
		room_seed=seed
		room_revision=revision
	# The shader stores only one air interval per X/Z. Choose the
	# connected floor nearest the occupied stratum, never whichever
	# stacked floor happened to be visited last by BFS.
	var queue:Array[Vector3i]=stratum_cells(room_cells,seed)
	if queue.is_empty():
		close()
		return false
	var seen:Dictionary={}
	for p:Vector3i in queue: seen[p]=true
	var offsets: Array[Vector3i]=[]
	for step in REACH*2:
		var distance := step*0.5
		var horizontal := Vector2i((direction*distance).round())
		var offset := Vector3i(horizontal.x,floori(distance*ORBIT_SLOPE),horizontal.y)
		if offsets.is_empty() or offsets.back()!=offset: offsets.append(offset)
	for p:Vector3i in queue:
		# Clear the camera-facing projection of every reached room cell,
		# rather than just a small circle around the hero.
		for offset:Vector3i in offsets:
			var local:Vector3i=p+offset-origin
			if local.x<0 or local.x>=SIZE or local.z<0 or local.z>=SIZE: continue
			var index:=local.z*SIZE+local.x
			mask[index]=mini(mask[index],local.y)
	# A ray from a lower step can cross the next step's floor.
	for p: Vector3i in queue:
		var local := p-origin
		var index := local.z*SIZE+local.x
		if mask[index]!=NONE: mask[index]=maxi(mask[index],local.y)
	# Each surface must border the open interval reached from this floor.
	# Stop at the first solid ceiling even if the next spiral turn shares X/Z.
	var shell: Dictionary={}
	for dz in range(-GEOLOGY_RADIUS,GEOLOGY_RADIUS+1):
		for dx in range(-GEOLOGY_RADIUS,GEOLOGY_RADIUS+1):
			if dx*dx+dz*dz<=GEOLOGY_RADIUS*GEOLOGY_RADIUS:
				shell[(SIZE/2+dz)*SIZE+SIZE/2+dx]=foot.y-origin.y
	for p: Vector3i in queue:
		var local:=p-origin
		var i:=local.z*SIZE+local.x
		var ceiling:=local.y
		while ceiling<local.y+24 and store.generated.has(Store.section_key_at(p.x,origin.y+ceiling,p.z)) and store.voxel_at(Vector3i(p.x,origin.y+ceiling,p.z))==0:
			if accept.is_valid() and not accept.call(Vector3i(p.x,origin.y+ceiling,p.z)): break
			ceiling+=1
		air_band[2*i]=local.y
		air_band[2*i+1]=ceiling
		for dz in range(-3,4):
			for dx in range(-3,4):
				if dx*dx+dz*dz>9: continue
				var j:=i+dz*SIZE+dx
				if dx==0 and dz==0 or not seen.has(origin+Vector3i(j%SIZE,local.y,j/SIZE)):
					shell[j]=local.y
	# Build cut surfaces only through a contiguous column of solid rock
	# rooted at this stratum. A wall on the next level cannot grow a rim here.
	var solid_tops: Dictionary={}
	for j: int in shell:
		var level:=int(shell[j])
		var base:=origin+Vector3i(j%SIZE,level,j/SIZE)
		var top:=level
		while top<level+7 and store.voxel_at(base+Vector3i.UP*(top-level))!=0:
			if accept.is_valid() and not accept.call(base+Vector3i.UP*(top-level)): break
			top+=1
		if top==level: continue
		solid_tops[j]=top
		var offset:=Vector2(j%SIZE-SIZE/2,j/SIZE-SIZE/2)
		mask[j]=mini(mask[j],level+foreground_rim(offset,direction))
	# Shell sampling can overlap a rising step: protect every connected
	# floor after applying the lower foreground rim as well as the rays.
	for p:Vector3i in queue:
		var local:=p-origin
		var index:=local.z*SIZE+local.x
		if mask[index]!=NONE: mask[index]=maxi(mask[index],local.y)
	var bands:=Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_RG8,air_band)
	if air_texture==null: air_texture=ImageTexture.create_from_image(bands)
	else: air_texture.update(bands)
	material.set_shader_parameter("room_air_band",air_texture)
	var img := Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_R8,mask)
	if texture==null: texture=ImageTexture.create_from_image(img)
	else: texture.update(img)
	material.set_shader_parameter("room_mask",texture)
	material.set_shader_parameter("mask_origin",Vector3(origin))
	if build_edges: _rebuild_edges(store,solid_tops,shell,accept)
	else:
		edges.mesh=null
		shape.shape=null
	rebuilds+=1
	peak_usec=maxi(peak_usec,Time.get_ticks_usec()-started)
	return true

static func stratum_cells(cells:Array[Vector3i],seed:Vector3i)->Array[Vector3i]:
	var chosen:Dictionary={}
	for p:Vector3i in cells:
		var column:=Vector2i(p.x,p.z)
		if not chosen.has(column) or absi(p.y-seed.y)<absi(int(chosen[column].y)-seed.y):
			chosen[column]=p
	var result:Array[Vector3i]=[]
	for p:Vector3i in chosen.values(): result.append(p)
	return result

func _quad(surface: SurfaceTool,p: Vector3,n: Vector3,a: Vector3,b: Vector3) -> void:
	var grain := float(posmod(hash(Vector3i(p.floor())),9))/180.0
	var distance_fade:=smoothstep(6.0,16.0,Vector2(p.x-last_cell.x,p.z-last_cell.z).length())
	var color := Color(0.37+grain,0.37+grain,0.40+grain).lerp(Color(0.19,0.18,0.21),distance_fade)
	for corner: Vector3 in [p,p+b,p+a+b,p,p+a+b,p+a]:
		surface.set_color(color)
		surface.set_normal(n)
		surface.add_vertex(corner)

func _rebuild_edges(store: Store,solid_tops: Dictionary,bases: Dictionary,accept:Callable=Callable()) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	for i: int in bases:
		var h := int(mask[i])
		if h==NONE: continue
		var p := origin+Vector3i(i%SIZE,h,i/SIZE)
		if int(solid_tops.get(i,0))>h and store.voxel_at(p)!=0 and store.voxel_at(p+Vector3i.DOWN)!=0 and (not accept.is_valid() or (accept.call(p) and accept.call(p+Vector3i.DOWN))):
			_quad(surface,Vector3(p),Vector3.UP,Vector3.BACK,Vector3.RIGHT)
			faces+=1
		for d: Vector2i in DIRECTIONS:
			var j:=i+d.x+d.y*SIZE
			var neighbour := mini(int(mask[j]),int(solid_tops.get(j,0)))
			if neighbour<=h: continue
			var normal := Vector3(-d.x,0,-d.y)
			var tangent := Vector3.UP.cross(normal)
			var q := p
			for y in range(maxi(h,int(bases.get(j,h))),neighbour):
				q.y=origin.y+y
				if store.voxel_at(q)==0 or store.voxel_at(q+Vector3i(d.x,0,d.y))==0: continue
				if accept.is_valid() and (not accept.call(q) or not accept.call(q+Vector3i(d.x,0,d.y))): continue
				var start := Vector3(q)+Vector3(0.5,0,0.5)-normal*0.5-tangent*0.5
				_quad(surface,start,normal,tangent,Vector3.UP)
				faces+=1
	edges.mesh=surface.commit() if faces else null
	shape.shape=edges.mesh.create_trimesh_shape() if faces else null
