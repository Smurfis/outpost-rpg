extends RefCounted
## Small city-preview simulation. Identities and paths come from the generated
## city; only progress along the route is saved. Never reads RPG saves.
const LIMIT := 12
const SPEED := 0.7
const VERSION := 1
const STEP = preload("res://scripts/world/voxel_step.gd")
var markers: Array[Dictionary] = []
var phases: Dictionary = {}
var nodes: Dictionary = {}
var routes: Dictionary = {}
var city_root: Node3D
var plan
var identity := ""

func configure(city_plan, parent: Node3D, grid: AStarGrid2D, site_identity: String, saved: Variant = null) -> bool:
	plan = city_plan
	city_root = parent
	identity = site_identity
	markers.clear()
	phases.clear()
	nodes.clear()
	routes.clear()
	for marker: Dictionary in plan.population_markers:
		if marker.role not in ["resident","workshop","storage","guard_post","market"]: continue
		var p: Vector3i = marker.position
		var route := grid.get_id_path(Vector2i(p.x,p.z),marker.door)
		if route.is_empty(): continue
		markers.append(marker)
		routes[marker.id] = route
		if markers.size() >= LIMIT: break
	if saved != null and not _restore(saved): return false
	for marker: Dictionary in markers:
		var id: String = marker.id
		if not phases.has(id): phases[id] = 0.0
		var person := CharacterBody3D.new()
		person.name = "Inhabitant"
		person.collision_layer = 2
		person.collision_mask = 1
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.25
		capsule.height = 1.45
		var collider := CollisionShape3D.new()
		collider.shape = capsule
		collider.position.y = 0.725
		person.add_child(collider)
		var body := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.55,1.0,0.45)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#9e6745") if marker.role == "guard_post" else Color("#739454")
		cube.material = material
		body.mesh = cube
		body.position.y = 0.5
		person.add_child(body)
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.47,0.45,0.43)
		var skin := StandardMaterial3D.new()
		skin.albedo_color = Color("#a1b66d")
		head_mesh.material = skin
		head.mesh = head_mesh
		head.position.y = 1.18
		person.add_child(head)
		city_root.add_child(person)
		nodes[id] = person
		_position(marker)
	return true

func update(delta: float) -> void:
	if delta <= 0.0: return
	for marker: Dictionary in markers:
		var actor: CharacterBody3D = nodes[marker.id]
		var proposed := fposmod(float(phases[marker.id])+minf(delta,0.25)*SPEED,2.0)
		var target := _point(marker,proposed)
		var horizontal := Vector3(target.x-actor.position.x,0,target.z-actor.position.z)
		var speed := minf(3.0,horizontal.length()/maxf(delta,0.001))
		var direction := horizontal.normalized() if horizontal.length_squared()>0.000001 else Vector3.ZERO
		var grounded := actor.is_on_floor()
		actor.velocity.x = direction.x*speed
		actor.velocity.z = direction.z*speed
		actor.velocity.y = -0.1 if grounded else actor.velocity.y-18.0*delta
		actor.move_and_slide()
		if grounded and actor.is_on_wall() and direction.length_squared()>0.01:
			if STEP.try_step(actor,direction*speed*delta,1.05)>0.0:
				_reconcile_phase(marker,actor.position)
				continue
		var remaining := Vector2(target.x-actor.position.x,target.z-actor.position.z).length()
		if remaining<0.10 and absf(target.y-actor.position.y)<0.2: phases[marker.id] = proposed

func _position(marker: Dictionary) -> void:
	(nodes[marker.id] as Node3D).position = _point(marker,float(phases[marker.id]))

func _point(marker: Dictionary, phase: float) -> Vector3:
	var t := phase if phase <= 1.0 else 2.0-phase
	var route: Array = routes[marker.id]
	var progress := t*float(route.size()-1)
	var index := mini(floori(progress),route.size()-1)
	var next := mini(index+1,route.size()-1)
	var a: Vector2i = route[index]
	var b: Vector2i = route[next]
	var from := Vector3(a.x+0.5,plan.height_at(a)+1.0,a.y+0.5)
	var to := Vector3(b.x+0.5,plan.height_at(b)+1.0,b.y+0.5)
	return from.lerp(to,progress-float(index))

func _reconcile_phase(marker: Dictionary, position: Vector3) -> void:
	var route: Array = routes[marker.id]
	if route.size()<2: return
	var best_distance := INF
	var best_progress := 0.0
	for i in range(route.size()-1):
		var a: Vector2i = route[i]
		var b: Vector2i = route[i+1]
		var start := Vector2(a.x+0.5,a.y+0.5)
		var segment := Vector2(b.x-a.x,b.y-a.y)
		var along := clampf((Vector2(position.x,position.z)-start).dot(segment),0.0,1.0)
		var distance := (Vector2(position.x,position.z)-(start+segment*along)).length_squared()
		if distance < best_distance:
			best_distance = distance
			best_progress = (float(i)+along)/float(route.size()-1)
	var previous: float = phases[marker.id]
	phases[marker.id] = best_progress if previous<=1.0 else 2.0-best_progress

func encode() -> Dictionary:
	return {"schema_version":VERSION,"identity":identity,"phases":phases.duplicate()}

## A player edit must not remove the floor or fill the headroom of any
## active inhabitant route. This also covers the two cells a capsule can
## overlap while travelling between adjacent grid centres.
func allows_patch(patch: Dictionary) -> bool:
	for marker: Dictionary in markers:
		for cell: Vector2i in routes[marker.id]:
			var y: int = plan.height_at(cell)
			var floor_pos := Vector3i(cell.x,y,cell.y)
			if patch.has(floor_pos) and int(patch[floor_pos]) < 0: return false
			for up in [1,2]:
				var head := floor_pos+Vector3i(0,up,0)
				if patch.has(head) and int(patch[head]) >= 0: return false
	return true

func _restore(value: Variant) -> bool:
	if not value is Dictionary or value.get("schema_version") != VERSION or value.get("identity") != identity or not value.get("phases") is Dictionary: return false
	var expected := {}
	for marker: Dictionary in markers: expected[marker.id] = true
	var restored: Dictionary = value.phases
	if restored.size() != expected.size(): return false
	for id in restored:
		if not expected.has(id): return false
		var phase: Variant = restored[id]
		if not (phase is int or phase is float) or not is_finite(float(phase)) or float(phase)<0.0 or float(phase)>=2.0: return false
		phases[id] = float(phase)
	return true
