extends RefCounted
## On-demand debug only. Read back actual published mesh triangles once
## per visual per invocation; never run this in a per-frame render loop.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MAX_ACTORS:=32
const MAX_FACE_VERTICES:=147456

static func triangle_support(p: Vector3,a: Vector3,b: Vector3,c: Vector3) -> bool:
	var n: Vector3=(c-a).cross(b-a)
	if n.y<=0.00001 or absf(a.y-p.y)>0.03 or absf(b.y-p.y)>0.03 or absf(c.y-p.y)>0.03: return false
	var ab:=Vector2(b.x-a.x,b.z-a.z)
	var ac:=Vector2(c.x-a.x,c.z-a.z)
	var ap:=Vector2(p.x-a.x,p.z-a.z)
	var det:=ab.cross(ac)
	if absf(det)<0.00001: return false
	var u:=ap.cross(ac)/det
	var v:=ab.cross(ap)/det
	return u>=-0.0001 and v>=-0.0001 and u+v<=1.0001

static func mesh_support(visual: MeshInstance3D,point: Vector3,cache: Dictionary) -> bool:
	if not is_instance_valid(visual) or visual.mesh==null: return false
	var id:=visual.get_instance_id()
	if not cache.has(id):
		var vertices:=visual.mesh.get_faces()
		if vertices.size()>MAX_FACE_VERTICES:
			cache[id]=PackedVector3Array()
		else:
			var snap: bool=visual.material_override is ShaderMaterial and bool(visual.material_override.get_shader_parameter("section_grid_snap"))
			for i in vertices.size(): vertices[i]=visual.global_transform*(vertices[i].round() if snap else vertices[i])
			cache[id]=vertices
	var faces: PackedVector3Array=cache[id]
	for i in range(0,faces.size(),3):
		if triangle_support(point,faces[i],faces[i+1],faces[i+2]): return true
	return false

static func inspect(world: Node,actor: Node3D,cache: Dictionary) -> Dictionary:
	var p:=actor.global_position
	var y:=roundi(p.y)
	var point:=Vector3(p.x,float(y),p.z)
	var key:=STORE.section_key_at(floori(p.x),y-1,floori(p.z))
	var stream: Node=world.stream
	var row: Dictionary={"position":str(p),"key":key,"status":"unknown"}
	if absf(p.y-y)>0.25:
		row.status="between_levels"
		return row
	var store: STORE=stream.streamer.world.voxels
	if not store.generated.has(key) or stream.pending_meshes.has(key):
		row.status="pending"
		return row
	var node: Node3D=stream.publisher.residents.get(key)
	if not is_instance_valid(node):
		row.status="not_resident"
		return row
	row["reserved"]=stream.actor_sections.has(key)
	if not mesh_support(node.get_node_or_null("PhysicalVisual"),point,cache):
		row.status="no_physical_top"
		return row
	var city: bool=stream.publisher.city_view_active and node.has_meta("has_city_view")
	var visible:=node.get_node_or_null("CityVisual" if city else "PhysicalVisual") as MeshInstance3D
	row["city"]=city
	if visible==null or not visible.is_visible_in_tree() or not mesh_support(visible,point,cache):
		row.status="missing_visible_top"
	elif world.cutaway_hides_hit(point,Vector3.UP):
		row.status="shader_clipped"
	else: row.status="ok"
	return row

static func report(game: Node) -> Dictionary:
	var world: Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
	if not is_instance_valid(world) or not world.initialized: return {"available":false}
	var rows: Array[Dictionary]=[]
	var cache: Dictionary={}
	rows.append(inspect(world,game.hero,cache))
	rows[0]["actor"]="player"
	if is_instance_valid(world.encounters) and is_instance_valid(world.encounters.population):
		for actor: Node3D in world.encounters.population.actors.values():
			if rows.size()>=MAX_ACTORS: break
			if not is_instance_valid(actor) or not actor.is_visible_in_tree(): continue
			var row:=inspect(world,actor,cache)
			row["actor"]=str(actor.name)
			rows.append(row)
	var counts: Dictionary={}
	for row in rows: counts[row.status]=int(counts.get(row.status,0))+1
	return {"available":true,"counts":counts,"rows":rows,"city_view":world.city_view_active,"underground":world.is_underground(game.hero.global_position)}
